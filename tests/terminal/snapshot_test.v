module main

import strings
import io
import libghostty { Formatter, KittyGraphicsImage, SnapshotDecoder, SnapshotDecoderData, SnapshotDecoderOption, Terminal }

// SnapChunkWriter accepts at most `max` bytes per call to exercise the
// writer adapter's short-write loop.
struct SnapChunkWriter {
	max int
mut:
	buf []u8
}

fn (mut w SnapChunkWriter) write(b []u8) !int {
	n := if b.len > w.max { w.max } else { b.len }
	w.buf << b[..n]
	return n
}

// SnapFailingWriter accepts `limit` bytes, then fails.
struct SnapFailingWriter {
	limit int
mut:
	written int
}

fn (mut w SnapFailingWriter) write(b []u8) !int {
	if w.written >= w.limit {
		return error('snapshot sink failed')
	}
	n := if b.len > w.limit - w.written { w.limit - w.written } else { b.len }
	w.written += n
	return n
}

// SnapChunkReader deliberately returns short reads to verify that the reader
// adapter and decoder continue until a marker is complete.
struct SnapChunkReader {
	data []u8
	max  int
mut:
	pos int
}

fn (mut r SnapChunkReader) read(mut buf []u8) !int {
	if r.pos >= r.data.len {
		return io.Eof{}
	}
	mut n := r.data.len - r.pos
	if n > r.max {
		n = r.max
	}
	if n > buf.len {
		n = buf.len
	}
	copy(mut buf[..n], r.data[r.pos..r.pos + n])
	r.pos += n
	return n
}

struct SnapErrorReader {}

fn (mut r SnapErrorReader) read(mut buf []u8) !int {
	_ = buf.len
	return error('snapshot source failed')
}

fn snap_format(t &Terminal) !string {
	mut f := Formatter.new(t, format: .plain)!
	defer { f.free() }
	return f.format_string()!
}

fn new_snapshot_terminal() !&Terminal {
	mut t := Terminal.new(
		cols:                   80
		rows:                   24
		continuation_max_bytes: 1024
		max_scrollback_lines:   1000
	)!
	t.set_title('snapshot title')!
	t.vt_write_string('hello ')
	t.vt_write_string('\x1b[31')
	return t
}

fn test_snapshot_encode_forms_and_decode() {
	mut t := new_snapshot_terminal()!
	defer { t.free() }

	snapshot := t.snapshot_bytes()!
	assert snapshot.len > 8
	assert snapshot[..8].bytestr() == 'GHOSTSNP'

	required := t.snapshot_size()!
	assert required == snapshot.len
	mut empty := []u8{}
	t.snapshot_into(mut empty) or { assert libghostty.is_result(err, .out_of_space) }

	mut buf := []u8{len: required}
	written := t.snapshot_into(mut buf)!
	assert written == required
	assert buf == snapshot

	mut w := SnapChunkWriter{
		max: 17
	}
	t.snapshot_encode(mut w)!
	assert w.buf == snapshot

	// The bytes constructor copies its source, so mutating the caller's
	// slice after construction is safe.
	mut caller_bytes := snapshot.clone()
	mut d := SnapshotDecoder.from_bytes(caller_bytes, max_continuation_bytes: 4096)!
	defer { d.free() }
	for i in 0 .. caller_bytes.len {
		caller_bytes[i] = 0
	}

	assert d.max_continuation_bytes()! == 4096
	assert !d.retain_continuation()!
	assert d.source_offset()! == 0

	mut restored := d.decode()!
	defer { restored.free() }

	assert d.source_offset()! == uint(snapshot.len)
	// Decoded terminals have continuation tracking disabled by default.
	assert restored.continuation_max_bytes()! == 0
	assert restored.title()! == 'snapshot title'

	// Finish the SGR sequence that was incomplete when the snapshot was
	// taken. Correctly rendering the following text proves the parser
	// continuation state was restored, not merely the visible grid.
	restored.vt_write_string('mred')
	assert snap_format(restored)!.contains('hello red')
}

fn test_snapshot_reader_round_trip() {
	mut t := new_snapshot_terminal()!
	defer { t.free() }
	mut sink := strings.new_builder(256)
	t.snapshot_encode(mut sink)!

	mut d := SnapshotDecoder.new(SnapChunkReader{ data: sink, max: 64 })!
	defer { d.free() }
	mut restored := d.decode()!
	defer { restored.free() }
	assert restored.title()! == 'snapshot title'
}

fn test_snapshot_decode_retains_continuation() {
	mut t := new_snapshot_terminal()!
	defer { t.free() }
	snapshot := t.snapshot_bytes()!

	mut d := SnapshotDecoder.from_bytes(snapshot)!
	defer { d.free() }
	d.set_max_continuation_bytes(4096)!
	d.set_retain_continuation(true)!
	assert d.retain_continuation()!

	mut restored := d.decode()!
	defer { restored.free() }
	assert restored.continuation_max_bytes()! == 4096

	// Exporting a continuation does not disable tracking. Disable it before
	// supplying post-snapshot input when it is no longer needed.
	restored.set_continuation_max_bytes(0)!
}

fn test_snapshot_incremental_decode() {
	mut t := Terminal.new(cols: 215, rows: 2)!
	defer { t.free() }
	t.set_continuation_max_bytes(1024)!
	t.set_scrollback_max_lines(5000)!
	for _ in 0 .. 1000 {
		t.vt_write_string('snapshot history line\r\n')
	}
	snapshot := t.snapshot_bytes()!

	mut d := SnapshotDecoder.from_bytes(snapshot)!
	defer { d.free() }
	mut restored := d.ready()!
	defer { restored.free() }

	history_rows := d.history_rows(.primary) or { panic('expected history rows') }
	assert history_rows > 0
	if _ := d.progress() {
		assert false, 'expected no progress before next'
	}
	d.set_max_continuation_bytes(1) or { assert libghostty.is_result(err, .invalid_value) }
	d.set_retain_continuation(true) or { assert libghostty.is_result(err, .invalid_value) }
	d.set_compress_history(true) or { assert libghostty.is_result(err, .invalid_value) }

	mut pages := 0
	mut restored_rows := uint(0)
	for d.next()! {
		p := d.progress() or { panic('expected progress') }
		assert p.screen in [.primary, .alternate]
		assert p.kind == .page
		restored_rows += p.rows
		if pages == 0 {
			assert d.progress_kind()? == p.kind
			if _ := d.progress_image_id() {
				assert false, 'expected no image id for page progress'
			}
			assert d.progress_screen()? == p.screen
			assert d.progress_rows()? == p.rows
			assert d.progress_remaining()? == p.remaining

			// Raw get_multi agrees with the typed getters.
			mut screen := i32(-1)
			mut rows := uint(0)
			mut remaining := u32(0)
			n := d.get_multi([SnapshotDecoderData.progress_screen, .progress_rows, .progress_remaining],
				[voidptr(&screen), &rows, &remaining])!
			assert n == 3
			assert screen == i32(p.screen) && rows == p.rows && remaining == p.remaining
		}
		pages++
	}
	assert pages > 0
	assert restored_rows > 0

	// Repeated next after FINISH stays complete.
	assert !d.next()!
	if _ := d.progress() {
		assert false, 'expected no progress after FINISH'
	}
	assert d.source_offset()! == uint(snapshot.len)
}

// test_snapshot_kitty_images checks that Kitty graphics images are restored
// at READY with their pixels pending, and that next then delivers the pixels
// with image progress.
fn test_snapshot_kitty_images() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.resize(80, 24, 8, 16)!
	// Transmit and display a 1x1 red RGBA image (q=2: no responses).
	t.vt_write_string('\x1b_Ga=T,f=32,s=1,v=1,i=1,q=2;/wAA/w==\x1b\\')
	snapshot := t.snapshot_bytes()!

	limit := u64(32 * 1024 * 1024)
	mut d := SnapshotDecoder.from_bytes(snapshot, kitty_image_storage_limit: limit)!
	defer { d.free() }
	assert d.kitty_image_storage_limit()! == limit

	mut restored := d.ready()!
	defer { restored.free() }

	// Setting the limit after decoding begins is a lifecycle error.
	d.set_kitty_image_storage_limit(limit) or { assert libghostty.is_result(err, .invalid_value) }

	assert d.kitty_image_count(.primary)? == 1
	pending := d.kitty_image_pending_bytes(.primary)?
	assert pending > 0

	// Metadata is available before the pixels arrive: info reports them
	// pending, while pixels has no value.
	pending_image := snap_first_image(restored)!
	info := pending_image.info()!
	assert info.pixels_pending
	assert info.pixels.len == 0
	assert info.width == 1 && info.height == 1
	assert u64(info.expected_len) == pending
	if _ := pending_image.pixels() {
		assert false, 'expected pending pixels'
	}

	mut image_records := 0
	mut received := u64(0)
	for d.next()! {
		p := d.progress() or { panic('expected progress') }
		if p.kind != .image {
			continue
		}
		image_records++
		assert p.screen == .primary
		assert p.image_id != 0 && p.image_frame == 1
		assert p.rows == 0 && p.remaining == 0
		received += u64(p.image_bytes)

		assert d.progress_image_id()? == p.image_id
		assert d.progress_image_frame()? == p.image_frame
		assert d.progress_image_bytes()? == p.image_bytes
		if _ := d.progress_rows() {
			assert false, 'expected no rows for image progress'
		}
		if _ := d.progress_remaining() {
			assert false, 'expected no remaining for image progress'
		}

		// The pixels are attached to the restored image.
		kg := restored.kitty_graphics()!
		img := kg.image(p.image_id) or { panic('expected restored image') }
		data := img.pixels() or { panic('expected pixels') }
		assert uint(data.len) == p.image_bytes
		done := img.info()!
		assert !done.pixels_pending
		assert done.pixels == data
	}
	assert image_records == 1
	assert received == pending
}

fn test_snapshot_decode_compresses_history() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.set_scrollback_max_lines(100000)!
	line := 'x'.repeat(79) + '\r\n'
	for _ in 0 .. 2000 {
		t.vt_write_string(line)
	}
	snapshot := t.snapshot_bytes()!

	mut d := SnapshotDecoder.from_bytes(snapshot)!
	defer { d.free() }
	assert !d.compress_history()!
	d.set_compress_history(true)!
	assert d.compress_history()!

	mut restored := d.decode()!
	defer { restored.free() }
	// The option remains readable after decoding finishes.
	assert d.compress_history()!
}

fn test_snapshot_reader_and_trailing_bytes() {
	mut t := new_snapshot_terminal()!
	defer { t.free() }
	snapshot := t.snapshot_bytes()!
	mut with_trailing := snapshot.clone()
	with_trailing << 'transport trailer'.bytes()

	mut d := SnapshotDecoder.new(SnapChunkReader{ data: with_trailing, max: 7 })!
	defer { d.free() }
	mut restored := d.decode()!
	defer { restored.free() }
	assert d.source_offset()! == uint(snapshot.len)
}

fn test_snapshot_reader_and_writer_errors() {
	mut d := SnapshotDecoder.new(SnapErrorReader{})!
	if mut restored := d.decode() {
		restored.free()
		assert false, 'expected reader error'
	} else {
		assert err.msg() == 'snapshot source failed'
	}
	d.free()
	d.free() // idempotent

	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut w := SnapFailingWriter{
		limit: 12
	}
	t.snapshot_encode(mut w) or {
		assert err.msg() == 'snapshot sink failed'
		assert w.written == 12
		return
	}
	assert false, 'expected writer error'
}

fn test_snapshot_validation_errors() {
	mut t := new_snapshot_terminal()!
	defer { t.free() }
	snapshot := t.snapshot_bytes()!

	mut truncated := SnapshotDecoder.from_bytes(snapshot[..snapshot.len - 1])!
	if mut r := truncated.decode() {
		r.free()
		assert false, 'expected truncated snapshot to fail'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	truncated.free()

	mut limited := SnapshotDecoder.from_bytes(snapshot, max_continuation_bytes: 0)!
	if mut r := limited.decode() {
		r.free()
		assert false, 'expected continuation limit to fail'
	} else {
		assert libghostty.is_result(err, .limit_exceeded)
	}
	limited.free()

	mut empty := SnapshotDecoder.from_bytes(snapshot)!
	defer { empty.free() }
	empty.get_multi([SnapshotDecoderData.source_offset], []) or {
		assert err.msg().contains('same length')
	}
	assert empty.get_multi([], [])! == 0

	// Raw get with the documented C output type.
	mut offset := uint(99)
	empty.get(.source_offset, &offset)!
	assert offset == 0

	// Unknown options are reported as unsupported.
	unknown := i32(1000)
	empty.set_option(unsafe { SnapshotDecoderOption(unknown) }, unsafe { nil }) or {
		assert libghostty.is_result(err, .unsupported)
	}
	// nil restores an option's default.
	empty.set_retain_continuation(true)!
	empty.set_option(.retain_continuation, unsafe { nil })!
	assert !empty.retain_continuation()!
}

// snap_first_image returns the image behind the terminal's first placement.
fn snap_first_image(t &Terminal) !KittyGraphicsImage {
	kg := t.kitty_graphics()!
	mut it := kg.placements()!
	defer { it.free() }
	assert it.next(), 'expected a placement'
	id := it.image_id()!
	return kg.image(id) or { return error('expected image ${id}') }
}

// test_snapshot_next_after_restored_terminal_freed checks that `next` fails
// instead of letting libghostty write history into a terminal the caller
// already freed (the decoder borrows the terminal returned by `ready`).
fn test_snapshot_next_after_restored_terminal_freed() {
	mut t := Terminal.new(cols: 80, rows: 2)!
	defer { t.free() }
	t.set_scrollback_max_lines(5000)!
	for _ in 0 .. 1000 {
		t.vt_write_string('snapshot history line\r\n')
	}
	snapshot := t.snapshot_bytes()!

	mut d := SnapshotDecoder.from_bytes(snapshot)!
	defer { d.free() }
	mut restored := d.ready()!
	restored.free()
	if _ := d.next() {
		assert false, 'expected next to fail after the restored terminal was freed'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
}
