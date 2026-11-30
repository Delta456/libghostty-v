module main

import math
import libghostty { ColorPaletteMask, ColorRGB }

fn test_color_parse_and_components() {
	color := libghostty.parse_color('#abc')!
	assert color == ColorRGB{0xaa, 0xbb, 0xcc}
	r, g, b := color.components()
	assert r == color.r && g == color.g && b == color.b
	assert color.hex() == '#aabbcc'

	x11 := libghostty.parse_x11_color('ForestGreen')!
	assert x11 == ColorRGB{34, 139, 34}

	if _ := libghostty.parse_color('not a real color') {
		assert false, 'expected invalid color to fail'
	}
}

fn test_color_palette_utilities() {
	index, color := libghostty.parse_palette_entry('0x10=#282c34')!
	assert index == 16
	assert color == ColorRGB{0x28, 0x2c, 0x34}

	mut base := libghostty.default_palette()
	base[20] = ColorRGB{1, 2, 3}
	mut skip := ColorPaletteMask{}
	skip.set(20)
	assert skip.is_set(20)

	generated := libghostty.generate_palette(base, skip, ColorRGB{20, 20, 20}, ColorRGB{230, 230, 230},
		true)
	assert generated[20] == base[20]

	skip.unset(20)
	assert !skip.is_set(20)

	// High indices land in the last mask word.
	skip.set(255)
	assert skip.is_set(255) && skip.bits[3] == u64(1) << 63
}

fn test_color_default_palette_named() {
	p := libghostty.default_palette()
	assert p.len == libghostty.palette_size
	assert p[libghostty.color_named_black] != p[libghostty.color_named_bright_white]
}

fn test_color_math_and_x11_names() {
	black := ColorRGB{}
	white := ColorRGB{255, 255, 255}
	assert black.luminance() == 0
	assert math.abs(white.luminance() - 1) <= 1e-12
	assert math.abs(black.contrast(white) - 21) <= 1e-12
	assert black.perceived_luminance() < white.perceived_luminance()

	names := libghostty.x11_colors()
	assert names.len > 0
	assert names[0].name != ''
}
