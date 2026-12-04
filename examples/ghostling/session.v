module main

import libghostty
import libghostty.pty { Pty }

// SessionConfig configures `Session.new`.
@[params]
struct SessionConfig {
	cols   u16 = 80
	rows   u16 = 24
	cell_w int = 8
	cell_h int = 16
	// argv is the program to run; empty runs the user's $SHELL.
	argv []string
}

// Session is the non-graphical core of the terminal emulator: a shell
// running in a pty, the libghostty terminal that parses its output, and the
// current grid geometry. Both the window and the `--smoke` self-test use it.
@[heap]
struct Session {
mut:
	term &libghostty.Terminal = unsafe { nil }
	pty  &Pty                 = unsafe { nil }
	// cols and rows are the grid size in cells; cell_w and cell_h the size
	// of one cell in pixels. They answer XTWINOPS size queries.
	cols   u16
	rows   u16
	cell_w int
	cell_h int
	// exited is set once the child closed the pty.
	exited bool
	// title_dirty is set by the title effect; the window picks it up.
	title_dirty bool
	buf         []u8 = []u8{len: 64 * 1024}
}

fn Session.new(cfg SessionConfig) !&Session {
	mut s := &Session{
		cols:   cfg.cols
		rows:   cfg.rows
		cell_w: cfg.cell_w
		cell_h: cfg.cell_h
	}
	spawn_cfg := pty.SpawnConfig{
		cols:      cfg.cols
		rows:      cfg.rows
		width_px:  u16(int(cfg.cols) * cfg.cell_w)
		height_px: u16(int(cfg.rows) * cfg.cell_h)
	}
	s.pty = if cfg.argv.len > 0 {
		Pty.start(cfg.argv, spawn_cfg)!
	} else {
		Pty.start_shell(spawn_cfg)!
	}
	s.term = libghostty.Terminal.new(
		cols:                 cfg.cols
		rows:                 cfg.rows
		max_scrollback_lines: 10_000
		terminfo_name:        'xterm-256color'
	) or {
		s.pty.free()
		return err
	}
	s.configure() or {
		s.free() // stop the shell too, rather than leave it running
		return err
	}

	// Replies to VT queries (device status, mode reports, DA, …) must reach
	// the program, or tools like vim and tmux stall while probing.
	s.term.on_write_pty(fn [mut s] (mut _ libghostty.Terminal, data []u8) {
		s.pty.write(data) or {}
	})
	s.term.on_title_changed(fn [mut s] (mut _ libghostty.Terminal) {
		s.title_dirty = true
	})
	s.term.on_size(fn [s] (mut _ libghostty.Terminal) ?libghostty.SizeReportSize {
		return libghostty.SizeReportSize{
			rows:        s.rows
			columns:     s.cols
			cell_width:  u32(s.cell_w)
			cell_height: u32(s.cell_h)
		}
	})
	s.term.on_xtversion(fn (mut _ libghostty.Terminal) string {
		return 'ghostling-v'
	})
	return s
}

// pump feeds pending pty output into the terminal without blocking. It
// stops after `max_bytes`, so a flood of output cannot stall a frame.
fn (mut s Session) pump(max_bytes int) ! {
	mut total := 0
	for total < max_bytes && !s.exited {
		if !s.pty.wait_readable(0)! {
			break
		}
		n := s.pty.read(mut s.buf)!
		if n == 0 {
			s.exited = true
			break
		}
		s.term.vt_write(s.buf[..n])
		total += n
	}
}

// resize applies a new grid to both the terminal (which reflows) and the
// pty (whose child gets SIGWINCH).
fn (mut s Session) resize(cols u16, rows u16, cell_w int, cell_h int) ! {
	if cols == s.cols && rows == s.rows && cell_w == s.cell_w && cell_h == s.cell_h {
		return
	}
	s.cols, s.rows, s.cell_w, s.cell_h = cols, rows, cell_w, cell_h
	s.term.resize(cols, rows, u32(cell_w), u32(cell_h))!
	s.pty.resize(cols, rows, u16(int(cols) * cell_w), u16(int(rows) * cell_h))!
}

// configure sets the terminal's cell size and colors.
fn (mut s Session) configure() ! {
	// The terminal options carry no cell pixel size, so resize once to set it.
	s.term.resize(s.cols, s.rows, u32(s.cell_w), u32(s.cell_h))!
	s.term.set_color_background(libghostty.ColorRGB{ r: 0x1d, g: 0x1f, b: 0x21 })!
	s.term.set_color_foreground(libghostty.ColorRGB{ r: 0xd8, g: 0xd8, b: 0xd8 })!
}

// write sends input to the program, scrolling back to the live screen first,
// like most terminals do on typing.
fn (mut s Session) write(data []u8) {
	if data.len == 0 {
		return
	}
	s.term.scroll_viewport_bottom() or {}
	s.pty.write(data) or { eprintln('ghostling: pty write: ${err}') }
}

fn (mut s Session) free() {
	s.term.free()
	s.pty.free()
}
