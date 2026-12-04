module main

import os
import libghostty { ColorRGB, RenderRow, RenderState, Terminal }

const stale_case_env = 'LIBGHOSTTY_V_STALE_CASE'

// testsuite_begin runs one stale-iteration case instead of the tests when
// the test binary is started again by `stale_case`: the case panics, which
// a test can only see from outside.
fn testsuite_begin() {
	name := os.getenv(stale_case_env)
	if name == '' {
		return
	}
	run_stale_case(name) or {
		eprintln('case failed: ${err}')
		exit(3)
	}
	println('case finished')
	exit(0)
}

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

fn test_row_is_retired_by_an_update() {
	// A row kept across an update must not answer from the replaced snapshot.
	mut t, mut rs := setup('first row')!
	defer {
		rs.free()
		t.free()
	}
	mut rows := rs.rows()!
	row := rows.next() or { panic('no row') }
	assert row.text()! == 'first row'
	t.vt_write_string('\x1b[H\x1b[2Ksecond')
	rs.update(t)!
	row.text() or {
		assert err.msg().contains('no longer current'), err.msg()
		return
	}
	assert false, 'a row answered after the update'
}

fn test_a_stale_iteration_panics() {
	// The control: a cells iteration used right away reads its row.
	fresh := stale_case('fresh')
	assert fresh.exit_code == 0, fresh.output
	assert fresh.output.contains('cells: aaa'), fresh.output
	for name, want in {
		'next_row':          'Cells.next: the row is no longer current'
		'cells_again':       'Cells.next: the row is no longer current'
		'text_again':        'Cells.next: the row is no longer current'
		'update':            'Cells.next: the row is no longer current'
		'rows_after_update': 'Rows.next: the render state was updated'
		'rows_again':        'Rows.next: the render state was updated'
	} {
		res := stale_case(name)
		assert res.exit_code != 0 && res.output.contains(want), '${name}: ${res.output}'
		assert !res.output.contains('cells: '), '${name} read stale cells: ${res.output}'
	}
}

// stale_case runs `run_stale_case(name)` in a new copy of this test binary.
fn stale_case(name string) os.Result {
	os.setenv(stale_case_env, name, true)
	defer {
		os.unsetenv(stale_case_env)
	}
	return os.exec([os.executable()])
}

// run_stale_case keeps a `Cells` or `Rows` iteration past what retires it,
// then advances it. Only 'fresh' leaves it valid.
fn run_stale_case(name string) ! {
	mut t, mut rs := setup('aaa\r\nbbb')!
	mut rows := rs.rows()!
	r0 := rows.next() or { return error('no row') }
	mut c0 := r0.cells()!
	match name {
		'fresh' {}
		'next_row' {
			if _ := rows.next() {}
		}
		'cells_again' {
			_ := r0.cells()!
		}
		'text_again' {
			_ := r0.text()!
		}
		'update' {
			rs.update(t)!
		}
		'rows_after_update' {
			rs.update(t)!
			if _ := rows.next() {}
			return error('Rows.next did not panic')
		}
		'rows_again' {
			_ := rs.rows()!
			if _ := rows.next() {}
			return error('Rows.next did not panic')
		}
		else {
			return error('unknown case ${name}')
		}
	}
	mut text := ''
	for c in c0 {
		text += c.text
	}
	println('cells: ${text}')
}
