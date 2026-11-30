module main

import libghostty { ImageInfo, ImageIterator, ImageProtocol, KittyPlacementKind, RenderState, Terminal }

struct ImgFixture {
mut:
	t  &Terminal
	rs &RenderState
	it &ImageIterator
}

fn (mut f ImgFixture) free() {
	f.it.free()
	f.rs.free()
	f.t.free()
}

// images updates the render state and returns every image in the refilled
// iterator.
fn (mut f ImgFixture) images() []ImageInfo {
	f.rs.update(f.t) or { panic(err) }
	f.rs.image_iterator(mut f.it) or { panic(err) }
	mut out := []ImageInfo{}
	for f.it.next() {
		out << f.it.info() or { panic(err) }
	}
	return out
}

// img_kitty_terminal returns a 10x5 terminal with 10x10 pixel cells and Kitty
// graphics enabled (a storage limit plus a write_pty handler for responses).
fn img_kitty_terminal() &Terminal {
	mut t := Terminal.new(cols: 10, rows: 5) or { panic(err) }
	t.resize(10, 5, 10, 10) or { panic(err) }
	t.set_kitty_image_storage_limit(u64(64 * 1024 * 1024)) or { panic(err) }
	t.on_write_pty(fn (mut _ Terminal, _ []u8) {})
	return t
}

// img_generation reads a Kitty image's generation straight from storage.
fn img_generation(t &Terminal, id u32) u64 {
	kg := t.kitty_graphics() or { panic(err) }
	img := kg.image(id) or { panic('image ${id} not found') }
	return img.generation() or { panic(err) }
}

fn img_fixture() ImgFixture {
	return ImgFixture{
		t:  img_kitty_terminal()
		rs: RenderState.new() or { panic(err) }
		it: ImageIterator.new() or { panic(err) }
	}
}

// virtual_fixture writes a Kitty virtual placement and two placeholder cells
// for it, then updates the render state and fills the image iterator. It
// mirrors the upstream C API test.
fn virtual_fixture() ImgFixture {
	mut f := img_fixture()
	// Transmit a 1x2 RGB image with a 2x1 virtual placement (U=1), then write
	// two placeholder cells (U+10EEEE) for it at row 1, column 3. The
	// foreground color encodes the image ID and the underline color the
	// placement ID.
	f.t.vt_write_string('\x1b_Ga=T,t=d,f=24,i=1,p=1,s=1,v=2,U=1,c=2,r=1,q=2;////////\x1b\\')
	f.t.vt_write_string('\x1b[2;4H\x1b[38;5;1;58;5;1m\U0010EEEE\U0010EEEE')
	f.rs.update(f.t) or { panic(err) }
	f.rs.image_iterator(mut f.it) or { panic(err) }
	return f
}

fn test_render_state_image_iterator_empty() {
	mut it := ImageIterator.new()!
	// A new iterator is empty until it is filled from a render state.
	assert !it.next()
	it.image_id() or { assert libghostty.is_result(err, .invalid_value) }
	// `?T` getters such as kitty_kind() panic here: an unpositioned
	// iterator is a bug in the caller, not "no value".
	it.free()
	it.free() // idempotent
}

fn test_render_state_image_iterator_example() {
	// Draw the images in a render state, in drawing order.
	mut f := virtual_fixture()
	defer { f.free() }
	mut draws := []ImageInfo{}
	for f.it.next() {
		info := f.it.info()!
		if info.protocol != .kitty {
			continue
		}
		draws << info
	}
	draws.sort_with_compare(fn (a &ImageInfo, b &ImageInfo) int {
		if a.layer != b.layer {
			return int(a.layer) - int(b.layer)
		}
		return int(a.z) - int(b.z)
	})
	assert draws.len == 1
	info := draws[0]
	x := info.viewport_col * 10 + i32(info.cell_offset_x)
	y := info.viewport_row * 10 + i32(info.cell_offset_y)
	assert '${info.image_id} (${x}, ${y}) ${info.pixel_width}x${info.pixel_height}' == '1 (38, 10) 5x10'
}

fn test_render_state_image_iterator_kitty_virtual() {
	mut f := virtual_fixture()
	defer { f.free() }
	assert f.it.next()
	info := f.it.info()!
	assert info.protocol == .kitty
	assert info.layer == .below_text
	assert info.kitty_kind == .virtual
	assert info.image_id == 1 && info.kitty_placement_id == 1
	assert info.viewport_col == 3 && info.viewport_row == 1
	assert info.grid_cols == 2 && info.grid_rows == 1
	assert info.source_height == 2
	assert info.z == -1
	// The 1x2 pixel image is scaled to fit 2x1 cells of 10x10 pixels: 5 pixels
	// wide, centered in the 20 pixel width.
	assert info.pixel_width == 5 && info.cell_offset_x == 8

	// The generation matches the image in the terminal's storage.
	assert info.image_generation == img_generation(f.t, 1)

	// The typed getters agree with info.
	assert f.it.protocol()! == info.protocol
	assert f.it.image_id()! == info.image_id
	assert f.it.image_generation()! == info.image_generation
	assert f.it.layer()! == info.layer
	assert f.it.z()! == info.z
	c, r := f.it.viewport_pos()!
	assert c == info.viewport_col && r == info.viewport_row
	gc, gr := f.it.grid_size()!
	assert gc == info.grid_cols && gr == info.grid_rows
	ox, oy := f.it.cell_offset()!
	assert ox == info.cell_offset_x && oy == info.cell_offset_y
	pw, ph := f.it.pixel_size()!
	assert pw == info.pixel_width && ph == info.pixel_height
	sx, sy, sw, sh := f.it.source_rect()!
	assert sx == info.source_x && sy == info.source_y && sw == info.source_width
		&& sh == info.source_height
	assert f.it.kitty_placement_id() or { 0 } == info.kitty_placement_id
	assert f.it.kitty_kind() or { KittyPlacementKind.fixed } == info.kitty_kind

	assert !f.it.next()
	f.it.info() or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid_value'
}

fn test_render_state_image_iterator_info_into() {
	mut f := virtual_fixture()
	defer { f.free() }
	// Before next, there is no current image and dst is left unchanged.
	mut dst := ImageInfo{
		image_id: 42
	}
	f.it.info_into(mut dst) or { assert libghostty.is_result(err, .invalid_value) }
	assert dst.image_id == 42

	assert f.it.next()
	// info_into overwrites every field with the same values info returns.
	f.it.info_into(mut dst)!
	assert dst == f.it.info()!
}

fn test_render_state_image_iterator_get_multi() {
	mut f := virtual_fixture()
	defer { f.free() }
	assert f.it.next()
	mut protocol := i32(-1)
	mut image_id := u32(0)
	mut col := i32(0)
	mut row := i32(0)
	f.it.get_multi([.protocol, .image_id, .viewport_col, .viewport_row], [
		voidptr(&protocol),
		&image_id,
		&col,
		&row,
	])!
	assert unsafe { ImageProtocol(protocol) } == .kitty
	assert image_id == 1 && col == 3 && row == 1
	// Mismatched lengths are rejected before calling into C.
	if _ := f.it.get_multi([.z], []) {
		assert false, 'expected an error for mismatched lengths'
	}
}

fn test_render_state_image_iterator_refill() {
	mut f := virtual_fixture()
	defer { f.free() }
	// Erase the placeholder cells. After the next update and refill, the
	// iterator has nothing to draw.
	f.t.vt_write_string('\x1b[2J')
	assert f.images().len == 0
}

fn test_render_state_image_iterator_kitty_fixed() {
	mut f := img_fixture()
	defer { f.free() }
	// Place a 1x1 RGB image as placement 5, two columns by one row, at row 2,
	// column 3. C=1 keeps the cursor where it is.
	f.t.vt_write_string('\x1b[3;4H\x1b_Ga=T,t=d,f=24,i=2,p=5,s=1,v=1,c=2,r=1,C=1,q=2;////\x1b\\')
	infos := f.images()
	assert infos.len == 1
	info := infos[0]
	assert info.kitty_kind == .fixed
	assert info.image_id == 2 && info.kitty_placement_id == 5
	assert info.viewport_col == 3 && info.viewport_row == 2
	assert info.grid_cols == 2 && info.grid_rows == 1
	// A z-index of 0 draws in front of the text.
	assert info.z == 0 && info.layer == .above_text
	// (The Go test also compares against the storage placement iterator's
	// render info; that is covered in tests/terminal/kitty_graphics_test.v.)
}

fn test_render_state_image_iterator_kitty_relative_to_fixed() {
	mut f := img_fixture()
	defer { f.free() }
	// A fixed parent at row 1, column 2, and a child placed 3 columns right of
	// and 2 rows below it.
	f.t.vt_write_string('\x1b[2;3H\x1b_Ga=T,t=d,f=24,i=1,p=1,s=1,v=1,c=1,r=1,C=1,q=2;////\x1b\\')
	f.t.vt_write_string('\x1b_Ga=T,t=d,f=24,i=2,p=1,s=1,v=1,c=1,r=1,P=1,Q=1,H=3,V=2,C=1,q=2;////\x1b\\')
	infos := f.images()
	assert infos.len == 2
	children := infos.filter(it.image_id == 2)
	assert children.len == 1
	child := children[0]
	assert child.kitty_kind == .relative
	assert child.viewport_col == 5 && child.viewport_row == 3
}

fn test_render_state_image_iterator_kitty_fixed_partly_visible() {
	mut f := img_fixture()
	defer { f.free() }
	// Place an image 4 rows tall at the top row, then scroll the screen up by
	// 2 rows. The image is listed at full size with its top 2 rows above the
	// viewport.
	f.t.vt_write_string('\x1b[1;1H\x1b_Ga=T,t=d,f=24,i=1,s=1,v=1,c=1,r=4,C=1,q=2;////\x1b\\')
	f.t.vt_write_string('\x1b[5;1H\n\n')
	infos := f.images()
	assert infos.len == 1
	assert infos[0].viewport_row == -2 && infos[0].grid_rows == 4

	// Once it scrolls fully out of the viewport, it is no longer listed.
	f.t.vt_write_string('\n\n')
	assert f.images().len == 0
}

fn test_render_state_image_placements_generation() {
	mut f := img_fixture()
	defer { f.free() }
	generation := fn [mut f] () u64 {
		f.rs.update(f.t) or { panic(err) }
		return f.rs.image_placements_generation() or { panic(err) }
	}

	// Adding an image changes the generation.
	empty := generation()
	f.t.vt_write_string('\x1b[2;1H\x1b_Ga=T,t=d,f=24,i=1,s=1,v=1,c=1,r=1,C=1,q=2;////\x1b\\')
	placed := generation()
	assert placed != empty

	// Writing text on another row and updating again doesn't.
	f.t.vt_write_string('\x1b[4;1Hhello')
	assert generation() == placed

	// Scrolling moves the image, which does.
	f.t.vt_write_string('\x1b[5;1H\n')
	assert generation() != placed

	// The generation agrees with get_multi.
	mut gen := u64(0)
	f.rs.get_multi([.image_placements_generation], [voidptr(&gen)])!
	assert gen == f.rs.image_placements_generation()!
}

fn test_render_state_image_placements_generation_reuse() {
	// Read the image list only on frames where it changed.
	mut f := img_fixture()
	defer { f.free() }
	mut log := []string{}
	mut queue := []ImageInfo{}
	mut last_gen := u64(0)
	mut have := false
	for step in ['empty screen', 'image placed', 'text written', 'screen scrolled'] {
		match step {
			'image placed' {
				f.t.vt_write_string('\x1b[2;1H\x1b_Ga=T,t=d,f=24,i=1,s=1,v=1,c=1,r=1,C=1,q=2;////\x1b\\')
			}
			'text written' {
				f.t.vt_write_string('\x1b[4;1Hhello')
			}
			'screen scrolled' {
				f.t.vt_write_string('\x1b[5;1H\n')
			}
			else {}
		}
		f.rs.update(f.t)!
		gen := f.rs.image_placements_generation()!
		if have && gen == last_gen {
			log << '${step}: reuse ${queue.len} images'
			continue
		}
		f.rs.image_iterator(mut f.it)!
		queue.clear()
		for f.it.next() {
			queue << ImageInfo{}
			f.it.info_into(mut queue[queue.len - 1])!
		}
		last_gen, have = gen, true
		log << '${step}: read ${queue.len} images'
	}
	assert log == ['empty screen: read 0 images', 'image placed: read 1 images',
		'text written: reuse 1 images', 'screen scrolled: read 1 images']
}

fn test_render_state_image_placements_generation_disabled() {
	mut t := Terminal.new(cols: 10, rows: 5)!
	defer { t.free() }
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!
	// Without Kitty graphics, the generation is always 0.
	assert rs.image_placements_generation()! == 0
}
