module libghostty

// Grid references (`grid_ref.h`), plus the `terminal.h` grid access
// functions that produce and resolve them.

@[typedef]
struct C.GhosttyGridRef {
pub mut:
	node voidptr
	x    u16
	y    u16
}

fn C.ghostty_grid_ref_cell(ref &C.GhosttyGridRef, out_cell &u64) i32

fn C.ghostty_grid_ref_row(ref &C.GhosttyGridRef, out_row &u64) i32

fn C.ghostty_grid_ref_graphemes(ref &C.GhosttyGridRef, buf &u32, buf_len uint, out_written &uint) i32

fn C.ghostty_grid_ref_hyperlink_uri(ref &C.GhosttyGridRef, buf &u8, buf_len uint, out_written &uint) i32

fn C.ghostty_grid_ref_style(ref &C.GhosttyGridRef, out_style &C.GhosttyStyle) i32

// From terminal.h ("Grid Access").
fn C.ghostty_terminal_grid_ref(terminal &C.GhosttyTerminalImpl, point C.GhosttyPoint, out_ref &C.GhosttyGridRef) i32

fn C.ghostty_terminal_grid_ref_track(terminal &C.GhosttyTerminalImpl, point C.GhosttyPoint, out_ref &&C.GhosttyTrackedGridRefImpl) i32

fn C.ghostty_terminal_point_from_grid_ref(terminal &C.GhosttyTerminalImpl, ref &C.GhosttyGridRef, tag i32, out &C.GhosttyPointCoordinate) i32

// GridRef is a resolved reference to a specific cell position in the
// terminal's internal page structure. Obtain one from `Terminal.grid_ref`,
// then extract cell or row data from it.
//
// A GridRef is a borrowed view into terminal internals, so callers must use
// it under the same serialized access that protects the owning terminal.
// Any later terminal operation (writing VT data, resizing, resetting, …) may
// invalidate it, even if it looks unrelated, so read and cache what you need
// immediately. Stale references cannot be detected. Values returned by its
// getter methods are copied snapshots and may be retained. Use a
// `TrackedGridRef` to follow a cell across mutations.
pub struct GridRef {
pub mut:
	raw C.GhosttyGridRef
}

// is_valid reports whether the reference points at a cell (non-nil node).
// A zero GridRef is not valid and its getters return `.invalid_value`.
pub fn (r GridRef) is_valid() bool {
	return !isnil(r.raw.node)
}

// cell returns the cell at the grid reference's position.
pub fn (r GridRef) cell() !Cell {
	mut c := u64(0)
	check(C.ghostty_grid_ref_cell(&r.raw, &c))!
	return Cell{
		raw: c
	}
}

// row returns the row at the grid reference's position.
pub fn (r GridRef) row() !Row {
	mut v := u64(0)
	check(C.ghostty_grid_ref_row(&r.raw, &v))!
	return Row{
		raw: v
	}
}

// graphemes returns the full grapheme cluster codepoints (the primary
// codepoint followed by any combining codepoints) of the cell at the grid
// reference's position. It returns an empty array if the cell has no text.
pub fn (r GridRef) graphemes() ![]u32 {
	mut buf := []u32{len: 8}
	for _ in 0 .. 4 {
		mut written := uint(0)
		res := C.ghostty_grid_ref_graphemes(&r.raw, buf.data, uint(buf.len), &written)
		if res == i32(Result.out_of_space) {
			buf = []u32{len: int(written)}
			continue
		}
		check(res)!
		return buf[..int(written)].clone()
	}
	return GhosttyError{
		result: .out_of_space
	}
}

// text returns the grapheme cluster of the cell as a UTF-8 string
// (empty if the cell has no text).
pub fn (r GridRef) text() !string {
	return r.graphemes()!.map(rune(it)).string()
}

// hyperlink_uri returns the OSC 8 hyperlink URI of the cell at the grid
// reference's position, or '' if the cell has no hyperlink. An invalid
// reference returns an error with `.invalid_value`.
pub fn (r GridRef) hyperlink_uri() !string {
	ptr := &r.raw
	bytes := encode_with_buf(128, fn [ptr] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_grid_ref_hyperlink_uri(ptr, buf, cap, written)
	})!
	return bytes.bytestr()
}

// style returns the style of the cell at the grid reference's position.
pub fn (r GridRef) style() !Style {
	mut s := Style{}
	check(C.ghostty_grid_ref_style(&r.raw, &s.raw))!
	return s
}

// grid_ref resolves a point in the terminal grid to a grid reference. The
// returned GridRef is borrowed from terminal internals and should be used
// immediately; any later terminal operation may invalidate it. Returns
// `.invalid_value` if the point is out of bounds.
//
// Lookups using `.active` and `.viewport` points are fast. `.screen` and
// `.history` may require traversing the full scrollback, so they can be
// expensive for large scrollback buffers. This API is not meant for render
// loops; use the render state API for that.
pub fn (t &Terminal) grid_ref(p Point) !GridRef {
	mut r := GridRef{}
	check(C.ghostty_terminal_grid_ref(t.ptr, p.to_c(), &r.raw))!
	return r
}

// track_grid_ref creates an owned tracked grid reference for a terminal
// point. The returned reference follows the referenced cell as scrolling,
// pruning, resize/reflow and other page-list operations update the
// terminal. Call `free()` on it when finished. Returns `.invalid_value` if
// the point is out of bounds.
//
// The tracked reference is attached to the terminal screen that is active
// when this method is called. If the terminal is freed first, the tracked
// reference remains valid only for TrackedGridRef methods: it reports no
// value and can still be freed.
pub fn (t &Terminal) track_grid_ref(p Point) !&TrackedGridRef {
	mut tr := &TrackedGridRef{}
	check(C.ghostty_terminal_grid_ref_track(t.ptr, p.to_c(), &tr.ptr))!
	return tr
}

// point_from_grid_ref converts a grid reference back to a point in the
// requested coordinate system (the inverse of `grid_ref`). The grid
// reference must come from this terminal and still be valid. If it cannot
// be represented in that coordinate system (e.g. a scrollback cell in
// `.active` coordinates), this returns an error with `.no_value`.
pub fn (t &Terminal) point_from_grid_ref(r GridRef, tag PointTag) !Point {
	mut c := C.GhosttyPointCoordinate{}
	check(C.ghostty_terminal_point_from_grid_ref(t.ptr, &r.raw, i32(tag), &c))!
	return c.to_point(tag)
}
