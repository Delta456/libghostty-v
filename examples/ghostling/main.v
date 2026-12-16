// ghostling: a small graphical terminal emulator built on libghostty, V's
// gg module and the bindings' pty module. A V port, in spirit, of Ghostty's
// "ghostling" demo.
//
// ```sh
// make ghostling && ./build/ghostling
// ./build/ghostling --smoke   # headless self-test, no window
// ```
module main

import clipboard
import gg
import io
import math
import os
import strconv
import time
import libghostty.host
import libghostty.host.system_clipboard { SystemClipboard }
import libghostty

const pad = 6
const max_pty_bytes_per_frame = 1024 * 1024
const blink_ms = 600

// default_font_pt is Ghostty's default font size, in points.
const default_font_pt = 13.0

@[heap]
struct App {
mut:
	ctx      &gg.Context          = unsafe { nil }
	s        &Session             = unsafe { nil }
	renderer &Renderer            = unsafe { nil }
	keyboard &Keyboard            = unsafe { nil }
	mouse    &Mouse               = unsafe { nil }
	selector &Selector            = unsafe { nil }
	clip     &SystemClipboard     = unsafe { nil }
	paste_cb &clipboard.Clipboard = unsafe { nil }
	m        Metrics
	// font_size is the text size in pixels, derived from font_pt (points).
	font_size  int
	font_pt    f64
	default_pt f64
	win_w      int
	win_h      int
	// last_input is when the cursor last stopped blinking (ms).
	last_input i64
	freed      bool
	// fonts is the primary font choice; fallbacks are the paths of the fonts
	// for characters it lacks, in order of preference.
	fonts     FontChoice
	fallbacks []string
	verbose   bool
}

// zoom changes the font size by `delta_pt` points (0 resets it), then
// re-measures the cells and resizes the terminal to the new grid.
fn (mut app App) zoom(delta_pt f64) ! {
	pt := if delta_pt == 0 { app.default_pt } else { clamp_pt(app.font_pt + delta_pt) }
	if pt == app.font_pt {
		return
	}
	app.font_pt = pt
	app.font_size = pt_to_px(pt)
	app.measure()
	cols, rows := app.grid(app.win_w, app.win_h)
	app.s.resize(cols, rows, app.m.cell_w, app.m.cell_h)!
	app.renderer.built = false
}

// measure derives the cell size from the loaded font.
fn (mut app App) measure() {
	ctx := app.ctx
	ctx.set_text_cfg(gg.TextCfg{ size: app.font_size })
	adv := ctx.text_width_f('M')
	mut asc, mut desc, mut lh := f32(0), f32(0), f32(0)
	if !isnil(ctx.ft) {
		asc, desc, lh = ctx.ft.ascender, ctx.ft.descender, ctx.ft.line_height
	}
	scale := if ctx.scale > 0 { ctx.scale } else { f32(1) }
	cell_w := int(math.max(1, math.round(adv)))
	cell_h := int(math.max(1, math.ceil(lh / scale)))
	text_h := int(math.ceil((asc + desc) / scale))
	app.m = Metrics{
		cell_w:   cell_w
		cell_h:   cell_h
		pad:      pad
		baseline: math.max(0, (cell_h - text_h) / 2) + int(math.round(asc / scale))
	}
}

// grid returns the grid size that fits the window.
fn (app &App) grid(w int, h int) (u16, u16) {
	cols := math.max(1, (w - 2 * app.m.pad) / app.m.cell_w)
	rows := math.max(1, (h - 2 * app.m.pad) / app.m.cell_h)
	return u16(math.min(cols, 0xffff)), u16(math.min(rows, 0xffff))
}

fn (mut app App) start(cols u16, rows u16) ! {
	app.s = Session.new(cols: cols, rows: rows, cell_w: app.m.cell_w, cell_h: app.m.cell_h)!
	app.renderer = Renderer.new()!
	app.keyboard = Keyboard.new()!
	app.mouse = Mouse.new()!
	app.selector = Selector.new()!
	// OSC 52 / Kitty clipboard: programs may write, reading is denied.
	app.clip = SystemClipboard.attach(mut app.s.term)!
	app.last_input = time.ticks()
}

fn (mut app App) frame() ! {
	mut s := app.s
	// Window resized: new grid for the terminal and the pty.
	size := app.ctx.window_size()
	if size.width != app.win_w || size.height != app.win_h {
		app.win_w, app.win_h = size.width, size.height
		cols, rows := app.grid(size.width, size.height)
		s.resize(cols, rows, app.m.cell_w, app.m.cell_h)!
	}
	// A key press whose char event never came is sent now.
	s.write(app.keyboard.flush(s.term)!)
	s.pump(max_pty_bytes_per_frame) or { s.exited = true }
	if !s.exited {
		if _ := s.pty.exit_code() {
			s.exited = true
		}
	}
	if s.exited {
		app.ctx.quit()
		return
	}
	if s.title_dirty {
		s.title_dirty = false
		title := s.term.title() or { '' }
		gg.set_window_title(if title == '' { 'ghostling' } else { title })
	}
	blink_on := ((time.ticks() - app.last_input) / blink_ms) % 2 == 0
	app.renderer.build(s.term, app.m, blink_on)!
	app.ctx.begin()
	app.renderer.draw(app.ctx, app.font_size, app.fallbacks)
	app.ctx.end()
}

fn (mut app App) event(e &gg.Event) ! {
	mut s := app.s
	mut kb := app.keyboard
	mut t := s.term
	match e.typ {
		.key_down {
			app.last_input = time.ticks()
			kb.swallow_char = false
			s.write(kb.flush(t)!)
			if app.shortcut(e)! {
				_, ucp := map_key(e.key_code)
				kb.swallow_char = ucp != 0
				return
			}
			s.write(kb.key_down(t, e.key_code, e.modifiers, e.key_repeat)!)
		}
		.char {
			s.write(kb.char(t, e.char_code, e.modifiers)!)
		}
		.key_up {
			s.write(kb.key_up(t, e.key_code, e.modifiers)!)
		}
		.mouse_down, .mouse_up {
			s.write(kb.flush(t)!)
			btn := map_button(e.mouse_button) or { return }
			down := e.typ == .mouse_down
			app.mouse.held[int(e.mouse_button)] = down
			if e.mouse_button == .left && app.selecting(t, e)! {
				if down {
					app.selector.down(mut t, s, app.m, e.mouse_x, e.mouse_y)!
				} else {
					app.selector.up(mut t, s, app.m, e.mouse_x, e.mouse_y)!
				}
			} else if t.mouse_tracking()! {
				action := if down {
					libghostty.MouseAction.press
				} else {
					libghostty.MouseAction.release
				}
				s.write(app.mouse.encode(t, s, app.m, action, btn, e.mouse_x, e.mouse_y,
					e.modifiers)!)
			}
		}
		.mouse_move {
			if app.selector.active {
				app.selector.move(mut t, s, app.m, e.mouse_x, e.mouse_y)!
			} else if t.mouse_tracking()! {
				s.write(app.mouse.encode(t, s, app.m, .motion, app.mouse.held_button(),
					e.mouse_x, e.mouse_y, e.modifiers)!)
			}
		}
		.mouse_scroll {
			app.mouse.scroll_acc += e.scroll_y
			steps := int(app.mouse.scroll_acc)
			if steps == 0 {
				return
			}
			app.mouse.scroll_acc -= f32(steps)
			if t.mouse_tracking()! {
				// Wheel up/down are buttons 4/5, sent as press + release.
				btn := if steps > 0 {
					libghostty.MouseButton.four
				} else {
					libghostty.MouseButton.five
				}
				for _ in 0 .. math.abs(steps) {
					s.write(app.mouse.encode(t, s, app.m, .press, btn, e.mouse_x, e.mouse_y,
						e.modifiers)!)
					s.write(app.mouse.encode(t, s, app.m, .release, btn, e.mouse_x,
						e.mouse_y, e.modifiers)!)
				}
			} else {
				// Positive scroll_y is wheel up, i.e. back into history.
				s.term.scroll_viewport_delta(-steps * 3)!
			}
		}
		else {}
	}
}

// selecting reports whether the left button selects text instead of going
// to the program: always, unless the program tracks the mouse; Shift
// selects even then, as in most terminals.
fn (app &App) selecting(t &libghostty.Terminal, e &gg.Event) !bool {
	return !t.mouse_tracking()! || mods_from_gg(e.modifiers).has(.shift)
}

// copy puts the selected text on the system clipboard.
fn (mut app App) copy() ! {
	text := app.selector.text(app.s.term)!
	if text == '' {
		return
	}
	if isnil(app.paste_cb) {
		app.paste_cb = clipboard.new()
	}
	app.paste_cb.copy(text)
}

// shortcut handles the emulator's own key bindings and reports whether the
// key was consumed: Ctrl+Shift+C copies the selection, Ctrl+Shift+V pastes,
// Shift+PageUp/PageDown/Home/End scroll the scrollback.
fn (mut app App) shortcut(e &gg.Event) !bool {
	mods := mods_from_gg(e.modifiers)
	mut s := app.s
	if mods == (libghostty.Mods.ctrl | .shift) && e.key_code == .v {
		app.paste()!
		return true
	}
	if mods == (libghostty.Mods.ctrl | .shift) && e.key_code == .c {
		app.copy()!
		return true
	}
	// Zoom, like Ghostty: Ctrl+= / Ctrl++ bigger, Ctrl+- smaller, Ctrl+0 reset.
	if mods == libghostty.Mods.ctrl || mods == (libghostty.Mods.ctrl | .shift) {
		match e.key_code {
			.equal, .kp_add {
				app.zoom(1)!
				return true
			}
			.minus, .kp_subtract {
				app.zoom(-1)!
				return true
			}
			._0, .kp_0 {
				if mods == libghostty.Mods.ctrl {
					app.zoom(0)!
					return true
				}
			}
			else {}
		}
	}
	if mods == libghostty.Mods.shift {
		match e.key_code {
			.page_up { s.term.scroll_viewport_delta(-(int(s.rows) - 1))! }
			.page_down { s.term.scroll_viewport_delta(int(s.rows) - 1)! }
			.home { s.term.scroll_viewport_top()! }
			.end { s.term.scroll_viewport_bottom()! }
			else { return false }
		}
		return true
	}
	return false
}

// paste writes the system clipboard to the program, bracketed if the
// program asked for bracketed paste. It is user-initiated, so text with
// newlines is allowed. The `.text` source writes text even when the program
// enabled Kitty paste events, which would need clipboard read access.
fn (mut app App) paste() ! {
	if isnil(app.paste_cb) {
		app.paste_cb = clipboard.new()
	}
	text := app.paste_cb.paste()
	if text == '' {
		return
	}
	mut s := app.s
	s.term.scroll_viewport_bottom()!
	s.term.paste(libghostty.Paste{
		source:       .text
		mimes:        ['text/plain']
		reader:       fn [text] (_ string, mut w io.Writer) ! {
			w.write(text.bytes())!
		}
		allow_unsafe: true
	})!
}

fn (mut app App) free() {
	if app.freed {
		return
	}
	app.freed = true
	if !isnil(app.clip) {
		app.clip.free()
	}
	if !isnil(app.paste_cb) {
		app.paste_cb.free()
	}
	if !isnil(app.mouse) {
		app.mouse.free()
	}
	if !isnil(app.selector) {
		app.selector.free()
	}
	if !isnil(app.keyboard) {
		app.keyboard.free()
	}
	if !isnil(app.renderer) {
		app.renderer.free()
	}
	if !isnil(app.s) {
		app.s.free()
	}
}

fn main() {
	mut font_pt := ghostty_config_font_size() or { default_font_pt }
	mut font_path := ''
	mut smoke := false
	mut verbose := false
	args := os.args[1..]
	for i := 0; i < args.len; i++ {
		match args[i] {
			'--smoke' {
				smoke = true
			}
			'-v', '--verbose' {
				verbose = true
			}
			'--font' {
				i++
				font_path = args[i] or { '' }
			}
			'--font-size' {
				i++
				value := args[i] or { '' }
				// atof64, not .f64(): `12pt` is no number (f64() reads 12). The
				// comparison also refuses NaN and infinity.
				font_pt = strconv.atof64(value) or { 0 }
				if !(font_pt > 0 && font_pt < 1000) {
					eprintln('ghostling: --font-size needs a number of points between 0 and 1000, not "${value}"')
					exit(2)
				}
			}
			'-h', '--help' {
				println('usage: ghostling [--font PATH] [--font-size POINTS] [--verbose] [--smoke]\n' +
					'  --font also reads \$GHOSTLING_FONT; default: an installed Nerd Font Mono, else monospace')
				return
			}
			else {
				eprintln('ghostling: unknown argument "${args[i]}"')
				exit(2)
			}
		}
	}
	// PNG decoding (Kitty graphics), secure random and logging hooks.
	// Process-global; must happen before any terminal is created.
	host.install_defaults() or { eprintln('ghostling: install_defaults: ${err}') }
	if smoke {
		run_smoke() or {
			eprintln('smoke: FAIL: ${err}')
			exit(1)
		}
		return
	}
	fonts := choose_fonts(font_path)
	mut app := &App{
		font_pt:    clamp_pt(if font_pt > 0 { font_pt } else { default_font_pt })
		default_pt: clamp_pt(if font_pt > 0 { font_pt } else { default_font_pt })
		fonts:      fonts
		verbose:    verbose
	}
	app.font_size = pt_to_px(app.font_pt)
	app.ctx = gg.new_context(
		width:                 960
		height:                600
		window_title:          'ghostling'
		bg_color:              gg.Color{0x1d, 0x1f, 0x21, 255}
		font_path:             fonts.regular
		custom_bold_font_path: fonts.bold
		user_data:             app
		init_fn:               on_init
		frame_fn:              on_frame
		event_fn:              on_event
		cleanup_fn:            on_cleanup
	)
	app.ctx.run()
	app.free()
}

fn clamp_pt(pt f64) f64 {
	return math.min(72.0, math.max(5.0, pt))
}

// pt_to_px converts a size in points to pixels at 96 DPI, like Ghostty.
fn pt_to_px(pt f64) int {
	return int(math.round(pt * 96.0 / 72.0))
}

// ghostty_config_font_size reads `font-size` from Ghostty's config, so
// ghostling starts at the size you use in Ghostty.
fn ghostty_config_font_size() ?f64 {
	base := os.getenv_opt('XDG_CONFIG_HOME') or { os.join_path(os.home_dir(), '.config') }
	for name in ['config', 'config.ghostty'] {
		lines := os.read_lines(os.join_path(base, 'ghostty', name)) or { continue }
		for line in lines {
			l := line.trim_space()
			if l.starts_with('font-size') && l.contains('=') {
				v := l.all_after('=').trim_space().f64()
				if v > 0 {
					return v
				}
			}
		}
	}
	return none
}

fn on_init(mut app App) {
	app.load_fallback_fonts(app.fonts, app.verbose)
	app.measure()
	size := app.ctx.window_size()
	app.win_w, app.win_h = size.width, size.height
	cols, rows := app.grid(size.width, size.height)
	app.start(cols, rows) or {
		eprintln('ghostling: ${err}')
		app.ctx.quit()
	}
}

fn on_frame(mut app App) {
	if isnil(app.s) {
		return
	}
	app.frame() or { eprintln('ghostling: ${err}') }
}

fn on_event(e &gg.Event, mut app App) {
	if isnil(app.s) || app.s.exited {
		return
	}
	app.event(e) or { eprintln('ghostling: ${err}') }
}

fn on_cleanup(mut app App) {
	app.free()
}
