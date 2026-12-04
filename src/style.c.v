module libghostty

// Cell styles (`style.h`).

@[typedef]
union C.GhosttyStyleColorValue {
pub mut:
	palette u8
	rgb     C.GhosttyColorRgb
}

@[typedef]
struct C.GhosttyStyleColor {
pub mut:
	tag   u8
	value C.GhosttyStyleColorValue
}

@[typedef]
struct C.GhosttyStyle {
pub mut:
	fg_color        C.GhosttyStyleColor
	bg_color        C.GhosttyStyleColor
	underline_color C.GhosttyStyleColor
	flags           u16
	reserved        u16
}

fn C.ghostty_style_default(style &C.GhosttyStyle)
fn C.ghostty_style_is_default(style &C.GhosttyStyle) bool

// StyleID is libghostty's interned style identifier (`GhosttyStyleId`).
pub type StyleID = u16

// DefaultColor is a style color that is not set: draw it with the terminal's
// default foreground or background.
pub struct DefaultColor {}

// PaletteColor is a style color given as an index into the 256-color palette.
pub struct PaletteColor {
pub:
	index u8
}

// Underline is the underline style (`GhosttySgrUnderline`).
pub enum Underline as i32 {
	none   = 0
	single = 1
	double = 2
	curly  = 3
	dotted = 4
	dashed = 5
}

// Style flag bits (`GHOSTTY_STYLE_FLAG_*`).

// style_flag_bold is the `Style` flag bit for bold.
pub const style_flag_bold = u16(1 << 0)

// style_flag_italic is the `Style` flag bit for italic.
pub const style_flag_italic = u16(1 << 1)

// style_flag_faint is the `Style` flag bit for faint.
pub const style_flag_faint = u16(1 << 2)

// style_flag_blink is the `Style` flag bit for blink.
pub const style_flag_blink = u16(1 << 3)

// style_flag_inverse is the `Style` flag bit for inverse.
pub const style_flag_inverse = u16(1 << 4)

// style_flag_invisible is the `Style` flag bit for invisible.
pub const style_flag_invisible = u16(1 << 5)

// style_flag_strikethrough is the `Style` flag bit for strikethrough.
pub const style_flag_strikethrough = u16(1 << 6)

// style_flag_overline is the `Style` flag bit for overline.
pub const style_flag_overline = u16(1 << 7)

// StyleColor is a foreground, background or underline color of a style:
//
// ```v
// fg := style.fg_color()
// match fg {
//     DefaultColor { /* the default foreground */ }
//     PaletteColor { println(palette[fg.index]) }
//     ColorRGB { println(fg.hex()) }
// }
// ```
pub type StyleColor = DefaultColor | PaletteColor | ColorRGB

// resolve returns the color as RGB, looking palette colors up in `palette`
// and using `default` for an unset color.
pub fn (c StyleColor) resolve(palette Palette, default ColorRGB) ColorRGB {
	return match c {
		DefaultColor { default }
		PaletteColor { palette[c.index] }
		ColorRGB { c }
	}
}

// str returns `default`, `palette N` or `#rrggbb`.
pub fn (c StyleColor) str() string {
	return match c {
		DefaultColor { 'default' }
		PaletteColor { 'palette ${c.index}' }
		ColorRGB { c.hex() }
	}
}

// is_default reports whether the color is unset (the terminal default).
pub fn (c StyleColor) is_default() bool {
	return c is DefaultColor
}

// Style is the full set of visual attributes of a cell.
pub struct Style {
pub mut:
	raw C.GhosttyStyle
}

// is_default reports whether the style is the default style.
pub fn (s &Style) is_default() bool {
	return C.ghostty_style_is_default(&s.raw)
}

// fg_color returns the foreground color.
pub fn (s &Style) fg_color() StyleColor {
	return style_color_from_c(s.raw.fg_color)
}

// bg_color returns the background color.
pub fn (s &Style) bg_color() StyleColor {
	return style_color_from_c(s.raw.bg_color)
}

// underline_color returns the underline color.
pub fn (s &Style) underline_color() StyleColor {
	return style_color_from_c(s.raw.underline_color)
}

// flags returns the raw style flag bits (`style_flag_*` and the underline style).
pub fn (s &Style) flags() u16 {
	return s.raw.flags
}

// bold reports whether the text is bold.
pub fn (s &Style) bold() bool {
	return s.raw.flags & style_flag_bold != 0
}

// italic reports whether the text is italic.
pub fn (s &Style) italic() bool {
	return s.raw.flags & style_flag_italic != 0
}

// faint reports whether the text is faint (dim).
pub fn (s &Style) faint() bool {
	return s.raw.flags & style_flag_faint != 0
}

// blink reports whether the text blinks.
pub fn (s &Style) blink() bool {
	return s.raw.flags & style_flag_blink != 0
}

// inverse reports whether foreground and background are swapped.
pub fn (s &Style) inverse() bool {
	return s.raw.flags & style_flag_inverse != 0
}

// invisible reports whether the text is hidden.
pub fn (s &Style) invisible() bool {
	return s.raw.flags & style_flag_invisible != 0
}

// strikethrough reports whether the text is struck through.
pub fn (s &Style) strikethrough() bool {
	return s.raw.flags & style_flag_strikethrough != 0
}

// overline reports whether the text has an overline.
pub fn (s &Style) overline() bool {
	return s.raw.flags & style_flag_overline != 0
}

// underline returns the underline style (`.none` if not underlined).
pub fn (s &Style) underline() Underline {
	return unsafe { Underline(i32((s.raw.flags & style_underline_mask) >> style_underline_shift)) }
}

// default_style returns the default (unstyled) style.
pub fn default_style() Style {
	mut s := Style{}
	C.ghostty_style_default(&s.raw)
	return s
}

// StyleColorTag mirrors `GhosttyStyleColorTag`, the kind of a C style color.
enum StyleColorTag as u8 {
	none    = 0
	palette = 1
	rgb     = 2
}

const style_underline_shift = 8
const style_underline_mask = u16(0x7 << 8)

fn style_color_from_c(c C.GhosttyStyleColor) StyleColor {
	return match c.tag {
		u8(StyleColorTag.palette) { PaletteColor{unsafe { c.value.palette }} }
		u8(StyleColorTag.rgb) { (unsafe { c.value.rgb }).to_v() }
		else { DefaultColor{} }
	}
}
