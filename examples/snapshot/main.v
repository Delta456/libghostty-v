// snapshot: save a terminal's state and restore it three ways: in one call,
// with history compression, and incrementally from an io.Reader. A V port
// of ghostty's example/c-vt-snapshot.
//
// ```sh
// make run-snapshot
// ```
module main

import io
import libghostty { SnapshotDecoder, Terminal }

// ShortReader deliberately returns short reads to demonstrate that the
// decoder retries until it has what it needs.
struct ShortReader {
	data []u8
mut:
	offset int
}

fn (mut r ShortReader) read(mut buf []u8) !int {
	if r.offset >= r.data.len {
		return io.Eof{}
	}
	mut n := r.data.len - r.offset
	if n > buf.len {
		n = buf.len
	}
	if n > 64 {
		n = 64
	}
	copy(mut buf[..n], r.data[r.offset..r.offset + n])
	r.offset += n
	return n
}

fn main() {
	mut source := saved_terminal()!
	defer { source.free() }
	snapshot := source.snapshot_bytes()!
	println('1. A terminal that printed 1000 lines is saved: ${snapshot.len} bytes')
	println('   (it also ends in the middle of an escape sequence, which is saved too)')

	all_at_once(snapshot)!
	compressed(snapshot)!
	step_by_step(snapshot)!
}

// saved_terminal makes the terminal to save: 1000 lines of history on a wide,
// shallow screen, so the history spans several pages.
fn saved_terminal() !&Terminal {
	mut t := Terminal.new(
		cols:                   215
		rows:                   2
		// Saving a sequence that stopped partway needs continuation tracking,
		// turned on before the output arrives.
		continuation_max_bytes: 1024
		max_scrollback_bytes:   max_u64
	)!
	for _ in 0 .. 1000 {
		t.vt_write_string('snapshot history line\r\n')
	}
	t.vt_write_string('\x1b[31') // the start of "red", unfinished
	return t
}

// all_at_once restores the whole snapshot in one call.
fn all_at_once(snapshot []u8) ! {
	println('\n2. Restore it all at once')
	mut d := SnapshotDecoder.from_bytes(snapshot)!
	defer { d.free() }
	mut t := d.decode()!
	defer { t.free() }
	history := t.scrollback_rows()!
	println('   restored terminal: ${t.cols()!}x${t.rows()!}, ${history} lines of history')
}

// compressed restores it with each history page compressed as soon as it
// arrives, so the history is never all in memory uncompressed.
fn compressed(snapshot []u8) ! {
	println('\n3. Restore it with the history compressed')
	mut d := SnapshotDecoder.from_bytes(snapshot, compress_history: true)!
	defer { d.free() }
	mut t := d.decode()!
	defer { t.free() }
	pages := t.memory_usage()!.primary.compressed_pages
	println('   ${t.scrollback_rows()!} lines of history, ${pages} pages of it compressed')
}

// step_by_step restores it the way a client on a slow connection would: a
// screen to draw first, then the history page by page. ShortReader hands
// over the bytes 64 at a time.
fn step_by_step(snapshot []u8) ! {
	println('\n4. Restore it step by step, from a stream')
	mut d := SnapshotDecoder.new(ShortReader{ data: snapshot })!
	defer { d.free() }
	mut t := d.ready()!
	defer { t.free() }
	total := d.history_rows(.primary) or { 0 }
	first := t.scrollback_rows()!
	println('   ready to draw: the screen and the newest ${first} of ${total} history lines')
	for d.next()! {
		// Each step restores one page of history, or the pixels of one Kitty
		// image (this terminal has none).
		step := d.progress() or { panic('no progress after next()') }
		if step.kind == .image {
			println('   restored the pixels of image ${step.image_id}')
			continue
		}
		println('   then a page of ${step.rows} older lines (pages left: ${step.remaining})')
	}
	println('   done: ${t.scrollback_rows()!} lines of history')
}
