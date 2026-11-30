// Module host wires libghostty's process-wide hooks to V standard library
// modules, so features that need host support work without writing any
// callbacks:
//
// * PNG decoding (`stbi`): Kitty graphics images sent as PNG (`f=100`) are
//   rejected by libghostty unless a decoder is installed.
// * secure random (`crypto.rand`): an optional override of the system source
//   libghostty already uses for Kitty clipboard (OSC 5522) one-time
//   passwords; only needed on targets without one.
// * logging (`log`): libghostty's internal diagnostics go to V's logger.
//
// It is opt-in: the rest of the bindings never import it, so programs that
// don't use it don't link `stbi`.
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
import stbi
import libghostty { SysImage, SysLogLevel }

// DefaultsConfig selects which hooks `install_defaults` installs. All are on
// by default.
@[params]
pub struct DefaultsConfig {
pub:
	// png installs `decode_png` (stbi) as the PNG decoder.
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

// decode_png decodes a PNG with stbi into 8-bit RGBA pixels. It matches
// `libghostty.SysDecodePNGFn`, so it can also be installed on its own with
// `libghostty.sys_set_decode_png(host.decode_png)`.
pub fn decode_png(data []u8) !SysImage {
	if data.len == 0 {
		return error('libghostty.host: empty PNG data')
	}
	// stbi also decodes JPEG, GIF, BMP, PSD and more: only hand it a PNG, so
	// untrusted image data can't reach its other decoders.
	if data.len < png_signature.len || data[..png_signature.len] != png_signature[..] {
		return error('libghostty.host: not a PNG image')
	}
	mut img := stbi.load_from_memory(data.data, data.len, desired_channels: 4)!
	defer {
		img.free()
	}
	if img.width <= 0 || img.height <= 0 || isnil(img.data) {
		return error('libghostty.host: PNG decoded to an empty image')
	}
	n := img.width * img.height * 4
	return SysImage{
		width:  u32(img.width)
		height: u32(img.height)
		data:   unsafe { img.data.vbytes(n).clone() }
	}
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
