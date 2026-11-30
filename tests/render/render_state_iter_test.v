module main

import libghostty { ColorRGB, RenderRow, RenderState, Terminal }

fn setup(input string) !(&Terminal, &RenderState) {
	mut t := Terminal.new(cols: 10, rows: 3)!
	t.vt_write_string(input)
	mut rs := RenderState.new()!
	rs.update(t)!
	return t, rs
}

fn test_rows_and_cells() {
	mut t, mut rs := setup('ab\r\n\x1b[1;31mX\x1b[0m\x1b[48;2;1;2;3mY\x1b[0m')!
	defer {
		rs.free()
		t.free()
	}
	colors := rs.colors()!
	mut texts := []string{}
	mut n := 0
	for row in rs.rows()! {
		assert row.y == n
		texts << row.text()!
		n++
	}
	assert n == 3
	assert texts == ['ab', 'XY', '']

	// Second row: bold red X, then Y on an RGB background.
	mut rows := rs.rows()!
	rows.next() or { panic('no row 0') }
	row1 := rows.next() or { panic('no row 1') }
	mut cells := []libghostty.RenderCell{}
	for cell in row1.cells()! {
		cells << cell
	}
	assert cells.len == 10
	assert cells[0].x == 0 && cells[0].text == 'X'
	assert cells[0].style.bold()
	assert cells[0].fg == colors.palette[1] // palette red, resolved
	assert cells[0].bg == none
	assert cells[1].text == 'Y'
	assert cells[1].fg == colors.foreground // no own color: the default
	bg := cells[1].bg or { panic('Y has a background') }
	assert bg == ColorRGB{1, 2, 3}
	assert cells[2].text == ''
	assert cells[9].x == 9
}

fn test_dirty_rows_and_mark_clean() {
	mut t, mut rs := setup('hello')!
	defer {
		rs.free()
		t.free()
	}
	mut dirty := 0
	for row in rs.rows()! {
		if row.dirty {
			dirty++
			row.mark_clean()!
		}
	}
	assert dirty == 3 // a new render state is entirely dirty
	for row in rs.rows()! {
		assert !row.dirty
	}
	// Writing to the second row makes only that row dirty again.
	t.vt_write_string('\r\nworld')
	rs.update(t)!
	mut now_dirty := []int{}
	for row in rs.rows()! {
		if row.dirty {
			now_dirty << row.y
		}
	}
	assert 1 in now_dirty
	assert 2 !in now_dirty
}

fn test_selected_cells() {
	mut t, mut rs := setup('select me')!
	defer {
		rs.free()
		t.free()
	}
	t.set_selection(libghostty.Selection{
		start: t.grid_ref(libghostty.point_active(0, 0))!
		end:   t.grid_ref(libghostty.point_active(5, 0))!
	})!
	rs.update(t)!
	mut rows := rs.rows()!
	row := rows.next() or { panic('no row') }
	mut sel := []int{}
	for cell in row.cells()! {
		if cell.selected {
			sel << cell.x
		}
	}
	assert sel == [0, 1, 2, 3, 4, 5]
}

fn test_free_with_iterators_and_reuse() {
	mut t, mut rs := setup('x')!
	for _ in 0 .. 3 {
		for row in rs.rows()! {
			for _ in row.cells()! {
			}
		}
	}
	gc_collect()
	rs.free()
	rs.free() // idempotent, also frees the internal iterators once
	t.free()
}

fn test_a_row_is_usable_only_while_current() {
	mut t, mut rs := setup('aaa\r\nbbb\r\nccc')!
	defer {
		rs.free()
		t.free()
	}
	mut kept := []RenderRow{}
	for row in rs.rows()! {
		assert row.text()! == ['aaa', 'bbb', 'ccc'][row.y]
		kept << row
	}
	// Once the loop has moved on, an old row refuses instead of answering
	// for whichever row the shared iterator is on.
	for row in kept {
		row.text() or {
			assert err.msg().contains('no longer current')
			continue
		}
		assert false, 'row ${row.y} should no longer be usable'
	}
	// A new iteration's rows work again.
	mut texts := []string{}
	for row in rs.rows()! {
		texts << row.text()!
	}
	assert texts == ['aaa', 'bbb', 'ccc']
}
