module main

import libghostty { Cell, Overscan, RenderState, Row, RowCells, RowID, RowIterator, Selection, Terminal }

struct RowTextCase {
	name  string
	input string
	want  []string
}

// rt_select selects active-area columns x0..x1 of row y.
fn rt_select(mut t Terminal, x0 u16, x1 u16, y u32) ! {
	t.set_selection(Selection{
		start: t.grid_ref(libghostty.point_active(x0, y))!
		end:   t.grid_ref(libghostty.point_active(x1, y))!
	})!
}

fn rt_setup(cols u16, rows u16, input string) (&Terminal, &RenderState, &RowIterator) {
	mut t := Terminal.new(cols: cols, rows: rows) or { panic(err) }
	t.vt_write_string(input)
	mut rs := RenderState.new() or { panic(err) }
	rs.update(t) or { panic(err) }
	mut ri := RowIterator.new() or { panic(err) }
	rs.row_iterator(mut ri) or { panic(err) }
	return t, rs, ri
}

fn test_render_state_row_iterator() {
	mut t, mut rs, mut ri := rt_setup(80, 24, '')
	defer {
		ri.free()
		rs.free()
		t.free()
	}
	mut count := 0
	for ri.next() {
		count++
	}
	assert count == 24
	ri.free()
	ri.free() // idempotent
}

fn test_render_state_row_iterator_dirty() {
	mut t, mut rs, mut ri := rt_setup(80, 24, '')
	defer {
		ri.free()
		rs.free()
		t.free()
	}
	// The first row after the initial update should be dirty.
	assert ri.next()
	assert ri.dirty()!
	// Clear dirty and verify.
	ri.set_dirty(false)!
	assert !ri.dirty()!
}

fn test_render_state_row_iterator_next_dirty() {
	mut t, mut rs, mut ri := rt_setup(80, 24, '')
	defer {
		ri.free()
		rs.free()
		t.free()
	}
	for want in u16(0) .. 24 {
		got := ri.next_dirty() or { panic('expected dirty row ${want}') }
		assert got == want
	}
	assert ri.next_dirty() == none

	rs.clean()!
	t.vt_write_string('x')
	rs.update(t)!
	rs.row_iterator(mut ri)!
	assert ri.next_dirty() or { 99 } == 0
	assert ri.next_dirty() == none
}

fn test_render_state_row_iterator_raw_row() {
	mut t, mut rs, mut ri := rt_setup(80, 24, 'hello')
	defer {
		ri.free()
		rs.free()
		t.free()
	}
	assert ri.next()
	row := ri.raw_row()!
	// The first row should not be wrapped.
	assert !Row{u64(row)}.wrap()!
}

fn test_render_state_row_iterator_cells_raw() {
	mut t, mut rs, mut ri := rt_setup(8, 2, 'hello')
	defer {
		ri.free()
		rs.free()
		t.free()
	}
	assert ri.next()
	cells := ri.cells_raw()!
	assert cells.len == 8
	assert Cell{u64(cells[0])}.codepoint()! == `h`

	// The bulk view matches the per-cell raw values.
	mut rc := RowCells.new()!
	defer { rc.free() }
	ri.cells(mut rc)!
	rc.select_col(4)!
	assert rc.raw_cell()! == cells[4]
}

fn test_render_state_row_iterator_selection() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string('hello')
	rt_select(mut t, 1, 3, 0)!
	mut rs := RenderState.new()!
	defer { rs.free() }
	rs.update(t)!
	mut ri := RowIterator.new()!
	defer { ri.free() }
	rs.row_iterator(mut ri)!

	assert ri.next()
	sel := ri.selection() or { panic('expected row selection') }
	assert sel.start_x == 1 && sel.end_x == 3

	assert ri.next()
	assert ri.selection() == none
}

fn test_render_state_overscan_and_row_identity() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	t.set_scrollback_max_lines(100)!
	t.vt_write_string('zero\r\none\r\ntwo\r\nthree\r\nfour\r\nfive\r\nsix')
	mut rs := RenderState.new()!
	defer { rs.free() }
	mut ri := RowIterator.new()!
	defer { ri.free() }

	request := Overscan{
		above: 1
		below: 1
	}
	assert rs.overscan_request()! == Overscan{}
	rs.set_overscan(request)!
	assert rs.overscan_request()! == request

	read := fn [mut t, mut rs, mut ri] (want Overscan) map[i32]RowID {
		rs.update(t) or { panic(err) }
		assert rs.row_count() or { 0 } == 3
		assert rs.overscan() or { panic(err) } == want
		rs.row_iterator(mut ri) or { panic(err) }
		mut ids := map[i32]RowID{}
		mut seen := map[string]bool{}
		for ri.next() {
			y := ri.viewport_y() or { panic(err) }
			assert y == i32(ids.len) - i32(want.above)
			id := ri.id() or { panic(err) }
			assert id.is_valid()
			assert id.str() !in seen
			seen[id.str()] = true
			ids[y] = id
		}
		assert ids.len == 3 + int(want.above) + int(want.below)
		return ids
	}

	read(Overscan{ above: 1 }) // No rows below the active viewport.
	t.scroll_viewport_row(1)!
	before := read(request)
	t.scroll_viewport_row(2)!
	after := read(request)
	assert before[1] == after[0]
	assert before[2] == after[1]

	// Dirty iteration returns capture indices, while viewport_y includes overscan.
	rs.row_iterator(mut ri)!
	for i in u16(0) .. 5 {
		index := ri.next_dirty() or { panic('expected dirty row ${i}') }
		assert index == i
		assert ri.viewport_y()! == i32(i) - 1
	}
	assert ri.next_dirty() == none

	t.scroll_viewport_top()!
	read(Overscan{ below: 1 }) // No rows above the first scrollback row.
	rs.set_overscan(Overscan{})!
	// Changing the request does not change the captured snapshot.
	assert rs.overscan()! == Overscan{
		below: 1
	}
	read(Overscan{})

	// reset_overscan restores the default request.
	rs.set_overscan(request)!
	rs.reset_overscan()!
	assert rs.overscan_request()! == Overscan{}
}

// row_texts writes input to a terminal of the given size and returns the
// result of append_text for every row. Each row is appended to a copy of
// dst, so a dst with little or no capacity exercises the growth path and a
// dst with existing content checks that it is kept.
fn row_texts(cols u16, rows u16, input string, dst []u8, cap int) []string {
	mut t, mut rs, mut ri := rt_setup(cols, rows, input)
	defer {
		ri.free()
		rs.free()
		t.free()
	}
	mut rc := RowCells.new() or { panic(err) }
	defer { rc.free() }
	mut texts := []string{}
	for ri.next() {
		mut buf := []u8{cap: cap}
		buf << dst
		ri.append_text(mut buf, mut rc) or { panic(err) }
		texts << buf.bytestr()
		// text() is the string form of the same thing.
		assert ri.text(mut rc) or { panic(err) } == buf[dst.len..].bytestr()
	}
	return texts
}

fn test_render_state_row_iterator_append_text() {
	cases := [
		RowTextCase{'plain', 'hello world\r\nsecond', ['hello world', 'second', '']},
		// Moving the cursor forward skips cells; those empty cells become spaces.
		RowTextCase{'empty cells between text', 'a\x1b[5Gb', ['a   b', '', '']},
		// Spaces the program printed are text, so they are kept.
		RowTextCase{'printed trailing spaces', 'a  ', ['a  ', '', '']},
		// Each wide character covers two cells but appears once.
		RowTextCase{'wide characters', '日本語x', ['日本語x', '', '']},
		// Characters made of several code points are kept whole.
		RowTextCase{'multiple code points', 'é 👩🏽‍💻!', ['é 👩🏽‍💻!', '',
			'']},
		// A wide character that doesn't fit in the last column moves to the
		// next row. The cell it leaves behind produces no text.
		RowTextCase{'wide character at end of row', 'abcdefghijk日', ['abcdefghijk', '日', '']},
	]
	for tc in cases {
		for initial in [0, 1, 3, 256] {
			got := row_texts(12, 3, tc.input, []u8{}, initial)
			assert got == tc.want, '${tc.name} (cap ${initial})'
		}
	}
}

fn test_render_state_row_iterator_append_text_keeps_prefix() {
	got := row_texts(12, 1, 'abc', '> '.bytes(), 0)
	assert got[0] == '> abc'
}

fn test_render_state_row_iterator_get_multi() {
	mut t, mut rs, mut ri := rt_setup(80, 24, 'hi')
	defer {
		ri.free()
		rs.free()
		t.free()
	}
	assert ri.next()
	mut dirty := false
	mut y := i32(-1)
	ri.get_multi([.dirty, .viewport_y], [voidptr(&dirty), &y])!
	assert dirty
	assert y == 0
	if _ := ri.get_multi([.dirty], []) {
		assert false, 'expected an error for mismatched lengths'
	}
}
