module main

import time
import libghostty { SelectionGesture, SelectionGestureEvent, SelectionGestureGeometry, SurfacePosition }

// Phase is the part of a gesture an event belongs to.
enum Phase {
	press
	drag
	release
}

// Selector turns left-button presses, drags and releases into a selection.
// libghostty's gesture state machine does the work: a click and drag
// selects cells, a double click a word, a triple click a line. The result
// is stored in the terminal, so the render state marks the selected cells
// and the renderer highlights them.
@[heap]
struct Selector {
mut:
	gesture &SelectionGesture
	press   &SelectionGestureEvent
	drag    &SelectionGestureEvent
	release &SelectionGestureEvent
	// active is set between a press that started a selection and its release.
	active bool
}

fn Selector.new() !&Selector {
	mut sel := &Selector{
		gesture: SelectionGesture.new()!
		press:   SelectionGestureEvent.new(.press)!
		drag:    SelectionGestureEvent.new(.drag)!
		release: SelectionGestureEvent.new(.release)!
	}
	// Two clicks within 500 ms and a cell's width of each other count as a
	// double click.
	sel.press.set_repeat_interval_ns(500 * u64(time.millisecond))!
	return sel
}

// down starts a gesture at window position (x, y). A double or triple
// click selects at once.
fn (mut sel Selector) down(mut t libghostty.Terminal, s &Session, m Metrics, x f32, y f32) ! {
	sel.active = true
	sel.press.set_repeat_distance(f64(m.cell_w))!
	sel.press.set_time_ns(u64(time.sys_mono_now()))!
	sel.apply(mut t, mut sel.press, .press, s, m, x, y)!
}

// move extends the selection while the button is held.
fn (mut sel Selector) move(mut t libghostty.Terminal, s &Session, m Metrics, x f32, y f32) ! {
	if sel.active {
		sel.apply(mut t, mut sel.drag, .drag, s, m, x, y)!
	}
}

// up ends the gesture.
fn (mut sel Selector) up(mut t libghostty.Terminal, s &Session, m Metrics, x f32, y f32) ! {
	if sel.active {
		sel.active = false
		sel.apply(mut t, mut sel.release, .release, s, m, x, y)!
	}
}

// text returns the selected text, or '' when nothing is selected.
fn (sel &Selector) text(t &libghostty.Terminal) !string {
	current := t.selection() or { return '' }
	mut f := libghostty.Formatter.new(t, format: .plain, selection: current, trim: true)!
	defer { f.free() }
	return f.format_string()!
}

fn (mut sel Selector) free() {
	sel.release.free()
	sel.drag.free()
	sel.press.free()
	sel.gesture.free()
}

// apply sends one gesture event for the cell under (x, y) and stores the
// selection it produces. A plain press produces none, which clears the old
// selection, as in most terminals.
fn (mut sel Selector) apply(mut t libghostty.Terminal, mut ev SelectionGestureEvent, phase Phase, s &Session, m Metrics, x f32, y f32) ! {
	col := clamp_cell((int(x) - m.pad) / m.cell_w, int(s.cols))
	row := clamp_cell((int(y) - m.pad) / m.cell_h, int(s.rows))
	ev.set_ref(t.grid_ref(libghostty.point_viewport(u16(col), u32(row)))!)!
	if phase != .release {
		// A release takes only the cell; position is for presses and drags.
		ev.set_position(SurfacePosition{f64(x), f64(y)})!
	}
	if phase == .drag {
		// Only drags take the grid geometry (to tell which half of a cell
		// the pointer is in); a press rejects it.
		ev.set_geometry(SelectionGestureGeometry{
			columns:       u32(s.cols)
			cell_width:    u32(m.cell_w)
			padding_left:  u32(m.pad)
			screen_height: u32(m.pad * 2 + int(s.rows) * m.cell_h)
		})!
	}
	if selection := sel.gesture.event(t, ev) {
		t.set_selection(selection)!
	} else if phase == .press {
		t.set_selection(none)!
	}
}

// clamp_cell keeps a cell index inside a grid of `n` cells.
fn clamp_cell(i int, n int) int {
	return if i < 0 {
		0
	} else if i >= n {
		n - 1
	} else {
		i
	}
}
