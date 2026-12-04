// record: run a command in a pseudo-terminal and save what libghostty draws
// as an animated SVG, one frame each time the screen settles.
//
// ```sh
// make run-record                               # the README demo -> demo.svg
// make examples && ./build/record -o ls.svg -- ls --color=always
// ```
//
// Every frame comes from a `RenderState`: cell text, resolved colors and
// styles, and the cursor, exactly what a renderer would draw. The window
// title is the one the program set (OSC 2).
module main

import os
import strings
import time
import libghostty { ColorRGB, RenderColors, RenderRow, RenderState, Style, Terminal, Underline }
import libghostty.pty { Pty }

// demo_flag makes `record` play the demo (`play_demo`) instead of recording:
// with no command, it records itself started with this flag.
const demo_flag = '--play-demo'

// stop is set by Ctrl+C: recording ends and what was captured is saved.
// (Signal handlers can't capture variables, so it lives in a constant.)
const stop = &StopFlag{}

// Terminal size, and cell and window geometry of the SVG in pixels.
const cols = u16(86)
const rows = u16(16)
const cell_w = 8.6
const cell_h = 19
const pad = 16
const title_h = 34

// StopFlag records that Ctrl+C was pressed.
struct StopFlag {
mut:
	set bool
}

// Frame is one capture of the screen: its SVG and the window title.
struct Frame {
	at_ms i64
	title string
	body  string
}

// Run is a stretch of cells on one row that look the same.
struct Run {
mut:
	col   int
	width int
	text  string
	look  string // everything below, as one comparable string
	fg    ColorRGB
	bg    ?ColorRGB
	attrs string // SVG text attributes: bold, italic, faint, strike, overline
	ul    Underline
	ul_c  ColorRGB
}

fn main() {
	if os.args[1..] == [demo_flag] {
		play_demo()
		return
	}
	out, args := parse_args(os.args[1..])
	argv := if args.len > 0 { args } else { [os.executable(), demo_flag] }
	what := if args.len > 0 { args.join(' ') } else { 'the built-in demo (about 12 s)' }
	eprintln('record: recording ${what} into ${out}; it runs by itself and stops when it exits (Ctrl+C stops early and saves)')

	mut t := Terminal.new(cols: cols, rows: rows)!
	defer { t.free() }
	t.set_color_background(ColorRGB{0x1e, 0x1e, 0x2e})!
	t.set_color_foreground(ColorRGB{0xcd, 0xd6, 0xf4})!
	mut p := Pty.start(argv, cols: cols, rows: rows)!
	defer { p.free() }
	t.on_write_pty(fn [mut p] (mut _ Terminal, data []u8) {
		p.write(data) or {}
	})
	os.signal_opt(.int, fn (_ os.Signal) {
		mut flag := unsafe { stop }
		flag.set = true
	})!

	frames, end_ms := record(mut t, mut p)!
	if stop.set {
		eprintln('record: stopped by Ctrl+C')
		// Hang up, like closing a terminal window: interactive shells ignore
		// SIGTERM but exit on SIGHUP. Force it after half a second.
		p.kill(1)
		for _ in 0 .. 50 {
			if _ := p.exit_code() {
				break
			}
			time.sleep(10 * time.millisecond)
		}
		p.kill(9)
	}
	code := p.wait()!
	if frames.len == 0 {
		eprintln('record: `${argv.join(' ')}` printed nothing (exit code ${code})')
		exit(1)
	}
	// The last frame stays until the program ended, and 1.5 s longer.
	os.write_file(out, svg(frames, end_ms + 1500))!
	println('record: ${frames.len} frames, ${f64(end_ms) / 1000:.1f} s -> ${out}')
}

// parse_args reads `[--] [-o FILE] [--] [COMMAND ARGS…]` (`v run` passes the
// `--` on) and returns the output file and the command.
fn parse_args(all []string) (string, []string) {
	mut args := all.clone()
	mut out := 'demo.svg'
	for args.len > 0 {
		if args[0] == '--' {
			args.delete(0)
		} else if args[0] == '-o' && args.len >= 2 {
			out = args[1]
			args = args[2..].clone()
		} else {
			break
		}
	}
	return out, args
}

// record feeds the program's output to the terminal and captures a frame
// whenever the output pauses (the screen has settled) and the screen changed.
// It returns the frames and when recording ended, in ms.
fn record(mut t Terminal, mut p Pty) !([]Frame, i64) {
	mut rs := RenderState.new()!
	defer { rs.free() }
	live := os.is_atty(2) != 0
	start := time.now()
	mut frames := []Frame{}
	mut buf := []u8{len: 64 * 1024}
	mut pending := false
	for !stop.set {
		n, alive := p.read_timeout(mut buf, 40)!
		if n > 0 {
			t.vt_write(buf[..n])
			pending = true
			continue
		}
		if pending {
			pending = false
			rs.update(t)!
			frame := Frame{time.since(start).milliseconds(), t.title() or { '' }, screen_svg(mut rs)!}
			if frames.len == 0 || frames.last().body != frame.body || frames.last().title != frame.title {
				frames << frame
				if live {
					eprint('\rrecord: ${frames.len} frames, ${time.since(start).seconds():.1f} s ')
				}
			}
		}
		if !alive {
			break
		}
	}
	if live {
		eprintln('')
	}
	return frames, time.since(start).milliseconds()
}

// screen_svg draws the render state's rows and cursor as SVG elements.
fn screen_svg(mut rs RenderState) !string {
	colors := rs.colors()!
	mut sb := strings.new_builder(4096)
	for row in rs.rows()! {
		y := pad + title_h + int(row.y) * cell_h
		runs := runs_of(row, colors)!
		for r in runs {
			sb.write_string(run_svg(r, y))
		}
		// Underlines last, so the next run's background doesn't cover them.
		for r in runs {
			sb.write_string(underline_svg(r, y + 16))
		}
	}
	cursor := rs.cursor()!
	if cursor.visible && cursor.viewport_has_value {
		sb.write_string(rect(int(cursor.viewport_x), 1, pad + title_h + int(cursor.viewport_y) * cell_h,
			'#f5e0dc', 0.8))
	}
	return sb.str()
}

// runs_of groups a row's cells into runs of cells that look the same.
fn runs_of(row RenderRow, colors RenderColors) ![]Run {
	mut runs := []Run{}
	for cell in row.cells()! {
		mut fg, mut bg := cell.fg, cell.bg
		if cell.style.inverse() {
			fg, bg = bg or { colors.background }, fg
		}
		attrs := text_attrs(cell.style)
		ul := cell.style.underline()
		ul_c := cell.style.underline_color().resolve(colors.palette, fg)
		look := '${fg} ${bg} ${attrs} ${ul} ${ul_c}'
		text := if cell.text == '' || cell.style.invisible() { ' ' } else { cell.text }
		// A wide character (CJK, emoji) covers two cells: it gets a run of its
		// own, so the text after it stays on the grid.
		wide := libghostty.unicode_string_width(text) > 1
		if !wide && runs.len > 0 && runs.last().look == look
			&& runs.last().width == runs.last().text.runes().len {
			runs[runs.len - 1].text += text
			runs[runs.len - 1].width++
		} else {
			runs << Run{cell.x, if wide { 2 } else { 1 }, text, look, fg, bg, attrs, ul, ul_c}
		}
	}
	return runs
}

// text_attrs returns the SVG attributes for a style's text decorations.
fn text_attrs(st Style) string {
	mut a := ''
	if st.bold() {
		a += ' font-weight="700"'
	}
	if st.italic() {
		a += ' font-style="italic"'
	}
	if st.faint() {
		a += ' opacity="0.55"'
	}
	mut deco := []string{}
	if st.strikethrough() {
		deco << 'line-through'
	}
	if st.overline() {
		deco << 'overline'
	}
	if deco.len > 0 {
		a += ' text-decoration="${deco.join(' ')}"'
	}
	return a
}

// run_svg draws a run's background and text. Block elements are drawn as
// rectangles, so neighbours join without the seams glyphs leave.
fn run_svg(r Run, y int) string {
	mut s := ''
	if bg := r.bg {
		s += rect(r.col, r.width, y, bg.hex(), 1)
	}
	if r.text.runes().all(it == `█`) {
		s += rect(r.col, r.width, y, r.fg.hex(), 1)
	} else if r.text.runes().all(it == `░`) {
		s += rect(r.col, r.width, y, r.fg.hex(), 0.35)
	} else if r.text.trim_space() != '' {
		s += '<text x="${x_of(r.col):.1f}" y="${y + 14}" fill="${r.fg.hex()}" textLength="${f64(r.width) * cell_w:.1f}" lengthAdjust="spacingAndGlyphs"${r.attrs}>${xml_escape(r.text)}</text>'
	}
	return s
}

// underline_svg draws a run's underline at baseline `y`: single, double,
// curly, dotted or dashed, in the underline color. SVG's text-decoration
// can draw neither curly nor colored lines, so it is a path.
fn underline_svg(r Run, y int) string {
	if r.ul == .none {
		return ''
	}
	x, w := x_of(r.col), f64(r.width) * cell_w
	mut d := 'M${x:.1f},${y} h${w:.1f}'
	mut extra := ''
	mut width := '1.2'
	match r.ul {
		.double {
			d = 'M${x:.1f},${y - 1} h${w:.1f} M${x:.1f},${f64(y) + 1.5:.1f} h${w:.1f}'
		}
		.curly {
			d = 'M${x:.1f},${y}'
			for i in 0 .. int(w / 4) {
				d += ' q2,${if i % 2 == 0 { -2.5 } else { 2.5 }} 4,0'
			}
			extra = ' fill="none"'
		}
		.dotted {
			// Round dots: zero-length dashes with round caps.
			width = '2.4'
			extra = ' stroke-dasharray="0 4" stroke-linecap="round"'
		}
		.dashed {
			extra = ' stroke-dasharray="4 2.5"'
		}
		else {}
	}
	return '<path d="${d}" stroke="${r.ul_c.hex()}" stroke-width="${width}"${extra}/>'
}

// svg assembles the frames into one animated SVG lasting `total_ms`. Each
// frame shows from its capture until the next one; viewers that prefer
// reduced motion see only the last frame.
fn svg(frames []Frame, total_ms i64) string {
	width := int(pad * 2 + f64(cols) * cell_w)
	height := pad * 2 + title_h + int(rows) * cell_h
	pct := fn [total_ms] (ms i64) f64 {
		return f64(ms) / f64(total_ms) * 100
	}
	mut sb := strings.new_builder(64 * 1024)
	sb.writeln('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" width="${width}" height="${height}" role="img" aria-label="A terminal session drawn by libghostty-v">')
	sb.writeln('<style>')
	sb.writeln("text { font-family: ui-monospace, 'SF Mono', 'Cascadia Mono', 'DejaVu Sans Mono', Menlo, Consolas, monospace; font-size: 14px; white-space: pre; }")
	sb.writeln('.f { visibility: hidden; animation-duration: ${f64(total_ms) / 1000:.2f}s; animation-iteration-count: infinite; animation-timing-function: step-end; }')
	for i, f in frames {
		to := if i + 1 < frames.len { pct(frames[i + 1].at_ms) } else { 100.0 }
		sb.writeln('@keyframes k${i} { 0% { visibility: hidden; } ${pct(f.at_ms):.3f}% { visibility: visible; } ${to:.3f}% { visibility: hidden; } }')
		sb.writeln('.f${i} { animation-name: k${i}; }')
	}
	sb.writeln('@media (prefers-reduced-motion: reduce) { .f { animation: none; } .f${frames.len - 1} { visibility: visible; } }')
	sb.writeln('</style>')
	// The window: rounded background, and a title bar with three buttons.
	sb.writeln('<rect width="${width}" height="${height}" rx="10" fill="#1e1e2e"/>')
	sb.writeln('<rect width="${width}" height="${title_h}" rx="10" fill="#181825"/>')
	sb.writeln('<rect y="${title_h - 10}" width="${width}" height="10" fill="#181825"/>')
	for i, c in ['#f38ba8', '#f9e2af', '#a6e3a1'] {
		sb.writeln('<circle cx="${20 + i * 20}" cy="${title_h / 2}" r="6" fill="${c}"/>')
	}
	for i, f in frames {
		sb.writeln('<g class="f f${i}">')
		if f.title != '' {
			sb.writeln('<text x="${width / 2}" y="${title_h / 2 + 5}" fill="#a6adc8" text-anchor="middle" style="font-family: -apple-system, \'Segoe UI\', Helvetica, Arial, sans-serif; font-size: 13px">${xml_escape(f.title)}</text>')
		}
		sb.writeln(f.body)
		sb.writeln('</g>')
	}
	sb.writeln('</svg>')
	return sb.str()
}

// rect is a cell-aligned rectangle `width` cells wide at column `col`.
fn rect(col int, width int, y int, fill string, opacity f64) string {
	op := if opacity < 1 { ' opacity="${opacity}"' } else { '' }
	return '<rect x="${x_of(col):.1f}" y="${y}" width="${f64(width) * cell_w + 0.5:.1f}" height="${cell_h}" fill="${fill}"${op}/>'
}

// x_of is the x pixel position of column `col`.
fn x_of(col int) f64 {
	return pad + f64(col) * cell_w
}

fn xml_escape(s string) string {
	return s.replace_each(['&', '&amp;', '<', '&lt;', '>', '&gt;', '"', '&quot;'])
}
