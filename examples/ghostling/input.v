module main

import gg
import libghostty

// PendingKey is a key press waiting for the char event that carries its text.
struct PendingKey {
	key    libghostty.Key
	ucp    rune
	mods   libghostty.Mods
	action libghostty.KeyAction
}

// Keyboard turns key presses into bytes for the pty with libghostty's key
// encoder, which follows the terminal's modes (application cursor keys,
// Kitty keyboard protocol, …).
//
// gg reports a key press and the text it produced as two events (key_down,
// then char). Printable keys are held back until their char arrives, so the
// encoder sees key and text together; any other event flushes them without
// text.
struct Keyboard {
mut:
	enc     &libghostty.KeyEncoder
	ev      &libghostty.KeyEvent
	pending ?PendingKey
	// swallow_char drops the char event of a key the emulator itself handled
	// (a shortcut such as Ctrl+Shift+V).
	swallow_char bool
}

fn Keyboard.new() !&Keyboard {
	return &Keyboard{
		enc: libghostty.KeyEncoder.new()!
		ev:  libghostty.KeyEvent.new()!
	}
}

fn (mut k Keyboard) free() {
	k.ev.free()
	k.enc.free()
}

// encode encodes one key event against the terminal's current modes.
fn (mut k Keyboard) encode(t &libghostty.Terminal, key libghostty.Key, ucp rune, mods libghostty.Mods, action libghostty.KeyAction, text string) ![]u8 {
	// Consumed mods are those the layout already applied to produce the
	// text: shift turns `a` into `A`.
	mut consumed := libghostty.Mods.empty()
	if text != '' && ucp != 0 && mods.has(.shift) {
		consumed.set(.shift)
	}
	k.ev.set_action(action)!
	k.ev.set_key(key)!
	k.ev.set_mods(mods)!
	k.ev.set_consumed_mods(consumed)!
	k.ev.set_unshifted_codepoint(ucp)!
	k.ev.set_utf8(text)!
	k.enc.set_from_terminal(t)!
	return k.enc.encode(k.ev)!
}

// key_down handles a gg key_down event and returns the bytes to send now.
fn (mut k Keyboard) key_down(t &libghostty.Terminal, code gg.KeyCode, gmods u32, repeat bool) ![]u8 {
	mut out := k.flush(t)!
	key, ucp := map_key(code)
	if key == .unidentified {
		return out
	}
	action := if repeat { libghostty.KeyAction.repeat } else { libghostty.KeyAction.press }
	mods := mods_from_gg(gmods)
	if ucp != 0 {
		k.pending = PendingKey{key, ucp, mods, action}
		return out
	}
	out << k.encode(t, key, ucp, mods, action, '')!
	return out
}

// char handles a gg char event: the text of the pending key press, or text
// without a key (IME, compose).
fn (mut k Keyboard) char(t &libghostty.Terminal, code u32, gmods u32) ![]u8 {
	// Control characters are never key text; the encoder derives them.
	if k.swallow_char {
		k.swallow_char = false
		return []u8{}
	}
	text := if code >= 32 && code != 127 { rune(code).str() } else { '' }
	if p := k.pending {
		k.pending = none
		return k.encode(t, p.key, p.ucp, p.mods, p.action, text)!
	}
	if text == '' {
		return []u8{}
	}
	return k.encode(t, .unidentified, 0, mods_from_gg(gmods), .press, text)!
}

// key_up handles a gg key_up event (only the Kitty protocol reports these).
fn (mut k Keyboard) key_up(t &libghostty.Terminal, code gg.KeyCode, gmods u32) ![]u8 {
	mut out := k.flush(t)!
	key, ucp := map_key(code)
	if key != .unidentified {
		out << k.encode(t, key, ucp, mods_from_gg(gmods), .release, '')!
	}
	return out
}

// flush sends a pending key press whose char event never came.
fn (mut k Keyboard) flush(t &libghostty.Terminal) ![]u8 {
	if p := k.pending {
		k.pending = none
		return k.encode(t, p.key, p.ucp, p.mods, p.action, '')!
	}
	return []u8{}
}

// Mouse encodes mouse events for programs that enabled mouse tracking.
struct Mouse {
mut:
	enc &libghostty.MouseEncoder
	ev  &libghostty.MouseEvent
	// held tracks pressed buttons, indexed by gg.MouseButton (left, right, middle).
	held [3]bool
	// scroll_acc accumulates fractional (touchpad) wheel steps.
	scroll_acc f32
}

fn Mouse.new() !&Mouse {
	return &Mouse{
		enc: libghostty.MouseEncoder.new(track_last_cell: true)!
		ev:  libghostty.MouseEvent.new()!
	}
}

fn (mut ms Mouse) free() {
	ms.ev.free()
	ms.enc.free()
}

// encode encodes one mouse event. `button` none means motion with no button.
fn (mut ms Mouse) encode(t &libghostty.Terminal, s &Session, m Metrics, action libghostty.MouseAction, button ?libghostty.MouseButton, x f32, y f32, gmods u32) ![]u8 {
	ms.enc.set_from_terminal(t)!
	ms.enc.set_size(libghostty.MouseEncoderSize{
		screen_width:   u32(m.pad * 2 + int(s.cols) * m.cell_w)
		screen_height:  u32(m.pad * 2 + int(s.rows) * m.cell_h)
		cell_width:     u32(m.cell_w)
		cell_height:    u32(m.cell_h)
		padding_top:    u32(m.pad)
		padding_bottom: u32(m.pad)
		padding_left:   u32(m.pad)
		padding_right:  u32(m.pad)
	})!
	ms.enc.set_any_button_pressed(ms.held[0] || ms.held[1] || ms.held[2])!
	ms.ev.set_action(action)!
	if b := button {
		ms.ev.set_button(b)!
	} else {
		ms.ev.clear_button()!
	}
	ms.ev.set_mods(mods_from_gg(gmods))!
	ms.ev.set_position(libghostty.MousePosition{ x: x, y: y })!
	return ms.enc.encode(ms.ev)!
}

// held_button returns the first held button, for drag motion events.
fn (ms &Mouse) held_button() ?libghostty.MouseButton {
	for i, b in [libghostty.MouseButton.left, .right, .middle] {
		if ms.held[i] {
			return b
		}
	}
	return none
}

// map_key maps a gg key code to a libghostty key and its unshifted
// codepoint on a US layout (0 for keys without text, like arrows). The
// Kitty keyboard protocol needs the codepoint to identify keys.
fn map_key(k gg.KeyCode) (libghostty.Key, rune) {
	return match k {
		.a { libghostty.Key.key_a, `a` }
		.b { libghostty.Key.key_b, `b` }
		.c { libghostty.Key.key_c, `c` }
		.d { libghostty.Key.key_d, `d` }
		.e { libghostty.Key.key_e, `e` }
		.f { libghostty.Key.key_f, `f` }
		.g { libghostty.Key.key_g, `g` }
		.h { libghostty.Key.key_h, `h` }
		.i { libghostty.Key.key_i, `i` }
		.j { libghostty.Key.key_j, `j` }
		.k { libghostty.Key.key_k, `k` }
		.l { libghostty.Key.key_l, `l` }
		.m { libghostty.Key.key_m, `m` }
		.n { libghostty.Key.key_n, `n` }
		.o { libghostty.Key.key_o, `o` }
		.p { libghostty.Key.key_p, `p` }
		.q { libghostty.Key.key_q, `q` }
		.r { libghostty.Key.key_r, `r` }
		.s { libghostty.Key.key_s, `s` }
		.t { libghostty.Key.key_t, `t` }
		.u { libghostty.Key.key_u, `u` }
		.v { libghostty.Key.key_v, `v` }
		.w { libghostty.Key.key_w, `w` }
		.x { libghostty.Key.key_x, `x` }
		.y { libghostty.Key.key_y, `y` }
		.z { libghostty.Key.key_z, `z` }
		._0 { libghostty.Key.digit_0, `0` }
		._1 { libghostty.Key.digit_1, `1` }
		._2 { libghostty.Key.digit_2, `2` }
		._3 { libghostty.Key.digit_3, `3` }
		._4 { libghostty.Key.digit_4, `4` }
		._5 { libghostty.Key.digit_5, `5` }
		._6 { libghostty.Key.digit_6, `6` }
		._7 { libghostty.Key.digit_7, `7` }
		._8 { libghostty.Key.digit_8, `8` }
		._9 { libghostty.Key.digit_9, `9` }
		.space { libghostty.Key.space, ` ` }
		.minus { libghostty.Key.minus, `-` }
		.equal { libghostty.Key.equal, `=` }
		.left_bracket { libghostty.Key.bracket_left, `[` }
		.right_bracket { libghostty.Key.bracket_right, `]` }
		.backslash { libghostty.Key.backslash, `\\` }
		.semicolon { libghostty.Key.semicolon, `;` }
		.apostrophe { libghostty.Key.quote, `'` }
		.comma { libghostty.Key.comma, `,` }
		.period { libghostty.Key.period, `.` }
		.slash { libghostty.Key.slash, `/` }
		.grave_accent { libghostty.Key.backquote, `\`` }
		.world_1 { libghostty.Key.intl_backslash, rune(0) }
		.enter { libghostty.Key.enter, rune(0) }
		.tab { libghostty.Key.tab, rune(0) }
		.backspace { libghostty.Key.backspace, rune(0) }
		.escape { libghostty.Key.escape, rune(0) }
		.insert { libghostty.Key.insert, rune(0) }
		.delete { libghostty.Key.delete, rune(0) }
		.up { libghostty.Key.arrow_up, rune(0) }
		.down { libghostty.Key.arrow_down, rune(0) }
		.left { libghostty.Key.arrow_left, rune(0) }
		.right { libghostty.Key.arrow_right, rune(0) }
		.home { libghostty.Key.home, rune(0) }
		.end { libghostty.Key.end, rune(0) }
		.page_up { libghostty.Key.page_up, rune(0) }
		.page_down { libghostty.Key.page_down, rune(0) }
		.f1 { libghostty.Key.f1, rune(0) }
		.f2 { libghostty.Key.f2, rune(0) }
		.f3 { libghostty.Key.f3, rune(0) }
		.f4 { libghostty.Key.f4, rune(0) }
		.f5 { libghostty.Key.f5, rune(0) }
		.f6 { libghostty.Key.f6, rune(0) }
		.f7 { libghostty.Key.f7, rune(0) }
		.f8 { libghostty.Key.f8, rune(0) }
		.f9 { libghostty.Key.f9, rune(0) }
		.f10 { libghostty.Key.f10, rune(0) }
		.f11 { libghostty.Key.f11, rune(0) }
		.f12 { libghostty.Key.f12, rune(0) }
		.kp_0 { libghostty.Key.numpad_0, `0` }
		.kp_1 { libghostty.Key.numpad_1, `1` }
		.kp_2 { libghostty.Key.numpad_2, `2` }
		.kp_3 { libghostty.Key.numpad_3, `3` }
		.kp_4 { libghostty.Key.numpad_4, `4` }
		.kp_5 { libghostty.Key.numpad_5, `5` }
		.kp_6 { libghostty.Key.numpad_6, `6` }
		.kp_7 { libghostty.Key.numpad_7, `7` }
		.kp_8 { libghostty.Key.numpad_8, `8` }
		.kp_9 { libghostty.Key.numpad_9, `9` }
		.kp_decimal { libghostty.Key.numpad_decimal, `.` }
		.kp_divide { libghostty.Key.numpad_divide, `/` }
		.kp_multiply { libghostty.Key.numpad_multiply, `*` }
		.kp_subtract { libghostty.Key.numpad_subtract, `-` }
		.kp_add { libghostty.Key.numpad_add, `+` }
		.kp_equal { libghostty.Key.numpad_equal, `=` }
		.kp_enter { libghostty.Key.numpad_enter, rune(0) }
		.left_shift { libghostty.Key.shift_left, rune(0) }
		.right_shift { libghostty.Key.shift_right, rune(0) }
		.left_control { libghostty.Key.control_left, rune(0) }
		.right_control { libghostty.Key.control_right, rune(0) }
		.left_alt { libghostty.Key.alt_left, rune(0) }
		.right_alt { libghostty.Key.alt_right, rune(0) }
		.left_super { libghostty.Key.meta_left, rune(0) }
		.right_super { libghostty.Key.meta_right, rune(0) }
		.caps_lock { libghostty.Key.caps_lock, rune(0) }
		.num_lock { libghostty.Key.num_lock, rune(0) }
		.menu { libghostty.Key.context_menu, rune(0) }
		else { libghostty.Key.unidentified, rune(0) }
	}
}

// mods_from_gg converts gg's modifiers (the raw `gg.Event.modifiers` bits,
// which gg itself reads as a `gg.Modifier` flag set) to libghostty's.
fn mods_from_gg(m u32) libghostty.Mods {
	g := unsafe { gg.Modifier(m) }
	mut mods := libghostty.Mods.empty()
	if g.has(.shift) {
		mods.set(.shift)
	}
	if g.has(.ctrl) {
		mods.set(.ctrl)
	}
	if g.has(.alt) {
		mods.set(.alt)
	}
	if g.has(.super) {
		mods.set(.super)
	}
	return mods
}

fn map_button(b gg.MouseButton) ?libghostty.MouseButton {
	return match b {
		.left { libghostty.MouseButton.left }
		.right { libghostty.MouseButton.right }
		.middle { libghostty.MouseButton.middle }
		else { none }
	}
}
