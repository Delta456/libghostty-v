// paste: what happens when the user pastes text into a terminal.
//
// The example checks clipboard text for content that could run commands,
// encodes it the way it would reach the program, and pastes it through
// `Terminal.paste` before and after the program turns on bracketed paste,
// printing the bytes the program receives.
//
// ```sh
// make run-paste
// ```
module main

import io
import libghostty { Terminal }

// CSI ? 2004 h: the program turns on bracketed paste. Pasted text then
// arrives between two markers, so the program knows it was not typed.
const bracketed_paste_on = '\x1b[?2004h'

// CSI 201 ~: the marker that ends a bracketed paste. Pasted text that
// contains it could end the paste early and run whatever follows.
const paste_end = '\x1b[201~'

// Replies collects what the terminal writes to the program.
struct Replies {
mut:
	data []u8
}

// take returns the bytes written so far, readable, and clears them.
fn (mut r Replies) take() string {
	s := readable(r.data.bytestr())
	r.data.clear()
	return s
}

fn main() {
	safety_check()
	encoding()!
	mut replies := &Replies{}
	mut t := Terminal.new(
		cols:         80
		rows:         24
		on_write_pty: fn [mut replies] (mut _ Terminal, data []u8) {
			replies.data << data
		}
	)!
	defer { t.free() }
	paste_without_brackets(mut t, mut replies)!
	paste_with_brackets(mut t, mut replies)!
}

// safety_check asks whether text could run a command if pasted.
fn safety_check() {
	println('1. paste_is_safe: could this text run a command?')
	show_safety('ls -la')
	show_safety('rm -rf ~\n') // the newline acts like pressing Enter
	show_safety('echo hi${paste_end}rm -rf ~')
}

// encoding shows the bytes a paste turns into, with and without brackets.
fn encoding() ! {
	println('\n2. paste_encode: the bytes the program would receive')
	text := 'line one\nline two'
	plain := libghostty.paste_encode(text.bytes(), false)!
	bracketed := libghostty.paste_encode(text.bytes(), true)!
	println('  text: ${readable(text)}')
	println('  plain (newline sent as Enter): ${readable(plain.bytestr())}')
	println('  bracketed: ${readable(bracketed.bytestr())}')
}

// paste_without_brackets pastes before the program asked for brackets, so
// a line break would run the first line as a command.
fn paste_without_brackets(mut t Terminal, mut replies Replies) ! {
	println('\n3. Terminal.paste, bracketed paste off')
	paste_text(mut t, mut replies, 'make\nmake install')!
}

// paste_with_brackets pastes after the program turned brackets on. Line
// breaks are now safe; only text containing the end marker is refused.
fn paste_with_brackets(mut t Terminal, mut replies Replies) ! {
	println('\n4. Terminal.paste, bracketed paste on')
	t.vt_write_string(bracketed_paste_on)
	paste_text(mut t, mut replies, 'make\nmake install')!
	// Even a confirmed paste has its ESC bytes replaced by spaces, so it
	// cannot end the bracketed paste early.
	paste_text(mut t, mut replies, 'hi${paste_end}rm -rf ~')!
	println('  (the ESC of the fake end marker became a space, so the paste could not')
	println('  end early and run "rm -rf ~")')
}

// show_safety prints whether `text` is safe to paste.
fn show_safety(text string) {
	verdict := if libghostty.paste_is_safe(text.bytes()) { 'safe' } else { 'unsafe' }
	println('  ${readable(text)}: ${verdict}')
}

// paste_text pastes `text` as a user would. When the terminal refuses it,
// a real host would ask the user; here the user says yes.
fn paste_text(mut t Terminal, mut replies Replies, text string) ! {
	println('  user pastes: ${readable(text)}')
	accepted := paste_from_clipboard(mut t, text, false)!
	if !accepted {
		println('  terminal refused it: it could run a command')
		println('  the user confirms, so the host pastes it anyway')
		paste_from_clipboard(mut t, text, true)!
	}
	println('  program got: ${replies.take()}')
}

// paste_from_clipboard pastes `text` as clipboard contents. It returns
// false if the terminal refused it as unsafe and `allow_unsafe` is off.
fn paste_from_clipboard(mut t Terminal, text string, allow_unsafe bool) !bool {
	reader := fn [text] (mime string, mut w io.Writer) ! {
		w.write(text.bytes())!
	}
	t.paste(source: .clipboard, mimes: ['text/plain'], reader: reader, allow_unsafe: allow_unsafe) or {
		if libghostty.is_result(err, .rejected) {
			return false
		}
		return err
	}
	return true
}

// readable shows control characters by name: ESC, BEL, \r and \n.
fn readable(s string) string {
	return s.replace('\x1b', 'ESC').replace('\x07', 'BEL').replace('\r', '\\r').replace('\n', '\\n')
}
