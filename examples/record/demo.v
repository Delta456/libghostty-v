module main

import os
import time

// demo_prompt is the demo's shell prompt.
const demo_prompt = '\x1b[1;38;2;125;196;228m~/libghostty-v\x1b[0m ' +
	'\x1b[38;2;198;160;246m❯\x1b[0m '

// play_demo plays the session `record` records by default (the README's
// demo), inside the terminal being recorded. Every line is printed here or by
// the real commands it runs; libghostty does the rest. `record` runs it from
// the repository root.
fn play_demo() {
	print('\x1b]2;libghostty-v\x07') // the window title

	prompt('ls examples')
	demo_ls()
	wait_ms(1000)

	prompt('styles')
	demo_styles()
	wait_ms(1000)

	prompt('colors')
	demo_colors()
	wait_ms(1000)

	prompt('unicode')
	println('wide 漢字かな · emoji 🚀✨👻 · accents é ñ ü · symbols ✓ ✗ → ★ λ')
	wait_ms(1000)

	prompt('build')
	demo_progress()
	wait_ms(400)
	print(demo_prompt)
	wait_ms(2000)
}

// prompt shows the prompt, then "types" `command` after a moment.
fn prompt(command string) {
	print(demo_prompt)
	wait_ms(500)
	println(command)
	wait_ms(300)
}

// demo_ls lists the examples in colour with the real `ls`.
fn demo_ls() {
	// GNU ls takes --color; BSD ls (macOS) doesn't, and needs -G instead.
	color := if os.exec(['ls', '--version']).exit_code == 0 { '--color=always' } else { '-G' }
	os.system_args(['ls', color, '-C', 'examples'])
}

// wait_ms shows what was printed so far, then waits `ms` milliseconds.
fn wait_ms(ms int) {
	flush_stdout()
	time.sleep(ms * time.millisecond)
}

// demo_styles shows text attributes, among them the underline styles and
// colours (`4:3`, `58;…`) that only some terminals support.
fn demo_styles() {
	print('\x1b[1mbold\x1b[0m  \x1b[3mitalic\x1b[0m  \x1b[4munderline\x1b[0m  ' +
		'\x1b[4:3;58;2;243;139;168mcurly\x1b[0m  \x1b[4:2mdouble\x1b[0m  ' +
		'\x1b[4:4;58;5;14mdotted\x1b[0m  ')
	println('\x1b[9mstrike\x1b[0m  \x1b[2mfaint\x1b[0m  \x1b[7m inverse \x1b[0m  ' +
		'\x1b[53moverline\x1b[0m')
}

// demo_colors shows the 16 palette colours as two rows of blocks, then a
// true-colour gradient.
fn demo_colors() {
	for row in [0, 8] {
		for i in row .. row + 8 {
			print('\x1b[48;5;${i}m    ')
		}
		println('\x1b[0m')
	}
	for i in 0 .. 64 {
		print('\x1b[48;2;${255 - i * 4};${i * 4};${128 + i * 2}m ')
	}
	println('\x1b[0m')
}

// demo_progress draws a progress bar that fills up in ten steps.
fn demo_progress() {
	for i in 0 .. 11 {
		done := '█'.repeat(i * 3)
		left := '░'.repeat(30 - i * 3)
		print('\r\x1b[38;2;166;227;161m${done}\x1b[38;2;88;91;112m${left}\x1b[0m ${i * 10:3}%')
		wait_ms(150)
	}
	println('\n\x1b[1;38;2;166;227;161m✓\x1b[0m done')
}
