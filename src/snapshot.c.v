module libghostty

import io

// Terminal snapshots (`snapshot.h`).
//
// Encode the complete state of a terminal into a binary snapshot and restore
// it later, either in one call (`SnapshotDecoder.decode`) or incrementally
// (`SnapshotDecoder.ready` followed by `SnapshotDecoder.next`).
//
// If the input can stop partway through an escape sequence, enable
// continuation tracking on the source terminal
// (`TerminalOption.continuation_max_bytes`) before writing to it.
//
// The snapshot byte format is versioned separately from the library and is
// not covered by libghostty's ABI stability promise.

fn C.ghostty_snapshot_encode(terminal &C.GhosttyTerminalImpl, writer C.GhosttyWriter) i32
fn C.ghostty_snapshot_encode_buf(terminal &C.GhosttyTerminalImpl, buf &u8, buf_len uint, out_written &uint) i32
fn C.ghostty_snapshot_encode_alloc(terminal &C.GhosttyTerminalImpl, allocator &C.GhosttyAllocator, out_ptr &&u8, out_len &uint) i32
fn C.ghostty_snapshot_decoder_new(allocator &C.GhosttyAllocator, decoder &&C.GhosttySnapshotDecoderImpl, reader C.GhosttyReader) i32
fn C.ghostty_snapshot_decoder_new_buf(allocator &C.GhosttyAllocator, decoder &&C.GhosttySnapshotDecoderImpl, ptr &u8, len uint) i32
fn C.ghostty_snapshot_decoder_free(decoder &C.GhosttySnapshotDecoderImpl)
fn C.ghostty_snapshot_decoder_set(decoder &C.GhosttySnapshotDecoderImpl, option i32, value voidptr) i32
fn C.ghostty_snapshot_decoder_ready(decoder &C.GhosttySnapshotDecoderImpl, terminal &&C.GhosttyTerminalImpl) i32
fn C.ghostty_snapshot_decoder_next(decoder &C.GhosttySnapshotDecoderImpl) i32
fn C.ghostty_snapshot_decoder_decode(decoder &C.GhosttySnapshotDecoderImpl, terminal &&C.GhosttyTerminalImpl) i32
fn C.ghostty_snapshot_decoder_get(decoder &C.GhosttySnapshotDecoderImpl, data i32, out voidptr) i32
fn C.ghostty_snapshot_decoder_get_multi(decoder &C.GhosttySnapshotDecoderImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32

// SnapshotDecoderOption mirrors `GhosttySnapshotDecoderOption`. Options may
// only be changed before decoding starts.
pub enum SnapshotDecoderOption as i32 {
	// invalid is not a real option.
	invalid = 0
	// max_continuation_bytes is the largest non-ground VT continuation the
	// decoder will accept (`size_t`). When continuation retention is
	// enabled, this is also the tracking limit on the returned terminal.
	max_continuation_bytes = 1
	// retain_continuation controls whether the returned terminal retains the
	// decoded continuation (`bool`).
	retain_continuation = 2
	// compress_history controls whether the decoder compresses scrollback as
	// it restores it (`bool`).
	compress_history = 3
	// kitty_image_storage_limit is the maximum number of bytes of Kitty
	// graphics images kept for each restored screen (`uint64_t`).
	kitty_image_storage_limit = 4
}

// SnapshotDecoderProgressKind mirrors `GhosttySnapshotDecoderProgressKind`:
// the kind of record the most recent successful `SnapshotDecoder.next`
// decoded.
pub enum SnapshotDecoderProgressKind as i32 {
	// page is a page of scrollback history, along with the Kitty graphics
	// placements on that page. `rows` and `remaining` describe it.
	page = 0
	// image is the pixel data of one Kitty graphics image or animation
	// frame. `image_id`, `image_frame` and `image_bytes` describe it.
	image = 1
}

// SnapshotDecoderData mirrors `GhosttySnapshotDecoderData`, the fields
// readable with `SnapshotDecoder.get` / `get_multi`. The comment on each
// value gives the C output type.
pub enum SnapshotDecoderData as i32 {
	// invalid is an invalid or sentinel query.
	invalid = 0
	// max_continuation_bytes is the decoder's current continuation input
	// limit (`size_t`).
	max_continuation_bytes = 1
	// source_offset is the number of source bytes consumed so far (`size_t`).
	source_offset = 2
	// history_rows_primary is the complete logical primary screen history
	// extent (`uint64_t`).
	history_rows_primary = 3
	// history_rows_alternate is the complete logical alternate screen
	// history extent (`uint64_t`).
	history_rows_alternate = 4
	// progress_screen is the screen the most recently decoded history page
	// or image belongs to (`GhosttyTerminalScreen`).
	progress_screen = 5
	// progress_rows is the number of rows prepended by the most recently
	// decoded history page (`size_t`). Page progress only.
	progress_rows = 6
	// progress_remaining is the number of page records remaining in the
	// current screen's history sequence (`uint32_t`). Page progress only.
	progress_remaining = 7
	// retain_continuation reports whether continuation tracking is retained
	// on returned terminals (`bool`).
	retain_continuation = 8
	// compress_history reports whether the decoder compresses scrollback as
	// it restores it (`bool`).
	compress_history = 9
	// kitty_image_storage_limit is the Kitty graphics storage limit applied
	// to each restored screen (`uint64_t`).
	kitty_image_storage_limit = 10
	// progress_kind is the kind of record the most recent successful `next`
	// decoded (`GhosttySnapshotDecoderProgressKind`).
	progress_kind = 11
	// progress_image_id is the ID of the image whose pixels the most recent
	// `next` decoded (`uint32_t`). Image progress only.
	progress_image_id = 12
	// progress_image_frame is the frame number of those pixels (`uint32_t`).
	// Frame 1 is the image itself, 2 and up are animation frames.
	progress_image_frame = 13
	// progress_image_bytes is the number of pixel bytes the most recent
	// `next` attached to its image (`size_t`). Zero means they were dropped.
	progress_image_bytes = 14
	// kitty_images_primary is the number of Kitty graphics images restored
	// on the primary screen at READY (`uint32_t`).
	kitty_images_primary = 15
	// kitty_images_alternate is the number of Kitty graphics images restored
	// on the alternate screen at READY (`uint32_t`).
	kitty_images_alternate = 16
	// kitty_pending_bytes_primary is the number of Kitty pixel bytes still to
	// come for the primary screen at READY (`uint64_t`).
	kitty_pending_bytes_primary = 17
	// kitty_pending_bytes_alternate is the number of Kitty pixel bytes still
	// to come for the alternate screen at READY (`uint64_t`).
	kitty_pending_bytes_alternate = 18
}

// SnapshotDecoderProgress describes the record that the most recent
// successful call to `SnapshotDecoder.next` decoded. `kind` says which
// fields apply; fields that don't apply are zero.
pub struct SnapshotDecoderProgress {
pub:
	// kind is the kind of record: a history page or image pixel data.
	kind SnapshotDecoderProgressKind
	// screen is the screen that the record belongs to.
	screen Screen
	// rows is the number of rows added to the top of the scrollback. Zero
	// means the page could not be applied. Set for `.page`.
	rows uint
	// remaining is the number of history pages still to come for this
	// screen. Set for `.page`.
	remaining u32
	// image_id is the ID of the Kitty graphics image the pixel data belongs
	// to. Set for `.image`.
	image_id u32
	// image_frame is the frame number of the pixel data. Frame 1 is the
	// image itself, frames 2 and up are animation frames. Set for `.image`.
	image_frame u32
	// image_bytes is the number of pixel bytes added to the image. Zero
	// means the data was discarded. Set for `.image`.
	image_bytes uint
}

// SnapshotDecoderConfig configures `SnapshotDecoder.new` and
// `SnapshotDecoder.from_bytes`. Unset fields keep libghostty's defaults.
@[params]
pub struct SnapshotDecoderConfig {
pub:
	// max_continuation_bytes: see `SnapshotDecoder.set_max_continuation_bytes`.
	max_continuation_bytes ?uint
	// retain_continuation: see `SnapshotDecoder.set_retain_continuation`.
	retain_continuation ?bool
	// compress_history: see `SnapshotDecoder.set_compress_history`.
	compress_history ?bool
	// kitty_image_storage_limit: see
	// `SnapshotDecoder.set_kitty_image_storage_limit`.
	kitty_image_storage_limit ?u64
	// allocator is used for the decoder and for decoded terminals
	// (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// SnapshotDecoder incrementally decodes and validates one terminal snapshot.
// It is stateful, not thread-safe, and must be freed with `free()`.
//
// A terminal returned by `ready` must remain alive until the decoder reaches
// FINISH (`next` returns false) or is freed. Freeing the decoder does not free
// any returned terminal; that remains the caller's job.
@[heap; noinit]
pub struct SnapshotDecoder {
mut:
	ptr       &C.GhosttySnapshotDecoderImpl = unsafe { nil }
	allocator &C.GhosttyAllocator           = unsafe { nil }
	// reader keeps the io.Reader adapter alive: libghostty stores the
	// GhosttyReader (and its userdata pointer) until FINISH or free.
	reader &ReaderCtx = unsafe { nil }
	// source keeps the byte source alive: libghostty borrows it.
	source []u8
	// term is the terminal returned by `ready`, which libghostty borrows
	// until FINISH; `next` refuses to run once the caller has freed it.
	term &Terminal = unsafe { nil }
}

// SnapshotDecoder.new creates a snapshot decoder that pulls bytes from `r`.
// Reads are synchronous and happen only during `ready`, `next` or `decode`.
// The reader must not call methods on this decoder.
pub fn SnapshotDecoder.new(r io.Reader, cfg SnapshotDecoderConfig) !&SnapshotDecoder {
	ctx, gr := new_reader_ctx(r)
	mut d := &SnapshotDecoder{
		allocator: cfg.allocator
		reader:    ctx
	}
	check(C.ghostty_snapshot_decoder_new(cfg.allocator, &d.ptr, gr))!
	d.apply_config(cfg) or {
		d.free()
		return err
	}
	return d
}

// SnapshotDecoder.from_bytes creates a snapshot decoder over a private copy
// of `data`, so the caller may modify `data` right away. Bytes following the
// snapshot are not consumed; see `source_offset`.
pub fn SnapshotDecoder.from_bytes(data []u8, cfg SnapshotDecoderConfig) !&SnapshotDecoder {
	mut d := &SnapshotDecoder{
		allocator: cfg.allocator
		source:    data.clone()
	}
	ptr := if d.source.len == 0 { &u8(unsafe { nil }) } else { &u8(d.source.data) }
	check(C.ghostty_snapshot_decoder_new_buf(cfg.allocator, &d.ptr, ptr, uint(d.source.len)))!
	d.apply_config(cfg) or {
		d.free()
		return err
	}
	return d
}

// free releases the decoder and its reader / source. It does not free a
// terminal returned by `ready` or `decode`. Safe to call more than once.
pub fn (mut d SnapshotDecoder) free() {
	if !isnil(d.ptr) {
		C.ghostty_snapshot_decoder_free(d.ptr)
		d.ptr = unsafe { nil }
	}
	d.reader = unsafe { nil }
	d.source = []u8{}
	d.term = unsafe { nil }
}

// raw returns the underlying `GhosttySnapshotDecoder` handle.
pub fn (d &SnapshotDecoder) raw() &C.GhosttySnapshotDecoderImpl {
	return d.ptr
}

// set_option sets a raw decoder option. `value` must point to the C type
// documented on `opt`, or be nil to restore the option's default. Prefer the
// typed setters.
pub fn (mut d SnapshotDecoder) set_option(opt SnapshotDecoderOption, value voidptr) ! {
	check(C.ghostty_snapshot_decoder_set(d.ptr, i32(opt), value))!
}

// set_max_continuation_bytes sets the largest non-ground VT continuation the
// decoder will accept. When retention is enabled, this also becomes the
// continuation tracking limit on the returned terminal. Zero accepts only
// snapshots whose parser and UTF-8 decoder are at ground and leaves tracking
// disabled. Only allowed before decoding starts.
pub fn (mut d SnapshotDecoder) set_max_continuation_bytes(limit uint) ! {
	d.set_option(.max_continuation_bytes, &limit)!
}

// set_retain_continuation controls whether the returned terminal retains the
// exact continuation decoded from the snapshot (default false). Retention
// needs a nonzero maximum continuation size to enable tracking on the
// returned terminal. Only allowed before decoding starts.
pub fn (mut d SnapshotDecoder) set_retain_continuation(retain bool) ! {
	d.set_option(.retain_continuation, &retain)!
}

// set_compress_history controls whether the decoder compresses scrollback as
// it restores it (default false). Only allowed before decoding starts.
//
// Without it, a restored terminal keeps all of its scrollback uncompressed,
// even if the source terminal had compressed it. With it, each history page
// is compressed right after it is restored, so at most one uncompressed page
// is held at a time; a page that is on screen when restored stays
// uncompressed. It only affects in-memory storage and works with any
// snapshot. On platforms without scrollback compression it has no effect.
pub fn (mut d SnapshotDecoder) set_compress_history(compress bool) ! {
	d.set_option(.compress_history, &compress)!
}

// set_kitty_image_storage_limit sets the maximum number of bytes of Kitty
// graphics images kept for each restored screen. The default is the limit a
// new terminal uses; zero disables Kitty graphics on the restored terminal.
// Snapshots do not record the source terminal's limit. Images are restored
// oldest first and an image that does not fit evicts older ones. Only allowed
// before decoding starts.
pub fn (mut d SnapshotDecoder) set_kitty_image_storage_limit(limit u64) ! {
	d.set_option(.kitty_image_storage_limit, &limit)!
}

// ready decodes and validates the renderable snapshot prefix and returns a
// caller-owned terminal that is usable right away. Older history and Kitty
// graphics pixel data are then restored one record at a time with `next`.
//
// Images are restored without their pixels: they can be placed and queried
// immediately, but `KittyGraphicsImage.pixels` has no value until `next`
// delivers them (`KittyGraphics.generation` changes when they arrive).
//
// The returned terminal must outlive the decode (until `next` returns false
// or the decoder is freed). It may only be called once, before decoding.
pub fn (mut d SnapshotDecoder) ready() !&Terminal {
	mut ptr := &C.GhosttyTerminalImpl(unsafe { nil })
	r := C.ghostty_snapshot_decoder_ready(d.ptr, &ptr)
	d.decode_check(r)!
	t := &Terminal{
		ptr:       ptr
		allocator: d.allocator
	}
	d.term = t
	return t
}

// next decodes and validates one record: a page of history, or the pixel
// data of one Kitty graphics image or animation frame (pixels can arrive at
// any point, even between pages). It returns true after decoding a record
// (inspect it with `progress`), and false once the whole snapshot has been
// decoded, also on every later call.
//
// The terminal may be rendered, resized and fed live input between calls. A
// record that can no longer be applied is still read and validated, and its
// progress reports zero rows or zero bytes. A decoding error poisons the
// decoder; only `free` may be called afterwards. Fails with `.invalid_value`
// if the terminal returned by `ready` has already been freed.
//
// `next` changes that terminal, so it fails when called from one of its
// callbacks or writers, and while it runs the terminal counts as busy: a
// reader (`SnapshotDecoder.new`) that writes to, resets, resizes or frees it
// panics, as from a callback.
pub fn (mut d SnapshotDecoder) next() !bool {
	mut t := d.term
	if !isnil(t) {
		if isnil(t.ptr) {
			return GhosttyError{
				result: .invalid_value
			}
		}
		t.check_idle(@METHOD)!
		t.enter(@METHOD)
	}
	r := C.ghostty_snapshot_decoder_next(d.ptr)
	if !isnil(t) {
		t.leave()
	}
	if r == i32(Result.success) {
		return true
	}
	if r == i32(Result.no_value) {
		// FINISH: libghostty no longer borrows the terminal.
		d.term = unsafe { nil }
		return false
	}
	d.decode_check(r)!
	return false
}

// decode decodes and validates one complete snapshot in a single call and
// returns a caller-owned terminal. Bytes following the snapshot are left
// unread; locate them with `source_offset`. It may only be called before
// decoding starts.
//
// The returned terminal has no effect callbacks. Modes are restored, so a
// snapshot taken during synchronized output yields a terminal already in a
// render hold.
pub fn (mut d SnapshotDecoder) decode() !&Terminal {
	mut ptr := &C.GhosttyTerminalImpl(unsafe { nil })
	r := C.ghostty_snapshot_decoder_decode(d.ptr, &ptr)
	d.decode_check(r)!
	return &Terminal{
		ptr:       ptr
		allocator: d.allocator
	}
}

// get reads a raw decoder data field into `out`, which must point to the C
// type documented on `data`. Prefer the typed getters.
pub fn (d &SnapshotDecoder) get(data SnapshotDecoderData, out voidptr) ! {
	check(C.ghostty_snapshot_decoder_get(d.ptr, i32(data), out))!
}

// get_multi reads several raw decoder data fields in one call. `values[i]`
// must point to the C type documented on `keys[i]`. Returns the number of
// values written; on failure, values before the failing key may already have
// been written.
pub fn (d &SnapshotDecoder) get_multi(keys []SnapshotDecoderData, values []voidptr) !int {
	if !multi_args(keys.len, values.len)! {
		return 0
	}
	mut written := uint(0)
	check(C.ghostty_snapshot_decoder_get_multi(d.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), &written))!
	return int(written)
}

// max_continuation_bytes returns the decoder's current continuation input
// limit. With retention enabled it is also the tracking limit applied to the
// returned terminal.
pub fn (d &SnapshotDecoder) max_continuation_bytes() !uint {
	mut v := uint(0)
	d.get(.max_continuation_bytes, &v)!
	return v
}

// retain_continuation reports whether decoded continuation tracking will be
// retained on terminals returned by `ready` or `decode`.
pub fn (d &SnapshotDecoder) retain_continuation() !bool {
	mut v := false
	d.get(.retain_continuation, &v)!
	return v
}

// compress_history reports whether the decoder compresses scrollback as it
// restores it. See `set_compress_history`.
pub fn (d &SnapshotDecoder) compress_history() !bool {
	mut v := false
	d.get(.compress_history, &v)!
	return v
}

// kitty_image_storage_limit returns the Kitty graphics storage limit the
// decoder applies to each restored screen.
pub fn (d &SnapshotDecoder) kitty_image_storage_limit() !u64 {
	mut v := u64(0)
	d.get(.kitty_image_storage_limit, &v)!
	return v
}

// source_offset returns the number of snapshot source bytes consumed so
// far. After FINISH it identifies the first byte after the snapshot. It is
// unavailable after a decoding error.
pub fn (d &SnapshotDecoder) source_offset() !uint {
	mut v := uint(0)
	d.get(.source_offset, &v)!
	return v
}

// history_rows returns the snapshot's advisory complete logical history
// extent for `screen`. It becomes available after `ready`; none for the
// alternate screen when the snapshot has none.
pub fn (d &SnapshotDecoder) history_rows(screen Screen) ?u64 {
	key := screen_key(screen, .history_rows_primary, .history_rows_alternate)?
	mut v := u64(0)
	if !d.has(key, &v, @METHOD) {
		return none
	}
	return v
}

// kitty_image_count returns the number of Kitty graphics images that `ready`
// restored on `screen`; their pixels arrive later through `next`. Zero in a
// library built without Kitty graphics; none for the alternate screen when
// the snapshot has none, or before `ready`.
pub fn (d &SnapshotDecoder) kitty_image_count(screen Screen) ?u32 {
	key := screen_key(screen, .kitty_images_primary, .kitty_images_alternate)?
	mut v := u32(0)
	if !d.has(key, &v, @METHOD) {
		return none
	}
	return v
}

// kitty_image_pending_bytes returns the number of Kitty graphics pixel bytes
// that were still to come for `screen` when `ready` returned. Sum
// `SnapshotDecoderProgress.image_bytes` after each `next` to show progress;
// dropped pixels count as zero, so the sum can end up below this value.
pub fn (d &SnapshotDecoder) kitty_image_pending_bytes(screen Screen) ?u64 {
	key := screen_key(screen, .kitty_pending_bytes_primary, .kitty_pending_bytes_alternate)?
	mut v := u64(0)
	if !d.has(key, &v, @METHOD) {
		return none
	}
	return v
}

// progress_kind returns the kind of record the most recent successful `next`
// decoded, or none if there is none.
pub fn (d &SnapshotDecoder) progress_kind() ?SnapshotDecoderProgressKind {
	mut v := i32(0)
	if !d.has(.progress_kind, &v, @METHOD) {
		return none
	}
	return unsafe { SnapshotDecoderProgressKind(v) }
}

// progress_screen returns the screen that the most recently decoded history
// page or image belongs to, or none if there is none.
pub fn (d &SnapshotDecoder) progress_screen() ?Screen {
	mut v := i32(0)
	if !d.has(.progress_screen, &v, @METHOD) {
		return none
	}
	return unsafe { Screen(v) }
}

// progress_rows returns the number of rows prepended by the most recently
// decoded history page (zero: it could not be applied). None unless the last
// record was a page.
pub fn (d &SnapshotDecoder) progress_rows() ?uint {
	mut v := uint(0)
	if !d.has(.progress_rows, &v, @METHOD) {
		return none
	}
	return v
}

// progress_remaining returns the number of page records remaining in the
// same screen's history sequence. None unless the last record was a page.
pub fn (d &SnapshotDecoder) progress_remaining() ?u32 {
	mut v := u32(0)
	if !d.has(.progress_remaining, &v, @METHOD) {
		return none
	}
	return v
}

// progress_image_id returns the ID of the Kitty graphics image whose pixels
// the most recent `next` decoded. None unless the last record was an image.
pub fn (d &SnapshotDecoder) progress_image_id() ?u32 {
	mut v := u32(0)
	if !d.has(.progress_image_id, &v, @METHOD) {
		return none
	}
	return v
}

// progress_image_frame returns the frame number of the pixels the most
// recent `next` decoded (1 = the image itself, 2+ = animation frames). None
// unless the last record was an image.
pub fn (d &SnapshotDecoder) progress_image_frame() ?u32 {
	mut v := u32(0)
	if !d.has(.progress_image_frame, &v, @METHOD) {
		return none
	}
	return v
}

// progress_image_bytes returns the number of pixel bytes the most recent
// `next` attached to its image. Zero means they were read and validated but
// discarded (the image was deleted or replaced by live input, did not fit
// the storage limit, or its screen is gone). None unless the last record was
// an image.
pub fn (d &SnapshotDecoder) progress_image_bytes() ?uint {
	mut v := uint(0)
	if !d.has(.progress_image_bytes, &v, @METHOD) {
		return none
	}
	return v
}

// progress returns every progress value for the record the most recent
// successful `next` decoded, or none before the first record / after FINISH.
// Prefer it to the individual `progress_*` getters.
pub fn (d &SnapshotDecoder) progress() ?SnapshotDecoderProgress {
	kind := d.progress_kind()?
	screen := d.progress_screen()?
	// Match on the raw value: a kind added by a newer libghostty must not
	// fall through an exhaustive enum match (which yields garbage).
	return match i32(kind) {
		i32(SnapshotDecoderProgressKind.page) {
			SnapshotDecoderProgress{
				kind:      kind
				screen:    screen
				rows:      d.progress_rows()?
				remaining: d.progress_remaining()?
			}
		}
		i32(SnapshotDecoderProgressKind.image) {
			SnapshotDecoderProgress{
				kind:        kind
				screen:      screen
				image_id:    d.progress_image_id()?
				image_frame: d.progress_image_frame()?
				image_bytes: d.progress_image_bytes()?
			}
		}
		else {
			SnapshotDecoderProgress{
				kind:   kind
				screen: screen
			}
		}
	}
}

// decode_check surfaces the io.Reader's own error in preference to
// libghostty's IO_ERROR.
fn (d &SnapshotDecoder) decode_check(r i32) ! {
	if r == 0 {
		return
	}
	if !isnil(d.reader) && d.reader.err !is none {
		return d.reader.err
	}
	check(r)!
}

fn (mut d SnapshotDecoder) apply_config(cfg SnapshotDecoderConfig) ! {
	if v := cfg.max_continuation_bytes {
		d.set_max_continuation_bytes(v)!
	}
	if v := cfg.retain_continuation {
		d.set_retain_continuation(v)!
	}
	if v := cfg.compress_history {
		d.set_compress_history(v)!
	}
	if v := cfg.kitty_image_storage_limit {
		d.set_kitty_image_storage_limit(v)!
	}
}

// has reads decoder data `data` into `out`: false when it has no value
// (see `present`; `context` names the public getter for the panic message).
fn (d &SnapshotDecoder) has(data SnapshotDecoderData, out voidptr, context string) bool {
	d.get(data, out) or {
		expect_no_value(err, context)
		return false
	}
	return true
}

// snapshot_encode streams a complete snapshot of the terminal into `w`.
// The writer is called synchronously and must not call methods on `t`.
// On error, `w` may hold a partial snapshot.
//
// A terminal whose VT parser or UTF-8 decoder is unfinished can only be
// encoded if continuation tracking was enabled before the input that
// produced that state; otherwise this fails with `.invalid_value`.
pub fn (t &Terminal) snapshot_encode(mut w io.Writer) ! {
	ptr := t.ptr
	t.while_reading(@METHOD, fn [mut w, ptr] () ! {
		with_writer(mut w, fn [ptr] (gw C.GhosttyWriter) i32 {
			return C.ghostty_snapshot_encode(ptr, gw)
		})!
	})!
}

// snapshot_bytes encodes a complete snapshot of the terminal and returns a
// V-owned copy. Callers taking repeated snapshots can use `snapshot_into`
// with a reusable buffer instead.
pub fn (t &Terminal) snapshot_bytes() ![]u8 {
	mut out := &u8(unsafe { nil })
	mut len := uint(0)
	check(C.ghostty_snapshot_encode_alloc(t.ptr, t.allocator, &out, &len))!
	return take_alloc(t.allocator, out, len)
}

// snapshot_into encodes a complete snapshot into `buf` and returns the number
// of bytes written. Fails with `.out_of_space` if `buf` is too small (the
// buffer may then hold a partial prefix); use `snapshot_size` to size it.
pub fn (t &Terminal) snapshot_into(mut buf []u8) !int {
	mut written := uint(0)
	ptr := if buf.len == 0 { &u8(unsafe { nil }) } else { &u8(buf.data) }
	check(C.ghostty_snapshot_encode_buf(t.ptr, ptr, uint(buf.len), &written))!
	return int(written)
}

// snapshot_size returns the number of bytes a snapshot of the terminal's
// current state needs.
pub fn (t &Terminal) snapshot_size() !int {
	mut written := uint(0)
	r := C.ghostty_snapshot_encode_buf(t.ptr, unsafe { nil }, 0, &written)
	check_allow(r, .out_of_space)!
	return int(written)
}

// screen_key picks the `primary` or `alternate` data key for `screen`.
// `screen` may come from C (`progress_screen`), so the raw value is
// matched: an unknown screen has no key.
fn screen_key(screen Screen, primary SnapshotDecoderData, alternate SnapshotDecoderData) ?SnapshotDecoderData {
	return match i32(screen) {
		i32(Screen.primary) { primary }
		i32(Screen.alternate) { alternate }
		else { none }
	}
}
