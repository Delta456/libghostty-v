module main

import libghostty { Cell, CellStyle, ColorRGB, RenderState, RowCells, RowIterator, Selection, Terminal }

// CellFixture keeps every object a row-cells test needs alive together.
struct CellFixture {
mut:
	t  &Terminal
	rs &RenderState
	ri &RowIterator
	rc &RowCells
}

fn (mut f CellFixture) free() {
	f.rc.free()
	f.ri.free()
	f.rs.free()
	f.t.free()
}

// cell_fixture writes text to an 80x24 terminal and returns row cells loaded
// with its first row.
fn cell_fixture(text string) CellFixture {
	mut t := Terminal.new(cols: 80, rows: 24) or { panic(err) }
	t.vt_write_string(text)
	mut rs := RenderState.new() or { panic(err) }
	rs.update(t) or { panic(err) }
	mut ri := RowIterator.new() or { panic(err) }
	rs.row_iterator(mut ri) or { panic(err) }
	assert ri.next()
	mut rc := RowCells.new() or { panic(err) }
	ri.cells(mut rc) or { panic(err) }
	return CellFixture{t, rs, ri, rc}
}

fn test_render_state_row_cells() {
	mut f := cell_fixture('hello')
	defer { f.free() }
	mut count := 0
	for f.rc.next() {
		count++
	}
	assert count == 80
}

fn test_render_state_row_cells_select() {
	mut f := cell_fixture('ABCDE')
	defer { f.free() }
	// Select column 2 (should be 'C').
	f.rc.select_col(2)!
	assert f.rc.graphemes()! == [u32(`C`)]
	assert f.rc.graphemes_len()! == 1
	// Out-of-range columns are rejected.
	f.rc.select_col(80) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid_value'
}

fn test_render_state_row_cells_graphemes() {
	mut f := cell_fixture('AB')
	defer { f.free() }
	assert f.rc.next()
	assert f.rc.graphemes()! == [u32(`A`)]
	assert f.rc.graphemes_string()! == 'A'
	assert f.rc.next()
	assert f.rc.graphemes()! == [u32(`B`)]
	// An empty cell has no graphemes.
	assert f.rc.next()
	assert f.rc.graphemes()! == []u32{}
	assert f.rc.graphemes_len()! == 0
	assert f.rc.graphemes_string()! == ''
}

fn test_render_state_row_cells_graphemes_into() {
	mut f := cell_fixture('ABC')
	defer { f.free() }
	// Append 'B' into caller-owned scratch that already has content. This
	// verifies append semantics and reuse of the caller's capacity.
	f.rc.select_col(1)!
	mut scratch := []u32{len: 1, cap: 4}
	scratch[0] = `A`
	base := scratch.data
	f.rc.graphemes_into(mut scratch)!
	assert scratch == [u32(`A`), `B`]
	assert scratch.data == base

	// Empty cells append nothing.
	f.rc.select_col(3)!
	f.rc.graphemes_into(mut scratch)!
	assert scratch == [u32(`A`), `B`]
}

fn test_render_state_row_cells_append_graphemes() {
	mut f := cell_fixture('Aé')
	defer { f.free() }
	mut text := []u8{}
	for x in u16(0) .. 2 {
		f.rc.select_col(x)!
		f.rc.append_graphemes(mut text)!
	}
	assert text.bytestr() == 'Aé'
	// Empty cells append nothing and preserve the existing content.
	f.rc.select_col(2)!
	f.rc.append_graphemes(mut text)!
	assert text.bytestr() == 'Aé'
}

fn test_render_state_row_cells_style() {
	// One bold cell and one default-styled cell.
	mut f := cell_fixture('\x1b[1mX\x1b[0mY')
	defer { f.free() }
	assert f.rc.next()
	assert f.rc.style()!.bold()
	assert f.rc.has_styling()!
	assert f.rc.next()
	assert !f.rc.has_styling()!
	assert f.rc.style()!.is_default()
}

fn test_render_state_row_cells_style_into() {
	// One heavily styled cell and one default-styled cell.
	mut f := cell_fixture('\x1b[1;2;3;4;7;9;38;2;255;0;0;48;2;0;0;255mX\x1b[0mY')
	defer { f.free() }
	assert f.rc.next()
	mut style := CellStyle{}
	f.rc.style_into(mut style)!
	assert style.has_styling
	assert style.has_foreground && style.foreground == ColorRGB{255, 0, 0}
	assert style.has_background && style.background == ColorRGB{0, 0, 255}
	assert style.bold && style.faint && style.italic && style.underline
		&& style.strikethrough && style.inverse
	assert f.rc.render_style()! == style

	assert f.rc.next()
	f.rc.style_into(mut style)!
	assert !style.has_styling
	assert !style.has_foreground && !style.has_background
	assert !(style.bold || style.faint || style.italic || style.underline
		|| style.strikethrough || style.inverse)
}

fn test_render_state_row_cells_selected() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string('hello')
	t.set_selection(Selection{
		start: t.grid_ref(libghostty.point_active(1, 0))!
		end:   t.grid_ref(libghostty.point_active(3, 0))!
	})!

	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!
	mut ri := RowIterator.new()!
	defer { ri.free() }
	rs.row_iterator(mut ri)!
	assert ri.next()
	mut rc := RowCells.new()!
	defer { rc.free() }
	ri.cells(mut rc)!
	for x in u16(0) .. 5 {
		rc.select_col(x)!
		assert rc.selected()! == (x >= 1 && x <= 3), 'cell ${x}'
	}
}

fn test_render_state_row_cells_colors() {
	// Text with explicit fg/bg colors (SGR 38;2;R;G;B and 48;2;R;G;B).
	mut f := cell_fixture('\x1b[38;2;255;0;0;48;2;0;0;255mX')
	defer { f.free() }
	assert f.rc.next()
	assert f.rc.fg_color() or { panic('expected fg') } == ColorRGB{255, 0, 0}
	assert f.rc.bg_color() or { panic('expected bg') } == ColorRGB{0, 0, 255}

	// An empty, unstyled cell has no colors of its own.
	assert f.rc.next()
	assert f.rc.fg_color() == none
	assert f.rc.bg_color() == none
	// style_into must treat the missing colors as absent, not as an error.
	style := f.rc.render_style()!
	assert !style.has_foreground && !style.has_background
}

// graphemes_into covers each outcome of filling a GhosttyCodepointBuffer:
// enough room, no room, and too little room for a multi-codepoint cluster.
fn test_render_state_row_cells_graphemes_into_capacity() {
	// "e" with two combining marks forms one cell of three codepoints.
	cluster := [u32(`e`), 0x0301, 0x0323]
	mut f := cell_fixture('ẹ́')
	defer { f.free() }
	f.rc.select_col(0)!

	prefix := [u32(`A`), `B`]
	mut want := prefix.clone()
	want << cluster

	for extra, reused in {
		0: false
		2: false
		3: true
		8: true
	} {
		mut dst := []u32{cap: prefix.len + extra}
		dst << prefix
		base := dst.data
		f.rc.graphemes_into(mut dst)!
		assert dst == want, 'extra ${extra}'
		assert (dst.data == base) == reused, 'extra ${extra}'
	}

	// An empty array has no room at all, which still has to size and fill.
	assert f.rc.graphemes()! == cluster
	assert f.rc.graphemes_len()! == 3
}

// style_into checks each attribute against the right bit, one at a time.
fn test_render_state_row_cells_style_into_attributes() {
	cases := {
		'\x1b[1m':   CellStyle{
			bold: true
		}
		'\x1b[2m':   CellStyle{
			faint: true
		}
		'\x1b[3m':   CellStyle{
			italic: true
		}
		'\x1b[4m':   CellStyle{
			underline: true
		}
		'\x1b[4:3m': CellStyle{
			underline: true
		}
		'\x1b[7m':   CellStyle{
			inverse: true
		}
		'\x1b[9m':   CellStyle{
			strikethrough: true
		}
	}
	for sgr, w in cases {
		mut f := cell_fixture(sgr + 'X')
		f.rc.select_col(0)!
		got := f.rc.render_style()!
		mut want := w
		want.has_styling = true
		assert got == want, sgr
		f.free()
	}
}

fn test_render_state_row_cells_get_multi_and_raw() {
	mut f := cell_fixture('\x1b[1mQ')
	defer { f.free() }
	assert f.rc.next()
	mut n := u32(0)
	mut styled := false
	f.rc.get_multi([.graphemes_len, .has_styling], [voidptr(&n), &styled])!
	assert n == 1
	assert styled
	if _ := f.rc.get_multi([.raw], []) {
		assert false, 'expected an error for mismatched lengths'
	}
	assert Cell{u64(f.rc.raw_cell()!)}.codepoint()! == `Q`
	f.rc.free()
	f.rc.free() // idempotent
}
