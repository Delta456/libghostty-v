module main

import gg
import time
import libghostty

struct KeyCase {
	name string
	got  []u8
	want string
}

// run_smoke exercises everything but the window: pty → terminal → render
// state → frame, and the key encoding used for keyboard input. CI runs it
// with `ghostling --smoke`.
fn run_smoke() ! {
	mut s := Session.new(cols: 40, rows: 5, argv: ['sh', '-c', 'printf hello'])!
	defer { s.free() }
	deadline := time.now().add(5 * time.second)
	for !s.exited {
		if time.now() > deadline {
			return error('timed out waiting for the child to exit')
		}
		s.pump(max_pty_bytes_per_frame)!
		if !s.exited {
			s.pty.wait_readable(50)!
		}
	}
	code := s.pty.wait()!
	if code != 0 {
		return error('child exited with ${code}')
	}

	mut r := Renderer.new()!
	defer { r.free() }
	r.build(s.term, Metrics{}, true)!
	row0 := r.row_text(0)!
	println('smoke: row 0 = "${row0}"')
	if row0 != 'hello' {
		return error('row 0 is "${row0}", want "hello"')
	}
	// The frame has one glyph per letter, on row 0, plus the cursor after it.
	glyphs := r.frame.glyphs.filter(it.row == 0).map(it.text).join('')
	if glyphs != 'hello' {
		return error('frame glyphs on row 0 are "${glyphs}", want "hello"')
	}
	if !r.frame.rects.any(it.x == f32(5 * 8) && it.y == 0) {
		return error('no block cursor drawn at column 5')
	}

	// An unchanged terminal keeps the frame; new styled output rebuilds it.
	r.build(s.term, Metrics{}, true)!
	if r.frame.glyphs.len != 5 {
		return error('unchanged frame was rebuilt differently')
	}
	s.term.vt_write_string('\r\n\x1b[1;38;2;255;0;0mred\x1b[0m')
	r.build(s.term, Metrics{}, true)!
	red := r.frame.glyphs.filter(it.row == 1)
	if red.map(it.text).join('') != 'red' || !red.all(it.bold && it.color == gg.Color{255, 0, 0, 255}) {
		return error('row 1 is not bold red "red": ${red}')
	}

	// Keyboard path: gg key codes through the libghostty key encoder.
	mut kb := Keyboard.new()!
	defer { kb.free() }
	t := s.term
	ctrl := u32(gg.Modifier.ctrl)
	cases := [
		KeyCase{'enter', kb.key_down(t, .enter, 0, false)!, '\r'},
		KeyCase{'backspace', kb.key_down(t, .backspace, 0, false)!, '\x7f'},
		KeyCase{'tab', kb.key_down(t, .tab, 0, false)!, '\t'},
		KeyCase{'escape', kb.key_down(t, .escape, 0, false)!, '\x1b'},
		KeyCase{'up', kb.key_down(t, .up, 0, false)!, '\x1b[A'},
		KeyCase{'page_down', kb.key_down(t, .page_down, 0, false)!, '\x1b[6~'},
		KeyCase{'f1', kb.key_down(t, .f1, 0, false)!, '\x1bOP'},
		KeyCase{'f12', kb.key_down(t, .f12, 0, false)!, '\x1b[24~'},
		KeyCase{'a', key_with_char(mut kb, t, .a, `a`, 0)!, 'a'},
		KeyCase{'shift+a', key_with_char(mut kb, t, .a, `A`, u32(gg.Modifier.shift))!, 'A'},
		KeyCase{'ctrl+c', key_with_char(mut kb, t, .c, `c`, ctrl)!, '\x03'},
		KeyCase{'ctrl+c (no char)', kb_ctrl_no_char(mut kb, t)!, '\x03'},
		KeyCase{'é (char only)', kb.char(t, u32(`é`), 0)!, 'é'},
	]
	for c in cases {
		if c.got.bytestr() != c.want {
			return error('key ${c.name}: got ${c.got.bytestr().bytes()}, want ${c.want.bytes()}')
		}
	}
	// gg's modifier flags map one to one onto libghostty's.
	got := mods_from_gg(u32(gg.Modifier.ctrl | .shift | .alt | .super))
	if got != libghostty.Mods.ctrl | .shift | .alt | .super || mods_from_gg(0) != libghostty.Mods.empty() {
		return error('modifier mapping: got ${got.names()}')
	}
	println('smoke: ${cases.len} key encodings OK')
	smoke_selection()!
	println('smoke: OK')
}

fn key_with_char(mut kb Keyboard, t &libghostty.Terminal, code gg.KeyCode, ch rune, mods u32) ![]u8 {
	mut out := kb.key_down(t, code, mods, false)!
	out << kb.char(t, u32(ch), mods)!
	return out
}

fn kb_ctrl_no_char(mut kb Keyboard, t &libghostty.Terminal) ![]u8 {
	mut out := kb.key_down(t, .c, u32(gg.Modifier.ctrl), false)!
	out << kb.flush(t)!
	return out
}

// smoke_selection drives the selector with window coordinates, as mouse
// events do: a drag selects cells, a double click a word, and a plain
// click clears the selection.
fn smoke_selection() ! {
	mut s := Session.new(cols: 20, rows: 3, argv: ['sh', '-c', 'exit 0'])!
	defer { s.free() }
	s.term.vt_write_string('hello world')
	mut sel := Selector.new()!
	defer { sel.free() }
	m := Metrics{
		cell_w: 10
		cell_h: 20
		pad:    4
	}
	// x of the middle of column `c`, y of the middle of row 0.
	cx := fn [m] (c int) f32 {
		return f32(m.pad + c * m.cell_w + m.cell_w / 2)
	}
	y := f32(m.pad + m.cell_h / 2)

	mut r := Renderer.new()!
	defer { r.free() }
	r.build(s.term, m, true)!
	if r.frame.rects.any(it.y == f32(m.pad) && it.x < f32(m.pad + 5 * m.cell_w)) {
		return error('row 0 has a background before anything is selected')
	}
	sel.down(mut s.term, s, m, cx(0), y)!
	// A cell joins a drag once the pointer passes its middle, as in Ghostty.
	sel.move(mut s.term, s, m, cx(4) + 3, y)!
	sel.up(mut s.term, s, m, cx(4) + 3, y)!
	got_hello := sel.text(s.term)!
	if got_hello != 'hello' {
		return error('drag selected "${got_hello}", want "hello"')
	}
	// The selection must reach the screen: the frame is rebuilt and the five
	// selected cells get a highlight behind them.
	r.build(s.term, m, true)!
	highlighted := r.frame.rects.filter(it.y == f32(m.pad) && it.x < f32(m.pad + 5 * m.cell_w)).len
	if highlighted != 5 {
		return error('${highlighted} cells highlighted after selecting "hello", want 5')
	}
	// Double click on "world" (two presses at the same spot, quickly).
	time.sleep(600 * time.millisecond) // not a double click with the drag above
	for _ in 0 .. 2 {
		sel.down(mut s.term, s, m, cx(8), y)!
		sel.up(mut s.term, s, m, cx(8), y)!
	}
	got_world := sel.text(s.term)!
	if got_world != 'world' {
		return error('double click selected "${got_world}", want "world"')
	}
	time.sleep(600 * time.millisecond)
	sel.down(mut s.term, s, m, cx(2), y)!
	sel.up(mut s.term, s, m, cx(2), y)!
	got_none := sel.text(s.term)!
	if got_none != '' {
		return error('a plain click left "${got_none}" selected')
	}
	println('smoke: selection (drag, double click, clear) OK')
}
