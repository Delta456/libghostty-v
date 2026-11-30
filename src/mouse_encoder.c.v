module libghostty

// Mouse encoding (`mouse/encoder.h`): encodes mouse events into terminal
// escape sequences, supporting the X10, UTF-8, SGR, URxvt and SGR-Pixels
// mouse protocols.

struct C.GhosttyMouseEncoderImpl {}

@[typedef]
struct C.GhosttyMouseEncoderSize {
pub mut:
	size           uint
	screen_width   u32
	screen_height  u32
	cell_width     u32
	cell_height    u32
	padding_top    u32
	padding_bottom u32
	padding_right  u32
	padding_left   u32
}

fn C.ghostty_mouse_encoder_new(allocator &C.GhosttyAllocator, encoder &&C.GhosttyMouseEncoderImpl) i32
fn C.ghostty_mouse_encoder_free(encoder &C.GhosttyMouseEncoderImpl)
fn C.ghostty_mouse_encoder_set(encoder &C.GhosttyMouseEncoderImpl, option i32, value voidptr) i32
fn C.ghostty_mouse_encoder_set_from_terminal(encoder &C.GhosttyMouseEncoderImpl, terminal &C.GhosttyTerminalImpl) i32
fn C.ghostty_mouse_encoder_reset(encoder &C.GhosttyMouseEncoderImpl) i32
fn C.ghostty_mouse_encoder_encode(encoder &C.GhosttyMouseEncoderImpl, event &C.GhosttyMouseEventImpl, buf &u8, buf_len uint, out_written &uint) i32

// MouseTrackingMode selects which mouse events the terminal tracks
// (`GhosttyMouseTrackingMode`).
pub enum MouseTrackingMode as i32 {
	// none disables mouse reporting.
	none = 0
	// x10 is X10 mouse mode (mode 9).
	x10 = 1
	// normal reports button press/release only (mode 1000).
	normal = 2
	// button is button-event tracking (mode 1002).
	button = 3
	// any is any-event tracking (mode 1003).
	any = 4
}

// MouseFormat selects the wire format for mouse escape sequences
// (`GhosttyMouseFormat`).
pub enum MouseFormat as i32 {
	x10        = 0
	utf8       = 1
	sgr        = 2
	urxvt      = 3
	sgr_pixels = 4
}

// MouseEncoderOption identifies a mouse encoder option
// (`GhosttyMouseEncoderOption`). Each one has its own setter on
// MouseEncoder.
pub enum MouseEncoderOption as i32 {
	invalid = 0
	// event is the mouse tracking mode (MouseTrackingMode).
	event = 1
	// format is the mouse output format (MouseFormat).
	format = 2
	// size is the renderer size context (MouseEncoderSize).
	size = 3
	// any_button_pressed is whether any mouse button is pressed (bool).
	any_button_pressed = 4
	// track_last_cell is whether motion events that stay in the same cell
	// are skipped (bool). See `MouseEncoder.set_track_last_cell`.
	track_last_cell = 5
}

// MouseEncoderConfig configures `MouseEncoder.new`. Unset fields keep
// libghostty's defaults (tracking off, X10 format, no size, track-last-cell
// off).
@[params]
pub struct MouseEncoderConfig {
pub:
	tracking_mode      ?MouseTrackingMode
	format             ?MouseFormat
	size               ?MouseEncoderSize
	any_button_pressed ?bool
	track_last_cell    ?bool
	allocator          &C.GhosttyAllocator = unsafe { nil }
}

// MouseEncoderSize describes the rendered terminal geometry used to
// convert surface-space positions into encoded coordinates
// (`GhosttyMouseEncoderSize`).
pub struct MouseEncoderSize {
pub mut:
	// screen_width is the full screen width in pixels.
	screen_width u32
	// screen_height is the full screen height in pixels.
	screen_height u32
	// cell_width is the cell width in pixels. Must be non-zero.
	cell_width u32
	// cell_height is the cell height in pixels. Must be non-zero.
	cell_height u32
	// padding_top is the top padding in pixels.
	padding_top u32
	// padding_bottom is the bottom padding in pixels.
	padding_bottom u32
	// padding_right is the right padding in pixels.
	padding_right u32
	// padding_left is the left padding in pixels.
	padding_left u32
}

// check rejects sizes libghostty 1.0.2 can't handle (it overflows on them
// instead of failing): a zero cell size, padding that overflows 32 bits, or
// a screen more than 65535 cells across or down.
fn (s MouseEncoderSize) check() ! {
	max := u64(max_u32)
	if s.cell_width == 0 || s.cell_height == 0
		|| u64(s.padding_left) + s.padding_right > max
		|| u64(s.padding_top) + s.padding_bottom > max
		|| s.screen_width / s.cell_width > max_u16 || s.screen_height / s.cell_height > max_u16 {
		return GhosttyError{
			result: .invalid_value
		}
	}
}

fn (s MouseEncoderSize) to_c() C.GhosttyMouseEncoderSize {
	return C.GhosttyMouseEncoderSize{
		size:           sizeof(C.GhosttyMouseEncoderSize)
		screen_width:   s.screen_width
		screen_height:  s.screen_height
		cell_width:     s.cell_width
		cell_height:    s.cell_height
		padding_top:    s.padding_top
		padding_bottom: s.padding_bottom
		padding_right:  s.padding_right
		padding_left:   s.padding_left
	}
}

// MouseEncoder encodes mouse events into terminal escape sequences. It
// holds mutable encoder state and is not safe for concurrent use.
//
// Basic usage:
//  1. Create an encoder with `MouseEncoder.new`.
//  2. Configure options with the `set_*` methods or `set_from_terminal`.
//  3. Create mouse events, encode them with `encode`, and free them.
//  4. Free the encoder with `free` when done.
@[heap; noinit]
pub struct MouseEncoder {
mut:
	ptr &C.GhosttyMouseEncoderImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// MouseEncoder.new creates a mouse encoder.
//
// ```v
// mut enc := MouseEncoder.new(tracking_mode: .normal, format: .sgr,
//     size: MouseEncoderSize{ screen_width: 800, screen_height: 600, cell_width: 10, cell_height: 20 })!
// defer { enc.free() }
// ```
pub fn MouseEncoder.new(cfg MouseEncoderConfig) !&MouseEncoder {
	mut enc := &MouseEncoder{
		allocator: cfg.allocator
	}
	check(C.ghostty_mouse_encoder_new(cfg.allocator, &enc.ptr))!
	enc.apply(cfg) or {
		enc.free()
		return err
	}
	return enc
}

// free releases the encoder. Safe to call more than once.
pub fn (mut enc MouseEncoder) free() {
	if !isnil(enc.ptr) {
		C.ghostty_mouse_encoder_free(enc.ptr)
		enc.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyMouseEncoder` handle.
pub fn (enc &MouseEncoder) raw() &C.GhosttyMouseEncoderImpl {
	return enc.ptr
}

// set_tracking_mode sets which mouse events the encoder reports. If the
// mode is different from the current one, the encoder also forgets the
// cell remembered by `set_track_last_cell`.
pub fn (mut enc MouseEncoder) set_tracking_mode(mode MouseTrackingMode) ! {
	v := i32(mode)
	enc.set_opt(.event, &v)!
}

// set_format sets the format the encoder writes mouse events in. If the
// format is different from the current one, the encoder also forgets the
// cell remembered by `set_track_last_cell`.
pub fn (mut enc MouseEncoder) set_format(format MouseFormat) ! {
	v := i32(format)
	enc.set_opt(.format, &v)!
}

// set_size sets the screen and cell size the encoder uses to turn pixel
// positions into cells.
//
// If the size is different from the current one, the encoder also forgets
// the cell remembered by `set_track_last_cell`. Setting the same size again
// has no effect, so it is fine to call `set_size` before every event.
//
// A zero cell size, padding that overflows 32 bits, or a screen more than
// 65535 cells across or down fails with `.invalid_value`.
pub fn (mut enc MouseEncoder) set_size(s MouseEncoderSize) ! {
	s.check()!
	cs := s.to_c()
	enc.set_opt(.size, &cs)!
}

// set_any_button_pressed sets whether any mouse button is currently
// pressed. The encoder uses it to tell a drag from a hover.
pub fn (mut enc MouseEncoder) set_any_button_pressed(pressed bool) ! {
	enc.set_opt(.any_button_pressed, &pressed)!
}

// set_track_last_cell sets whether the encoder skips motion events that
// stay in the same cell. It is off by default, but most hosts should turn
// it on.
//
// When it is on, the encoder remembers the cell of the last event it
// reported. A motion event in that same cell produces no output, so the
// program only hears about motion when the pointer moves to a new cell.
// This matches xterm and Ghostty, and it is what most programs expect.
// Some programs treat any motion during a click as a drag, so without this
// a click with a slightly unsteady pointer may not count as a click.
//
// The encoder forgets the remembered cell, and reports the next motion
// event wherever it is, when any of these happen:
//
//   - The tracking mode, format or size changes.
//   - `set_track_last_cell(false)` is called.
//   - `reset()` is called.
//
// Setting the tracking mode, format or size to the value it already has is
// not a change. This means a host can call `set_from_terminal` and
// `set_size` before every event without losing the remembered cell.
//
// This setting has no effect with `.sgr_pixels`. That format reports
// positions in pixels, so it reports every motion event.
pub fn (mut enc MouseEncoder) set_track_last_cell(track bool) ! {
	enc.set_opt(.track_last_cell, &track)!
}

// set_from_terminal copies the terminal's current mouse tracking mode and
// format into the encoder. It does not change the size or whether a button
// is pressed.
//
// If the mode or format is different from the encoder's, the encoder also
// forgets the cell remembered by `set_track_last_cell`. If both are the
// same, nothing changes, so it is fine to call `set_from_terminal` before
// every event.
//
// The encoder and the terminal must not be used by another thread during
// this call.
pub fn (mut enc MouseEncoder) set_from_terminal(t &Terminal) ! {
	check(C.ghostty_mouse_encoder_set_from_terminal(enc.ptr, t.raw()))!
}

// reset clears the encoder's internal state, such as the cell remembered
// by `set_track_last_cell`.
pub fn (mut enc MouseEncoder) reset() ! {
	check(C.ghostty_mouse_encoder_reset(enc.ptr))!
}

// encode encodes a mouse event into a terminal escape sequence. Not all
// mouse events produce output; in that case an empty array is returned.
pub fn (mut enc MouseEncoder) encode(event &MouseEvent) ![]u8 {
	ptr := enc.ptr
	ev := event.ptr
	return encode_with_buf(128, fn [ptr, ev] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_mouse_encoder_encode(ptr, ev, buf, cap, written)
	})
}

// encode_string is `encode` returning a string.
pub fn (mut enc MouseEncoder) encode_string(event &MouseEvent) !string {
	return enc.encode(event)!.bytestr()
}

fn (mut enc MouseEncoder) apply(cfg MouseEncoderConfig) ! {
	if v := cfg.tracking_mode {
		enc.set_tracking_mode(v)!
	}
	if v := cfg.format {
		enc.set_format(v)!
	}
	if v := cfg.size {
		enc.set_size(v)!
	}
	if v := cfg.any_button_pressed {
		enc.set_any_button_pressed(v)!
	}
	if v := cfg.track_last_cell {
		enc.set_track_last_cell(v)!
	}
}

fn (mut enc MouseEncoder) set_opt(opt MouseEncoderOption, value voidptr) ! {
	check(C.ghostty_mouse_encoder_set(enc.ptr, i32(opt), value))!
}
