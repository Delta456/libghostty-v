module libghostty

// SGR (Select Graphic Rendition) parser (`sgr.h`).
//
// The SGR parser turns the numeric parameter list of a `CSI … m` sequence
// into semantic attributes:
//
// ```v
// mut p := SGRParser.new()!
// defer { p.free() }
// p.set_params([u16(1), 31], [])!
// for attr in p {
//     println(attr) // a bold SGRToggle, then a foreground SGRColor (palette 1)
// }
// ```

@[typedef]
struct C.GhosttySgrUnknown {
pub mut:
	full_ptr    &u16
	full_len    uint
	partial_ptr &u16
	partial_len uint
}

@[typedef]
union C.GhosttySgrAttributeValue {
pub mut:
	unknown             C.GhosttySgrUnknown
	underline           i32
	underline_color     C.GhosttyColorRgb
	underline_color_256 u8
	direct_color_fg     C.GhosttyColorRgb
	direct_color_bg     C.GhosttyColorRgb
	bg_8                u8
	fg_8                u8
	bright_bg_8         u8
	bright_fg_8         u8
	bg_256              u8
	fg_256              u8
}

@[typedef]
struct C.GhosttySgrAttribute {
pub mut:
	tag   i32
	value C.GhosttySgrAttributeValue
}

fn C.ghostty_sgr_new(allocator &C.GhosttyAllocator, parser &&C.GhosttySgrParserImpl) i32
fn C.ghostty_sgr_free(parser &C.GhosttySgrParserImpl)
fn C.ghostty_sgr_reset(parser &C.GhosttySgrParserImpl)
fn C.ghostty_sgr_set_params(parser &C.GhosttySgrParserImpl, params &u16, separators &char, len uint) i32
fn C.ghostty_sgr_next(parser &C.GhosttySgrParserImpl, attr &C.GhosttySgrAttribute) bool
fn C.ghostty_sgr_unknown_full(unknown C.GhosttySgrUnknown, ptr &&u16) uint
fn C.ghostty_sgr_unknown_partial(unknown C.GhosttySgrUnknown, ptr &&u16) uint
fn C.ghostty_sgr_attribute_tag(attr &C.GhosttySgrAttribute) i32
fn C.ghostty_sgr_attribute_value(attr &C.GhosttySgrAttribute) &C.GhosttySgrAttributeValue

// SGRReset resets every attribute to the default (`SGR 0`, and an empty
// `CSI m`).
pub struct SGRReset {}

// SGRUnknown contains a copied unknown SGR parameter sequence
// (`GhosttySgrUnknown`).
pub struct SGRUnknown {
pub:
	// full is the complete parameter list supplied to the parser.
	full []u16
	// partial is the portion at which parsing encountered the unknown value.
	partial []u16
}

// SGRTextAttr is a text attribute an SGR sequence switches on or off.
pub enum SGRTextAttr {
	bold
	faint
	italic
	blink
	inverse
	invisible
	strikethrough
	overline
}

// SGRToggle switches a text attribute on or off (`1` bold, `22` normal
// intensity, …). Turning `.bold` off is SGR 22, which also clears faint.
pub struct SGRToggle {
pub:
	attr SGRTextAttr
	on   bool
}

// SGRUnderline sets the underline style; `.none` turns underlining off.
pub struct SGRUnderline {
pub:
	style Underline
}

// SGRColorTarget is what an `SGRColor` colors.
pub enum SGRColorTarget {
	foreground
	background
	underline
}

// SGRColor sets a foreground, background or underline color. `color` is a
// `PaletteColor` (8-, 16- and 256-color forms; bright colors arrive as
// palette indices 8–15), a `ColorRGB` (24-bit), or a
// `DefaultColor` for a reset (`39`, `49`, `59`).
pub struct SGRColor {
pub:
	target SGRColorTarget
	color  StyleColor
}

// SGRAttribute is one parsed SGR operation (`GhosttySgrAttribute`):
//
// ```v
// for attr in parser {
//     match attr {
//         SGRReset { println('reset all') }
//         SGRToggle { println('${attr.attr} on=${attr.on}') }
//         SGRUnderline { println('underline ${attr.style}') }
//         SGRColor { println('${attr.target} ${attr.color}') }
//         SGRUnknown { println('unknown ${attr.partial}') }
//     }
// }
// ```
pub type SGRAttribute = SGRReset | SGRToggle | SGRUnderline | SGRColor | SGRUnknown

// sgr_max_params is the most parameters an SGR list can hold (`set_params`).
pub const sgr_max_params = 24

// SGRParserConfig configures `SGRParser.new`.
@[params]
pub struct SGRParserConfig {
pub:
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// SGRParser parses CSI SGR parameter lists into semantic attributes
// (`GhosttySgrParser`). It implements V's iterator protocol, so it can be
// used directly in a `for attr in parser` loop. Call `free()` when done.
@[heap; noinit]
pub struct SGRParser {
mut:
	ptr &C.GhosttySgrParserImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// SGRParser.new creates a reusable SGR parser.
pub fn SGRParser.new(cfg SGRParserConfig) !&SGRParser {
	mut p := &SGRParser{
		allocator: cfg.allocator
	}
	check(C.ghostty_sgr_new(cfg.allocator, &p.ptr))!
	return p
}

// free releases the parser. Calling free again is a safe no-op.
pub fn (mut p SGRParser) free() {
	if !isnil(p.ptr) {
		C.ghostty_sgr_free(p.ptr)
		p.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttySgrParser` handle.
pub fn (p &SGRParser) raw() &C.GhosttySgrParserImpl {
	return p.ptr
}

// reset restarts iteration at the beginning of the current parameter list.
pub fn (mut p SGRParser) reset() {
	C.ghostty_sgr_reset(p.ptr)
}

// set_params copies a CSI SGR parameter list into the parser and restarts
// iteration. `separators` may be empty to treat every separator as a
// semicolon; otherwise it must contain one `;` or `:` byte per parameter.
// A list holds at most `sgr_max_params` parameters, as a terminal's own
// parser keeps; a longer one (or a full one whose last separator is `:`,
// starting a sub-parameter that doesn't fit) fails with `.invalid_value`.
pub fn (mut p SGRParser) set_params(params []u16, separators []u8) ! {
	if separators.len != 0 && separators.len != params.len {
		return error('libghostty: SGR separators length ${separators.len} does not match params length ${params.len}')
	}
	// libghostty 1.0.2 asserts on these instead of rejecting them (undefined
	// behaviour in release builds), so they never reach it.
	if params.len > sgr_max_params
		|| (params.len == sgr_max_params && separators.len > 0 && separators.last() == `:`) {
		return GhosttyError{
			result: .invalid_value
		}
	}
	// libghostty rejects a NULL params pointer, so an empty list still
	// passes a valid (unused) pointer.
	dummy := u16(0)
	pptr := if params.len > 0 { &u16(params.data) } else { &dummy }
	sptr := if separators.len > 0 { &char(separators.data) } else { &char(unsafe { nil }) }
	check(C.ghostty_sgr_set_params(p.ptr, pptr, sptr, uint(params.len)))!
}

// next returns the next parsed attribute, or `none` when the current
// parameter list is exhausted.
pub fn (mut p SGRParser) next() ?SGRAttribute {
	mut raw := C.GhosttySgrAttribute{}
	for C.ghostty_sgr_next(p.ptr, &raw) {
		// Skip attributes this version of the bindings can't represent.
		if attr := sgr_attribute_from_c(&raw) {
			return attr
		}
	}
	return none
}

// SGRAttributeTag mirrors `GhosttySgrAttributeTag`; `sgr_attribute_from_c`
// turns each tag into its `SGRAttribute` variant.
enum SGRAttributeTag as i32 {
	// unset resets all attributes (SGR 0).
	unset = 0
	// unknown identifies an unknown or malformed parameter sequence.
	unknown = 1
	// bold enables bold text.
	bold = 2
	// reset_bold disables bold text.
	reset_bold = 3
	// italic enables italic text.
	italic = 4
	// reset_italic disables italic text.
	reset_italic = 5
	// faint enables faint text.
	faint = 6
	// underline sets the underline style.
	underline = 7
	// underline_color sets a direct RGB underline color.
	underline_color = 8
	// underline_color_256 sets a palette underline color.
	underline_color_256 = 9
	// reset_underline_color resets the underline color.
	reset_underline_color = 10
	// overline enables overline.
	overline = 11
	// reset_overline disables overline.
	reset_overline = 12
	// blink enables blinking text.
	blink = 13
	// reset_blink disables blinking text.
	reset_blink = 14
	// inverse enables inverse video.
	inverse = 15
	// reset_inverse disables inverse video.
	reset_inverse = 16
	// invisible enables invisible text.
	invisible = 17
	// reset_invisible disables invisible text.
	reset_invisible = 18
	// strikethrough enables strikethrough.
	strikethrough = 19
	// reset_strikethrough disables strikethrough.
	reset_strikethrough = 20
	// direct_color_fg sets a direct RGB foreground color.
	direct_color_fg = 21
	// direct_color_bg sets a direct RGB background color.
	direct_color_bg = 22
	// bg_8 sets an eight-color background.
	bg_8 = 23
	// fg_8 sets an eight-color foreground.
	fg_8 = 24
	// reset_fg resets the foreground color.
	reset_fg = 25
	// reset_bg resets the background color.
	reset_bg = 26
	// bright_bg_8 sets a bright eight-color background.
	bright_bg_8 = 27
	// bright_fg_8 sets a bright eight-color foreground.
	bright_fg_8 = 28
	// bg_256 sets a 256-color background.
	bg_256 = 29
	// fg_256 sets a 256-color foreground.
	fg_256 = 30
}

fn sgr_attribute_from_c(raw &C.GhosttySgrAttribute) ?SGRAttribute {
	value := C.ghostty_sgr_attribute_value(raw)
	// Match on the raw tag: a tag added by a newer libghostty is skipped
	// rather than mis-decoded.
	return match C.ghostty_sgr_attribute_tag(raw) {
		i32(SGRAttributeTag.unset) { SGRReset{} }
		i32(SGRAttributeTag.unknown) { sgr_unknown_from_c(unsafe { value.unknown }) }
		i32(SGRAttributeTag.bold) { SGRToggle{.bold, true} }
		i32(SGRAttributeTag.reset_bold) { SGRToggle{.bold, false} }
		i32(SGRAttributeTag.faint) { SGRToggle{.faint, true} }
		i32(SGRAttributeTag.italic) { SGRToggle{.italic, true} }
		i32(SGRAttributeTag.reset_italic) { SGRToggle{.italic, false} }
		i32(SGRAttributeTag.blink) { SGRToggle{.blink, true} }
		i32(SGRAttributeTag.reset_blink) { SGRToggle{.blink, false} }
		i32(SGRAttributeTag.inverse) { SGRToggle{.inverse, true} }
		i32(SGRAttributeTag.reset_inverse) { SGRToggle{.inverse, false} }
		i32(SGRAttributeTag.invisible) { SGRToggle{.invisible, true} }
		i32(SGRAttributeTag.reset_invisible) { SGRToggle{.invisible, false} }
		i32(SGRAttributeTag.strikethrough) { SGRToggle{.strikethrough, true} }
		i32(SGRAttributeTag.reset_strikethrough) { SGRToggle{.strikethrough, false} }
		i32(SGRAttributeTag.overline) { SGRToggle{.overline, true} }
		i32(SGRAttributeTag.reset_overline) { SGRToggle{.overline, false} }
		i32(SGRAttributeTag.underline) { SGRUnderline{unsafe { Underline(value.underline) }} }
		i32(SGRAttributeTag.direct_color_fg) {
			sgr_rgb(.foreground, unsafe { value.direct_color_fg })
		}
		i32(SGRAttributeTag.direct_color_bg) {
			sgr_rgb(.background, unsafe { value.direct_color_bg })
		}
		i32(SGRAttributeTag.underline_color) {
			sgr_rgb(.underline, unsafe { value.underline_color })
		}
		i32(SGRAttributeTag.fg_8), i32(SGRAttributeTag.bright_fg_8), i32(SGRAttributeTag.fg_256) {
			sgr_palette(.foreground, unsafe { value.fg_8 })
		}
		i32(SGRAttributeTag.bg_8), i32(SGRAttributeTag.bright_bg_8), i32(SGRAttributeTag.bg_256) {
			sgr_palette(.background, unsafe { value.bg_8 })
		}
		i32(SGRAttributeTag.underline_color_256) {
			sgr_palette(.underline, unsafe { value.underline_color_256 })
		}
		i32(SGRAttributeTag.reset_fg) { SGRColor{.foreground, DefaultColor{}} }
		i32(SGRAttributeTag.reset_bg) { SGRColor{.background, DefaultColor{}} }
		i32(SGRAttributeTag.reset_underline_color) { SGRColor{.underline, DefaultColor{}} }
		else { none }
	}
}

fn sgr_rgb(target SGRColorTarget, c C.GhosttyColorRgb) SGRAttribute {
	return SGRColor{target, c.to_v()}
}

fn sgr_palette(target SGRColorTarget, index u8) SGRAttribute {
	return SGRColor{target, PaletteColor{index}}
}

// sgr_unknown_from_c copies both borrowed parameter slices of an unknown
// attribute into V-owned memory.
fn sgr_unknown_from_c(u C.GhosttySgrUnknown) SGRUnknown {
	mut fptr := &u16(unsafe { nil })
	flen := C.ghostty_sgr_unknown_full(u, &fptr)
	mut pptr := &u16(unsafe { nil })
	plen := C.ghostty_sgr_unknown_partial(u, &pptr)
	return SGRUnknown{
		full:    u16_slice(fptr, flen)
		partial: u16_slice(pptr, plen)
	}
}

fn u16_slice(ptr &u16, len uint) []u16 {
	mut out := []u16{len: int(len)}
	if len > 0 && !isnil(ptr) {
		unsafe { vmemcpy(out.data, ptr, int(len) * int(sizeof(u16))) }
	}
	return out
}
