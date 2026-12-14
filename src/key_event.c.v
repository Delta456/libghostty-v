module libghostty

// Key events (`key/event.h`).

struct C.GhosttyKeyEventImpl {}

fn C.ghostty_key_event_new(allocator &C.GhosttyAllocator, event &&C.GhosttyKeyEventImpl) i32

fn C.ghostty_key_event_free(event &C.GhosttyKeyEventImpl)

fn C.ghostty_key_event_set_action(event &C.GhosttyKeyEventImpl, action i32) i32

fn C.ghostty_key_event_get_action(event &C.GhosttyKeyEventImpl) i32

fn C.ghostty_key_event_set_key(event &C.GhosttyKeyEventImpl, key i32) i32

fn C.ghostty_key_event_get_key(event &C.GhosttyKeyEventImpl) i32

fn C.ghostty_key_event_set_mods(event &C.GhosttyKeyEventImpl, mods u16) i32

fn C.ghostty_key_event_get_mods(event &C.GhosttyKeyEventImpl) u16

fn C.ghostty_key_event_set_consumed_mods(event &C.GhosttyKeyEventImpl, consumed_mods u16) i32

fn C.ghostty_key_event_get_consumed_mods(event &C.GhosttyKeyEventImpl) u16

fn C.ghostty_key_event_set_composing(event &C.GhosttyKeyEventImpl, composing bool) i32

fn C.ghostty_key_event_get_composing(event &C.GhosttyKeyEventImpl) bool

fn C.ghostty_key_event_set_utf8(event &C.GhosttyKeyEventImpl, utf8 C.GhosttyString) i32

fn C.ghostty_key_event_get_utf8(event &C.GhosttyKeyEventImpl) C.GhosttyString

fn C.ghostty_key_event_set_unshifted_codepoint(event &C.GhosttyKeyEventImpl, codepoint u32) i32

fn C.ghostty_key_event_get_unshifted_codepoint(event &C.GhosttyKeyEventImpl) u32

fn C.ghostty_key_event_set_win32(event &C.GhosttyKeyEventImpl, win32 C.GhosttyKeyEventWin32) i32

fn C.ghostty_key_event_get_win32(event &C.GhosttyKeyEventImpl) C.GhosttyKeyEventWin32

@[typedef]
struct C.GhosttyKeyEventWin32 {
mut:
	virtual_key      u16
	scan_code        u16
	extended         bool
	has_unicode_char bool
	unicode_char     u16
}

// KeyAction is the type of keyboard input event (`GhosttyKeyAction`).
pub enum KeyAction as i32 {
	// release indicates a key was released.
	release = 0
	// press indicates a key was pressed.
	press = 1
	// repeat indicates a key is being held down (repeat).
	repeat = 2
}

// Key is a physical key code (`GhosttyKey`). Key codes are
// layout-independent and based on the W3C UI Events KeyboardEvent code
// standard.
//
// `str()` returns the canonical snake_case name used by upstream libghostty
// (e.g. `key_a`, `arrow_down`, `fn`); `parse_key` is its inverse.
pub enum Key as i32 {
	// Writing System Keys (W3C § 3.1.1)
	unidentified   = 0
	backquote      = 1
	backslash      = 2
	bracket_left   = 3
	bracket_right  = 4
	comma          = 5
	digit_0        = 6
	digit_1        = 7
	digit_2        = 8
	digit_3        = 9
	digit_4        = 10
	digit_5        = 11
	digit_6        = 12
	digit_7        = 13
	digit_8        = 14
	digit_9        = 15
	equal          = 16
	intl_backslash = 17
	intl_ro        = 18
	intl_yen       = 19
	key_a          = 20
	key_b          = 21
	key_c          = 22
	key_d          = 23
	key_e          = 24
	key_f          = 25
	key_g          = 26
	key_h          = 27
	key_i          = 28
	key_j          = 29
	key_k          = 30
	key_l          = 31
	key_m          = 32
	key_n          = 33
	key_o          = 34
	key_p          = 35
	key_q          = 36
	key_r          = 37
	key_s          = 38
	key_t          = 39
	key_u          = 40
	key_v          = 41
	key_w          = 42
	key_x          = 43
	key_y          = 44
	key_z          = 45
	minus          = 46
	period         = 47
	quote          = 48
	semicolon      = 49
	slash          = 50
	// Functional Keys (W3C § 3.1.2)
	alt_left      = 51
	alt_right     = 52
	backspace     = 53
	caps_lock     = 54
	context_menu  = 55
	control_left  = 56
	control_right = 57
	enter         = 58
	meta_left     = 59
	meta_right    = 60
	shift_left    = 61
	shift_right   = 62
	space         = 63
	tab           = 64
	convert       = 65
	kana_mode     = 66
	non_convert   = 67
	// Control Pad Section (W3C § 3.2)
	delete    = 68
	end       = 69
	help      = 70
	home      = 71
	insert    = 72
	page_down = 73
	page_up   = 74
	// Arrow Pad Section (W3C § 3.3)
	arrow_down  = 75
	arrow_left  = 76
	arrow_right = 77
	arrow_up    = 78
	// Numpad Section (W3C § 3.4)
	num_lock               = 79
	numpad_0               = 80
	numpad_1               = 81
	numpad_2               = 82
	numpad_3               = 83
	numpad_4               = 84
	numpad_5               = 85
	numpad_6               = 86
	numpad_7               = 87
	numpad_8               = 88
	numpad_9               = 89
	numpad_add             = 90
	numpad_backspace       = 91
	numpad_clear           = 92
	numpad_clear_entry     = 93
	numpad_comma           = 94
	numpad_decimal         = 95
	numpad_divide          = 96
	numpad_enter           = 97
	numpad_equal           = 98
	numpad_memory_add      = 99
	numpad_memory_clear    = 100
	numpad_memory_recall   = 101
	numpad_memory_store    = 102
	numpad_memory_subtract = 103
	numpad_multiply        = 104
	numpad_paren_left      = 105
	numpad_paren_right     = 106
	numpad_subtract        = 107
	numpad_separator       = 108
	numpad_up              = 109
	numpad_down            = 110
	numpad_right           = 111
	numpad_left            = 112
	numpad_begin           = 113
	numpad_home            = 114
	numpad_end             = 115
	numpad_insert          = 116
	numpad_delete          = 117
	numpad_page_up         = 118
	numpad_page_down       = 119
	// Function Section (W3C § 3.5)
	escape       = 120
	f1           = 121
	f2           = 122
	f3           = 123
	f4           = 124
	f5           = 125
	f6           = 126
	f7           = 127
	f8           = 128
	f9           = 129
	f10          = 130
	f11          = 131
	f12          = 132
	f13          = 133
	f14          = 134
	f15          = 135
	f16          = 136
	f17          = 137
	f18          = 138
	f19          = 139
	f20          = 140
	f21          = 141
	f22          = 142
	f23          = 143
	f24          = 144
	f25          = 145
	@fn          = 146
	fn_lock      = 147
	print_screen = 148
	scroll_lock  = 149
	pause        = 150
	// Media Keys (W3C § 3.6)
	browser_back         = 151
	browser_favorites    = 152
	browser_forward      = 153
	browser_home         = 154
	browser_refresh      = 155
	browser_search       = 156
	browser_stop         = 157
	eject                = 158
	launch_app_1         = 159
	launch_app_2         = 160
	launch_mail          = 161
	media_play_pause     = 162
	media_select         = 163
	media_stop           = 164
	media_track_next     = 165
	media_track_previous = 166
	power                = 167
	sleep                = 168
	audio_volume_down    = 169
	audio_volume_mute    = 170
	audio_volume_up      = 171
	wake_up              = 172
	// Legacy, Non-standard, and Special Keys (W3C § 3.7)
	copy  = 173
	cut   = 174
	paste = 175
}

// KeyEventConfig configures `KeyEvent.new`. Unset fields keep
// libghostty's defaults.
@[params]
pub struct KeyEventConfig {
pub:
	action              ?KeyAction
	key                 ?Key
	mods                ?Mods
	consumed_mods       ?Mods
	composing           ?bool
	utf8                ?string
	unshifted_codepoint ?rune
	win32               ?KeyEventWin32
	allocator           &C.GhosttyAllocator = unsafe { nil }
}

// KeyEventWin32 holds the values that Windows reports for a key
// (`GhosttyKeyEventWin32`). Set it on a key event with `KeyEvent.set_win32`.
//
// Only the Windows key record encoding (the encoder's `.win32_input`
// option) uses these values. A key record contains a virtual key code, a
// scan code and a character, and all three depend on the keyboard layout. A
// `KeyEvent` does not describe the layout, so the encoder normally works
// these values out. That is right for most keys, but not for every key on
// layouts such as German, Spanish, Nordic and Japanese. A program that reads
// keys from Windows messages already has the real values and can pass them
// here.
//
// Every field is optional. A code left at zero, and a character left at
// `none`, are worked out by the encoder, so `KeyEventWin32{}` has the same
// effect as never setting one.
//
// The values come from the key's message (WM_KEYDOWN, WM_KEYUP,
// WM_SYSKEYDOWN or WM_SYSKEYUP) and from the WM_CHAR or WM_SYSCHAR messages
// that TranslateMessage posts after it. For a key press:
//
// ```v
// w_param := u64(0x41) // the key message's wParam
// l_param := i64(0x001E0001) // and its lParam
// char_units := [u16(`a`)] // the wParam of each WM_CHAR that followed
// event.set_win32(
// 	virtual_key:  u8(w_param)
// 	scan_code:    u8(l_param >> 16)
// 	extended:     l_param & (1 << 24) != 0
// 	unicode_char: if char_units.len > 0 { char_units[0] } else { u16(0) }
// )!
// ```
//
// The C struct stores each code in 16 bits but accepts only values up to
// 0xFF, so this type uses `u8` for the codes.
@[params]
pub struct KeyEventWin32 {
pub:
	// virtual_key is the virtual key code, from the wParam of the key's
	// message. Zero means the encoder works it out.
	//
	// Pass the code exactly as Windows reports it. Windows has already
	// applied Num Lock and Ctrl to it: the keypad 8 key with Num Lock off is
	// VK_UP (0x26), and Ctrl+Pause is VK_CANCEL (0x03).
	//
	// A code also makes keys the encoder couldn't otherwise encode work: a
	// key event whose key is `.unidentified` gets a key record with this
	// code. If the code is VK_PROCESSKEY (0xE5), which Windows uses for a
	// key that an input method handled, the event's text is sent as plain
	// text instead of a key record.
	virtual_key u8
	// scan_code is the scan code, from bits 16 to 23 of the key's lParam.
	// Zero means the encoder works it out.
	//
	// Some Windows functions, such as MapVirtualKey with MAPVK_VK_TO_VSC_EX,
	// return the scan code of an extended key with a 0xE0 prefix, such as
	// 0xE01D for right Ctrl. Pass only the low byte (0x1D) and set
	// `extended`.
	scan_code u8
	// extended reports whether the key is an extended key, from bit 24 of
	// the key's lParam. Extended keys include right Ctrl, right Alt, the
	// arrow keys and the keypad's Enter key. It is used only when
	// `scan_code` is set; when the encoder works out the scan code, it works
	// out this flag too.
	extended bool
	// unicode_char is the character the key typed, as one UTF-16 code unit:
	// the wParam of the first WM_CHAR or WM_SYSCHAR message after the key's
	// message. `none` means the encoder works the character out from the
	// key event's text, key and modifiers, and from `virtual_key` if it is
	// set. Zero means the key typed nothing, which some keys do, such as
	// Ctrl with certain keys on some layouts. A program that reads the
	// character messages knows the answer either way, so it should set this
	// for every key, to zero when no character message arrived.
	//
	// Some characters, including most emoji, need two UTF-16 code units, and
	// Windows posts one message for each. For these, set this to either unit
	// and pass the whole character to `KeyEvent.set_utf8`. The encoder then
	// sends one key record for each unit, as Windows does.
	//
	// Windows repeats a key's character when the key is released. Set the
	// same character on the release as on the press. If a release has none,
	// the encoder works one out.
	unicode_char ?u16
}

// to_c converts the values to the C struct.
fn (w KeyEventWin32) to_c() C.GhosttyKeyEventWin32 {
	mut c := C.GhosttyKeyEventWin32{
		virtual_key: u16(w.virtual_key)
		scan_code:   u16(w.scan_code)
		extended:    w.extended
	}
	if ch := w.unicode_char {
		c.has_unicode_char = true
		c.unicode_char = ch
	}
	return c
}

// KeyEvent is a keyboard input event containing information about the
// physical key pressed, modifiers, and generated text. It is mutable and
// reusable, but not safe for concurrent use. Call `free()` when done.
@[heap; noinit]
pub struct KeyEvent {
mut:
	ptr &C.GhosttyKeyEventImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
	// utf8 is the event's own copy of the text passed to `set_utf8`.
	// libghostty keeps a pointer to the text rather than copying it, so the
	// bytes must live here until the text is replaced or the event is freed.
	utf8 string
}

// KeyEvent.new creates a key event, optionally pre-filled from `cfg`.
//
// ```v
// mut ev := KeyEvent.new(action: .press, key: .key_c, mods: Mods.ctrl)!
// defer { ev.free() }
// ```
pub fn KeyEvent.new(cfg KeyEventConfig) !&KeyEvent {
	mut e := &KeyEvent{
		allocator: cfg.allocator
	}
	check(C.ghostty_key_event_new(cfg.allocator, &e.ptr))!
	e.apply(cfg) or {
		e.free()
		return err
	}
	return e
}

// free releases the key event. Safe to call more than once.
pub fn (mut e KeyEvent) free() {
	if !isnil(e.ptr) {
		C.ghostty_key_event_free(e.ptr)
		e.ptr = unsafe { nil }
	}
	e.utf8 = ''
}

// raw returns the underlying `GhosttyKeyEvent` handle.
pub fn (e &KeyEvent) raw() &C.GhosttyKeyEventImpl {
	return e.ptr
}

// set_action sets the key action (press, release, repeat).
pub fn (mut e KeyEvent) set_action(action KeyAction) ! {
	check(C.ghostty_key_event_set_action(e.ptr, i32(action)))!
}

// action returns the key action (press, release, repeat).
pub fn (e &KeyEvent) action() KeyAction {
	return unsafe { KeyAction(C.ghostty_key_event_get_action(e.ptr)) }
}

// set_key sets the physical key code.
pub fn (mut e KeyEvent) set_key(key Key) ! {
	check(C.ghostty_key_event_set_key(e.ptr, i32(key)))!
}

// key returns the physical key code.
pub fn (e &KeyEvent) key() Key {
	return unsafe { Key(C.ghostty_key_event_get_key(e.ptr)) }
}

// set_mods sets the modifier keys bitmask.
pub fn (mut e KeyEvent) set_mods(mods Mods) ! {
	check(C.ghostty_key_event_set_mods(e.ptr, u16(mods)))!
}

// mods returns the modifier keys bitmask.
pub fn (e &KeyEvent) mods() Mods {
	return unsafe { Mods(C.ghostty_key_event_get_mods(e.ptr)) }
}

// set_consumed_mods sets the modifiers consumed by the keyboard layout to
// produce the event's text (e.g. Shift for `A`).
pub fn (mut e KeyEvent) set_consumed_mods(mods Mods) ! {
	check(C.ghostty_key_event_set_consumed_mods(e.ptr, u16(mods)))!
}

// consumed_mods returns the consumed modifiers bitmask.
pub fn (e &KeyEvent) consumed_mods() Mods {
	return unsafe { Mods(C.ghostty_key_event_get_consumed_mods(e.ptr)) }
}

// set_composing sets whether the key event is part of a composition
// (IME / dead key) sequence.
pub fn (mut e KeyEvent) set_composing(composing bool) ! {
	check(C.ghostty_key_event_set_composing(e.ptr, composing))!
}

// composing reports whether the key event is part of a composition sequence.
pub fn (e &KeyEvent) composing() bool {
	return C.ghostty_key_event_get_composing(e.ptr)
}

// set_utf8 sets the UTF-8 text generated by the key for the current
// keyboard layout. It must contain the unmodified character before any
// Ctrl/Meta transformations. Do not pass C0 control characters or platform
// function key codes; pass an empty string instead and let the encoder use
// the logical key. An empty string clears the text.
//
// The event keeps its own copy of the text, so `s` does not need to outlive
// this call.
pub fn (mut e KeyEvent) set_utf8(s string) ! {
	owned := s.clone()
	check(C.ghostty_key_event_set_utf8(e.ptr, gstr(owned)))!
	// Only replace the old copy once libghostty points at the new one.
	e.utf8 = owned
}

// utf8 returns the UTF-8 text generated by the key event.
pub fn (e &KeyEvent) utf8() string {
	return C.ghostty_key_event_get_utf8(e.ptr).to_v()
}

// set_unshifted_codepoint sets the codepoint the key produces with no
// modifiers applied (used by the Kitty protocol and legacy Ctrl encoding).
pub fn (mut e KeyEvent) set_unshifted_codepoint(cp rune) ! {
	check(C.ghostty_key_event_set_unshifted_codepoint(e.ptr, u32(cp)))!
}

// unshifted_codepoint returns the unshifted Unicode codepoint.
pub fn (e &KeyEvent) unshifted_codepoint() rune {
	return rune(C.ghostty_key_event_get_unshifted_codepoint(e.ptr))
}

// set_win32 sets the values that Windows reported for the key. See
// `KeyEventWin32` for what each value means and where it comes from. Only
// the Windows key record encoding (the encoder's `.win32_input` option)
// uses them, so they are safe to set for every key.
//
// Like every other field of a key event, the values remain until they are
// set again. A program that reuses one event for many keys should call
// set_win32 for every key, with no arguments when it has no Windows data
// for that key (`e.set_win32()!`), or values from one key are used for the
// next.
pub fn (mut e KeyEvent) set_win32(w KeyEventWin32) ! {
	check(C.ghostty_key_event_set_win32(e.ptr, w.to_c()))!
}

// win32 returns the values last set with `set_win32`, or `KeyEventWin32{}`
// if none were set.
pub fn (e &KeyEvent) win32() KeyEventWin32 {
	return C.ghostty_key_event_get_win32(e.ptr).to_v()
}

fn (mut e KeyEvent) apply(cfg KeyEventConfig) ! {
	if v := cfg.action {
		e.set_action(v)!
	}
	if v := cfg.key {
		e.set_key(v)!
	}
	if v := cfg.mods {
		e.set_mods(v)!
	}
	if v := cfg.consumed_mods {
		e.set_consumed_mods(v)!
	}
	if v := cfg.composing {
		e.set_composing(v)!
	}
	if v := cfg.utf8 {
		e.set_utf8(v)!
	}
	if v := cfg.unshifted_codepoint {
		e.set_unshifted_codepoint(v)!
	}
	if v := cfg.win32 {
		e.set_win32(v)!
	}
}

// parse_key returns the Key for a canonical snake_case key name as returned
// by `Key.str()` (e.g. `key_a`, `arrow_down`, `fn`).
pub fn parse_key(s string) !Key {
	if s == 'fn' {
		return Key.@fn
	}
	if s != '@fn' {
		if k := Key.from_string(s) {
			return k
		}
	}
	return error('libghostty: unknown key name "${s}"')
}

// to_v converts the C struct to `KeyEventWin32`.
fn (c C.GhosttyKeyEventWin32) to_v() KeyEventWin32 {
	return KeyEventWin32{
		virtual_key:  u8(c.virtual_key)
		scan_code:    u8(c.scan_code)
		extended:     c.extended
		unicode_char: if c.has_unicode_char { ?u16(c.unicode_char) } else { none }
	}
}
