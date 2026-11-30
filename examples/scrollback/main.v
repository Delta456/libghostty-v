// scrollback: the lines that scroll off the top of the screen. The example
// fills a terminal past its scrollback limit, scrolls the viewport the way
// a scrollbar or mouse wheel would, and compresses the old lines.
//
// ```sh
// make run-scrollback
// ```
module main

import libghostty { Formatter, Terminal }

const cols = 40
const rows = 5
const lines = 10_000

fn main() {
	// The default byte limit is about one page, so raise it: otherwise it
	// drops history long before the line limit is reached.
	mut t := Terminal.new(
		cols:                 cols
		rows:                 rows
		max_scrollback_bytes: 10_000_000
		max_scrollback_lines: 5000
	)!
	defer { t.free() }
	limits(mut t)!
	scrolling(mut t)!
	compression(mut t)!
}

// limits: once the scrollback is full, the oldest lines are dropped.
fn limits(mut t Terminal) ! {
	println('1. Scrollback limit')
	max_lines := t.scrollback_max_lines() or { 0 }
	max_bytes := t.scrollback_max_bytes() or { 0 }
	println('  keeps at most ${max_lines} lines or ${max_bytes} bytes of history')
	for i in 1 .. lines + 1 {
		t.vt_write_string('line ${i}\r\n')
	}
	println('  program sent ${lines} lines')
	kept := t.scrollback_rows()!
	println('  history kept: ${kept} lines (whole pages are dropped, so the limit is approximate)')
	total := t.total_rows()!
	println('  rows in total, with the ${rows} on screen: ${total}')
	oldest := row_text(t, libghostty.point_screen(0, 0))!
	println('  oldest kept line: "${oldest}"')
}

// scrolling: the viewport is the part of the screen and history being shown.
fn scrolling(mut t Terminal) ! {
	println('\n2. Scrolling the viewport')
	show_viewport(t, 'at the start (following the output)')!
	t.scroll_viewport_delta(-3)!
	show_viewport(t, 'after scroll_viewport_delta(-3)')!
	t.scroll_viewport_top()!
	show_viewport(t, 'after scroll_viewport_top()')!
	t.scroll_viewport_row(2000)!
	show_viewport(t, 'after scroll_viewport_row(2000)')!
	t.scroll_viewport_bottom()!
	show_viewport(t, 'after scroll_viewport_bottom()')!
}

// compression: an idle terminal can compress old pages to save memory.
fn compression(mut t Terminal) ! {
	println('\n3. Compressing the scrollback')
	if !t.memory_usage()!.compression_supported {
		println('  this libghostty build cannot compress scrollback')
		return
	}
	before := resident(t)!
	println('  memory before: ${before}')
	token := t.compression_activity()!
	result := t.compress(.full)!
	after := resident(t)!
	println('  memory after compress(.full): ${after} (${result})')
	// Reading an old line decompresses the page it is on.
	oldest := row_text(t, libghostty.point_screen(0, 0))!
	reread := resident(t)!
	println('  after reading "${oldest}": ${reread}')
	// The activity token tells whether there is new output to compress.
	unchanged := t.compression_activity()! == token
	println('  activity token unchanged by compressing: ${unchanged}')
	t.vt_write_string('one more line\r\n')
	changed := t.compression_activity()! != token
	println('  activity token changed by new output: ${changed}')
}

// show_viewport prints where the viewport is and its first line.
fn show_viewport(t &Terminal, when string) ! {
	offset := t.scrollbar()!.offset
	first := row_text(t, libghostty.point_viewport(0, 0))!
	println('  ${when}: "${first}" at the top, offset ${offset}')
}

// resident returns the memory the primary screen uses, in KiB.
fn resident(t &Terminal) !string {
	bytes := t.memory_usage()!.primary.resident_bytes
	return '${bytes / 1024} KiB'
}

// row_text returns the text of the line that point `p` is on.
fn row_text(t &Terminal, p libghostty.Point) !string {
	line := t.select_line(ref: t.grid_ref(p)!) or { return '' }
	mut f := Formatter.new(t, selection: line)!
	defer { f.free() }
	return f.format_string()!
}
