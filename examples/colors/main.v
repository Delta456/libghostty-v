// colors: terminal colors from both sides.
//
// The example prints part of the default 256-color palette, parses color
// specs the way OSC sequences write them, lets a program change and query
// the terminal's colors with OSC 4 / 10 / 11, and answers a program that
// asks whether the user's theme is light or dark.
//
// ```sh
// make run-colors
// ```
module main

import libghostty { ColorRGB, ColorScheme, Terminal }

// CSI ? 996 n: the program asks whether the theme is light or dark.
const query_color_scheme = '\x1b[?996n'

// CSI ? 2031 h: the program asks to be told when the theme changes.
const notify_color_scheme = '\x1b[?2031h'

// Host is the host's state: its current light/dark appearance.
struct Host {
mut:
	scheme ColorScheme = .dark
}

// Replies collects what the terminal writes back to the program.
struct Replies {
mut:
	data []u8
}

// take returns the replies so far, readable, and clears them.
fn (mut r Replies) take() string {
	s := readable(r.data.bytestr())
	r.data.clear()
	return s
}

fn main() {
	palette()
	parsing()!
	mut replies := &Replies{}
	mut host := &Host{}
	mut t := Terminal.new(
		cols:            80
		rows:            24
		on_write_pty:    fn [mut replies] (mut _ Terminal, data []u8) {
			replies.data << data
		}
		on_color_scheme: fn [mut host] (mut _ Terminal) ?ColorScheme {
			return host.scheme
		}
	)!
	defer { t.free() }
	program_sets_colors(mut t)!
	program_queries_colors(mut t, mut replies)!
	light_and_dark(mut t, mut replies, mut host)!
}

// palette prints a few entries of the default 256-color palette.
fn palette() {
	println('1. The default palette')
	p := libghostty.default_palette()
	println('  color 1, red among the 16 basic colors: ${p[1]}')
	println('  color 196, red in the 6x6x6 color cube: ${p[196]}')
	println('  color 232, start of the gray ramp: ${p[232]}')
}

// parsing turns color specs and X11 color names into RGB.
fn parsing() ! {
	println('\n2. Parsing color specs, as OSC sequences write them')
	show_parsed('#ff8800')!
	show_parsed('rgb:f/8/0')!
	show_parsed('cornflowerblue')!
	count := libghostty.x11_colors().len
	println('  ${count} X11 color names are known')
}

// program_sets_colors lets the program change the palette (OSC 4) and the
// default foreground (OSC 10) and background (OSC 11).
fn program_sets_colors(mut t Terminal) ! {
	println('\n3. The program changes colors')
	t.set_color_foreground(libghostty.parse_color('#cdd6f4')!)!
	t.set_color_background(libghostty.parse_color('#1e1e2e')!)!
	println('  the host set the foreground to ${shown(t.color_foreground())}')
	println('  the host set the background to ${shown(t.color_background())}')
	send(mut t, osc('4;1;#ff5555'))
	palette_1 := t.color_palette()![1]
	println('  palette color 1 is now ${palette_1}')
	send(mut t, osc('10;rgb:ee/ee/ee'))
	println('  foreground is now ${shown(t.color_foreground())}')
	send(mut t, osc('11;navy'))
	println('  background is now ${shown(t.color_background())}')
	println('  the host default is still ${shown(t.color_background_default())}')
}

// program_queries_colors asks for colors with "?" and resets one.
fn program_queries_colors(mut t Terminal, mut replies Replies) ! {
	println('\n4. The program asks for colors')
	send(mut t, osc('11;?'))
	println('  terminal replied: ${replies.take()}')
	send(mut t, osc('4;1;?'))
	println('  terminal replied: ${replies.take()}')
	send(mut t, osc('111')) // OSC 111: back to the host's background
	println('  background is back to ${shown(t.color_background())}')
}

// light_and_dark answers the program's light/dark questions.
fn light_and_dark(mut t Terminal, mut replies Replies, mut host Host) ! {
	println('\n5. Light or dark theme (1 = dark, 2 = light)')
	send(mut t, query_color_scheme)
	println('  terminal replied: ${replies.take()}')
	send(mut t, notify_color_scheme)
	// The user switches the OS to light mode. The terminal can't notice
	// that by itself, so the host tells the program, but only if the
	// program asked to be told (mode 2031, turned on just above).
	host.scheme = .light
	if t.mode(libghostty.mode_report_color_scheme)! {
		report := libghostty.color_scheme_report_encode(host.scheme)!
		println('  the host switched to light and sent: ${readable(report.bytestr())}')
	}
	send(mut t, query_color_scheme)
	println('  terminal replied: ${replies.take()}')
}

// osc wraps `body` in an OSC sequence: ESC ] body BEL.
fn osc(body string) string {
	return '\x1b]${body}\x07'
}

// send plays the program writing `seq` to the terminal.
fn send(mut t Terminal, seq string) {
	println('  program sent: ${readable(seq)}')
	t.vt_write_string(seq)
}

// show_parsed prints the RGB color that `spec` names.
fn show_parsed(spec string) ! {
	color := libghostty.parse_color(spec)!
	println('  ${spec} is ${color}')
}

// shown formats a color the terminal may not have set.
fn shown(c ?ColorRGB) string {
	if v := c {
		return v.hex()
	}
	return 'unset'
}

// readable shows control characters by name: ESC, BEL, \r and \n.
fn readable(s string) string {
	return s.replace('\x1b', 'ESC').replace('\x07', 'BEL').replace('\r', '\\r').replace('\n', '\\n')
}
