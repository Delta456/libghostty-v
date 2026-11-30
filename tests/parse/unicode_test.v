module main

import libghostty

fn test_unicode_widths() {
	assert libghostty.unicode_codepoint_width(`a`) == 1
	assert libghostty.unicode_codepoint_width(0x0301) == 0
	assert libghostty.unicode_codepoint_width(0x1f600) == 2

	// Woman technologist: woman + ZWJ + laptop.
	consumed, width := libghostty.unicode_grapheme_width([u32(0x1f469), 0x200d, 0x1f4bb])
	assert consumed == 3
	assert width == 2

	c2, w2 := libghostty.unicode_grapheme_width([]u32{})
	assert c2 == 0
	assert w2 == 0
}

fn test_unicode_string_width() {
	assert libghostty.unicode_string_width('') == 0
	assert libghostty.unicode_string_width('abc') == 3
	assert libghostty.unicode_string_width('é') == 1
	assert libghostty.unicode_string_width('日本') == 4
	assert libghostty.unicode_string_width('\U0001f469‍\U0001f4bb!') == 3
}

fn test_skin_tone_modifier_forces_wide() {
	// libghostty-vt 1.0.2: a skin tone modifier continuing a cluster makes it
	// wide, like VS16. U+261D on its own is narrow.
	assert libghostty.unicode_codepoint_width(0x261d) == 1
	assert libghostty.unicode_string_width('☝\U0001f3fb') == 2
	// After "a" the modifier starts its own (wide) cluster.
	assert libghostty.unicode_string_width('a\U0001f3fb') == 3
}
