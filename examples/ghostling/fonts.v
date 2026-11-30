module main

import os

// Font selection and fallback.
//
// gg draws text with fontstash, which uses one font per style. Terminal
// output routinely mixes scripts and symbol sets that no single font covers
// (Nerd Font icons in prompts, box drawing, CJK, symbols), so after gg has
// loaded the primary font we register fallback fonts with fontstash: a glyph
// missing from the primary font is drawn from the first fallback that has it.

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
	0x2800, // Braille (spinners, plots)
	0x4e2d, // CJK ideograph
	0xac00, // Hangul syllable
	0x0915, // Devanagari
]!

// load_fallback_fonts registers fallback fonts with gg's fontstash context
// for every style. Call it once gg has created its fonts (in init_fn).
fn (mut app App) load_fallback_fonts(primary FontChoice, verbose bool) {
	if isnil(app.ctx.ft) || isnil(app.ctx.ft.fons) {
		return
	}
	fons := app.ctx.ft.fons
	mut seen := [primary.regular, primary.bold]
	mut paths := []string{}
	for cp in fallback_probes {
		if p := fc_cover(cp) {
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
	mut bases := []int{}
	for id in [app.ctx.ft.font_normal, app.ctx.ft.font_bold, app.ctx.ft.font_mono,
		app.ctx.ft.font_italic] {
		if id >= 0 && id !in bases {
			bases << id
		}
	}
	for i, p in paths {
		data := os.read_bytes(p) or { continue }
		// fontstash keeps a pointer to the data: keep it alive in the app.
		app.font_data << data
		id := fons.add_font_mem('fallback-${i}', data, false)
		if id < 0 {
			continue
		}
		for base in bases {
			fons.add_fallback_font(base, id)
		}
		if verbose {
			eprintln('ghostling: fallback font ${p}')
		}
	}
	if verbose {
		eprintln('ghostling: primary font ${primary.regular} (bold: ${primary.bold})')
	}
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

// usable reports whether stb_truetype (used by fontstash) can load the file:
// TrueType/OpenType outlines, not bitmap-only color emoji fonts.
fn usable(path string) bool {
	lower := path.to_lower()
	if !(lower.ends_with('.ttf') || lower.ends_with('.otf') || lower.ends_with('.ttc')) {
		return false
	}
	return !lower.contains('coloremoji') && !lower.contains('color-emoji')
		&& os.is_file(path)
}

// fc_list_first returns the first usable font file matching `pattern` whose
// family contains `family_has` (any family if empty), in a stable order.
fn fc_list_first(pattern string, family_has string) ?string {
	res := os.exec(['fc-list', pattern, 'family', 'file'])
	if res.exit_code != 0 {
		return none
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
	return if files.len > 0 { files[0] } else { none }
}

// fc_family returns the first family name of a font file.
fn fc_family(path string) string {
	res := os.exec(['fc-query', '-f', '%{family[0]}', path])
	return if res.exit_code == 0 { res.output.trim_space() } else { '' }
}

// fc_cover returns an installed font that has a glyph for `cp`, preferring
// monospace fonts.
fn fc_cover(cp u32) ?string {
	hex := '${cp:x}'
	// Regular faces first: an alphabetical pick would otherwise often be a
	// Bold or Italic file.
	for pattern in [':spacing=100:style=Regular:charset=${hex}', ':style=Regular:charset=${hex}',
		':spacing=100:charset=${hex}', ':charset=${hex}'] {
		if f := fc_list_first(pattern, '') {
			return f
		}
	}
	return none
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
