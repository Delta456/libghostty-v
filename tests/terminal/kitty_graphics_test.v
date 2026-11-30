module main

import libghostty { ImageLayerMask, KittyGraphics, KittyGraphicsImage, KittyGraphicsImageData, KittyGraphicsPlacementData, KittyGraphicsPlacementIterator, Terminal }

// new_kitty_terminal creates a terminal with cell pixel dimensions set
// (required for image placement calculations) and a generous Kitty image
// storage limit.
fn new_kitty_terminal() !&Terminal {
	mut t := Terminal.new(cols: 80, rows: 24)!
	t.resize(80, 24, 8, 16)!
	t.set_kitty_image_storage_limit(u64(64 * 1024 * 1024))!
	return t
}

// send_kitty_image transmits and displays a 1x1 red RGBA image with ID 1.
// q=2 suppresses protocol responses, so no write_pty handler is needed.
fn send_kitty_image(mut t Terminal) {
	t.vt_write_string('\x1b_Ga=T,f=32,s=1,v=1,i=1,q=2;/wAA/w==\x1b\\')
}

// first_kitty_image returns the image behind the terminal's first placement.
fn first_kitty_image(t &Terminal) !KittyGraphicsImage {
	kg := t.kitty_graphics()!
	mut it := kg.placements()!
	defer { it.free() }
	assert it.next(), 'expected a placement'
	id := it.image_id()!
	return kg.image(id) or { return error('expected image ${id}') }
}

fn test_kitty_graphics_handle() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	kg := t.kitty_graphics()!
	assert !isnil(kg.raw())
	assert kg.generation()! == 0
}

fn test_kitty_graphics_placement_iterator_empty() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	kg := t.kitty_graphics()!
	mut it := KittyGraphicsPlacementIterator.new()!
	defer { it.free() }
	kg.placement_iterator(mut it)!
	assert !it.next()
	it.free()
	it.free() // idempotent
}

fn test_kitty_graphics_image_lookup_miss() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	kg := t.kitty_graphics()!
	if _ := kg.image(999) {
		assert false, 'expected no image 999'
	}
}

fn test_kitty_graphics_image_send_and_lookup() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	send_kitty_image(mut t)
	kg := t.kitty_graphics()!
	assert kg.generation()! != 0
	mut it := kg.placements()!
	defer { it.free() }
	assert it.next()
	image_id := it.image_id()!
	assert image_id == 1
	img := kg.image(image_id) or { panic('expected image') }
	assert img.id()! == image_id
	assert img.width()! == 1
	assert img.height()! == 1
	assert img.number()! == 0
	assert img.format()! == .rgba
	assert img.compression()! == .none
	assert img.generation()! != 0
	data := img.pixels() or { panic('expected pixels') }
	assert data == [u8(255), 0, 0, 255]
	assert !it.next()
}

fn test_kitty_graphics_placement_iteration() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	send_kitty_image(mut t)
	kg := t.kitty_graphics()!
	mut it := kg.placements()!
	defer { it.free() }
	assert it.next()
	it.placement_id()!
	assert !it.is_virtual()!
	it.z()!
	img := kg.image(it.image_id()!) or { panic('expected image') }
	pw, ph := it.pixel_size(img, t)!
	assert pw > 0 && ph > 0
	gc, gr := it.grid_size(img, t)!
	assert gc > 0 && gr > 0
	_, _, sw, sh := it.source_rect(img)!
	assert sw > 0 && sh > 0
	sel := it.rect(img, t) or { panic('expected rect') }
	assert sel.start.is_valid()
	assert sel.end.is_valid()
}

fn test_kitty_graphics_image_info() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	send_kitty_image(mut t)
	img := first_kitty_image(t)!
	info := img.info()!
	assert info.id == 1
	assert info.width == 1 && info.height == 1
	assert info.format == .rgba
	assert info.compression == .none
	assert info.expected_len == 4
	assert !info.pixels_pending
	assert info.pixels.len == 4
	assert info.generation == img.generation()!
	assert img.expected_len()! == info.expected_len

	// Raw get_multi.
	mut w := u32(0)
	mut h := u32(0)
	n := img.get_multi([KittyGraphicsImageData.width, .height], [voidptr(&w), &h])!
	assert n == 2 && w == 1 && h == 1
	img.get_multi([KittyGraphicsImageData.width], []) or {
		assert err.msg().contains('same length')
	}
	assert img.get_multi([], [])! == 0
}

fn test_kitty_graphics_placement_info() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	send_kitty_image(mut t)
	kg := t.kitty_graphics()!
	mut it := kg.placements()!
	defer { it.free() }
	assert it.next()
	info := it.info()!
	assert info.image_id == it.image_id()!
	assert info.placement_id == it.placement_id()!
	assert info.is_virtual == it.is_virtual()!
	assert info.z == it.z()!
	assert info.columns == it.columns()!
	assert info.rows == it.rows()!
	assert info.x_offset == it.x_offset()!
	assert info.y_offset == it.y_offset()!
	assert info.source_x == it.source_x()!
	assert info.source_y == it.source_y()!
	assert info.source_width == it.source_width()!
	assert info.source_height == it.source_height()!
	mut z := i32(-1)
	assert it.get_multi([KittyGraphicsPlacementData.z], [voidptr(&z)])! == 1
	assert z == info.z
}

fn test_kitty_graphics_placement_render_info() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	send_kitty_image(mut t)
	kg := t.kitty_graphics()!
	mut it := kg.placements()!
	defer { it.free() }
	assert it.next()
	img := kg.image(it.image_id()!) or { panic('expected image') }
	ri := it.render_info(img, t)!
	pw, ph := it.pixel_size(img, t)!
	assert ri.pixel_width == pw && ri.pixel_height == ph
	gc, gr := it.grid_size(img, t)!
	assert ri.grid_cols == gc && ri.grid_rows == gr
	sx, sy, sw, sh := it.source_rect(img)!
	assert ri.source_x == sx && ri.source_y == sy
	assert ri.source_width == sw && ri.source_height == sh
	assert ri.viewport_visible
	col, row := it.viewport_pos(img, t) or { panic('expected viewport position') }
	assert col >= 0 && row >= 0
	assert ri.viewport_col == col && ri.viewport_row == row
}

fn test_kitty_graphics_placement_layer_filter() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	send_kitty_image(mut t)
	kg := t.kitty_graphics()!
	mut it := KittyGraphicsPlacementIterator.new(
		layers: ImageLayerMask.above_text
	)!
	defer { it.free() }
	kg.placement_iterator(mut it)!
	// The default z=0 is above text.
	assert it.next()
}

// test_kitty_graphics_placement_iterator_layers checks the layer filter as a
// mask. The placement has z=0, which is ImageLayer.above_text.
fn test_kitty_graphics_placement_iterator_layers() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	send_kitty_image(mut t)
	kg := t.kitty_graphics()!
	mut it := KittyGraphicsPlacementIterator.new()!
	defer { it.free() }
	all := ImageLayerMask.below_background | .below_text | .above_text
	cases := [
		ImageLayerMask.empty(),
		all,
		all & ~ImageLayerMask.above_text,
		ImageLayerMask.above_text,
		ImageLayerMask.below_text,
		ImageLayerMask.below_background,
		ImageLayerMask.below_background | .below_text,
		ImageLayerMask.below_text | .above_text,
	]
	want := [true, true, false, true, false, false, false, true]
	for i, mask in cases {
		kg.placement_iterator(mut it)!
		it.set_layers(mask)!
		assert it.next() == want[i], 'mask ${mask}'
	}
	// A bit that matches no layer is rejected.
	bad_layers := u32(1) << 3
	it.set_layers(unsafe { ImageLayerMask(bad_layers) }) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid value'
}

fn test_kitty_graphics_animation_tick() {
	mut t := new_kitty_terminal()!
	defer { t.free() }
	mut kg := t.kitty_graphics()!

	// Empty storage has nothing to play.
	if _ := kg.animation_tick(0) {
		assert false, 'expected nothing playing'
	}

	// Place a red 1x1 RGBA image and add a blue second frame shown for 40ms.
	// The first frame gets 30ms, then looping playback starts. Mirrors the
	// upstream C API test.
	t.vt_write_string('\x1b_Ga=T,f=32,i=1,s=1,v=1,c=1,r=1;/wAA/w==\x1b\\' +
		'\x1b_Ga=f,f=32,i=1,s=1,v=1,z=40;AAD//w==\x1b\\' + '\x1b_Ga=a,i=1,r=1,z=30\x1b\\' +
		'\x1b_Ga=a,i=1,s=3\x1b\\')
	kg = t.kitty_graphics()!

	red := [u8(255), 0, 0, 255]
	blue := [u8(0), 0, 255, 255]

	g0, p0 := kitty_frame(kg)
	assert p0 == red
	// The first call starts the first frame's 30ms timer.
	assert kg.animation_tick(1000)? == 1030
	g, p := kitty_frame(kg)
	assert g == g0 && p == p0
	// An early call changes nothing and reports the same time.
	assert kg.animation_tick(1010)? == 1030
	assert kg.animation_tick(1029)? == 1030
	// On time, the blue frame shows with a new generation.
	assert kg.animation_tick(1030)? == 1070
	g1, p1 := kitty_frame(kg)
	assert p1 == blue && g1 > g0
	// It then loops back to the first frame.
	assert kg.animation_tick(1070)? == 1100
	g2, p2 := kitty_frame(kg)
	assert p2 == red && g2 > g1

	// After a stop command, nothing is playing and the image is untouched.
	t.vt_write_string('\x1b_Ga=a,i=1,s=1\x1b\\')
	kg = t.kitty_graphics()!
	if _ := kg.animation_tick(1100) {
		assert false, 'expected nothing playing after stop'
	}
	g3, p3 := kitty_frame(kg)
	assert g3 == g2 && p3 == p2
}

// kitty_frame looks image 1 up again (advancing invalidates image handles)
// and returns its generation and first pixel.
fn kitty_frame(kg KittyGraphics) (u64, []u8) {
	img := kg.image(1) or { panic('expected image 1') }
	gen := img.generation() or { panic(err) }
	px := img.pixels() or { panic('expected pixels') }
	return gen, px[..4].clone()
}
