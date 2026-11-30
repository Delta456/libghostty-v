module main

import libghostty { Key, KeyAction, KeyEncoder, KeyEncoderOption, KeyEvent, Mods, OptionAsAlt, Terminal }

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
