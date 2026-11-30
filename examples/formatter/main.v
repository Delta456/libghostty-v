// formatter: turn a terminal's screen back into text.
//
// A program prints a short styled screen. A `Formatter` then prints it as
// plain text, VT escape sequences and HTML, and shows the `unwrap` and
// `trim` options.
//
// ```sh
// make run-formatter
// ```
module main

import libghostty { Formatter, FormatterConfig, Terminal }

const cols = 24

// CSI 2 ; 14 H: move the cursor to row 2, column 14, just after "see the site".
const cursor_after_link = '\x1b[2;14H'

fn main() {
	mut t := Terminal.new(cols: cols, rows: 4)!
	defer { t.free() }
	draw_screen(mut t)
	three_formats(t)!
	options(mut t)!
}

// draw_screen plays a program that prints three lines.
fn draw_screen(mut t Terminal) {
	line1 := '${style(1, 'bold')} and ${style(31, 'red')} on ${style(44, 'blue')}'
	line2 := 'see ${hyperlink('https://ghostty.org', 'the site')}'
	line3 := 'this line is too long for ${cols} columns'
	println('The program printed:')
	println('  ${readable(line1)}')
	println('  ${readable(line2)}')
	println('  ${readable(line3)}')
	t.vt_write_string('${line1}\r\n${line2}\r\n${line3}')
}

// three_formats prints the screen as plain text, VT and HTML.
fn three_formats(t &Terminal) ! {
	// No extras for VT and HTML: the default ones add the whole 256-color
	// palette (VT sequences, or a <style> block of CSS variables).
	no_extras := libghostty.FormatterExtras.empty()
	println('\n1. Plain text: the characters only')
	show(t, format: .plain)!
	println('\n2. VT: escape sequences that redraw the screen, styles included')
	show(t, format: .vt, extras: no_extras)!
	println('\n3. HTML: for a web page (colors are CSS palette variables)')
	show(t, format: .html, extras: no_extras)!
	// libghostty ends a link at the first cell without one: here the start
	// of the next row. It still shows the same, just written differently.
	println('  (in 2 and 3 the link is closed at the start of the next row, where')
	println('  the first unlinked cell is)')
}

// options shows `unwrap`, which joins a line the terminal had to wrap onto
// two rows, and `trim`, which drops the spaces at the end of each line.
fn options(mut t Terminal) ! {
	println('\n4. Options')
	// The long line is the screen's third line: rows 3 and 4 when wrapped.
	wrapped := format(t, format: .plain, unwrap: false)![2..]
	joined := format(t, format: .plain, unwrap: true)![2]
	println('  unwrap off, the long line as the terminal wrapped it:')
	for row in wrapped {
		println('    ${row}')
	}
	println('  unwrap on, joined back into one line:')
	println('    ${joined}')

	println('  the program writes "(1)" and three spaces after "see the site"')
	t.vt_write_string(cursor_after_link)
	t.vt_write_string('(1)   ')
	untrimmed := format(t, format: .plain, trim: false)![1]
	trimmed := format(t, format: .plain, trim: true)![1]
	println('  trim off, the spaces are kept: "${untrimmed}"')
	println('  trim on, they are dropped:     "${trimmed}"')
}

// style is CSI n m: `text` gets style n (1 bold, 31 red, 44 blue
// background), then CSI 0 m goes back to plain text.
fn style(n int, text string) string {
	return '\x1b[${n}m${text}\x1b[0m'
}

// hyperlink is OSC 8 ; ; url ESC \: `text` links to `url`, and an OSC 8
// with no url ends the link.
fn hyperlink(url string, text string) string {
	return '\x1b]8;;${url}\x1b\\${text}\x1b]8;;\x1b\\'
}

// show prints the screen formatted with `cfg`, one indented line per row.
fn show(t &Terminal, cfg FormatterConfig) ! {
	for line in format(t, cfg)! {
		println('    ${readable(line)}')
	}
}

// format returns the rows of the screen formatted with `cfg`.
fn format(t &Terminal, cfg FormatterConfig) ![]string {
	mut f := Formatter.new(t, cfg)!
	defer { f.free() }
	text := f.format_string()!
	return text.split_into_lines()
}

// readable shows control characters by name: ESC, BEL, \r and \n.
fn readable(s string) string {
	return s.replace('\x1b', 'ESC').replace('\x07', 'BEL').replace('\r', '\\r').replace('\n', '\\n')
}
