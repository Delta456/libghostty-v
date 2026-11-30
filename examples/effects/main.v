// effects: the callbacks a terminal runs while it processes a program's
// output: replies to the pty, the bell, title changes, clipboard access and
// sequences libghostty doesn't implement. A V port of ghostty's
// example/c-vt-effects.
//
// ```sh
// make run-effects
// ```
module main

import libghostty { Terminal }

// State is shared with the callbacks. V closures capture by value, so
// capture a reference.
@[heap]
struct State {
mut:
	bell_count int
}

fn main() {
	mut state := &State{}
	mut t := Terminal.new(
		cols:                80
		rows:                24
		// Unknown sequence capture is bounded and disabled by default; this
		// limit applies to every supported unknown sequence type.
		unknown_max_bytes:   256
		on_write_pty:        fn (mut _ Terminal, data []u8) {
			println('  reply to the program (${data.len} bytes): ${data.bytestr().replace('\x1b', 'ESC')}')
		}
		on_bell:             fn [mut state] (mut _ Terminal) {
			state.bell_count++
			// A host decides what a bell does. This one passes it on to the
			// terminal you run the example in, which may beep or flash.
			print('\a')
			println('  bell! (count=${state.bell_count}, passed on to your terminal)')
		}
		on_title_changed:    fn (mut t Terminal) {
			// The new title is already set; the terminal can be queried here.
			col := t.cursor_x() or { 0 }
			title := t.title() or { '' }
			println('  title changed to "${title}" (cursor at col ${col})')
		}
		on_clipboard_write:  fn (mut _ Terminal, w libghostty.ClipboardWrite) libghostty.ClipboardWriteReply {
			// The write is synchronous: a real embedder would ask the user
			// for permission here (unless w.granted).
			println('  clipboard write (location=${w.location}, contents=${w.contents.len})')
			if w.contents.len == 0 {
				println('    clear')
			}
			for c in w.contents {
				println('    ${c.mime} (${c.data.len} bytes): ${c.data.bytestr()}')
			}
			return libghostty.ClipboardWriteReply{
				result: .success
			}
		}
		on_clipboard_read:   fn (mut _ Terminal, r libghostty.ClipboardRead) libghostty.ClipboardReadReply {
			println('  clipboard read (location=${r.location}, mimes=${r.mimes.len})')
			for m in r.mimes {
				println('    ${m}')
			}
			// Reply with every requested representation we have: only text.
			return libghostty.ClipboardReadReply{
				result:   .success
				contents: [
					libghostty.ClipboardContent{
						mime: 'text/plain'
						data: 'Hello from the clipboard'.bytes()
					},
				]
			}
		}
		on_unknown_sequence: fn (mut _ Terminal, s libghostty.UnknownSequence) {
			match s {
				libghostty.UnknownAPCSequence {
					println('  unknown APC (truncated=${s.truncated}, content=${s.content.len} bytes): ${s.content.bytestr()}')
				}
				libghostty.UnknownOSCSequence {
					// The content starts with the OSC number. A reply should
					// end with the same terminator the program used.
					println('  unknown OSC (truncated=${s.truncated}, terminator=${s.terminator}, content=${s.content.len} bytes): ${s.content.bytestr()}')
				}
			}
		}
	) or {
		eprintln('Failed to create terminal: ${err}')
		exit(1)
	}
	defer { t.free() }

	println('The program rings the bell (BEL):')
	t.vt_write([u8(0x07)])

	println('The program sets the window title:')
	t.vt_write_string('\x1b]2;libghostty-v effects example: watching callbacks\x1b\\')

	// DECRQM for wraparound mode ?7 triggers write_pty with the response.
	println('The program asks whether line wrapping is on (DECRQM, mode 7):')
	t.vt_write_string('\x1b[?7$p')
	println('  (7;1 means mode 7 is set: lines wrap)')

	println('The program copies text to the clipboard (OSC 52):')
	t.vt_write_string('\x1b]52;c;SGVsbG8gY2xpcGJvYXJk\x1b\\')

	println('The program asks to read the clipboard:')
	t.vt_write_string('\x1b]52;c;?\x1b\\')
	println('  (the reply carries the clipboard text, base64-encoded)')

	println('The program sends an APC sequence libghostty does not know:')
	t.vt_write_string('\x1b_private-command;payload\x1b\\')

	println('The program sends an OSC sequence libghostty does not know:')
	t.vt_write_string('\x1b]7400;status=busy\x07')

	println('The program rings the bell again:')
	t.vt_write([u8(0x07)])

	println('Total bells: ${state.bell_count}')
}
