module libghostty

import io

// Streaming I/O callbacks (`io.h`).

@[typedef]
struct C.GhosttyReader {
pub mut:
	read     voidptr // GhosttyReaderFn
	userdata voidptr
}

@[typedef]
struct C.GhosttyWriter {
pub mut:
	write    voidptr // GhosttyWriterFn
	userdata voidptr
}

@[typedef]
struct C.GhosttyMimeReader {
pub mut:
	read     voidptr // GhosttyMimeReaderFn
	userdata voidptr
}

struct ReaderCtx {
mut:
	r io.Reader
pub mut:
	// err is the error the reader returned, if any.
	err IError = none
}

struct WriterCtx {
mut:
	w   io.Writer
	err IError = none
}

// max_empty_reads bounds how many consecutive zero-length reads
// `reader_trampoline` tolerates before failing.
const max_empty_reads = 1000

// with_writer calls `f` with a C GhosttyWriter that forwards into `w`.
// Errors from `w` are surfaced in preference to libghostty's IO_ERROR.
fn with_writer(mut w io.Writer, f fn (gw C.GhosttyWriter) i32) ! {
	mut ctx := &WriterCtx{
		w: w
	}
	r := f(C.GhosttyWriter{
		write:    voidptr(writer_trampoline)
		userdata: ctx
	})
	if ctx.err !is none {
		return ctx.err
	}
	check(r)!
}

// new_reader_ctx returns a heap context and C GhosttyReader that pulls from `r`.
fn new_reader_ctx(r io.Reader) (&ReaderCtx, C.GhosttyReader) {
	ctx := &ReaderCtx{
		r: r
	}
	return ctx, C.GhosttyReader{
		read:     voidptr(reader_trampoline)
		userdata: ctx
	}
}

fn writer_trampoline(userdata voidptr, data &u8, len uint) bool {
	mut ctx := unsafe { &WriterCtx(userdata) }
	mut off := 0
	for off < int(len) {
		n := ctx.w.write(unsafe { (data + off).vbytes(int(len) - off) }) or {
			ctx.err = err
			return false
		}
		if n <= 0 {
			ctx.err = error('short write')
			return false
		}
		off += n
	}
	return true
}

fn reader_trampoline(userdata voidptr, buffer &u8, capacity uint, out_read &uint) bool {
	mut ctx := unsafe { &ReaderCtx(userdata) }
	mut buf := unsafe { buffer.vbytes(int(capacity)) }
	// libghostty treats a zero-length read as definitive EOF, while a V
	// io.Reader signals EOF with io.Eof and may return 0 bytes without it, so
	// retry zero-length reads, but only a bounded number of times: a reader
	// that never makes progress is an error, not an endless loop (and not a
	// silent EOF, which would truncate the input).
	for _ in 0 .. max_empty_reads {
		n := ctx.r.read(mut buf) or {
			if err is io.Eof {
				unsafe {
					*out_read = 0
				}
				return true
			}
			ctx.err = err
			return false
		}
		if n > 0 {
			unsafe {
				*out_read = uint(n)
			}
			return true
		}
	}
	ctx.err = error('libghostty: reader returned no data ${max_empty_reads} times in a row without io.Eof')
	return false
}
