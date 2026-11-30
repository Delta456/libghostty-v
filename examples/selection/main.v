// selection: select text in a terminal the ways a user does.
//
// A short shell session is put on screen. The example selects a word, a
// line and a command's output with the `Terminal.select_*` helpers, then
// plays a double click and a drag through a `SelectionGesture`. Each
// selection is turned into text, as a copy to the clipboard would.
//
// ```sh
// make run-selection
// ```
module main

import libghostty { Formatter, GridRef, Selection, SelectionGesture, SelectionGestureEvent, SelectionGestureGeometry, SurfacePosition, Terminal }

// The screen, and the pixel size of one cell (the renderer's font metrics).
const cols = 30
const rows = 5
const cell_w = 10
const cell_h = 20

// Semantic prompt marks (OSC 133 ; A, B and C) tell the terminal where a
// prompt, the command the user types and the command's output start.
const prompt_start = '\x1b]133;A\x07'
const command_start = '\x1b]133;B\x07'
const output_start = '\x1b]133;C\x07'

// Mouse plays mouse input on a terminal into a selection gesture, which
// turns presses, drags and releases into a selection.
struct Mouse {
	t &Terminal
mut:
	gesture  &SelectionGesture
	press    &SelectionGestureEvent
	drag     &SelectionGestureEvent
	release  &SelectionGestureEvent
	selected ?Selection
}

// Mouse.new makes a mouse for `t`, with its press, drag and release events.
fn Mouse.new(t &Terminal) !Mouse {
	mut press := SelectionGestureEvent.new(.press)!
	// Two clicks within 500 ms and 5 px of each other are a double click.
	press.set_repeat_interval_ns(500_000_000)!
	press.set_repeat_distance(5)!
	mut drag := SelectionGestureEvent.new(.drag)!
	// A drag needs the screen's size in pixels.
	drag.set_geometry(SelectionGestureGeometry{
		columns:       cols
		cell_width:    cell_w
		screen_height: rows * cell_h
	})!
	return Mouse{
		t:       t
		gesture: SelectionGesture.new()!
		press:   press
		drag:    drag
		release: SelectionGestureEvent.new(.release)!
	}
}

// free frees the gesture and its events.
fn (mut m Mouse) free() {
	m.gesture.free()
	m.press.free()
	m.drag.free()
	m.release.free()
}

// click presses and releases the button on cell (x, y) at time `ms`. A
// release takes only the cell, not a pixel position.
fn (mut m Mouse) click(x u16, y u32, ms u64) ! {
	m.press_at(x, y, ms)!
	m.release.set_ref(cell(m.t, x, y)!)!
	m.gesture.event(m.t, m.release)
}

// press_at presses the button on cell (x, y) at time `ms`.
fn (mut m Mouse) press_at(x u16, y u32, ms u64) ! {
	m.press.set_time_ns(ms * 1_000_000)!
	m.press.set_ref(cell(m.t, x, y)!)!
	m.press.set_position(centre(x, y))!
	m.selected = m.gesture.event(m.t, m.press)
}

// drag_to moves the pointer to cell (x, y) with the button held.
fn (mut m Mouse) drag_to(x u16, y u32) ! {
	m.drag.set_ref(cell(m.t, x, y)!)!
	m.drag.set_position(centre(x, y))!
	m.selected = m.gesture.event(m.t, m.drag)
}

// text returns the selected text, quoted, or "nothing".
fn (m &Mouse) text() !string {
	return quoted(m.t, m.selected)
}

fn main() {
	mut t := Terminal.new(cols: cols, rows: rows)!
	defer { t.free() }
	shell_session(mut t)!
	helpers(t)!
	gestures(mut t)!
}

// shell_session plays a shell that runs `ls src`, with prompt marks.
fn shell_session(mut t Terminal) ! {
	t.vt_write_string('${prompt_start}$ ${command_start}ls src\r\n')
	t.vt_write_string('${output_start}main.v util.v\r\nREADME.md\r\n')
	t.vt_write_string('${prompt_start}$ ${command_start}')
	screen := t.select_all() or { panic('empty screen') }
	println('The shell printed:')
	println(text_of(t, screen)!)
}

// helpers selects what a user would double click, triple click or pick
// from a menu. Cells are (column, row), from 0.
fn helpers(t &Terminal) ! {
	println('\n1. Selection helpers')
	at := cell(t, 4, 1)!
	word := quoted(t, t.select_word(ref: at))!
	println('  select_word at (4, 1): ${word}')
	line := quoted(t, t.select_line(ref: at))!
	println('  select_line at (4, 1): ${line}')
	// The shell's OSC 133 marks say where the output starts and ends.
	output := quoted(t, t.select_output(at))!
	println('  select_output at (4, 1): ${output}')
}

// gestures plays a double click on a word, then a drag across cells.
fn gestures(mut t Terminal) ! {
	println('\n2. Mouse gestures (cells are ${cell_w}x${cell_h} px)')
	mut mouse := Mouse.new(t)!
	defer { mouse.free() }

	mouse.click(9, 1, 0)!
	println('  click on (9, 1) at 0 ms: ${mouse.text()!}')
	println('  (one click only marks where a selection would start)')
	mouse.click(9, 1, 200)!
	clicks := mouse.gesture.click_count(t)!
	println('  click on (9, 1) at 200 ms: ${mouse.text()!} (click count ${clicks})')

	mouse.press_at(0, 1, 5000)!
	println('  press on (0, 1) at 5000 ms: ${mouse.text()!}')
	mouse.drag_to(5, 1)!
	println('  drag to (5, 1): ${mouse.text()!}')
	mouse.drag_to(4, 2)!
	println('  drag to (4, 2): ${mouse.text()!}')
	println('  (the pointer is in the middle of a cell, so that cell is not selected yet)')
	// A renderer would highlight the selection.
	t.set_selection(mouse.selected or { panic('drag selected nothing') })!
}

// text_of returns the plain text inside `sel`, trailing blanks trimmed.
fn text_of(t &Terminal, sel Selection) !string {
	mut f := Formatter.new(t, format: .plain, selection: sel, trim: true)!
	defer { f.free() }
	return f.format_string()!
}

// quoted returns the text inside `sel`, quoted and readable, or "nothing".
fn quoted(t &Terminal, sel ?Selection) !string {
	s := sel or { return 'nothing' }
	text := readable(text_of(t, s)!)
	return '"${text}"'
}

// readable shows line breaks in `s` as \n.
fn readable(s string) string {
	return s.replace('\n', '\\n')
}

// cell returns a grid reference to the visible cell at column x, row y.
fn cell(t &Terminal, x u16, y u32) !GridRef {
	return t.grid_ref(libghostty.point_viewport(x, y))!
}

// centre returns the pixel position of the middle of cell (x, y).
fn centre(x u16, y u32) SurfacePosition {
	return SurfacePosition{f64(x * cell_w + cell_w / 2), f64(y * cell_h + cell_h / 2)}
}
