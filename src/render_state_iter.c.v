module libghostty

// Iterating a render state the convenient way (`render.h`): `rows()` and
// `RenderRow.cells()` yield rows and cells with everything resolved, built on
// the reusable `RowIterator` / `RowCells` handles in render_state_row.c.v
// and render_state_cell.c.v.

// RenderCell is one cell of a row, with its colors already resolved against the
// render state's palette and defaults.
pub struct RenderCell {
pub:
	// x is the cell's column (0 = left).
	x int
	// text is the cell's grapheme cluster as UTF-8, or '' for an empty cell.
	text string
	// style holds the cell's attributes (bold, italic, underline, …).
	style Style
	// fg is the foreground color: the cell's own, else the default
	// foreground. Reverse video (`style.inverse()`) is not applied.
	fg ColorRGB
	// bg is the cell's own background color, or none for the default
	// background (`RenderColors.background`).
	bg ?ColorRGB
	// selected reports whether the cell is inside the terminal selection.
	selected bool
}

// V-native iteration over a render state:
//
// ```v
// rs.update(t)!
// for row in rs.rows()! {
//     for cell in row.cells()! {
//         draw(row.y, cell.x, cell.text, cell.fg, cell.bg, cell.style)
//     }
// }
// ```
//
// The iterators reuse C iterator objects owned by the render state, so a
// frame allocates nothing beyond the cell values themselves. Only one
// iteration can be active per render state at a time, and a `RenderRow` is
// usable only while it is the current row: its methods return an error once
// the loop has moved on (so collect what you need from a row before the next
// one, rather than keeping rows in an array). The same holds for the
// iterations themselves: a `Rows` or `Cells` iteration panics when it is
// advanced after an `update`, a new `rows()`, or (for cells) the next row or
// another `cells()` or `text()` call has taken over its C iterator.
// For zero-allocation renderers there is the lower-level `RowIterator` /
// `RowCells` API (see `RowIterator.new`).

// Rows iterates the rows of a render state's viewport, top to bottom (plus
// the overscan rows around it, if any). Get one with `RenderState.rows()`.
pub struct Rows {
mut:
	it     &RowIterator = unsafe { nil }
	rc     &RowCells    = unsafe { nil }
	colors RenderColors
	// move is the iterator's move count after this iteration last used it.
	move u64
}

// next advances to the next row; `for row in rs.rows()! { /* … */ }` calls it.
// It panics when the render state was updated, or `rows()` called again,
// since this iteration started: the rows it would yield are gone.
pub fn (mut r Rows) next() ?RenderRow {
	if r.it.moves != r.move {
		panic('libghostty: Rows.next: the render state was updated or iterated again since this iteration started; call rows() again')
	}
	more := r.it.next()
	r.move = r.it.moves
	if !more {
		return none
	}
	return RenderRow{
		it:     r.it
		rc:     r.rc
		colors: r.colors
		move:   r.it.moves
		y:      int(r.it.viewport_y() or { 0 })
		dirty:  r.it.dirty() or { false }
	}
}

// RenderRow is one viewport row, yielded by `Rows`.
pub struct RenderRow {
	it     &RowIterator = unsafe { nil }
	rc     &RowCells    = unsafe { nil }
	colors RenderColors
	// move is the iterator's move count when this row was current.
	move u64
pub:
	// y is the row's position in the viewport (0 = top). With overscan, rows
	// outside the viewport are included too, with y below 0 or past the last
	// viewport row.
	y int
	// dirty reports whether the row changed since it was last marked clean.
	dirty bool
}

// cells starts iterating this row's cells.
pub fn (r RenderRow) cells() !Cells {
	r.check_current(@METHOD)!
	mut rc := unsafe { r.rc }
	r.it.cells(mut rc)!
	return Cells{
		it:     r.it
		rc:     r.rc
		colors: r.colors
		move:   r.move
		fill:   rc.fills
	}
}

// text returns the row's text as UTF-8. Cells nothing was written to at the
// end of the row are left out; spaces the program printed are kept.
pub fn (r RenderRow) text() !string {
	r.check_current(@METHOD)!
	mut rc := unsafe { r.rc }
	return r.it.text(mut rc)!
}

// mark_clean marks the row as drawn, so it is not reported dirty again
// until it changes. Call it while the row is current.
pub fn (r RenderRow) mark_clean() ! {
	r.check_current(@METHOD)!
	mut it := unsafe { r.it }
	it.set_dirty(false)!
}

// check_current fails once the row iterator has moved past this row: the
// shared C iterator would otherwise answer for whichever row it is on now.
fn (r RenderRow) check_current(context string) ! {
	if isnil(r.it) || r.it.moves != r.move {
		return error('libghostty: ${context}: the row is no longer current; use a row before moving to the next one')
	}
}

// Cells iterates the cells of a row, left to right. Get one with
// `RenderRow.cells()`.
pub struct Cells {
mut:
	it     &RowIterator = unsafe { nil }
	rc     &RowCells    = unsafe { nil }
	colors RenderColors
	x      int
	// move and fill are the row iterator's move count and the cells handle's
	// fill count when this iteration started.
	move u64
	fill u64
}

// next advances to the next cell; `for cell in row.cells()! { /* … */ }` calls it.
// It panics once its row is no longer current, or `cells()` or `text()` was
// called again: the shared C iterator would answer for another row, or start
// this one over.
pub fn (mut c Cells) next() ?RenderCell {
	if c.it.moves != c.move || c.rc.fills != c.fill {
		panic("libghostty: Cells.next: the row is no longer current, or cells() or text() was called again; finish a row's cells before moving on")
	}
	if !c.rc.next() {
		return none
	}
	cell := RenderCell{
		x:        c.x
		text:     c.rc.graphemes_string() or { '' }
		style:    c.rc.style() or { default_style() }
		fg:       c.rc.fg_color() or { c.colors.foreground }
		bg:       c.rc.bg_color()
		selected: c.rc.selected() or { false }
	}
	c.x++
	return cell
}

// rows starts iterating the viewport rows captured by the last `update`.
pub fn (mut rs RenderState) rows() !Rows {
	if isnil(rs.iter_rows) {
		rs.iter_rows = RowIterator.new(allocator: rs.allocator)!
	}
	if isnil(rs.iter_cells) {
		rs.iter_cells = RowCells.new(allocator: rs.allocator)!
	}
	mut it := rs.iter_rows
	rs.row_iterator(mut it)!
	return Rows{
		it:     rs.iter_rows
		rc:     rs.iter_cells
		colors: rs.colors()!
		move:   it.moves
	}
}
