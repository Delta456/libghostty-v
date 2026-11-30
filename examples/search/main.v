// search: find text in a terminal, scrollback included.
//
// A program prints a 30-line log into a 10-row terminal, so most of it
// scrolls off into the scrollback. Then the example searches the log the
// way a find bar does: count and list the matches, step through them, and
// keep up with new output.
//
// ```sh
// make run-search
// ```
module main

import libghostty { Formatter, GridRef, Search, Selection, Terminal }

const cols = 40
const rows = 10
const needle = 'ERROR'

fn main() {
	mut t := Terminal.new(cols: cols, rows: rows)!
	defer { t.free() }
	print_log(mut t)!

	mut s := Search.new(t, needle: needle)!
	defer { s.free() }
	list_matches(t, mut s)!
	step_through(t, mut s)!
	follow_new_output(mut t, mut s)!
}

// print_log plays the program: 30 log lines, every seventh one an error.
fn print_log(mut t Terminal) ! {
	println('1. The program prints 30 log lines into a ${cols}x${rows} terminal')
	for i in 1 .. 31 {
		level := if i % 7 == 0 { 'ERROR' } else { 'INFO ' }
		t.vt_write_string('12:00:${i:02} ${level} request ${i} done\r\n')
	}
	history := t.scrollback_rows()!
	println('  ${history} lines went into the scrollback, ${rows} stay on screen')
}

// list_matches lists every match, newest first. Rows count from the oldest
// scrollback line, so they stay put when the view scrolls.
fn list_matches(t &Terminal, mut s Search) ! {
	println('\n2. The user searches for "${needle}"')
	s.run()! // feed the search and let it catch up
	count := s.match_count()!
	history := t.scrollback_rows()!
	println('  ${count} matches:')
	for m in s.matches()! {
		row := row_of(t, m.start)!
		where := if row < history { 'scrollback' } else { 'on screen' }
		line := line_of(t, m.start)!
		println('    row ${row} (${where}): ${line}')
	}
}

// step_through presses "next" and "previous" like a find bar's buttons.
// The viewport scrolls only when the selected match is out of view.
fn step_through(t &Terminal, mut s Search) ! {
	println('\n3. The user presses "next" twice, then "previous" once')
	s.select_next()!
	show_selected(t, s, 'next')!
	s.select_next()!
	show_selected(t, s, 'next')!
	s.select_prev()!
	show_selected(t, s, 'previous')!
}

// follow_new_output feeds the search the program's new output.
fn follow_new_output(mut t Terminal, mut s Search) ! {
	println('\n4. The program prints one more error')
	t.vt_write_string('12:00:31 ERROR disk full\r\n')
	s.run()!
	count := s.match_count()!
	println('  the search now has ${count} matches')
}

// show_selected prints which match is selected and where the viewport is.
fn show_selected(t &Terminal, s &Search, button string) ! {
	index := s.selected_index() or { 0 }
	sel := s.selected_match() or { panic('no selected match') }
	row := row_of(t, sel.start)!
	top := t.scrollbar()!.offset
	println('  ${button}: match ${index + 1} is on row ${row}, the viewport starts at row ${top}')
}

// row_of returns the row of `r`, counting from the oldest scrollback line.
fn row_of(t &Terminal, r GridRef) !u32 {
	return t.point_from_grid_ref(r, .screen)!.y
}

// line_of returns the text of the whole line that contains `r`.
fn line_of(t &Terminal, r GridRef) !string {
	line := t.select_line(ref: r) or { return '' }
	mut f := Formatter.new(t, format: .plain, selection: line)!
	defer { f.free() }
	return f.format_string()!
}
