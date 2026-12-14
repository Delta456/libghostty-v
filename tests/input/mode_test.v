module main

import libghostty

fn test_mode_value_ansi() {
	m := libghostty.mode_insert
	assert m.value() == 4
	assert m.ansi()
}

fn test_mode_value_dec() {
	m := libghostty.mode_cursor_visible
	assert m.value() == 25
	assert !m.ansi()
}

fn test_mode_visibility_report() {
	assert libghostty.mode_report_visibility.value() == 2033
	assert !libghostty.mode_report_visibility.ansi()
}

fn test_mode_paste_events() {
	assert libghostty.mode_kitty_paste_events.value() == 5522
	assert !libghostty.mode_kitty_paste_events.ansi()
}

fn test_mode_new_and_report_encode() {
	mode := libghostty.Mode.new(25, false)
	assert mode == libghostty.mode_cursor_visible
	assert libghostty.mode_report_encode(mode, .set)!.bytestr() == '\x1b[?25;1$y'
}

fn test_mode_report_encode_ansi() {
	assert libghostty.mode_report_encode(libghostty.mode_insert, .reset)!.bytestr() == '\x1b[4;2$y'
	assert libghostty.mode_report_encode(libghostty.Mode.new(9999, false), .not_recognized)!.bytestr() == '\x1b[?9999;0$y'
}

fn test_device_constants() {
	assert libghostty.da_conformance_vt220 == 62
	assert libghostty.da_conformance_level_5 == 65
	assert libghostty.da_feature_clipboard == 52
	assert libghostty.da_device_type_vt525 == 65
}

// Mode 9001 is a DEC private mode, and the terminal records it when a
// program turns it on and off.
fn test_mode_win32_input() {
	assert libghostty.mode_win32_input.value() == 9001
	assert !libghostty.mode_win32_input.ansi()

	mut t := libghostty.Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	assert !t.mode(libghostty.mode_win32_input)!
	// A Windows console host writes this when it starts.
	t.vt_write_string('\x1b[?9001h')
	assert t.mode(libghostty.mode_win32_input)!
	t.vt_write_string('\x1b[?9001l')
	assert !t.mode(libghostty.mode_win32_input)!
}

// A terminal restored from a snapshot has mode 9001 as it was saved.
fn test_mode_win32_input_snapshot() {
	for want in [false, true] {
		mut t := libghostty.Terminal.new(cols: 10, rows: 3)!
		if want {
			t.vt_write_string('\x1b[?9001h')
		}
		data := t.snapshot_bytes()!
		t.free()
		mut d := libghostty.SnapshotDecoder.from_bytes(data)!
		mut restored := d.decode()!
		d.free()
		defer { restored.free() }
		assert restored.mode(libghostty.mode_win32_input)! == want
	}
}
