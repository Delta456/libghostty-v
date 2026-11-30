module main

import libghostty { ColorRGB, Style, Terminal, Underline }

fn test_default_style() {
	s := libghostty.default_style()
	assert s.is_default()
	assert s.underline() == .none
	assert s.fg_color().is_default()
}

// style_at_cursor writes `sgr` followed by a character and returns the style
// of that character, so each case exercises the packed C flags end to end.
fn style_at_cursor(sgr string) !Style {
	mut t := Terminal.new(cols: 10, rows: 2)!
	defer { t.free() }
	t.vt_write_string(sgr + 'x')
	return t.grid_ref(libghostty.point_active(0, 0))!.style()!
}

// test_style_flags checks that each attribute reads its own bit: every case
// sets exactly one attribute and requires the others to stay clear.
fn test_style_flags() {
	getters := {
		'bold':          fn (s Style) bool {
			return s.bold()
		}
		'italic':        fn (s Style) bool {
			return s.italic()
		}
		'faint':         fn (s Style) bool {
			return s.faint()
		}
		'blink':         fn (s Style) bool {
			return s.blink()
		}
		'inverse':       fn (s Style) bool {
			return s.inverse()
		}
		'invisible':     fn (s Style) bool {
			return s.invisible()
		}
		'strikethrough': fn (s Style) bool {
			return s.strikethrough()
		}
		'overline':      fn (s Style) bool {
			return s.overline()
		}
	}
	sequences := {
		'bold':          '\x1b[1m'
		'faint':         '\x1b[2m'
		'italic':        '\x1b[3m'
		'blink':         '\x1b[5m'
		'inverse':       '\x1b[7m'
		'invisible':     '\x1b[8m'
		'strikethrough': '\x1b[9m'
		'overline':      '\x1b[53m'
	}
	for name, sgr in sequences {
		s := style_at_cursor(sgr)!
		for other, get in getters {
			assert get(s) == (other == name), '${name}: ${other}'
		}
		assert s.underline() == .none, name
		assert !s.is_default(), name
	}
}

// test_style_underline checks that every underline style survives the shift
// out of the packed flags without disturbing the neighbouring attributes.
fn test_style_underline() {
	cases := {
		'\x1b[4:1m': Underline.single
		'\x1b[4:2m': .double
		'\x1b[4:3m': .curly
		'\x1b[4:4m': .dotted
		'\x1b[4:5m': .dashed
	}
	for sgr, want in cases {
		s := style_at_cursor(sgr)!
		assert s.underline() == want
		assert !s.bold() && !s.overline(), 'underline leaked into the attribute flags'
	}
	// The highest flag and the underline bits sit next to each other.
	s := style_at_cursor('\x1b[53;4:5m')!
	assert s.overline()
	assert s.underline() == .dashed
	assert s.flags() & libghostty.style_flag_overline != 0
}

// test_style_colors checks the three-byte color value of the frozen layout.
fn test_style_colors() {
	s := style_at_cursor('\x1b[38;5;42;48;2;10;20;30;58;2;1;2;3m')!
	assert s.fg_color() == libghostty.StyleColor(libghostty.PaletteColor{42})
	assert s.bg_color() == libghostty.StyleColor(ColorRGB{10, 20, 30})
	assert s.underline_color() == libghostty.StyleColor(ColorRGB{1, 2, 3})
	// resolve looks palette colors up and falls back to the default.
	palette := libghostty.default_palette()
	assert s.fg_color().resolve(palette, ColorRGB{}) == palette[42]
	assert s.bg_color().resolve(palette, ColorRGB{}) == ColorRGB{10, 20, 30}
	assert libghostty.default_style().fg_color().resolve(palette, ColorRGB{9, 9, 9}) == ColorRGB{9, 9, 9}
	assert !s.is_default()
}
