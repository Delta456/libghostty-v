module main

import io
import os
import libghostty { SnapshotDecoder, Terminal }

// DecodeErrors collects the errors a callback saw, through a reference.
struct DecodeErrors {
mut:
	msgs []string
}

const reader_case_env = 'LIBGHOSTTY_V_READER_CASE'

// SnapshotFreeingReader reads `data`, and frees `term` from inside a read
// once `armed` is set (a reader must not change the terminal it restores).
@[heap]
struct SnapshotFreeingReader {
	data []u8
mut:
	pos   int
	term  &Terminal = unsafe { nil }
	armed bool
}

// read implements `io.Reader`.
fn (mut r SnapshotFreeingReader) read(mut buf []u8) !int {
	if r.armed && !isnil(r.term) {
		r.armed = false
		mut t := r.term
		t.free()
	}
	if r.pos >= r.data.len {
		return io.Eof{}
	}
	n := copy(mut buf, r.data[r.pos..])
	r.pos += n
	return n
}

// SnapshotStallingReader returns 0 bytes forever without io.Eof.
struct SnapshotStallingReader {
mut:
	calls int
}

// read implements `io.Reader`.
fn (mut r SnapshotStallingReader) read(mut _ []u8) !int {
	r.calls++
	return 0
}

// testsuite_begin runs one reader case instead of the tests when the test
// binary is started again by `reader_case`: the case panics, which a test
// can only see from outside.
fn testsuite_begin() {
	name := os.getenv(reader_case_env)
	if name == '' {
		return
	}
	run_reader_case(name) or {
		eprintln('case failed: ${err}')
		exit(3)
	}
	println('case finished')
	exit(0)
}

// Through the public API: decoding from a stalled reader returns an error.
fn test_snapshot_decoder_stalled_reader_errors() {
	mut r := &SnapshotStallingReader{}
	mut d := SnapshotDecoder.new(r) or {
		assert err.msg().contains('no data')
		return
	}
	defer { d.free() }
	d.decode() or {
		assert err.msg().contains('no data')
		return
	}
	assert false, 'expected an error'
}

fn test_reader_freeing_the_terminal_panics() {
	// The control: the same reader, not armed, decodes the whole snapshot.
	ok := reader_case('control')
	assert ok.exit_code == 0 && ok.output.contains('case finished'), ok.output
	res := reader_case('free')
	assert res.exit_code != 0, res.output
	assert res.output.contains('Terminal.free called while SnapshotDecoder.next'), res.output
}

fn test_snapshot_next_from_a_callback_fails() {
	mut d := SnapshotDecoder.from_bytes(history_snapshot()!)!
	defer { d.free() }
	mut t := d.ready()!
	defer { t.free() }
	mut log := &DecodeErrors{}
	t.on_bell(fn [mut log, mut d] (mut _ Terminal) {
		d.next() or { log.msgs << err.msg() }
	})
	t.vt_write_string('\x07')
	assert log.msgs.len == 1
	assert log.msgs[0].contains('called from a callback'), log.msgs[0]
	for d.next()! {
	} // fine once the write returned
}

// history_snapshot returns a snapshot with enough scrollback that `next` has
// history pages to restore after `ready`.
fn history_snapshot() ![]u8 {
	mut src := Terminal.new(cols: 20, rows: 4, max_scrollback_lines: 100_000)!
	defer { src.free() }
	for i in 0 .. 3000 {
		src.vt_write_string('line ${i}\r\n')
	}
	return src.snapshot_bytes()!
}

// reader_case runs `run_reader_case(name)` in a new copy of this test binary.
fn reader_case(name string) os.Result {
	os.setenv(reader_case_env, name, true)
	defer {
		os.unsetenv(reader_case_env)
	}
	return os.exec([os.executable()])
}

// run_reader_case decodes a snapshot through a reader that frees the restored
// terminal during `next` ('free'), or leaves it alone ('control').
fn run_reader_case(name string) ! {
	mut r := &SnapshotFreeingReader{
		data: history_snapshot()!
	}
	mut d := SnapshotDecoder.new(r)!
	defer { d.free() }
	t := d.ready()!
	r.term = t
	r.armed = name == 'free'
	for d.next()! {
	}
}

fn test_next_reports_a_truncated_snapshot() {
	// The renderable prefix decodes, and the history cut short is an error,
	// not the end of the snapshot.
	snap := history_snapshot()!
	mut d := SnapshotDecoder.from_bytes(snap[..snap.len - 64])!
	defer { d.free() }
	mut t := d.ready()!
	defer { t.free() }
	for _ in 0 .. 100_000 {
		more := d.next() or { return }
		assert more, 'a truncated snapshot decoded to the end'
	}
	assert false, 'next never stopped'
}

fn test_next_stays_false_after_the_terminal_is_freed() {
	// Once the snapshot is decoded the decoder no longer borrows the
	// terminal, so freeing it doesn't turn later calls into errors.
	mut d := SnapshotDecoder.from_bytes(history_snapshot()!)!
	defer { d.free() }
	mut t := d.ready()!
	for d.next()! {
	}
	t.free()
	assert !d.next()!
}
