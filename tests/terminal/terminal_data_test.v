module main

import libghostty { ColorRGB, MouseShape, Palette, Screen, ScreenMemoryUsage, Terminal }

struct ShapeCase {
	input string
	want  MouseShape
}

// Ported from go-libghostty terminal_data_test.go and the terminal part of
// get_multi_test.go. Selection tests that need grid refs are left to the
// grid-ref bindings; only the "no selection" path is covered here.

fn test_terminal_cols_rows() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.cols()! == 80
	assert t.rows()! == 24
	t.resize(120, 40, 8, 16)!
	assert t.cols()! == 120
	assert t.rows()! == 40
}

fn test_terminal_cursor_position() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.cursor_x()! == 0 && t.cursor_y()! == 0
	t.vt_write_string('\x1b[4;6H')
	assert t.cursor_x()! == 5 && t.cursor_y()! == 3
	assert !t.cursor_pending_wrap()!
	assert t.cursor_visible()!
	assert t.active_screen()! == .primary
	t.vt_write_string('\x1b[?1049h')
	assert t.active_screen()! == .alternate
}

fn test_terminal_title() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.set_title('hello')!
	assert t.title()! == 'hello'
	t.vt_write_string('\x1b]2;world\x07')
	assert t.title()! == 'world'
}

fn test_terminal_pwd() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.set_pwd('/home/user')!
	assert t.pwd()! == '/home/user'
}

fn test_terminal_selection_none() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.selection() == none
	t.set_selection(none)!
	assert t.selection() == none
}

fn test_terminal_total_scrollback_rows() {
	mut t := Terminal.new(cols: 80, rows: 24, max_scrollback_lines: 100)!
	defer { t.free() }
	assert t.total_rows()! >= 24
	assert t.scrollback_rows()! == 0
}

fn test_terminal_pixel_dimensions() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.resize(80, 24, 10, 20)!
	assert t.width_px()! == 800
	assert t.height_px()! == 480
}

fn test_terminal_mouse_tracking() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert !t.mouse_tracking()!
	t.vt_write_string('\x1b[?1000h')
	assert t.mouse_tracking()!
}

fn test_terminal_kitty_keyboard_flags() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.kitty_keyboard_flags()! == libghostty.KittyKeyFlags.empty()
	t.vt_write_string('\x1b[>1u')
	assert t.kitty_keyboard_flags()! == libghostty.KittyKeyFlags.disambiguate
}

fn test_terminal_viewport_active() {
	mut t := Terminal.new(cols: 8, rows: 3, max_scrollback_lines: 100)!
	defer { t.free() }
	assert t.viewport_active()!
	t.vt_write_string('alpha\r\nbravo\r\ncharlie\r\ndelta')
	assert t.viewport_active()!
	t.scroll_viewport_top()!
	assert !t.viewport_active()!
	t.scroll_viewport_bottom()!
	assert t.viewport_active()!
}

fn test_terminal_vt_processing_error() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert !t.vt_processing_error()!
}

fn test_terminal_vt_ground() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.vt_ground()!
	t.vt_write_string('\x1b[31')
	assert !t.vt_ground()!
	t.vt_write_string('m')
	assert t.vt_ground()!
}

fn test_terminal_cursor_sgr_style() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.cursor_sgr_style()!.is_default()
	t.vt_write_string('\x1b[1m')
	assert t.cursor_sgr_style()!.bold()
}

fn test_terminal_cursor_at_prompt() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert !t.cursor_at_prompt()!
	t.vt_write_string('\x1b]133;A\x07')
	assert t.cursor_at_prompt()!
	t.vt_write_string('\x1b[?1049h')
	assert !t.cursor_at_prompt()!
}

fn test_terminal_color_round_trip() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.color_foreground() == none
	red := ColorRGB{255, 0, 0}
	t.set_color_foreground(red)!
	assert t.color_foreground()? == red
	assert t.color_foreground_default()? == red
	// An OSC override changes the effective color but not the default.
	t.vt_write_string('\x1b]10;rgb:00/ff/00\x1b\\')
	assert t.color_foreground()? == ColorRGB{0, 255, 0}
	assert t.color_foreground_default()? == red
	t.set_color_foreground(none)!
	t.vt_write_string('\x1b]110\x1b\\')
	assert t.color_foreground() == none
	assert t.color_background_default() == none
	assert t.color_cursor_default() == none
}

fn test_terminal_palette_round_trip() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert t.color_palette()! == libghostty.default_palette()
	mut custom := Palette{}
	for i in 0 .. 256 {
		custom[i] = ColorRGB{u8(i), 0, 0}
	}
	t.set_color_palette(custom)!
	p := t.color_palette()!
	assert p[0] == ColorRGB{0, 0, 0}
	assert p[128] == ColorRGB{128, 0, 0}
	assert t.color_palette_default()![128] == ColorRGB{128, 0, 0}
}

fn test_terminal_mouse_shape() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	cases := [
		ShapeCase{'', .text},
		ShapeCase{'\x1b]22;pointer\a', .pointer},
		ShapeCase{'\x1b]22;crosshair\x1b\\', .crosshair},
		ShapeCase{'\x1b]22;not-a-shape\a', .crosshair},
		// Reset preserves the application-requested shape.
		ShapeCase{'\x1bc', .crosshair},
	]
	for c in cases {
		t.vt_write_string(c.input)
		assert t.mouse_shape()! == c.want, c.input
	}
}

fn test_terminal_memory_usage() {
	mut t := Terminal.new(cols: 80, rows: 24, max_scrollback_lines: 100000)!
	defer { t.free() }
	mut usage := t.memory_usage()!
	assert usage.primary.pages > 0
	assert usage.primary.resident_bytes > 0
	assert usage.primary.virtual_bytes >= usage.primary.resident_bytes
	assert usage.alternate == ScreenMemoryUsage{}

	t.vt_write_string('\x1b[?1049h')
	usage = t.memory_usage()!
	assert usage.alternate.pages > 0
	total := usage.total()
	assert total.pages == usage.primary.pages + usage.alternate.pages
	assert total.resident_bytes == usage.primary.resident_bytes + usage.alternate.resident_bytes
	t.vt_write_string('\x1b[?1049l')

	line := 'x'.repeat(79) + '\r\n'
	for _ in 0 .. 20000 {
		t.vt_write_string(line)
	}
	before := t.memory_usage()!
	t.compress(.full)!
	after := t.memory_usage()!
	if !after.compression_supported {
		assert after.primary.compressed_pages == 0 && after.primary.compressed_bytes == 0
		return
	}
	assert after.primary.compressed_pages > 0
	assert after.primary.compressed_bytes > 0
	assert after.primary.resident_bytes < before.primary.resident_bytes
}

fn test_terminal_get_multi() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string('abc')
	mut cols, mut rows, mut x := u16(0), u16(0), u16(0)
	mut visible := false
	mut screen := i32(-1)
	mut total := uint(0)
	t.get_multi([.cols, .rows, .cursor_x, .cursor_visible, .active_screen, .total_rows],
		[voidptr(&cols), &rows, &x, &visible, &screen, &total])!
	assert cols == 80 && rows == 24 && x == 3
	assert visible
	assert screen == i32(Screen.primary)
	assert total >= 24
	// Empty is a no-op, mismatched lengths are rejected.
	t.get_multi([], [])!
	if _ := t.get_multi([.cols], []) {
		assert false, 'expected length mismatch error'
	}
	// A key that cannot be read reports the C error.
	mut sel := C.GhosttySelection{}
	t.get_multi([.selection], [voidptr(&sel)]) or {
		assert libghostty.is_result(err, .no_value)
		return
	}
	assert false, 'expected no_value'
}
