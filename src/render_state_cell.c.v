module libghostty

// Render-state row cells iterator (`render.h`, cells section).

fn C.ghostty_render_state_row_cells_new(allocator &C.GhosttyAllocator, out_cells &&C.GhosttyRenderStateRowCellsImpl) i32
fn C.ghostty_render_state_row_cells_next(cells &C.GhosttyRenderStateRowCellsImpl) bool
fn C.ghostty_render_state_row_cells_select(cells &C.GhosttyRenderStateRowCellsImpl, x u16) i32
fn C.ghostty_render_state_row_cells_get(cells &C.GhosttyRenderStateRowCellsImpl, data i32, out voidptr) i32
fn C.ghostty_render_state_row_cells_get_multi(cells &C.GhosttyRenderStateRowCellsImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32
fn C.ghostty_render_state_row_cells_free(cells &C.GhosttyRenderStateRowCellsImpl)

// RowCellsData identifies a data field for render state cell
// queries (`GhosttyRenderStateRowCellsData`). Each comment ends with the C
// output type.
pub enum RowCellsData as i32 {
	// invalid is an invalid / sentinel value.
	invalid = 0
	// raw is the raw cell value (`GhosttyCell`, u64).
	raw = 1
	// style is the style for the current cell (`C.GhosttyStyle`).
	style = 2
	// graphemes_len is the total number of grapheme codepoints including the
	// base codepoint (u32). It is 0 if the cell has no text.
	graphemes_len = 3
	// graphemes_buf copies the cell's codepoints into a caller-provided
	// buffer (`C.GhosttyCodepointBuffer`).
	graphemes_buf = 4
	// bg_color is the resolved background color of the cell (`C.GhosttyColorRgb`).
	bg_color = 5
	// fg_color is the resolved foreground color of the cell (`C.GhosttyColorRgb`).
	fg_color = 6
	// selected is whether the cell is within the current selection (bool).
	selected = 7
	// has_styling is whether the cell has any explicit styling (bool).
	has_styling = 8
	// graphemes_utf8 encodes the cell's grapheme cluster as UTF-8 into a
	// caller-provided buffer (`C.GhosttyBuffer`).
	graphemes_utf8 = 9
}

// CellStyle is a reusable, resolved style snapshot for the current
// render-state cell. It flattens the style, foreground color, background
// color and has-styling queries into one value for hot render paths.
pub struct CellStyle {
pub mut:
	// foreground is the resolved foreground color when has_foreground is true.
	foreground ColorRGB
	// background is the resolved background color when has_background is true.
	background ColorRGB
	// has_foreground reports whether foreground contains a resolved color.
	// When false, the renderer should use its default foreground.
	has_foreground bool
	// has_background reports whether background contains a resolved color.
	// When false, the renderer should use its default background.
	has_background bool
	// has_styling reports whether the cell has any explicit non-default styling.
	has_styling bool
	// bold reports whether bold text is set.
	bold bool
	// faint reports whether faint/dim text is set.
	faint bool
	// italic reports whether italic text is set.
	italic bool
	// underline reports whether any underline style is set.
	underline bool
	// strikethrough reports whether strikethrough text is set.
	strikethrough bool
	// inverse reports whether inverse video is set.
	inverse bool
}

// RowCellsConfig configures `RowCells.new`.
@[params]
pub struct RowCellsConfig {
pub:
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// RowCells iterates over the cells of a render-state row. Create
// one with `RowCells.new`, populate it via
// `RowIterator.cells`, then advance with `next` (or jump with
// `select_col`) and read data with the getter methods.
//
// A single instance can be reused across rows to avoid repeated allocation.
// The cells view is only valid until the next `RenderState.update`.
// Extracted cells, styles, colors and graphemes are copies and may be
// retained.
@[heap; noinit]
pub struct RowCells {
mut:
	ptr &C.GhosttyRenderStateRowCellsImpl = unsafe { nil }
	// allocator keeps a custom allocator reachable by the V GC: libghostty
	// stores the pointer without copying it and uses it until free().
	allocator &C.GhosttyAllocator = unsafe { nil }
	// fills counts how often `RowIterator.cells` refilled it, so a `Cells`
	// iteration can tell that another one took it over.
	fills u64
}

// RowCells.new creates a new row cells instance. It is empty
// until populated via `RowIterator.cells`.
pub fn RowCells.new(cfg RowCellsConfig) !&RowCells {
	mut rc := &RowCells{
		allocator: cfg.allocator
	}
	check(C.ghostty_render_state_row_cells_new(cfg.allocator, &rc.ptr))!
	return rc
}

// free releases the row cells instance. It is safe to call more than once.
pub fn (mut rc RowCells) free() {
	if !isnil(rc.ptr) {
		C.ghostty_render_state_row_cells_free(rc.ptr)
		rc.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyRenderStateRowCells` handle for direct
// C calls.
pub fn (rc &RowCells) raw() &C.GhosttyRenderStateRowCellsImpl {
	return rc.ptr
}

// next advances to the next cell and reports whether cell data is
// available. It returns false when there are no more cells.
pub fn (mut rc RowCells) next() bool {
	return C.ghostty_render_state_row_cells_next(rc.ptr)
}

// select_col positions the iterator at column `x` (0-based) so that subsequent
// reads return data for that cell.
pub fn (mut rc RowCells) select_col(x u16) ! {
	check(C.ghostty_render_state_row_cells_select(rc.ptr, x))!
}

// get_multi queries several cell data fields in one call. This is a
// low-level function; prefer the typed getters for normal use.
//
// Each element of `values` must point to a variable whose type matches the C
// output type documented on `RowCellsData` for the matching key.
//
// ```v
// mut n := u32(0)
// mut styled := false
// rc.get_multi([.graphemes_len, .has_styling], [voidptr(&n), voidptr(&styled)])!
// ```
pub fn (rc &RowCells) get_multi(keys []RowCellsData, values []voidptr) ! {
	if !multi_args(keys.len, values.len)! {
		return
	}
	check(C.ghostty_render_state_row_cells_get_multi(rc.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), unsafe { nil }))!
}

// raw_cell returns the raw cell value for the current position. Query it
// with the `Cell` wrapper (screen.c.v), like cells obtained from a grid ref.
pub fn (rc &RowCells) raw_cell() !CellRaw {
	mut v := u64(0)
	rc.get(.raw, &v)!
	return CellRaw(v)
}

// style returns the style for the current cell (the default style for cells
// without explicit styling).
pub fn (rc &RowCells) style() !Style {
	mut s := Style{}
	rc.get(.style, &s.raw)!
	return s
}

// style_into fills `dst` with the resolved style snapshot for the current
// cell. It is the allocation-free form of querying `style`, `fg_color`,
// `bg_color` and `has_styling` separately. If it fails, `dst` is unchanged.
pub fn (rc &RowCells) style_into(mut dst CellStyle) ! {
	mut out := CellStyle{}
	out.has_styling = rc.has_styling()!
	if out.has_styling {
		s := rc.style()!
		out.bold = s.bold()
		out.faint = s.faint()
		out.italic = s.italic()
		out.underline = s.underline() != .none
		out.strikethrough = s.strikethrough()
		out.inverse = s.inverse()
	}
	mut c := C.GhosttyColorRgb{}
	if rc.get_opt(.fg_color, &c)! {
		out.has_foreground = true
		out.foreground = c.to_v()
	}
	if rc.get_opt(.bg_color, &c)! {
		out.has_background = true
		out.background = c.to_v()
	}
	dst = out
}

// render_style returns the resolved style snapshot for the current cell.
// See `style_into`.
pub fn (rc &RowCells) render_style() !CellStyle {
	mut out := CellStyle{}
	rc.style_into(mut out)!
	return out
}

// graphemes_len returns the number of codepoints in the current cell,
// including the base codepoint. It is 0 if the cell has no text.
pub fn (rc &RowCells) graphemes_len() !u32 {
	mut v := u32(0)
	rc.get(.graphemes_len, &v)!
	return v
}

// graphemes returns the full grapheme cluster codepoints of the current
// cell: the base codepoint first, followed by any extra codepoints. It
// returns an empty array if the cell has no text.
pub fn (rc &RowCells) graphemes() ![]u32 {
	mut out := []u32{}
	rc.graphemes_into(mut out)!
	return out
}

// graphemes_into appends the current cell's grapheme codepoints to `dst`.
// Spare capacity in `dst` is written in place, so passing a reused buffer
// (after `dst.clear()`) avoids allocating. If the cell has no text, `dst` is
// unchanged.
pub fn (rc &RowCells) graphemes_into(mut dst []u32) ! {
	mut buf := C.GhosttyCodepointBuffer{
		ptr: unsafe { nil }
		cap: uint(dst.cap - dst.len)
	}
	if buf.cap > 0 {
		buf.ptr = unsafe { &u32(dst.data) + dst.len }
	}
	r := C.ghostty_render_state_row_cells_get(rc.ptr, i32(RowCellsData.graphemes_buf),
		&buf)
	if r == i32(Result.success) {
		unsafe {
			dst.len += int(buf.len)
		}
		return
	}
	if r != i32(Result.out_of_space) {
		check(r)!
	}
	// The cluster didn't fit: read it into a buffer of the reported size.
	mut tmp := []u32{len: int(buf.len)}
	buf = C.GhosttyCodepointBuffer{
		ptr: tmp.data
		cap: uint(tmp.len)
	}
	check(C.ghostty_render_state_row_cells_get(rc.ptr, i32(RowCellsData.graphemes_buf),
		&buf))!
	dst << tmp[..int(buf.len)]
}

// append_graphemes appends the current cell's grapheme cluster, encoded as
// UTF-8, to `dst`. If the cell has no text, `dst` is unchanged. Spare
// capacity in `dst` is written in place.
pub fn (rc &RowCells) append_graphemes(mut dst []u8) ! {
	for _ in 0 .. 2 {
		mut buf := C.GhosttyBuffer{
			ptr: unsafe { nil }
			cap: uint(dst.cap - dst.len)
		}
		if buf.cap > 0 {
			buf.ptr = unsafe { &u8(dst.data) + dst.len }
		}
		r := C.ghostty_render_state_row_cells_get(rc.ptr, i32(RowCellsData.graphemes_utf8),
			&buf)
		if r == i32(Result.success) {
			unsafe {
				dst.len += int(buf.len)
			}
			return
		}
		if r != i32(Result.out_of_space) || int(buf.len) <= dst.cap - dst.len {
			check(r)!
			return
		}
		// Grow so the cluster fits, then retry.
		mut new_cap := dst.cap * 2
		if new_cap < 64 {
			new_cap = 64
		}
		if new_cap < dst.len + int(buf.len) {
			new_cap = dst.len + int(buf.len)
		}
		unsafe { dst.grow_cap(new_cap - dst.cap) }
	}
	return GhosttyError{
		result: .out_of_space
	}
}

// graphemes_string returns the current cell's grapheme cluster as a UTF-8
// string, or '' if the cell has no text.
pub fn (rc &RowCells) graphemes_string() !string {
	mut buf := []u8{cap: 16}
	rc.append_graphemes(mut buf)!
	return buf.bytestr()
}

// bg_color returns the resolved background color of the current cell, or
// none when the cell has no background color of its own (draw it with the
// default background, e.g. `RenderState.colors().background`).
pub fn (rc &RowCells) bg_color() ?ColorRGB {
	return rc.color_opt(.bg_color, @METHOD)
}

// fg_color returns the resolved foreground color of the current cell, or
// none when the cell has no foreground color of its own (use the default
// foreground). Bold color handling is not applied.
pub fn (rc &RowCells) fg_color() ?ColorRGB {
	return rc.color_opt(.fg_color, @METHOD)
}

// selected reports whether the current cell is contained within the
// terminal selection that was current when the render state was updated.
// Rendering policy for selected cells is left to the caller.
pub fn (rc &RowCells) selected() !bool {
	mut v := false
	rc.get(.selected, &v)!
	return v
}

// has_styling reports whether the current cell has any explicit styling.
// It avoids materializing the full style when a renderer only needs to know
// whether fetching it is necessary.
pub fn (rc &RowCells) has_styling() !bool {
	mut v := false
	rc.get(.has_styling, &v)!
	return v
}

@[inline]
fn (rc &RowCells) get(data RowCellsData, out voidptr) ! {
	check(C.ghostty_render_state_row_cells_get(rc.ptr, i32(data), out))!
}

// get_opt is `get` for keys that may have no value: it returns false for
// GHOSTTY_NO_VALUE and an error for any other failure.
fn (rc &RowCells) get_opt(data RowCellsData, out voidptr) !bool {
	r := C.ghostty_render_state_row_cells_get(rc.ptr, i32(data), out)
	if r == i32(Result.no_value) {
		return false
	}
	check(r)!
	return true
}

// color_opt is a `?ColorRGB` getter: `none` when the cell has no such color.
fn (rc &RowCells) color_opt(data RowCellsData, context string) ?ColorRGB {
	mut v := C.GhosttyColorRgb{}
	rc.get(data, &v) or {
		expect_no_value(err, context)
		return none
	}
	return v.to_v()
}
