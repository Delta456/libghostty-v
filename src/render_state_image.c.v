module libghostty

// Render-state image iterator (`render.h`, images section).

fn C.ghostty_render_state_image_iterator_new(allocator &C.GhosttyAllocator, out_iterator &&C.GhosttyRenderStateImageIteratorImpl) i32
fn C.ghostty_render_state_image_iterator_free(iterator &C.GhosttyRenderStateImageIteratorImpl)
fn C.ghostty_render_state_image_iterator_next(iterator &C.GhosttyRenderStateImageIteratorImpl) bool
fn C.ghostty_render_state_image_get(iterator &C.GhosttyRenderStateImageIteratorImpl, data i32, out voidptr) i32
fn C.ghostty_render_state_image_get_multi(iterator &C.GhosttyRenderStateImageIteratorImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32

// ImageProtocol identifies the graphics protocol a program used to send an
// image (`GhosttyImageProtocol`). It tells a renderer where to read the
// image's pixels.
//
// Later versions may add more protocols. A renderer should skip images with
// a protocol it doesn't support.
pub enum ImageProtocol as i32 {
	// kitty is the Kitty graphics protocol. Read the image's pixels from the
	// terminal's Kitty graphics storage.
	kitty = 0
}

// KittyPlacementKind describes how a Kitty graphics image in a
// render state got its position (`GhosttyRenderStateKittyPlacementKind`).
// A renderer can draw every kind the same way; the kind is mostly useful
// for debugging.
pub enum KittyPlacementKind as i32 {
	// virtual is one row of a virtual placement: a run of neighboring
	// Unicode placeholder cells in a single row. It is always one row tall.
	virtual = 0
	// relative is a placement positioned relative to another placement (its
	// parent) so that the two move together. With a fixed parent it is
	// listed whenever any part of it is in the captured rows; with a virtual
	// parent it is left out when none of the parent's cells are captured.
	relative = 1
	// fixed is a placement at a cell on the screen. It scrolls with the text
	// around it. The program chooses its z-index, so it can be in any layer.
	fixed = 2
}

// ImageData identifies one value of an image in a render state
// (`GhosttyRenderStateImageData`). Most callers should use
// `ImageIterator.info` or the typed getters; these keys are for
// `get_multi`. Each comment ends with the C output type. Pixel values are
// based on the cell size set with `Terminal.resize`.
//
// Keys with a protocol in their name only apply to images from that
// protocol; reading one for another image returns GHOSTTY_NO_VALUE.
pub enum ImageData as i32 {
	// invalid is not a valid key.
	invalid = 0
	// protocol is the protocol the image came from (`ImageProtocol`, i32).
	protocol = 1
	// image_id is the ID of the image (u32).
	image_id = 2
	// image_generation is the generation of the image's pixels (u64).
	image_generation = 3
	// layer is the layer to draw the image in (`ImageLayer`, i32).
	layer = 4
	// z is the z-index of the image within its layer (i32).
	z = 5
	// viewport_col is the column of the image's top-left cell (i32).
	viewport_col = 6
	// viewport_row is the row of the image's top-left cell (i32).
	viewport_row = 7
	// grid_cols is the number of columns the image covers (u32).
	grid_cols = 8
	// grid_rows is the number of rows the image covers (u32).
	grid_rows = 9
	// cell_offset_x is the distance in pixels from the left edge of the
	// top-left cell to the image (u32).
	cell_offset_x = 10
	// cell_offset_y is the distance in pixels from the top edge of the
	// top-left cell to the image (u32).
	cell_offset_y = 11
	// pixel_width is the width to draw the image at, in pixels (u32).
	pixel_width = 12
	// pixel_height is the height to draw the image at, in pixels (u32).
	pixel_height = 13
	// source_x is the left edge of the part of the image to draw, in image pixels (u32).
	source_x = 14
	// source_y is the top edge of the part of the image to draw, in image pixels (u32).
	source_y = 15
	// source_width is the width of the part of the image to draw, in image pixels (u32).
	source_width = 16
	// source_height is the height of the part of the image to draw, in image pixels (u32).
	source_height = 17
	// kitty_placement_id is the Kitty placement ID, or 0 if there isn't one
	// (u32). Kitty images only.
	kitty_placement_id = 18
	// kitty_kind is how the Kitty image got its position
	// (`KittyPlacementKind`, i32). Kitty images only.
	kitty_kind = 19
}

// ImageInfo holds everything needed to draw one image from a
// render state. Read it with `ImageIterator.info`.
//
// It describes a single rectangle. Copy the source rectangle (source_x,
// source_y, source_width, source_height) out of the image and scale it to
// pixel_width by pixel_height. Place its top-left corner at this position,
// in pixels from the top-left corner of the viewport:
//
// ```v
// x := info.viewport_col * cell_width + i32(info.cell_offset_x)
// y := info.viewport_row * cell_height + i32(info.cell_offset_y)
// ```
//
// where cell_width and cell_height are the cell size passed to
// `Terminal.resize`.
pub struct ImageInfo {
pub mut:
	// protocol is the protocol the image came from. Skip images whose
	// protocol you don't support.
	protocol ImageProtocol
	// image_id identifies the image. IDs are only unique within one
	// protocol, so look the image up in that protocol's storage.
	image_id u32
	// image_generation changes whenever the image's pixels change, such as
	// when an animation moves to its next frame. Together with protocol and
	// image_id, it makes a good texture cache key.
	image_generation u64
	// layer says whether to draw the image behind or in front of the text.
	layer ImageLayer
	// z orders images within the same layer. Draw lower values first. Kitty
	// virtual placements always use -1.
	z i32
	// viewport_col is the column of the image's top-left cell (0 = left edge
	// of the viewport). Fixed and relative placements are listed at their
	// full size, so it is negative when one starts left of the viewport.
	viewport_col i32
	// viewport_row is the row of the image's top-left cell (0 = top of the
	// viewport). It is negative when the image starts above the viewport.
	viewport_row i32
	// grid_cols is the number of columns the image covers.
	grid_cols u32
	// grid_rows is the number of rows the image covers.
	grid_rows u32
	// cell_offset_x is the distance in pixels from the left edge of the
	// top-left cell to the left edge of the image.
	cell_offset_x u32
	// cell_offset_y is the distance in pixels from the top edge of the
	// top-left cell to the top edge of the image.
	cell_offset_y u32
	// pixel_width is the width to draw the image at, in pixels.
	pixel_width u32
	// pixel_height is the height to draw the image at, in pixels.
	pixel_height u32
	// source_x is the left edge of the part of the image to draw, in image pixels.
	source_x u32
	// source_y is the top edge of the part of the image to draw, in image pixels.
	source_y u32
	// source_width is the width of the part of the image to draw, in image pixels.
	source_width u32
	// source_height is the height of the part of the image to draw, in image pixels.
	source_height u32
	// kitty_placement_id is the Kitty placement ID, or 0 if there isn't one.
	// Only valid when protocol is `.kitty`.
	kitty_placement_id u32
	// kitty_kind is how the Kitty image got its position. Only valid when
	// protocol is `.kitty`.
	kitty_kind KittyPlacementKind
}

// ImageIteratorConfig configures `ImageIterator.new`.
@[params]
pub struct ImageIteratorConfig {
pub:
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// ImageIterator lists the images to draw for a render state.
//
// Create one iterator with `ImageIterator.new` and keep it for
// as long as you render. After each `RenderState.update`, fill it with
// `RenderState.image_iterator`. Then call `next` in a loop and read each
// image with `info`.
//
// Images are listed in no particular order: sort them by layer and then by
// z-index before drawing. The list holds every Kitty graphics image on
// screen, however the program placed it (fixed, virtual via U+10EEEE
// placeholders, or relative). An image is listed when any part of it is in
// the captured rows (the viewport plus overscan); fixed and relative
// placements are listed at their full size, so clip them when drawing.
//
// The list is empty unless the terminal has a cell size in pixels, set with
// `Terminal.resize`. The render state does not copy image pixels: read them
// from the terminal right after the update.
//
// The values in an iterator stay valid until the next update of the render
// state that filled it. Values returned by its methods are copies.
@[heap; noinit]
pub struct ImageIterator {
mut:
	ptr &C.GhosttyRenderStateImageIteratorImpl = unsafe { nil }
	// allocator keeps a custom allocator reachable by the V GC: libghostty
	// stores the pointer without copying it and uses it until free().
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// ImageIterator.new returns a new, empty image iterator. Fill
// it with `RenderState.image_iterator`.
pub fn ImageIterator.new(cfg ImageIteratorConfig) !&ImageIterator {
	mut it := &ImageIterator{
		allocator: cfg.allocator
	}
	check(C.ghostty_render_state_image_iterator_new(cfg.allocator, &it.ptr))!
	return it
}

// free releases the iterator. It is safe to call more than once.
pub fn (mut it ImageIterator) free() {
	if !isnil(it.ptr) {
		C.ghostty_render_state_image_iterator_free(it.ptr)
		it.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyRenderStateImageIterator` handle for
// direct C calls.
pub fn (it &ImageIterator) raw() &C.GhosttyRenderStateImageIteratorImpl {
	return it.ptr
}

// next moves to the next image and reports whether there is one. Call it
// before reading the first image. Only images with something to draw are
// listed; e.g. an image not fully received yet is skipped.
pub fn (mut it ImageIterator) next() bool {
	return C.ghostty_render_state_image_iterator_next(it.ptr)
}

// info returns every value of the current image, read in a single call.
pub fn (it &ImageIterator) info() !ImageInfo {
	mut info := ImageInfo{}
	it.info_into(mut info)!
	return info
}

// info_into is like `info`, but writes the values to `dst` instead of
// returning a new struct. If it fails, `dst` is unchanged.
pub fn (it &ImageIterator) info_into(mut dst ImageInfo) ! {
	mut protocol := i32(0)
	mut layer := i32(0)
	mut kind := i32(0)
	mut out := ImageInfo{}
	keys := [ImageData.protocol, .image_id, .image_generation, .layer, .z, .viewport_col,
		.viewport_row, .grid_cols, .grid_rows, .cell_offset_x, .cell_offset_y, .pixel_width,
		.pixel_height, .source_x, .source_y, .source_width, .source_height]!
	values := [voidptr(&protocol), &out.image_id, &out.image_generation, &layer, &out.z,
		&out.viewport_col, &out.viewport_row, &out.grid_cols, &out.grid_rows, &out.cell_offset_x,
		&out.cell_offset_y, &out.pixel_width, &out.pixel_height, &out.source_x, &out.source_y,
		&out.source_width, &out.source_height]!
	check(C.ghostty_render_state_image_get_multi(it.ptr, uint(keys.len), &i32(&keys[0]),
		&values[0], unsafe { nil }))!
	if protocol == i32(ImageProtocol.kitty) {
		// Protocol-specific keys fail with NO_VALUE for other protocols, and
		// get_multi stops at the first error, so read them separately.
		kitty_keys := [ImageData.kitty_placement_id, .kitty_kind]!
		kitty_values := [voidptr(&out.kitty_placement_id), &kind]!
		check(C.ghostty_render_state_image_get_multi(it.ptr, uint(kitty_keys.len), &i32(&kitty_keys[0]),
			&kitty_values[0], unsafe { nil }))!
	}
	out.protocol = unsafe { ImageProtocol(protocol) }
	out.layer = unsafe { ImageLayer(layer) }
	out.kitty_kind = unsafe { KittyPlacementKind(kind) }
	dst = out
}

// get_multi reads several values of the current image in one call. Most
// callers should use `info` instead.
//
// `values[i]` receives the value for `keys[i]` and must point to a variable
// of the C type listed for that key on `ImageData` (u32 for
// uint32_t, u64 for uint64_t, i32 for an enum, …). Values for the keys
// before a failing one may already be written.
pub fn (it &ImageIterator) get_multi(keys []ImageData, values []voidptr) ! {
	if !multi_args(keys.len, values.len)! {
		return
	}
	check(C.ghostty_render_state_image_get_multi(it.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), unsafe { nil }))!
}

// protocol returns the protocol the current image came from.
pub fn (it &ImageIterator) protocol() !ImageProtocol {
	return unsafe { ImageProtocol(it.get_i32(.protocol)!) }
}

// image_id returns the ID of the current image.
pub fn (it &ImageIterator) image_id() !u32 {
	return it.get_u32(.image_id)
}

// image_generation returns the generation of the current image's pixels.
pub fn (it &ImageIterator) image_generation() !u64 {
	mut v := u64(0)
	it.get(.image_generation, &v)!
	return v
}

// layer returns the layer to draw the current image in.
pub fn (it &ImageIterator) layer() !ImageLayer {
	return unsafe { ImageLayer(it.get_i32(.layer)!) }
}

// z returns the z-index of the current image within its layer. Draw lower
// values first.
pub fn (it &ImageIterator) z() !i32 {
	return it.get_i32(.z)
}

// viewport_pos returns the column and row of the current image's top-left
// cell, counted from the top-left corner of the viewport. Either value is
// negative when the image starts outside the viewport.
pub fn (it &ImageIterator) viewport_pos() !(i32, i32) {
	return it.get_i32(.viewport_col)!, it.get_i32(.viewport_row)!
}

// grid_size returns the number of columns and rows the current image covers.
pub fn (it &ImageIterator) grid_size() !(u32, u32) {
	return it.get_u32(.grid_cols)!, it.get_u32(.grid_rows)!
}

// cell_offset returns the distance in pixels from the top-left corner of the
// current image's top-left cell to the image itself.
pub fn (it &ImageIterator) cell_offset() !(u32, u32) {
	return it.get_u32(.cell_offset_x)!, it.get_u32(.cell_offset_y)!
}

// pixel_size returns the size to draw the current image at, in pixels.
pub fn (it &ImageIterator) pixel_size() !(u32, u32) {
	return it.get_u32(.pixel_width)!, it.get_u32(.pixel_height)!
}

// source_rect returns the part of the current image to draw (x, y, width,
// height), in image pixels. Scale it to `pixel_size`.
pub fn (it &ImageIterator) source_rect() !(u32, u32, u32, u32) {
	return it.get_u32(.source_x)!, it.get_u32(.source_y)!, it.get_u32(.source_width)!, it.get_u32(.source_height)!
}

// kitty_placement_id returns the Kitty placement ID of the current image, or
// 0 if there isn't one. It returns none when the image is not a Kitty image
// (or the iterator is not on an image).
//
// For a virtual placement, this is the placement ID that the placeholder
// cells ask for; cells that don't ask for a specific placement report 0.
// For a fixed or relative placement, it is the ID the program gave it.
pub fn (it &ImageIterator) kitty_placement_id() ?u32 {
	return it.get_u32(.kitty_placement_id) or {
		expect_no_value(err, @METHOD)
		return none
	}
}

// kitty_kind returns how the current Kitty image got its position, or none
// when the image is not a Kitty image (or the iterator is not on an image).
pub fn (it &ImageIterator) kitty_kind() ?KittyPlacementKind {
	v := it.get_i32(.kitty_kind) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return unsafe { KittyPlacementKind(v) }
}

@[inline]
fn (it &ImageIterator) get(data ImageData, out voidptr) ! {
	check(C.ghostty_render_state_image_get(it.ptr, i32(data), out))!
}

fn (it &ImageIterator) get_i32(data ImageData) !i32 {
	mut v := i32(0)
	it.get(data, &v)!
	return v
}

fn (it &ImageIterator) get_u32(data ImageData) !u32 {
	mut v := u32(0)
	it.get(data, &v)!
	return v
}
