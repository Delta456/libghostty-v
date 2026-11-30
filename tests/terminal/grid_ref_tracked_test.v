module main

import libghostty { Terminal }

fn test_terminal_track_grid_ref_invalid_point() {
	mut t := Terminal.new(cols: 8, rows: 3)!
	defer { t.free() }
	t.track_grid_ref(libghostty.point_active(0, 99)) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid_value'
}

fn test_tracked_grid_ref() {
	mut t := Terminal.new(cols: 8, rows: 3)!
	defer { t.free() }
	t.vt_write_string('alpha\r\nbravo\r\ncharlie')

	mut tracked := t.track_grid_ref(libghostty.point_active(0, 0))!
	defer { tracked.free() }

	// Force the original first row into scrollback. The tracked reference
	// should continue to point at the same cell.
	t.vt_write_string('\r\ndelta')
	assert tracked.has_value()

	snap := tracked.snapshot()!
	assert snap.cell()!.codepoint()! == `a`
	assert tracked.point(.screen)! == libghostty.point_screen(0, 0)
	assert tracked.point(.history)! == libghostty.point_history(0, 0)
	if _ := tracked.point(.active) {
		assert false, 'expected no_value'
	} else {
		assert libghostty.is_result(err, .no_value)
	}

	t.reset()
	assert !tracked.has_value()
	if _ := tracked.snapshot() {
		assert false, 'expected no_value'
	} else {
		assert libghostty.is_result(err, .no_value)
	}
	if _ := tracked.point(.screen) {
		assert false, 'expected no_value'
	} else {
		assert libghostty.is_result(err, .no_value)
	}

	t.vt_write_string('echo')
	tracked.set(t, libghostty.point_active(0, 0))!
	assert tracked.has_value()
	assert tracked.snapshot()!.cell()!.codepoint()! == `e`

	mut failed := false
	tracked.set(t, libghostty.point_active(0, 99)) or {
		assert libghostty.is_result(err, .invalid_value)
		failed = true
	}
	assert failed
	assert tracked.has_value()
}

fn test_tracked_grid_ref_follows_resize() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	t.vt_write_string('ab\r\ncdXef')
	mut tracked := t.track_grid_ref(libghostty.point_active(2, 1))!
	defer { tracked.free() }
	// Shrinking to 4 columns reflows "cdXef" into "cdXe" + "f".
	t.resize(4, 3, 0, 0)!
	assert tracked.snapshot()!.cell()!.codepoint()! == `X`
	p := tracked.point(.screen)!
	assert p.x == 2
	t.resize(20, 5, 0, 0)!
	assert tracked.snapshot()!.cell()!.codepoint()! == `X`
}

fn test_tracked_grid_ref_free() {
	mut t := Terminal.new(cols: 8, rows: 3)!
	defer { t.free() }
	mut tracked := t.track_grid_ref(libghostty.point_active(0, 0))!
	assert !isnil(tracked.raw())
	tracked.free()
	assert isnil(tracked.raw())
	assert !tracked.has_value()
	// free is idempotent, so it is safe to defer after an explicit free.
	tracked.free()
}

fn test_tracked_grid_ref_after_terminal_free() {
	mut t := Terminal.new(cols: 8, rows: 3)!
	mut tracked := t.track_grid_ref(libghostty.point_active(0, 0))!
	defer { tracked.free() }
	t.free()

	assert !tracked.has_value()
	if _ := tracked.snapshot() {
		assert false, 'expected no_value'
	} else {
		assert libghostty.is_result(err, .no_value)
	}
	if _ := tracked.point(.active) {
		assert false, 'expected no_value'
	} else {
		assert libghostty.is_result(err, .no_value)
	}
}
