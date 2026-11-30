module libghostty

// Screen cells and rows (`screen.h`).

fn C.ghostty_cell_get(cell u64, data i32, out voidptr) i32
fn C.ghostty_cell_get_multi(cell u64, count uint, keys &i32, values &voidptr, out_written &uint) i32
fn C.ghostty_row_get(row u64, data i32, out voidptr) i32
fn C.ghostty_row_get_multi(row u64, count uint, keys &i32, values &voidptr, out_written &uint) i32

// C.GhosttyCellsView is a borrowed array of packed cells as libghostty
// returns it; `CellsView` is the V view of it.
@[typedef]
pub struct C.GhosttyCellsView {
pub mut:
	ptr &u64
	len uint
}

// CellRaw is libghostty's packed 64-bit cell value (`GhosttyCell`). Query it
// with the `Cell` wrapper.
pub type CellRaw = u64

// RowRaw is libghostty's packed 64-bit row value (`GhosttyRow`). Query it
// with the `Row` wrapper.
pub type RowRaw = u64

// CellData identifies a data field for cell queries (`GhosttyCellData`).
pub enum CellData as i32 {
	// invalid is an invalid data type.
	invalid = 0
	// codepoint is the codepoint of the cell (u32).
	codepoint = 1
	// content_tag describes what kind of content is in the cell (CellContentTag).
	content_tag = 2
	// wide is the wide property of the cell (CellWide).
	wide = 3
	// has_text tells whether the cell has text to render (bool).
	has_text = 4
	// has_styling tells whether the cell has non-default styling (bool).
	has_styling = 5
	// style_id is the style ID for the cell (u16).
	style_id = 6
	// has_hyperlink tells whether the cell has a hyperlink (bool).
	has_hyperlink = 7
	// protected tells whether the cell is protected (bool).
	protected = 8
	// semantic_content is the semantic content type of the cell (CellSemanticContent).
	semantic_content = 9
	// color_palette is the palette index of the cell's background color (u8).
	color_palette = 10
	// color_rgb is the RGB value of the cell's background color (C.GhosttyColorRgb).
	color_rgb = 11
}

// RowData identifies a data field for row queries (`GhosttyRowData`).
pub enum RowData as i32 {
	// invalid is an invalid data type.
	invalid = 0
	// wrap tells whether the row is soft-wrapped (bool).
	wrap = 1
	// wrap_continuation tells whether the row continues a soft-wrapped row (bool).
	wrap_continuation = 2
	// grapheme tells whether any cells in the row have grapheme clusters (bool).
	grapheme = 3
	// styled tells whether any cells in the row have styling (bool).
	styled = 4
	// hyperlink tells whether any cells in the row have hyperlinks (bool).
	hyperlink = 5
	// semantic_prompt is the semantic prompt state of the row (RowSemanticPrompt).
	semantic_prompt = 6
	// kitty_virtual_placeholder tells whether the row contains a Kitty
	// virtual placeholder (bool).
	kitty_virtual_placeholder = 7
	// dirty tells whether the row is dirty and requires a redraw (bool).
	dirty = 8
}

// CellContentTag describes what kind of content a cell holds
// (`GhosttyCellContentTag`).
pub enum CellContentTag as i32 {
	// codepoint is a single codepoint (may be zero for empty).
	codepoint = 0
	// codepoint_grapheme is a codepoint that is part of a multi-codepoint
	// grapheme cluster.
	codepoint_grapheme = 1
	// bg_color_palette means no text; background color from palette.
	bg_color_palette = 2
	// bg_color_rgb means no text; background color as RGB.
	bg_color_rgb = 3
}

// CellWide describes the width behavior of a cell (`GhosttyCellWide`).
pub enum CellWide as i32 {
	// narrow is not a wide character, cell width 1.
	narrow = 0
	// wide is a wide character, cell width 2.
	wide = 1
	// spacer_tail is the spacer after a wide character (do not render).
	spacer_tail = 2
	// spacer_head is the spacer at the end of a soft-wrapped line for a
	// wide character.
	spacer_head = 3
}

// CellSemanticContent is the semantic content type of a cell, as set by
// OSC 133 sequences (`GhosttyCellSemanticContent`).
pub enum CellSemanticContent as i32 {
	// output is regular output content (e.g. command output).
	output = 0
	// input is content that is part of user input.
	input = 1
	// prompt is content that is part of a shell prompt.
	prompt = 2
}

// RowSemanticPrompt indicates whether any cells in a row are part of a
// shell prompt, as reported by OSC 133 sequences (`GhosttyRowSemanticPrompt`).
pub enum RowSemanticPrompt as i32 {
	// none means no prompt cells in this row.
	none = 0
	// prompt means prompt cells exist and this is a primary prompt line.
	prompt = 1
	// prompt_continuation means prompt cells exist and this is a
	// continuation line.
	prompt_continuation = 2
}

// Cell is a wrapper around a packed terminal grid cell value. Portable
// callers should use its typed getter methods. Callers that need to avoid
// per-field C calls may read `packed_value()` and decode it using the
// GhosttyCell layout in `type_json()`; the packed bit positions are not
// stable across versions.
//
// A Cell is a copied value snapshot, not a borrowed handle, so it may be
// retained after the `GridRef` or render-state iterator that produced it
// becomes invalid.
pub struct Cell {
pub:
	raw u64
}

// packed_value returns the raw packed cell value. Decode it using the
// GhosttyCell descriptor returned by `type_json()`; hardcoded bit positions
// are unsupported because the packed layout is not ABI-stable.
pub fn (c Cell) packed_value() u64 {
	return c.raw
}

// get_multi queries multiple cell data fields in a single C call.
// This is a low-level function; prefer the typed getters (`codepoint`,
// `wide`, `has_text`, …). Each element of `values` must point to a variable
// whose type matches the output type of the corresponding key (`u32` for
// `.codepoint`, `bool` for `.has_text`, `i32` for enums, …).
//
// It returns an error if `keys` and `values` have different lengths or if
// a key cannot be read; in the latter case the values for earlier keys may
// already have been written.
//
// ```v
// mut cp := u32(0)
// mut has_text := false
// cell.get_multi([.codepoint, .has_text], [voidptr(&cp), &has_text])!
// ```
pub fn (c Cell) get_multi(keys []CellData, values []voidptr) ! {
	if !multi_args(keys.len, values.len)! {
		return
	}
	check(C.ghostty_cell_get_multi(c.raw, uint(keys.len), unsafe { &i32(keys.data) },
		unsafe { &voidptr(values.data) }, unsafe { nil }))!
}

// codepoint returns the codepoint of the cell (0 if empty).
pub fn (c Cell) codepoint() !u32 {
	mut v := u32(0)
	c.get(.codepoint, &v)!
	return v
}

// content_tag returns what kind of content the cell holds.
pub fn (c Cell) content_tag() !CellContentTag {
	mut v := i32(0)
	c.get(.content_tag, &v)!
	return unsafe { CellContentTag(v) }
}

// wide returns the wide property of the cell.
pub fn (c Cell) wide() !CellWide {
	mut v := i32(0)
	c.get(.wide, &v)!
	return unsafe { CellWide(v) }
}

// has_text reports whether the cell has text to render.
pub fn (c Cell) has_text() !bool {
	return c.get_bool(.has_text)
}

// has_styling reports whether the cell has non-default styling.
pub fn (c Cell) has_styling() !bool {
	return c.get_bool(.has_styling)
}

// style_id returns the style ID of the cell.
pub fn (c Cell) style_id() !StyleID {
	mut v := u16(0)
	c.get(.style_id, &v)!
	return StyleID(v)
}

// has_hyperlink reports whether the cell has a hyperlink.
pub fn (c Cell) has_hyperlink() !bool {
	return c.get_bool(.has_hyperlink)
}

// protected reports whether the cell is protected (DECSCA / SPA).
pub fn (c Cell) protected() !bool {
	return c.get_bool(.protected)
}

// semantic returns the semantic content type of the cell (OSC 133).
pub fn (c Cell) semantic() !CellSemanticContent {
	mut v := i32(0)
	c.get(.semantic_content, &v)!
	return unsafe { CellSemanticContent(v) }
}

// color_palette returns the palette index of the cell's background color.
// Only meaningful when `content_tag()` is `.bg_color_palette`.
pub fn (c Cell) color_palette() !u8 {
	mut v := u8(0)
	c.get(.color_palette, &v)!
	return v
}

// color_rgb returns the RGB value of the cell's background color.
// Only meaningful when `content_tag()` is `.bg_color_rgb`.
pub fn (c Cell) color_rgb() !ColorRGB {
	mut v := C.GhosttyColorRgb{}
	c.get(.color_rgb, &v)!
	return v.to_v()
}

fn (c Cell) get(data CellData, out voidptr) ! {
	check(C.ghostty_cell_get(c.raw, i32(data), out))!
}

fn (c Cell) get_bool(data CellData) !bool {
	mut v := false
	c.get(data, &v)!
	return v
}

// Row is a wrapper around an opaque terminal grid row value. Use its getter
// methods to extract data from it. A Row is a copied value snapshot, not a
// borrowed handle, so it may be retained after the `GridRef` or
// render-state iterator that produced it becomes invalid.
pub struct Row {
pub:
	raw u64
}

// get_multi queries multiple row data fields in a single C call. See
// `Cell.get_multi` for the contract.
//
// ```v
// mut wrap := false
// mut styled := false
// row.get_multi([.wrap, .styled], [voidptr(&wrap), &styled])!
// ```
pub fn (r Row) get_multi(keys []RowData, values []voidptr) ! {
	if !multi_args(keys.len, values.len)! {
		return
	}
	check(C.ghostty_row_get_multi(r.raw, uint(keys.len), unsafe { &i32(keys.data) },
		unsafe { &voidptr(values.data) }, unsafe { nil }))!
}

// wrap reports whether the row is soft-wrapped.
pub fn (r Row) wrap() !bool {
	return r.get_bool(.wrap)
}

// wrap_continuation reports whether the row is a continuation of a
// soft-wrapped row.
pub fn (r Row) wrap_continuation() !bool {
	return r.get_bool(.wrap_continuation)
}

// grapheme reports whether any cells in the row have grapheme clusters.
pub fn (r Row) grapheme() !bool {
	return r.get_bool(.grapheme)
}

// styled reports whether any cells in the row have styling (may have false
// positives).
pub fn (r Row) styled() !bool {
	return r.get_bool(.styled)
}

// hyperlink reports whether any cells in the row have hyperlinks (may have
// false positives).
pub fn (r Row) hyperlink() !bool {
	return r.get_bool(.hyperlink)
}

// semantic returns the semantic prompt state of the row.
pub fn (r Row) semantic() !RowSemanticPrompt {
	mut v := i32(0)
	check(C.ghostty_row_get(r.raw, i32(RowData.semantic_prompt), &v))!
	return unsafe { RowSemanticPrompt(v) }
}

// kitty_virtual_placeholder reports whether the row contains a Kitty
// virtual placeholder.
pub fn (r Row) kitty_virtual_placeholder() !bool {
	return r.get_bool(.kitty_virtual_placeholder)
}

// dirty reports whether the row is dirty and requires a redraw.
pub fn (r Row) dirty() !bool {
	return r.get_bool(.dirty)
}

fn (r Row) get_bool(data RowData) !bool {
	mut v := false
	check(C.ghostty_row_get(r.raw, i32(data), &v))!
	return v
}

// CellsView is a borrowed view of contiguous packed terminal cell values.
// Views are only valid for the lifetime documented by the API that produces
// them (e.g. until the owning render state is updated). Cells returned by
// `cell()` and `clone()` are copies and may be retained.
pub struct CellsView {
pub:
	ptr &u64 = unsafe { nil }
	len int
}

// len returns the number of cells in the view.
pub fn (v CellsView) len() int {
	return v.len
}

// cell returns a copy of the cell at `index`. It panics when `index` is
// outside the view, like normal array indexing.
pub fn (v CellsView) cell(index int) Cell {
	if index < 0 || index >= v.len {
		panic('CellsView.cell: index ${index} out of range (len ${v.len})')
	}
	return Cell{
		raw: unsafe { v.ptr[index] }
	}
}

// clone copies every cell in the view into V-owned memory. The returned
// cells remain valid after the view's owner is updated.
pub fn (v CellsView) clone() []Cell {
	return []Cell{len: v.len, init: Cell{unsafe { v.ptr[index] }}}
}

// to_v wraps a C cells view as a `CellsView`. It borrows the same cells,
// so it is valid only as long as the C view is.
fn (v C.GhosttyCellsView) to_v() CellsView {
	return CellsView{
		ptr: v.ptr
		len: int(v.len)
	}
}
