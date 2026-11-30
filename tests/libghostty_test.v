module main

// The libghostty module used the way a typical program would: one import
// for everything.
import libghostty

fn test_terminal_and_formatter() {
	mut t := libghostty.Terminal.new(cols: 40, rows: 4)!
	defer { t.free() }
	t.vt_write_string('Hello, \x1b[1;32mworld\x1b[0m!')
	mut f := libghostty.Formatter.new(t)!
	defer { f.free() }
	assert f.format_string()! == 'Hello, world!'
	mut vt := libghostty.Formatter.new(t, format: .vt)!
	defer { vt.free() }
	assert vt.format_string()!.contains('\x1b[')
}

fn test_render_rows_and_cells() {
	mut t := libghostty.Terminal.new(cols: 8, rows: 2)!
	defer { t.free() }
	t.vt_write_string('\x1b[1mhi\x1b[0m')
	mut rs := libghostty.RenderState.new()!
	defer { rs.free() }
	rs.update(t)!
	mut lines := []string{}
	mut bold := []string{}
	for row in rs.rows()! {
		lines << row.text()!
		for cell in row.cells()! {
			if cell.style.bold() {
				bold << cell.text
			}
		}
	}
	assert lines == ['hi', '']
	assert bold == ['h', 'i']
}

fn test_key_encoding() {
	mut t := libghostty.Terminal.new()!
	defer { t.free() }
	mut enc := libghostty.KeyEncoder.new()!
	defer { enc.free() }
	enc.set_from_terminal(t)!
	mut ev := libghostty.KeyEvent.new(action: .press, key: .key_c, mods: .ctrl)!
	defer { ev.free() }
	assert enc.encode(ev)! == [u8(3)] // Ctrl+C
}

fn test_errors() {
	mut t := libghostty.Terminal.new()!
	defer { t.free() }
	t.resize(0, 0, 0, 0) or {
		assert err is libghostty.GhosttyError
		assert libghostty.is_result(err, .invalid_value)
		assert !libghostty.is_result(err, .no_value)
		if err is libghostty.GhosttyError {
			assert err.result == .invalid_value
		}
		return
	}
	assert false, 'resize to 0x0 must fail'
}

fn test_version() {
	assert libghostty.version() != ''
}

// has_ctrl declares its parameter with the module's flag enum, whose
// built-in flag methods must work on it.
fn has_ctrl(m libghostty.Mods) bool {
	return m.has(.ctrl)
}

fn test_shared_types() {
	c := libghostty.parse_color('#ff8000')!
	assert c == libghostty.ColorRGB{255, 128, 0}
	index, color := libghostty.parse_palette_entry('4=#010203')!
	assert index == 4 && color == libghostty.ColorRGB{1, 2, 3}
	mods := libghostty.Mods.ctrl | .shift
	assert mods.has(.ctrl) && libghostty.Mods.empty() == libghostty.Mods.empty()
	assert libghostty.parse_mods('ctrl+shift')! == mods
	assert libghostty.mode_bracketed_paste.value() == 2004
	p := libghostty.point_active(1, 2)
	assert p == libghostty.point_active(1, 2)
	assert libghostty.version().starts_with(libghostty.header_version)
	libghostty.check_library_version()!
	sc := libghostty.StyleColor(libghostty.PaletteColor{3})
	assert sc.str() == 'palette 3'
	assert has_ctrl(mods) && !has_ctrl(.shift)
}
