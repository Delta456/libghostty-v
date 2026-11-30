module main

import strings
import libghostty { Formatter, Terminal }

// Formatted is what a callback formatted.
struct Formatted {
mut:
	text string
}

// MeddlingWriter tries to change the terminal it is given the output of.
struct MeddlingWriter {
mut:
	t      &Terminal
	errors []string
}

fn (mut w MeddlingWriter) write(buf []u8) !int {
	w.t.set_scrollback_max_lines(5) or { w.errors << err.msg() }
	return buf.len
}

fn test_formatter_plain() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string('Hello, \x1b[1;32mworld\x1b[0m!\r\n')
	mut f := Formatter.new(t, format: .plain, trim: true)!
	defer { f.free() }
	assert f.format_string()! == 'Hello, world!'
	assert f.get_format()! == .plain
	assert f.get_trim()!
}

fn test_formatter_writer_and_html() {
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	t.vt_write_string('\x1b[31mred\x1b[0m')
	mut f := Formatter.new(t, format: .html)!
	defer { f.free() }
	mut sink := strings.new_builder(256)
	f.format(mut sink)!
	html := sink.str()
	assert html.contains('red')
	assert html.contains('<')
}

fn test_formatter_vt_extras() {
	mut t := Terminal.new()!
	defer { t.free() }
	t.vt_write_string('abc')
	mut f := Formatter.new(t, format: .vt, extras: libghostty.formatter_extras_all)!
	defer { f.free() }
	assert f.get_extras()! == libghostty.formatter_extras_all
	out := f.format_string()!
	assert out.contains('abc')
	mut small := []u8{len: 1}
	f.format_into(mut small) or { assert libghostty.is_result(err, .out_of_space) }
}

fn test_terminal_basics() {
	mut t := Terminal.new(cols: 10, rows: 4)!
	defer { t.free() }
	assert t.cols()! == 10
	assert t.rows()! == 4
	t.vt_write_string('ab')
	assert t.cursor_x()! == 2
	t.resize(20, 8, 8, 16)!
	assert t.cols()! == 20
	t.resize(0, 0, 0, 0) or { assert libghostty.is_result(err, .invalid_value) }
}

fn test_formatter_format_size_matches_output() {
	mut t := Terminal.new(cols: 20, rows: 3)!
	defer { t.free() }
	t.vt_write_string('size check')
	mut f := Formatter.new(t)!
	defer { f.free() }
	n := f.format_size()!
	assert n == 'size check'.len
	mut buf := []u8{len: n}
	assert f.format_into(mut buf)! == n
	assert buf.bytestr() == 'size check'
	mut small := []u8{len: n - 1}
	f.format_into(mut small) or {
		assert libghostty.is_result(err, .out_of_space)
		return
	}
	assert false, 'expected out_of_space'
}

fn test_formatter_setters_round_trip() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	// "abcdefghijkl" soft wraps after 10 columns.
	t.vt_write_string('\x1b[1mabcdefghijkl\x1b[0m')
	mut f := Formatter.new(t, format: .plain)!
	defer { f.free() }

	f.set_unwrap(true)!
	assert f.get_unwrap()!
	assert f.format_string()!.starts_with('abcdefghijkl')
	f.set_unwrap(false)!
	assert !f.get_unwrap()!
	assert f.format_string()!.starts_with('abcdefghij\n')

	f.set_trim(false)!
	assert !f.get_trim()!
	f.set_trim(true)!
	assert f.get_trim()!

	f.set_format(.vt)!
	f.set_extras(.style | .hyperlink)!
	assert f.get_extras()! == libghostty.FormatterExtras.style | .hyperlink
	assert f.format_string()!.contains('\x1b[')
	f.set_extras(libghostty.FormatterExtras.empty())!
	assert f.get_extras()! == libghostty.FormatterExtras.empty()

	// format_bytes and format_string give the same output.
	assert f.format_bytes()!.bytestr() == f.format_string()!
}

fn test_formatter_selection_round_trip() {
	mut t := Terminal.new(cols: 20, rows: 3)!
	defer { t.free() }
	t.vt_write_string('hello world')
	mut f := Formatter.new(t, format: .plain)!
	defer { f.free() }
	assert f.get_selection() == none

	sel := t.select_word(ref: t.grid_ref(libghostty.point_active(1, 0))!) or { panic('expected a word') }
	f.set_selection(sel)!
	got := f.get_selection() or { panic('expected a selection') }
	assert got == sel
	assert f.format_string()! == 'hello'

	f.set_selection(none)!
	assert f.get_selection() == none
	assert f.format_string()! == 'hello world'
}

fn test_formatter_after_terminal_free_is_an_error() {
	mut t := Terminal.new(cols: 20, rows: 3)!
	t.vt_write_string('hello')
	mut f := Formatter.new(t)!
	defer { f.free() }
	t.free()
	// libghostty would read the freed terminal; the binding refuses.
	if _ := f.format_string() {
		assert false, 'expected an error'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	if _ := f.format_size() {
		assert false, 'expected an error'
	}
}

fn test_format_writer_cannot_change_the_terminal() {
	mut t := Terminal.new(cols: 10, rows: 2)!
	defer { t.free() }
	t.vt_write_string('hello')
	mut f := Formatter.new(t)!
	defer { f.free() }
	mut w := &MeddlingWriter{
		t: t
	}
	f.format(mut w)!
	assert w.errors.len > 0
	assert w.errors[0].contains('from the writer of Formatter.format')
	// Once format returns, changing the terminal works again.
	t.set_scrollback_max_lines(5)!
}

fn test_format_inside_a_callback_still_reads() {
	// Callbacks may read their terminal, so formatting from one works.
	mut seen := &Formatted{}
	mut t := Terminal.new(
		cols:    10
		rows:    2
		on_bell: fn [mut seen] (mut t Terminal) {
			mut f := Formatter.new(t) or { return }
			defer { f.free() }
			seen.text = f.format_string() or { '' }
		}
	)!
	defer { t.free() }
	t.vt_write_string('hi\x07')
	assert seen.text == 'hi'
}
