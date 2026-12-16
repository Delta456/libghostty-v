module main

import gg
import os
import text.shape

// Font selection and fallback.
//
// gg uses one font per style. Terminal output routinely mixes scripts and
// symbol sets that no single font covers (Nerd Font icons in prompts, box
// drawing, CJK, symbols), so after gg has loaded the primary font we load
// fallback fonts too: a character missing from the primary font is drawn with
// the first fallback that has it.

// FontChoice is the primary regular and bold font files.
struct FontChoice {
	regular string
	bold    string
}

// fallback_probes are characters whose presence decides which fallback fonts
// are worth loading; for each, the first installed font covering it is used.
const fallback_probes = [
	u32(0xe0b0), // Powerline separator (Nerd Fonts)
	0xf07c, // Nerd Font "folder open" icon (Font Awesome range)
	0xf418, // Nerd Font git branch icon (Octicons range)
	0xe5ff, // Nerd Font folder (Seti-UI range)
	0x2714, // heavy check mark (Dingbats)
	0x28ff, // Braille (spinners, plots)
	0x6587, // CJK ideograph
	0xd55c, // Hangul syllable
	0x0915, // Devanagari
]!

// load_fallback_fonts loads the fallback fonts into gg and lists the ones that
// work in `app.fallbacks`. Call it once gg has created its fonts (in init_fn).
fn (mut app App) load_fallback_fonts(primary FontChoice, verbose bool) {
	if isnil(app.ctx.ft) {
		return
	}
	mut seen := [primary.regular, primary.bold]
	mut paths := []string{}
	mut blank := []string{}
	for cp in fallback_probes {
		if p := fc_cover(cp, mut blank) {
			if p !in seen {
				seen << p
				paths << p
			}
		}
	}
	// A broad general-purpose font last, for anything still missing.
	for p in ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', find_font('')] {
		if p != '' && p !in seen && usable(p) {
			seen << p
			paths << p
		}
	}
	for p in paths {
		// Selecting a font by its path loads it.
		app.ctx.set_text_cfg(gg.TextCfg{ family: p })
		if p !in app.ctx.ft.fonts_map {
			continue
		}
		app.fallbacks << p
		if verbose {
			eprintln('ghostling: fallback font ${p}')
		}
	}
	if verbose {
		eprintln('ghostling: primary font ${primary.regular} (bold: ${primary.bold})')
	}
}

// font_for returns the path of the fallback font to draw a cell's `text` with,
// or '' when the primary font has its first character or no font does.
fn font_for(ft &gg.FT, fallbacks []string, text string, bold bool) string {
	if text[0] < 0x80 || isnil(ft) {
		return ''
	}
	first := text.runes()[0]
	id := if bold { ft.font_bold } else { ft.font_normal }
	if ft.fonts[id].has_glyph(first) {
		return ''
	}
	for p in fallbacks {
		if ft.fonts[ft.fonts_map[p]].has_glyph(first) {
			return p
		}
	}
	return ''
}

// choose_fonts picks the primary font: `--font PATH`, then `$GHOSTLING_FONT`,
// then an installed Nerd Font Mono (so prompt icons render from the primary
// font at the right width), then fontconfig's `monospace`.
fn choose_fonts(flag_path string) FontChoice {
	if flag_path != '' {
		return FontChoice{flag_path, sibling_bold(flag_path)}
	}
	if env := os.getenv_opt('GHOSTLING_FONT') {
		if os.is_file(env) {
			return FontChoice{env, sibling_bold(env)}
		}
		eprintln('ghostling: GHOSTLING_FONT="${env}" is not a file, ignoring it')
	}
	if regular := fc_list_first(':spacing=100:style=Regular', 'Nerd Font Mono') {
		family := fc_family(regular)
		bold := fc_list_first(':family=${family}:style=Bold', '') or { '' }
		return FontChoice{regular, bold}
	}
	return FontChoice{find_font(''), find_font('bold')}
}

// sibling_bold guesses the bold file next to a regular font file
// (`Foo-Regular.ttf` -> `Foo-Bold.ttf`).
fn sibling_bold(path string) string {
	for from in ['-Regular.', 'Regular.', '-Book.'] {
		if path.contains(from) {
			cand := path.replace(from, from.replace('Regular', 'Bold').replace('Book', 'Bold'))
			if os.is_file(cand) {
				return cand
			}
		}
	}
	return ''
}

// usable reports whether gg can draw with the file: TrueType/OpenType
// outlines, not color emoji fonts.
fn usable(path string) bool {
	lower := path.to_lower()
	if !(lower.ends_with('.ttf') || lower.ends_with('.otf') || lower.ends_with('.ttc')) {
		return false
	}
	return !lower.contains('coloremoji') && !lower.contains('color-emoji')
		&& os.is_file(path)
}

// fc_list_first returns the first file of `fc_list`.
fn fc_list_first(pattern string, family_has string) ?string {
	files := fc_list(pattern, family_has)
	return if files.len > 0 { files[0] } else { none }
}

// fc_list returns the usable font files matching `pattern` whose family
// contains `family_has` (any family if empty), in a stable order.
fn fc_list(pattern string, family_has string) []string {
	res := os.exec(['fc-list', pattern, 'family', 'file'])
	if res.exit_code != 0 {
		return []
	}
	mut files := []string{}
	for line in res.output.split_into_lines() {
		parts := line.split(': ')
		if parts.len < 2 {
			continue
		}
		file := parts[0].trim_space()
		fam := parts[1..].join(': ')
		if family_has != '' && !fam.contains(family_has) {
			continue
		}
		// "Propo" Nerd Font variants have proportional icons; avoid them.
		if fam.contains('Propo') || !usable(file) {
			continue
		}
		files << file
	}
	// Stable order, with files named "Regular" first (a font collection or
	// family can list every weight under the same style query).
	files.sort_with_compare(fn (a &string, b &string) int {
		ra := a.contains('Regular')
		rb := b.contains('Regular')
		if ra != rb {
			return if ra { -1 } else { 1 }
		}
		return compare_strings(a, b)
	})
	return files
}

// fc_family returns the first family name of a font file.
fn fc_family(path string) string {
	res := os.exec(['fc-query', '-f', '%{family[0]}', path])
	return if res.exit_code == 0 { res.output.trim_space() } else { '' }
}

// fc_cover returns an installed font that can draw `cp`, preferring monospace
// fonts. It adds the fonts that can't to `blank`, and skips those already there.
fn fc_cover(cp u32, mut blank []string) ?string {
	hex := '${cp:x}'
	// Regular faces first: an alphabetical pick would otherwise often be a
	// Bold or Italic file.
	for pattern in [':spacing=100:style=Regular:charset=${hex}', ':style=Regular:charset=${hex}',
		':spacing=100:charset=${hex}', ':charset=${hex}'] {
		for f in fc_list(pattern, '') {
			if f in blank {
				continue
			}
			if draws(f, rune(cp)) {
				return f
			}
			blank << f
		}
	}
	return none
}

// draws reports whether gg can draw the font's glyph for `cp`. V's font code
// loads CID-keyed OpenType fonts, such as Noto Sans CJK, but draws nothing.
fn draws(path string, cp rune) bool {
	f := shape.load_font_file(path) or { return false }
	return f.has_glyph(cp) && !f.rasterize(f.glyph_index(cp), 16, 0, 0).is_empty()
}

// find_font asks fontconfig for a monospace font (`style` '' or 'bold'),
// falling back to common paths. Only TrueType/OpenType files work with gg.
fn find_font(style string) string {
	pattern := if style == '' { 'monospace' } else { 'monospace:${style}' }
	res := os.exec(['fc-match', '-f', '%{file}', pattern])
	if res.exit_code == 0 {
		p := res.output.trim_space()
		if usable(p) {
			return p
		}
	}
	suffix := if style == '' { '' } else { '-Bold' }
	liberation := if style == '' { 'Regular' } else { 'Bold' }
	for p in [
		'/usr/share/fonts/truetype/dejavu/DejaVuSansMono${suffix}.ttf',
		'/usr/share/fonts/TTF/DejaVuSansMono${suffix}.ttf',
		'/usr/share/fonts/dejavu/DejaVuSansMono${suffix}.ttf',
		'/usr/share/fonts/truetype/liberation/LiberationMono-${liberation}.ttf',
		'/System/Library/Fonts/Menlo.ttc',
	] {
		if os.is_file(p) {
			return p
		}
	}
	return ''
}
