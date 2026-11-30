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
