module libghostty

// Render-state row iterator (`render.h`, rows section).

@[typedef]
struct C.GhosttyRenderStateRowId {
pub mut:
	bits [2]u64
}

@[typedef]
struct C.GhosttyRenderStateRowSelection {
pub mut:
	size    uint
	start_x u16
	end_x   u16
}

fn C.ghostty_render_state_row_iterator_new(allocator &C.GhosttyAllocator, out_iterator &&C.GhosttyRenderStateRowIteratorImpl) i32
fn C.ghostty_render_state_row_iterator_free(iterator &C.GhosttyRenderStateRowIteratorImpl)
fn C.ghostty_render_state_row_iterator_next(iterator &C.GhosttyRenderStateRowIteratorImpl) bool
fn C.ghostty_render_state_row_iterator_next_dirty(iterator &C.GhosttyRenderStateRowIteratorImpl, out_y &u16) bool
fn C.ghostty_render_state_row_get(iterator &C.GhosttyRenderStateRowIteratorImpl, data i32, out voidptr) i32
fn C.ghostty_render_state_row_get_multi(iterator &C.GhosttyRenderStateRowIteratorImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32
fn C.ghostty_render_state_row_set(iterator &C.GhosttyRenderStateRowIteratorImpl, option i32, value voidptr) i32

// RenderRowData identifies a data field for render state row queries
// (`GhosttyRenderStateRowData`). Each comment ends with the C output type.
pub enum RenderRowData as i32 {
	// invalid is an invalid / sentinel value.
	invalid = 0
	// dirty is whether the current row is dirty (bool).
	dirty = 1
	// raw is the raw row value (`GhosttyRow`, u64).
	raw = 2
	// cells populates a pre-allocated row cells instance
	// (`&C.GhosttyRenderStateRowCellsImpl`).
	cells = 3
	// selection is the row-local selected cell range
	// (`C.GhosttyRenderStateRowSelection`, sized).
	selection = 4
	// cells_raw is a borrowed view of all packed cell values in the current
	// row (`GhosttyCellsView`: a `&u64` pointer followed by a `size_t` length).
	cells_raw = 5
	// viewport_y is the signed viewport-relative row position (i32).
	viewport_y = 6
	// id is the stable row identity (`C.GhosttyRenderStateRowId`).
	id = 7
}

// RowOption identifies a settable row option
// (`GhosttyRenderStateRowOption`).
pub enum RowOption as i32 {
	// invalid is not a real option.
	invalid = 0
	// dirty sets the dirty state for the current row (bool).
	dirty = 1
}

// RowSelection is the row-local selected cell range
// (`GhosttyRenderStateRowSelection`). Both ends are inclusive.
pub struct RowSelection {
pub:
	// start_x is the start column of the row-local selection range, inclusive.
	start_x u16
	// end_x is the end column of the row-local selection range, inclusive.
	end_x u16
}

// RowIteratorConfig configures `RowIterator.new`.
@[params]
pub struct RowIteratorConfig {
pub:
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// RowID identifies a row across render state updates, even when
// scrolling moves the row to a different position (`GhosttyRenderStateRowId`).
// It supports equality comparisons and can be used as a map key via `str()`.
// The zero value is not a valid ID.
//
// A renderer can use an ID to cache work for a row. Reuse a cached result
// only if the ID appears in the new update and `RowIterator.dirty`
// is false. Discard entries for IDs that no longer appear. IDs are never
// reused for a different row.
pub struct RowID {
pub:
	bits [2]u64
}

// is_valid reports whether the ID is not the zero ("no row") value.
pub fn (id RowID) is_valid() bool {
	return id.bits[0] != 0 || id.bits[1] != 0
}

// str returns a stable textual form of the ID, usable as a map key.
pub fn (id RowID) str() string {
	return '${id.bits[0]:016x}${id.bits[1]:016x}'
}

// RowIterator iterates over rows in a render state. Create one
// with `RowIterator.new`, populate it via
// `RenderState.row_iterator`, then advance with `next` and read data with
// the getter methods.
//
// The iterator's current position is only valid as long as the underlying
// render state is not updated. Extracted values (`RowRaw`, selections, IDs,
// text) are copies and may be retained after the iterator becomes invalid.
@[heap; noinit]
pub struct RowIterator {
mut:
	ptr &C.GhosttyRenderStateRowIteratorImpl = unsafe { nil }
	// allocator keeps a custom allocator reachable by the V GC: libghostty
	// stores the pointer without copying it and uses it until free().
	allocator &C.GhosttyAllocator = unsafe { nil }
	// moves counts how often the iterator moved or was refilled, so a
	// `RenderRow` can tell that it is no longer the current row.
	moves u64
}

// RowIterator.new creates a new row iterator. It is empty
// until populated via `RenderState.row_iterator`.
pub fn RowIterator.new(cfg RowIteratorConfig) !&RowIterator {
	mut ri := &RowIterator{
		allocator: cfg.allocator
	}
	check(C.ghostty_render_state_row_iterator_new(cfg.allocator, &ri.ptr))!
	return ri
}

// free releases the row iterator. It is safe to call more than once.
pub fn (mut ri RowIterator) free() {
	if !isnil(ri.ptr) {
		C.ghostty_render_state_row_iterator_free(ri.ptr)
		ri.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyRenderStateRowIterator` handle for
// direct C calls.
pub fn (ri &RowIterator) raw() &C.GhosttyRenderStateRowIteratorImpl {
	return ri.ptr
}

// next advances to the next row and reports whether row data is available.
// It returns false when no rows remain. Rows are visited from top to bottom,
// including any overscan rows. Use `viewport_y` to position the current row
// relative to the viewport.
pub fn (mut ri RowIterator) next() bool {
	ri.moves++
	return C.ghostty_render_state_row_iterator_next(ri.ptr)
}

// next_dirty advances to the next row that requires a redraw and returns its
// index, or none when no such rows remain.
//
// The index counts from the first captured row, including overscan. Without
// overscan, it equals the row's position in the viewport. With overscan, use
// `viewport_y` to position the row instead.
//
// When the entire render state is dirty, next_dirty visits every remaining
// row. Otherwise it skips clean rows. It does not clear any dirty flags.
pub fn (mut ri RowIterator) next_dirty() ?u16 {
	ri.moves++
	mut y := u16(0)
	if !C.ghostty_render_state_row_iterator_next_dirty(ri.ptr, &y) {
		return none
	}
	return y
}

// get_multi queries several row data fields in one call. This is a low-level
// function; prefer the typed getters for normal use.
//
// Each element of `values` must point to a variable whose type matches the C
// output type documented on `RenderRowData` for the matching key.
//
// ```v
// mut dirty := false
// mut y := i32(0)
// ri.get_multi([.dirty, .viewport_y], [voidptr(&dirty), voidptr(&y)])!
// ```
pub fn (ri &RowIterator) get_multi(keys []RenderRowData, values []voidptr) ! {
	if !multi_args(keys.len, values.len)! {
		return
	}
	check(C.ghostty_render_state_row_get_multi(ri.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), unsafe { nil }))!
}

// dirty reports whether the current row is dirty and requires a redraw.
pub fn (ri &RowIterator) dirty() !bool {
	mut v := false
	ri.get(.dirty, &v)!
	return v
}

// set_dirty sets the dirty state for the current row.
pub fn (mut ri RowIterator) set_dirty(dirty bool) ! {
	v := dirty
	check(C.ghostty_render_state_row_set(ri.ptr, i32(RowOption.dirty), &v))!
}

// viewport_y returns the current row's position relative to the top of the
// viewport. The first visible row is zero. Overscan rows above the viewport
// have negative positions; those below it start at `RenderState.row_count()`.
pub fn (ri &RowIterator) viewport_y() !i32 {
	mut v := i32(0)
	ri.get(.viewport_y, &v)!
	return v
}

// id returns the current row's identity. The value can be kept after the
// iterator advances or the render state is updated. See `RowID`.
pub fn (ri &RowIterator) id() !RowID {
	mut v := C.GhosttyRenderStateRowId{}
	ri.get(.id, &v)!
	return RowID{
		bits: v.bits
	}
}

// raw_row returns the raw row value for the current iterator position. Query
// it with the `Row` wrapper (screen.c.v), like rows obtained from a grid ref.
pub fn (ri &RowIterator) raw_row() !RowRaw {
	mut v := u64(0)
	ri.get(.raw, &v)!
	return RowRaw(v)
}

// selection returns the row-local selected cell range for the current row,
// or none when the row does not intersect the terminal's selection at the
// time the render state was updated (or the row cannot be read).
pub fn (ri &RowIterator) selection() ?RowSelection {
	mut v := C.GhosttyRenderStateRowSelection{
		size: sizeof(C.GhosttyRenderStateRowSelection)
	}
	ri.get(.selection, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return RowSelection{
		start_x: v.start_x
		end_x:   v.end_x
	}
}

// cells populates a pre-allocated row cells instance with cell data for the
// current row. The cells instance can then be advanced with `next` or
// positioned with `select_col`.
//
// The cells instance can be reused across rows. RenderCell data is only valid
// until the next `RenderState.update`.
pub fn (ri &RowIterator) cells(mut rc RowCells) ! {
	rc.fills++
	ri.get(.cells, &rc.ptr)!
}

// cells_raw returns a copy of the packed cell values of the current row, one
// per column. It is the bulk alternative to iterating cells one at a time;
// decode the values with the `Cell` wrapper (screen.c.v).
pub fn (ri &RowIterator) cells_raw() ![]CellRaw {
	mut cv := C.GhosttyCellsView{}
	ri.get(.cells_raw, &cv)!
	view := cv.to_v()
	if view.len == 0 || isnil(view.ptr) {
		return []CellRaw{}
	}
	mut out := []CellRaw{len: view.len}
	unsafe { vmemcpy(out.data, view.ptr, view.len * int(sizeof(u64))) }
	return out
}

// append_text appends the text of the current row to `dst` as UTF-8. Any
// existing content in `dst` is kept.
//
// The text follows what the row shows on screen:
// - Empty cells between characters become spaces.
// - Empty cells at the end of the row are left out. Spaces the program
//   actually printed are text and are kept, even at the end of the row.
// - A wide character, such as a CJK character or most emoji, appears once
//   even though it covers two cells.
// - A character made of several code points, such as an emoji with a skin
//   tone modifier, is kept whole.
//
// No newline is added. When the terminal wraps a long line onto several
// rows, each row is returned separately.
//
// `rc` is working storage: append_text loads the current row into it and
// leaves it at an unspecified cell. One `rc` can be reused for every row.
pub fn (ri &RowIterator) append_text(mut dst []u8, mut rc RowCells) ! {
	ri.cells(mut rc)!
	mut blanks := 0
	for rc.next() {
		if rc.graphemes_len()! > 0 {
			for _ in 0 .. blanks {
				dst << ` `
			}
			blanks = 0
			rc.append_graphemes(mut dst)!
			continue
		}
		// An empty cell adds to the pending run of spaces, unless it is a
		// spacer cell (the second half of a wide character, or the leftover
		// cell where a wide character didn't fit at the end of a row).
		wide := Cell{u64(rc.raw_cell()!)}.wide()!
		if wide != .spacer_tail && wide != .spacer_head {
			blanks++
		}
	}
}

// text returns the text of the current row as a string. See `append_text`.
pub fn (ri &RowIterator) text(mut rc RowCells) !string {
	mut buf := []u8{cap: 128}
	ri.append_text(mut buf, mut rc)!
	return buf.bytestr()
}

@[inline]
fn (ri &RowIterator) get(data RenderRowData, out voidptr) ! {
	check(C.ghostty_render_state_row_get(ri.ptr, i32(data), out))!
}
