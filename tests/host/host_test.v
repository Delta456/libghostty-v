module main

import libghostty.host
import compress.zlib
import encoding.base64
import hash.crc32
import libghostty { Terminal }

fn C.libghostty_v_png_live_bytes() uint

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
	host.decode_png([]u8{}) or {
		assert err.msg().contains('empty PNG data'), err.msg()
		return
	}
	assert false, 'expected an error'
}

fn kitty_terminal() !&Terminal {
	mut t := Terminal.new(cols: 20, rows: 5)!
	t.resize(20, 5, 8, 16)!
	t.set_kitty_image_storage_limit(u64(16 * 1024 * 1024))!
	return t
}

// End to end: a Kitty graphics PNG transmission (f=100) is decoded through
// the installed stb_image hook, and rejected again once the hook is removed.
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

// png_header returns a PNG signature and IHDR chunk declaring a `w`x`h`
// 8-bit RGBA image, with no image data: enough for the checks before
// decoding.
fn png_header(w u32, h u32) []u8 {
	return png_header_with(w, h, 8, 6, 0)
}

// png_header_with is `png_header` with the IHDR bit depth, color type and
// interlace method given.
fn png_header_with(w u32, h u32, depth u8, color u8, interlace u8) []u8 {
	mut b := base64.decode(png_3x2)[..16].clone() // signature, IHDR length and type
	for v in [w, h] {
		b << [u8(v >> 24), u8(v >> 16), u8(v >> 8), u8(v)]
	}
	b << [depth, color, 0, 0, interlace]
	return b
}

fn test_decode_png_rejects_oversized_images() {
	// Each is refused before stbi allocates the pixels: a few bytes can
	// declare an image of several gigabytes.
	for wh in [[u32(10001), 1], [u32(1), 10001], [u32(10000), 10001], [u32(12000), 12000]] {
		host.decode_png(png_header(wh[0], wh[1])) or {
			assert err.msg().contains('too large'), err.msg()
			continue
		}
		assert false, '${wh[0]}x${wh[1]} was not refused'
	}
}

fn test_decode_png_size_limit_allows_the_maximum() {
	// 10000x10000 is within the limits, so the error comes from decoding the
	// missing image data, not from the size check.
	host.decode_png(png_header(10000, 10000)) or {
		assert !err.msg().contains('too large'), err.msg()
		return
	}
	assert false, 'a PNG without image data decoded'
}

fn test_decode_png_rejects_a_truncated_header() {
	host.decode_png(base64.decode(png_3x2)[..20].clone()) or {
		assert err.msg().contains('not a PNG'), err.msg()
		return
	}
	assert false, 'a truncated header was decoded'
}

fn test_decode_png_checks_signature_and_ihdr_each() {
	// Each input fails one check only, so each check is tested on its own:
	// a broken signature before a valid IHDR, and a valid signature before a
	// chunk that isn't IHDR.
	mut bad_sig := base64.decode(png_3x2)
	bad_sig[1] = `X`
	mut bad_ihdr := base64.decode(png_3x2)
	bad_ihdr[12] = `X`
	for name, data in {
		'signature': bad_sig
		'IHDR':      bad_ihdr
	} {
		host.decode_png(data) or {
			assert err.msg().contains('not a PNG'), '${name}: ${err.msg()}'
			continue
		}
		assert false, 'a PNG with a broken ${name} was decoded'
	}
}

fn test_decode_png_limit_scales_to_what_the_doc_says() {
	// The doc: at 10000x10000 under 1 GiB, every 16-bit PNG is refused, and
	// interlaced 8-bit RGB and RGBA; other 8-bit PNGs decode. stb_image's
	// buffers grow with the pixel count, so 1250x1250 under 1/64 of the limit
	// is the same case.
	limit := (u64(1) << 30) / 64
	for depth in [u8(8), 16] {
		for color in [u8(0), 2, 3, 4, 6] {
			for interlace in [u8(0), 1] {
				if depth == 16 && color == 3 {
					continue // a palette has at most 8 bits
				}
				refused := depth == 16 || (interlace == 1 && color in [u8(2), 6])
				kind := '${depth}-bit color ${color} interlace ${interlace}'
				img := png_image(1250, 1250, depth, color, interlace)!
				got := host.decode_png_within(img, limit) or {
					assert refused && err.msg().contains('too large'), '${kind}: ${err.msg()}'
					continue
				}
				assert !refused, '${kind} decoded within the limit'
				assert got.width == 1250 && got.data.len == 1250 * 1250 * 4
			}
		}
	}
	assert png_live_bytes() == 0, 'the decoder kept ${png_live_bytes()} bytes'
}

fn test_decode_png_limit_holds_for_data_past_the_image() {
	// The header declares 1000x1000 (about 8 MB to decode), and the image
	// data inflates to 40 MB: the limit counts what stb_image really holds,
	// not what the header says.
	honest := png_image(1000, 1000, 8, 6, 0)!
	host.decode_png_within(honest, 16_000_000)!
	// The pixels are copied and stb_image's freed before decode returns.
	assert png_live_bytes() == 0, 'a decode kept ${png_live_bytes()} bytes'
	bomb := png_image_with_data(1000, 1000, 8, 6, 0, 40_000_000)!
	host.decode_png_within(bomb, 16_000_000) or {
		assert err.msg().contains('too large'), err.msg()
		assert png_live_bytes() == 0
		return
	}
	assert false, 'the oversized data decoded within the limit'
}

fn test_decode_png_rejects_an_unknown_color_type_or_depth() {
	for c in [[u8(8), 5, 0], [u8(8), 7, 0], [u8(3), 6, 0], [u8(8), 6, 2]] {
		mut img := png_image(3, 2, 8, 6, 0)!
		// Patch the IHDR fields and its CRC, so only these fields are wrong.
		img[24], img[25], img[28] = c[0], c[1], c[2]
		crc := crc32.sum(img[12..29])
		img[29], img[30], img[31], img[32] = u8(crc >> 24), u8(crc >> 16), u8(crc >> 8), u8(crc)
		host.decode_png(img) or {
			assert err.msg().contains('not a valid PNG'), '${c}: ${err.msg()}'
			continue
		}
		assert false, '${c} was decoded'
	}
	assert png_live_bytes() == 0
}

// png_image returns a valid all-zero `w`x`h` PNG with the given bit depth,
// color type (a palette gets a 256-color PLTE) and interlace method.
fn png_image(w u32, h u32, depth u8, color u8, interlace u8) ![]u8 {
	return png_image_with_data(w, h, depth, color, interlace, png_raw_len(w, h, depth,
		color, interlace))
}

// png_image_with_data is `png_image` with `raw_len` bytes of zero scanlines,
// whether or not that is what the header needs.
fn png_image_with_data(w u32, h u32, depth u8, color u8, interlace u8, raw_len u64) ![]u8 {
	mut b := png_header_with(w, h, depth, color, interlace)[..8].clone()
	mut ihdr := png_header_with(w, h, depth, color, interlace)[16..].clone()
	png_chunk(mut b, 'IHDR', ihdr)
	if color == 3 {
		png_chunk(mut b, 'PLTE', []u8{len: 256 * 3})
	}
	mut raw := []u8{len: int(raw_len)}
	png_chunk(mut b, 'IDAT', zlib.compress(raw)!)
	raw.clear()
	png_chunk(mut b, 'IEND', []u8{})
	return b
}

// png_raw_len is the size of the filtered scanlines of a `w`x`h` image: one
// filter byte per row, of each Adam7 pass when interlaced.
fn png_raw_len(w u32, h u32, depth u8, color u8, interlace u8) u64 {
	channels := match color {
		2 { u64(3) }
		4 { u64(2) }
		6 { u64(4) }
		else { u64(1) }
	}
	row := fn [depth, channels] (pw u64) u64 {
		return 1 + (pw * channels * depth + 7) / 8
	}
	if interlace == 0 {
		return u64(h) * row(w)
	}
	mut n := u64(0)
	for p in [[u64(0), 0, 8, 8], [u64(4), 0, 8, 8], [u64(0), 4, 4, 8], [u64(2), 0, 4, 4],
		[u64(0), 2, 2, 4], [u64(1), 0, 2, 2], [u64(0), 1, 1, 2]] {
		pw := (w + p[2] - 1 - p[0]) / p[2]
		ph := (h + p[3] - 1 - p[1]) / p[3]
		if pw > 0 && ph > 0 {
			n += ph * row(pw)
		}
	}
	return n
}

// png_chunk appends a PNG chunk: length, type, data and CRC.
fn png_chunk(mut b []u8, kind string, data []u8) {
	n := u32(data.len)
	b << [u8(n >> 24), u8(n >> 16), u8(n >> 8), u8(n)]
	mut body := kind.bytes()
	body << data
	b << body
	c := crc32.sum(body)
	b << [u8(c >> 24), u8(c >> 16), u8(c >> 8), u8(c)]
}

// png_live_bytes reports what host's PNG decoder still holds: 0 between
// decodes, unless one leaked. The tests run one at a time, so it reads the
// count without host's lock.
fn png_live_bytes() u64 {
	return u64(C.libghostty_v_png_live_bytes())
}
