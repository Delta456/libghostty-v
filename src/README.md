# libghostty

The whole libghostty-vt API in one module: `import libghostty`. Its files are
named after the C headers they bind, so the areas below map onto them:
`terminal*.c.v`, `render_state*.c.v`, `key_*` and `mouse_*`, `osc` and `sgr`,
and the value types (`color.c.v`, `style.c.v`, `modes.c.v`, …).

The optional modules `libghostty.pty`, `libghostty.host` and
`libghostty.host.system_clipboard` are separate, so programs that don't need
them don't link a PNG decoder or X11.

## The terminal

The terminal emulator: feed it what a program writes (`vt_write`) and it
keeps the screen, scrollback, cursor, styles, modes and everything else a
terminal tracks. Everything built on a terminal lives here too: formatting
its screen as text, grid references to cells, selection, search, snapshots,
Kitty graphics and pasting.

```v
import libghostty { Formatter, Terminal }

mut t := Terminal.new(cols: 80, rows: 24)!
defer { t.free() }
t.vt_write_string('Hello, \x1b[1mworld\x1b[0m!')

mut f := Formatter.new(t, format: .plain)!
defer { f.free() }
println(f.format_string()!) // Hello, world!
```

Main entry points:

- `Terminal.new`: create a terminal; its options also take scrollback limits
  and effect callbacks (`on_write_pty`, `on_bell`, `on_title_changed`, …).
- `Terminal`: `vt_write`, `resize`, `reset`, getters (`cols`, `cursor_x`,
  `title`, `mode`, …), `set_*` options, `on_*` callbacks.
- `Formatter.new`: the screen as plain text, VT sequences or HTML.
- `Terminal.grid_ref`, `TrackedGridRef`: look at individual cells.
- `Terminal.select_word` / `select_line` / `select_all`, `SelectionGesture.new`.
- `Search.new`, `Terminal.snapshot_bytes`, `SnapshotDecoder.new`,
  `Terminal.kitty_graphics`, `Terminal.paste`.

Effect callbacks run synchronously while the terminal processes output. They
may read the terminal but not write to it: `vt_write`, `paste`, `reset` or
`resize` on the same terminal from a callback panics. A terminal is not
thread-safe.

## Drawing: the render state

Everything needed to draw a terminal. A `RenderState` is a snapshot of a
terminal: update it once per frame, then walk its rows and cells. Cell colors
come already resolved against the palette and the default colors.

```v
import libghostty { RenderState, Terminal }

mut t := Terminal.new(cols: 80, rows: 24)!
defer { t.free() }
t.vt_write_string('\x1b[1;31mred\x1b[0m text')

mut rs := RenderState.new()!
defer { rs.free() }
rs.update(t)!
for row in rs.rows()! {
	for cell in row.cells()! {
		// cell.text, cell.fg, cell.bg (none = default background),
		// cell.style.bold(), cell.selected, cell.x, row.y
	}
	row.mark_clean()!
}
```

- `RenderState`: `update`, `rows`, `colors`, `cursor`, `dirty`, `clean`.
- `RenderRow` / `RenderCell`: one viewport row and one resolved cell, from
  `rows()` / `RenderRow.cells()`. Only one iteration per render state is
  active at a time, and a row works only while it is the current one (read
  what you need before the next row). (`Row` and `Cell` are the raw grid row and cell of a
  `GridRef`.)
- `ImageIterator`: Kitty graphics placements to draw.
- `RowIterator` / `RowCells`: the lower-level, allocation-free API that
  `rows()` is built on, for renderers that must not allocate per cell.

## Input: keys, mouse and reports

Turns keyboard and mouse input into the bytes a program running in the
terminal expects, following the modes it enabled (application cursor keys,
Kitty keyboard protocol, mouse tracking and its formats).

```v
import libghostty { KeyEncoder, KeyEvent, Terminal }

mut t := Terminal.new()!
defer { t.free() }
mut enc := KeyEncoder.new()!
defer { enc.free() }
enc.set_from_terminal(t)! // follow the terminal's current modes

mut ev := KeyEvent.new(action: .press, key: .key_c, mods: .ctrl)!
defer { ev.free() }
bytes := enc.encode(ev)! // [3]: Ctrl+C
println(bytes)
```

- `KeyEvent`, `KeyEncoder`, the `Key` and `KeyAction` enums.
- `MouseEvent`, `MouseEncoder`, `MouseButton`, `MouseAction`.
- `focus_encode`, `size_report_encode`, `mode_report_encode`,
  `color_scheme_report_encode`: replies to the matching terminal queries.

Write the encoded bytes to the program (its pty). Call `set_from_terminal`
before encoding, so the output follows the program's latest mode changes.
A Windows console host asks for keys as Windows key records (mode 9001,
`libghostty.mode_win32_input`). `set_from_terminal` turns the encoder's
`.win32_input` option off, even when the program set that mode, so turn it
back on after each call when you want the records, and give each `KeyEvent`
the codes from the Windows key messages with `set_win32` where you have
them.

## Parsers and Unicode widths

Standalone parsers for terminal sequences, independent of a terminal: OSC
(operating system command) and SGR (select graphic rendition) parameters,
plus Unicode display widths.

```v
import libghostty { SGRColor, SGRParser, SGRToggle }

mut p := SGRParser.new()!
defer { p.free() }
p.set_params([u16(1), 31], [])! // ESC[1;31m
for attr in p {
	match attr {
		SGRToggle { println('${attr.attr} on: ${attr.on}') } // bold on: true
		SGRColor { println('${attr.target} ${attr.color}') } // foreground palette 1
		else {}
	}
}
println(libghostty.unicode_string_width('日本')) // 4
```

- `OSCParser` / `OSCCommand`.
- `SGRParser`, yielding `SGRAttribute` values: a sum type of `SGRReset`
  (SGR 0), `SGRToggle` (bold, italic, … on or off), `SGRUnderline`,
  `SGRColor` (foreground, background or underline; palette, RGB or default)
  and `SGRUnknown`.
- `unicode_codepoint_width`, `unicode_grapheme_width`, `unicode_string_width`.

## Values, errors and library settings

The value types the rest of the API uses, the error type, and settings for
the whole library.

- `GhosttyError` and `is_result`: every failing libghostty call returns a
  `GhosttyError`; check its cause with `is_result(err, .no_value)` or
  `err.result`.
- Colors: `ColorRGB`, `Palette`, `parse_color`, `default_palette`,
  `generate_palette`.
- Screen values: `Style`, `Point` (`point_active`, `point_viewport`, …),
  `GridRef`, `Cell`, `Row`, `Selection`.
- Terminal vocabulary: `Mode` and the `mode_*` constants, `Mods`,
  `KittyKeyFlags`, `MouseShape`, `CursorStyle`, `DeviceAttributes`.
- Library-wide settings: `get_build_info`, `version`, and the `sys_set_*`
  hooks (logging, PNG decoding, secure random). `libghostty.host` installs
  ready-made ones.

```v
import libghostty

c := libghostty.parse_color('#ff8000')!
println(c.hex()) // #ff8000
```
