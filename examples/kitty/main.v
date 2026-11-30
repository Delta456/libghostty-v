// kitty: the Kitty protocols from the terminal's side.
//
// The example plays a program that uses the Kitty keyboard, graphics and
// clipboard protocols, and prints what the terminal side sees. At the end
// it draws the screen and the image into kitty.png, as a renderer would
// (with the small bitmap font in font.v).
//
// ```sh
// make run-kitty
// ```
module main

import encoding.base64
import math
import stbi
import libghostty { ClipboardWrite, ClipboardWriteReply, ImageIterator, KeyEncoder, KeyEvent, RenderState, Terminal }

// The screen, and the pixel size of one cell (the renderer's font metrics).
const cols = 40
const rows = 6
const cell_w = 12
const cell_h = 24

// The PNG's window around the screen: padding and a title bar.
const pad = 12
const title_h = 30

// The size of the image the program sends.
const img_w = 96
const img_h = 48

// CSI > 1 u: turn on the Kitty keyboard protocol (flag 1: disambiguate
// escape codes, so every key has its own unambiguous sequence).
const kitty_keyboard_on = '\x1b[>1u'

// CSI < u: go back to the keyboard mode from before.
const kitty_keyboard_off = '\x1b[<u'

// KeyCase is one key to encode.
struct KeyCase {
	name string
	key  libghostty.Key
	mods libghostty.Mods
	cp   rune
}

// Canvas is an RGB pixel buffer.
struct Canvas {
	w int
	h int
mut:
	rgb []u8
}

// Canvas.new makes a `w`x`h` canvas filled with `bg`.
fn Canvas.new(w int, h int, bg libghostty.ColorRGB) Canvas {
	mut c := Canvas{w, h, []u8{len: w * h * 3}}
	c.fill(0, 0, w, h, bg)
	return c
}

// fill paints a rectangle, leaving out pixels outside the canvas.
fn (mut c Canvas) fill(x int, y int, w int, h int, color libghostty.ColorRGB) {
	for py in int_max(y, 0) .. int_min(y + h, c.h) {
		for px in int_max(x, 0) .. int_min(x + w, c.w) {
			o := (py * c.w + px) * 3
			c.rgb[o], c.rgb[o + 1], c.rgb[o + 2] = color.r, color.g, color.b
		}
	}
}

// disc paints a filled circle of radius `r` centred on (x, y).
fn (mut c Canvas) disc(x int, y int, r int, color libghostty.ColorRGB) {
	for dy in -r .. r + 1 {
		for dx in -r .. r + 1 {
			if dx * dx + dy * dy <= r * r {
				c.fill(x + dx, y + dy, 1, 1, color)
			}
		}
	}
}

// draw copies RGBA pixels `w` wide to (x, y), ignoring alpha.
fn (mut c Canvas) draw(rgba []u8, w int, x int, y int) {
	for i := 0; i + 3 < rgba.len; i += 4 {
		color := libghostty.ColorRGB{rgba[i], rgba[i + 1], rgba[i + 2]}
		c.fill(x + (i / 4) % w, y + (i / 4) / w, 1, 1, color)
	}
}

fn main() {
	mut t := Terminal.new(
		cols:               cols
		rows:               rows
		on_write_pty:       on_write_pty
		on_clipboard_write: on_clipboard_write
	)!
	defer { t.free() }
	// Image positions are computed from the cell size, so set it.
	t.resize(cols, rows, cell_w, cell_h)!
	t.set_color_background(libghostty.ColorRGB{0x1e, 0x1e, 0x2e})!
	t.set_color_foreground(libghostty.ColorRGB{0xcd, 0xd6, 0xf4})!

	keyboard(mut t)!
	send_image(mut t)!
	draw_png(mut t)!
	clipboard(mut t)!
}

// keyboard encodes the same keys before and after the program turns on the
// Kitty keyboard protocol.
fn keyboard(mut t Terminal) ! {
	println('1. Keyboard: the program turns on the Kitty keyboard protocol')
	mut enc := KeyEncoder.new()!
	defer { enc.free() }
	keys := [
		KeyCase{'Ctrl+C', .key_c, .ctrl, `c`},
		KeyCase{'Escape', .escape, libghostty.Mods.empty(), 0},
		KeyCase{'Alt+A', .key_a, .alt, `a`},
	]
	println('  legacy keys:')
	for k in keys {
		show_key(mut enc, t, k)!
	}
	t.vt_write_string(kitty_keyboard_on)
	println('  Kitty keys:')
	for k in keys {
		show_key(mut enc, t, k)!
	}
	t.vt_write_string(kitty_keyboard_off)
	println('  (legacy Alt+A starts with ESC, so it can be mistaken for Escape; Kitty keys cannot)')
}

// show_key prints the bytes a key press sends, with the encoder following
// the keyboard mode the program set.
fn show_key(mut enc KeyEncoder, t &Terminal, k KeyCase) ! {
	enc.set_from_terminal(t)!
	mut ev := KeyEvent.new(action: .press, key: k.key, mods: k.mods, unshifted_codepoint: k.cp)!
	defer { ev.free() }
	sent := enc.encode(ev)!
	println('    ${k.name} sends ${readable(sent.bytestr())}')
}

// send_image sends an image the way a program does: RGBA pixels, base64
// encoded, split into chunks of at most 4096 bytes.
fn send_image(mut t Terminal) ! {
	println('\n2. Graphics: the program sends a ${img_w}x${img_h} image after some text')
	payload := base64.encode(gradient(img_w, img_h))
	chunks := split(payload, 4096)
	println('  sent: ${chunks.len} chunks')
	t.vt_write_string('Here is an image:\r\n')
	for i, chunk in chunks {
		// m=1 means more chunks follow, m=0 that this is the last one.
		more := if i < chunks.len - 1 { 1 } else { 0 }
		// The first chunk also says what to do: transmit and display (a=T),
		// 32-bit RGBA pixels (f=32), the size, and image id 1.
		keys := if i == 0 { 'a=T,f=32,s=${img_w},v=${img_h},i=1,m=${more}' } else { 'm=${more}' }
		t.vt_write_string(kitty_graphics(keys, chunk))
	}
	t.vt_write_string('\r\n\r\n...and text after it.')

	img := t.kitty_graphics()!.image(1) or { return error('image 1 was not stored') }
	width := img.width()!
	height := img.height()!
	format := img.format()!
	println('  libghostty stored image 1: ${width}x${height} ${format}')
}

// draw_png draws the screen into kitty.png the way a renderer does: the
// text of each cell, then each image in the render state's image list.
fn draw_png(mut t Terminal) ! {
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!
	mut canvas := window(rs.colors()!.background)
	for row in rs.rows()! {
		for cell in row.cells()! {
			canvas.draw_text(pad + cell.x * cell_w, title_h + row.y * cell_h, cell.text, cell.fg)
		}
	}
	mut it := ImageIterator.new()!
	defer { it.free() }
	rs.image_iterator(mut it)!
	for it.next() {
		info := it.info()!
		img := t.kitty_graphics()!.image(info.image_id) or { continue }
		pixels := img.pixels() or { continue }
		x := info.viewport_col * cell_w + i32(info.cell_offset_x)
		y := info.viewport_row * cell_h + i32(info.cell_offset_y)
		println('  a renderer draws image ${info.image_id} at pixel (${x}, ${y})')
		canvas.draw(pixels, img_w, pad + x, title_h + y)
	}
	stbi.stbi_write_png('kitty.png', canvas.w, canvas.h, 3, canvas.rgb.data, canvas.w * 3)!
	println('  wrote kitty.png: the screen with the image')
}

// window makes the PNG's canvas: a title bar with three buttons and a
// title, then the screen area in `bg` with some padding.
fn window(bg libghostty.ColorRGB) Canvas {
	mut c := Canvas.new(cols * cell_w + 2 * pad, title_h + rows * cell_h + pad, bg)
	bar_h := title_h - 6
	c.fill(0, 0, c.w, bar_h, libghostty.ColorRGB{0x18, 0x18, 0x25})
	c.disc(18, bar_h / 2, 6, libghostty.ColorRGB{0xf3, 0x8b, 0xa8})
	c.disc(38, bar_h / 2, 6, libghostty.ColorRGB{0xf9, 0xe2, 0xaf})
	c.disc(58, bar_h / 2, 6, libghostty.ColorRGB{0xa6, 0xe3, 0xa1})
	title := 'kitty example'
	c.draw_text((c.w - title.len * cell_w) / 2, -1, title, libghostty.ColorRGB{0xa6, 0xad, 0xc8})
	return c
}

// clipboard copies text with the Kitty clipboard protocol (OSC 5522): a
// `write` starts the copy, each `wdata` carries base64 data for one MIME
// type, and an empty `wdata` ends it.
fn clipboard(mut t Terminal) ! {
	println('\n3. Clipboard: the program copies text with OSC 5522')
	mime := base64.encode_str('text/plain')
	data := base64.encode_str('hello from a program')
	t.vt_write_string(kitty_clipboard('type=write:id=c1'))
	t.vt_write_string(kitty_clipboard('type=wdata:mime=${mime};${data}'))
	t.vt_write_string(kitty_clipboard('type=wdata'))
}

// on_write_pty receives what the terminal writes back to the program.
fn on_write_pty(mut _ Terminal, data []u8) {
	println('  the terminal replied: ${readable(data.bytestr())}')
}

// on_clipboard_write is where the terminal hands a copy to the system
// clipboard.
fn on_clipboard_write(mut _ Terminal, w ClipboardWrite) ClipboardWriteReply {
	for c in w.contents {
		println('  clipboard callback got ${c.mime}: "${c.data.bytestr()}"')
	}
	return ClipboardWriteReply{
		result: .success
	}
}

// kitty_graphics wraps one graphics command: APC G <keys> ; <payload> ST.
fn kitty_graphics(keys string, payload string) string {
	return '\x1b_G${keys};${payload}\x1b\\'
}

// kitty_clipboard wraps one clipboard command: OSC 5522 ; <params> ST.
fn kitty_clipboard(params string) string {
	return '\x1b]5522;${params}\x1b\\'
}

// readable shows the control characters in `s` (ESC and ^C).
fn readable(s string) string {
	return s.replace('\x1b', 'ESC').replace('\x03', '^C')
}

// split cuts `s` into pieces of at most `size` bytes.
fn split(s string, size int) []string {
	mut pieces := []string{}
	for i := 0; i < s.len; i += size {
		pieces << s[i..math.min(i + size, s.len)]
	}
	return pieces
}

// gradient makes RGBA pixels: a horizontal hue gradient with a lighter
// disc in the middle.
fn gradient(w int, h int) []u8 {
	mut px := []u8{cap: w * h * 4}
	for y in 0 .. h {
		for x in 0 .. w {
			mut rgb := [u8(255 - x * 255 / w), u8(x * 255 / w), u8(128 + y * 127 / h)]
			if math.hypot(f64(x - w / 2), f64(y - h / 2)) < f64(h) / 3 {
				rgb = rgb.map(it / 2 + 128)
			}
			px << rgb
			px << 255
		}
	}
	return px
}
