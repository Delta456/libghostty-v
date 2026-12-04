// Module host wires libghostty's process-wide hooks to V standard library
// modules, so features that need host support work without writing any
// callbacks:
//
// * PNG decoding (stb_image, the decoder V's `stbi` module uses): Kitty
//   graphics images sent as PNG (`f=100`) are rejected by libghostty unless
//   a decoder is installed.
// * secure random (`crypto.rand`): an optional override of the system source
//   libghostty already uses for Kitty clipboard (OSC 5522) one-time
//   passwords; only needed on targets without one.
// * logging (`log`): libghostty's internal diagnostics go to V's logger.
//
// It is opt-in: the rest of the bindings never import it, so programs that
// don't use it don't link a PNG decoder.
//
// ```v
// import libghostty.host
//
// host.install_defaults()!
// ```
//
// The system clipboard handler lives in `libghostty.host.system_clipboard`,
// separately, because V's clipboard module links X11 on Linux.
module host

import crypto.rand
import log
import sync
import libghostty { SysImage, SysLogLevel }

#flag -I @VEXEROOT/thirdparty/stb_image
#flag @VMODROOT/host/png_decoder.o
#include "@VMODROOT/host/png_decoder.h"

fn C.libghostty_v_png_decode(buf &u8, len i32, limit uint, w &i32, h &i32, too_large &i32) &u8
fn C.libghostty_v_png_release(px &u8)

// DefaultsConfig selects which hooks `install_defaults` installs. All are on
// by default.
@[params]
pub struct DefaultsConfig {
pub:
	// png installs `decode_png` (stb_image) as the PNG decoder.
	png bool = true
	// random installs `random_secure` (crypto.rand) as the secure RNG.
	random bool = true
	// logging forwards libghostty log messages to V's `log` module.
	logging bool = true
}

// install_defaults installs the selected V standard library hooks. The hooks
// are process-global; call it once at startup, before creating terminals.
pub fn install_defaults(cfg DefaultsConfig) ! {
	if cfg.png {
		libghostty.sys_set_decode_png(decode_png)!
	}
	if cfg.random {
		libghostty.sys_set_random_secure(random_secure)!
	}
	if cfg.logging {
		libghostty.sys_set_log(log_message)!
	}
}

// uninstall_defaults removes every hook installed by `install_defaults`,
// restoring libghostty's built-in behaviour.
pub fn uninstall_defaults() ! {
	libghostty.sys_set_decode_png(none)!
	libghostty.sys_set_random_secure(none)!
	libghostty.sys_set_log(none)!
}

// decode_png decodes a PNG with stb_image into 8-bit RGBA pixels. It
// matches `libghostty.SysDecodePNGFn`, so it can also be installed on its own
// with `libghostty.sys_set_decode_png(host.decode_png)`. It refuses anything
// but a PNG, and a PNG wider or taller than 10000 pixels (libghostty's limit
// for an image). Decoding fails once stb_image would hold more than 1 GiB at
// once, whatever the header says the image is. At 10000x10000 that refuses
// every PNG with 16 bits a channel, and interlaced RGB and RGBA with 8 bits;
// other 8-bit PNGs decode. Decodes run one at a time.
pub fn decode_png(data []u8) !SysImage {
	return decode_png_within(data, png_max_live_bytes)
}

// random_secure fills `buf` from the operating system's CSPRNG
// (`crypto.rand`). It matches `libghostty.SysRandomSecureFn`.
pub fn random_secure(mut buf []u8) ! {
	rand.read(mut buf)!
}

// log_message forwards one libghostty log message to V's default logger,
// prefixed with its scope. It matches `libghostty.SysLogFn`.
pub fn log_message(level SysLogLevel, scope string, message string) {
	text := if scope == '' { 'ghostty: ${message}' } else { 'ghostty(${scope}): ${message}' }
	// Match the raw value: a level added by a newer libghostty must not fall
	// through an exhaustive enum match.
	match i32(level) {
		0 { log.error(text) }
		1 { log.warn(text) }
		2 { log.info(text) }
		else { log.debug(text) }
	}
}

// png_signature is the 8 bytes every PNG file starts with.
const png_signature = [u8(0x89), `P`, `N`, `G`, `\r`, `\n`, 0x1a, `\n`]!

// png_header_len covers the signature and the IHDR chunk up to its interlace
// byte; every PNG has IHDR first: length, type, width, height, bit depth,
// color type, compression, filter and interlace method.
const png_header_len = 29

// png_max_live_bytes bounds what stb_image may hold at once to decode one
// image.
const png_max_live_bytes = u64(1) << 30

// png_decoder_mutex serializes decodes: the C side counts what stb_image
// holds in one global.
const png_decoder_mutex = sync.new_mutex()

// png_max_dimension is libghostty's limit for a side of a Kitty image
// (`max_dimension` in its graphics_image.zig).
const png_max_dimension = u32(10000)

// decode_png_within decodes like `decode_png`, with stb_image holding at most
// `limit` bytes at once.
fn decode_png_within(data []u8, limit u64) !SysImage {
	if data.len == 0 {
		return error('libghostty.host: empty PNG data')
	}
	// stb_image also decodes JPEG, GIF and more; the copy here is built with
	// only its PNG decoder, and anything else gets a clear error.
	if data.len < png_header_len || data[..png_signature.len] != png_signature[..]
		|| data[12..16].bytestr() != 'IHDR' {
		return error('libghostty.host: not a PNG image')
	}
	w := png_u32(data[16..20])
	h := png_u32(data[20..24])
	if w > png_max_dimension || h > png_max_dimension {
		return error('libghostty.host: PNG image too large (${w}x${h}; the limit is ${png_max_dimension} pixels a side)')
	}
	mut iw, mut ih, mut too_large := i32(0), i32(0), i32(0)
	png_decoder_mutex.lock()
	defer {
		png_decoder_mutex.unlock()
	}
	px := C.libghostty_v_png_decode(data.data, i32(data.len), uint(limit), &iw, &ih,
		&too_large)
	if isnil(px) {
		if too_large != 0 {
			return error('libghostty.host: PNG image too large (${w}x${h}; decoding it needs more than ${limit / 1_000_000} MB)')
		}
		return error('libghostty.host: not a valid PNG image')
	}
	defer {
		C.libghostty_v_png_release(px)
	}
	n := int(iw) * int(ih) * 4
	return SysImage{
		width:  u32(iw)
		height: u32(ih)
		data:   unsafe { px.vbytes(n).clone() }
	}
}

// png_u32 reads a big-endian u32, as PNG stores numbers.
fn png_u32(b []u8) u32 {
	return u32(b[0]) << 24 | u32(b[1]) << 16 | u32(b[2]) << 8 | u32(b[3])
}
