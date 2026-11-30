// render: draw a terminal the way a renderer would. Feed styled text into a
// terminal, snapshot it into a render state, then walk its rows and cells
// and print each dirty row as 24-bit ANSI text. A V port of ghostty's
// example/c-vt-render.
//
// ```sh
// make run-render
// ```
module main

import libghostty

fn main() {
	mut t := libghostty.Terminal.new(cols: 40, rows: 5)!
	defer { t.free() }
	t.vt_write_string('Hello, \x1b[1;32mworld\x1b[0m!\r\n' + // bold green "world"
	'\x1b[4munderlined\x1b[0m text\r\n' + // underlined text
	'\x1b[38;2;255;128;0morange\x1b[0m on \x1b[44mblue\x1b[0m') // 24-bit fg, palette bg

	// The render state captures everything needed to draw one frame.
	mut rs := libghostty.RenderState.new()!
	defer { rs.free() }
	rs.update(t)!

	println('The program printed "Hello, world!" (world in bold green), underlined')
	println('text, and orange text on a blue background.')
	colors := rs.colors()!
	println('\nThe render state says the default colors are ${colors.foreground.hex()} text on')
	println('${colors.background.hex()}, and the cursor is:')
	cursor := rs.cursor()!
	if cursor.visible && cursor.viewport_has_value {
		println('  at column ${cursor.viewport_x}, row ${cursor.viewport_y}, drawn as a ${cursor.visual_style}')
	}
	println('\nEach row redrawn from its cells, with every color resolved to RGB:')

	// Redraw only what changed: rows report whether they are dirty, and are
	// marked clean once drawn. Cells come with colors already resolved.
	for row in rs.rows()! {
		if !row.dirty {
			continue
		}
		// Collect the cells, then drop trailing blanks so the line ends with
		// the last character (or background) that is actually drawn.
		mut cells := []libghostty.RenderCell{}
		for cell in row.cells()! {
			cells << cell
		}
		for cells.len > 0 && cells.last().text == '' && cells.last().bg == none {
			cells.pop()
		}
		row.mark_clean()! // the row's cells are read: it counts as drawn
		if cells.len == 0 {
			continue // an empty row: nothing to draw
		}
		mut line := '  row ${row.y}: '
		for cell in cells {
			fg := cell.fg
			line += '\x1b[38;2;${fg.r};${fg.g};${fg.b}m'
			if bg := cell.bg {
				line += '\x1b[48;2;${bg.r};${bg.g};${bg.b}m'
			}
			if cell.style.bold() {
				line += '\x1b[1m'
			}
			if cell.style.underline() != .none {
				line += '\x1b[4m'
			}
			line += (if cell.text == '' { ' ' } else { cell.text }) + '\x1b[0m'
		}
		println(line)
	}
}
