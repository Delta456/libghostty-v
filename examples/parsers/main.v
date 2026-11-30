// parsers: libghostty's standalone parsers, which need no Terminal.
//
// The example feeds OSC sequences to an OSCParser, SGR parameters to an
// SGRParser and strings to the Unicode width function, and prints what
// each one understood. A host uses these to inspect sequences or measure
// text without running a terminal.
//
// ```sh
// make run-parsers
// ```
module main

import libghostty { ColorRGB, DefaultColor, OSCParser, PaletteColor, SGRAttribute, SGRColor, SGRParser, SGRReset, SGRToggle, SGRUnderline, SGRUnknown, StyleColor }

// BEL (0x07) is one of the two bytes that can end an OSC sequence.
const bel = u8(0x07)

fn main() {
	osc_parser()!
	sgr_parser()!
	unicode_widths()
}

// osc_parser parses OSC sequences: ESC ] <number> ; <body> BEL.
fn osc_parser() ! {
	println('1. OSC parser: the bytes between ESC ] and BEL')
	mut p := OSCParser.new()!
	defer { p.free() }
	// Keep the body of OSC numbers the parser doesn't know (off by default).
	p.set_unknown_max_bytes(64)!
	for payload in ['0;my window title', '8;id=1;https://example.com', '9999;secret stuff'] {
		p.reset()
		p.feed_string(payload)
		cmd := p.end(bel)
		println('  ESC ] ${payload} BEL')
		println('    command: ${cmd.command_type()}')
		if title := cmd.window_title() {
			println('    title: ${title}')
		}
		if body := cmd.unknown_content() {
			println('    raw body: ${body.bytestr()}')
		}
	}
}

// sgr_parser parses SGR sequences, CSI <parameters> m, which set the text
// style. Each one can hold several attributes.
fn sgr_parser() ! {
	println('\n2. SGR parser: CSI <parameters> m, one attribute per line')
	mut p := SGRParser.new()!
	defer { p.free() }
	// 4:3 is a curly underline and 58:2::0:200:255 its color: colons join
	// the parts of one attribute.
	for text in ['1;31', '38;2;255;128;0', '4:3;58:2::0:200:255', '0'] {
		params, separators := split_sgr(text)
		p.set_params(params, separators)!
		println('  CSI ${text} m')
		for attr in p {
			println('    ${describe(attr)}')
		}
	}
}

// unicode_widths measures strings the way the terminal lays them out.
fn unicode_widths() {
	println('\n3. Unicode widths: how many cells a string takes')
	show_width('漢字')
	show_width('é') // the letter e, then a combining accent
	show_width('👨‍👩‍👧') // three people joined into one family emoji
}

// split_sgr splits SGR parameter text such as '4:3;58:2::0:200:255' into
// numbers and, for each number, the separator after it: ';' starts the
// next attribute, ':' joins the parts of one. An empty number is 0.
fn split_sgr(text string) ([]u16, []u8) {
	mut params := []u16{}
	mut separators := []u8{}
	for attr in text.split(';') {
		parts := attr.split(':')
		for i, part in parts {
			params << part.u16()
			separators << if i == parts.len - 1 { `;` } else { `:` }
		}
	}
	return params, separators
}

// describe says in words what an SGR attribute does.
fn describe(attr SGRAttribute) string {
	return match attr {
		SGRToggle {
			state := if attr.on { 'on' } else { 'off' }
			'${attr.attr} ${state}'
		}
		SGRUnderline { 'underline ${attr.style}' }
		SGRColor { '${attr.target} color ${color_name(attr.color)}' }
		SGRReset { 'reset all attributes' }
		SGRUnknown { 'unknown parameters ${attr.partial}' }
	}
}

// color_name describes a style color.
fn color_name(c StyleColor) string {
	return match c {
		DefaultColor { 'default' }
		PaletteColor { 'palette ${c.index}' }
		ColorRGB { c.hex() }
	}
}

// show_width prints how many codepoints and cells `s` takes.
fn show_width(s string) {
	codepoints := s.runes().len
	cells := libghostty.unicode_string_width(s)
	println('  ${s}: ${codepoints} codepoint(s), ${cells} cell(s)')
}
