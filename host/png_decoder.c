// A private copy of stb_image that decodes only PNG and fails, instead of
// allocating, once it would hold more than a set number of bytes at once.
// It is compiled on its own (host.v names png_decoder.o), so its macros and
// static functions can't clash with V's stbi module in the same program.
//
// The count is one global, not one per thread: host.v serializes the calls
// with a mutex.
#include <stdlib.h>
#include <string.h>
#include "png_decoder.h"

static size_t libghostty_v_png_live;
static size_t libghostty_v_png_limit;
static int libghostty_v_png_refused;

// Each block is prefixed with its size, so a free can subtract it. 16 bytes
// keep the block that follows aligned for any type.
#define LIBGHOSTTY_V_PNG_HEADER 16

static void* libghostty_v_png_malloc(size_t n) {
    if (n > libghostty_v_png_limit - libghostty_v_png_live) {
        libghostty_v_png_refused = 1;
        return NULL;
    }
    size_t* p = (size_t*)malloc(n + LIBGHOSTTY_V_PNG_HEADER);
    if (!p) return NULL;
    *p = n;
    libghostty_v_png_live += n;
    return (char*)p + LIBGHOSTTY_V_PNG_HEADER;
}

static void libghostty_v_png_free(void* q) {
    if (!q) return;
    size_t* p = (size_t*)((char*)q - LIBGHOSTTY_V_PNG_HEADER);
    libghostty_v_png_live -= *p;
    free(p);
}

static void* libghostty_v_png_realloc(void* q, size_t n) {
    if (!q) return libghostty_v_png_malloc(n);
    size_t* p = (size_t*)((char*)q - LIBGHOSTTY_V_PNG_HEADER);
    size_t old = *p;
    if (n > old && n - old > libghostty_v_png_limit - libghostty_v_png_live) {
        libghostty_v_png_refused = 1;
        return NULL; // stbi keeps and frees the old block
    }
    size_t* r = (size_t*)realloc(p, n + LIBGHOSTTY_V_PNG_HEADER);
    if (!r) return NULL;
    *r = n;
    libghostty_v_png_live = libghostty_v_png_live - old + n;
    return (char*)r + LIBGHOSTTY_V_PNG_HEADER;
}

#define STBI_MALLOC(n) libghostty_v_png_malloc(n)
#define STBI_REALLOC(p, n) libghostty_v_png_realloc(p, n)
#define STBI_FREE(p) libghostty_v_png_free(p)
#define STB_IMAGE_STATIC
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_PNG
#define STBI_NO_STDIO
#define STBI_NO_LINEAR
#define STBI_NO_HDR
#define STBI_NO_FAILURE_STRINGS
#include "stb_image.h"

// libghostty_v_png_decode decodes `len` bytes of PNG into 8-bit RGBA, with
// at most `limit` bytes held by stbi at once. It returns the pixels (free
// them with libghostty_v_png_release), or NULL with *too_large set when the
// limit stopped it.
unsigned char* libghostty_v_png_decode(const unsigned char* buf, int len, size_t limit,
                                       int* w, int* h, int* too_large) {
    int comp = 0;
    libghostty_v_png_live = 0;
    libghostty_v_png_limit = limit;
    libghostty_v_png_refused = 0;
    unsigned char* px = stbi_load_from_memory(buf, len, w, h, &comp, 4);
    *too_large = px == NULL && libghostty_v_png_refused;
    return px;
}

// libghostty_v_png_release frees pixels libghostty_v_png_decode returned.
void libghostty_v_png_release(unsigned char* px) {
    stbi_image_free(px);
}

// libghostty_v_png_live_bytes reports what stbi still holds (0 once every
// decode's pixels are released).
size_t libghostty_v_png_live_bytes(void) {
    return libghostty_v_png_live;
}
