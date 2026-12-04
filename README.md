# libghostty-v

[V Language](https://vlang.io/) bindings for [libghostty-vt](https://lib.ghostty.org/vt/index.html), the
terminal emulator core of [Ghostty](https://ghostty.org), as a library.

Feed it a program's output and it keeps the terminal state: screen and
scrollback, styles, cursor, modes, hyperlinks and Kitty graphics. It turns
keys, mouse, focus and paste into the bytes programs expect, and lets you
draw, select, search, save and restore the screen. Everything a terminal
emulator needs except the window.

![A terminal session drawn by libghostty-v: colored ls output, text styles, a color palette and gradient, wide characters and emoji, and a progress bar](docs/demo.svg)

<sub>Recorded by the <a href="examples/record/">record</a> example: a shell script runs in a pseudo-terminal, and every frame is drawn from libghostty's render state.</sub>

The whole C API is bound, in idiomatic V: static constructors with named
options, `!T` / `?T` results, flag enums, sum types, iterators, and callbacks
as closures.

**Status:** the V API may still change before 1.0.

## Requirements

- V and a C compiler (V's bundled `tcc` is enough)
- `curl` and `tar`
- Linux. macOS and the BSDs are untested; Windows is not supported yet.

## Installation

```sh
v install --git https://github.com/delta456/libghostty-v
v run ~/.vmodules/libghostty/scripts/build_libghostty.vsh
```

The second command builds libghostty-vt, which is written in Zig. It
downloads the verified release sources and Zig itself and takes a few
minutes, once. Programs then link the library statically.

To use a libghostty-vt you already have, point `PKG_CONFIG_PATH` at it (and
pass `-d ghostty_dynamic` to link the shared library). A static
libghostty-vt that pkg-config finds on its own, such as one installed in
`/usr/local`, is also used before the module's own build. Programs check at
startup that its version fits.

## Quick start

```v
import libghostty

fn main() {
	mut t := libghostty.Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }

	// Feed it program output: bold green "world", then plain text.
	t.vt_write_string('Hello, \x1b[1;32mworld\x1b[0m!\r\n')

	mut f := libghostty.Formatter.new(t)!
	defer { f.free() }
	println(f.format_string()!) // Hello, world!
}
```

To draw it, walk the rows and cells of a render state. Colors come resolved:

```v
mut rs := libghostty.RenderState.new()!
defer { rs.free() }
rs.update(t)!
for row in rs.rows()! {
	for cell in row.cells()! {
		// cell.text, cell.fg, cell.bg (none = default), cell.style.bold(), …
	}
	row.mark_clean()!
}
```

To run a real program in it:

```v
import libghostty.pty { Pty }
import libghostty { Formatter, Terminal }

fn main() {
	mut p := Pty.start(['ls', '--color=always'], cols: 80, rows: 24)!
	defer { p.free() }
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	// Replies to the program's queries (cursor position, …) go back to it.
	t.on_write_pty(fn [mut p] (mut _ Terminal, data []u8) {
		p.write(data) or {}
	})
	p.copy_to(mut t)! // feed all output until the program exits
	mut f := Formatter.new(t)!
	defer { f.free() }
	println(f.format_string()!)
}
```

## How it works

![A program's output flows through a PTY into a libghostty Terminal, then a RenderState, to your app; keys and mouse flow back through the input encoders](docs/architecture.svg)

A program writes to a pseudo-terminal; you feed its output to a `Terminal`,
which keeps the screen. A `RenderState` tells you what to draw. Going the
other way, the key and mouse encoders turn input into the bytes the program
expects, following the modes it asked for, and `Terminal.paste` sends pasted
text. Callbacks report everything else: title changes, the bell, clipboard
requests, replies to the program's queries.

## Modules

`import libghostty` is the whole API: the terminal (options, callbacks,
formatter, grid refs, selection, search, snapshots, Kitty graphics, paste),
the render state, key and mouse encoders, OSC and SGR parsers, Unicode
widths, and the shared types (`ColorRGB`, `Style`, `Point`, `Mods`, …).

Three optional modules sit next to it, so programs that don't use them don't
link their system libraries:

| Module | What's in it |
| --- | --- |
| `libghostty.pty` | run a program in a pseudo-terminal (POSIX) |
| `libghostty.host` | PNG decoding, secure random and logging from V's standard library |
| `libghostty.host.system_clipboard` | OSC 52 / 5522 clipboard requests to the system clipboard |

For a guided tour, with a short example for each area (terminal, rendering,
input, parsers, …), read the [API guide](src/README.md). For the full
reference of every type and function, run `make docs` in a checkout and open
`build/docs/index.html`.

## Things to know

- **Free what you create.** Handles own C memory the garbage collector
  doesn't see: call `free()`, usually with `defer`.
- **Errors** are `GhosttyError`s, tested with `libghostty.is_result(err,
  .invalid_value)`. Using a handle after `free()` doesn't crash: calls that
  return a result fail with `.invalid_value`, the rest do nothing, and
  getters that return `?T` panic with the function's name.
- **Callbacks** run inside `vt_write`. They may read the terminal but not
  write to it. Closures capture copies, so collect output through a
  reference (`mut log := &Log{}`).
- **Threads.** Use each handle from one thread at a time.

## Examples

The [`examples/`](examples/) directory has one folder per example. Run one
from a checkout with `make run-<name>`, writing the name with hyphens
(`make run-encode-input`). Most act as a program writing to a terminal and
print what it sent next to what the terminal did with it.

| Example | What it does |
| --- | --- |
| **Getting started** | |
| [`hello/`](examples/hello/) | Write text into a terminal and print the screen |
| [`info/`](examples/info/) | Show the library's version, build options and optional features |
| **The screen** | |
| [`render/`](examples/render/) | Draw the screen the way a renderer does, as colored text in your terminal |
| [`grid_traverse/`](examples/grid_traverse/) | Read the screen cell by cell |
| [`formatter/`](examples/formatter/) | Export the screen as plain text, escape sequences or HTML |
| [`search/`](examples/search/) | Find text on screen and in the scrollback, and step through the matches |
| [`selection/`](examples/selection/) | Select a word, a line or a command's output, also by mouse clicks and drags |
| [`scrollback/`](examples/scrollback/) | Limit how much history is kept, scroll through it and compress it |
| [`snapshot/`](examples/snapshot/) | Save a terminal's whole state and restore it |
| **Programs talking to the terminal** | |
| [`effects/`](examples/effects/) | Handle what a program asks for: replies, the bell, title changes, the clipboard |
| [`colors/`](examples/colors/) | Let a program change and query colors, and tell it whether the theme is light or dark |
| [`shell_integration/`](examples/shell_integration/) | Read the links, prompt marks and working directory a shell sends |
| [`kitty/`](examples/kitty/) | Use the Kitty keyboard, graphics and clipboard protocols, and draw the image into a PNG |
| **Input** | |
| [`encode_input/`](examples/encode_input/) | Turn key presses and mouse clicks into the bytes a program expects |
| [`paste/`](examples/paste/) | Paste text safely, catching text that could run commands |
| **Parsing** | |
| [`parsers/`](examples/parsers/) | Parse escape sequences and measure text width, without a terminal |
| **Running programs** | |
| [`shell/`](examples/shell/) | Run a command in a pseudo-terminal and print its final screen |
| [`record/`](examples/record/) | Record a command as an animated SVG, like the demo above |
| [`ghostling/`](examples/ghostling/) | Try a small graphical terminal emulator built on the library (`make ghostling`, then `./build/ghostling`) |

The [libghostty-vt guides](https://lib.ghostty.org/vt/index.html) map
directly onto these bindings.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and [AGENTS.md](AGENTS.md).

## Acknowledgements

- [Ghostty](https://ghostty.org) and its libghostty-vt, which do the actual
  terminal emulation.
- [go-libghostty](https://tangled.org/mitchellh.com/go-libghostty), whose
  design, doc comments and tests these bindings follow.
- [libghostty-rs](https://github.com/Uzaaft/libghostty-rs), for ideas, and
  its ghostling demo that the `ghostling` example ports.


## License

MIT (see [LICENSE](LICENSE)).

The C headers in [`include/`](include/) are libghostty-vt's, MIT licensed
by Mitchell Hashimoto and the Ghostty contributors.
