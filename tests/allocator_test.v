module main

import libghostty { Formatter, ImageIterator, KeyEncoder, KeyEvent, KittyGraphicsPlacementIterator, MouseEncoder, MouseEvent, OSCParser, RenderState, RowCells, RowIterator, SGRParser, Search, SelectionGesture, SelectionGestureEvent, SnapshotDecoder, Terminal }

fn C.aligned_alloc(alignment uint, size uint) voidptr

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

		// Nothing above may depend on the V GC keeping the allocator alive by
		// accident: collect, then use everything.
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
