module main

import libghostty { ColorRGB, Dirty, GhosttyError, ImageIterator, RenderState, RowCells, RowIterator, Terminal }

@[heap]
struct RsTestAllocCounter {
mut:
	allocs int
	frees  int
}

// UpdateErrors collects the errors a callback saw, through a reference.
struct UpdateErrors {
mut:
	msgs []string
}

fn test_render_state_new_free() {
	mut rs := RenderState.new()!
	rs.free()
	rs.free() // idempotent
}

fn test_render_state_update() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!
	assert rs.col_count()! == 80
	assert rs.row_count()! == 24
}

fn test_render_state_dirty() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut rs := RenderState.new()!
	defer { rs.free() }

	// First update should be dirty (full).
	rs.update(t)!
	assert rs.dirty()! == .full

	// Clear dirty and verify.
	rs.set_dirty(.clean)!
	assert rs.dirty()! == .clean
}

fn test_render_state_clean() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!
	rs.clean()!
	assert rs.dirty()! == .clean

	mut ri := RowIterator.new()!
	defer { ri.free() }
	rs.row_iterator(mut ri)!
	if y := ri.next_dirty() {
		assert false, 'expected no dirty rows after clean, got row ${y}'
	}
}

fn test_render_state_colors() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	// Set known default colors with OSC 10 (foreground) and OSC 11 (background).
	t.vt_write_string('\x1b]10;rgb:ff/00/00\x1b\\\x1b]11;rgb:00/00/ff\x1b\\')
	red := ColorRGB{255, 0, 0}
	blue := ColorRGB{0, 0, 255}

	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!

	assert rs.color_foreground()! == red
	assert rs.color_background()! == blue

	// Bulk colors API.
	colors := rs.colors()!
	assert colors.foreground == red
	assert colors.background == blue
	assert !colors.cursor_has_value
	assert rs.color_cursor() == none
	assert rs.color_palette()! == colors.palette
	assert colors.palette[1] == libghostty.default_palette()[1]

	// An explicit cursor color (OSC 12).
	t.vt_write_string('\x1b]12;rgb:00/ff/00\x1b\\')
	rs.update(t)!
	assert rs.color_cursor() or { panic('expected a cursor color') } == ColorRGB{0, 255, 0}
	assert rs.colors()!.cursor_has_value
}

fn test_render_state_cursor() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!

	assert rs.cursor_visible()!
	assert rs.cursor_viewport_has_value()!
	x := rs.cursor_viewport_x() or { panic('no cursor x') }
	y := rs.cursor_viewport_y() or { panic('no cursor y') }
	assert x == 0 && y == 0
	assert rs.cursor_viewport_wide_tail() or { true } == false
	_ := rs.cursor_blinking()!
	assert !rs.cursor_password_input()!

	cursor := rs.cursor()!
	assert cursor.viewport_has_value
	assert cursor.viewport_x == x && cursor.viewport_y == y
	assert cursor.visible
	assert cursor.visual_style == rs.cursor_visual_style()!

	// Move the cursor and hide it (DECTCEM).
	t.vt_write_string('ab\x1b[?25l')
	rs.update(t)!
	c2 := rs.cursor()!
	assert c2.viewport_x == 2
	assert !c2.visible
}

fn test_render_state_two_phase_update() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string('two phase')
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.begin_update(t)!
	rs.end_update()!
	assert rs.col_count()! == 80
}

fn test_render_state_get_multi() {
	mut t := Terminal.new(cols: 40, rows: 10)!
	defer { t.free() }
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!

	mut cols := u16(0)
	mut rows := u16(0)
	mut dirty := i32(0)
	rs.get_multi([.cols, .rows, .dirty], [voidptr(&cols), &rows, &dirty])!
	assert cols == 40
	assert rows == 10
	assert unsafe { Dirty(dirty) } == .full

	// Empty input is a no-op; mismatched lengths are rejected.
	rs.get_multi([], [])!
	if _ := rs.get_multi([.cols], []) {
		assert false, 'expected an error for mismatched lengths'
	}
	// Invalid keys report the libghostty error.
	rs.get_multi([.invalid], [voidptr(&cols)]) or {
		assert err is GhosttyError
		return
	}
	assert false, 'expected an error for the invalid key'
}

fn rs_test_alloc_cb(ctx voidptr, len uint, _ u8, _ u64) voidptr {
	mut c := unsafe { &RsTestAllocCounter(ctx) }
	c.allocs++
	return unsafe { C.malloc(len) }
}

fn rs_test_resize_cb(_ voidptr, _ voidptr, memory_len uint, _ u8, new_len uint, _ u64) bool {
	return new_len <= memory_len
}

fn rs_test_remap_cb(_ voidptr, _ voidptr, _ uint, _ u8, _ uint, _ u64) voidptr {
	return unsafe { nil }
}

fn rs_test_free_cb(ctx voidptr, memory voidptr, _ uint, _ u8, _ u64) {
	mut c := unsafe { &RsTestAllocCounter(ctx) }
	c.frees++
	unsafe { C.free(memory) }
}

// rs_test_gc_allocator builds a custom allocator on the V GC heap. The caller
// does not keep the returned pointer, so only the wrapper object can keep it
// alive.
@[noinline]
fn rs_test_gc_allocator(counter &RsTestAllocCounter) &C.GhosttyAllocator {
	return &C.GhosttyAllocator{
		ctx:    voidptr(counter)
		vtable: &C.GhosttyAllocatorVtable{
			alloc:  voidptr(rs_test_alloc_cb)
			resize: voidptr(rs_test_resize_cb)
			remap:  voidptr(rs_test_remap_cb)
			free:   voidptr(rs_test_free_cb)
		}
	}
}

// libghostty stores the allocator pointer without copying it, and V's GC does
// not scan libghostty memory, so each wrapper must keep its allocator alive.
fn test_render_state_custom_allocator_retained() {
	mut counter := &RsTestAllocCounter{}
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	t.vt_write_string('hello')
	mut rs := RenderState.new(allocator: rs_test_gc_allocator(counter))!
	mut ri := RowIterator.new(allocator: rs_test_gc_allocator(counter))!
	mut rc := RowCells.new(allocator: rs_test_gc_allocator(counter))!
	mut im := ImageIterator.new(allocator: rs_test_gc_allocator(counter))!
	// Only the wrappers reference the allocators now; collect, then use them.
	gc_collect()
	gc_collect()
	rs.update(t)!
	rs.row_iterator(mut ri)!
	assert ri.next()
	assert ri.text(mut rc)! == 'hello'
	rs.image_iterator(mut im)!
	im.free()
	rc.free()
	ri.free()
	rs.free()
	assert counter.allocs > 0
	assert counter.frees > 0
}

fn test_update_from_a_callback_fails() {
	mut rs := RenderState.new()!
	defer { rs.free() }
	mut log := &UpdateErrors{}
	mut t := Terminal.new(
		cols:    10
		rows:    2
		on_bell: fn [mut rs, mut log] (mut t Terminal) {
			rs.update(t) or { log.msgs << err.msg() }
			rs.begin_update(t) or { log.msgs << err.msg() }
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x07')
	assert log.msgs.len == 2
	assert log.msgs.all(it.contains('called from a callback')), log.msgs.str()
	rs.update(t)!
}
