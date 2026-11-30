// encode_input: turn input into the bytes a program receives: Ctrl+C the
// classic way and with the Kitty keyboard protocol, a left-button click as
// an SGR mouse report, and a focus report. A V port of ghostty's
// example/c-vt-encode-key and example/c-vt-encode-mouse.
//
// ```sh
// make run-encode-input
// ```
module main

import libghostty { KeyEncoder, KeyEvent, MouseEncoder, MouseEvent }

fn main() {
	keyboard()!
	mouse()!
	focus()!
}

// keyboard encodes Ctrl+C the classic way and with the Kitty keyboard
// protocol, which a program turns on to tell more keys apart.
fn keyboard() ! {
	println('1. Keyboard: the user presses Ctrl+C')
	mut ev := KeyEvent.new(
		action:              .press
		key:                 .key_c
		mods:                libghostty.Mods.ctrl
		unshifted_codepoint: `c`
	)!
	defer { ev.free() }

	mut legacy := KeyEncoder.new()!
	defer { legacy.free() }
	println('   classic terminal: ${readable(legacy.encode(ev)!)}  (the single byte 3)')

	mut kitty := KeyEncoder.new(kitty_flags: libghostty.kitty_key_all)!
	defer { kitty.free() }
	println('   Kitty protocol:   ${readable(kitty.encode(ev)!)}  (key 99 is "c", 5 means Ctrl)')
}

// mouse encodes a click for a program that asked for mouse reports, in the
// SGR format most programs use.
fn mouse() ! {
	println('\n2. Mouse: the user presses the left button at pixel (50, 40)')
	// The encoder needs the cell size to turn pixels into cells: 10x20 here,
	// so the click is on column 6, row 3 (counting from 1).
	mut enc := MouseEncoder.new(
		tracking_mode: .normal
		format:        .sgr
		size:          libghostty.MouseEncoderSize{
			screen_width:  800
			screen_height: 600
			cell_width:    10
			cell_height:   20
		}
	)!
	defer { enc.free() }
	mut ev := MouseEvent.new(
		action:   .press
		button:   .left
		position: libghostty.MousePosition{
			x: 50
			y: 40
		}
	)!
	defer { ev.free() }
	println('   program receives: ${readable(enc.encode(ev)!)}  (button 0 = left, column 6, row 3, M = press)')
}

// focus encodes the report a program gets when the window gains focus, if
// it asked for focus reports.
fn focus() ! {
	println('\n3. Focus: the window gains focus')
	report := libghostty.focus_encode(.gained)!
	println('   program receives: ${readable(report)}  (I = in, O would be out)')
}

// readable shows the bytes a program receives, with ESC and control
// characters spelled out.
fn readable(data []u8) string {
	if data.len == 1 && data[0] < 32 {
		return '^${rune(data[0] + 64)}'
	}
	return data.bytestr().replace('\x1b', 'ESC')
}
