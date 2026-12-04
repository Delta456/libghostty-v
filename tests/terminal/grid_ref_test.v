module main

import libghostty { CellsView, ColorRGB, GridRef, StyleColor, Terminal }

// TrackErrors collects what went wrong in a callback, through a reference.
struct TrackErrors {
mut:
	msgs []string
}

fn test_grid_ref_hyperlink_uri_and_point_from_grid_ref() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	// OSC 8 starts a hyperlink, prints one cell, then ends the hyperlink.
	t.vt_write_string('\x1b]8;;https://example.com\x1b\\A\x1b]8;;\x1b\\')

	r := t.grid_ref(libghostty.point_active(0, 0))!
	assert r.is_valid()
	assert r.hyperlink_uri()! == 'https://example.com'
	assert r.cell()!.has_hyperlink()!
	assert r.row()!.hyperlink()!

	p := t.point_from_grid_ref(r, .active)!
	assert p == libghostty.point_active(0, 0)

	empty := t.grid_ref(libghostty.point_active(1, 0))!
	// A cell without a hyperlink has an empty URI, not an error.
	assert empty.hyperlink_uri()! == ''
	assert !empty.cell()!.has_hyperlink()!
}

fn test_grid_ref_long_hyperlink_uri() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	uri := 'https://example.com/' + 'x'.repeat(500)
	t.vt_write_string('\x1b]8;;${uri}\x1b\\A\x1b]8;;\x1b\\')
	r := t.grid_ref(libghostty.point_active(0, 0))!
	assert r.hyperlink_uri()! == uri
}

fn test_terminal_point_from_grid_ref_no_value() {
	mut t := Terminal.new(cols: 8, rows: 3)!
	defer { t.free() }
	t.vt_write_string('alpha\r\nbravo\r\ncharlie\r\ndelta')

	r := t.grid_ref(libghostty.point_history(0, 0))!
	assert r.cell()!.codepoint()! == `a`
	t.point_from_grid_ref(r, .active) or {
		assert libghostty.is_result(err, .no_value)
		return
	}
	assert false, 'expected no_value'
}

fn test_terminal_grid_ref_out_of_bounds() {
	mut t := Terminal.new(cols: 8, rows: 3)!
	defer { t.free() }
	t.grid_ref(libghostty.point_active(0, 99)) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid_value'
}

fn test_zero_grid_ref_is_invalid() {
	r := GridRef{}
	assert !r.is_valid()
	if _ := r.cell() {
		assert false, 'expected invalid_value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	if _ := r.row() {
		assert false, 'expected invalid_value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	if _ := r.style() {
		assert false, 'expected invalid_value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	if _ := r.graphemes() {
		assert false, 'expected invalid_value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	// An invalid reference is an error, not "no hyperlink".
	if _ := r.hyperlink_uri() {
		assert false, 'expected invalid_value'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
}

fn test_grid_ref_cell_and_row_get_multi() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	// Twelve bold characters on a ten column screen: the first row is
	// styled and soft wraps into the second.
	t.vt_write_string('\x1b[1mABCDEFGHIJKL')

	r := t.grid_ref(libghostty.point_active(0, 0))!
	cell := r.cell()!
	mut cp := u32(0)
	mut has_text := false
	mut has_styling := false
	cell.get_multi([.codepoint, .has_text, .has_styling], [voidptr(&cp), &has_text, &has_styling])!
	assert cp == `A`
	assert has_text
	assert has_styling

	row := r.row()!
	mut wrap := false
	mut styled := false
	row.get_multi([.wrap, .styled], [voidptr(&wrap), &styled])!
	assert wrap
	assert styled

	row2 := t.grid_ref(libghostty.point_active(0, 1))!.row()!
	assert row2.wrap_continuation()!
	assert !row2.wrap()!

	cell.get_multi([.codepoint], []) or {
		assert err.msg().contains('same length')
		return
	}
	assert false
}

fn test_grid_ref_style() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	t.vt_write_string('\x1b[1;3;31;48;2;10;20;30mX\x1b[0mY')

	r := t.grid_ref(libghostty.point_active(0, 0))!
	s := r.style()!
	assert s.bold()
	assert s.italic()
	assert !s.is_default()
	assert s.fg_color() == StyleColor(libghostty.PaletteColor{1})
	bg := s.bg_color()
	match bg {
		ColorRGB {
			assert bg == ColorRGB{10, 20, 30}
		}
		else {
			assert false, 'expected an RGB background'
		}
	}
	c := r.cell()!
	assert c.has_styling()!
	assert c.style_id()! != 0

	plain := t.grid_ref(libghostty.point_active(1, 0))!
	assert plain.style()!.is_default()
	assert !plain.cell()!.has_styling()!
	assert plain.cell()!.style_id()! == 0
}

fn test_cell_wide_and_graphemes() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	// A wide CJK character, then "e" + combining acute accent.
	t.vt_write_string('中é')

	wide := t.grid_ref(libghostty.point_active(0, 0))!
	assert wide.cell()!.wide()! == .wide
	assert wide.cell()!.codepoint()! == 0x4e2d
	assert wide.graphemes()! == [u32(0x4e2d)]
	assert t.grid_ref(libghostty.point_active(1, 0))!.cell()!.wide()! == .spacer_tail

	g := t.grid_ref(libghostty.point_active(2, 0))!
	gc := g.cell()!
	assert gc.wide()! == .narrow
	assert gc.content_tag()! == .codepoint_grapheme
	assert g.graphemes()! == [u32(`e`), 0x301]
	assert g.text()! == 'é'
	assert g.row()!.grapheme()!

	empty := t.grid_ref(libghostty.point_active(5, 0))!
	assert empty.graphemes()!.len == 0
	assert empty.text()! == ''
	ec := empty.cell()!
	assert !ec.has_text()!
	assert ec.codepoint()! == 0
	assert ec.content_tag()! == .codepoint
}

fn test_cell_bg_color_only() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	// Erasing with a background color set produces bg-color-only cells.
	t.vt_write_string('\x1b[44m\x1b[2K\r\n\x1b[48;2;1;2;3m\x1b[2K')

	c := t.grid_ref(libghostty.point_active(3, 0))!.cell()!
	assert !c.has_text()!
	assert c.content_tag()! == .bg_color_palette
	assert c.color_palette()! == 4

	c2 := t.grid_ref(libghostty.point_active(3, 1))!.cell()!
	assert c2.content_tag()! == .bg_color_rgb
	assert c2.color_rgb()! == ColorRGB{1, 2, 3}
}

fn test_cell_protected_and_semantic() {
	mut t := Terminal.new(cols: 20, rows: 3)!
	defer { t.free() }
	// DECSCA 1 protects subsequent characters.
	t.vt_write_string('\x1b[1"qP\x1b[0"qU')
	assert t.grid_ref(libghostty.point_active(0, 0))!.cell()!.protected()!
	assert !t.grid_ref(libghostty.point_active(1, 0))!.cell()!.protected()!

	// OSC 133: prompt start, prompt text, input start, input text.
	t.vt_write_string('\r\n\x1b]133;A\x07$ \x1b]133;B\x07ls')
	assert t.grid_ref(libghostty.point_active(0, 1))!.cell()!.semantic()! == .prompt
	assert t.grid_ref(libghostty.point_active(2, 1))!.cell()!.semantic()! == .input
	assert t.grid_ref(libghostty.point_active(0, 0))!.cell()!.semantic()! == .output
	assert t.grid_ref(libghostty.point_active(0, 1))!.row()!.semantic()! == .prompt
	assert t.grid_ref(libghostty.point_active(0, 0))!.row()!.semantic()! == .none
}

fn test_row_flags() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	t.vt_write_string('abc')
	row := t.grid_ref(libghostty.point_active(0, 0))!.row()!
	assert !row.wrap()!
	assert !row.wrap_continuation()!
	assert !row.grapheme()!
	assert !row.styled()!
	assert !row.hyperlink()!
	assert !row.kitty_virtual_placeholder()!
	row.dirty()!
}

fn test_cell_packed_value_and_cells_view() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	t.vt_write_string('AB')
	a := t.grid_ref(libghostty.point_active(0, 0))!.cell()!
	b := t.grid_ref(libghostty.point_active(1, 0))!.cell()!
	assert a.packed_value() != 0
	assert a.packed_value() != b.packed_value()

	raws := [a.raw, b.raw]
	view := (C.GhosttyCellsView{
		ptr: raws.data
		len: uint(raws.len)
	}).to_v()
	assert view.len() == 2
	assert view.cell(1).codepoint()! == `B`
	cloned := view.clone()
	assert cloned.len == 2
	assert cloned[0].codepoint()! == `A`
	assert CellsView{}.clone().len == 0
}

fn test_grid_ref_screen_and_viewport_points() {
	mut t := Terminal.new(cols: 8, rows: 3)!
	defer { t.free() }
	for i in 0 .. 10 {
		t.vt_write_string('line${i}\r\n')
	}
	// 11 rows total (10 lines + the empty cursor line): 8 in history.
	r := t.grid_ref(libghostty.point_screen(4, 0))!
	assert r.cell()!.codepoint()! == `0`
	assert t.point_from_grid_ref(r, .history)! == libghostty.point_history(4, 0)
	assert t.point_from_grid_ref(r, .screen)! == libghostty.point_screen(4, 0)

	v := t.grid_ref(libghostty.point_viewport(4, 0))!
	assert v.cell()!.codepoint()! == `8`
	assert t.point_from_grid_ref(v, .active)! == libghostty.point_active(4, 0)
}

fn test_track_grid_ref_from_a_callback_works() {
	// Tracking only registers a pin with the terminal, which libghostty
	// allows while a callback runs.
	mut log := &TrackErrors{}
	mut t := Terminal.new(
		cols:    10
		rows:    2
		on_bell: fn [mut log] (mut t Terminal) {
			mut r := t.track_grid_ref(libghostty.point_active(0, 0)) or {
				log.msgs << err.msg()
				return
			}
			if !r.has_value() {
				log.msgs << 'no value'
			}
			r.free()
		}
	)!
	defer { t.free() }
	t.vt_write_string('x\x07')
	assert log.msgs == []string{}
}
