// shell: run a real program in a pseudo-terminal, let libghostty emulate the
// terminal it draws on, then print the final screen.
//
// ```sh
// make run-shell                                 # a built-in demo script
// make examples && ./build/shell ls -la --color  # any command
// ./build/shell htop                             # full-screen programs too
//                                                # (it exits after 3 s idle)
// ```
//
// The program sees a real terminal of your current window size: it can query
// the cursor position or device attributes and gets libghostty's answers.
module main

import os
import term
import libghostty.pty { Pty }
import libghostty.host
import libghostty { Formatter, Terminal }

// demo_script exercises styles, colors, OSC titles and a cursor-position
// query that the program reads back from libghostty's reply. It is a raw
// string, so the shell (not V) sees `$` and `\033`.
const demo_script = r'printf "\033]2;shell example\007"
printf "\033[1mlibghostty\033[0m running \033[32m%s\033[0m in a pty\n" "$(uname -sm)"
for c in 31 32 33 34 35 36; do printf "\033[%sm██\033[0m" "$c"; done; printf "\n"
printf "\033[38;2;255;128;0mtrue color\033[0m, \033[4:3mcurly underline\033[0m, \033[7minverse\033[0m\n"
ls --color=always / 2>/dev/null | head -5
stty -echo; printf "\033[6n"; IFS="[;" read -r -d R _ row col; stty echo
printf "cursor position reported by libghostty: row %s, col %s\n" "$row" "$col"'

// idle_exit_ms ends full-screen programs that never exit on their own.
const idle_exit_ms = 3000

fn main() {
	host.install_defaults(logging: false)!

	// `v run examples/shell -- cmd` strips the `--`; a built binary gets it.
	args := if os.args.len > 1 && os.args[1] == '--' { os.args[2..] } else { os.args[1..] }
	argv := if args.len > 0 {
		args
	} else {
		// `read -d` in the demo needs bash.
		[if os.exists_in_system_path('bash') { 'bash' } else { 'sh' }, '-c', demo_script]
	}
	width, height := term.get_terminal_size()
	cols := u16(if width > 0 { width } else { 80 })
	rows := u16(if height > 2 { height - 2 } else { 24 })

	mut p := Pty.start(argv, cols: cols, rows: rows)!
	defer { p.free() }
	mut t := Terminal.new(cols: cols, rows: rows, max_scrollback_lines: 10_000)!
	defer { t.free() }

	// Replies to queries (cursor position, device attributes, …) go back to
	// the program through the pty, exactly as in a real terminal.
	t.on_write_pty(fn [mut p] (mut _ Terminal, data []u8) {
		p.write(data) or {}
	})

	mut buf := []u8{len: 64 * 1024}
	mut stopped := false
	for {
		n, alive := p.read_timeout(mut buf, idle_exit_ms)!
		if n > 0 {
			t.vt_write(buf[..n])
			continue
		}
		if !alive {
			break // the program exited
		}
		// Quiet for a while: a full-screen program won't exit by itself, so
		// ask it to stop (SIGTERM), and force it (SIGKILL) if it is still
		// there after another quiet spell.
		if stopped {
			p.kill(9)
			break
		}
		p.kill(15)
		stopped = true
	}
	code := p.wait()!

	// Print the screen with its colors and styles (VT format), then a summary.
	// Only styles and hyperlinks: the default extras would also re-send the
	// whole 256-color palette.
	mut f := Formatter.new(t,
		format: .vt
		trim:   true
		extras: libghostty.FormatterExtras.style | .hyperlink
	)!
	defer { f.free() }
	println(f.format_string()!)
	println('\x1b[0m' + '-'.repeat(int(cols)))
	title := t.title() or { '' }
	println('exit code: ${code}  title: "${title}"  cursor: ${t.cursor_x()!},${t.cursor_y()!}  size: ${cols}x${rows}')
	if stopped {
		println('(stopped after ${idle_exit_ms / 1000} s without output)')
	}
}
