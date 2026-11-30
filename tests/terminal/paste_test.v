module main

import io
import libghostty { Paste, Terminal }

// PtySink collects everything the terminal writes back to the pty.
@[heap]
struct PtySink {
mut:
	buf []u8
}

@[heap]
struct ReadLog {
mut:
	requested []string
	reads     int
}

fn new_paste_terminal(mut sink PtySink) !&Terminal {
	return Terminal.new(
		cols:         80
		rows:         24
		on_write_pty: fn [mut sink] (mut _ Terminal, data []u8) {
			sink.buf << data
		}
	)!
}

fn test_terminal_paste_text() {
	mut sink := &PtySink{}
	mut t := new_paste_terminal(mut sink)!
	defer { t.free() }
	mut log := &ReadLog{}
	written := t.paste(
		source: .text
		mimes:  ['image/png', 'text/plain']
		reader: fn [mut log] (mime string, mut w io.Writer) ! {
			log.requested << mime
			w.write('hello'.bytes())!
		}
	)!
	assert written
	assert sink.buf.bytestr() == 'hello'
	assert log.requested == ['text/plain']
}

fn test_terminal_paste_rejected_and_retry() {
	mut sink := &PtySink{}
	mut t := new_paste_terminal(mut sink)!
	defer { t.free() }
	mut log := &ReadLog{}
	reader := fn [mut log] (mime string, mut w io.Writer) ! {
		log.reads++
		w.write('hello\nworld'.bytes())!
	}
	if _ := t.paste(source: .clipboard, mimes: ['text/plain'], reader: reader) {
		assert false, 'expected rejected paste'
	} else {
		assert libghostty.is_result(err, .rejected)
	}
	assert sink.buf.len == 0
	assert t.paste(source: .clipboard, mimes: ['text/plain'], reader: reader, allow_unsafe: true)!
	assert sink.buf.bytestr() == 'hello\rworld'
	assert log.reads == 2
}

// A carriage return is the Enter key on the input stream, so an unbracketed
// paste refuses it exactly like a newline.
fn test_terminal_paste_rejects_carriage_return() {
	mut sink := &PtySink{}
	mut t := new_paste_terminal(mut sink)!
	defer { t.free() }
	reader := fn (mime string, mut w io.Writer) ! {
		w.write('rm -rf /\r'.bytes())!
	}
	if _ := t.paste(mimes: ['text/plain'], reader: reader) {
		assert false
	} else {
		assert libghostty.is_result(err, .rejected)
	}
	assert sink.buf.len == 0
	assert t.paste(mimes: ['text/plain'], reader: reader, allow_unsafe: true)!
	assert sink.buf.bytestr() == 'rm -rf /\r'
}

fn test_terminal_paste_bracketed() {
	mut sink := &PtySink{}
	mut t := new_paste_terminal(mut sink)!
	defer { t.free() }
	t.vt_write_string('\x1b[?2004h') // mode_bracketed_paste
	written := t.paste(
		source: .text
		mimes:  ['text/plain']
		reader: fn (mime string, mut w io.Writer) ! {
			w.write('hello\nworld'.bytes())!
		}
	)!
	assert written
	assert sink.buf.bytestr() == '\x1b[200~hello\nworld\x1b[201~'
}

fn test_terminal_paste_reader_error() {
	mut sink := &PtySink{}
	mut t := new_paste_terminal(mut sink)!
	defer { t.free() }
	if _ := t.paste(
		mimes:  ['text/plain']
		reader: fn (mime string, mut w io.Writer) ! {
			return error('clipboard unavailable')
		}
	)
	{
		assert false
	} else {
		assert err.msg() == 'clipboard unavailable'
	}
	assert sink.buf.len == 0
}

fn test_terminal_paste_empty() {
	mut sink := &PtySink{}
	mut t := new_paste_terminal(mut sink)!
	defer { t.free() }
	assert !t.paste(Paste{})!
}

fn test_terminal_paste_without_reader() {
	mut sink := &PtySink{}
	mut t := new_paste_terminal(mut sink)!
	defer { t.free() }
	if _ := t.paste(mimes: ['text/plain']) {
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
}

fn test_terminal_paste_without_write_pty() {
	mut t := Terminal.new()!
	defer { t.free() }
	if _ := t.paste(
		mimes:  ['text/plain']
		reader: fn (mime string, mut w io.Writer) ! {
			w.write('x'.bytes())!
		}
	)
	{
		assert false
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
}

fn test_paste_is_safe() {
	assert libghostty.paste_is_safe(''.bytes())
	assert libghostty.paste_is_safe('hello'.bytes())
	assert !libghostty.paste_is_safe('hello\nworld'.bytes())
	assert !libghostty.paste_is_safe('hello\rworld'.bytes())
	assert !libghostty.paste_is_safe('hello\x1b[201~world'.bytes())
}

fn test_paste_encode_legacy() {
	input := 'hello\nworld\x1b!'.bytes()
	out := libghostty.paste_encode(input, false)!
	assert out.bytestr() == 'hello\rworld !'
	assert input.bytestr() == 'hello\nworld\x1b!', 'paste_encode mutated its input'
}

fn test_paste_encode_bracketed() {
	out := libghostty.paste_encode('hello\nworld'.bytes(), true)!
	assert out.bytestr() == '\x1b[200~hello\nworld\x1b[201~'
}

fn test_paste_encode_empty() {
	assert libghostty.paste_encode([]u8{}, false)!.len == 0
}

fn test_paste_encode_large() {
	big := []u8{len: 10000, init: `a`}
	out := libghostty.paste_encode(big, true)!
	assert out.len == 10000 + 12
}
