module main

import libghostty { SysImage, SysLogLevel }

struct LogSink {
mut:
	lines []string
}

struct OtherUserdata {
	a u64 = 0xdeadbeef
	b u64 = 0xfeedface
}

struct LogCount {
mut:
	n int
}

fn test_sys_log_level_string() {
	assert SysLogLevel.error.str() == 'error'
	assert SysLogLevel.warning.str() == 'warning'
	assert SysLogLevel.info.str() == 'info'
	assert SysLogLevel.debug.str() == 'debug'
	raw := i32(99)
	assert unsafe { SysLogLevel(raw) }.str() == 'unknown'
	assert libghostty.sys_log_level_name(-1) == 'unknown'
}

fn test_sys_set_log_none() {
	// Clearing should always succeed.
	libghostty.sys_set_log(none)!
}

fn test_sys_set_log_stderr() {
	libghostty.sys_set_log_stderr()!
	libghostty.sys_set_log(none)!
}

fn test_sys_log_trampoline_direct() {
	mut got := []string{}
	mut gp := &got
	libghostty.sys_set_log(fn [mut gp] (level SysLogLevel, scope string, message string) {
		gp << '${level}|${scope}|${message}'
	})!
	scope := 'osc'
	msg := 'hello'
	libghostty.sys_log_trampoline(voidptr(libghostty.sys_callbacks_state()), i32(SysLogLevel.warning), scope.str,
		uint(scope.len), msg.str, uint(msg.len))
	libghostty.sys_log_trampoline(voidptr(libghostty.sys_callbacks_state()), i32(SysLogLevel.info), unsafe { nil },
		0, msg.str, uint(msg.len))
	assert got == ['warning|osc|hello', 'info||hello']
	libghostty.sys_set_log(none)!
	// With no callback installed the trampoline is a no-op.
	libghostty.sys_log_trampoline(voidptr(libghostty.sys_callbacks_state()), 0, unsafe { nil }, 0, unsafe { nil },
		0)
	assert got.len == 2
}

fn test_sys_set_decode_png_none() {
	libghostty.sys_set_decode_png(none)!
}

fn test_sys_set_decode_png_callback() {
	libghostty.sys_set_decode_png(fn (data []u8) !SysImage {
		return SysImage{
			width:  1
			height: 1
			data:   [u8(0), 0, 0, 255]
		}
	})!
	// Drive the trampoline directly with the default allocator.
	mut out := C.GhosttySysImage{}
	png := [u8(0x89), `P`, `N`, `G`]
	ok := libghostty.sys_decode_png_trampoline(voidptr(libghostty.sys_callbacks_state()), unsafe { nil },
		png.data, uint(png.len), &out)
	assert ok
	assert out.width == 1 && out.height == 1 && out.data_len == 4
	assert unsafe { out.data[3] } == 255
	C.ghostty_free(unsafe { nil }, out.data, out.data_len)
	libghostty.sys_set_decode_png(none)!
}

fn test_sys_decode_png_rejects_wrong_size() {
	// 2x1 pixels need 8 bytes of RGBA; 6 (RGB) would make libghostty read
	// past the end, so the image is rejected.
	libghostty.sys_set_decode_png(fn (data []u8) !SysImage {
		return SysImage{
			width:  2
			height: 1
			data:   [u8(1), 2, 3, 4, 5, 6]
		}
	})!
	mut out := C.GhosttySysImage{}
	png := [u8(0x89), `P`, `N`, `G`]
	ok := libghostty.sys_decode_png_trampoline(voidptr(libghostty.sys_callbacks_state()), unsafe { nil },
		png.data, uint(png.len), &out)
	assert !ok
	assert isnil(out.data)
	libghostty.sys_set_decode_png(none)!
}

fn test_sys_set_random_secure_none() {
	libghostty.sys_set_random_secure(none)!
}

fn test_sys_set_random_secure_callback() {
	libghostty.sys_set_random_secure(fn (mut buf []u8) ! {
		for i in 0 .. buf.len {
			buf[i] = u8(i)
		}
	})!
	mut buf := []u8{len: 4}
	assert libghostty.sys_random_secure_trampoline(voidptr(libghostty.sys_callbacks_state()), buf.data, 4)
	assert buf == [u8(0), 1, 2, 3]
	// Restore the platform source so this process-global option cannot
	// affect later tests.
	libghostty.sys_set_random_secure(none)!
	assert !libghostty.sys_random_secure_trampoline(voidptr(libghostty.sys_callbacks_state()), buf.data, 4)
}

fn test_sys_set_raw_invalid() {
	libghostty.sys_set_raw(.invalid, unsafe { nil }) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid option to fail'
}

// A callback that replaces `buf` (e.g. `buf = rand.bytes(buf.len)!`) instead
// of filling it in place must still fill libghostty's buffer, or fail; it
// must never report success with the C buffer untouched.
fn test_sys_random_secure_reassigned_buffer() {
	libghostty.sys_set_random_secure(fn (mut buf []u8) ! {
		buf = []u8{len: buf.len, init: 0x5a}
	})!
	mut buf := []u8{len: 4}
	assert libghostty.sys_random_secure_trampoline(voidptr(libghostty.sys_callbacks_state()), buf.data, 4)
	assert buf == [u8(0x5a), 0x5a, 0x5a, 0x5a]
	// A replacement of the wrong length cannot fill the request.
	libghostty.sys_set_random_secure(fn (mut buf []u8) ! {
		buf = []u8{len: 2, init: 1}
	})!
	assert !libghostty.sys_random_secure_trampoline(voidptr(libghostty.sys_callbacks_state()), buf.data, 4)
	// Growing the slice in place (append) reallocates too.
	libghostty.sys_set_random_secure(fn (mut buf []u8) ! {
		buf.clear()
		buf << [u8(7), 7, 7, 7]
	})!
	buf = []u8{len: 4}
	assert libghostty.sys_random_secure_trampoline(voidptr(libghostty.sys_callbacks_state()), buf.data, 4)
	assert buf == [u8(7), 7, 7, 7]
	libghostty.sys_set_random_secure(none)!
}

fn test_sys_callbacks_survive_a_raw_userdata() {
	// Typed callbacks must not depend on the C userdata, which sys_set_raw
	// can replace with anything.
	mut log := &LogCount{}
	libghostty.sys_set_log(fn [mut log] (_ libghostty.SysLogLevel, _ string, _ string) {
		log.n++
	})!
	defer { libghostty.sys_set_log(none) or {} }
	other := &OtherUserdata{}
	libghostty.sys_set_raw(.userdata, voidptr(other))!
	defer { libghostty.sys_set_raw(.userdata, unsafe { nil }) or {} }
	mut t := libghostty.Terminal.new(cols: 10, rows: 2)!
	defer { t.free() }
	t.vt_write_string('\x1b[?9999h') // an unknown mode: libghostty logs it
	assert log.n > 0
}
