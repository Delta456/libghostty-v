module libghostty

// Terminal data getters wrapping `ghostty_terminal_get` (`terminal.h`).
// Methods are ordered alphabetically.

// TerminalData identifies a data field for terminal queries
// (`GhosttyTerminalData`). Each value documents the C output type that
// `get_multi` expects for it.
pub enum TerminalData as i32 {
	// invalid is a sentinel value.
	invalid = 0
	// cols is the terminal width in cells (u16).
	cols = 1
	// rows is the terminal height in cells (u16).
	rows = 2
	// cursor_x is the cursor column, 0-indexed (u16).
	cursor_x = 3
	// cursor_y is the cursor row within the active area, 0-indexed (u16).
	cursor_y = 4
	// cursor_pending_wrap is whether the cursor has a pending wrap (bool).
	cursor_pending_wrap = 5
	// active_screen is the active screen (Screen, i32).
	active_screen = 6
	// cursor_visible is whether the cursor is visible, DEC mode 25 (bool).
	cursor_visible = 7
	// kitty_keyboard_flags is the Kitty keyboard protocol flags (u8).
	kitty_keyboard_flags = 8
	// scrollbar is the viewport scrollbar state (C.GhosttyTerminalScrollbar).
	scrollbar = 9
	// cursor_sgr_style is the cursor's current SGR style (C.GhosttyStyle).
	cursor_sgr_style = 10
	// mouse_tracking is whether any mouse tracking mode is active (bool).
	mouse_tracking = 11
	// title is the title set by escape sequences (borrowed C.GhosttyString).
	title = 12
	// pwd is the working directory set by escape sequences (borrowed C.GhosttyString).
	pwd = 13
	// total_rows is the number of rows in the active screen including
	// scrollback (uint/size_t).
	total_rows = 14
	// scrollback_rows is the number of scrollback rows (uint/size_t).
	scrollback_rows = 15
	// width_px is the terminal width in pixels (u32).
	width_px = 16
	// height_px is the terminal height in pixels (u32).
	height_px = 17
	// color_foreground is the effective foreground color (C.GhosttyColorRgb).
	color_foreground = 18
	// color_background is the effective background color (C.GhosttyColorRgb).
	color_background = 19
	// color_cursor is the effective cursor color (C.GhosttyColorRgb).
	color_cursor = 20
	// color_palette is the current palette ([256]C.GhosttyColorRgb).
	color_palette = 21
	// color_foreground_default is the default foreground, ignoring OSC overrides.
	color_foreground_default = 22
	// color_background_default is the default background, ignoring OSC overrides.
	color_background_default = 23
	// color_cursor_default is the default cursor color, ignoring OSC overrides.
	color_cursor_default = 24
	// color_palette_default is the default palette, ignoring OSC overrides.
	color_palette_default = 25
	// kitty_image_storage_limit is the active screen's Kitty image storage
	// limit in bytes (u64).
	kitty_image_storage_limit = 26
	// kitty_image_medium_file is whether the file medium is enabled (bool).
	kitty_image_medium_file = 27
	// kitty_image_medium_temp_file is the temp-file medium directory
	// (borrowed C.GhosttyString; empty when disabled).
	kitty_image_medium_temp_file = 28
	// kitty_image_medium_shared_mem is whether the shared memory medium is
	// enabled (bool).
	kitty_image_medium_shared_mem = 29
	// kitty_graphics is the Kitty graphics storage of the active screen
	// (&C.GhosttyKittyGraphicsImpl).
	kitty_graphics = 30
	// selection is the active screen's selection (C.GhosttySelection).
	selection = 31
	// viewport_active is whether the viewport is pinned to the active area (bool).
	viewport_active = 32
	// vt_processing_error is whether VT processing ever hit a non-graceful
	// failure (bool).
	vt_processing_error = 33
	// scrollback_max_bytes is the approximate byte limit (uint), or
	// NO_VALUE when unlimited.
	scrollback_max_bytes = 34
	// scrollback_max_lines is the approximate line limit (uint), or
	// NO_VALUE when unlimited.
	scrollback_max_lines = 35
	// continuation_max_bytes is the VT continuation limit (uint); zero
	// means tracking is disabled.
	continuation_max_bytes = 36
	// mode reads a mode value (C.GhosttyTerminalModeConfig; set `mode` first).
	mode = 37
	// vt_ground is whether VT processing is at ground (bool).
	vt_ground = 38
	// cursor_at_prompt is whether the cursor is at a semantic prompt (bool).
	cursor_at_prompt = 39
	// clipboard_write_max_bytes is the Kitty clipboard write limit (uint).
	clipboard_write_max_bytes = 40
	// mouse_shape is the OSC 22 pointer shape (MouseShape, i32).
	mouse_shape = 41
	// memory_usage is the terminal's memory usage (sized
	// C.GhosttyTerminalMemoryUsage).
	memory_usage = 42
	// mouse_shift_capture is whether the program wants mouse events with
	// shift held, as set by XTSHIFTESCAPE (bool). Reading it returns
	// `.no_value` until the program sets it. See
	// `Terminal.mouse_shift_capture`.
	mouse_shift_capture = 43
	// modify_other_keys_state_2 is whether the program has turned on
	// xterm's modifyOtherKeys state 2 (bool). See
	// `Terminal.modify_other_keys_state_2`.
	modify_other_keys_state_2 = 44
}

// Scrollbar is the scrollbar state for the terminal viewport
// (`GhosttyTerminalScrollbar`).
pub struct Scrollbar {
pub:
	// total is the total number of rows in the scrollable area.
	total u64
	// offset is the row offset of the top of the viewport.
	offset u64
	// len is the number of rows visible in the viewport.
	len u64
}

// ScreenMemoryUsage is how much memory a single terminal screen holds.
// See `MemoryUsage`.
pub struct ScreenMemoryUsage {
pub:
	// pages is the number of pages held by the screen.
	pages u64
	// virtual_bytes is the address space reserved for the pages.
	virtual_bytes u64
	// resident_bytes is the page memory actually in use (excluding
	// memory released by compression).
	resident_bytes u64
	// compressed_pages is the number of compressed scrollback pages.
	compressed_pages u64
	// compressed_bytes is the memory held by compressed page data.
	compressed_bytes u64
	// image_bytes is the memory held by Kitty graphics images.
	image_bytes u64
}

// MemoryUsage reports the memory held by a terminal
// (`GhosttyTerminalMemoryUsage`).
//
// Pages hold everything the terminal displays, including colors, styles and
// hyperlinks, so those are already counted in the page figures. Kitty
// graphics images are stored outside of pages and are counted separately in
// `image_bytes`. Small amounts of memory outside pages, such as the title,
// are not counted.
pub struct MemoryUsage {
pub:
	// compression_supported reports whether this build can compress scrollback.
	compression_supported bool
	primary               ScreenMemoryUsage
	// alternate is all zero until the alternate screen is first used.
	alternate ScreenMemoryUsage
}

// total sums the primary and alternate screen usage.
pub fn (u MemoryUsage) total() ScreenMemoryUsage {
	return ScreenMemoryUsage{
		pages:            u.primary.pages + u.alternate.pages
		virtual_bytes:    u.primary.virtual_bytes + u.alternate.virtual_bytes
		resident_bytes:   u.primary.resident_bytes + u.alternate.resident_bytes
		compressed_pages: u.primary.compressed_pages + u.alternate.compressed_pages
		compressed_bytes: u.primary.compressed_bytes + u.alternate.compressed_bytes
		image_bytes:      u.primary.image_bytes + u.alternate.image_bytes
	}
}

// active_screen returns which screen buffer is currently active.
pub fn (t &Terminal) active_screen() !Screen {
	mut v := i32(0)
	t.get_data(.active_screen, &v)!
	return unsafe { Screen(v) }
}

// color_background returns the effective background color (OSC override
// or default), or `none` if no background color is set.
pub fn (t &Terminal) color_background() ?ColorRGB {
	return t.get_color(.color_background, @METHOD)
}

// color_background_default returns the default background color, ignoring
// any OSC override, or `none` if no default is set.
pub fn (t &Terminal) color_background_default() ?ColorRGB {
	return t.get_color(.color_background_default, @METHOD)
}

// color_cursor returns the effective cursor color (OSC override or
// default), or `none` if no cursor color is set.
pub fn (t &Terminal) color_cursor() ?ColorRGB {
	return t.get_color(.color_cursor, @METHOD)
}

// color_cursor_default returns the default cursor color, ignoring any OSC
// override, or `none` if no default is set.
pub fn (t &Terminal) color_cursor_default() ?ColorRGB {
	return t.get_color(.color_cursor_default, @METHOD)
}

// color_foreground returns the effective foreground color (OSC override
// or default), or `none` if no foreground color is set.
pub fn (t &Terminal) color_foreground() ?ColorRGB {
	return t.get_color(.color_foreground, @METHOD)
}

// color_foreground_default returns the default foreground color, ignoring
// any OSC override, or `none` if no default is set.
pub fn (t &Terminal) color_foreground_default() ?ColorRGB {
	return t.get_color(.color_foreground_default, @METHOD)
}

// color_palette returns the current 256-color palette (with any OSC
// overrides applied).
pub fn (t &Terminal) color_palette() !Palette {
	return t.get_palette(.color_palette)
}

// color_palette_default returns the default 256-color palette, ignoring
// any OSC overrides.
pub fn (t &Terminal) color_palette_default() !Palette {
	return t.get_palette(.color_palette_default)
}

// cols returns the terminal width in cells.
pub fn (t &Terminal) cols() !u16 {
	mut v := u16(0)
	t.get_data(.cols, &v)!
	return v
}

// continuation_max_bytes returns the configured maximum retained VT
// continuation size. Zero means continuation tracking is disabled.
pub fn (t &Terminal) continuation_max_bytes() !uint {
	mut v := uint(0)
	t.get_data(.continuation_max_bytes, &v)!
	return v
}

// cursor_at_prompt reports whether the cursor is at a semantic shell prompt
// or input area. It is false when semantic prompt information is
// unavailable or the alternate screen is active.
pub fn (t &Terminal) cursor_at_prompt() !bool {
	return t.get_bool(.cursor_at_prompt)
}

// cursor_pending_wrap reports whether the cursor has a pending wrap (the
// next printed character will soft-wrap to the next line).
pub fn (t &Terminal) cursor_pending_wrap() !bool {
	return t.get_bool(.cursor_pending_wrap)
}

// cursor_sgr_style returns the cursor's current SGR style: the style that
// will be applied to newly printed characters. (Not the cursor shape, which
// is a `CursorStyle`.)
pub fn (t &Terminal) cursor_sgr_style() !Style {
	mut s := Style{}
	t.get_data(.cursor_sgr_style, &s.raw)!
	return s
}

// cursor_visible reports whether the cursor is visible (DEC mode 25).
pub fn (t &Terminal) cursor_visible() !bool {
	return t.get_bool(.cursor_visible)
}

// cursor_x returns the cursor column (0-based, in the active area).
pub fn (t &Terminal) cursor_x() !u16 {
	mut v := u16(0)
	t.get_data(.cursor_x, &v)!
	return v
}

// cursor_y returns the cursor row (0-based, in the active area).
pub fn (t &Terminal) cursor_y() !u16 {
	mut v := u16(0)
	t.get_data(.cursor_y, &v)!
	return v
}

// get_multi queries several data fields in one C call. Prefer the typed
// getters for normal use; this is for hot paths that read many fields.
//
// `values[i]` must point to a variable whose type matches the C output type
// of `keys[i]` (see `TerminalData`): e.g. `u16` for `.cols`, `bool` for
// `.cursor_visible`, `i32` for enum outputs, `uint` for `size_t`. On error,
// values for keys before the failing one may already have been written.
//
// ```v
// mut cols, mut rows := u16(0), u16(0)
// t.get_multi([.cols, .rows], [voidptr(&cols), &rows])!
// ```
pub fn (t &Terminal) get_multi(keys []TerminalData, values []voidptr) ! {
	if !multi_args(keys.len, values.len)! {
		return
	}
	// TerminalData is an i32 enum, so the V array is already a C key array.
	check(C.ghostty_terminal_get_multi(t.ptr, uint(keys.len), &i32(keys.data), &voidptr(values.data),
		unsafe { nil }))!
}

// height_px returns the total terminal height in pixels (rows ×
// cell height as set by `resize`).
pub fn (t &Terminal) height_px() !u32 {
	mut v := u32(0)
	t.get_data(.height_px, &v)!
	return v
}

// kitty_clipboard_write_max_bytes returns the maximum number of decoded
// bytes in a single Kitty clipboard protocol (OSC 5522) write.
pub fn (t &Terminal) kitty_clipboard_write_max_bytes() !uint {
	mut v := uint(0)
	t.get_data(.clipboard_write_max_bytes, &v)!
	return v
}

// kitty_image_medium_file reports whether Kitty image loading via
// arbitrary files is enabled for the active screen.
pub fn (t &Terminal) kitty_image_medium_file() !bool {
	return t.get_bool(.kitty_image_medium_file)
}

// kitty_image_medium_shared_mem reports whether Kitty image loading via
// shared memory is enabled for the active screen.
pub fn (t &Terminal) kitty_image_medium_shared_mem() !bool {
	return t.get_bool(.kitty_image_medium_shared_mem)
}

// kitty_image_medium_temp_file returns the extra directory allowed for
// Kitty temporary-file image loading. Empty means the medium is disabled
// (or enabled for the system temporary directories only).
pub fn (t &Terminal) kitty_image_medium_temp_file() !string {
	return t.get_string(.kitty_image_medium_temp_file)
}

// kitty_image_storage_limit returns the active screen's Kitty image
// storage limit in bytes. Zero means the protocol is disabled.
pub fn (t &Terminal) kitty_image_storage_limit() !u64 {
	mut v := u64(0)
	t.get_data(.kitty_image_storage_limit, &v)!
	return v
}

// kitty_keyboard_flags returns the current Kitty keyboard protocol flags.
pub fn (t &Terminal) kitty_keyboard_flags() !KittyKeyFlags {
	mut v := u8(0)
	t.get_data(.kitty_keyboard_flags, &v)!
	return unsafe { KittyKeyFlags(v) }
}

// memory_usage reports how much memory the terminal holds. It never
// decompresses scrollback but visits every page, so its cost grows with
// the amount of scrollback: call it periodically, not after every write.
pub fn (t &Terminal) memory_usage() !MemoryUsage {
	mut v := C.GhosttyTerminalMemoryUsage{
		size: sizeof(C.GhosttyTerminalMemoryUsage)
	}
	t.get_data(.memory_usage, &v)!
	return MemoryUsage{
		compression_supported: v.compression_supported
		primary:               ScreenMemoryUsage{
			pages:            v.primary_pages
			virtual_bytes:    v.primary_virtual_bytes
			resident_bytes:   v.primary_resident_bytes
			compressed_pages: v.primary_compressed_pages
			compressed_bytes: v.primary_compressed_bytes
			image_bytes:      v.primary_image_bytes
		}
		alternate:             ScreenMemoryUsage{
			pages:            v.alternate_pages
			virtual_bytes:    v.alternate_virtual_bytes
			resident_bytes:   v.alternate_resident_bytes
			compressed_pages: v.alternate_compressed_pages
			compressed_bytes: v.alternate_compressed_bytes
			image_bytes:      v.alternate_image_bytes
		}
	}
}

// mode returns the current value of terminal mode `m`.
pub fn (t &Terminal) mode(m Mode) !bool {
	mut cfg := C.GhosttyTerminalModeConfig{
		mode: u16(m)
	}
	t.get_data(.mode, &cfg)!
	return cfg.value
}

// modify_other_keys_state_2 reports whether the program running in the
// terminal has turned on xterm's modifyOtherKeys state 2. In this state the
// program expects modified keys that the legacy encoding can't tell apart,
// such as Ctrl+Enter, Shift+Enter or Ctrl+Tab, to arrive as
// `CSI 27 ; mods ; code ~`.
//
// The state starts off. The program turns it on with `CSI > 4 ; 2 m`. These
// turn it off:
// - `CSI > 4 ; Pv m` for any Pv other than 2, and `CSI > 4 m`
// - `CSI > m`
// - `CSI > 0 m`, `CSI > 1 m` or `CSI > 2 m`, with or without a second
//   parameter. xterm would leave the state alone for these; Ghostty clears
//   it.
// - `CSI > Ps n`, for any Ps
// - a soft reset, DECSTR (`CSI ! p`)
// - a full reset, RIS (`ESC c`) or `Terminal.reset`
//
// These leave it alone: `CSI > 3 m`, `CSI > 5 m` and higher, any
// `CSI > … m` with three or more parameters, and a switch between the
// primary and alternate screens. A terminal restored from a snapshot has
// the state it had when the snapshot was taken.
//
// `KeyEncoder.set_from_terminal` already copies this state into the
// encoder's `.modify_other_keys_state_2` option, so a caller that only
// encodes keys does not need to read it. Read it when a choice the encoder
// does not make depends on it, such as whether to turn on `.win32_input`: a
// program that asked for this state, and not for the Kitty keyboard
// protocol, expects the `CSI 27` forms rather than Windows key records.
pub fn (t &Terminal) modify_other_keys_state_2() !bool {
	return t.get_bool(.modify_other_keys_state_2)
}

// mouse_shape returns the pointer shape requested through OSC 22 by the
// program (initially `.text`). It doesn't include host-side changes such
// as a hand over links.
pub fn (t &Terminal) mouse_shape() !MouseShape {
	mut v := i32(0)
	t.get_data(.mouse_shape, &v)!
	return unsafe { MouseShape(v) }
}

// mouse_shift_capture reports whether the program running in the terminal
// wants mouse events with shift held, as set by XTSHIFTESCAPE
// (`CSI > Ps s`). When it is false, shift should bypass mouse tracking, for
// example so the user can select text.
//
// It returns `none` until the program sets it, so a caller can tell "never
// set" apart from an explicit `CSI > 0 s` and apply its own default.
pub fn (t &Terminal) mouse_shift_capture() ?bool {
	return t.get_bool(.mouse_shift_capture) or {
		expect_no_value(err, @METHOD)
		return none
	}
}

// mouse_tracking reports whether any mouse tracking mode is active.
pub fn (t &Terminal) mouse_tracking() !bool {
	return t.get_bool(.mouse_tracking)
}

// pwd returns the working directory set by escape sequences, exactly as the
// program sent it (for OSC 7 a URL such as `file://host/home/user`, not a
// bare path), or '' if unset. The string is copied.
pub fn (t &Terminal) pwd() !string {
	return t.get_string(.pwd)
}

// rows returns the terminal height in cells.
pub fn (t &Terminal) rows() !u16 {
	mut v := u16(0)
	t.get_data(.rows, &v)!
	return v
}

// scrollbar returns the viewport scrollbar state. This may be expensive
// depending on the viewport position; call only as needed.
pub fn (t &Terminal) scrollbar() !Scrollbar {
	mut v := C.GhosttyTerminalScrollbar{}
	t.get_data(.scrollbar, &v)!
	return Scrollbar{
		total:  v.total
		offset: v.offset
		len:    v.len
	}
}

// scrollback_max_bytes returns the configured approximate scrollback byte
// limit, or `none` when unlimited.
pub fn (t &Terminal) scrollback_max_bytes() ?uint {
	return t.get_optional_size(.scrollback_max_bytes, @METHOD)
}

// scrollback_max_lines returns the configured approximate scrollback line
// limit, or `none` when unlimited.
pub fn (t &Terminal) scrollback_max_lines() ?uint {
	return t.get_optional_size(.scrollback_max_lines, @METHOD)
}

// scrollback_rows returns the number of scrollback rows (total rows minus
// active rows).
pub fn (t &Terminal) scrollback_rows() !uint {
	mut v := uint(0)
	t.get_data(.scrollback_rows, &v)!
	return v
}

// selection returns the active screen selection, or `none` when there is
// none. Its grid references are borrowed and only valid until the next
// mutating terminal operation: read what you need immediately.
pub fn (t &Terminal) selection() ?Selection {
	mut cs := C.GhosttySelection{}
	t.get_data(.selection, &cs) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return cs.to_v()
}

// title returns the title set by escape sequences (e.g. OSC 0/2), or '' if
// unset. The string is copied.
pub fn (t &Terminal) title() !string {
	return t.get_string(.title)
}

// total_rows returns the number of rows in the active screen including
// scrollback.
pub fn (t &Terminal) total_rows() !uint {
	mut v := uint(0)
	t.get_data(.total_rows, &v)!
	return v
}

// viewport_active reports whether the viewport is pinned to the active
// area; false when scrolled into history.
pub fn (t &Terminal) viewport_active() !bool {
	return t.get_bool(.viewport_active)
}

// vt_ground reports whether VT processing is at the stateless point between
// UTF-8 codepoints and sequences, where out-of-band VT data can be safely
// inserted.
pub fn (t &Terminal) vt_ground() !bool {
	return t.get_bool(.vt_ground)
}

// vt_processing_error reports whether VT processing ever encountered a
// non-gracefully handled failure that may have prevented a semantic update.
// `reset` does not clear it.
pub fn (t &Terminal) vt_processing_error() !bool {
	return t.get_bool(.vt_processing_error)
}

// width_px returns the total terminal width in pixels (cols × cell width
// as set by `resize`).
pub fn (t &Terminal) width_px() !u32 {
	mut v := u32(0)
	t.get_data(.width_px, &v)!
	return v
}

fn (t &Terminal) get_bool(data TerminalData) !bool {
	mut v := false
	t.get_data(data, &v)!
	return v
}

fn (t &Terminal) get_string(data TerminalData) !string {
	mut s := C.GhosttyString{}
	t.get_data(data, &s)!
	return s.to_v()
}

// get_color reads one color, or `none` when the terminal has no value for it
// (see `expect_no_value`). `context` names the public getter, for its panic.
fn (t &Terminal) get_color(data TerminalData, context string) ?ColorRGB {
	mut c := C.GhosttyColorRgb{}
	t.get_data(data, &c) or {
		expect_no_value(err, context)
		return none
	}
	return c.to_v()
}

fn (t &Terminal) get_palette(data TerminalData) !Palette {
	mut cp := [256]C.GhosttyColorRgb{}
	t.get_data(data, &cp[0])!
	return palette_from_c(cp)
}

// get_optional_size reads a size_t that uses NO_VALUE to mean unlimited.
// `context` names the public getter, for its panic.
fn (t &Terminal) get_optional_size(data TerminalData, context string) ?uint {
	mut v := uint(0)
	t.get_data(data, &v) or {
		expect_no_value(err, context)
		return none
	}
	return v
}
