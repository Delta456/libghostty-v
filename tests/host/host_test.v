module main

import libghostty.host
import encoding.base64
import libghostty { Terminal }

// A 3x2 RGBA PNG: each row is red, green, then half-transparent blue.
const png_3x2 = 'iVBORw0KGgoAAAANSUhEUgAAAAMAAAACCAYAAACddGYaAAAAFElEQVR4nGP4z8DwHwwZ/jcwIHMAjhMK97bT1FAAAAAASUVORK5CYII='

fn test_decode_png_pixels() {
	img := host.decode_png(base64.decode(png_3x2))!
	assert img.width == 3
	assert img.height == 2
	assert img.data.len == 3 * 2 * 4
	assert img.data[0..4] == [u8(255), 0, 0, 255]
	assert img.data[4..8] == [u8(0), 255, 0, 255]
	assert img.data[8..12] == [u8(0), 0, 255, 128]
	assert img.data[12..16] == [u8(255), 0, 0, 255] // second row
}

fn test_decode_png_rejects_garbage() {
	host.decode_png('not a png'.bytes()) or { return }
	assert false, 'expected an error'
}

fn test_decode_png_rejects_empty() {
	host.decode_png([]u8{}) or { return }
	assert false, 'expected an error'
}

fn kitty_terminal() !&Terminal {
	mut t := Terminal.new(cols: 20, rows: 5)!
	t.resize(20, 5, 8, 16)!
	t.set_kitty_image_storage_limit(u64(16 * 1024 * 1024))!
	return t
}

// End to end: a Kitty graphics PNG transmission (f=100) is decoded through
// the installed stbi hook, and rejected again once the hook is removed.
fn test_kitty_png_needs_decoder() {
	host.install_defaults(random: false, logging: false)!
	mut t := kitty_terminal()!
	defer { t.free() }
	t.vt_write_string('\x1b_Ga=T,f=100,i=7,q=2;${png_3x2}\x1b\\')
	kg := t.kitty_graphics()!
	img := kg.image(7) or { panic('PNG image was not stored') }
	assert img.width()! == 3
	assert img.height()! == 2
	pixels := img.pixels() or { panic('no pixels') }
	assert pixels[0..4] == [u8(255), 0, 0, 255]

	host.uninstall_defaults()!
	t.vt_write_string('\x1b_Ga=T,f=100,i=8,q=2;${png_3x2}\x1b\\')
	if _ := t.kitty_graphics()!.image(8) {
		assert false, 'PNG must be rejected without a decoder'
	}
}

fn test_random_secure_fills_buffer() {
	mut a := []u8{len: 64}
	mut b := []u8{len: 64}
	host.random_secure(mut a)!
	host.random_secure(mut b)!
	assert a != []u8{len: 64}
	assert a != b
}

fn test_install_and_uninstall_all() {
	host.install_defaults()!
	host.uninstall_defaults()!
}

fn test_log_message_handles_every_level() {
	for level in [i32(0), 1, 2, 3, 99] {
		host.log_message(unsafe { libghostty.SysLogLevel(level) }, 'test', 'level ${level}')
	}
	host.log_message(.info, '', 'no scope')
}

fn test_decode_png_rejects_other_formats() {
	// A valid 1x1 GIF: stbi could decode it, but only PNGs are accepted.
	gif := base64.decode('R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==')
	host.decode_png(gif) or {
		assert err.msg().contains('not a PNG')
		return
	}
	assert false, 'a GIF was decoded as a PNG'
}
