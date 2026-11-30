// hello: feed VT output into a terminal and print the screen as plain text.
// A V port of ghostty's example/c-vt-hello and go-libghostty's README
// example.
//
// ```sh
// make run-hello
// ```
module main

import libghostty

fn main() {
	mut t := libghostty.Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }

	// Feed VT data: bold green "world", then plain text.
	t.vt_write_string('Hello, \x1b[1;32mworld\x1b[0m!\r\n')

	mut f := libghostty.Formatter.new(t)!
	defer { f.free() }
	println(f.format_string()!) // Hello, world!
}
