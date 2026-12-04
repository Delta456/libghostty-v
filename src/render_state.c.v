module libghostty

// Render state for creating high-performance renderers (`render.h`).
//
// This file holds the `RenderState` itself. Rows, cells and images live in
// render_state_row.c.v, render_state_cell.c.v and render_state_image.c.v.

@[typedef]
struct C.GhosttyRenderStateOverscan {
pub mut:
	above u16
	below u16
}

@[typedef]
struct C.GhosttyRenderStateCursor {
pub mut:
	size               uint
	viewport_has_value bool
	viewport_x         u16
	viewport_y         u16
	wide_tail          bool
	visible            bool
	blinking           bool
	password_input     bool
	visual_style       i32
}

@[typedef]
struct C.GhosttyRenderStateColors {
pub mut:
	size             uint
	background       C.GhosttyColorRgb
	foreground       C.GhosttyColorRgb
	cursor           C.GhosttyColorRgb
	cursor_has_value bool
	palette          [256]C.GhosttyColorRgb
}

fn C.ghostty_render_state_new(allocator &C.GhosttyAllocator, state &&C.GhosttyRenderStateImpl) i32
fn C.ghostty_render_state_free(state &C.GhosttyRenderStateImpl)
fn C.ghostty_render_state_update(state &C.GhosttyRenderStateImpl, terminal &C.GhosttyTerminalImpl) i32
fn C.ghostty_render_state_begin_update(state &C.GhosttyRenderStateImpl, terminal &C.GhosttyTerminalImpl) i32
fn C.ghostty_render_state_end_update(state &C.GhosttyRenderStateImpl) i32
fn C.ghostty_render_state_clean(state &C.GhosttyRenderStateImpl) i32
fn C.ghostty_render_state_get(state &C.GhosttyRenderStateImpl, data i32, out voidptr) i32
fn C.ghostty_render_state_get_multi(state &C.GhosttyRenderStateImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32
fn C.ghostty_render_state_set(state &C.GhosttyRenderStateImpl, option i32, value voidptr) i32

// Dirty describes the dirty state of a render state after an
// update (`GhosttyRenderStateDirty`).
pub enum Dirty as i32 {
	// clean means not dirty at all; rendering can be skipped.
	clean = 0
	// partial means some rows changed; the renderer can redraw incrementally.
	partial = 1
	// full means global state changed; the renderer should redraw everything.
	full = 2
}

// StateData identifies a data field for `RenderState.get_multi`
// (`GhosttyRenderStateData`). Each comment ends with the C type the output
// pointer must point to.
pub enum StateData as i32 {
	// invalid is an invalid / sentinel value.
	invalid = 0
	// cols is the viewport width in cells (u16).
	cols = 1
	// rows is the viewport height in cells, excluding overscan (u16).
	rows = 2
	// dirty is the current dirty state (`Dirty`, i32).
	dirty = 3
	// row_iterator populates a pre-allocated row iterator
	// (`&C.GhosttyRenderStateRowIteratorImpl`).
	row_iterator = 4
	// color_background is the default/current background color (`C.GhosttyColorRgb`).
	color_background = 5
	// color_foreground is the default/current foreground color (`C.GhosttyColorRgb`).
	color_foreground = 6
	// color_cursor is the cursor color when explicitly set (`C.GhosttyColorRgb`).
	// Reading it returns GHOSTTY_NO_VALUE when no explicit color is set.
	color_cursor = 7
	// color_cursor_has_value is whether an explicit cursor color is set (bool).
	color_cursor_has_value = 8
	// color_palette is the active 256-color palette (`[256]C.GhosttyColorRgb`).
	color_palette = 9
	// cursor_visual_style is the visual style of the cursor (`CursorStyle`, i32).
	cursor_visual_style = 10
	// cursor_visible is whether the cursor is visible based on terminal modes (bool).
	cursor_visible = 11
	// cursor_blinking is whether the cursor should blink based on terminal modes (bool).
	cursor_blinking = 12
	// cursor_password_input is whether the cursor is at a password input field (bool).
	cursor_password_input = 13
	// cursor_viewport_has_value is whether the cursor is visible within the viewport (bool).
	cursor_viewport_has_value = 14
	// cursor_viewport_x is the cursor viewport column (u16).
	cursor_viewport_x = 15
	// cursor_viewport_y is the cursor viewport row (u16).
	cursor_viewport_y = 16
	// cursor_viewport_wide_tail is whether the cursor is on the tail of a wide character (bool).
	cursor_viewport_wide_tail = 17
	// cursor is all cursor state in one sized struct (`C.GhosttyRenderStateCursor`).
	cursor = 18
	// colors is all render-state colors in one sized struct (`C.GhosttyRenderStateColors`).
	colors = 19
	// overscan is the number of extra rows captured by the last update
	// (`C.GhosttyRenderStateOverscan`).
	overscan = 20
	// overscan_request is the request used for the next update
	// (`C.GhosttyRenderStateOverscan`).
	overscan_request = 21
	// image_iterator fills an existing image iterator with the image
	// placements from the last update (`&C.GhosttyRenderStateImageIteratorImpl`).
	image_iterator = 22
	// image_placements_generation changes whenever an update changes the
	// images listed by `image_iterator` (u64).
	image_placements_generation = 23
}

// StateOption identifies a settable render state option
// (`GhosttyRenderStateOption`).
pub enum StateOption as i32 {
	// invalid is not a real option.
	invalid = 0
	// dirty sets the dirty state (`Dirty`, i32).
	dirty = 1
	// overscan requests overscan rows (`C.GhosttyRenderStateOverscan`).
	overscan = 2
}

// Overscan specifies the number of extra rows above and below the
// visible viewport (`GhosttyRenderStateOverscan`). These rows let a renderer
// draw part of an adjacent row while scrolling smoothly.
//
// `RenderState.set_overscan` sets the requested counts. `RenderState.overscan`
// returns the counts available after an update, which may be smaller. The
// zero value requests no extra rows.
pub struct Overscan {
pub mut:
	// above is the number of rows above the viewport.
	above u16
	// below is the number of rows below the viewport.
	below u16
}

// RenderCursor holds all cursor information from a render state,
// retrieved in a single call (`GhosttyRenderStateCursor`).
//
// `viewport_x`, `viewport_y` and `wide_tail` are only valid when
// `viewport_has_value` is true. The remaining fields are always populated.
pub struct RenderCursor {
pub:
	// viewport_has_value reports whether the cursor is visible within the
	// viewport. When false, the viewport position and wide_tail are undefined.
	viewport_has_value bool
	// viewport_x is the cursor's viewport column in cells.
	viewport_x u16
	// viewport_y is the cursor's viewport row in cells.
	viewport_y u16
	// wide_tail reports whether the cursor is on the tail of a wide character.
	wide_tail bool
	// visible reports whether terminal modes make the cursor visible.
	visible bool
	// blinking reports whether terminal modes make the cursor blink.
	blinking bool
	// password_input reports whether the cursor is at a password input field.
	password_input bool
	// visual_style is the visual shape of the cursor.
	visual_style CursorStyle
}

// RenderColors holds all color information from a render state,
// retrieved in a single call (`GhosttyRenderStateColors`).
pub struct RenderColors {
pub:
	// background is the default/current background color.
	background ColorRGB
	// foreground is the default/current foreground color.
	foreground ColorRGB
	// cursor is the cursor color when explicitly set by terminal state.
	// Only valid when cursor_has_value is true.
	cursor ColorRGB
	// cursor_has_value is true when cursor contains a valid explicit
	// cursor color value.
	cursor_has_value bool
	// palette is the active 256-color palette.
	palette Palette
}

// RenderStateConfig configures `RenderState.new`.
@[params]
pub struct RenderStateConfig {
pub:
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// RenderState holds the state required to render a visible screen
// (viewport) of a terminal instance. It is stateful and optimized for
// repeated updates from a single terminal, only updating dirty regions of
// the screen.
//
// A render state owns its own snapshot storage. Hold exclusive access to the
// terminal while calling `update`. After `update` returns, the render state
// can be read without touching the terminal until the next update. Do not
// call `update` concurrently with reads from the same render state.
//
// Iterators populated from the render state are only valid until the next
// update, but copied values returned from their getter methods can be
// retained.
//
// Basic usage:
// 1. Create an empty render state with `RenderState.new()`.
// 2. Update it from a terminal via `update` whenever needed.
// 3. Read from the render state to get data for drawing.
// 4. Call `clean` after successfully rendering the complete frame.
//
// ```v
// mut rs := RenderState.new()!
// defer { rs.free() }
// rs.update(t)!
// mut rows := RowIterator.new()!
// defer { rows.free() }
// mut cells := RowCells.new()!
// defer { cells.free() }
// rs.row_iterator(mut rows)!
// for rows.next() {
//     rows.cells(mut cells)!
//     for cells.next() {
//         text := cells.graphemes_string()!
//     }
// }
// rs.clean()!
// ```
@[heap; noinit]
pub struct RenderState {
mut:
	ptr &C.GhosttyRenderStateImpl = unsafe { nil }
	// allocator keeps a custom allocator reachable by the V GC: libghostty
	// stores the pointer without copying it and uses it until free().
	allocator &C.GhosttyAllocator = unsafe { nil }
	// iter_rows / iter_cells back `rows()` and `RenderRow.cells()`; created on
	// first use and freed with the render state.
	iter_rows  &RowIterator = unsafe { nil }
	iter_cells &RowCells    = unsafe { nil }
}

// RenderState.new creates a new, empty render state.
pub fn RenderState.new(cfg RenderStateConfig) !&RenderState {
	mut rs := &RenderState{
		allocator: cfg.allocator
	}
	check(C.ghostty_render_state_new(cfg.allocator, &rs.ptr))!
	return rs
}

// free releases the render state. It is safe to call more than once.
pub fn (mut rs RenderState) free() {
	if !isnil(rs.iter_cells) {
		rs.iter_cells.free()
		rs.iter_cells = unsafe { nil }
	}
	if !isnil(rs.iter_rows) {
		rs.iter_rows.free()
		rs.iter_rows = unsafe { nil }
	}
	if !isnil(rs.ptr) {
		C.ghostty_render_state_free(rs.ptr)
		rs.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyRenderState` handle for direct C calls.
pub fn (rs &RenderState) raw() &C.GhosttyRenderStateImpl {
	return rs.ptr
}

// update copies the terminal's current display state into the render state.
// It consumes dirty state from the terminal and its screen, and is the only
// render state operation that accesses the terminal.
//
// The caller must hold exclusive access to the terminal while update runs.
// It is equivalent to `begin_update` immediately followed by `end_update`.
pub fn (mut rs RenderState) update(t &Terminal) ! {
	rs.before_update(t, @METHOD)!
	check(C.ghostty_render_state_update(rs.ptr, t.raw()))!
}

// begin_update performs the terminal-dependent phase of a two-phase render
// state update. Every successful call must be paired with `end_update`
// before reading the render state. Callers that guard the terminal with a
// lock only need to hold it for this call.
pub fn (mut rs RenderState) begin_update(t &Terminal) ! {
	rs.before_update(t, @METHOD)!
	check(C.ghostty_render_state_begin_update(rs.ptr, t.raw()))!
}

// end_update completes deferred work from `begin_update`. It only accesses
// render-state-owned memory and does not require terminal access. Calling
// it without a prior begin is a safe no-op.
pub fn (mut rs RenderState) end_update() ! {
	check(C.ghostty_render_state_end_update(rs.ptr))!
}

// clean marks all render-state dirty data as consumed. It clears both the
// global dirty state and every per-row dirty flag without modifying cell
// contents or terminal-owned dirty state. Call clean only after successfully
// rendering a complete frame; partial consumers should clear only the state
// they consumed with `RenderState.set_dirty` and
// `RowIterator.set_dirty`.
pub fn (mut rs RenderState) clean() ! {
	check(C.ghostty_render_state_clean(rs.ptr))!
}

// get_multi queries several render state data fields in one call. This is a
// low-level function; prefer the typed getters for normal use.
//
// Each element of `keys` specifies a data kind and the matching element of
// `values` must point to a variable whose type matches the C output type
// documented on `StateData` (use `u16` for uint16_t, `bool` for bool,
// `i32` for an enum, …). Values for keys before a failing key may already
// have been written.
//
// ```v
// mut cols := u16(0)
// mut rows := u16(0)
// rs.get_multi([.cols, .rows], [voidptr(&cols), voidptr(&rows)])!
// ```
pub fn (rs &RenderState) get_multi(keys []StateData, values []voidptr) ! {
	if !multi_args(keys.len, values.len)! {
		return
	}
	check(C.ghostty_render_state_get_multi(rs.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), unsafe { nil }))!
}

// col_count returns the viewport width in cells.
pub fn (rs &RenderState) col_count() !u16 {
	mut v := u16(0)
	rs.get(.cols, &v)!
	return v
}

// row_count returns the viewport height in cells, excluding overscan.
pub fn (rs &RenderState) row_count() !u16 {
	mut v := u16(0)
	rs.get(.rows, &v)!
	return v
}

// dirty returns the current dirty state.
pub fn (rs &RenderState) dirty() !Dirty {
	mut v := i32(0)
	rs.get(.dirty, &v)!
	return unsafe { Dirty(v) }
}

// set_dirty sets the dirty state.
pub fn (mut rs RenderState) set_dirty(dirty Dirty) ! {
	v := i32(dirty)
	check(C.ghostty_render_state_set(rs.ptr, i32(StateOption.dirty), &v))!
}

// color_background returns the default/current background color.
pub fn (rs &RenderState) color_background() !ColorRGB {
	return rs.get_color(.color_background)
}

// color_foreground returns the default/current foreground color.
pub fn (rs &RenderState) color_foreground() !ColorRGB {
	return rs.get_color(.color_foreground)
}

// color_cursor returns the cursor color when explicitly set by terminal
// state, or none when no explicit cursor color is set.
pub fn (rs &RenderState) color_cursor() ?ColorRGB {
	mut v := C.GhosttyColorRgb{}
	rs.get(.color_cursor, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v.to_v()
}

// color_palette returns the active 256-color palette.
pub fn (rs &RenderState) color_palette() !Palette {
	mut cp := [256]C.GhosttyColorRgb{}
	rs.get(.color_palette, &cp[0])!
	return palette_from_c(cp)
}

// colors returns all color information from the render state in a single
// call.
pub fn (rs &RenderState) colors() !RenderColors {
	mut cc := C.GhosttyRenderStateColors{
		size: sizeof(C.GhosttyRenderStateColors)
	}
	rs.get(.colors, &cc)!
	return RenderColors{
		background:       cc.background.to_v()
		foreground:       cc.foreground.to_v()
		cursor:           cc.cursor.to_v()
		cursor_has_value: cc.cursor_has_value
		palette:          palette_from_c(cc.palette)
	}
}

// cursor returns all cursor information from the render state in one call.
// This is the preferred cursor read for render loops.
pub fn (rs &RenderState) cursor() !RenderCursor {
	mut cc := C.GhosttyRenderStateCursor{
		size: sizeof(C.GhosttyRenderStateCursor)
	}
	rs.get(.cursor, &cc)!
	return RenderCursor{
		viewport_has_value: cc.viewport_has_value
		viewport_x:         cc.viewport_x
		viewport_y:         cc.viewport_y
		wide_tail:          cc.wide_tail
		visible:            cc.visible
		blinking:           cc.blinking
		password_input:     cc.password_input
		visual_style:       unsafe { CursorStyle(cc.visual_style) }
	}
}

// cursor_visual_style returns the visual style of the cursor.
pub fn (rs &RenderState) cursor_visual_style() !CursorStyle {
	mut v := i32(0)
	rs.get(.cursor_visual_style, &v)!
	return unsafe { CursorStyle(v) }
}

// cursor_visible reports whether the cursor is visible based on terminal
// modes.
pub fn (rs &RenderState) cursor_visible() !bool {
	return rs.get_bool(.cursor_visible)
}

// cursor_blinking reports whether the cursor should blink based on terminal
// modes.
pub fn (rs &RenderState) cursor_blinking() !bool {
	return rs.get_bool(.cursor_blinking)
}

// cursor_password_input reports whether the cursor is at a password input
// field.
pub fn (rs &RenderState) cursor_password_input() !bool {
	return rs.get_bool(.cursor_password_input)
}

// cursor_viewport_has_value reports whether the cursor is visible within the
// viewport. If false, the cursor viewport getters return none.
pub fn (rs &RenderState) cursor_viewport_has_value() !bool {
	return rs.get_bool(.cursor_viewport_has_value)
}

// cursor_viewport_x returns the cursor viewport column in cells, or none
// when the cursor is not inside the viewport.
pub fn (rs &RenderState) cursor_viewport_x() ?u16 {
	mut v := u16(0)
	rs.get(.cursor_viewport_x, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v
}

// cursor_viewport_y returns the cursor viewport row in cells, or none when
// the cursor is not inside the viewport.
pub fn (rs &RenderState) cursor_viewport_y() ?u16 {
	mut v := u16(0)
	rs.get(.cursor_viewport_y, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v
}

// cursor_viewport_wide_tail reports whether the cursor is on the tail of a
// wide character, or none when the cursor is not inside the viewport.
pub fn (rs &RenderState) cursor_viewport_wide_tail() ?bool {
	mut v := false
	rs.get(.cursor_viewport_wide_tail, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v
}

// set_overscan sets the number of extra rows to capture above and below the
// viewport on subsequent updates. The request remains in effect until
// changed. A zero `Overscan` captures only the visible viewport.
//
// Changing the request leaves the current row data valid. The next update
// applies the request and marks the entire render state as dirty. Use
// `overscan` after that update to find how many rows were available.
pub fn (mut rs RenderState) set_overscan(request Overscan) ! {
	v := C.GhosttyRenderStateOverscan{
		above: request.above
		below: request.below
	}
	check(C.ghostty_render_state_set(rs.ptr, i32(StateOption.overscan), &v))!
}

// reset_overscan restores the default overscan request (no extra rows).
pub fn (mut rs RenderState) reset_overscan() ! {
	check(C.ghostty_render_state_set(rs.ptr, i32(StateOption.overscan), unsafe { nil }))!
}

// overscan returns the number of extra rows captured by the last update.
// Each count is at most the corresponding count set by `set_overscan`.
// Fewer rows are captured when the viewport is near the start or end of the
// terminal's contents; `below` is zero while the viewport is scrolled to the
// bottom.
//
// `row_iterator` includes these extra rows. RenderCursor coordinates still refer
// to the visible viewport.
pub fn (rs &RenderState) overscan() !Overscan {
	return rs.get_overscan(.overscan)
}

// overscan_request returns the counts most recently set by `set_overscan`.
// Both counts are zero if it has not been called. The next update uses this
// request.
pub fn (rs &RenderState) overscan_request() !Overscan {
	return rs.get_overscan(.overscan_request)
}

// image_placements_generation returns a value that changes whenever an
// update changes the images listed by `image_iterator`.
//
// A renderer can save this value each time it reads the image list, then
// skip reading the list on later frames while the value stays the same. The
// value changes when an update adds, removes, or moves an image, changes
// which part of an image is shown, or changes an image's pixels. A new value
// means the list may have changed, not that it did.
//
// Compare values only for equality, and only with values from the same
// render state. It is always 0 when Kitty graphics are disabled. To know
// when the pixels of one image changed, use
// `ImageInfo.image_generation`.
pub fn (rs &RenderState) image_placements_generation() !u64 {
	mut v := u64(0)
	rs.get(.image_placements_generation, &v)!
	return v
}

// row_iterator initializes `ri` to iterate over the rows from the last
// update. Advance it with `RowIterator.next` before reading row
// data. Rows are ordered from top to bottom and include any overscan rows.
//
// The iterator can be reused by calling row_iterator again. Its data is
// valid only until the next `update`.
pub fn (rs &RenderState) row_iterator(mut ri RowIterator) ! {
	ri.moves++
	rs.get(.row_iterator, &ri.ptr)!
}

// image_iterator fills `it` with the images to draw from the last update.
// Call `ImageIterator.next` to move to the first image before
// reading any values. The list stays empty until the terminal has a cell size
// in pixels (`Terminal.resize`), because image positions are computed from it.
//
// The values in `it` stay valid until the next `update`. After each update,
// call image_iterator again before reading `it`; the same iterator can be
// reused each time. To skip reading the list on frames where no image
// changed, use `image_placements_generation`.
pub fn (rs &RenderState) image_iterator(mut it ImageIterator) ! {
	rs.get(.image_iterator, &it.ptr)!
}

// before_update refuses an update from a callback of `t` (an update consumes
// the terminal's dirty state), and retires the rows handed out by `rows()`:
// they read the snapshot this update replaces.
fn (mut rs RenderState) before_update(t &Terminal, call string) ! {
	t.check_idle(call)!
	if !isnil(rs.iter_rows) {
		rs.iter_rows.moves++
	}
}

@[inline]
fn (rs &RenderState) get(data StateData, out voidptr) ! {
	check(C.ghostty_render_state_get(rs.ptr, i32(data), out))!
}

fn (rs &RenderState) get_bool(data StateData) !bool {
	mut v := false
	rs.get(data, &v)!
	return v
}

fn (rs &RenderState) get_overscan(data StateData) !Overscan {
	mut v := C.GhosttyRenderStateOverscan{}
	rs.get(data, &v)!
	return Overscan{
		above: v.above
		below: v.below
	}
}

fn (rs &RenderState) get_color(data StateData) !ColorRGB {
	mut v := C.GhosttyColorRgb{}
	rs.get(data, &v)!
	return v.to_v()
}
