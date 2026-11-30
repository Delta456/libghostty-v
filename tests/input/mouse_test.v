module main

import libghostty { MouseAction, MouseButton, MouseEncoder, MouseEncoderSize, MouseEvent, MouseFormat, MousePosition, MouseTrackingMode, Terminal }

// test_encoder_size is the encoder size used by the track-last-cell tests:
// an 80x24 grid of 8x16 pixel cells, the same size as the terminal those
// tests create. Cell (3,2) covers x from 16 to 23 and y from 16 to 31.
const test_encoder_size = MouseEncoderSize{
	screen_width:  640
	screen_height: 384
	cell_width:    8
	cell_height:   16
}

struct ClickStep {
	action     MouseAction
	has_button bool
	held       bool
	pos        MousePosition
}

// TrackFixture is a terminal reporting all motion (mode 1003) in SGR format
// (mode 1006), an encoder with track-last-cell on, and an event.
struct TrackFixture {
mut:
	term &Terminal
	enc  &MouseEncoder
	ev   &MouseEvent
}

fn (mut f TrackFixture) free() {
	f.ev.free()
	f.enc.free()
	f.term.free()
}

// sync copies the terminal's mouse settings and the given size into the
// encoder. Many hosts do this before every event, whether or not anything
// has changed.
fn (mut f TrackFixture) sync(size MouseEncoderSize) ! {
	f.enc.set_from_terminal(f.term)!
	f.enc.set_size(size)!
}

// hover turns the event into a motion event with no button held at (x, y).
fn (mut f TrackFixture) hover(x f32, y f32) ! {
	f.ev.set_action(.motion)!
	f.ev.clear_button()!
	f.ev.set_position(x: x, y: y)!
}

fn (mut f TrackFixture) encode() !string {
	return f.enc.encode_string(f.ev)!
}

fn test_mouse_event_new_free() {
	mut ev := MouseEvent.new()!
	ev.free()
	ev.free()
}

fn test_mouse_event_action() {
	mut ev := MouseEvent.new()!
	defer { ev.free() }
	ev.set_action(.press)!
	assert ev.action() == .press
	ev.set_action(.release)!
	assert ev.action() == .release
	ev.set_action(.motion)!
	assert ev.action() == .motion
}

fn test_mouse_event_button() {
	mut ev := MouseEvent.new()!
	defer { ev.free() }
	ev.set_button(.left)!
	btn := ev.button() or { panic('expected button to be set') }
	assert btn == .left
	ev.clear_button()!
	assert ev.button() == none
}

fn test_mouse_event_mods() {
	mut ev := MouseEvent.new()!
	defer { ev.free() }
	ev.set_mods(libghostty.Mods.ctrl | .shift)!
	assert ev.mods() == libghostty.Mods.ctrl | .shift
}

fn test_mouse_event_position() {
	mut ev := MouseEvent.new()!
	defer { ev.free() }
	pos := MousePosition{
		x: 10.5
		y: 20.75
	}
	ev.set_position(pos)!
	got := ev.position()
	assert got.x == pos.x && got.y == pos.y
}

fn test_mouse_event_config() {
	mut ev := MouseEvent.new(
		action:   .release
		button:   .middle
		mods:     libghostty.Mods.alt
		position: MousePosition{1, 2}
	)!
	defer { ev.free() }
	assert ev.action() == .release
	assert ev.button()? == .middle
	assert ev.mods() == libghostty.Mods.alt
	assert ev.position() == MousePosition{1, 2}
}

fn test_mouse_button_string() {
	assert MouseButton.left.str() == 'left'
	assert MouseButton.four.str() == 'four'
	assert libghostty.parse_mouse_button('eleven')! == .eleven
	if _ := libghostty.parse_mouse_button('twelve') {
		assert false
	} else {
		assert err.msg().contains('twelve')
	}
}

fn test_mouse_encoder_new_free() {
	mut enc := MouseEncoder.new()!
	enc.free()
	enc.free()
}

fn test_mouse_encoder_encode_normal_sgr() {
	mut enc := MouseEncoder.new()!
	defer { enc.free() }
	enc.set_tracking_mode(.normal)!
	enc.set_format(.sgr)!
	enc.set_size(screen_width: 640, screen_height: 480, cell_width: 8, cell_height: 16)!
	mut ev := MouseEvent.new()!
	defer { ev.free() }
	// Left button press at cell (1,1): position (0,0) in pixels.
	ev.set_action(.press)!
	ev.set_button(.left)!
	ev.set_position(x: 0, y: 0)!
	assert enc.encode_string(ev)! == '\x1b[<0;1;1M'
}

fn test_mouse_encoder_config() {
	mut enc := MouseEncoder.new(
		tracking_mode: .normal
		format:        .sgr
		size:          MouseEncoderSize{
			screen_width:  800
			screen_height: 600
			cell_width:    10
			cell_height:   20
		}
	)!
	defer { enc.free() }
	mut ev := MouseEvent.new(action: .press, button: .left, position: MousePosition{50, 40})!
	defer { ev.free() }
	assert enc.encode_string(ev)! == '\x1b[<0;6;3M'
}

fn test_mouse_encoder_tracking_none_is_empty() {
	mut enc := MouseEncoder.new(tracking_mode: .none, format: .sgr)!
	defer { enc.free() }
	mut ev := MouseEvent.new(action: .press, button: .left)!
	defer { ev.free() }
	assert enc.encode(ev)!.len == 0
}

fn test_mouse_encoder_reset() {
	mut enc := MouseEncoder.new()!
	defer { enc.free() }
	enc.reset()!
}

fn test_mouse_encoder_set_from_terminal() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut enc := MouseEncoder.new()!
	defer { enc.free() }
	enc.set_from_terminal(t)!
}

// Setters report what libghostty rejects and leave the event unchanged.
fn test_mouse_event_setter_errors() {
	mut ev := MouseEvent.new()!
	defer { ev.free() }
	ev.set_action(.release)!
	bad := i32(99)
	if _ := ev.set_action(unsafe { MouseAction(bad) }) {
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	assert ev.action() == .release
	if _ := ev.set_button(unsafe { MouseButton(bad) }) {
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
}

// Having no button is reported as `none` rather than an error (C reports it
// with GHOSTTY_NO_VALUE).
fn test_mouse_event_button_no_value() {
	mut ev := MouseEvent.new()!
	defer { ev.free() }
	assert ev.button() == none, 'expected a new event to have no button'
	ev.set_button(.right)!
	assert ev.button()? == .right
	ev.clear_button()!
	assert ev.button() == none, 'expected clear_button to remove the button'
}

fn test_mouse_encoder_setter_errors() {
	mut enc := MouseEncoder.new()!
	defer { enc.free() }
	bad := i32(99)
	if _ := enc.set_tracking_mode(unsafe { MouseTrackingMode(bad) }) {
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	if _ := enc.set_format(unsafe { MouseFormat(bad) }) {
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	enc.set_any_button_pressed(true)!
	enc.set_track_last_cell(true)!
	enc.reset()!
}

fn setup_track_last_cell() !TrackFixture {
	mut term := Terminal.new(cols: 80, rows: 24)!
	term.vt_write_string('\x1b[?1003h\x1b[?1006h')
	mut enc := MouseEncoder.new(track_last_cell: true)!
	ev := MouseEvent.new()!
	return TrackFixture{
		term: term
		enc:  enc
		ev:   ev
	}
}

// Syncing the encoder before each event does not undo track-last-cell when
// nothing has changed: four motion events in one cell produce one report.
fn test_mouse_encoder_track_last_cell_sync_each_event() {
	mut f := setup_track_last_cell()!
	defer { f.free() }
	// Every position is inside cell (3,2).
	positions := [MousePosition{17, 17}, MousePosition{18, 20}, MousePosition{20, 24},
		MousePosition{23, 31}]
	mut got := []string{}
	for pos in positions {
		f.sync(test_encoder_size)!
		f.hover(pos.x, pos.y)!
		out := f.encode()!
		if out != '' {
			got << out
		}
	}
	assert got == ['\x1b[<35;3;2M']
}

// A click where the pointer moves slightly but stays in one cell: a press,
// two drags, a release and two hovers, with the encoder synced before each.
// Only the press and the release should be reported.
fn test_mouse_encoder_track_last_cell_click() {
	mut f := setup_track_last_cell()!
	defer { f.free() }
	steps := [
		ClickStep{.press, true, true, MousePosition{17, 17}},
		ClickStep{.motion, true, true, MousePosition{18, 18}},
		ClickStep{.motion, true, true, MousePosition{19, 19}},
		ClickStep{.release, true, false, MousePosition{19, 19}},
		ClickStep{.motion, false, false, MousePosition{20, 20}},
		ClickStep{.motion, false, false, MousePosition{21, 21}},
	]
	mut got := []string{}
	for s in steps {
		f.sync(test_encoder_size)!
		// set_from_terminal does not set this, so the host sets it per event.
		f.enc.set_any_button_pressed(s.held)!
		f.ev.set_action(s.action)!
		if s.has_button {
			f.ev.set_button(.left)!
		} else {
			f.ev.clear_button()!
		}
		f.ev.set_position(s.pos)!
		out := f.encode()!
		if out != '' {
			got << out
		}
	}
	assert got == ['\x1b[<0;3;2M', '\x1b[<0;3;2m']
}

// When the terminal changes its tracking mode or format, set_from_terminal
// makes the encoder forget the last cell, so the next motion is reported
// even though it is in the same cell.
fn test_mouse_encoder_track_last_cell_terminal_change() {
	// Mode 1002 reports motion only while a button is held. Mode 1015 is the
	// URxvt format, which reports cells (SGR-Pixels would not work here: it
	// reports every motion event regardless of the remembered cell).
	cases := [
		['tracking mode', '\x1b[?1002h', '\x1b[<32;3;2M'],
		['format', '\x1b[?1015h', '\x1b[64;3;2M'],
	]
	for c in cases {
		mut f := setup_track_last_cell()!
		// Use a drag, which every mode in this test reports.
		f.enc.set_any_button_pressed(true)!
		f.ev.set_action(.motion)!
		f.ev.set_button(.left)!

		f.sync(test_encoder_size)!
		f.ev.set_position(x: 17, y: 17)!
		assert f.encode()! == '\x1b[<32;3;2M', c[0]

		f.term.vt_write_string(c[1])
		f.sync(test_encoder_size)!
		f.ev.set_position(x: 18, y: 18)!
		assert f.encode()! == c[2], c[0]
		f.free()
	}
}

// A new size makes the encoder forget the last cell.
fn test_mouse_encoder_track_last_cell_size_change() {
	mut f := setup_track_last_cell()!
	defer { f.free() }
	f.sync(test_encoder_size)!
	f.hover(17, 17)!
	assert f.encode()! == '\x1b[<35;3;2M'

	// Add one column to the screen. The cells are the same size, so (18,18)
	// is still in cell (3,2).
	mut resized := test_encoder_size
	resized.screen_width += test_encoder_size.cell_width
	f.sync(resized)!
	f.hover(18, 18)!
	assert f.encode()! == '\x1b[<35;3;2M', 'expected a report after the size change'
}

// Turning track-last-cell off and on again, or resetting, also forgets.
fn test_mouse_encoder_track_last_cell_reset() {
	mut f := setup_track_last_cell()!
	defer { f.free() }
	f.sync(test_encoder_size)!
	f.hover(17, 17)!
	assert f.encode()! == '\x1b[<35;3;2M'
	f.hover(18, 18)!
	assert f.encode()! == ''
	f.enc.reset()!
	assert f.encode()! == '\x1b[<35;3;2M'
}

fn test_mouse_encoder_rejects_impossible_sizes() {
	mut enc := MouseEncoder.new()!
	defer { enc.free() }
	ok := MouseEncoderSize{
		screen_width:  800
		screen_height: 600
		cell_width:    10
		cell_height:   20
	}
	enc.set_size(ok)!
	for bad in [
		MouseEncoderSize{
			...ok
			cell_width: 0
		},
		MouseEncoderSize{
			...ok
			padding_left:  max_u32
			padding_right: 1
		},
		MouseEncoderSize{
			...ok
			screen_width: 655360 // 65536 cells of 10 px
		},
	] {
		enc.set_size(bad) or {
			assert libghostty.is_result(err, .invalid_value)
			continue
		}
		assert false, 'size ${bad} should be rejected'
	}
}
