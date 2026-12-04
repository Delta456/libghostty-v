module libghostty

import io

// Replay-safe VT continuations (`terminal.h`).
//
// A continuation is the exact byte suffix needed to reconstruct unfinished
// VT parser or UTF-8 decoder state in an equivalent terminal. It is empty at
// ground. Tracking must be enabled (`continuation_max_bytes` in
// `TerminalConfig`, or `set_continuation_max_bytes`) before the input that
// left the stream unfinished; otherwise these return `.invalid_value`.

// continuation returns a V-owned copy of the terminal's VT continuation
// (empty at ground).
pub fn (t &Terminal) continuation() ![]u8 {
	mut ptr := &u8(unsafe { nil })
	mut len := uint(0)
	check(C.ghostty_terminal_continuation_alloc(t.ptr, t.allocator, &ptr, &len))!
	return take_alloc(t.allocator, ptr, len)
}

// continuation_buf copies the continuation into `buf` and returns the
// number of bytes written. If `buf` is too small it returns
// `.out_of_space`; use `continuation_size` to learn the required size. At
// ground this returns 0 even for an empty buffer.
pub fn (t &Terminal) continuation_buf(mut buf []u8) !int {
	mut written := uint(0)
	ptr := if buf.len > 0 { &u8(buf.data) } else { &u8(unsafe { nil }) }
	check(C.ghostty_terminal_continuation_buf(t.ptr, ptr, uint(buf.len), &written))!
	return int(written)
}

// continuation_size returns the number of bytes `continuation_buf` needs.
pub fn (t &Terminal) continuation_size() !int {
	mut written := uint(0)
	r := C.ghostty_terminal_continuation_buf(t.ptr, unsafe { nil }, 0, &written)
	check_allow(r, .out_of_space)!
	return int(written)
}

// continuation_write writes the continuation to `w`. The writer is called
// synchronously (possibly several times) and must not call methods on `t`.
// Errors from `w` are returned in preference to libghostty's `.io_error`.
pub fn (t &Terminal) continuation_write(mut w io.Writer) ! {
	ptr := t.ptr
	t.while_reading(@METHOD, fn [mut w, ptr] () ! {
		with_writer(mut w, fn [ptr] (gw C.GhosttyWriter) i32 {
			return C.ghostty_terminal_continuation_write(ptr, gw)
		})!
	})!
}
