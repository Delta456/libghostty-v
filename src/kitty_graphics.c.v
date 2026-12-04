module libghostty

// Kitty graphics protocol image storage (`kitty_graphics.h`).
//
// These APIs inspect the images and placements a program stored with the
// Kitty graphics protocol. They are meant for debuggers, tests and tools that
// need to see what the storage holds. Renderers should use the render
// state's image list instead, which positions every image on screen.

fn C.ghostty_kitty_graphics_get(graphics &C.GhosttyKittyGraphicsImpl, data i32, out voidptr) i32
fn C.ghostty_kitty_graphics_animation_tick(graphics &C.GhosttyKittyGraphicsImpl, now_ms u64, next_ms &u64) i32
fn C.ghostty_kitty_graphics_image(graphics &C.GhosttyKittyGraphicsImpl, image_id u32) &C.GhosttyKittyGraphicsImageImpl
fn C.ghostty_kitty_graphics_image_get(image &C.GhosttyKittyGraphicsImageImpl, data i32, out voidptr) i32
fn C.ghostty_kitty_graphics_image_get_multi(image &C.GhosttyKittyGraphicsImageImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32
fn C.ghostty_kitty_graphics_placement_iterator_new(allocator &C.GhosttyAllocator, out_iterator &&C.GhosttyKittyGraphicsPlacementIteratorImpl) i32
fn C.ghostty_kitty_graphics_placement_iterator_free(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl)
fn C.ghostty_kitty_graphics_placement_iterator_set(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, option i32, value voidptr) i32
fn C.ghostty_kitty_graphics_placement_next(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl) bool
fn C.ghostty_kitty_graphics_placement_get(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, data i32, out voidptr) i32
fn C.ghostty_kitty_graphics_placement_get_multi(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32
fn C.ghostty_kitty_graphics_placement_rect(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, image &C.GhosttyKittyGraphicsImageImpl, terminal &C.GhosttyTerminalImpl, out_selection &C.GhosttySelection) i32
fn C.ghostty_kitty_graphics_placement_pixel_size(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, image &C.GhosttyKittyGraphicsImageImpl, terminal &C.GhosttyTerminalImpl, out_width &u32, out_height &u32) i32
fn C.ghostty_kitty_graphics_placement_grid_size(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, image &C.GhosttyKittyGraphicsImageImpl, terminal &C.GhosttyTerminalImpl, out_cols &u32, out_rows &u32) i32
fn C.ghostty_kitty_graphics_placement_viewport_pos(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, image &C.GhosttyKittyGraphicsImageImpl, terminal &C.GhosttyTerminalImpl, out_col &i32, out_row &i32) i32
fn C.ghostty_kitty_graphics_placement_source_rect(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, image &C.GhosttyKittyGraphicsImageImpl, out_x &u32, out_y &u32, out_width &u32, out_height &u32) i32
fn C.ghostty_kitty_graphics_placement_render_info(iterator &C.GhosttyKittyGraphicsPlacementIteratorImpl, image &C.GhosttyKittyGraphicsImageImpl, terminal &C.GhosttyTerminalImpl, out_info &C.GhosttyKittyGraphicsPlacementRenderInfo) i32

@[typedef]
struct C.GhosttyKittyGraphicsPlacementRenderInfo {
pub mut:
	size             uint
	pixel_width      u32
	pixel_height     u32
	grid_cols        u32
	grid_rows        u32
	viewport_col     i32
	viewport_row     i32
	viewport_visible bool
	source_x         u32
	source_y         u32
	source_width     u32
	source_height    u32
}

// KittyGraphicsData mirrors `GhosttyKittyGraphicsData`, the storage-level
// queries of `KittyGraphics.get`.
pub enum KittyGraphicsData as i32 {
	// invalid is an invalid or sentinel query.
	invalid = 0
	// placement_iterator populates a placement iterator
	// (`GhosttyKittyGraphicsPlacementIterator *`).
	placement_iterator = 1
	// generation is the storage-wide mutation stamp (`uint64_t`).
	generation = 2
}

// KittyGraphicsImageData mirrors `GhosttyKittyGraphicsImageData`, the fields
// of `KittyGraphicsImage.get` / `get_multi`. The comment on each value gives
// the C output type.
pub enum KittyGraphicsImageData as i32 {
	// invalid is an invalid / sentinel value.
	invalid = 0
	// id is the image ID (`uint32_t`).
	id = 1
	// number is the image number (`uint32_t`).
	number = 2
	// width is the image width in pixels (`uint32_t`).
	width = 3
	// height is the image height in pixels (`uint32_t`).
	height = 4
	// format is the pixel format (`GhosttyKittyImageFormat`).
	format = 5
	// compression is the compression (`GhosttyKittyImageCompression`).
	compression = 6
	// pixels is the pixel data (`GhosttyString`), borrowed from the terminal
	// until it is next modified. No value while the pixels are pending.
	pixels = 7
	// expected_len is the size of the pixel data in bytes (`size_t`),
	// available even before the pixels arrive.
	expected_len = 8
	// generation is the image's content generation stamp (`uint64_t`).
	generation = 9
}

// KittyGraphicsPlacementData mirrors `GhosttyKittyGraphicsPlacementData`,
// the fields of `KittyGraphicsPlacementIterator.get` / `get_multi`.
pub enum KittyGraphicsPlacementData as i32 {
	// invalid is an invalid / sentinel value.
	invalid = 0
	// image_id is the image ID this placement belongs to (`uint32_t`).
	image_id = 1
	// placement_id is the placement ID (`uint32_t`).
	placement_id = 2
	// is_virtual reports a virtual (Unicode placeholder) placement (`bool`).
	is_virtual = 3
	// x_offset is the pixel offset from the left edge of the cell (`uint32_t`).
	x_offset = 4
	// y_offset is the pixel offset from the top edge of the cell (`uint32_t`).
	y_offset = 5
	// source_x is the source rectangle x origin in pixels (`uint32_t`).
	source_x = 6
	// source_y is the source rectangle y origin in pixels (`uint32_t`).
	source_y = 7
	// source_width is the source rectangle width in pixels, 0 = full image
	// width (`uint32_t`).
	source_width = 8
	// source_height is the source rectangle height in pixels, 0 = full image
	// height (`uint32_t`).
	source_height = 9
	// columns is the number of columns the placement occupies (`uint32_t`).
	columns = 10
	// rows is the number of rows the placement occupies (`uint32_t`).
	rows = 11
	// z is the z-index of the placement (`int32_t`).
	z = 12
}

// KittyGraphicsPlacementIteratorOption mirrors
// `GhosttyKittyGraphicsPlacementIteratorOption`.
pub enum KittyGraphicsPlacementIteratorOption as i32 {
	// invalid is not a real option.
	invalid = 0
	// layer only visits placements in the chosen layers
	// (`const uint32_t *` image layer mask).
	layer = 1
}

// KittyImageFormat mirrors `GhosttyKittyImageFormat`. Stored images are
// always decoded, so `.png` is never reported (PNG becomes `.rgba`).
pub enum KittyImageFormat as i32 {
	// rgb is 24-bit RGB (3 bytes per pixel).
	rgb = 0
	// rgba is 32-bit RGBA (4 bytes per pixel).
	rgba = 1
	// png is compressed PNG data (protocol level only).
	png = 2
	// gray_alpha is 16-bit gray+alpha (2 bytes per pixel).
	gray_alpha = 3
	// gray is 8-bit grayscale (1 byte per pixel).
	gray = 4
}

// KittyImageCompression mirrors `GhosttyKittyImageCompression`. Stored
// images are always inflated, so `.none` is the only reported value.
pub enum KittyImageCompression as i32 {
	// none means no compression.
	none = 0
	// zlib_deflate means zlib/deflate compression (protocol level only).
	zlib_deflate = 1
}

// KittyGraphicsImageInfo holds all image metadata, read with one call.
pub struct KittyGraphicsImageInfo {
pub:
	// id is the image ID.
	id u32
	// number is the image number.
	number u32
	// width is the image width in pixels.
	width u32
	// height is the image height in pixels.
	height u32
	// format is the pixel format.
	format KittyImageFormat
	// compression is the compression (always `.none` for stored images).
	compression KittyImageCompression
	// generation is the image's content generation stamp. It changes when
	// the image is replaced and when an animation moves to another frame.
	generation u64
	// expected_len is the size of the pixel data in bytes. It is available
	// even before the pixels arrive.
	expected_len uint
	// pixels_pending reports that the metadata is resident but the pixels
	// have not arrived yet; `pixels` is then empty.
	pixels_pending bool
	// pixels is a V-owned copy of the pixel data of the current frame.
	pixels []u8
}

// KittyGraphicsPlacementInfo holds all placement metadata, read with one call.
pub struct KittyGraphicsPlacementInfo {
pub:
	// image_id is the image ID this placement belongs to.
	image_id u32
	// placement_id is the placement ID.
	placement_id u32
	// is_virtual reports a virtual (Unicode placeholder) placement.
	is_virtual bool
	// x_offset is the pixel offset from the left edge of the cell.
	x_offset u32
	// y_offset is the pixel offset from the top edge of the cell.
	y_offset u32
	// source_x is the source rectangle x origin in pixels.
	source_x u32
	// source_y is the source rectangle y origin in pixels.
	source_y u32
	// source_width is the source rectangle width (0 = full image width).
	source_width u32
	// source_height is the source rectangle height (0 = full image height).
	source_height u32
	// columns is the number of columns the placement occupies.
	columns u32
	// rows is the number of rows the placement occupies.
	rows u32
	// z is the z-index of the placement.
	z i32
}

// KittyGraphicsPlacementRenderInfo holds all geometry of a placement
// (`GhosttyKittyGraphicsPlacementRenderInfo`): the results of `pixel_size`,
// `grid_size`, `viewport_pos` and `source_rect` in one call. Use it to
// inspect the storage; draw from the render state's image list instead.
pub struct KittyGraphicsPlacementRenderInfo {
pub:
	// pixel_width is the width to draw the image at, in pixels.
	pixel_width u32
	// pixel_height is the height to draw the image at, in pixels.
	pixel_height u32
	// grid_cols is the number of grid columns the placement covers.
	grid_cols u32
	// grid_rows is the number of grid rows the placement covers.
	grid_rows u32
	// viewport_col is the viewport-relative column (may be negative).
	viewport_col i32
	// viewport_row is the viewport-relative row (may be negative).
	viewport_row i32
	// viewport_visible reports whether any part of the placement is in the
	// viewport. It is false for virtual placements and placements relative
	// to them. When false, ignore `viewport_col` and `viewport_row`.
	viewport_visible bool
	// source_x is the resolved source rectangle x origin in pixels.
	source_x u32
	// source_y is the resolved source rectangle y origin in pixels.
	source_y u32
	// source_width is the resolved source rectangle width in pixels.
	source_width u32
	// source_height is the resolved source rectangle height in pixels.
	source_height u32
}

// KittyGraphicsPlacementIteratorConfig configures
// `KittyGraphicsPlacementIterator.new`.
@[params]
pub struct KittyGraphicsPlacementIteratorConfig {
pub:
	// layers filters the placements visited (see `set_layers`).
	layers ?ImageLayerMask
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// KittyGraphics is a handle to the Kitty graphics image storage of a
// terminal's active screen. It is borrowed from the terminal and stays valid
// until the next mutating terminal call (`vt_write`, `reset`, …); access must
// be serialized with mutations of the owning terminal.
pub struct KittyGraphics {
mut:
	ptr &C.GhosttyKittyGraphicsImpl = unsafe { nil }
}

// raw returns the underlying `GhosttyKittyGraphics` handle.
pub fn (kg KittyGraphics) raw() &C.GhosttyKittyGraphicsImpl {
	return kg.ptr
}

// get reads a raw storage data field into `out`, which must point to the C
// type documented on `data`.
pub fn (kg KittyGraphics) get(data KittyGraphicsData, out voidptr) ! {
	check(C.ghostty_kitty_graphics_get(kg.ptr, i32(data), out))!
}

// placement_iterator (re)populates `it` with the placements of this storage.
pub fn (kg KittyGraphics) placement_iterator(mut it KittyGraphicsPlacementIterator) ! {
	kg.get(.placement_iterator, &it.ptr)!
}

// placements creates a new placement iterator populated with this storage's
// placements. The caller must `free()` it.
pub fn (kg KittyGraphics) placements() !&KittyGraphicsPlacementIterator {
	mut it := KittyGraphicsPlacementIterator.new()!
	kg.placement_iterator(mut it) or {
		it.free()
		return err
	}
	return it
}

// generation returns a value that changes whenever a program sends,
// replaces, places or deletes an image (0 if nothing has changed the storage
// yet). A value is never reused, even by another screen, after a reset, or by
// another terminal, so it is a safe cache key on its own. Placements can move
// on screen (scrolling, resizing) without changing it.
pub fn (kg KittyGraphics) generation() !u64 {
	mut v := u64(0)
	kg.get(.generation, &v)!
	return v
}

// animation_tick moves every playing animation to the frame due at `now_ms`
// and returns the time the next frame is due, or none if nothing is playing
// (or Kitty graphics are disabled at build time).
//
// Times are milliseconds on a caller-chosen clock that must only move
// forward and keep the same starting point for the terminal's lifetime. Call
// it once each time you prepare a frame; each animation advances at most one
// frame per call. Frames that change get a new image generation. This
// invalidates `KittyGraphicsImage` handles and pixel data obtained before the
// call; the `KittyGraphics` handle itself stays valid.
pub fn (kg KittyGraphics) animation_tick(now_ms u64) ?u64 {
	mut next := u64(0)
	// terminal-guard: none needed; the tick only updates animation fields
	// and generations in place (graphics_storage.zig animationTick), so it
	// is safe from a callback, and KittyGraphics holds no Terminal to check.
	r := C.ghostty_kitty_graphics_animation_tick(kg.ptr, now_ms, &next)
	if !present(r, @METHOD) {
		return none
	}
	return next
}

// image looks up an image by its ID, or returns none if there is no such
// image (or Kitty graphics are disabled at build time).
pub fn (kg KittyGraphics) image(image_id u32) ?KittyGraphicsImage {
	ptr := C.ghostty_kitty_graphics_image(kg.ptr, image_id)
	if isnil(ptr) {
		return none
	}
	return KittyGraphicsImage{
		ptr: ptr
	}
}

// KittyGraphicsImage is a handle to a single Kitty graphics image, borrowed
// from the storage until the next mutating terminal call (including
// `KittyGraphics.animation_tick`).
pub struct KittyGraphicsImage {
mut:
	ptr &C.GhosttyKittyGraphicsImageImpl = unsafe { nil }
}

// raw returns the underlying `GhosttyKittyGraphicsImage` handle.
pub fn (img KittyGraphicsImage) raw() &C.GhosttyKittyGraphicsImageImpl {
	return img.ptr
}

// get reads a raw image data field into `out`, which must point to the C
// type documented on `data`. Prefer the typed getters or `info`.
pub fn (img KittyGraphicsImage) get(data KittyGraphicsImageData, out voidptr) ! {
	check(C.ghostty_kitty_graphics_image_get(img.ptr, i32(data), out))!
}

// get_multi reads several raw image data fields in one call. `values[i]` must
// point to the C type documented on `keys[i]`. Returns the number of values
// written; on failure, values before the failing key may have been written.
pub fn (img KittyGraphicsImage) get_multi(keys []KittyGraphicsImageData, values []voidptr) !int {
	if !multi_args(keys.len, values.len)! {
		return 0
	}
	mut written := uint(0)
	check(C.ghostty_kitty_graphics_image_get_multi(img.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), &written))!
	return int(written)
}

// id returns the image ID.
pub fn (img KittyGraphicsImage) id() !u32 {
	return img.get_u32(.id)
}

// number returns the image number.
pub fn (img KittyGraphicsImage) number() !u32 {
	return img.get_u32(.number)
}

// width returns the image width in pixels.
pub fn (img KittyGraphicsImage) width() !u32 {
	return img.get_u32(.width)
}

// height returns the image height in pixels.
pub fn (img KittyGraphicsImage) height() !u32 {
	return img.get_u32(.height)
}

// format returns the pixel format of the image (never `.png`).
pub fn (img KittyGraphicsImage) format() !KittyImageFormat {
	mut v := i32(0)
	img.get(.format, &v)!
	return unsafe { KittyImageFormat(v) }
}

// compression returns the compression of the image (always `.none`).
pub fn (img KittyGraphicsImage) compression() !KittyImageCompression {
	mut v := i32(0)
	img.get(.compression, &v)!
	return unsafe { KittyImageCompression(v) }
}

// generation returns the image's content generation stamp. It changes when
// the image is sent or replaced and when an animation moves to a new frame,
// and is never 0 for a stored image. Use it as a texture cache key.
pub fn (img KittyGraphicsImage) generation() !u64 {
	mut v := u64(0)
	img.get(.generation, &v)!
	return v
}

// expected_len returns the size of the pixel data in bytes (width × height ×
// bytes per pixel). For a pending image this is the size reserved against
// the storage limit even though `pixels` has no value yet.
pub fn (img KittyGraphicsImage) expected_len() !uint {
	mut v := uint(0)
	img.get(.expected_len, &v)!
	return v
}

// pixels returns a copy of the decoded, uncompressed pixel data of the
// current frame, or none while the pixels have not arrived yet.
pub fn (img KittyGraphicsImage) pixels() ?[]u8 {
	mut s := C.GhosttyString{
		ptr: unsafe { nil }
		len: 0
	}
	img.get(.pixels, &s) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return s.to_bytes()
}

// info returns all image metadata and a copy of its pixels in one call.
// A pending image still returns its metadata and `expected_len`, with
// `pixels_pending` set and `pixels` empty.
pub fn (img KittyGraphicsImage) info() !KittyGraphicsImageInfo {
	mut id := u32(0)
	mut number := u32(0)
	mut width := u32(0)
	mut height := u32(0)
	mut format := i32(0)
	mut compression := i32(0)
	mut generation := u64(0)
	mut expected_len := uint(0)
	mut pixels := C.GhosttyString{
		ptr: unsafe { nil }
		len: 0
	}
	// pixels must stay last: get_multi stops at the first failing key, and a
	// pending image fails only on its pixels.
	keys := [KittyGraphicsImageData.id, .number, .width, .height, .format, .compression, .generation,
		.expected_len, .pixels]
	values := [voidptr(&id), &number, &width, &height, &format, &compression, &generation,
		&expected_len, &pixels]
	mut written := uint(0)
	r := C.ghostty_kitty_graphics_image_get_multi(img.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), &written)
	pending := r == i32(Result.no_value) && int(written) == keys.len - 1
	if !pending {
		check(r)!
	}
	return KittyGraphicsImageInfo{
		id:             id
		number:         number
		width:          width
		height:         height
		format:         unsafe { KittyImageFormat(format) }
		compression:    unsafe { KittyImageCompression(compression) }
		generation:     generation
		expected_len:   expected_len
		pixels_pending: pending
		pixels:         if pending { []u8{} } else { pixels.to_bytes() }
	}
}

fn (img KittyGraphicsImage) get_u32(data KittyGraphicsImageData) !u32 {
	mut v := u32(0)
	img.get(data, &v)!
	return v
}

// KittyGraphicsPlacementIterator iterates over the placements in a Kitty
// graphics storage, including virtual and off-screen placements. It is owned
// (call `free()`), but the data it yields is only valid while the terminal
// is not mutated. Populate it with `KittyGraphics.placement_iterator`.
//
// Renderers should use the render state's image iterator instead; drawing
// from both lists draws each image twice.
@[heap; noinit]
pub struct KittyGraphicsPlacementIterator {
mut:
	ptr &C.GhosttyKittyGraphicsPlacementIteratorImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// KittyGraphicsPlacementIterator.new creates an empty placement iterator.
// Fill it with `KittyGraphics.placement_iterator`, then advance with `next`.
pub fn KittyGraphicsPlacementIterator.new(cfg KittyGraphicsPlacementIteratorConfig) !&KittyGraphicsPlacementIterator {
	mut it := &KittyGraphicsPlacementIterator{
		allocator: cfg.allocator
	}
	check(C.ghostty_kitty_graphics_placement_iterator_new(cfg.allocator, &it.ptr))!
	if mask := cfg.layers {
		it.set_layers(mask) or {
			it.free()
			return err
		}
	}
	return it
}

// free releases the iterator. Safe to call more than once.
pub fn (mut it KittyGraphicsPlacementIterator) free() {
	if !isnil(it.ptr) {
		C.ghostty_kitty_graphics_placement_iterator_free(it.ptr)
		it.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyKittyGraphicsPlacementIterator` handle.
pub fn (it &KittyGraphicsPlacementIterator) raw() &C.GhosttyKittyGraphicsPlacementIteratorImpl {
	return it.ptr
}

// set sets a raw iterator option; `value` must point to the documented C
// type, or be nil to reset the option.
pub fn (mut it KittyGraphicsPlacementIterator) set(opt KittyGraphicsPlacementIteratorOption, value voidptr) ! {
	check(C.ghostty_kitty_graphics_placement_iterator_set(it.ptr, i32(opt), value))!
}

// set_layers restricts `next` to placements in the layers of `mask`, e.g.
// `ImageLayerMask.below_text | ImageLayerMask.above_text`. A mask of 0
// means no filter (the default), not "nothing". A bit that matches no layer
// fails with `.invalid_value` and keeps the current filter.
pub fn (mut it KittyGraphicsPlacementIterator) set_layers(mask ImageLayerMask) ! {
	v := u32(mask)
	it.set(.layer, &v)!
}

// next advances to the next placement; false when iteration is complete.
pub fn (mut it KittyGraphicsPlacementIterator) next() bool {
	return C.ghostty_kitty_graphics_placement_next(it.ptr)
}

// get reads a raw field of the current placement into `out`, which must
// point to the C type documented on `data`.
pub fn (it &KittyGraphicsPlacementIterator) get(data KittyGraphicsPlacementData, out voidptr) ! {
	check(C.ghostty_kitty_graphics_placement_get(it.ptr, i32(data), out))!
}

// get_multi reads several raw fields of the current placement in one call.
// `values[i]` must point to the C type documented on `keys[i]`. Returns the
// number of values written.
pub fn (it &KittyGraphicsPlacementIterator) get_multi(keys []KittyGraphicsPlacementData, values []voidptr) !int {
	if !multi_args(keys.len, values.len)! {
		return 0
	}
	mut written := uint(0)
	check(C.ghostty_kitty_graphics_placement_get_multi(it.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), &written))!
	return int(written)
}

// image_id returns the image ID of the current placement.
pub fn (it &KittyGraphicsPlacementIterator) image_id() !u32 {
	return it.get_u32(.image_id)
}

// placement_id returns the placement ID of the current placement.
pub fn (it &KittyGraphicsPlacementIterator) placement_id() !u32 {
	return it.get_u32(.placement_id)
}

// is_virtual reports whether the current placement is a virtual (Unicode
// placeholder) placement, which has no position of its own.
pub fn (it &KittyGraphicsPlacementIterator) is_virtual() !bool {
	mut v := false
	it.get(.is_virtual, &v)!
	return v
}

// x_offset returns the pixel offset from the left edge of the cell.
pub fn (it &KittyGraphicsPlacementIterator) x_offset() !u32 {
	return it.get_u32(.x_offset)
}

// y_offset returns the pixel offset from the top edge of the cell.
pub fn (it &KittyGraphicsPlacementIterator) y_offset() !u32 {
	return it.get_u32(.y_offset)
}

// source_x returns the source rectangle x origin in pixels.
pub fn (it &KittyGraphicsPlacementIterator) source_x() !u32 {
	return it.get_u32(.source_x)
}

// source_y returns the source rectangle y origin in pixels.
pub fn (it &KittyGraphicsPlacementIterator) source_y() !u32 {
	return it.get_u32(.source_y)
}

// source_width returns the source rectangle width (0 = full image width).
pub fn (it &KittyGraphicsPlacementIterator) source_width() !u32 {
	return it.get_u32(.source_width)
}

// source_height returns the source rectangle height (0 = full image height).
pub fn (it &KittyGraphicsPlacementIterator) source_height() !u32 {
	return it.get_u32(.source_height)
}

// columns returns the number of columns the placement occupies.
pub fn (it &KittyGraphicsPlacementIterator) columns() !u32 {
	return it.get_u32(.columns)
}

// rows returns the number of rows the placement occupies.
pub fn (it &KittyGraphicsPlacementIterator) rows() !u32 {
	return it.get_u32(.rows)
}

// z returns the z-index of the current placement.
pub fn (it &KittyGraphicsPlacementIterator) z() !i32 {
	mut v := i32(0)
	it.get(.z, &v)!
	return v
}

// info returns all metadata of the current placement in one call.
pub fn (it &KittyGraphicsPlacementIterator) info() !KittyGraphicsPlacementInfo {
	mut o := KittyGraphicsPlacementInfo{}
	keys := [KittyGraphicsPlacementData.image_id, .placement_id, .is_virtual, .x_offset, .y_offset,
		.source_x, .source_y, .source_width, .source_height, .columns, .rows, .z]
	values := [voidptr(&o.image_id), &o.placement_id, &o.is_virtual, &o.x_offset, &o.y_offset,
		&o.source_x, &o.source_y, &o.source_width, &o.source_height, &o.columns, &o.rows, &o.z]
	it.get_multi(keys, values)!
	return o
}

// rect returns the grid rectangle occupied by the current placement, or none
// for virtual placements, and for any placement while the terminal has no
// cell size in pixels (`Terminal.resize`). The selection is borrowed like any
// `GridRef`.
pub fn (it &KittyGraphicsPlacementIterator) rect(img KittyGraphicsImage, t &Terminal) ?Selection {
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_kitty_graphics_placement_rect(it.ptr, img.ptr, t.ptr, &cs), &cs, @METHOD)
}

// pixel_size returns the rendered (width, height) of the current placement in
// pixels, accounting for the source rectangle, columns/rows and aspect ratio.
pub fn (it &KittyGraphicsPlacementIterator) pixel_size(img KittyGraphicsImage, t &Terminal) !(u32, u32) {
	mut w := u32(0)
	mut h := u32(0)
	check(C.ghostty_kitty_graphics_placement_pixel_size(it.ptr, img.ptr, t.ptr, &w, &h))!
	return w, h
}

// grid_size returns the number of (columns, rows) of cells the current
// placement occupies.
pub fn (it &KittyGraphicsPlacementIterator) grid_size(img KittyGraphicsImage, t &Terminal) !(u32, u32) {
	mut c := u32(0)
	mut r := u32(0)
	check(C.ghostty_kitty_graphics_placement_grid_size(it.ptr, img.ptr, t.ptr, &c, &r))!
	return c, r
}

// viewport_pos returns the (column, row) of the current placement's top-left
// cell relative to the viewport; the row is negative when the top has
// scrolled above it. None when the placement is entirely outside the
// viewport, is virtual, or is relative to a virtual placement.
pub fn (it &KittyGraphicsPlacementIterator) viewport_pos(img KittyGraphicsImage, t &Terminal) ?(i32, i32) {
	mut c := i32(0)
	mut r := i32(0)
	res := C.ghostty_kitty_graphics_placement_viewport_pos(it.ptr, img.ptr, t.ptr, &c, &r)
	if !present(res, @METHOD) {
		return none
	}
	return c, r
}

// source_rect returns the resolved source rectangle (x, y, width, height) of
// the current placement in pixels, clamped to the image bounds.
pub fn (it &KittyGraphicsPlacementIterator) source_rect(img KittyGraphicsImage) !(u32, u32, u32, u32) {
	mut x := u32(0)
	mut y := u32(0)
	mut w := u32(0)
	mut h := u32(0)
	check(C.ghostty_kitty_graphics_placement_source_rect(it.ptr, img.ptr, &x, &y, &w,
		&h))!
	return x, y, w, h
}

// render_info returns all geometry of the current placement in one call. It
// succeeds even when the placement is not in the viewport; check
// `viewport_visible` before using `viewport_col` / `viewport_row`.
pub fn (it &KittyGraphicsPlacementIterator) render_info(img KittyGraphicsImage, t &Terminal) !KittyGraphicsPlacementRenderInfo {
	mut ci := C.GhosttyKittyGraphicsPlacementRenderInfo{
		size: sizeof(C.GhosttyKittyGraphicsPlacementRenderInfo)
	}
	check(C.ghostty_kitty_graphics_placement_render_info(it.ptr, img.ptr, t.ptr, &ci))!
	return KittyGraphicsPlacementRenderInfo{
		pixel_width:      ci.pixel_width
		pixel_height:     ci.pixel_height
		grid_cols:        ci.grid_cols
		grid_rows:        ci.grid_rows
		viewport_col:     ci.viewport_col
		viewport_row:     ci.viewport_row
		viewport_visible: ci.viewport_visible
		source_x:         ci.source_x
		source_y:         ci.source_y
		source_width:     ci.source_width
		source_height:    ci.source_height
	}
}

fn (it &KittyGraphicsPlacementIterator) get_u32(data KittyGraphicsPlacementData) !u32 {
	mut v := u32(0)
	it.get(data, &v)!
	return v
}

// kitty_graphics returns the Kitty graphics storage of the terminal's active
// screen. The handle is borrowed and only valid until the next mutating
// terminal call.
pub fn (t &Terminal) kitty_graphics() !KittyGraphics {
	mut kg := KittyGraphics{}
	t.get_data(.kitty_graphics, &kg.ptr)!
	return kg
}
