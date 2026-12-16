module main

import gg
import libghostty

// Metrics is the cell geometry the grid is laid out with, in logical pixels.
struct Metrics {
	cell_w int = 8
	cell_h int = 16
	// pad is the margin between the window edge and the grid.
	pad int
	// baseline is the offset of the text's baseline inside a cell, which
	// centres the primary font's ascender..descender box vertically. Every
	// font is drawn on it, so fallback characters line up with the others.
	baseline int
}

// DrawRect is a filled rectangle of a frame.
struct DrawRect {
	x     f32
	y     f32
	w     f32
	h     f32
	color gg.Color
}

// DrawGlyph is one cell's text of a frame; `y` is its baseline.
struct DrawGlyph {
	x     int
	y     int
	col   int
	row   int
	text  string
	color gg.Color
	bold  bool
}

// Frame is everything to draw, in drawing order: background, cell
// backgrounds and block cursor, glyphs, then decorations and the other
// cursor shapes. Building it does not need a window, so `--smoke` can check
// it too.
struct Frame {
mut:
	bg       gg.Color
	rects    []DrawRect
	glyphs   []DrawGlyph
	overlays []DrawRect
}

// Renderer owns the render state the frame is built from.
struct Renderer {
mut:
	rs    &libghostty.RenderState
	frame Frame
	// What the current frame was built from, to skip rebuilding it while
	// nothing changed.
	built      bool
	last_cur   libghostty.RenderCursor
	last_blink bool
}

fn Renderer.new() !&Renderer {
	return &Renderer{
		rs: libghostty.RenderState.new()!
	}
}

fn (mut r Renderer) free() {
	r.rs.free()
}

// build snapshots the terminal into the render state and turns it into
// `r.frame`. `blink_on` is the current phase of a blinking cursor.
fn (mut r Renderer) build(t &libghostty.Terminal, m Metrics, blink_on bool) ! {
	r.rs.update(t)!
	colors := r.rs.colors()!
	cur := r.rs.cursor()!
	if r.built && r.rs.dirty()! == .clean && cur == r.last_cur && blink_on == r.last_blink {
		return
	}
	r.built, r.last_cur, r.last_blink = true, cur, blink_on
	cursor_color := rgb(if colors.cursor_has_value { colors.cursor } else { colors.foreground })
	show_cursor := cur.visible && cur.viewport_has_value && (!cur.blinking || blink_on)

	r.frame.bg = rgb(colors.background)
	r.frame.rects.clear()
	r.frame.glyphs.clear()
	r.frame.overlays.clear()
	cw, ch := f32(m.cell_w), f32(m.cell_h)

	for row in r.rs.rows()! {
		y := row.y
		for cell in row.cells()! {
			x := cell.x
			st := cell.style
			// Cell colors come resolved against the palette and defaults; a
			// cell without its own background has `bg == none`.
			mut fg := cell.fg
			mut bg := cell.bg or { colors.background }
			mut has_bg := cell.bg != none
			if st.inverse() {
				fg, bg = bg, fg
				has_bg = true
			}
			if cell.selected {
				fg, bg = bg, fg
				has_bg = true
			}
			px := m.pad + x * m.cell_w
			py := m.pad + y * m.cell_h
			if has_bg {
				r.frame.rects << DrawRect{px, py, cw, ch, rgb(bg)}
			}
			mut fg_color := rgb(fg)
			if st.faint() {
				fg_color = gg.Color{fg_color.r, fg_color.g, fg_color.b, 140}
			}
			is_cursor := show_cursor && x == cur.viewport_x && y == cur.viewport_y
			if is_cursor && cur.visual_style == .block {
				r.frame.rects << DrawRect{px, py, cw, ch, cursor_color}
				fg_color = rgb(bg)
			}
			if cell.text != '' {
				text := cell.text
				if text != ' ' {
					r.frame.glyphs << DrawGlyph{
						x:     px
						y:     py + m.baseline
						col:   x
						row:   y
						text:  text
						color: fg_color
						bold:  st.bold()
					}
				}
			}
			if st.underline() != .none {
				r.frame.overlays << DrawRect{px, py + ch - 2, cw, 1, fg_color}
			}
			if st.strikethrough() {
				r.frame.overlays << DrawRect{px, py + ch / 2, cw, 1, fg_color}
			}
			if is_cursor {
				match cur.visual_style {
					.bar {
						r.frame.overlays << DrawRect{px, py, 2, ch, cursor_color}
					}
					.underline {
						r.frame.overlays << DrawRect{px, py + ch - 2, cw, 2, cursor_color}
					}
					.block_hollow {
						r.frame.overlays << DrawRect{px, py, cw, 1, cursor_color}
						r.frame.overlays << DrawRect{px, py + ch - 1, cw, 1, cursor_color}
						r.frame.overlays << DrawRect{px, py, 1, ch, cursor_color}
						r.frame.overlays << DrawRect{px + cw - 1, py, 1, ch, cursor_color}
					}
					// A block cursor is drawn by swapping cell colors above. Cursor
					// styles added by a newer libghostty fall back to that, too.
					else {}
				}
			}
		}
	}
	// The whole frame was consumed, so the next update reports fresh changes.
	r.rs.clean()!
}

// row_text returns the text of viewport row `y` from the last `build`.
fn (mut r Renderer) row_text(y int) !string {
	for row in r.rs.rows()! {
		if row.y == y {
			return row.text()!
		}
	}
	return error('row ${y} out of range')
}

// draw submits `r.frame` to gg, with `fallbacks` for characters the primary
// font lacks. It must run between ctx.begin() and ctx.end().
fn (r &Renderer) draw(ctx &gg.Context, font_size int, fallbacks []string) {
	size := ctx.window_size()
	ctx.draw_rect_filled(0, 0, size.width, size.height, r.frame.bg)
	for rect in r.frame.rects {
		ctx.draw_rect_filled(rect.x, rect.y, rect.w, rect.h, rect.color)
	}
	for g in r.frame.glyphs {
		ctx.draw_text(g.x, g.y, g.text, gg.TextCfg{
			color:          g.color
			size:           font_size
			bold:           g.bold
			family:         font_for(ctx.ft, fallbacks, g.text, g.bold)
			vertical_align: .baseline
		})
	}
	for rect in r.frame.overlays {
		ctx.draw_rect_filled(rect.x, rect.y, rect.w, rect.h, rect.color)
	}
}

fn rgb(c libghostty.ColorRGB) gg.Color {
	return gg.Color{c.r, c.g, c.b, 255}
}
