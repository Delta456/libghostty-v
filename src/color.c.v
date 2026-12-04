module libghostty

// Color types and utilities (`color.h`).

@[typedef]
struct C.GhosttyColorRgb {
pub mut:
	r u8
	g u8
	b u8
}

@[typedef]
struct C.GhosttyColorPaletteMask {
pub mut:
	bits [4]u64
}

@[typedef]
struct C.GhosttyColorX11Entry {
pub:
	name  &char
	color C.GhosttyColorRgb
}

fn C.ghostty_color_rgb_get(color &C.GhosttyColorRgb, r &u8, g &u8, b &u8)
fn C.ghostty_color_parse_x11(name &char, len uint, out &C.GhosttyColorRgb) i32
fn C.ghostty_color_parse(value &char, len uint, out &C.GhosttyColorRgb) i32
fn C.ghostty_color_parse_palette_entry(value &char, len uint, out_index &u8, out_rgb &C.GhosttyColorRgb) i32
fn C.ghostty_color_palette_default(out &C.GhosttyColorRgb)
fn C.ghostty_color_palette_generate(base &C.GhosttyColorRgb, skip &C.GhosttyColorPaletteMask, bg &C.GhosttyColorRgb, fg &C.GhosttyColorRgb, harmonious bool, out &C.GhosttyColorRgb)
fn C.ghostty_color_luminance(color &C.GhosttyColorRgb) f64
fn C.ghostty_color_perceived_luminance(color &C.GhosttyColorRgb) f64
fn C.ghostty_color_contrast(a &C.GhosttyColorRgb, b &C.GhosttyColorRgb) f64
fn C.ghostty_color_x11_names() &C.GhosttyColorX11Entry
fn C.ghostty_color_x11_name_count() uint

// palette_size is the number of entries in a terminal color palette.
pub const palette_size = 256

// Named palette indices (`GHOSTTY_COLOR_NAMED_*`).

// color_named_black is the palette index of black.
pub const color_named_black = u8(0)

// color_named_red is the palette index of red.
pub const color_named_red = u8(1)

// color_named_green is the palette index of green.
pub const color_named_green = u8(2)

// color_named_yellow is the palette index of yellow.
pub const color_named_yellow = u8(3)

// color_named_blue is the palette index of blue.
pub const color_named_blue = u8(4)

// color_named_magenta is the palette index of magenta.
pub const color_named_magenta = u8(5)

// color_named_cyan is the palette index of cyan.
pub const color_named_cyan = u8(6)

// color_named_white is the palette index of white.
pub const color_named_white = u8(7)

// color_named_bright_black is the palette index of bright black.
pub const color_named_bright_black = u8(8)

// color_named_bright_red is the palette index of bright red.
pub const color_named_bright_red = u8(9)

// color_named_bright_green is the palette index of bright green.
pub const color_named_bright_green = u8(10)

// color_named_bright_yellow is the palette index of bright yellow.
pub const color_named_bright_yellow = u8(11)

// color_named_bright_blue is the palette index of bright blue.
pub const color_named_bright_blue = u8(12)

// color_named_bright_magenta is the palette index of bright magenta.
pub const color_named_bright_magenta = u8(13)

// color_named_bright_cyan is the palette index of bright cyan.
pub const color_named_bright_cyan = u8(14)

// color_named_bright_white is the palette index of bright white.
pub const color_named_bright_white = u8(15)

// X11Color is one entry of the X11 color name table.
pub struct X11Color {
pub:
	name  string
	color ColorRGB
}

// ColorRGB is a 24-bit RGB color.
pub struct ColorRGB {
pub mut:
	r u8
	g u8
	b u8
}

// luminance returns the relative luminance (WCAG) of the color, 0.0–1.0.
pub fn (c ColorRGB) luminance() f64 {
	cc := c.to_c()
	return C.ghostty_color_luminance(&cc)
}

// perceived_luminance returns the perceived brightness of the color, 0.0–1.0.
pub fn (c ColorRGB) perceived_luminance() f64 {
	cc := c.to_c()
	return C.ghostty_color_perceived_luminance(&cc)
}

// contrast returns the WCAG contrast ratio between two colors (1.0–21.0).
pub fn (c ColorRGB) contrast(other ColorRGB) f64 {
	a := c.to_c()
	b := other.to_c()
	return C.ghostty_color_contrast(&a, &b)
}

// components returns the red, green and blue components of the color
// (`ghostty_color_rgb_get`).
pub fn (c ColorRGB) components() (u8, u8, u8) {
	cc := c.to_c()
	mut r, mut g, mut b := u8(0), u8(0), u8(0)
	C.ghostty_color_rgb_get(&cc, &r, &g, &b)
	return r, g, b
}

// str returns the color as `#rrggbb`, so `println(c)` and `'${c}'` show it.
pub fn (c ColorRGB) str() string {
	return c.hex()
}

// hex returns the color formatted as `#rrggbb`.
pub fn (c ColorRGB) hex() string {
	return '#${c.r:02x}${c.g:02x}${c.b:02x}'
}

// to_c converts the value to its C representation (`C.GhosttyColorRgb` layout)
// for passing to libghostty.
@[inline]
fn (c ColorRGB) to_c() C.GhosttyColorRgb {
	return C.GhosttyColorRgb{
		r: c.r
		g: c.g
		b: c.b
	}
}

// Palette is a full 256-entry terminal color palette.
pub type Palette = [256]ColorRGB

// to_c converts a `Palette` to the C palette layout.
fn (p Palette) to_c() [256]C.GhosttyColorRgb {
	mut out := [256]C.GhosttyColorRgb{}
	for i in 0 .. 256 {
		out[i] = p[i].to_c()
	}
	return out
}

// ColorPaletteMask is a 256-bit set of palette indices.
pub struct ColorPaletteMask {
pub mut:
	bits [4]u64
}

// set adds `index` to the mask.
pub fn (mut m ColorPaletteMask) set(index u8) {
	m.bits[index >> 6] |= u64(1) << (index & 63)
}

// unset removes `index` from the mask.
pub fn (mut m ColorPaletteMask) unset(index u8) {
	m.bits[index >> 6] &= ~(u64(1) << (index & 63))
}

// is_set reports whether `index` is in the mask.
pub fn (m ColorPaletteMask) is_set(index u8) bool {
	return m.bits[index >> 6] & (u64(1) << (index & 63)) != 0
}

// parse_color parses a color specification as accepted by OSC color
// sequences (e.g. `#rrggbb`, `rgb:rr/gg/bb`, or an X11 color name).
pub fn parse_color(value string) !ColorRGB {
	mut out := C.GhosttyColorRgb{}
	check(C.ghostty_color_parse(&char(value.str), uint(value.len), &out))!
	return out.to_v()
}

// parse_x11_color looks up an X11 color name (case-insensitive).
pub fn parse_x11_color(name string) !ColorRGB {
	mut out := C.GhosttyColorRgb{}
	check(C.ghostty_color_parse_x11(&char(name.str), uint(name.len), &out))!
	return out.to_v()
}

// parse_palette_entry parses a `N=COLOR` palette entry specification and
// returns the palette index and color.
pub fn parse_palette_entry(value string) !(u8, ColorRGB) {
	mut idx := u8(0)
	mut out := C.GhosttyColorRgb{}
	check(C.ghostty_color_parse_palette_entry(&char(value.str), uint(value.len), &idx,
		&out))!
	return idx, out.to_v()
}

// default_palette returns Ghostty's default 256-color palette.
pub fn default_palette() Palette {
	mut raw := [256]C.GhosttyColorRgb{}
	C.ghostty_color_palette_default(&raw[0])
	return palette_from_c(raw)
}

// generate_palette derives a full 256-color palette from `base`, the
// background `bg` and foreground `fg` colors. Entries in `skip` are left
// untouched (copied from `base`). `harmonious` selects the harmonious
// generation mode.
pub fn generate_palette(base Palette, skip ColorPaletteMask, bg ColorRGB, fg ColorRGB, harmonious bool) Palette {
	cbase := base.to_c()
	cskip := C.GhosttyColorPaletteMask{
		bits: skip.bits
	}
	cbg := bg.to_c()
	cfg := fg.to_c()
	mut out := [256]C.GhosttyColorRgb{}
	C.ghostty_color_palette_generate(&cbase[0], &cskip, &cbg, &cfg, harmonious, &out[0])
	return palette_from_c(out)
}

// x11_colors returns the full X11 color name table known to libghostty.
pub fn x11_colors() []X11Color {
	n := int(C.ghostty_color_x11_name_count())
	ptr := C.ghostty_color_x11_names()
	mut out := []X11Color{cap: n}
	for i in 0 .. n {
		e := unsafe { ptr[i] }
		out << X11Color{
			name:  unsafe { cstring_to_vstring(e.name) }
			color: e.color.to_v()
		}
	}
	return out
}

// to_v converts a C color to a `ColorRGB`.
@[inline]
fn (c C.GhosttyColorRgb) to_v() ColorRGB {
	return ColorRGB{
		r: c.r
		g: c.g
		b: c.b
	}
}

// palette_from_c converts a C palette to a `Palette`.
fn palette_from_c(p [256]C.GhosttyColorRgb) Palette {
	mut out := Palette{}
	for i in 0 .. 256 {
		out[i] = p[i].to_v()
	}
	return out
}
