module libghostty

// Package-level C linkage for libghostty-vt.
//
// Headers always come from this module's `include/`: a copy of the headers
// of the release in ghostty.pin, the API these bindings are written
// against. Only the library is looked up, in this order (static linking,
// the default):
//   1. pkg-config package `libghostty-vt-static` (set PKG_CONFIG_PATH to a
//      libghostty-vt install's lib/pkgconfig to pick a specific build), else
//   2. the copy built inside this module by `scripts/build_libghostty.vsh`
//      (`<module>/build/ghostty-vt`).
//
// `-d ghostty_dynamic` links the shared library from pkg-config package
// `libghostty-vt` instead; it must then be on the runtime search path (e.g.
// LD_LIBRARY_PATH). Any library of the same major version, at least as new
// as the headers, works: `init` checks that at startup.

#flag -I @VMODROOT/include

$if ghostty_dynamic ? {
	#pkgconfig --libs libghostty-vt
} $else $if $pkgconfig('libghostty-vt-static') {
	#flag -DGHOSTTY_STATIC
	#pkgconfig --libs libghostty-vt-static
} $else {
	#flag -DGHOSTTY_STATIC
	#flag @VMODROOT/build/ghostty-vt/lib/libghostty-vt.a
}

#include <ghostty/vt.h>
