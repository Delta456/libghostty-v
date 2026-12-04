module main

import os
import libghostty { Formatter, GridRef, PointCoordinate, Selection, SelectionGesture, SelectionGestureBehaviors, SelectionGestureData, SelectionGestureEvent, SelectionGestureGeometry, SurfacePosition, Terminal }

const gesture_case_env = 'LIBGHOSTTY_V_GESTURE_CASE'

// testsuite_begin runs one gesture case instead of the tests when the test
// binary is started again by `gesture_case`: the case panics, which a test
// can only see from outside.
fn testsuite_begin() {
	name := os.getenv(gesture_case_env)
	if name == '' {
		return
	}
	run_gesture_case(name) or {
		eprintln('case failed: ${err}')
		exit(3)
	}
	println('case finished')
	exit(0)
}

// sel_grid_ref returns a grid ref for an active-area cell.
fn sel_grid_ref(t &Terminal, x u16, y u32) !GridRef {
	return t.grid_ref(libghostty.point_active(x, y))!
}

// format_selection returns the text inside `sel`, formatted with the
// options a new Formatter starts with.
fn format_selection(t &Terminal, sel Selection) !string {
	mut f := Formatter.new(t, selection: sel)!
	defer { f.free() }
	return f.format_string()!
}

fn test_terminal_selection_apis() {
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	t.vt_write_string('hello world\nsecond')

	word_ref := sel_grid_ref(t, 1, 0)!
	word := t.select_word(ref: word_ref) or { panic('expected word selection') }
	assert format_selection(t, word)! == 'hello'

	mut f := Formatter.new(t, selection: word)!
	defer { f.free() }
	mut empty := []u8{}
	f.format_into(mut empty) or { assert libghostty.is_result(err, .out_of_space) }
	mut buf := []u8{len: 5}
	n := f.format_into(mut buf)!
	assert n == 5
	assert buf.bytestr() == 'hello'

	line_ref := sel_grid_ref(t, 2, 1)!
	line := t.select_line(ref: line_ref) or { panic('expected line selection') }
	assert format_selection(t, line)! == 'second'

	all := t.select_all() or { panic('expected select-all selection') }
	assert format_selection(t, all)!.contains('hello world')

	assert t.selection_order(word)! == .forward
	ordered := t.selection_ordered(word, .forward)!
	assert t.selection_equal(word, ordered)!

	assert t.selection_contains(word, libghostty.point_active(2, 0))!
	assert !t.selection_contains(word, libghostty.point_active(8, 0))!

	mut adjusted := word
	t.selection_adjust(mut adjusted, .right)!
	assert !t.selection_equal(word, adjusted)!

	between_start := sel_grid_ref(t, 6, 0)!
	between_end := sel_grid_ref(t, 9, 0)!
	between := t.select_word_between(start: between_start, end: between_end) or {
		panic('expected word-between selection')
	}
	assert format_selection(t, between)! == 'world'

	if output := t.select_output(word_ref) {
		assert format_selection(t, output)! != ''
	}
}

fn test_terminal_select_word_custom_boundaries() {
	mut t := Terminal.new(cols: 20, rows: 2)!
	defer { t.free() }
	t.vt_write_string('foo-bar baz')

	r := sel_grid_ref(t, 1, 0)!
	// With only space as a boundary, the word spans the dash.
	custom := t.select_word(ref: r, boundary_codepoints: [u32(` `)]) or { panic('no word') }
	assert format_selection(t, custom)! == 'foo-bar'
	dash := t.select_word(ref: r, boundary_codepoints: [u32(` `), `-`]) or { panic('no word') }
	assert format_selection(t, dash)! == 'foo'
}

fn test_terminal_select_on_blank() {
	mut t := Terminal.new(cols: 10, rows: 2)!
	defer { t.free() }
	r := sel_grid_ref(t, 0, 0)!
	assert t.select_word(ref: r) == none
	assert t.select_all() == none
	// A selection over a single blank cell formats as empty output.
	sel := Selection{
		start: r
		end:   r
	}
	assert format_selection(t, sel)! == ''
}

fn test_selection_gesture_apis() {
	mut t := Terminal.new(cols: 20, rows: 4)!
	defer { t.free() }
	t.vt_write_string('hello world\r\nsecond line')

	mut g := SelectionGesture.new()!
	defer { g.free() }
	mut press := SelectionGestureEvent.new(.press)!
	defer { press.free() }
	mut drag := SelectionGestureEvent.new(.drag)!
	defer { drag.free() }
	mut release := SelectionGestureEvent.new(.release)!
	defer { release.free() }
	mut deep_press := SelectionGestureEvent.new(.deep_press)!
	defer { deep_press.free() }

	geometry := SelectionGestureGeometry{
		columns:       20
		cell_width:    10
		screen_height: 40
	}

	press.set_ref(sel_grid_ref(t, 0, 0)!)!
	press.set_position(SurfacePosition{2, 8})!
	press.set_time_ns(1)!
	press.set_repeat_distance(4)!
	press.set_repeat_interval_ns(500)!
	press.set_behaviors(SelectionGestureBehaviors{})!
	press.set_word_boundary_codepoints([u32(` `)])!
	press.clear_word_boundary_codepoints()!

	assert g.event(t, press) == none, 'press should not produce a selection'
	assert g.anchor(t) != none, 'press should record an anchor'

	drag_ref := sel_grid_ref(t, 4, 0)!
	drag.set_ref(drag_ref)!
	drag.set_position(SurfacePosition{46, 8})!
	drag.set_geometry(geometry)!
	drag.set_rectangle(false)!

	sel := g.event(t, drag) or { panic('expected drag selection') }
	assert format_selection(t, sel)! == 'hello'

	assert g.dragged(t)!
	assert g.click_count(t)! == 1
	assert g.behavior(t)! == .cell
	assert g.autoscroll(t)! == .none

	mut multi_click_count := u8(0)
	mut multi_dragged := false
	written := g.get_multi(t, [SelectionGestureData.click_count, .dragged], [
		voidptr(&multi_click_count),
		voidptr(&multi_dragged),
	])!
	assert written == 2
	assert multi_click_count == 1
	assert multi_dragged
	if _ := g.get_multi(t, [SelectionGestureData.click_count], []) {
		assert false, 'mismatched lengths should fail'
	}

	release.set_ref(drag_ref)!
	assert g.event(t, release) == none, 'release should not produce a selection'

	g.reset()
	// reset needs the terminal the events went to; it clears the gesture.
	assert g.click_count(t)! == 0
	assert !g.dragged(t)!
	press.set_ref(sel_grid_ref(t, 6, 0)!)!
	press.clear_time_ns()!
	assert g.event(t, press) == none, 'second press should not produce a selection'

	sel2 := g.event(t, deep_press) or { panic('expected deep press selection') }
	assert format_selection(t, sel2)! == 'world'
}

fn test_selection_gesture_event_options_clear() {
	// Options are validated against the event's fixed type.
	mut tick := SelectionGestureEvent.new(.autoscroll_tick)!
	defer { tick.free() }
	tick.set_viewport(PointCoordinate{1, 2})!
	tick.set_geometry(SelectionGestureGeometry{ columns: 10, cell_width: 8, screen_height: 32 })!
	tick.set_rectangle(true)!
	tick.clear_viewport()!
	tick.clear_geometry()!
	tick.clear_rectangle()!
	tick.clear_position()!
	tick.clear_ref() or { assert libghostty.is_result(err, .invalid_value) }

	mut press := SelectionGestureEvent.new(.press)!
	press.clear_ref()!
	press.clear_position()!
	press.clear_repeat_distance()!
	press.clear_repeat_interval_ns()!
	press.clear_behaviors()!
	press.free()
	press.free() // idempotent
}

fn test_selection_gesture_terminal_freed_first() {
	mut t := Terminal.new(cols: 10, rows: 2)!
	t.vt_write_string('abc')
	mut g := SelectionGesture.new()!
	mut press := SelectionGestureEvent.new(.press)!
	defer { press.free() }
	press.set_ref(sel_grid_ref(t, 0, 0)!)!
	g.event(t, press)
	t.free()
	g.reset()
	g.free()
	g.free()
}

fn test_gesture_event_from_a_callback_panics() {
	// The control: the same event applied after the write returned.
	ok := gesture_case('after')
	assert ok.exit_code == 0 && ok.output.contains('case finished'), ok.output
	res := gesture_case('callback')
	assert res.exit_code != 0, res.output
	assert res.output.contains('SelectionGesture.event called from a callback'), res.output
}

// gesture_case runs `run_gesture_case(name)` in a new copy of this test binary.
fn gesture_case(name string) os.Result {
	os.setenv(gesture_case_env, name, true)
	defer {
		os.unsetenv(gesture_case_env)
	}
	return os.exec([os.executable()])
}

// run_gesture_case applies a press from the terminal's bell callback
// ('callback'), or after the write returned ('after').
fn run_gesture_case(name string) ! {
	mut t := Terminal.new(cols: 20, rows: 2)!
	t.vt_write_string('hello')
	mut g := SelectionGesture.new()!
	mut press := SelectionGestureEvent.new(.press)!
	press.set_ref(sel_grid_ref(t, 0, 0)!)!
	press.set_position(SurfacePosition{2, 8})!
	if name == 'callback' {
		t.on_bell(fn [mut g, press] (mut tt Terminal) {
			_ := g.event(tt, press)
		})
	}
	t.vt_write_string('\x07')
	if name == 'after' {
		_ := g.event(t, press)
	}
}
