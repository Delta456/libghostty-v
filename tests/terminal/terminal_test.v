module main

import io
import os
import libghostty { Boundary, Formatter, Mode, ModeConfig, Terminal, WriteStop }

struct ModeCase {
	name        string
	mode        Mode
	default_val bool
}

struct ModeSeqCase {
	name        string
	mode        Mode
	set_seq     string
	reset_seq   string
	default_val bool
}

// CallErrors collects the errors a callback saw, through a reference.
struct CallErrors {
mut:
	msgs []string
}

const free_case_env = 'LIBGHOSTTY_V_FREE_CASE'

// FreeingWriter frees `t` while a formatter writes to it.
struct FreeingWriter {
mut:
	t &Terminal
}

// write implements `io.Writer`.
fn (mut w FreeingWriter) write(buf []u8) !int {
	mut t := w.t
	t.free()
	return buf.len
}

// testsuite_begin runs one free-while-busy case instead of the tests when
// the test binary is started again by `free_case`: the case panics, which a
// test can only see from outside.
fn testsuite_begin() {
	name := os.getenv(free_case_env)
	if name == '' {
		return
	}
	run_free_case(name) or {
		eprintln('case failed: ${err}')
		exit(3)
	}
	println('case finished')
	exit(0)
}

// Ported from go-libghostty terminal_test.go, terminal_example_test.go and
// close_test.go.

fn test_new_terminal_free() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	t.free()
}

fn test_new_terminal_zero_dimensions() {
	if _ := Terminal.new(cols: 0, rows: 24) {
		assert false, 'expected error for zero cols'
	}
	if _ := Terminal.new(cols: 80, rows: 0) {
		assert false, 'expected error for zero rows'
	}
}

fn test_new_terminal_defaults() {
	// Unlike Go, the V config has a default size of 80x24.
	mut t := Terminal.new()!
	defer { t.free() }
	assert t.cols()! == 80
	assert t.rows()! == 24
}

fn test_new_terminal_with_scrollback() {
	mut t := Terminal.new(cols: 80, rows: 24, max_scrollback_lines: 1000)!
	defer { t.free() }
	assert t.scrollback_max_lines()? == 1000
}

fn test_new_terminal_bad_config_fails() {
	if _ := Terminal.new(mode_defaults: [ModeConfig{libghostty.mode_alt_screen, true}]) {
		assert false, 'expected a transition mode default to fail creation'
	}
}

fn test_terminal_reset() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write('hello'.bytes())
	t.reset()
	assert t.cursor_x()! == 0
}

fn test_terminal_resize() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.resize(120, 40, 8, 16)!
	t.resize(0, 24, 8, 16) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected error for zero cols'
}

fn test_terminal_vt_write() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write('hello world'.bytes())
	t.vt_write('\x1b[2J'.bytes())
	t.vt_write([]u8{})
}

fn assert_vt_write_until(mut t Terminal, data []u8, want Boundary, reached bool, expect WriteStop) {
	stop := t.vt_write_until(data, want) or { panic(err) }
	assert stop == expect, 'vt_write_until(${data.bytestr()}, ${want})'
	assert (stop.reached != 0) == reached
}

fn test_terminal_vt_write_until_ground() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }

	// A terminal already at ground leaves the input untouched.
	assert_vt_write_until(mut t, 'untouched'.bytes(), Boundary.ground, true,
		WriteStop{ reached: Boundary.ground })

	// Complete a split CSI sequence, but stop before the printable suffix.
	t.vt_write_string('\x1b[31')
	input := 'mABC'.bytes()
	assert_vt_write_until(mut t, input, Boundary.ground, true, WriteStop{
		consumed: 1
		reached:  Boundary.ground
	})
	assert t.cursor_x()! == 0
	t.vt_write(input[1..])
	assert t.cursor_x()! == 3

	// An empty slice while unfinished consumes nothing.
	t.vt_write_string('\x1b[')
	assert_vt_write_until(mut t, []u8{}, Boundary.ground, false, WriteStop{})

	// All input consumed without reaching ground.
	assert_vt_write_until(mut t, '123'.bytes(), Boundary.ground, false, WriteStop{
		consumed: 3
	})
}

fn test_terminal_vt_write_until_apc() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	want := Boundary.apc_start | .apc_end
	mut data := 'ab\x1b_Gq=1\x1b\\cd'.bytes()

	assert_vt_write_until(mut t, data, want, true, WriteStop{
		consumed:   4
		reached:    Boundary.apc_start
		kind:       .apc
		introducer: .esc
		byte:       `_`
	})
	data = data[4..].clone()
	assert data[0] == `G`

	// The end stop consumes the ESC of ESC \ but not the backslash.
	assert_vt_write_until(mut t, data, want, true, WriteStop{
		consumed: 5
		reached:  Boundary.apc_end
		kind:     .apc
		end:      .st_esc
		byte:     0x1b
	})
	data = data[5..].clone()
	assert data[0] == `\\`

	assert_vt_write_until(mut t, data, want, false, WriteStop{ consumed: data.len })
	assert t.cursor_x()! == 4
}

fn test_terminal_vt_write_until_osc_and_ground() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	want := Boundary.osc_start | .osc_end
	mut data := '\x1b]2;title\x07'.bytes()
	assert_vt_write_until(mut t, data, want, true, WriteStop{
		consumed:   2
		reached:    Boundary.osc_start
		kind:       .osc
		introducer: .esc
		byte:       `]`
	})
	data = data[2..].clone()
	// BEL ends the OSC and returns to ground in one byte.
	assert_vt_write_until(mut t, data, want | Boundary.ground, true, WriteStop{
		consumed: data.len
		reached:  Boundary.osc_end | .ground
		kind:     .osc
		end:      .bel
		byte:     0x07
	})
	assert t.title()! == 'title'
}

fn test_terminal_vt_write_until_dcs() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	want := Boundary.dcs_start | .dcs_end
	mut data := '\x1bP1;2|data\x18'.bytes()
	assert_vt_write_until(mut t, data, want, true, WriteStop{
		consumed:   2
		reached:    Boundary.dcs_start
		kind:       .dcs
		introducer: .esc
		byte:       `P`
	})
	data = data[2..].clone()
	assert_vt_write_until(mut t, data, want, true, WriteStop{
		consumed: data.len
		reached:  Boundary.dcs_end
		kind:     .dcs
		end:      .cancelled
		byte:     0x18
	})
}

fn test_terminal_vt_write_until_aborted_starts_new_string() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	// 0x9D inside an APC ends it and starts an OSC on the same byte.
	want := Boundary.apc_end | .osc_start
	data := [u8(0x1b), `_`, `a`, 0x9d, `2`, `;`, `t`, 0x07]
	assert_vt_write_until(mut t, data, want, true, WriteStop{
		consumed:   4
		reached:    Boundary.apc_end | .osc_start
		kind:       .apc
		introducer: .c1
		end:        .aborted
		byte:       0x9d
	})
}

fn test_terminal_vt_write_until_invalid() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	high_bit := u32(1) << 31
	for want in [Boundary.empty(), unsafe { Boundary(high_bit) }] {
		t.vt_write_until('abc'.bytes(), want) or {
			assert libghostty.is_result(err, .invalid_value)
			continue
		}
		assert false, 'expected invalid_value'
	}
	assert t.cursor_x()! == 0
}

fn test_terminal_io_writer() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut w := io.Writer(t)
	n := w.write('hello world'.bytes())!
	assert n == 11
	assert t.cursor_x()! == 11
}

fn test_terminal_mode() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	cases := [
		ModeCase{'cursor_visible', libghostty.mode_cursor_visible, true},
		ModeCase{'wraparound', libghostty.mode_wraparound, true},
		ModeCase{'backarrow_key_mode', libghostty.mode_backarrow_key_mode, false},
		ModeCase{'bracketed_paste', libghostty.mode_bracketed_paste, false},
		ModeCase{'focus_event', libghostty.mode_focus_event, false},
		ModeCase{'alt_screen', libghostty.mode_alt_screen, false},
		ModeCase{'origin', libghostty.mode_origin, false},
	]
	for c in cases {
		assert t.mode(c.mode)! == c.default_val, c.name
		t.set_mode(c.mode, !c.default_val)!
		assert t.mode(c.mode)! == !c.default_val, c.name
		t.set_mode(c.mode, c.default_val)!
		assert t.mode(c.mode)! == c.default_val, c.name
	}
}

fn test_terminal_mode_vt_write() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	cases := [
		ModeSeqCase{'bracketed_paste', libghostty.mode_bracketed_paste, '\x1b[?2004h', '\x1b[?2004l', false},
		ModeSeqCase{'backarrow_key_mode', libghostty.mode_backarrow_key_mode, '\x1b[?67h', '\x1b[?67l', false},
		ModeSeqCase{'cursor_visible', libghostty.mode_cursor_visible, '\x1b[?25h', '\x1b[?25l', true},
		ModeSeqCase{'focus_event', libghostty.mode_focus_event, '\x1b[?1004h', '\x1b[?1004l', false},
		ModeSeqCase{'mouse_event_normal', libghostty.mode_mouse_event_normal, '\x1b[?1000h', '\x1b[?1000l', false},
		ModeSeqCase{'mouse_format_sgr', libghostty.mode_mouse_format_sgr, '\x1b[?1006h', '\x1b[?1006l', false},
		ModeSeqCase{'insert', libghostty.mode_insert, '\x1b[4h', '\x1b[4l', false},
	]
	for c in cases {
		assert t.mode(c.mode)! == c.default_val, c.name
		t.vt_write_string(c.set_seq)
		assert t.mode(c.mode)!, c.name
		t.vt_write_string(c.reset_seq)
		assert !t.mode(c.mode)!, c.name
		if c.default_val {
			t.vt_write_string(c.set_seq)
		}
	}
}

fn test_terminal_scroll_viewport_prompt() {
	mut t := Terminal.new(cols: 80, rows: 5, max_scrollback_lines: 1000)!
	defer { t.free() }
	// Three prompts (OSC 133;A), each followed by enough output to push the
	// earlier prompts into scrollback.
	for _ in 0 .. 3 {
		t.vt_write_string('\x1b]133;A\x07$ cmd\r\n')
		for _ in 0 .. 10 {
			t.vt_write_string('output\r\n')
		}
	}
	bottom := t.scrollbar()!.offset
	assert bottom != 0

	t.scroll_viewport_prompt(0)!
	assert t.scrollbar()!.offset == bottom
	// Prompts are 11 rows apart starting at row 0.
	t.scroll_viewport_prompt(-1)!
	assert t.scrollbar()!.offset == 22
	t.scroll_viewport_prompt(-10)!
	assert t.scrollbar()!.offset == 0
	t.scroll_viewport_prompt(1)!
	assert t.scrollbar()!.offset == 11
}

fn test_terminal_scroll_viewport_delta_row() {
	mut t := Terminal.new(cols: 10, rows: 3, max_scrollback_lines: 100)!
	defer { t.free() }
	for _ in 0 .. 10 {
		t.vt_write_string('line\r\n')
	}
	bottom := t.scrollbar()!.offset
	t.scroll_viewport_delta(-2)!
	assert t.scrollbar()!.offset == bottom - 2
	t.scroll_viewport_row(1)!
	assert t.scrollbar()!.offset == 1
	t.scroll_viewport_top()!
	assert t.scrollbar()!.offset == 0
	t.scroll_viewport_bottom()!
	assert t.scrollbar()!.offset == bottom
}

fn test_terminal_compression() {
	mut t := Terminal.new(cols: 80, rows: 24, max_scrollback_lines: 100)!
	defer { t.free() }
	t.compression_activity()!
	r := t.compress(.incremental)!
	assert r in [.unsupported, .pending, .complete]
}

// Port of ExampleTerminal_VTWriteUntil: print the content of every APC
// string in some program output.
fn test_example_vt_write_until() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	output := 'hello \x1b_Gf=24,s=1,v=1;AAAA\x1b\\world \x1b_Ga=d\x1b\\'.bytes()
	want := Boundary.apc_start | .apc_end
	mut found := []string{}
	mut content := []u8{}
	mut inside := false
	mut data := output.clone()
	for data.len > 0 {
		stop := t.vt_write_until(data, want)!
		consumed := data[..stop.consumed].clone()
		data = data[stop.consumed..].clone()
		if stop.reached & Boundary.apc_start != 0 {
			inside = true
		} else if stop.reached & Boundary.apc_end != 0 {
			// The last consumed byte ended the string.
			content << consumed[..consumed.len - 1]
			found << content.bytestr()
			content.clear()
			inside = false
		} else if inside {
			content << consumed
		}
	}
	assert found == ['Gf=24,s=1,v=1;AAAA', 'Ga=d']
}

// Port of TestCloseIdempotent for the handles in this file's scope.
fn test_free_idempotent() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	mut f := Formatter.new(t)!
	f.free()
	f.free()
	t.free()
	t.free()
	assert isnil(t.raw())
}

fn test_compress_from_a_callback_fails() {
	mut log := &CallErrors{}
	mut t := Terminal.new(
		cols:    10
		rows:    2
		on_bell: fn [mut log] (mut t Terminal) {
			t.compress(.full) or { log.msgs << err.msg() }
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x07')
	assert log.msgs.len == 1
	assert log.msgs[0].contains('called from a callback'), log.msgs[0]
	t.compress(.full)! // fine once the write returned
}

fn test_free_while_busy_panics() {
	// The control: freeing once the write returned is fine.
	after := free_case('after')
	assert after.exit_code == 0 && after.output.contains('case finished'), after.output
	for name, during in {
		'callback': 'Terminal.vt_write'
		'writer':   'Formatter.format'
	} {
		res := free_case(name)
		assert res.exit_code != 0, '${name}: ${res.output}'
		assert res.output.contains('Terminal.free called while ${during}'), '${name}: ${res.output}'
	}
}

// free_case runs `run_free_case(name)` in a new copy of this test binary.
fn free_case(name string) os.Result {
	os.setenv(free_case_env, name, true)
	defer {
		os.unsetenv(free_case_env)
	}
	return os.exec([os.executable()])
}

// run_free_case frees a terminal from its bell callback ('callback'), from a
// formatter's writer ('writer'), or after a write returned ('after').
fn run_free_case(name string) ! {
	mut t := Terminal.new(cols: 10, rows: 2)!
	match name {
		'callback' {
			t.on_bell(fn (mut tt Terminal) {
				tt.free()
			})
			t.vt_write_string('\x07')
		}
		'writer' {
			t.vt_write_string('hi')
			mut f := Formatter.new(t)!
			mut w := FreeingWriter{
				t: t
			}
			f.format(mut w)!
		}
		'after' {
			t.vt_write_string('\x07')
			t.free()
		}
		else {
			return error('unknown case ${name}')
		}
	}
}
