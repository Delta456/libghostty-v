module libghostty

// Terminal emulator state (`terminal.h`).
//
// The Terminal type and its lifecycle, writing and scrolling live here.
// Option setters are in terminal_opt.c.v, data getters in terminal_data.c.v,
// effect callbacks in terminal_effect.c.v and VT continuations in
// terminal_continuation.c.v.

fn C.ghostty_terminal_new(allocator &C.GhosttyAllocator, terminal &&C.GhosttyTerminalImpl, cols u16, rows u16) i32
fn C.ghostty_terminal_free(terminal &C.GhosttyTerminalImpl)
fn C.ghostty_terminal_reset(terminal &C.GhosttyTerminalImpl)
fn C.ghostty_terminal_resize(terminal &C.GhosttyTerminalImpl, cols u16, rows u16, cell_width_px u32, cell_height_px u32) i32
fn C.ghostty_terminal_set(terminal &C.GhosttyTerminalImpl, option i32, value voidptr) i32
fn C.ghostty_terminal_vt_write(terminal &C.GhosttyTerminalImpl, data &u8, len uint)
fn C.ghostty_terminal_vt_write_until(terminal &C.GhosttyTerminalImpl, data &u8, len uint, boundaries u32, out &C.GhosttyTerminalWriteStop) i32
fn C.ghostty_terminal_continuation_write(terminal &C.GhosttyTerminalImpl, writer C.GhosttyWriter) i32
fn C.ghostty_terminal_continuation_buf(terminal &C.GhosttyTerminalImpl, buf &u8, buf_len uint, out_written &uint) i32
fn C.ghostty_terminal_continuation_alloc(terminal &C.GhosttyTerminalImpl, allocator &C.GhosttyAllocator, out_ptr &&u8, out_len &uint) i32
fn C.ghostty_terminal_scroll_viewport(terminal &C.GhosttyTerminalImpl, behavior C.GhosttyTerminalScrollViewport) i32
fn C.ghostty_terminal_compression_activity(terminal &C.GhosttyTerminalImpl, out_activity &u64) i32
fn C.ghostty_terminal_compress(terminal &C.GhosttyTerminalImpl, mode i32, out_result &i32) i32
fn C.ghostty_terminal_get(terminal &C.GhosttyTerminalImpl, data i32, out voidptr) i32
fn C.ghostty_terminal_get_multi(terminal &C.GhosttyTerminalImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32

@[typedef]
struct C.GhosttyTerminalWriteStop {
pub mut:
	size       uint
	consumed   uint
	reached    u32
	kind       i32
	introducer i32
	end        i32
	byte       u8
}

@[typedef]
union C.GhosttyTerminalScrollViewportValue {
pub mut:
	delta        int
	row          uint
	delta_prompt int
}

@[typedef]
struct C.GhosttyTerminalScrollViewport {
pub mut:
	tag   i32
	value C.GhosttyTerminalScrollViewportValue
}

@[typedef]
struct C.GhosttyTerminalScrollbar {
pub mut:
	total  u64
	offset u64
	len    u64
}

@[typedef]
struct C.GhosttyTerminalMemoryUsage {
pub mut:
	size                       uint
	compression_supported      bool
	primary_pages              u64
	primary_virtual_bytes      u64
	primary_resident_bytes     u64
	primary_compressed_pages   u64
	primary_compressed_bytes   u64
	primary_image_bytes        u64
	alternate_pages            u64
	alternate_virtual_bytes    u64
	alternate_resident_bytes   u64
	alternate_compressed_pages u64
	alternate_compressed_bytes u64
	alternate_image_bytes      u64
}

@[typedef]
struct C.GhosttyTerminalModeConfig {
pub mut:
	mode  u16
	value bool
}

// TerminalOption mirrors `GhosttyTerminalOption`, the option identifiers
// accepted by `ghostty_terminal_set`. The typed `set_*` / `on_*` methods
// cover all of them; this enum is exposed for direct C calls via `raw()`.
pub enum TerminalOption as i32 {
	invalid                       = 0
	userdata                      = 1
	write_pty                     = 2
	bell                          = 3
	enquiry                       = 4
	xtversion                     = 5
	title_changed                 = 6
	size                          = 7
	color_scheme                  = 8
	device_attributes             = 9
	title                         = 10
	pwd                           = 11
	color_foreground              = 12
	color_background              = 13
	color_cursor                  = 14
	color_palette                 = 15
	kitty_image_storage_limit     = 16
	kitty_image_medium_file       = 17
	kitty_image_medium_temp_file  = 18
	kitty_image_medium_shared_mem = 19
	apc_max_bytes                 = 20
	apc_max_bytes_kitty           = 21
	selection                     = 22
	default_cursor_style          = 23
	default_cursor_blink          = 24
	glyph_protocol                = 25
	pwd_changed                   = 26
	clipboard_write               = 27
	scrollback_max_bytes          = 28
	scrollback_max_lines          = 29
	desktop_notification          = 30
	progress_report               = 31
	continuation_max_bytes        = 32
	title_report                  = 33
	mode_default                  = 34
	mode                          = 35
	unknown_sequence              = 36
	unknown_max_bytes             = 37
	terminfo_name                 = 38
	clipboard_read                = 39
	clipboard_write_max_bytes     = 40
	resize_pull_scrollback        = 41
	render_hold                   = 42
	semantic_prompt               = 43
	reset                         = 44
	xt_checksum_report            = 45
	xt_checksum_extension         = 46
	program_status                = 47
	resize_window                 = 48
}

// Screen identifies one of the terminal's screen buffers
// (`GhosttyTerminalScreen`).
pub enum Screen as i32 {
	// primary is the primary (normal) screen.
	primary = 0
	// alternate is the alternate screen.
	alternate = 1
}

// CompressionMode selects how much scrollback compression work
// `compress` performs (`GhosttyTerminalCompressionMode`).
pub enum CompressionMode as i32 {
	// incremental performs one bounded step of compression work.
	incremental = 0
	// full compresses all eligible scrollback in one call.
	full = 1
}

// CompressionResult is the outcome of `compress`
// (`GhosttyTerminalCompressionResult`).
pub enum CompressionResult as i32 {
	// unsupported means this build of libghostty cannot compress scrollback.
	unsupported = 0
	// pending means another incremental step should run while the terminal
	// remains idle.
	pending = 1
	// complete means no further work is needed until the activity token
	// (see `compression_activity`) changes.
	complete = 2
}

// StringKind is the kind of control string a `WriteStop`
// refers to (`GhosttyTerminalStringKind`).
pub enum StringKind as i32 {
	apc = 0
	dcs = 1
	osc = 2
}

// StringIntroducer is how a control string started
// (`GhosttyTerminalStringIntroducer`).
pub enum StringIntroducer as i32 {
	// esc is a 7-bit ESC introducer (e.g. ESC _ for APC).
	esc = 0
	// c1 is an 8-bit C1 control byte (e.g. 0x9F for APC).
	c1 = 1
}

// StringEnd is how a control string ended
// (`GhosttyTerminalStringEnd`).
pub enum StringEnd as i32 {
	// st_esc means the string ended with ESC \. The stop lands on the ESC;
	// the backslash is not yet consumed.
	st_esc = 0
	// st_c1 means the string ended with the 8-bit ST (0x9C).
	st_c1 = 1
	// cancelled means CAN (0x18) or SUB (0x1A) cancelled the string.
	cancelled = 2
	// aborted means another control byte aborted the string (possibly
	// starting a new one on the same byte).
	aborted = 3
	// bel means the string ended with BEL (0x07). Only OSC strings end this way.
	bel = 4
}

// WriteStop describes where `vt_write_until` stopped and why.
//
// Fields that don't apply to a stop are zero. Zero is also a valid value for
// `kind`, `introducer` and `end`, so check `reached` to see which apply.
pub struct WriteStop {
pub:
	// consumed is the number of input bytes processed.
	consumed int
	// reached is the set of boundaries reached on the last consumed byte;
	// empty when all input was consumed without reaching one.
	reached Boundary
	// kind is the kind of string that started or ended.
	kind StringKind
	// introducer is how the string started (start boundaries only).
	introducer StringIntroducer
	// end is how the string ended (end boundaries only).
	end StringEnd
	// byte is the last consumed byte.
	byte u8
}

// ModeConfig pairs a terminal mode with a value
// (`GhosttyTerminalModeConfig`). Used for `TerminalConfig.mode_defaults`.
pub struct ModeConfig {
pub:
	mode  Mode
	value bool
}

// TerminalConfig configures `Terminal.new`. Every `?T` field left as `none`
// keeps libghostty's default. Callback fields (`on_*`) register effect
// handlers; they can also be set later with the matching `Terminal.on_*`
// method.
@[params]
pub struct TerminalConfig {
pub:
	// cols and rows are the terminal size in cells. Both must be > 0.
	cols u16 = 80
	rows u16 = 24
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
	// max_scrollback_bytes sets the approximate maximum scrollback
	// allocation in bytes (page granularity). See `set_scrollback_max_bytes`.
	// The default, 10,000 bytes, keeps only about one page of history.
	max_scrollback_bytes ?uint
	// max_scrollback_lines sets the approximate maximum number of physical
	// scrollback lines (page granularity). See `set_scrollback_max_lines`.
	// Whichever limit is reached first applies, so for more than a page of
	// history raise `max_scrollback_bytes` too.
	max_scrollback_lines ?uint
	// continuation_max_bytes enables replay-safe VT continuation tracking
	// and sets the maximum retained byte count. Zero disables tracking.
	continuation_max_bytes ?uint
	// kitty_clipboard_write_max_bytes limits a single Kitty clipboard
	// (OSC 5522) write. Default 64 MiB; max_u64 removes the limit.
	kitty_clipboard_write_max_bytes ?uint
	// title_report enables replies to CSI 21 t title queries (default off,
	// since a program could inject a title it set into the pty stream).
	title_report ?bool
	// checksum_report enables replies to DECRQCRA checksum requests
	// (default off). See `set_checksum_report`.
	checksum_report ?bool
	// checksum_flags sets how screen checksums are calculated.
	checksum_flags ?ChecksumFlags
	// resize_pull_scrollback controls whether a resize may pull rows out of
	// scrollback back into view (default true). See `set_resize_pull_scrollback`.
	resize_pull_scrollback ?bool
	// mode_defaults sets reset defaults for modes (also updating their
	// current values). Modes that cannot have defaults make creation fail.
	mode_defaults []ModeConfig
	// unknown_max_bytes sets the bytes kept for each unsupported APC/OSC
	// sequence. Zero (default) disables capture. See `on_unknown_sequence`.
	unknown_max_bytes ?uint
	// terminfo_name is reported for XTGETTCAP TN queries (max 128 bytes).
	terminfo_name ?string
	// Effect callbacks; see the corresponding `Terminal.on_*` method.
	on_write_pty            ?WritePtyFn
	on_bell                 ?BellFn
	on_clipboard_write      ?ClipboardWriteFn
	on_clipboard_read       ?ClipboardReadFn
	on_desktop_notification ?DesktopNotificationFn
	on_title_changed        ?TitleChangedFn
	on_pwd_changed          ?PWDChangedFn
	on_progress_report      ?ProgressReportFn
	on_program_status       ?ProgramStatusFn
	on_enquiry              ?EnquiryFn
	on_xtversion            ?XtversionFn
	on_size                 ?SizeFn
	on_color_scheme         ?ColorSchemeFn
	on_device_attributes    ?DeviceAttributesFn
	on_unknown_sequence     ?UnknownSequenceFn
	on_render_hold          ?RenderHoldFn
	on_semantic_prompt      ?SemanticPromptFn
	on_reset                ?ResetFn
	on_window_resize        ?WindowResizeFn
}

// Boundary is a set of parser boundaries `vt_write_until` can stop at
// (`GhosttyTerminalBoundary`): `.apc_start | .apc_end`.
@[flag]
pub enum Boundary as u32 {
	ground    // the parser returns to the ground state
	apc_start // the byte that starts an APC string
	apc_end   // the byte that ends an APC string
	dcs_start // the byte that starts a DCS string
	dcs_end   // the byte that ends a DCS string
	osc_start // the byte that starts an OSC string
	osc_end   // the byte that ends an OSC string
}

// Boundary.empty returns a `Boundary` with no flags set. Use it in your code,
// where V does not resolve the built-in `Boundary.zero()`.
pub fn Boundary.empty() Boundary {
	return Boundary.zero()
}

// ChecksumFlags controls how the terminal calculates DECRQCRA screen
// checksums. The bits match the parameter of XTCHECKSUM (CSI Ps # y) and
// xterm's checksumExtension resource. Zero calculates checksums the way a
// real DEC terminal does. See `set_checksum_report` / `set_checksum_flags`.
@[flag]
pub enum ChecksumFlags as u8 {
	no_negate          // don't negate the result
	no_attributes      // don't add each cell's video attributes
	keep_spaces        // don't omit blanks
	unwritten_as_space // count never-written cells as spaces
	full_codepoint     // use full codepoints instead of DEC 8-bit values
}

// ChecksumFlags.empty returns a `ChecksumFlags` with no flags set. Use it in your code,
// where V does not resolve the built-in `ChecksumFlags.zero()`.
pub fn ChecksumFlags.empty() ChecksumFlags {
	return ChecksumFlags.zero()
}

// Terminal is a Ghostty VT terminal: feed it VT-encoded output from a
// program with `vt_write` and query or render the resulting screen state.
//
// A Terminal is stateful, not thread-safe, and not reentrant: serialize
// every call that touches it, including calls on objects derived from it
// (formatters, render states, grid refs, …). Effect callbacks run
// synchronously during terminal operations, and so does the writer that
// `Formatter.format`, `snapshot_encode` or `continuation_write` streams
// into. They may read the terminal but not change it: writing, pasting,
// resetting, resizing and freeing panic there, and setters, scrolling,
// `compress`, render state updates, search selection and
// `SnapshotDecoder.next` fail (a selection gesture event panics, as it
// cannot return an error).
// Do such work after the call returns. A callback replaced or cleared there
// (`on_*`) changes at once, even for the rest of the running call; one
// registered where none was starts once it returns.
// Call `free()` when done.
//
// Always use the `&Terminal` returned by the constructor and never copy the
// struct by value (`c := *t`): a copy shares the C handle, so freeing both is
// a double free, and callbacks registered on a copy point at the copy.
@[heap; noinit]
pub struct Terminal {
mut:
	ptr       &C.GhosttyTerminalImpl = unsafe { nil }
	allocator &C.GhosttyAllocator    = unsafe { nil }
	// busy names the call running inside libghostty that can fire callbacks
	// (vt_write, paste, …); '' when idle. See `enter`.
	busy string
	// reading names a call that streams the terminal to a V writer
	// (`Formatter.format`, `snapshot_encode`, `continuation_write`): the
	// writer may read the terminal but not change it until the call returns.
	reading string
	// Registered effect handlers (see terminal_effect.c.v).
	cb_write_pty            ?WritePtyFn
	cb_bell                 ?BellFn
	cb_clipboard_write      ?ClipboardWriteFn
	cb_clipboard_read       ?ClipboardReadFn
	cb_desktop_notification ?DesktopNotificationFn
	cb_title_changed        ?TitleChangedFn
	cb_pwd_changed          ?PWDChangedFn
	cb_progress_report      ?ProgressReportFn
	cb_program_status       ?ProgramStatusFn
	cb_enquiry              ?EnquiryFn
	cb_xtversion            ?XtversionFn
	cb_size                 ?SizeFn
	cb_color_scheme         ?ColorSchemeFn
	cb_device_attributes    ?DeviceAttributesFn
	cb_unknown_sequence     ?UnknownSequenceFn
	cb_render_hold          ?RenderHoldFn
	cb_semantic_prompt      ?SemanticPromptFn
	cb_reset                ?ResetFn
	cb_window_resize        ?WindowResizeFn
	// effect_buf keeps the last enquiry/xtversion reply alive after the
	// callback returns, as libghostty reads it afterwards.
	effect_buf []u8
	// pending_effects are `on_*` registrations made from a callback, applied
	// when the call returns (see `set_effect`).
	pending_effects []PendingEffect
}

// Terminal.new creates a terminal of `cols`×`rows` cells and applies the
// rest of `cfg`.
//
// ```v
// mut t := Terminal.new(cols: 80, rows: 24)!
// defer { t.free() }
// ```
pub fn Terminal.new(cfg TerminalConfig) !&Terminal {
	mut t := &Terminal{
		allocator: cfg.allocator
	}
	check(C.ghostty_terminal_new(cfg.allocator, &t.ptr, cfg.cols, cfg.rows))!
	t.apply_config(cfg) or {
		t.free()
		return err
	}
	return t
}

// free releases the terminal. It is safe to call more than once. It panics
// when called from one of the terminal's callbacks or writers, or from the
// reader of a `SnapshotDecoder` restoring it.
pub fn (mut t Terminal) free() {
	if t.busy != '' || t.reading != '' {
		during := if t.busy != '' { t.busy } else { t.reading }
		panic('libghostty: Terminal.free called while ${during} is using the same terminal; free it after the call returns')
	}
	if !isnil(t.ptr) {
		C.ghostty_terminal_free(t.ptr)
		t.ptr = unsafe { nil }
	}
	t.effect_buf = []u8{}
	t.pending_effects = []PendingEffect{}
}

// raw returns the underlying `GhosttyTerminal` handle for direct C calls.
pub fn (t &Terminal) raw() &C.GhosttyTerminalImpl {
	return t.ptr
}

// reset performs a full terminal reset (RIS), keeping the size. It doesn't
// call `on_reset`, which reports resets the program in the terminal asks for
// (ESC c).
pub fn (mut t Terminal) reset() {
	t.enter(@METHOD)
	C.ghostty_terminal_reset(t.ptr)
	t.leave()
}

// resize changes the terminal size in cells and records the cell size in
// pixels (used for pixel size reports and image placement; 0 if unknown).
pub fn (mut t Terminal) resize(cols u16, rows u16, cell_width_px u32, cell_height_px u32) ! {
	t.enter(@METHOD)
	defer { t.leave() }
	check(C.ghostty_terminal_resize(t.ptr, cols, rows, cell_width_px, cell_height_px))!
}

// vt_write feeds VT-encoded bytes (program output) into the terminal.
// Partial escape sequences are buffered across calls. It never fails:
// malformed input is handled gracefully.
pub fn (mut t Terminal) vt_write(data []u8) {
	if data.len > 0 {
		t.enter(@METHOD)
		C.ghostty_terminal_vt_write(t.ptr, data.data, uint(data.len))
		t.leave()
	}
}

// vt_write_string is `vt_write` for a string.
pub fn (mut t Terminal) vt_write_string(s string) {
	if s != '' {
		t.enter(@METHOD)
		C.ghostty_terminal_vt_write(t.ptr, s.str, uint(s.len))
		t.leave()
	}
}

// write implements `io.Writer`, so a terminal can be the destination of
// `io.cp`, `fmt`-style helpers, etc. It never fails.
pub fn (mut t Terminal) write(buf []u8) !int {
	t.vt_write(buf)
	return buf.len
}

// vt_write_until works like `vt_write` but stops right after the first
// byte that reaches one of `boundaries` (a `Boundary` set).
// Only the consumed bytes are processed (and only they trigger callbacks);
// pass `data[stop.consumed..]` to the next call. Feeding every byte this
// way leaves the terminal in the same state as a single `vt_write`.
//
// When all input is consumed without reaching a boundary, the returned
// stop has `consumed == data.len` and an empty `reached` (not an error).
// An empty or undefined `boundaries` set returns `.invalid_value` and
// consumes nothing.
//
// ```v
// mut rest := data.clone()
// for rest.len > 0 {
//     stop := t.vt_write_until(rest, Boundary.apc_start | Boundary.apc_end)!
//     rest = rest[stop.consumed..]
//     if stop.reached.has(.apc_end) { /* string ended */ }
// }
// ```
pub fn (mut t Terminal) vt_write_until(data []u8, boundaries Boundary) !WriteStop {
	mut out := C.GhosttyTerminalWriteStop{
		size: sizeof(C.GhosttyTerminalWriteStop)
	}
	ptr := if data.len > 0 { &u8(data.data) } else { &u8(unsafe { nil }) }
	t.enter(@METHOD)
	r := C.ghostty_terminal_vt_write_until(t.ptr, ptr, uint(data.len), u32(boundaries),
		&out)
	t.leave()
	check_allow(r, .no_value)!
	return WriteStop{
		consumed:   int(out.consumed)
		reached:    unsafe { Boundary(out.reached) }
		kind:       unsafe { StringKind(out.kind) }
		introducer: unsafe { StringIntroducer(out.introducer) }
		end:        unsafe { StringEnd(out.end) }
		byte:       out.byte
	}
}

// scroll_viewport_top scrolls the viewport to the top of scrollback.
pub fn (mut t Terminal) scroll_viewport_top() ! {
	t.scroll_viewport(C.GhosttyTerminalScrollViewport{ tag: i32(ScrollViewportTag.top) })!
}

// scroll_viewport_bottom scrolls the viewport to the bottom (active area).
pub fn (mut t Terminal) scroll_viewport_bottom() ! {
	t.scroll_viewport(C.GhosttyTerminalScrollViewport{ tag: i32(ScrollViewportTag.bottom) })!
}

// scroll_viewport_delta scrolls the viewport by `delta` rows (negative is
// up, positive is down).
pub fn (mut t Terminal) scroll_viewport_delta(delta int) ! {
	mut sv := C.GhosttyTerminalScrollViewport{
		tag: i32(ScrollViewportTag.delta)
	}
	unsafe {
		sv.value.delta = delta
	}
	t.scroll_viewport(sv)!
}

// scroll_viewport_row scrolls the viewport to an absolute row offset from
// the top of the scrollable area, in the same coordinate space as
// `Scrollbar.offset`. The value is clamped to the available range.
pub fn (mut t Terminal) scroll_viewport_row(row uint) ! {
	mut sv := C.GhosttyTerminalScrollViewport{
		tag: i32(ScrollViewportTag.row)
	}
	unsafe {
		sv.value.row = row
	}
	t.scroll_viewport(sv)!
}

// scroll_viewport_prompt scrolls by a number of shell prompts instead of
// rows: a negative delta moves to earlier prompts, a positive one to later
// prompts. Prompts are only known if the shell marks them with OSC 133.
// If delta is zero or there are no prompts in that direction the viewport
// doesn't move; with fewer prompts than requested it stops at the last one
// found. Moving down past the last prompt can scroll to the bottom.
pub fn (mut t Terminal) scroll_viewport_prompt(delta int) ! {
	mut sv := C.GhosttyTerminalScrollViewport{
		tag: i32(ScrollViewportTag.delta_prompt)
	}
	unsafe {
		sv.value.delta_prompt = delta
	}
	t.scroll_viewport(sv)!
}

// compression_activity returns the opaque scrollback-compression activity
// token. Only equality comparisons between tokens are meaningful: when it
// changes, there may be new compression work to do.
pub fn (t &Terminal) compression_activity() !u64 {
	mut v := u64(0)
	check(C.ghostty_terminal_compression_activity(t.ptr, &v))!
	return v
}

// compress performs caller-driven scrollback compression, typically while
// the terminal is idle. Calls must be serialized with all other access; it
// fails when called from one of the terminal's callbacks.
pub fn (mut t Terminal) compress(mode CompressionMode) !CompressionResult {
	t.check_idle(@METHOD)!
	mut r := i32(0)
	check(C.ghostty_terminal_compress(t.ptr, i32(mode), &r))!
	return unsafe { CompressionResult(r) }
}

fn (t &Terminal) set_opt(opt TerminalOption, value voidptr) ! {
	t.check_idle('Terminal.set_${opt}')!
	check(C.ghostty_terminal_set(t.ptr, i32(opt), value))!
}

fn (t &Terminal) get_data(data TerminalData, out voidptr) ! {
	check(C.ghostty_terminal_get(t.ptr, i32(data), out))!
}

fn (mut t Terminal) apply_config(cfg TerminalConfig) ! {
	if v := cfg.max_scrollback_bytes {
		t.set_scrollback_max_bytes(v)!
	}
	if v := cfg.max_scrollback_lines {
		t.set_scrollback_max_lines(v)!
	}
	if v := cfg.continuation_max_bytes {
		t.set_continuation_max_bytes(v)!
	}
	if v := cfg.kitty_clipboard_write_max_bytes {
		t.set_kitty_clipboard_write_max_bytes(v)!
	}
	if v := cfg.title_report {
		t.set_title_report(v)!
	}
	if v := cfg.checksum_report {
		t.set_checksum_report(v)!
	}
	if v := cfg.checksum_flags {
		t.set_checksum_flags(v)!
	}
	if v := cfg.resize_pull_scrollback {
		t.set_resize_pull_scrollback(v)!
	}
	for m in cfg.mode_defaults {
		t.set_mode_default(m.mode, m.value)!
	}
	if v := cfg.unknown_max_bytes {
		t.set_unknown_max_bytes(v)!
	}
	if v := cfg.terminfo_name {
		t.set_terminfo_name(v)!
	}
	// Install the callbacks (each `on_*` stores it and enables its effect).
	t.on_write_pty(cfg.on_write_pty)
	t.on_bell(cfg.on_bell)
	t.on_clipboard_write(cfg.on_clipboard_write)
	t.on_clipboard_read(cfg.on_clipboard_read)
	t.on_desktop_notification(cfg.on_desktop_notification)
	t.on_title_changed(cfg.on_title_changed)
	t.on_pwd_changed(cfg.on_pwd_changed)
	t.on_progress_report(cfg.on_progress_report)
	t.on_program_status(cfg.on_program_status)
	t.on_enquiry(cfg.on_enquiry)
	t.on_xtversion(cfg.on_xtversion)
	t.on_size(cfg.on_size)
	t.on_color_scheme(cfg.on_color_scheme)
	t.on_device_attributes(cfg.on_device_attributes)
	t.on_unknown_sequence(cfg.on_unknown_sequence)
	t.on_render_hold(cfg.on_render_hold)
	t.on_semantic_prompt(cfg.on_semantic_prompt)
	t.on_reset(cfg.on_reset)
	t.on_window_resize(cfg.on_window_resize)
}

fn (mut t Terminal) scroll_viewport(sv C.GhosttyTerminalScrollViewport) ! {
	t.check_idle('Terminal.scroll_viewport')!
	check(C.ghostty_terminal_scroll_viewport(t.ptr, sv))!
}

// check_idle fails when a callback of this terminal is running, or a V writer
// that a call streams the terminal into: changing the terminal while
// libghostty is in the middle of processing or reading it is not supported.
fn (t &Terminal) check_idle(call string) ! {
	if t.busy != '' {
		return error('libghostty: ${call} called from a callback of the same terminal (or a reader restoring it) during ${t.busy}; do it after the call returns')
	}
	if t.reading != '' {
		return error('libghostty: ${call} called from the writer of ${t.reading} on the same terminal; do it after the call returns')
	}
}

// while_reading runs `f` (a call streaming the terminal into a V writer) with
// the terminal marked as being read, so the writer can't change it. Effects
// registered meanwhile are applied when it ends.
fn (t &Terminal) while_reading(call string, f fn () !) ! {
	mut m := unsafe { t }
	prev := m.reading
	m.reading = call
	defer {
		m.reading = prev
		m.apply_pending_effects()
	}
	f()!
}

// enter marks the terminal busy for a call that can fire callbacks (or, for
// `SnapshotDecoder.next`, run the reader restoring it), and panics if such a
// call of this terminal is already running: libghostty
// does not support re-entering a terminal from its own callbacks (it would
// corrupt the terminal), and does not check for it.
fn (mut t Terminal) enter(call string) {
	if t.busy != '' {
		panic('libghostty: ${call} called from a callback of the same terminal (or a reader restoring it) during ${t.busy}; defer the work until the call returns')
	}
	if t.reading != '' {
		panic('libghostty: ${call} called from the writer of ${t.reading} on the same terminal; do it after the call returns')
	}
	t.busy = call
}

fn (mut t Terminal) leave() {
	t.busy = ''
	t.apply_pending_effects()
}

enum ScrollViewportTag as i32 {
	top          = 0
	bottom       = 1
	delta        = 2
	row          = 3
	delta_prompt = 4
}
