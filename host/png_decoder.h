// Prototypes of the functions host/png_decoder.c defines, for the C that V
// generates (some C compilers refuse a call to an undeclared function).
#ifndef LIBGHOSTTY_V_PNG_DECODER_H
#define LIBGHOSTTY_V_PNG_DECODER_H
#include <stddef.h>

unsigned char* libghostty_v_png_decode(const unsigned char* buf, int len, size_t limit,
                                       int* w, int* h, int* too_large);
void libghostty_v_png_release(unsigned char* px);
size_t libghostty_v_png_live_bytes(void);

#endif
