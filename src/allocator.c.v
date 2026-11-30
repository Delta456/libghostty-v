module libghostty

// Memory management (`allocator.h`).
//
// Every constructor in this module accepts an optional `allocator`. Leave it
// as `unsafe { nil }` (the default) to use libghostty's default allocator
// (libc malloc/free). To plug in your own, build a `C.GhosttyAllocator` with
// a `C.GhosttyAllocatorVtable` of C-ABI callbacks; it must outlive every
// object created with it.

// C.GhosttyAllocatorVtable holds the C callbacks of a custom allocator
// (`C.GhosttyAllocator`). Only `alloc` and `free` are required.
@[typedef]
pub struct C.GhosttyAllocatorVtable {
pub mut:
	alloc  voidptr // fn (ctx voidptr, len uint, alignment u8, ret_addr uint) voidptr
	resize voidptr // fn (ctx voidptr, memory voidptr, memory_len uint, alignment u8, new_len uint, ret_addr uint) bool
	remap  voidptr // fn (ctx voidptr, memory voidptr, memory_len uint, alignment u8, new_len uint, ret_addr uint) voidptr
	free   voidptr // fn (ctx voidptr, memory voidptr, memory_len uint, alignment u8, ret_addr uint)
}

// C.GhosttyAllocator is a custom allocator: a context pointer and its
// `vtable`. Pass a pointer to one as the `allocator` option of any
// constructor; it must outlive everything created with it.
@[typedef]
pub struct C.GhosttyAllocator {
pub mut:
	ctx    voidptr
	vtable &C.GhosttyAllocatorVtable
}

fn C.ghostty_alloc(allocator &C.GhosttyAllocator, len uint) &u8
fn C.ghostty_free(allocator &C.GhosttyAllocator, ptr &u8, len uint)

// Allocator is a pointer to a libghostty allocator, or nil for the default.
pub type Allocator = &C.GhosttyAllocator

// alloc allocates `len` bytes with libghostty's default allocator.
// Free with `free_bytes`. Mainly useful for buffers handed to libghostty.
@[unsafe]
pub fn alloc(len int) &u8 {
	return C.ghostty_alloc(unsafe { nil }, uint(len))
}

// free_bytes frees memory returned by `alloc` or by any libghostty `*_alloc`
// function that used the default allocator.
@[unsafe]
pub fn free_bytes(ptr &u8, len int) {
	C.ghostty_free(unsafe { nil }, ptr, uint(len))
}

// take_alloc copies `len` bytes of libghostty-allocated memory into a V
// array and frees the original.
fn take_alloc(allocator &C.GhosttyAllocator, ptr &u8, len uint) []u8 {
	if isnil(ptr) {
		return []u8{}
	}
	out := unsafe { ptr.vbytes(int(len)).clone() }
	C.ghostty_free(allocator, ptr, len)
	return out
}
