module libghostty

// Unicode display-width utilities (`unicode.h`).
//
// These measure text the same way the terminal does, with the same width
// table and the same grapheme cluster rules. Use them to predict the layout
// of text you haven't written to the terminal, such as an IME preedit
// overlay.

fn C.ghostty_unicode_codepoint_width(cp u32) u8
fn C.ghostty_unicode_grapheme_width(cps &u32, len uint, width &u8) uint

// unicode_codepoint_width returns the terminal display width of `cp` in
// cells: 0, 1, or 2. It uses the same width table as libghostty's terminal
// text layout. It works on a single codepoint and so cannot account for
// grapheme-cluster rules (VS16, combining sequences, …); use
// `unicode_grapheme_width` for that.
pub fn unicode_codepoint_width(cp u32) u8 {
	return C.ghostty_unicode_codepoint_width(cp)
}

// unicode_grapheme_width measures the first grapheme cluster in
// `codepoints`. It returns the number of codepoints consumed and that
// cluster's display width in cells. Empty input returns zero for both.
pub fn unicode_grapheme_width(codepoints []u32) (int, u8) {
	if codepoints.len == 0 {
		return 0, 0
	}
	mut width := u8(0)
	n := C.ghostty_unicode_grapheme_width(&u32(codepoints.data), uint(codepoints.len),
		&width)
	return int(n), width
}

// unicode_string_width returns the display width in cells of the UTF-8
// string `s`, measured one grapheme cluster at a time.
pub fn unicode_string_width(s string) int {
	cps := s.runes().map(u32(it))
	mut total := 0
	mut i := 0
	for i < cps.len {
		n, w := unicode_grapheme_width(cps[i..])
		if n <= 0 {
			break
		}
		total += int(w)
		i += n
	}
	return total
}
