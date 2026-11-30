module main

import os
import libghostty.pty { Pty }
import strings
import time
import libghostty { Formatter, Terminal }

// read_all collects output until the child closes the terminal.
fn read_all(mut p Pty) string {
	mut sb := strings.new_builder(256)
	p.copy_to(mut sb) or { panic(err) }
	return sb.str()
}

fn test_spawn_output_and_exit_code() {
	mut p := Pty.start(['sh', '-c', 'printf hello; exit 3'])!
	defer { p.free() }
	assert read_all(mut p) == 'hello'
	assert p.wait()! == 3
	assert p.exit_code()? == 3
}

fn test_missing_program_exits_127() {
	mut p := Pty.start(['libghostty-no-such-program'])!
	defer { p.free() }
	read_all(mut p)
	assert p.wait()! == 127
}

fn test_empty_argv_is_an_error() {
	Pty.start([]string{}) or { return }
	assert false, 'expected an error'
}

fn test_initial_size_and_resize() {
	mut p := Pty.start(['sh', '-c', 'stty size; read x; stty size'], cols: 91, rows: 17)!
	defer { p.free() }
	mut buf := []u8{len: 256}
	mut got := ''
	for !got.contains('17 91') {
		n, _ := p.read_timeout(mut buf, 2000)!
		assert n > 0, 'timed out waiting for the initial size, got ${got}'
		got += buf[..n].bytestr()
	}
	p.resize(120, 40, 0, 0)!
	p.write_string('\n')!
	out := read_all(mut p)
	assert out.contains('40 120'), out
}

fn test_input_is_echoed_by_cat() {
	mut p := Pty.start(['cat'])!
	defer { p.free() }
	p.write_string('ping\n')!
	mut buf := []u8{len: 256}
	mut got := ''
	for !got.contains('ping\r\nping') {
		n, _ := p.read_timeout(mut buf, 2000)!
		assert n > 0, 'timed out, got ${got}'
		got += buf[..n].bytestr()
	}
	p.write([u8(4)])! // ^D ends cat
	read_all(mut p)
	assert p.wait()! == 0
}

fn test_env_term_and_cwd() {
	mut p := Pty.start(['sh', '-c', 'echo "\$TERM:\$(pwd)"'], term: 'xterm-ghostty', cwd: '/')!
	defer { p.free() }
	assert read_all(mut p).trim_space() == 'xterm-ghostty:/'
}

fn test_custom_env_replaces_environment() {
	mut p := Pty.start(['sh', '-c', 'echo "[\$HOME][\$ONLY]"'],
		env: {
			'PATH': '/usr/bin:/bin'
			'ONLY': 'yes'
		}
	)!
	defer { p.free() }
	assert read_all(mut p).trim_space() == '[][yes]'
}

fn test_read_timeout_without_output() {
	mut p := Pty.start(['sleep', '5'])!
	defer { p.free() }
	mut buf := []u8{len: 16}
	n, alive := p.read_timeout(mut buf, 50)!
	assert n == 0
	assert alive
	assert p.exit_code() == none
}

// free on a running child hangs it up and reaps it, without waiting for it
// to finish on its own.
fn test_free_ends_running_child() {
	mut p := Pty.start(['sleep', '30'])!
	start := time.now()
	p.free()
	p.free() // idempotent
	assert time.since(start) < 5 * time.second
	assert p.fd() == -1
	p.write_string('x') or { return }
	assert false, 'write after free must fail'
}

// End to end: a real program's colored output goes through a libghostty
// terminal, and query replies go back to the program.
fn test_program_output_through_terminal() {
	mut p := Pty.start(['sh', '-c', 'printf "\\033[1;31mred\\033[0m plain\\n"'],
		cols: 40
		rows: 5
	)!
	defer { p.free() }
	mut t := Terminal.new(cols: 40, rows: 5)!
	defer { t.free() }
	t.on_write_pty(fn [mut p] (mut _ Terminal, data []u8) {
		p.write(data) or {}
	})
	assert p.copy_to(mut t)! == 0
	mut f := Formatter.new(t, format: .plain, trim: true)!
	defer { f.free() }
	assert f.format_string()! == 'red plain'
	style := t.grid_ref(libghostty.point_active(0, 0))!.style()!
	assert style.bold()
}

fn test_start_shell_uses_shell_env() {
	old := os.getenv('SHELL')
	os.setenv('SHELL', '/bin/sh', true)
	defer { os.setenv('SHELL', old, true) }
	mut p := Pty.start_shell()!
	defer { p.free() }
	p.write_string('echo shell-ok; exit 4\n')!
	assert read_all(mut p).contains('shell-ok')
	assert p.wait()! == 4
}

fn test_wait_readable_and_read() {
	mut p := Pty.start(['sh', '-c', 'sleep 0.2; printf ready; sleep 5'])!
	defer { p.free() }
	// Nothing yet: the child is still sleeping.
	assert !p.wait_readable(0)!
	assert p.wait_readable(5000)!
	mut buf := []u8{len: 64}
	n := p.read(mut buf)!
	assert buf[..n].bytestr() == 'ready'
}

fn test_kill_reports_signal_exit_code() {
	mut p := Pty.start(['sleep', '30'])!
	defer { p.free() }
	assert p.exit_code() == none
	p.kill(15)
	assert p.wait()! == 128 + 15
	// Killing an already reaped child is a no-op.
	p.kill(15)
	assert p.exit_code()? == 143
}

fn test_free_kills_a_child_that_ignores_sighup() {
	mut p := Pty.start(['sh', '-c', 'trap "" HUP; echo ready; exec sleep 30'])!
	mut buf := []u8{len: 64}
	for {
		n, _ := p.read_timeout(mut buf, 5000)!
		if buf[..n].bytestr().contains('ready') {
			break
		}
	}
	start := time.now()
	p.free()
	assert time.since(start) < 3 * time.second
	assert p.exit_code()? == 128 + 9 // SIGKILL
}

fn test_read_into_empty_buffer_is_an_error() {
	mut p := Pty.start(['sleep', '5'])!
	defer { p.free() }
	mut empty := []u8{}
	if _ := p.read(mut empty) {
		assert false, 'expected an error, not a 0-byte "child exited" read'
	}
	assert p.exit_code() == none
}

fn test_large_write_does_not_block() {
	// cat echoes its input: a blocking write of this size would wait forever
	// for cat, which waits for its own output to be read. write queues what
	// cat can't take yet, and reading sends it.
	mut p := Pty.start(['cat'])!
	defer { p.free() }
	line := 'x'.repeat(63) + '\n'
	p.write(line.repeat(4096).bytes())! // 256 KiB
	assert p.pending() > 0
	mut got := 0
	mut buf := []u8{len: 65536}
	for got < 2 * 256 * 1024 { // the echo and cat's copy
		n, _ := p.read_timeout(mut buf, 5000)!
		assert n > 0, 'cat stopped after ${got} bytes'
		got += n
	}
	assert p.pending() == 0
}
