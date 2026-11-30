module libghostty

// Raw C value types shared across the libghostty-vt API (`types.h`).
//
// Opaque handles are declared as empty, non-typedef C structs named after
// the header's `struct GhosttyXxxImpl`, so `&C.GhosttyXxxImpl` is exactly the
// C handle type `GhosttyXxx`.

struct C.GhosttyTerminalImpl {}

struct C.GhosttyFormatterImpl {}

struct C.GhosttySnapshotDecoderImpl {}

struct C.GhosttyTrackedGridRefImpl {}

struct C.GhosttyKittyGraphicsImpl {}

struct C.GhosttyKittyGraphicsImageImpl {}

struct C.GhosttyKittyGraphicsPlacementIteratorImpl {}

struct C.GhosttyRenderStateImpl {}

struct C.GhosttyRenderStateRowIteratorImpl {}

struct C.GhosttyRenderStateRowCellsImpl {}

struct C.GhosttyRenderStateImageIteratorImpl {}

struct C.GhosttySearchImpl {}

struct C.GhosttySgrParserImpl {}

struct C.GhosttyOscParserImpl {}

struct C.GhosttyOscCommandImpl {}

// GhosttyString is a borrowed, non NUL-terminated UTF-8 byte slice.
@[typedef]
pub struct C.GhosttyString {
pub mut:
	ptr &u8
	len uint
}

// GhosttyBuffer is a caller-owned output byte buffer.
@[typedef]
struct C.GhosttyBuffer {
pub mut:
	ptr &u8
	cap uint
	len uint
}

@[typedef]
struct C.GhosttySurfacePosition {
pub mut:
	x f64
	y f64
}

@[typedef]
struct C.GhosttyCodepoints {
pub mut:
	ptr &u32
	len uint
}

@[typedef]
struct C.GhosttyCodepointBuffer {
pub mut:
	ptr &u32
	cap uint
	len uint
}

fn C.ghostty_sized_init(ptr voidptr, size uint)
fn C.ghostty_type_json() &char

// CursorStyle mirrors `GhosttyCursorStyle`.
pub enum CursorStyle as i32 {
	bar          = 0
	block        = 1
	underline    = 2
	block_hollow = 3
}

// ImageLayer mirrors `GhosttyImageLayer`.
pub enum ImageLayer as i32 {
	below_background = 0
	below_text       = 1
	above_text       = 2
}

// SurfacePosition is a position on the rendering surface, in pixels.
pub struct SurfacePosition {
pub mut:
	x f64
	y f64
}

// ImageLayerMask is a set of `ImageLayer`s (`GHOSTTY_IMAGE_LAYER_MASK_*`).
@[flag]
pub enum ImageLayerMask as u32 {
	below_background // images behind the cell backgrounds
	below_text       // images above backgrounds, below text
	above_text       // images above the text
}

// ImageLayerMask.empty returns a `ImageLayerMask` with no flags set. Use it in your code,
// where V does not resolve the built-in `ImageLayerMask.zero()`.
pub fn ImageLayerMask.empty() ImageLayerMask {
	return ImageLayerMask.zero()
}

// type_json returns libghostty's JSON description of the C ABI types
// (field offsets and sizes). Useful for tooling and binding generators.
pub fn type_json() string {
	return unsafe { cstring_to_vstring(C.ghostty_type_json()) }
}

// to_v copies a borrowed GhosttyString into a V-owned string.
@[inline]
fn (s C.GhosttyString) to_v() string {
	if s.len == 0 || isnil(s.ptr) {
		return ''
	}
	return unsafe { tos(s.ptr, int(s.len)).clone() }
}

// to_bytes copies a borrowed GhosttyString into a V-owned byte array.
@[inline]
fn (s C.GhosttyString) to_bytes() []u8 {
	if s.len == 0 || isnil(s.ptr) {
		return []u8{}
	}
	return unsafe { (&u8(s.ptr)).vbytes(int(s.len)).clone() }
}

// gstr borrows a V string as a GhosttyString. The string must outlive the
// C call it is passed to.
@[inline]
fn gstr(s string) C.GhosttyString {
	return C.GhosttyString{
		ptr: s.str
		len: uint(s.len)
	}
}

// gbytes borrows a V byte array as a GhosttyString.
@[inline]
fn gbytes(b []u8) C.GhosttyString {
	return C.GhosttyString{
		ptr: if b.len == 0 { unsafe { nil } } else { b.data }
		len: uint(b.len)
	}
}

// encode_with_buf runs a libghostty `*_encode(…, buf, buf_len, &written)`
// style function, growing the buffer on GHOSTTY_OUT_OF_SPACE (which reports
// the required size in `written`). Any other error, including
// GHOSTTY_OUT_OF_MEMORY, is returned as is.
fn encode_with_buf(initial int, f fn (buf &u8, cap uint, written &uint) i32) ![]u8 {
	mut cap := if initial > 0 { initial } else { 64 }
	for _ in 0 .. 8 {
		mut buf := []u8{len: cap}
		mut written := uint(0)
		r := f(buf.data, uint(cap), &written)
		if r == i32(Result.success) {
			return buf[..int(written)].clone()
		}
		if r == i32(Result.out_of_space) {
			if int(written) > cap {
				cap = int(written)
			} else {
				cap *= 2
			}
			continue
		}
		check(r)!
	}
	return GhosttyError{
		result: .out_of_space
	}
}
