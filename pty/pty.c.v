// Module pty runs a program in a pseudo-terminal (POSIX `posix_openpt`), so its
// output can be fed to a `libghostty.Terminal` and its input can be
// written back, like a real terminal emulator does.
//
// ```v
// import libghostty
// import libghostty.pty
//
// mut p := pty.Pty.start(['/bin/sh', '-c', 'ls --color=always'], cols: 80, rows: 24)!
// defer { p.free() }
// mut t := libghostty.Terminal.new(cols: 80, rows: 24)!
// defer { t.free() }
// t.on_write_pty(fn [mut p] (mut _ libghostty.Terminal, data []u8) {
//     p.write(data) or {}
// })
// p.copy_to(mut t)!   // until the program exits
// ```
//
// It doesn't import libghostty itself, so any program can use it. Linux, macOS and the
// BSDs are supported; Windows (ConPTY) is not.
module pty

import os
import time

#include "@VMODROOT/pty/pty_helper.h"

fn C.libghostty_v_pty_spawn(argv &&char, envp &&char, cwd &char, cols u16, rows u16, width_px u16, height_px u16, out_fd &i32) i32
fn C.libghostty_v_pty_poll(fd i32, timeout_ms i32, want_write i32) i32
fn C.libghostty_v_pty_read(fd i32, buf &u8, len uint) i64
fn C.libghostty_v_pty_write_some(fd i32, buf &u8, len uint) i64
fn C.libghostty_v_pty_resize(fd i32, cols u16, rows u16, width_px u16, height_px u16) i32
fn C.libghostty_v_pty_wait(pid i32, block i32, out_status &i32) i32
fn C.kill(pid i32, sig i32) i32
fn C.close(fd i32) i32
fn C.strerror(errnum i32) &char

// SpawnConfig configures `Pty.start`.
@[params]
pub struct SpawnConfig {
pub:
	// cols and rows are the initial terminal size in cells.
	cols u16 = 80
	rows u16 = 24
	// width_px and height_px are the terminal size in pixels (0 if unknown).
	width_px  u16
	height_px u16
	// env replaces the child's environment. Empty inherits the current
	// environment, with TERM set to `term`.
	env map[string]string
	// term is the TERM value set for the child (when `env` is empty).
	term string = 'xterm-256color'
	// cwd is the child's working directory ('' = current).
	cwd string
}

// Sink receives program output. `libghostty.Terminal` implements it
// (its `write` method feeds VT data), as does any `io.Writer`.
pub interface Sink {
mut:
	write(buf []u8) !int
}

// Pty is a running child process attached to a pseudo-terminal. It is not
// thread-safe. Call `free()` when done.
//
// Writing never blocks: input the child can't take yet is queued, and sent
// while you wait for its output (`read`, `read_timeout`, `wait_readable`,
// `copy_to`). A blocking write could wait forever on a child that is itself
// waiting for its output to be read, such as `cat` echoing a large paste.
@[heap; noinit]
pub struct Pty {
pub:
	// pid is the child process id.
	pid int
mut:
	fd     i32 = -1
	status ?int
	// queue holds input written but not yet taken by the child.
	queue []u8
}

// Pty.start starts `argv[0]` (looked up in PATH) with arguments `argv` in a new
// pseudo-terminal.
pub fn Pty.start(argv []string, cfg SpawnConfig) !&Pty {
	if argv.len == 0 {
		return error('libghostty.pty: start: empty argv')
	}
	mut cargv := argv.map(&char(it.str))
	cargv << &char(unsafe { nil })
	mut env := cfg.env.clone()
	if env.len == 0 {
		env = os.environ()
		env['TERM'] = cfg.term
	}
	env_strs := env.keys().map('${it}=${env[it]}')
	mut cenv := env_strs.map(&char(it.str))
	cenv << &char(unsafe { nil })
	mut fd := i32(-1)
	pid := C.libghostty_v_pty_spawn(cargv.data, cenv.data, &char(cfg.cwd.str), cfg.cols,
		cfg.rows, cfg.width_px, cfg.height_px, &fd)
	if pid < 0 {
		return errno_error('starting the program', pid)
	}
	return &Pty{
		pid: pid
		fd:  fd
	}
}

// Pty.start_shell starts the user's shell (`$SHELL`, falling back to /bin/sh),
// as an interactive (not login) shell.
pub fn Pty.start_shell(cfg SpawnConfig) !&Pty {
	sh := os.getenv_opt('SHELL') or { '/bin/sh' }
	return Pty.start([sh], cfg)
}

// fd returns the pseudo-terminal master file descriptor, for use with your
// own event loop (it is -1 after `free()`). It is non-blocking. While
// `pending()` is above 0, also wait for it to be writable and call `flush()`.
pub fn (p &Pty) fd() int {
	return int(p.fd)
}

// wait_readable waits up to `timeout_ms` milliseconds (-1 = forever) for
// output and reports whether there is any to read (or the child hung up).
// Queued input is sent while it waits. Any negative timeout waits forever,
// and so does one longer than about 34 years; signals don't
// lengthen the wait.
pub fn (mut p Pty) wait_readable(timeout_ms int) !bool {
	p.check_open()!
	forever := timeout_ms < 0 || timeout_ms > max_wait_ms
	// A monotonic clock, so a change of the system time can't stretch or cut
	// the wait.
	deadline := if forever { i64(0) } else { i64(time.sys_mono_now()) + timeout_ms * 1_000_000 }
	for {
		mut left := i64(-1) // forever
		if !forever {
			left = (deadline - i64(time.sys_mono_now()) + 999_999) / 1_000_000
			// poll takes an i32: wait in parts of at most that.
			left = if left < 0 {
				0
			} else if left > max_i32 {
				i64(max_i32)
			} else {
				left
			}
		}
		r := C.libghostty_v_pty_poll(p.fd, i32(left), i32(p.queue.len > 0))
		if r == -C.EINTR {
			continue // wait again for the time that is left
		}
		if r < 0 {
			return errno_error('poll', r)
		}
		if r & 2 != 0 {
			// A failed send means the child is gone; reading reports that.
			p.flush() or { p.queue.clear() }
		}
		if r & 1 != 0 {
			return true
		}
		if r == 0 && (forever || i64(time.sys_mono_now()) >= deadline) {
			return false // timed out
		}
	}
}

// read reads available output into `buf` and returns the number of bytes
// read. It blocks until some output is available, sending queued input
// meanwhile. 0 means the child closed the terminal (it exited).
pub fn (mut p Pty) read(mut buf []u8) !int {
	p.check_open()!
	if buf.len == 0 {
		// read(2) would return 0, which means "the child exited".
		return error('libghostty.pty: read into an empty buffer')
	}
	for {
		n := C.libghostty_v_pty_read(p.fd, buf.data, uint(buf.len))
		if n == -C.EAGAIN {
			p.wait_readable(-1)!
			continue
		}
		if n < 0 {
			return errno_error('read', i32(n))
		}
		return int(n)
	}
}

// read_timeout is `read` with a timeout. It returns the bytes read and
// whether the child is still connected: `(n, true)` when output arrived,
// `(0, true)` when nothing arrived within `timeout_ms`, and `(0, false)` once
// the child closed the terminal (it exited).
pub fn (mut p Pty) read_timeout(mut buf []u8, timeout_ms int) !(int, bool) {
	if !p.wait_readable(timeout_ms)! {
		return 0, true
	}
	n := p.read(mut buf)!
	return n, n > 0
}

// write sends input (keystrokes, paste data, query replies) to the child.
// It never blocks: what the child can't take yet is queued and sent while
// you read its output (see `Pty`).
pub fn (mut p Pty) write(data []u8) ! {
	p.check_open()!
	p.queue << data
	p.flush()!
}

// flush sends as much queued input as the child can take now, without
// blocking. Reading calls it for you; call it yourself only when you wait on
// `fd()` in your own event loop.
pub fn (mut p Pty) flush() ! {
	p.check_open()!
	if p.queue.len == 0 {
		return
	}
	n := C.libghostty_v_pty_write_some(p.fd, p.queue.data, uint(p.queue.len))
	if n < 0 {
		p.queue.clear() // the child is gone: nothing will take it
		return errno_error('write', i32(n))
	}
	p.queue.delete_many(0, int(n))
}

// pending returns the number of bytes written but not yet taken by the
// child.
pub fn (p &Pty) pending() int {
	return p.queue.len
}

// write_string is `write` for a string.
pub fn (mut p Pty) write_string(s string) ! {
	p.write(s.bytes())!
}

// resize tells the child the terminal size changed (it receives SIGWINCH).
pub fn (mut p Pty) resize(cols u16, rows u16, width_px u16, height_px u16) ! {
	p.check_open()!
	r := C.libghostty_v_pty_resize(p.fd, cols, rows, width_px, height_px)
	if r < 0 {
		return errno_error('resize', r)
	}
}

// exit_code returns the child's exit status if it has exited (`128+N` if it
// was killed by signal N, -1 if it was reaped elsewhere or SIGCHLD is
// ignored), without blocking.
pub fn (mut p Pty) exit_code() ?int {
	if code := p.status {
		return code
	}
	mut st := i32(0)
	if C.libghostty_v_pty_wait(i32(p.pid), 0, &st) == 1 {
		p.status = int(st)
		return int(st)
	}
	return none
}

// wait blocks until the child exits and returns its exit status (see
// `exit_code`).
pub fn (mut p Pty) wait() !int {
	if code := p.status {
		return code
	}
	mut st := i32(0)
	r := C.libghostty_v_pty_wait(i32(p.pid), 1, &st)
	if r < 0 {
		return errno_error('waitpid', r)
	}
	p.status = int(st)
	return int(st)
}

// kill sends signal `sig` (e.g. 15 for SIGTERM) to the child.
pub fn (p &Pty) kill(sig int) {
	if p.status == none {
		C.kill(i32(p.pid), i32(sig))
	}
}

// copy_to reads output and writes it to `dst` until the child closes the
// terminal, then reaps the child and returns its exit status.
pub fn (mut p Pty) copy_to(mut dst Sink) !int {
	mut buf := []u8{len: 64 * 1024}
	for {
		n := p.read(mut buf)!
		if n == 0 {
			break
		}
		dst.write(buf[..n])!
	}
	return p.wait()!
}

// free closes the terminal, ends the child and reaps it. The child gets
// SIGHUP, as when a terminal window closes, and SIGKILL if it is still
// running `free_grace_ms` later. Safe to call more than once.
pub fn (mut p Pty) free() {
	p.queue.clear()
	if p.fd >= 0 {
		C.close(p.fd)
		p.fd = -1
	}
	if p.status != none {
		return
	}
	if _ := p.exit_code() {
		return
	}
	// Closing the terminal hangs up the child. Give it a moment to exit,
	// then kill it: a child that ignores SIGHUP must not hang `free()`.
	p.kill(1) // SIGHUP
	for _ in 0 .. free_grace_ms / 10 {
		if _ := p.exit_code() {
			return
		}
		time.sleep(10 * time.millisecond)
	}
	p.kill(9) // SIGKILL
	p.wait() or {}
}

// check_open fails once the terminal has been closed by `free`.
fn (p &Pty) check_open() ! {
	if p.fd < 0 {
		return error('libghostty.pty: closed')
	}
}

// free_grace_ms is how long `free` waits after SIGHUP before SIGKILL.
const free_grace_ms = 500

// max_wait_ms is the longest finite wait (2^40 ms, about 34 years): its
// deadline in nanoseconds still fits an i64.
const max_wait_ms = i64(1) << 40

fn errno_error(op string, code i32) IError {
	return error('libghostty.pty: ${op}: ${unsafe { cstring_to_vstring(C.strerror(-code)) }}')
}
