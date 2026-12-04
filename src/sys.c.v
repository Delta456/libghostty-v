module libghostty

// Process-global system configuration (`sys.h`).
//
// libghostty lets the embedder supply a few platform services: a log sink,
// a PNG decoder (which enables PNG images in the Kitty Graphics Protocol),
// and a secure random source. These are process-global and not thread-safe:
// configure them at startup, before any other thread uses the library.

// C.GhosttySysImage is a decoded image in the form libghostty's PNG hook
// hands back; a `SysDecodePNGFn` returns a `SysImage` instead.
@[typedef]
pub struct C.GhosttySysImage {
pub mut:
	width    u32
	height   u32
	data     &u8
	data_len uint
}

fn C.ghostty_sys_set(option i32, value voidptr) i32
fn C.ghostty_sys_log_stderr(userdata voidptr, level i32, scope &u8, scope_len uint, message &u8, message_len uint)

// SysOption identifies a process-global option for `sys_set_raw`
// (`GhosttySysOption`).
pub enum SysOption as i32 {
	invalid       = 0
	userdata      = 1 // void*
	decode_png    = 2 // GhosttySysDecodePngFn
	log           = 3 // GhosttySysLogFn
	random_secure = 4 // GhosttySysRandomSecureFn
}

// SysLogFn receives internal library log messages. `scope` identifies the
// subsystem (e.g. "osc", "kitty") and is empty for unscoped messages. It
// may be called from any thread.
pub type SysLogFn = fn (level SysLogLevel, scope string, message string)

// SysImage is a decoded image returned by a `SysDecodePNGFn`.
pub struct SysImage {
pub:
	// width is the image width in pixels.
	width u32
	// height is the image height in pixels.
	height u32
	// data holds the pixels as 8-bit RGBA, four bytes per pixel, row by row
	// from the top-left corner with no padding: `width*height*4` bytes.
	data []u8
}

// SysDecodePNGFn decodes the PNG image in `data` and returns its pixels.
// Return an error if the image cannot be decoded; it is then rejected, as is
// an image whose `data` isn't exactly `width*height*4` bytes.
// `data` is only valid during the call. The returned pixels are copied into
// memory owned by libghostty.
pub type SysDecodePNGFn = fn (data []u8) !SysImage

// SysRandomSecureFn fills `buf` with cryptographically secure random bytes.
// It must use a real CSPRNG, because libghostty uses the output for secrets
// such as Kitty clipboard protocol one-time passwords. Return an error when
// secure entropy is unavailable.
pub type SysRandomSecureFn = fn (mut buf []u8) !

// SysLogLevel is the severity of a library log message (`GhosttySysLogLevel`).
pub enum SysLogLevel as i32 {
	error   = 0
	warning = 1
	info    = 2
	debug   = 3
}

// str returns a human-readable name for the log level ("error",
// "warning", "info", "debug", or "unknown" for out-of-range values).
pub fn (l SysLogLevel) str() string {
	return sys_log_level_name(i32(l))
}

// sys_log_level_name returns the name of a raw `GhosttySysLogLevel` value,
// or "unknown" if it is out of range.
pub fn sys_log_level_name(level i32) string {
	return match level {
		0 { 'error' }
		1 { 'warning' }
		2 { 'info' }
		3 { 'debug' }
		else { 'unknown' }
	}
}

// sys_set_raw sets a process-global option directly. `value` is the option's
// documented input (a function pointer for callback options, or nil to
// clear). Prefer the typed `sys_set_*` functions. They don't use
// `.userdata`, so it stays free for callbacks set here.
pub fn sys_set_raw(option SysOption, value voidptr) ! {
	check(C.ghostty_sys_set(i32(option), value))!
}

// sys_set_log installs a V callback that receives internal library log
// messages. Pass `none` to clear it and discard log messages.
//
// Which levels are emitted depends on the library's build mode: debug
// builds emit all levels; release builds emit info and above.
//
// Not safe for concurrent use: configure at startup before creating
// terminals.
pub fn sys_set_log(f ?SysLogFn) ! {
	// Record the callback only once libghostty has accepted the hook.
	sys_set_hook(.log, f != none, voidptr(sys_log_trampoline))!
	mut st := sys_callbacks_state()
	st.log = f
}

// sys_set_log_stderr installs libghostty's built-in stderr logger, which
// formats each message as "[level](scope): message\n" and writes it to
// stderr in a thread-safe manner.
pub fn sys_set_log_stderr() ! {
	// Drop the V callback only once libghostty has accepted the new hook: on
	// failure the old trampoline stays installed and still needs it.
	sys_set_raw(.log, voidptr(C.ghostty_sys_log_stderr))!
	mut st := sys_callbacks_state()
	st.log = none
}

// sys_set_decode_png installs a V PNG decoder, enabling PNG support in the
// Kitty Graphics Protocol. Pass `none` to clear it and disable PNG decoding.
//
// Not safe for concurrent use: configure at startup before terminals may
// process image data.
pub fn sys_set_decode_png(f ?SysDecodePNGFn) ! {
	// Record the callback only once libghostty has accepted the hook.
	sys_set_hook(.decode_png, f != none, voidptr(sys_decode_png_trampoline))!
	mut st := sys_callbacks_state()
	st.decode_png = f
}

// sys_set_random_secure overrides libghostty's platform secure-random
// source. Pass `none` to restore the platform default. Targets without a
// platform source (e.g. wasm32-freestanding) need an override for
// operations that mint secrets.
pub fn sys_set_random_secure(f ?SysRandomSecureFn) ! {
	// Record the callback only once libghostty has accepted the hook.
	sys_set_hook(.random_secure, f != none, voidptr(sys_random_secure_trampoline))!
	mut st := sys_callbacks_state()
	st.random_secure = f
}

// SysCallbacks holds the installed V callbacks. A single instance lives in
// a module constant (a GC root); the trampolines read it directly, so the
// C userdata option is never needed.
@[heap]
struct SysCallbacks {
mut:
	log           ?SysLogFn
	decode_png    ?SysDecodePNGFn
	random_secure ?SysRandomSecureFn
}

const sys_callbacks = &SysCallbacks{}

fn sys_log_trampoline(_ voidptr, level i32, scope &u8, scope_len uint, message &u8, message_len uint) {
	st := sys_callbacks_state()
	cb := st.log or { return }
	s := if scope_len > 0 { unsafe { tos(scope, int(scope_len)).clone() } } else { '' }
	m := if message_len > 0 { unsafe { tos(message, int(message_len)).clone() } } else { '' }
	cb(unsafe { SysLogLevel(level) }, s, m)
}

fn sys_decode_png_trampoline(_ voidptr, allocator &C.GhosttyAllocator, data &u8, data_len uint, out &C.GhosttySysImage) bool {
	st := sys_callbacks_state()
	cb := st.decode_png or { return false }
	input := if data_len > 0 { unsafe { data.vbytes(int(data_len)) } } else { []u8{} }
	img := cb(input) or { return false }
	// libghostty reads width * height * 4 bytes: refuse an image of any
	// other size (RGB instead of RGBA, say) rather than let it read past it.
	if img.data.len == 0 || u64(img.data.len) != u64(img.width) * u64(img.height) * 4 {
		return false
	}
	buf := C.ghostty_alloc(allocator, uint(img.data.len))
	if isnil(buf) {
		return false
	}
	unsafe {
		vmemcpy(buf, img.data.data, img.data.len)
		out.width = img.width
		out.height = img.height
		out.data = buf
		out.data_len = uint(img.data.len)
	}
	return true
}

fn sys_random_secure_trampoline(_ voidptr, buf &u8, len uint) bool {
	st := sys_callbacks_state()
	cb := st.random_secure or { return false }
	if len > 0 && isnil(buf) {
		return false
	}
	mut b := if len > 0 { unsafe { buf.vbytes(int(len)) } } else { []u8{} }
	cb(mut b) or { return false }
	// The callback may have replaced or regrown `b` instead of filling it in
	// place; libghostty's buffer must then be filled from the new array, or
	// the request fails (never report success with `buf` untouched).
	if len > 0 && b.data != voidptr(buf) {
		if b.len != int(len) {
			return false
		}
		unsafe { vmemcpy(buf, b.data, int(len)) }
	}
	return true
}

fn sys_callbacks_state() &SysCallbacks {
	return unsafe { sys_callbacks }
}

// sys_set_hook installs `trampoline` for `option`, or clears it.
fn sys_set_hook(option SysOption, set bool, trampoline voidptr) ! {
	sys_set_raw(option, if set { trampoline } else { unsafe { nil } })!
}
