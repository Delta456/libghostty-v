module main

import libghostty { ColorRGB, DefaultColor, PaletteColor, SGRAttribute, SGRColor, SGRParser, SGRReset, SGRToggle, SGRUnderline, SGRUnknown, StyleColor }

// parse_all returns every attribute of an SGR parameter list.
fn parse_all(params []u16, separators []u8) ![]SGRAttribute {
	mut p := SGRParser.new()!
	defer { p.free() }
	p.set_params(params, separators)!
	mut out := []SGRAttribute{}
	for attr in p {
		out << attr
	}
	return out
}

fn test_sgr_parser() {
	mut p := SGRParser.new()!
	defer { p.free() }

	p.set_params([u16(1), 31], [])!
	assert p.next()? == SGRAttribute(SGRToggle{.bold, true})
	assert p.next()? == SGRAttribute(SGRColor{.foreground, StyleColor(PaletteColor{1})})
	assert p.next() == none

	p.reset()
	assert p.next()? == SGRAttribute(SGRToggle{.bold, true})
}

fn test_sgr_toggles() {
	got := parse_all([u16(1), 22, 2, 3, 23, 5, 25, 7, 27, 8, 28, 9, 29, 53, 55], [])!
	assert got == [
		SGRAttribute(SGRToggle{.bold, true}),
		SGRToggle{.bold, false},
		SGRToggle{.faint, true},
		SGRToggle{.italic, true},
		SGRToggle{.italic, false},
		SGRToggle{.blink, true},
		SGRToggle{.blink, false},
		SGRToggle{.inverse, true},
		SGRToggle{.inverse, false},
		SGRToggle{.invisible, true},
		SGRToggle{.invisible, false},
		SGRToggle{.strikethrough, true},
		SGRToggle{.strikethrough, false},
		SGRToggle{.overline, true},
		SGRToggle{.overline, false},
	]
}

fn test_sgr_colors() {
	got := parse_all([u16(31), 91, 41, 101, 38, 5, 200, 38, 2, 10, 20, 30, 48, 2, 1, 2, 3, 39,
		49, 59], [])!
	assert got == [
		SGRAttribute(SGRColor{.foreground, StyleColor(PaletteColor{1})}),
		SGRColor{.foreground, StyleColor(PaletteColor{9})}, // bright: absolute index
		SGRColor{.background, StyleColor(PaletteColor{1})},
		SGRColor{.background, StyleColor(PaletteColor{9})},
		SGRColor{.foreground, StyleColor(PaletteColor{200})},
		SGRColor{.foreground, StyleColor(ColorRGB{10, 20, 30})},
		SGRColor{.background, StyleColor(ColorRGB{1, 2, 3})},
		SGRColor{.foreground, StyleColor(DefaultColor{})},
		SGRColor{.background, StyleColor(DefaultColor{})},
		SGRColor{.underline, StyleColor(DefaultColor{})},
	]
}

fn test_sgr_underline_and_separators() {
	// 4:3 is a curly underline; 58:5:9 a palette underline color; 24 is off.
	got := parse_all([u16(4), 3, 58, 5, 9, 1, 24], [u8(`:`), `;`, `:`, `:`, `;`, `;`, `;`])!
	assert got == [
		SGRAttribute(SGRUnderline{.curly}),
		SGRColor{.underline, StyleColor(PaletteColor{9})},
		SGRToggle{.bold, true},
		SGRUnderline{.none},
	]
}

fn test_sgr_unknown_and_errors() {
	got := parse_all([u16(999)], [])!
	assert got.len == 1
	unk := got[0] as SGRUnknown
	assert unk.full == [u16(999)]

	mut p := SGRParser.new()!
	defer { p.free() }
	if _ := p.set_params([u16(1)], [u8(`;`), `:`]) {
		assert false, 'expected mismatched separators to fail'
	}
}

fn test_sgr_match_is_exhaustive() {
	mut names := []string{}
	for attr in parse_all([u16(1), 4, 31, 999], [])! {
		names << match attr {
			SGRToggle { 'toggle' }
			SGRUnderline { 'underline' }
			SGRColor { 'color' }
			SGRReset { 'reset' }
			SGRUnknown { 'unknown' }
		}
	}
	assert names == ['toggle', 'underline', 'color', 'unknown']
}

fn test_sgr_reset() {
	// SGR 0 and an empty parameter list (`CSI m`) both reset everything.
	assert parse_all([u16(0)], [])! == [SGRAttribute(SGRReset{})]
	assert parse_all([], [])! == [SGRAttribute(SGRReset{})]
	assert parse_all([u16(1), 0, 3], [])! == [SGRAttribute(SGRToggle{.bold, true}), SGRReset{},
		SGRToggle{.italic, true}]
}

fn test_sgr_params_beyond_the_limit_are_rejected() {
	// libghostty can't parse more than sgr_max_params parameters, or a full
	// list whose last separator starts a sub-parameter: set_params refuses
	// them, while a full list is fine.
	mut p := SGRParser.new()!
	defer { p.free() }
	full := []u16{len: libghostty.sgr_max_params}
	p.set_params(full, [])!

	too_many := []u16{len: libghostty.sgr_max_params + 1}
	assert_rejected(mut p, too_many, [])

	mut ends_in_colon := []u8{len: libghostty.sgr_max_params, init: `;`}
	ends_in_colon[ends_in_colon.len - 1] = `:`
	assert_rejected(mut p, full, ends_in_colon)
}

// assert_rejected checks that set_params refuses `params` with `.invalid_value`.
fn assert_rejected(mut p SGRParser, params []u16, seps []u8) {
	p.set_params(params, seps) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, '${params.len} params should be rejected'
}
