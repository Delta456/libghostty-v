module main

import io
import libghostty

// StallingReader returns 0 bytes forever without io.Eof.
struct StallingReader {
mut:
	calls int
}

fn (mut r StallingReader) read(mut _ []u8) !int {
	r.calls++
	return 0
}

struct BytesReaderT {
mut:
	data []u8
	pos  int
}

fn (mut r BytesReaderT) read(mut buf []u8) !int {
	if r.pos >= r.data.len {
		return io.Eof{}
	}
	n := copy(mut buf, r.data[r.pos..])
	r.pos += n
	return n
}

// A reader that never makes progress must fail, not hang the decoder.
fn test_reader_without_progress_fails() {
	mut r := &StallingReader{}
	ctx, gr := libghostty.new_reader_ctx(r)
	mut buf := []u8{len: 16}
	mut n := uint(99)
	ok := libghostty.reader_trampoline(gr.userdata, buf.data, uint(buf.len), &n)
	assert !ok
	assert ctx.err !is none
	assert r.calls == libghostty.max_empty_reads
}

// EOF and short reads still work.
fn test_reader_eof_and_data() {
	mut br := io.new_buffered_reader(
		reader: &BytesReaderT{
			data: 'abc'.bytes()
		}
	)
	_, gr := libghostty.new_reader_ctx(br)
	mut buf := []u8{len: 16}
	mut n := uint(0)
	assert libghostty.reader_trampoline(gr.userdata, buf.data, uint(buf.len), &n)
	assert n == 3
	assert buf[..3].bytestr() == 'abc'
	assert libghostty.reader_trampoline(gr.userdata, buf.data, uint(buf.len), &n)
	assert n == 0 // EOF
}
