module main

import libghostty { Key, KeyAction, KeyEncoder, KeyEncoderOption, KeyEvent, KeyEventWin32, KittyKeyFlags, Mods, OptionAsAlt, Terminal }

// Win32KeyCase describes a key event and the output expected for it with
// the encoder's `.win32_input` option on. A zero `win32` has the same
// effect as not setting it.
struct Win32KeyCase {
	name          string
	action        KeyAction = .press
	key           Key
	mods          Mods
	consumed_mods Mods
	utf8          string
	unshifted     rune
	win32         KeyEventWin32
	want          string
	// derived is the record for the same key without `win32`.
	derived string
}

fn test_key_event_new_free() {
	mut ev := KeyEvent.new()!
	ev.free()
	ev.free() // idempotent
}

fn test_key_event_action() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_action(.press)!
	assert ev.action() == .press
	ev.set_action(.release)!
	assert ev.action() == .release
}

fn test_key_event_key() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_key(.key_a)!
	assert ev.key() == .key_a
}

fn test_key_event_mods() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_mods(Mods.ctrl | .shift)!
	assert ev.mods() == Mods.ctrl | .shift
}

fn test_key_event_consumed_mods() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_consumed_mods(Mods.alt)!
	assert ev.consumed_mods() == Mods.alt
}

fn test_key_event_composing() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_composing(true)!
	assert ev.composing()
	ev.set_composing(false)!
	assert !ev.composing()
}

fn test_key_event_utf8() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	assert ev.utf8() == ''
	ev.set_utf8('a')!
	assert ev.utf8() == 'a'
}

fn test_key_event_unshifted_codepoint() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_unshifted_codepoint(`a`)!
	assert ev.unshifted_codepoint() == `a`
}

fn test_key_event_config() {
	mut ev := KeyEvent.new(
		action:              .repeat
		key:                 .key_c
		mods:                Mods.ctrl
		consumed_mods:       Mods.shift
		composing:           true
		utf8:                'c'
		unshifted_codepoint: `c`
	)!
	defer { ev.free() }
	assert ev.action() == .repeat
	assert ev.key() == .key_c
	assert ev.mods() == Mods.ctrl
	assert ev.consumed_mods() == Mods.shift
	assert ev.composing()
	assert ev.utf8() == 'c'
	assert ev.unshifted_codepoint() == `c`
}

// Setters report what libghostty rejects and leave the event unchanged.
fn test_key_event_setter_errors() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_action(.repeat)!
	bad := i32(99)
	if _ := ev.set_action(unsafe { KeyAction(bad) }) {
		assert false, 'expected invalid value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	assert ev.action() == .repeat
	if _ := ev.set_key(unsafe { Key(bad * 1000) }) {
		assert false, 'expected invalid value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
}

// An empty string clears earlier text.
fn test_key_event_utf8_clear() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	ev.set_utf8('é')!
	assert ev.utf8() == 'é'
	ev.set_utf8('')!
	assert ev.utf8() == ''
}

// The event must not depend on the caller's string: libghostty keeps a
// pointer instead of copying.
fn test_key_event_utf8_copied() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	mut backing := 'hello'.bytes()
	ev.set_utf8(unsafe { tos(backing.data, backing.len) })!
	backing[0] = `X`
	assert ev.utf8() == 'hello'
	ev.set_utf8('second')!
	assert ev.utf8() == 'second'
}

fn test_key_encoder_new_free() {
	mut enc := KeyEncoder.new()!
	enc.free()
	enc.free()
}

fn test_key_encoder_encode_simple_key() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	mut ev := KeyEvent.new(action: .press, key: .key_a, utf8: 'a')!
	defer { ev.free() }
	assert enc.encode_string(ev)! == 'a'
}

fn test_key_encoder_encode_arrow_key() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	mut ev := KeyEvent.new(action: .press, key: .arrow_up)!
	defer { ev.free() }
	// Default mode: CSI A
	assert enc.encode_string(ev)! == '\x1b[A'
}

fn test_key_encoder_modifier_only_is_empty() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	mut ev := KeyEvent.new(action: .press, key: .shift_left, mods: Mods.shift)!
	defer { ev.free() }
	assert enc.encode(ev)!.len == 0
}

fn test_key_encoder_set_from_terminal() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	enc.set_from_terminal(t)!
	mut ev := KeyEvent.new(action: .press, key: .key_a, utf8: 'a')!
	defer { ev.free() }
	assert enc.encode_string(ev)! == 'a'

	// DECCKM on the terminal switches arrows to application mode.
	t.vt_write_string('\x1b[?1h')
	enc.set_from_terminal(t)!
	ev.set_key(.arrow_up)!
	ev.set_utf8('')!
	assert enc.encode_string(ev)! == '\x1bOA'
}

fn test_key_encoder_cursor_key_application_mode() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	enc.set_bool(.cursor_key_application, true)!
	mut ev := KeyEvent.new(action: .press, key: .arrow_up)!
	defer { ev.free() }
	// Application mode: SS3 A
	assert enc.encode_string(ev)! == '\x1bOA'
}

fn test_key_encoder_kitty_ctrl_c() {
	mut enc := KeyEncoder.new(kitty_flags: libghostty.kitty_key_all)!
	defer { enc.free() }
	mut ev := KeyEvent.new(
		action:              .press
		key:                 .key_c
		mods:                Mods.ctrl
		unshifted_codepoint: `c`
	)!
	defer { ev.free() }
	assert enc.encode_string(ev)! == '\x1b[99;5u'
}

fn test_key_encoder_setter_errors() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	enc.set_bool(.cursor_key_application, true)!
	enc.set_kitty_flags(libghostty.kitty_key_all)!
	enc.set_option_as_alt(.left)!
	bad := i32(99)
	if _ := enc.set_option_as_alt(unsafe { OptionAsAlt(bad) }) {
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	if _ := enc.set_bool(.invalid, true) {
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	if _ := enc.set_bool(unsafe { KeyEncoderOption(bad * 10) }, true) {
		assert false
	} else {
		assert libghostty.is_result(err, .unsupported)
	}
}

// Options wider than a bool are rejected rather than read past the value.
fn test_key_encoder_set_bool_wrong_type() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	for opt in [KeyEncoderOption.kitty_flags, .macos_option_as_alt] {
		if _ := enc.set_bool(opt, true) {
			assert false, 'option ${opt}'
		} else {
			assert libghostty.is_result(err, .invalid_value)
		}
	}
}

fn test_key_string_round_trip() {
	assert Key.key_a.str() == 'key_a'
	assert Key.arrow_down.str() == 'arrow_down'
	assert Key.@fn.str() == 'fn'
	assert Key.numpad_memory_subtract.str() == 'numpad_memory_subtract'
	assert libghostty.parse_key('key_a')! == .key_a
	assert libghostty.parse_key('fn')! == .@fn
	assert libghostty.parse_key('fn_lock')! == .fn_lock
	assert libghostty.parse_key('digit_0')! == .digit_0
	assert libghostty.parse_key('paste')! == .paste
	libghostty.parse_key('nope') or { assert err.msg().contains('unknown key') }
	if _ := libghostty.parse_key('') {
		assert false
	}
}

fn test_mods_string() {
	assert Mods.empty().names() == ''
	assert (Mods.shift | .ctrl).names() == 'shift+ctrl'
	assert (Mods.ctrl | .shift).names() == 'shift+ctrl'
	assert (Mods.shift | .shift_side).names() == 'shift+shift_side'
	assert libghostty.parse_mods('')! == Mods.empty()
	assert libghostty.parse_mods('shift+ctrl')! == Mods.shift | .ctrl
	assert libghostty.parse_mods(' ctrl , shift ')! == Mods.shift | .ctrl
	assert libghostty.parse_mods('cmd+opt+control')! == Mods.super | .alt | .ctrl
	assert libghostty.parse_mods('command+option')! == Mods.super | .alt
	assert libghostty.parse_mods('caps_lock++num_lock')! == Mods.caps_lock | .num_lock
	if _ := libghostty.parse_mods('shift+hyper') {
		assert false
	} else {
		assert err.msg().contains('hyper')
	}
	all := unsafe { Mods(0x3ff) }
	assert libghostty.parse_mods(all.names())! == all
}

// encode_win32_case builds the key event that `c` describes, with
// `win32` in place of `c.win32`, and returns what `enc` encodes for it.
fn encode_win32_case(mut enc KeyEncoder, c Win32KeyCase, win32 KeyEventWin32) !string {
	mut ev := KeyEvent.new(
		action:              c.action
		key:                 c.key
		mods:                c.mods
		consumed_mods:       c.consumed_mods
		utf8:                c.utf8
		unshifted_codepoint: c.unshifted
		win32:               win32
	)!
	defer { ev.free() }
	return enc.encode_string(ev)!
}

// win32_encoder returns an encoder with `.win32_input` on and Alt treated
// as Alt, as Windows does (with the default setting on macOS, an Option
// key that types text is reported as AltGr instead).
fn win32_encoder() !&KeyEncoder {
	mut enc := KeyEncoder.new()!
	enc.set_option_as_alt(.true_)!
	enc.set_bool(.win32_input, true)!
	return enc
}

// same_win32 reports whether two `KeyEventWin32` values hold the same
// fields.
fn same_win32(a KeyEventWin32, b KeyEventWin32) bool {
	return a.virtual_key == b.virtual_key && a.scan_code == b.scan_code
		&& a.extended == b.extended && a.unicode_char == b.unicode_char
}

// set_win32 stores each field and win32 reads it back; each set replaces
// every field, so the zero value clears what was set.
fn test_key_event_win32() {
	mut ev := KeyEvent.new()!
	defer { ev.free() }
	// A new event has no Windows data.
	assert same_win32(ev.win32(), KeyEventWin32{})
	cases := [
		KeyEventWin32{
			virtual_key: 0xBF
		},
		KeyEventWin32{
			scan_code: 0x2B
		},
		KeyEventWin32{
			extended: true
		},
		KeyEventWin32{
			unicode_char: u16(0)
		},
		KeyEventWin32{
			unicode_char: u16(0x1C)
		},
		KeyEventWin32{
			virtual_key:  0xFF
			scan_code:    0xFF
			unicode_char: u16(0xFFFF)
		},
		KeyEventWin32{
			virtual_key:  0x11
			scan_code:    0x1D
			extended:     true
			unicode_char: u16(0xD83D)
		},
		KeyEventWin32{},
	]
	for i, w in cases {
		ev.set_win32(w)!
		assert same_win32(ev.win32(), w), 'case ${i}: ${ev.win32()}'
	}
	// A zero character is a value, not "unset".
	ev.set_win32(unicode_char: u16(0))!
	assert ev.win32().unicode_char? == 0

	full := KeyEventWin32{
		virtual_key:  0xBA
		scan_code:    0x1A
		extended:     true
		unicode_char: u16(`ü`)
	}
	ev.set_win32(full)!
	ev.set_win32(scan_code: 0x10)!
	assert same_win32(ev.win32(), KeyEventWin32{ scan_code: 0x10 })
	ev.set_win32(full)!
	ev.set_win32()!
	assert same_win32(ev.win32(), KeyEventWin32{})
}

// The Windows data can also be given to KeyEvent.new.
fn test_key_event_win32_config() {
	w := KeyEventWin32{
		virtual_key:  0x41
		scan_code:    0x1E
		unicode_char: u16(`a`)
	}
	mut ev := KeyEvent.new(win32: w)!
	defer { ev.free() }
	assert same_win32(ev.win32(), w)
}

// A freed event rejects set_win32, and win32 returns the zero value.
fn test_key_event_win32_freed() {
	mut ev := KeyEvent.new()!
	ev.free()
	if _ := ev.set_win32(virtual_key: 0x41) {
		assert false, 'expected invalid value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	assert same_win32(ev.win32(), KeyEventWin32{})
}

// Keys encoded as Windows key records. The expected output comes from
// ghostty's "win32: ..." tests in src/input/key_encode.zig and its C API
// test "encode: win32 input ctrl+enter", via go-libghostty. Unless a comment
// says otherwise, each record was captured from a real keyboard in a
// Windows 11 console window with a US layout.
fn test_key_encoder_win32_input() {
	cases := [
		// Legacy encoding sends Ctrl+Enter as CSI 27;5;13~, which the
		// Windows console host drops. A key record gets through.
		Win32KeyCase{
			name: 'ctrl+enter press'
			key:  .enter
			mods: .ctrl
			want: '\x1b[13;28;10;1;8;1_'
		},
		Win32KeyCase{
			name:   'ctrl+enter release'
			action: .release
			key:    .enter
			mods:   .ctrl
			want:   '\x1b[13;28;10;0;8;1_'
		},
		Win32KeyCase{
			name: 'right ctrl+enter'
			key:  .enter
			mods: Mods.ctrl | .ctrl_side
			want: '\x1b[13;28;10;1;4;1_'
		},
		Win32KeyCase{
			name: 'enter'
			key:  .enter
			utf8: '\r'
			want: '\x1b[13;28;13;1;0;1_'
		},
		Win32KeyCase{
			name:   'enter release'
			action: .release
			key:    .enter
			want:   '\x1b[13;28;13;0;0;1_'
		},
		Win32KeyCase{
			name: 'shift+enter'
			key:  .enter
			mods: .shift
			want: '\x1b[13;28;13;1;16;1_'
		},
		Win32KeyCase{
			name: 'numpad enter'
			key:  .numpad_enter
			want: '\x1b[13;28;13;1;256;1_'
		},
		Win32KeyCase{
			name:      'a'
			key:       .key_a
			utf8:      'a'
			unshifted: `a`
			want:      '\x1b[65;30;97;1;0;1_'
		},
		Win32KeyCase{
			name:      'a release'
			action:    .release
			key:       .key_a
			unshifted: `a`
			want:      '\x1b[65;30;97;0;0;1_'
		},
		Win32KeyCase{
			name:          'shift+a'
			key:           .key_a
			mods:          .shift
			consumed_mods: .shift
			utf8:          'A'
			unshifted:     `a`
			want:          '\x1b[65;30;65;1;16;1_'
		},
		Win32KeyCase{
			name:      'ctrl+a'
			key:       .key_a
			mods:      .ctrl
			unshifted: `a`
			want:      '\x1b[65;30;1;1;8;1_'
		},
		Win32KeyCase{
			name:      'ctrl+a release'
			action:    .release
			key:       .key_a
			mods:      .ctrl
			unshifted: `a`
			want:      '\x1b[65;30;1;0;8;1_'
		},
		Win32KeyCase{
			name:      'b repeat'
			action:    .repeat
			key:       .key_b
			utf8:      'b'
			unshifted: `b`
			want:      '\x1b[66;48;98;1;0;1_'
		},
		Win32KeyCase{
			name: 'escape'
			key:  .escape
			utf8: '\x1b'
			want: '\x1b[27;1;27;1;0;1_'
		},
		Win32KeyCase{
			name: 'ctrl+backspace'
			key:  .backspace
			mods: .ctrl
			want: '\x1b[8;14;127;1;8;1_'
		},
		Win32KeyCase{
			name: 'tab'
			key:  .tab
			utf8: '\t'
			want: '\x1b[9;15;9;1;0;1_'
		},
		// Text that no single key typed is written as plain bytes.
		Win32KeyCase{
			name: 'ime text'
			utf8: '日本語'
			want: '日本語'
		},
		Win32KeyCase{
			name: 'ime text on enter'
			key:  .enter
			utf8: 'あ'
			want: 'あ'
		},
		Win32KeyCase{
			name:   'ime release'
			action: .release
			utf8:   '日'
			want:   ''
		},
		// Not captured. A character that takes two UTF-16 code units is
		// sent as two press records, one for each unit. The release
		// carries no character.
		Win32KeyCase{
			name:      'astral press'
			key:       .key_a
			utf8:      '😀'
			unshifted: rune(0x1F600)
			want:      '\x1b[65;30;55357;1;0;1_\x1b[65;30;56832;1;0;1_'
		},
		Win32KeyCase{
			name:      'astral release'
			action:    .release
			key:       .key_a
			unshifted: rune(0x1F600)
			want:      '\x1b[65;30;0;0;0;1_'
		},
	]
	mut enc := win32_encoder()!
	defer { enc.free() }
	for c in cases {
		got := encode_win32_case(mut enc, c, c.win32)!
		assert got == c.want, c.name
	}
}

// A key pressed while an input method is composing writes nothing.
fn test_key_encoder_win32_input_composing() {
	mut enc := win32_encoder()!
	defer { enc.free() }
	mut ev := KeyEvent.new(
		action:              .press
		key:                 .key_a
		composing:           true
		utf8:                'a'
		unshifted_codepoint: `a`
	)!
	defer { ev.free() }
	assert enc.encode(ev)!.len == 0
}

// set_from_terminal turns the option off, even when the terminal has mode
// 9001 on, and setting the option again afterward works.
fn test_key_encoder_win32_input_set_from_terminal() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string('\x1b[?9001h')
	assert t.mode(libghostty.mode_win32_input)!

	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	ctrl_enter := Win32KeyCase{
		key:  .enter
		mods: .ctrl
	}
	record := '\x1b[13;28;10;1;8;1_'
	enc.set_bool(.win32_input, true)!
	assert encode_win32_case(mut enc, ctrl_enter, KeyEventWin32{})! == record

	// With the option off, Ctrl+Enter uses legacy encoding again.
	enc.set_from_terminal(t)!
	assert encode_win32_case(mut enc, ctrl_enter, KeyEventWin32{})! == '\x1b[27;5;13~'

	// A caller sets the option again after each set_from_terminal call.
	enc.set_bool(.win32_input, true)!
	assert encode_win32_case(mut enc, ctrl_enter, KeyEventWin32{})! == record
}

// Kitty keyboard flags take precedence over the option: with a Kitty flag
// set, presses and releases encode the same with the option on as off.
fn test_key_encoder_win32_input_kitty_precedence() {
	mut off := KeyEncoder.new()!
	defer { off.free() }
	mut on := KeyEncoder.new()!
	defer { on.free() }
	on.set_bool(.win32_input, true)!
	flags := KittyKeyFlags.disambiguate | .report_events
	off.set_kitty_flags(flags)!
	on.set_kitty_flags(flags)!

	cases := [
		Win32KeyCase{
			name: 'ctrl+enter'
			key:  .enter
			mods: .ctrl
		},
		Win32KeyCase{
			name:   'ctrl+enter release'
			action: .release
			key:    .enter
			mods:   .ctrl
		},
		Win32KeyCase{
			name:      'a'
			key:       .key_a
			utf8:      'a'
			unshifted: `a`
		},
		Win32KeyCase{
			name:      'a release'
			action:    .release
			key:       .key_a
			unshifted: `a`
		},
		Win32KeyCase{
			name:      'ctrl+a'
			key:       .key_a
			mods:      .ctrl
			unshifted: `a`
		},
		Win32KeyCase{
			name: 'escape'
			key:  .escape
		},
		Win32KeyCase{
			name: 'arrow up'
			key:  .arrow_up
		},
	]
	for c in cases {
		want := encode_win32_case(mut off, c, c.win32)!
		got := encode_win32_case(mut on, c, c.win32)!
		assert got == want, c.name
		assert !got.ends_with('_'), c.name
	}

	// Clearing the Kitty flags lets the option apply again.
	on.set_kitty_flags(KittyKeyFlags.empty())!
	assert encode_win32_case(mut on, cases[0], cases[0].win32)! == '\x1b[13;28;10;1;8;1_'
}

// A key with Windows data is encoded with the given virtual key code, scan
// code and character, and the same key without the data gets the derived
// record. The records with data come from ghostty's test "win32: Windows key
// data" in src/input/key_encode.zig, which read them from Windows 11's
// layout tables; the derived records come from that test's comments and from
// its test "win32: punctuation on other layouts" (via go-libghostty).
fn test_key_encoder_win32_key_data() {
	cases := [
		// German "ü", where US has "[". Its code is VK_OEM_1, but the
		// encoder derives VK_OEM_4.
		Win32KeyCase{
			name:      'german ü'
			key:       .bracket_left
			utf8:      'ü'
			unshifted: `ü`
			win32:     KeyEventWin32{
				virtual_key:  0xBA
				scan_code:    0x1A
				unicode_char: u16(`ü`)
			}
			want:      '\x1b[186;26;252;1;0;1_'
			derived:   '\x1b[219;26;252;1;0;1_'
		},
		Win32KeyCase{
			name:      'german ctrl+ü'
			key:       .bracket_left
			mods:      .ctrl
			unshifted: `ü`
			win32:     KeyEventWin32{
				virtual_key:  0xBA
				scan_code:    0x1A
				unicode_char: u16(0x1B)
			}
			want:      '\x1b[186;26;27;1;8;1_'
			derived:   '\x1b[219;26;27;1;8;1_'
		},
		// German Ctrl with "#", where US has "\".
		Win32KeyCase{
			name:      'german ctrl+#'
			key:       .backslash
			mods:      .ctrl
			unshifted: `#`
			win32:     KeyEventWin32{
				virtual_key:  0xBF
				scan_code:    0x2B
				unicode_char: u16(0x1C)
			}
			want:      '\x1b[191;43;28;1;8;1_'
			derived:   '\x1b[220;43;28;1;8;1_'
		},
		// German Ctrl with "<" types nothing: the character is a zero that
		// is set, not left out.
		Win32KeyCase{
			name:      'german ctrl+<'
			key:       .intl_backslash
			mods:      .ctrl
			unshifted: `<`
			win32:     KeyEventWin32{
				virtual_key:  0xE2
				scan_code:    0x56
				unicode_char: u16(0)
			}
			want:      '\x1b[226;86;0;1;8;1_'
			derived:   '\x1b[226;86;28;1;8;1_'
		},
		// Spanish Ctrl+Shift with "'", where US has "-". Its code is
		// VK_OEM_4, not VK_OEM_MINUS.
		Win32KeyCase{
			name:      "spanish ctrl+shift+'"
			key:       .minus
			mods:      Mods.ctrl | .shift
			unshifted: `'`
			win32:     KeyEventWin32{
				virtual_key:  0xDB
				scan_code:    0x0C
				unicode_char: u16(0)
			}
			want:      '\x1b[219;12;0;1;24;1_'
			derived:   '\x1b[189;12;0;1;24;1_'
		},
		// Swedish Ctrl with "-" types 0x1F, the reverse of US.
		Win32KeyCase{
			name:      'swedish ctrl+-'
			key:       .slash
			mods:      .ctrl
			unshifted: `-`
			win32:     KeyEventWin32{
				virtual_key:  0xBD
				scan_code:    0x35
				unicode_char: u16(0x1F)
			}
			want:      '\x1b[189;53;31;1;8;1_'
			derived:   '\x1b[189;53;0;1;8;1_'
		},
		// The same key with only the character set.
		Win32KeyCase{
			name:      'swedish ctrl+- char only'
			key:       .slash
			mods:      .ctrl
			unshifted: `-`
			win32:     KeyEventWin32{
				unicode_char: u16(0x1F)
			}
			want:      '\x1b[189;53;31;1;8;1_'
			derived:   '\x1b[189;53;0;1;8;1_'
		},
		// Japanese Ctrl with "@", where US has "[", types nothing.
		Win32KeyCase{
			name:      'japanese ctrl+@'
			key:       .bracket_left
			mods:      .ctrl
			unshifted: `@`
			win32:     KeyEventWin32{
				virtual_key:  0xC0
				scan_code:    0x1A
				unicode_char: u16(0)
			}
			want:      '\x1b[192;26;0;1;8;1_'
			derived:   '\x1b[219;26;27;1;8;1_'
		},
		// German Y is where US has Z. A program that names keys by virtual
		// key code reports it as .key_y, whose US scan code is 0x15. The
		// real scan code makes the record right.
		Win32KeyCase{
			name:      'german y'
			key:       .key_y
			utf8:      'y'
			unshifted: `y`
			win32:     KeyEventWin32{
				scan_code: 0x2C
			}
			want:      '\x1b[89;44;121;1;0;1_'
			derived:   '\x1b[89;21;121;1;0;1_'
		},
		// German Ctrl+Z, where US has Y, with no unshifted codepoint and
		// only the virtual key code set. The encoder also uses the code to
		// derive the Ctrl character.
		Win32KeyCase{
			name:    'german ctrl+z vk only'
			key:     .key_y
			mods:    .ctrl
			win32:   KeyEventWin32{
				virtual_key: 0x5A
			}
			want:    '\x1b[90;21;26;1;8;1_'
			derived: '\x1b[89;21;25;1;8;1_'
		},
		// extended sets the record's extended key flag (256).
		Win32KeyCase{
			name:    'right ctrl'
			key:     .control_right
			mods:    Mods.ctrl | .ctrl_side
			win32:   KeyEventWin32{
				virtual_key:  0x11
				scan_code:    0x1D
				extended:     true
				unicode_char: u16(0)
			}
			want:    '\x1b[17;29;0;1;260;1_'
			derived: '\x1b[17;29;0;1;260;1_'
		},
		// extended is ignored without a scan code.
		Win32KeyCase{
			name:      'extended alone'
			key:       .key_a
			utf8:      'a'
			unshifted: `a`
			win32:     KeyEventWin32{
				extended: true
			}
			want:      '\x1b[65;30;97;1;0;1_'
			derived:   '\x1b[65;30;97;1;0;1_'
		},
		// Ctrl+Pause, which Windows reports as VK_CANCEL, extended.
		Win32KeyCase{
			name:    'ctrl+break'
			key:     .pause
			mods:    .ctrl
			win32:   KeyEventWin32{
				virtual_key:  0x03
				scan_code:    0x46
				extended:     true
				unicode_char: u16(0x03)
			}
			want:    '\x1b[3;70;3;1;264;1_'
			derived: '\x1b[3;70;3;1;264;1_'
		},
		// A release with no character gets a derived one.
		Win32KeyCase{
			name:      'german ü release'
			action:    .release
			key:       .bracket_left
			unshifted: `ü`
			win32:     KeyEventWin32{
				virtual_key: 0xBA
				scan_code:   0x1A
			}
			want:      '\x1b[186;26;252;0;0;1_'
			derived:   '\x1b[219;26;252;0;0;1_'
		},
		// An unidentified key gets a record when it has a virtual key code.
		// Without one, its text is sent as plain text.
		Win32KeyCase{
			name:    'unidentified key'
			utf8:    'a'
			win32:   KeyEventWin32{
				virtual_key:  0x41
				scan_code:    0x1E
				unicode_char: u16(`a`)
			}
			want:    '\x1b[65;30;97;1;0;1_'
			derived: 'a'
		},
		// VK_PROCESSKEY means an input method handled the key, so its text
		// is sent as plain text. Without the code, the encoder sends a
		// record for the A key with the text as its character.
		Win32KeyCase{
			name:      'input method key'
			key:       .key_a
			utf8:      'あ'
			unshifted: `a`
			win32:     KeyEventWin32{
				virtual_key: 0xE5
				scan_code:   0x1E
			}
			want:      'あ'
			derived:   '\x1b[65;30;12354;1;0;1_'
		},
		// A character that needs two UTF-16 units is sent as two records.
		Win32KeyCase{
			name:      'astral'
			key:       .key_a
			utf8:      '😀'
			unshifted: `a`
			win32:     KeyEventWin32{
				virtual_key:  0x41
				scan_code:    0x1E
				unicode_char: u16(0xD83D)
			}
			want:      '\x1b[65;30;55357;1;0;1_\x1b[65;30;56832;1;0;1_'
			derived:   '\x1b[65;30;55357;1;0;1_\x1b[65;30;56832;1;0;1_'
		},
	]
	mut enc := win32_encoder()!
	defer { enc.free() }
	for c in cases {
		with_data := encode_win32_case(mut enc, c, c.win32)!
		assert with_data == c.want, '${c.name}: with key data'
		without := encode_win32_case(mut enc, c, KeyEventWin32{})!
		assert without == c.derived, '${c.name}: without key data'
	}
}

// Only the Windows key record encoding uses the key data. The other
// encodings give the same output with or without it.
fn test_key_encoder_win32_key_data_ignored() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	// German Ctrl with "#", with data that would change a key record.
	c := Win32KeyCase{
		key:       .backslash
		mods:      .ctrl
		unshifted: `#`
		win32:     KeyEventWin32{
			virtual_key:  0xBF
			scan_code:    0x2B
			unicode_char: u16(0x1C)
		}
	}
	for flags in [KittyKeyFlags.empty(), libghostty.kitty_key_all] {
		enc.set_kitty_flags(flags)!
		want := encode_win32_case(mut enc, c, KeyEventWin32{})!
		assert encode_win32_case(mut enc, c, c.win32)! == want, 'kitty flags ${u8(flags)}'
	}
}

// One event reused for several keys, as an application would use it.
// Windows data set for one key remains on the event until it is set again,
// so a key with no data must clear it with the zero value.
fn test_key_encoder_win32_key_data_reuse() {
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	enc.set_bool(.win32_input, true)!
	mut ev := KeyEvent.new()!
	defer { ev.free() }

	// German Ctrl with "#", with its Windows data.
	hash := KeyEventWin32{
		virtual_key:  0xBF
		scan_code:    0x2B
		unicode_char: u16(0x1C)
	}
	ev.set_action(.press)!
	ev.set_key(.backslash)!
	ev.set_mods(.ctrl)!
	ev.set_utf8('')!
	ev.set_unshifted_codepoint(`#`)!
	ev.set_win32(hash)!
	assert enc.encode_string(ev)! == '\x1b[191;43;28;1;8;1_'

	// The next key has no Windows data, so the data is cleared. The record
	// is the derived one for "a", with none of the first key's values.
	ev.set_key(.key_a)!
	ev.set_mods(Mods.empty())!
	ev.set_utf8('a')!
	ev.set_unshifted_codepoint(`a`)!
	ev.set_win32()!
	assert enc.encode_string(ev)! == '\x1b[65;30;97;1;0;1_'
	assert same_win32(ev.win32(), KeyEventWin32{})

	// Without the clear, the first key's values would have been used for
	// the second key.
	ev.set_win32(hash)!
	assert enc.encode_string(ev)! == '\x1b[191;43;28;1;0;1_'
}

// set_from_terminal copies the program's modifyOtherKeys state 2 into the
// encoder, as `Terminal.modify_other_keys_state_2`'s doc says, so
// Ctrl+Shift+Backspace takes the `CSI 27` form only after `CSI > 4 ; 2 m`.
fn test_key_encoder_set_from_terminal_modify_other_keys_state_2() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	mut ev := KeyEvent.new(action: .press, key: .backspace, mods: Mods.ctrl | .shift)!
	defer { ev.free() }
	enc.set_from_terminal(t)!
	assert enc.encode_string(ev)! == '\x08'
	t.vt_write_string('\x1b[>4;2m')
	assert t.modify_other_keys_state_2()!
	enc.set_from_terminal(t)!
	assert enc.encode_string(ev)! == '\x1b[27;6;127~'
}
