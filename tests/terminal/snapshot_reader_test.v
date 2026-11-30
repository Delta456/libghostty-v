module main

import libghostty { SnapshotDecoder }

// SnapshotStallingReader returns 0 bytes forever without io.Eof.
struct SnapshotStallingReader {
mut:
	calls int
}

fn (mut r SnapshotStallingReader) read(mut _ []u8) !int {
	r.calls++
	return 0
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
