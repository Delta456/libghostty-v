# ghostling

A small graphical terminal emulator: libghostty keeps the terminal, V's `gg`
draws the window, and `libghostty.pty` runs your `$SHELL`. It is a V port, in
spirit, of Ghostty's "ghostling" demo (and of
[ghostling_rs](https://github.com/Uzaaft/libghostty-rs)).

| File | What it does |
| --- | --- |
| `main.v` | the window, cell metrics, event loop, shortcuts, clipboard and cleanup |
| `session.v` | the shell in a pty and its `Terminal`: effect callbacks (replies, title, size reports), reading output without blocking, resizing |
| `render.v` | turns the `RenderState` into a frame of rectangles and glyphs (colors, bold, faint, inverse, underline, strikethrough, cursor shapes), then draws it with gg |
| `input.v` | maps gg key codes to libghostty keys, and encodes keys and mouse events for the program |
| `selection.v` | mouse selection through libghostty's selection gesture (drag, double and triple click) and copying the selected text |
| `fonts.v` | picks the primary and bold fonts, and registers fallback fonts for the characters they lack |
| `smoke.v` | the `--smoke` self-test, without a window |

## Running

```sh
make lib   # once: build libghostty-vt
make ghostling
./build/ghostling [--font PATH] [--font-size POINTS] [--verbose]
./build/ghostling --smoke   # headless self-test, no window
```

The smoke test runs `printf hello` in a pty and checks the screen, rendering,
key encoding and selection.

On Linux, V's `gg` needs the X11, Xi, Xcursor, Xrandr, GL and EGL
development packages to compile (on Debian/Ubuntu: `libx11-dev libxi-dev
libxcursor-dev libxrandr-dev libgl-dev libegl-dev`).

### Fonts

The primary font is, in order: `--font PATH`, `$GHOSTLING_FONT`, an installed
*Nerd Font Mono* (so prompt icons and Powerline symbols are drawn at cell
width), then fontconfig's `monospace` (DejaVu Sans Mono or Liberation Mono as
a last resort). The bold face is the same family's Bold file. Fonts must be
`.ttf`, `.otf` or `.ttc` files.

The size is in points, like Ghostty: `--font-size`, else `font-size` from your
Ghostty config, else 13pt (about 17px at 96 DPI).

Characters the primary font lacks are drawn from fallback fonts: at startup
fontconfig is asked which installed font covers Nerd Font icons, symbols,
Braille, CJK, Hangul and Devanagari, and those are loaded as fallbacks.
`--verbose` prints the fonts chosen. Color emoji fonts aren't used, so emoji
need a monochrome emoji font such as Symbola.

### The `LINUX_X11_QUERY_SYSTEM_DPI_FAILED` message

sokol prints this when the X server has no `Xft.dpi` resource and then uses
96 DPI, which is right for unscaled screens. On a HiDPI screen, set the DPI so
sokol scales correctly, e.g. `echo 'Xft.dpi: 144' | xrdb -merge` for 150%.

## Controls

- Typing goes to the program, encoded by libghostty (application cursor
  keys and the Kitty keyboard protocol work when the program enables them).
- The mouse wheel scrolls the scrollback, unless the program tracks the
  mouse; then clicks, drags, motion and the wheel are sent to it.
- Shift+PageUp / Shift+PageDown / Shift+Home / Shift+End scroll the
  scrollback; typing jumps back to the bottom.
- Drag with the left button to select; a double click selects a word, a
  triple click a line, and a single click clears it. When the program tracks
  the mouse (htop, vim with `mouse=a`), hold Shift to select instead.
- Ctrl+Shift+C copies the selection, Ctrl+Shift+V pastes the clipboard
  (bracketed when the program asks).
- Ctrl+= / Ctrl++ makes the text bigger, Ctrl+- smaller, Ctrl+0 resets it.
- Programs can copy to the clipboard (OSC 52 and the Kitty clipboard
  protocol); reading it is denied.
- The window closes when the shell exits.

## Limitations

- No color emoji, ligatures or italic face. Wide (CJK) glyphs from fallback
  fonts are drawn at their natural width.
- V's font code can't draw CID-keyed OpenType fonts yet, such as Noto Sans
  CJK, so those are skipped: Chinese, Japanese and Korean text needs a
  TrueType font that has the characters.
- Kitty images are decoded and stored but not drawn.
- Dragging past the window edge doesn't scroll the selection.
- Each frame is drawn from a cached frame description, rebuilt only when the
  render state is dirty or the cursor changes.
- Keyboard text relies on gg's char events, so IME composition is minimal.
