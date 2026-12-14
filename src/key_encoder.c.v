module libghostty

// Key encoding (`key/encoder.h`): encodes key events into terminal escape
// sequences, supporting both legacy encoding and the Kitty keyboard
// protocol.

struct C.GhosttyKeyEncoderImpl {}

fn C.ghostty_key_encoder_new(allocator &C.GhosttyAllocator, encoder &&C.GhosttyKeyEncoderImpl) i32

fn C.ghostty_key_encoder_free(encoder &C.GhosttyKeyEncoderImpl)

fn C.ghostty_key_encoder_set(encoder &C.GhosttyKeyEncoderImpl, option i32, value voidptr) i32

fn C.ghostty_key_encoder_set_from_terminal(encoder &C.GhosttyKeyEncoderImpl, terminal &C.GhosttyTerminalImpl) i32

fn C.ghostty_key_encoder_encode(encoder &C.GhosttyKeyEncoderImpl, event &C.GhosttyKeyEventImpl, buf &u8, buf_len uint, out_written &uint) i32

// OptionAsAlt determines whether the macOS "option" key is treated as
// "alt" (`GhosttyOptionAsAlt`).
pub enum OptionAsAlt as i32 {
	// false_ means the option key is not treated as alt.
	false_ = 0
	// true_ means the option key is treated as alt.
	true_ = 1
	// left means only the left option key is treated as alt.
	left = 2
	// right means only the right option key is treated as alt.
	right = 3
}

// KeyEncoderOption identifies an encoder configuration option
// (`GhosttyKeyEncoderOption`). Most take a bool and are set with
// `KeyEncoder.set_bool`; `.kitty_flags` and `.macos_option_as_alt` have
// their own setters.
pub enum KeyEncoderOption as i32 {
	invalid = 0
	// cursor_key_application is DEC mode 1: cursor key application mode (bool).
	cursor_key_application = 1
	// keypad_key_application is DEC mode 66: keypad key application mode (bool).
	keypad_key_application = 2
	// ignore_keypad_with_numlock is DEC mode 1035 (bool).
	ignore_keypad_with_numlock = 3
	// alt_esc_prefix is DEC mode 1036: alt sends escape prefix (bool).
	alt_esc_prefix = 4
	// modify_other_keys_state_2 is xterm modifyOtherKeys mode 2 (bool).
	modify_other_keys_state_2 = 5
	// kitty_flags is the Kitty keyboard protocol flags (KittyKeyFlags).
	kitty_flags = 6
	// macos_option_as_alt is the macOS option-as-alt setting (OptionAsAlt).
	macos_option_as_alt = 7
	// backarrow_key_mode is backarrow key mode (bool). When false (the
	// default) backspace emits 0x7f; when true, 0x08.
	backarrow_key_mode = 8
	// win32_input encodes each key event as a Windows key record (bool,
	// default false). A Windows console host reads this format after it
	// turns on `mode_win32_input`. Each record is an escape sequence of the
	// form `CSI Vk ; Sc ; Uc ; Kd ; Cs ; Rc _`; the win32-input-mode
	// specification
	// (https://github.com/microsoft/terminal/blob/main/doc/specs/%234999%20-%20Improved%20keyboard%20handling%20in%20Conpty.md)
	// describes each field.
	//
	// `KeyEncoder.set_from_terminal` resets this option to false, even when
	// the terminal has `mode_win32_input` on, so set it again after each
	// call. The terminal can't make this choice on its own: a Windows
	// console keeps mode 9001 on for as long as it runs, but a program in
	// that console can still ask for plain bytes instead, by enabling
	// ENABLE_VIRTUAL_TERMINAL_INPUT.
	//
	// Kitty keyboard flags take precedence over this option: while any
	// Kitty flag is set, it has no effect.
	//
	// Key releases produce records too, not only presses and repeats,
	// because the console host expects one for every release. Pass release
	// events to `KeyEncoder.encode` and send what it returns.
	//
	// A key event's Windows key data (`KeyEvent.set_win32`) makes the
	// records match the keyboard layout; without it the encoder works the
	// codes out itself.
	win32_input = 9
}

// KeyEncoderConfig configures `KeyEncoder.new`. Unset fields keep
// libghostty's defaults (all modes off, Kitty protocol disabled).
@[params]
pub struct KeyEncoderConfig {
pub:
	kitty_flags   ?KittyKeyFlags
	option_as_alt ?OptionAsAlt
	allocator     &C.GhosttyAllocator = unsafe { nil }
}

// KeyEncoder encodes key events into terminal escape sequences. It holds
// mutable encoding options and is not safe for concurrent use.
//
// Basic usage:
//  1. Create an encoder with `KeyEncoder.new`.
//  2. Configure options with the `set_*` methods or `set_from_terminal`.
//  3. Create key events, encode them with `encode`, and free them.
//  4. Free the encoder with `free` when done.
@[heap; noinit]
pub struct KeyEncoder {
mut:
	ptr &C.GhosttyKeyEncoderImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// KeyEncoder.new creates a key encoder.
//
// ```v
// mut enc := KeyEncoder.new(kitty_flags: libghostty.kitty_key_all)!
// defer { enc.free() }
// ```
pub fn KeyEncoder.new(cfg KeyEncoderConfig) !&KeyEncoder {
	mut enc := &KeyEncoder{
		allocator: cfg.allocator
	}
	check(C.ghostty_key_encoder_new(cfg.allocator, &enc.ptr))!
	enc.apply(cfg) or {
		enc.free()
		return err
	}
	return enc
}

// free releases the encoder. Safe to call more than once.
pub fn (mut enc KeyEncoder) free() {
	if !isnil(enc.ptr) {
		C.ghostty_key_encoder_free(enc.ptr)
		enc.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyKeyEncoder` handle.
pub fn (enc &KeyEncoder) raw() &C.GhosttyKeyEncoderImpl {
	return enc.ptr
}

// set_bool sets a boolean encoder option. It returns a GhosttyError with
// `.invalid_value` for an option that takes another type.
pub fn (mut enc KeyEncoder) set_bool(opt KeyEncoderOption, val bool) ! {
	// libghostty reads the value as the option's own type, and the
	// option-as-alt enum is wider than a bool. It can't detect the mismatch,
	// so reject it here.
	if opt in [.kitty_flags, .macos_option_as_alt] {
		return GhosttyError{
			result: .invalid_value
		}
	}
	check(C.ghostty_key_encoder_set(enc.ptr, i32(opt), &val))!
}

// set_kitty_flags sets the Kitty keyboard protocol flags.
pub fn (mut enc KeyEncoder) set_kitty_flags(flags KittyKeyFlags) ! {
	v := u8(flags)
	check(C.ghostty_key_encoder_set(enc.ptr, i32(KeyEncoderOption.kitty_flags), &v))!
}

// set_option_as_alt sets the macOS option-as-alt behavior.
pub fn (mut enc KeyEncoder) set_option_as_alt(val OptionAsAlt) ! {
	v := i32(val)
	check(C.ghostty_key_encoder_set(enc.ptr, i32(KeyEncoderOption.macos_option_as_alt),
		&v))!
}

// set_from_terminal reads the terminal's current modes and flags and
// applies them to the encoder: cursor key application mode, keypad mode,
// alt escape prefix, backarrow key mode, ignore keypad with numlock,
// modifyOtherKeys state, and Kitty keyboard protocol flags, replacing any
// values set earlier.
//
// Two options can't be read from the terminal, so this call resets them to
// their defaults. Set them again afterward if you need them:
// - the macOS option-as-alt setting is reset to `.false_`; use
//   `set_option_as_alt` to change it.
// - `.win32_input` is reset to false, even when the terminal has
//   `mode_win32_input` on; use `set_bool` to change it.
//
// The caller must serialize access to both the encoder and the terminal
// during this call.
pub fn (mut enc KeyEncoder) set_from_terminal(t &Terminal) ! {
	check(C.ghostty_key_encoder_set_from_terminal(enc.ptr, t.raw()))!
}

// encode encodes a key event into a terminal escape sequence. Not all key
// events produce output (e.g. unmodified modifier keys); in that case an
// empty array is returned.
pub fn (mut enc KeyEncoder) encode(event &KeyEvent) ![]u8 {
	ptr := enc.ptr
	ev := event.ptr
	return encode_with_buf(128, fn [ptr, ev] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_key_encoder_encode(ptr, ev, buf, cap, written)
	})
}

// encode_string is `encode` returning a string.
pub fn (mut enc KeyEncoder) encode_string(event &KeyEvent) !string {
	return enc.encode(event)!.bytestr()
}

fn (mut enc KeyEncoder) apply(cfg KeyEncoderConfig) ! {
	if v := cfg.kitty_flags {
		enc.set_kitty_flags(v)!
	}
	if v := cfg.option_as_alt {
		enc.set_option_as_alt(v)!
	}
}
