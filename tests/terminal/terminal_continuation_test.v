module main

import strings
import libghostty { Terminal }

// Ported from go-libghostty terminal_continuation_test.go.

// ChunkWriter accepts at most `max` bytes per write, exercising the
// writer bridge's short-write retry.
struct ChunkWriter {
	max int
mut:
	buf []u8
}

fn (mut w ChunkWriter) write(p []u8) !int {
	n := if p.len > w.max { w.max } else { p.len }
	w.buf << p[..n]
	return n
}

// FailingWriter accepts `limit` bytes in total, then fails.
struct FailingWriter {
	limit int
mut:
	written int
}

fn (mut w FailingWriter) write(p []u8) !int {
	remaining := w.limit - w.written
	if remaining <= 0 {
		return error('continuation sink failed')
	}
	n := if p.len > remaining { remaining } else { p.len }
	w.written += n
	return n
}

fn test_terminal_continuation_disabled() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.continuation_max_bytes()! == 0
	t.continuation() or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid_value'
}

fn test_terminal_continuation_forms() {
	mut t := Terminal.new(cols: 80, rows: 24, continuation_max_bytes: 1024)!
	defer { t.free() }
	assert t.continuation_max_bytes()! == 1024
	assert t.continuation()!.len == 0

	unfinished := '\x1b[31'
	t.vt_write_string(unfinished)
	assert t.continuation()!.bytestr() == unfinished

	mut empty := []u8{}
	t.continuation_buf(mut empty) or { assert libghostty.is_result(err, .out_of_space) }
	required := t.continuation_size()!
	assert required == unfinished.len

	mut buf := []u8{len: required}
	written := t.continuation_buf(mut buf)!
	assert written == unfinished.len
	assert buf.bytestr() == unfinished

	mut w := ChunkWriter{
		max: 2
	}
	t.continuation_write(mut w)!
	assert w.buf.bytestr() == unfinished
}

fn test_terminal_continuation_writer_error() {
	mut t := Terminal.new(cols: 80, rows: 24, continuation_max_bytes: 1024)!
	defer { t.free() }
	t.vt_write_string('\x1b[31')
	mut w := FailingWriter{
		limit: 2
	}
	t.continuation_write(mut w) or {
		assert w.written == 2
		assert err.msg() == 'continuation sink failed'
		return
	}
	assert false, 'expected writer error'
}

fn test_terminal_continuation_set_and_complete() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.set_continuation_max_bytes(16)!
	t.vt_write([u8(0xF0), 0x9F])
	assert t.continuation()! == [u8(0xF0), 0x9F]
	// Complete the four-byte scalar; the stream returns to ground.
	t.vt_write([u8(0x98), 0x80])
	assert t.continuation()!.len == 0

	t.set_continuation_max_bytes(0)!
	mut sink := strings.new_builder(256)
	t.continuation_write(mut sink) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid_value'
}

fn test_terminal_continuation_buf_at_ground() {
	mut t := Terminal.new(cols: 80, rows: 24, continuation_max_bytes: 64)!
	defer { t.free() }
	t.vt_write_string('complete')
	mut empty := []u8{}
	assert t.continuation_buf(mut empty)! == 0
	assert t.continuation_size()! == 0
}
