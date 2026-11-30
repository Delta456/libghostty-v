// grid_traverse: read a terminal's screen cell by cell with grid references,
// the way a renderer or screen reader would: each cell's text and style, and
// whether a row wraps onto the next. A V port of ghostty's
// example/c-vt-grid-traverse.
//
// ```sh
// make run-grid-traverse
// ```
module main

import libghostty { Terminal }

const cols = 10
const rows = 5

fn main() {
	mut t := Terminal.new(cols: cols, rows: rows)!
	defer { t.free() }
	println('The program printed "Hello!", "World", "Bold" in bold, and a line')
	println('too long for ${cols} columns:')
	t.vt_write_string('Hello!\r\nWorld\r\n\x1b[1mBold\x1b[0m\r\nthis wraps around')

	println('\n1. The grid, read cell by cell (. is an empty cell)')
	for y in 0 .. rows {
		show_row(t, u32(y))!
	}

	println('\n2. One cell up close: row 2, column 0')
	cell_details(t, 0, 2)!
}

// show_row prints one row's cells, and what the row's first cell and the row
// itself say about style and wrapping.
fn show_row(t &Terminal, y u32) ! {
	mut text := ''
	for x in 0 .. cols {
		ref := t.grid_ref(libghostty.point_active(u16(x), y))!
		cell_text := ref.text()!
		text += if cell_text == '' { '.' } else { cell_text }
	}
	first := t.grid_ref(libghostty.point_active(0, y))!
	mut notes := []string{}
	if first.style()!.bold() {
		notes << 'bold'
	}
	row := first.row()!
	if row.wrap()! {
		notes << 'wraps onto the next row'
	}
	if row.wrap_continuation()! {
		notes << 'continues the row above'
	}
	println('  row ${y}  ${text}  ${notes.join(', ')}'.trim_right(' '))
}

// cell_details prints what a grid reference knows about one cell.
fn cell_details(t &Terminal, x u16, y u32) ! {
	ref := t.grid_ref(libghostty.point_active(x, y))!
	cell := ref.cell()!
	codepoint := cell.codepoint()!
	println('  text: "${ref.text()!}" (codepoint U+${codepoint:04X})')
	println('  bold: ${ref.style()!.bold()}')
	println('  has its own style: ${cell.has_styling()!}')
	println('  is part of a link: ${cell.has_hyperlink()!}')
}
