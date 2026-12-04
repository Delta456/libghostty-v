module main

import io
import libghostty { Formatter, ImageIterator, KeyEncoder, KeyEvent, KittyGraphicsPlacementIterator, MouseEncoder, MouseEvent, OSCParser, RenderState, RowCells, RowIterator, SGRParser, Search, SearchScrollPolicy, SelectionGesture, SelectionGestureEvent, SnapshotDecoder, Terminal }

fn C.aligned_alloc(alignment uint, size uint) voidptr

fn C.calloc(n uint, size uint) voidptr

fn C.GC_register_finalizer_ignore_self(obj voidptr, f voidptr, cd voidptr, old_f &voidptr, old_cd &voidptr)

fn C.GC_invoke_finalizers() int

// BytesReader reads a byte array, for `SnapshotDecoder.new`.
struct BytesReader {
	data []u8
mut:
	pos int
}

// read implements `io.Reader`.
fn (mut r BytesReader) read(mut buf []u8) !int {
	if r.pos >= r.data.len {
		return io.Eof{}
	}
	n := copy(mut buf, r.data[r.pos..])
	r.pos += n
	return n
}

// WatchedHandles holds one handle of every kind, each with its own watched
// allocator (`watched_allocator`).
@[heap]
struct WatchedHandles {
mut:
	t    &Terminal
	f    &Formatter
	rs   &RenderState
	ri   &RowIterator
	rc   &RowCells
	ii   &ImageIterator
	ke   &KeyEvent
	kenc &KeyEncoder
	me   &MouseEvent
	menc &MouseEncoder
	s    &Search
	sgr  &SGRParser
	osc  &OSCParser
	g    &SelectionGesture
	ge   &SelectionGestureEvent
	kp   &KittyGraphicsPlacementIterator
	d    &SnapshotDecoder
	dn   &SnapshotDecoder
}

// WatchedHandles.new creates the handles. Not inlined: the allocator pointers
// it passes around stay in its own stack frame, which `clear_stack` then
// overwrites, so only the handles reference them afterwards.
@[noinline]
fn WatchedHandles.new(reclaimed &int) !&WatchedHandles {
	mut t := Terminal.new(cols: 20, rows: 4, allocator: watched_allocator(reclaimed))!
	t.vt_write_string('hello')
	snap := t.snapshot_bytes()!
	return &WatchedHandles{
		t:    t
		f:    Formatter.new(t, allocator: watched_allocator(reclaimed))!
		rs:   RenderState.new(allocator: watched_allocator(reclaimed))!
		ri:   RowIterator.new(allocator: watched_allocator(reclaimed))!
		rc:   RowCells.new(allocator: watched_allocator(reclaimed))!
		ii:   ImageIterator.new(allocator: watched_allocator(reclaimed))!
		ke:   KeyEvent.new(allocator: watched_allocator(reclaimed), action: .press, key: .key_a)!
		kenc: KeyEncoder.new(allocator: watched_allocator(reclaimed))!
		me:   MouseEvent.new(allocator: watched_allocator(reclaimed))!
		menc: MouseEncoder.new(allocator: watched_allocator(reclaimed))!
		s:    Search.new(t, allocator: watched_allocator(reclaimed))!
		sgr:  SGRParser.new(allocator: watched_allocator(reclaimed))!
		osc:  OSCParser.new(allocator: watched_allocator(reclaimed))!
		g:    SelectionGesture.new(allocator: watched_allocator(reclaimed))!
		ge:   SelectionGestureEvent.new(.press, allocator: watched_allocator(reclaimed))!
		kp:   KittyGraphicsPlacementIterator.new(allocator: watched_allocator(reclaimed))!
		d:    SnapshotDecoder.from_bytes(snap, allocator: watched_allocator(reclaimed))!
		dn:   SnapshotDecoder.new(BytesReader{ data: snap },
			allocator: watched_allocator(reclaimed)
		)!
	}
}

// free frees every handle, the terminal last.
fn (mut h WatchedHandles) free() {
	h.dn.free()
	h.d.free()
	h.kp.free()
	h.ge.free()
	h.g.free()
	h.osc.free()
	h.sgr.free()
	h.s.free()
	h.menc.free()
	h.me.free()
	h.kenc.free()
	h.ke.free()
	h.ii.free()
	h.rc.free()
	h.ri.free()
	h.rs.free()
	h.f.free()
	h.t.free()
}

// A counting custom allocator backed by libc. It checks that every object
// type accepts a custom allocator, keeps using it across a GC cycle, and
// frees everything through it.

@[heap]
struct CountingAlloc {
mut:
	allocs  int
	frees   int
	live    int
	vtable  C.GhosttyAllocatorVtable
	ghostty C.GhosttyAllocator
}

// CountingAlloc.new returns the allocator; the caller passes `&a.ghostty`.
// Built in a separate, non-inlined function so that after it returns only the
// object created from it holds a reference to the allocator.
@[noinline]
fn CountingAlloc.new() &CountingAlloc {
	mut a := &CountingAlloc{}
	a.vtable = C.GhosttyAllocatorVtable{
		alloc:  voidptr(counting_alloc_fn)
		resize: voidptr(counting_resize_fn)
		remap:  voidptr(counting_remap_fn)
		free:   voidptr(counting_free_fn)
	}
	a.ghostty = C.GhosttyAllocator{
		ctx:    voidptr(a)
		vtable: &a.vtable
	}
	return a
}

fn counting_alloc_fn(ctx voidptr, len uint, alignment u8, _ u64) voidptr {
	mut a := unsafe { &CountingAlloc(ctx) }
	al := if alignment < 8 { uint(8) } else { uint(alignment) }
	size := (uint(len) + al - 1) / al * al
	p := C.aligned_alloc(al, size)
	if !isnil(p) {
		a.allocs++
		a.live++
	}
	return p
}

fn counting_resize_fn(_ voidptr, _ voidptr, _ uint, _ u8, _ uint, _ u64) bool {
	return false // never resize in place; libghostty falls back to alloc+copy
}

fn counting_remap_fn(_ voidptr, _ voidptr, _ uint, _ u8, _ uint, _ u64) voidptr {
	return unsafe { nil } // ask libghostty to alloc+copy+free itself
}

fn counting_free_fn(ctx voidptr, memory voidptr, _ uint, _ u8, _ u64) {
	mut a := unsafe { &CountingAlloc(ctx) }
	a.frees++
	a.live--
	unsafe { C.free(memory) }
}

fn test_custom_allocator_used_by_every_constructor() {
	mut a := CountingAlloc.new()
	alloc := &a.ghostty
	{
		mut t := Terminal.new(cols: 20, rows: 4, allocator: alloc)!
		t.vt_write_string('hello \x1b[1mworld\x1b[0m\r\n')
		mut f := Formatter.new(t, allocator: alloc)!
		mut rs := RenderState.new(allocator: alloc)!
		mut ri := RowIterator.new(allocator: alloc)!
		mut rc := RowCells.new(allocator: alloc)!
		mut ii := ImageIterator.new(allocator: alloc)!
		mut ke := KeyEvent.new(allocator: alloc, action: .press, key: .key_a, utf8: 'a')!
		mut kenc := KeyEncoder.new(allocator: alloc)!
		mut me := MouseEvent.new(allocator: alloc)!
		mut menc := MouseEncoder.new(allocator: alloc)!
		mut s := Search.new(t, allocator: alloc)!
		mut sgr := SGRParser.new(allocator: alloc)!
		mut osc := OSCParser.new(allocator: alloc)!
		mut g := SelectionGesture.new(allocator: alloc)!
		mut ge := SelectionGestureEvent.new(.press, allocator: alloc)!
		mut kp := KittyGraphicsPlacementIterator.new(allocator: alloc)!
		snap := t.snapshot_bytes()!
		mut d := SnapshotDecoder.from_bytes(snap, allocator: alloc)!
		mut restored := d.decode()!

		// The test's own `a` keeps this allocator alive, so this only checks
		// that everything keeps working across a collection; retention is
		// tested by test_every_handle_keeps_its_allocator_alive.
		gc_collect()
		assert a.allocs > 0

		assert f.format_string()!.contains('hello world')
		rs.update(t)!
		rs.row_iterator(mut ri)!
		assert ri.next()
		assert ri.text(mut rc)!.starts_with('hello world')
		rs.image_iterator(mut ii)!
		assert kenc.encode(ke)!.bytestr() == 'a'
		_ := menc.encode(me) or { []u8{} }
		s.set_needle_string('world')!
		s.run()!
		assert s.match_count()! == 1
		sgr.set_params([u16(1)], [])!
		_ := sgr.next() or { panic('expected an SGR attribute') }
		osc.feed_string('0;title')
		assert osc.end(0x07).window_title() or { '' } == 'title'
		mut rf := Formatter.new(restored, allocator: alloc)!
		assert rf.format_string()!.contains('hello world')

		rf.free()
		restored.free()
		d.free()
		kp.free()
		ge.free()
		g.free()
		osc.free()
		sgr.free()
		s.free()
		menc.free()
		me.free()
		kenc.free()
		ke.free()
		ii.free()
		rc.free()
		ri.free()
		rs.free()
		f.free()
		t.free()
	}
	assert a.live == 0, 'leaked ${a.live} allocations (allocs=${a.allocs}, frees=${a.frees})'
	assert a.allocs == a.frees
}

fn test_alloc_and_free_bytes() {
	// A buffer from libghostty's default allocator can be written and freed.
	unsafe {
		buf := libghostty.alloc(64)
		assert !isnil(buf)
		vmemset(buf, `x`, 64)
		assert buf[63] == `x`
		libghostty.free_bytes(buf, 64)
	}
}

fn test_every_handle_keeps_its_allocator_alive() {
	// libghostty keeps the allocator pointer without copying it and V's GC
	// doesn't scan libghostty's memory, so each handle must reference its
	// allocator. Each one here is referenced by its handle only, and a
	// finalizer counts the allocators the GC reclaims.
	// The counters are never freed: the allocators' finalizers stay
	// registered and may run in any later collection, after this test.
	reclaimed := unsafe { &int(C.calloc(1, sizeof(int))) }
	// The control: an allocator nothing references is reclaimed. If it isn't,
	// the GC keeps everything and the check below would prove nothing.
	control := unsafe { &int(C.calloc(1, sizeof(int))) }
	drop_watched_allocator(control)
	mut h := WatchedHandles.new(reclaimed)!
	clear_stack()
	for _ in 0 .. 3 {
		gc_collect()
		C.GC_invoke_finalizers()
	}
	assert unsafe { *control } == 1, 'the GC reclaimed no unreferenced allocator; this test cannot see anything'
	assert unsafe { *reclaimed } == 0, '${unsafe { *reclaimed }} allocator(s) reclaimed while their handle was alive'
	h.free()
}

// watched_allocator returns a new counting allocator that bumps `*reclaimed`
// when the GC reclaims it. Not inlined, so that only its caller's handle
// references it.
@[noinline]
fn watched_allocator(reclaimed &int) &C.GhosttyAllocator {
	mut a := CountingAlloc.new()
	// It points at itself (ctx, vtable): plain GC_register_finalizer would
	// never finalize it.
	C.GC_register_finalizer_ignore_self(voidptr(a), voidptr(count_reclaimed), voidptr(reclaimed), unsafe { nil },
		unsafe { nil })
	return &a.ghostty
}

// drop_watched_allocator makes a watched allocator and drops it.
@[noinline]
fn drop_watched_allocator(reclaimed &int) {
	_ := watched_allocator(reclaimed)
}

// count_reclaimed is the GC finalizer of a watched allocator.
fn count_reclaimed(_ voidptr, reclaimed voidptr) {
	unsafe {
		*(&int(reclaimed)) += 1
	}
}

// clear_stack overwrites the stack below the caller, where stale pointers
// from the calls above would keep the dropped allocator alive for the
// conservative GC.
@[noinline]
fn clear_stack() {
	mut buf := [4096]u64{}
	for i in 0 .. buf.len {
		buf[i] = u64(i)
	}
	if buf[7] == 99 {
		println('unreachable')
	}
}

fn test_failed_search_new_frees_the_search() {
	// When an option of the config is refused, the search libghostty already
	// made is freed, not leaked.
	mut a := CountingAlloc.new()
	mut t := Terminal.new(cols: 10, rows: 2)!
	defer { t.free() }
	unknown := i32(99) // a value libghostty doesn't know
	if _ := Search.new(t,
		scroll_policy: unsafe { SearchScrollPolicy(unknown) }
		allocator:     &a.ghostty
	) {
		assert false, 'an unknown scroll policy was accepted'
	}
	assert a.allocs > 0
	assert a.live == 0, 'leaked ${a.live} allocations'
}

fn test_rows_reuses_its_iterators() {
	// rows() makes its row and cell iterators once and reuses them, rather
	// than leaving a new pair per call for the collector to find.
	mut a := CountingAlloc.new()
	mut t := Terminal.new(cols: 10, rows: 2)!
	defer { t.free() }
	mut rs := RenderState.new(allocator: &a.ghostty)!
	defer { rs.free() }
	rs.update(t)!
	rs.rows()!
	before := a.allocs
	for _ in 0 .. 5 {
		rs.rows()!
	}
	assert a.allocs == before, '${a.allocs - before} allocations in 5 more rows() calls'
}
