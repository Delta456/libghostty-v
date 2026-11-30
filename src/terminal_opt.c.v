module libghostty

// Terminal option setters wrapping `ghostty_terminal_set` (`terminal.h`).
// Methods are ordered alphabetically. Effect callbacks are registered with
// the `on_*` methods in terminal_effect.c.v.
//
// Setters taking `?T` restore libghostty's default for the option when
// passed `none`.

// set_apc_max_bytes sets the maximum bytes the APC handler buffers for all
// protocols, protecting against unbounded allocation. `none` removes all
// overrides and reverts to the built-in defaults.
pub fn (mut t Terminal) set_apc_max_bytes(limit ?uint) ! {
	t.set_opt_size(.apc_max_bytes, limit)!
}

// set_apc_max_bytes_kitty sets the maximum bytes the APC handler buffers
// for Kitty graphics protocol data. `none` reverts to the built-in default.
pub fn (mut t Terminal) set_apc_max_bytes_kitty(limit ?uint) ! {
	t.set_opt_size(.apc_max_bytes_kitty, limit)!
}

// set_checksum_flags sets how DECRQCRA screen checksums are calculated
// (`checksum_*` bits), both now and after a reset. Zero, the default, is
// how a real DEC terminal calculates them. Programs can change it with
// XTCHECKSUM until the next reset. Undefined bits return `.invalid_value`.
pub fn (mut t Terminal) set_checksum_flags(flags ChecksumFlags) ! {
	v := u8(flags)
	t.set_opt(.xt_checksum_extension, &v)!
}

// set_checksum_report enables or disables replies to screen checksum
// requests (DECRQCRA, CSI Pi ; Pg ; Pt ; Pl ; Pb ; Pr * y), used by test
// suites such as vttest. Disabled by default because a program can
// checksum one cell at a time and read back the whole screen, including
// output from other programs. While disabled, XTCHECKSUM is ignored too.
pub fn (mut t Terminal) set_checksum_report(enabled bool) ! {
	t.set_opt(.xt_checksum_report, &enabled)!
}

// set_color_background sets the default background color; `none` unsets it.
pub fn (mut t Terminal) set_color_background(c ?ColorRGB) ! {
	t.set_opt_color(.color_background, c)!
}

// set_color_cursor sets the default cursor color; `none` unsets it.
pub fn (mut t Terminal) set_color_cursor(c ?ColorRGB) ! {
	t.set_opt_color(.color_cursor, c)!
}

// set_color_foreground sets the default foreground color; `none` unsets it.
pub fn (mut t Terminal) set_color_foreground(c ?ColorRGB) ! {
	t.set_opt_color(.color_foreground, c)!
}

// set_color_palette sets the default 256-color palette; `none` restores
// the built-in default palette.
pub fn (mut t Terminal) set_color_palette(palette ?Palette) ! {
	if p := palette {
		cp := p.to_c()
		t.set_opt(.color_palette, &cp[0])!
	} else {
		t.set_opt(.color_palette, unsafe { nil })!
	}
}

// set_continuation_max_bytes sets the maximum number of replay-safe VT
// continuation bytes retained. Tracking must be enabled before writing
// input that leaves the parser or UTF-8 decoder unfinished. Zero disables
// tracking.
pub fn (mut t Terminal) set_continuation_max_bytes(limit uint) ! {
	t.set_opt(.continuation_max_bytes, &limit)!
}

// set_default_cursor_blink sets whether DECSCUSR reset (CSI 0 q) selects a
// blinking cursor. `none` restores the built-in default of not blinking.
pub fn (mut t Terminal) set_default_cursor_blink(blink ?bool) ! {
	t.set_opt_bool(.default_cursor_blink, blink)!
}

// set_default_cursor_style sets the cursor style selected by DECSCUSR reset
// (CSI 0 q). `none` restores the built-in block cursor.
pub fn (mut t Terminal) set_default_cursor_style(style ?CursorStyle) ! {
	if s := style {
		v := i32(s)
		t.set_opt(.default_cursor_style, &v)!
	} else {
		t.set_opt(.default_cursor_style, unsafe { nil })!
	}
}

// set_glyph_protocol enables or disables Glyph Protocol APC handling. It
// is disabled by default because registered glyphs change what the terminal
// draws, so an application has to opt in. Disabling clears the glyph
// glossary.
pub fn (mut t Terminal) set_glyph_protocol(enabled bool) ! {
	t.set_opt(.glyph_protocol, &enabled)!
}

// set_kitty_clipboard_write_max_bytes sets the maximum decoded bytes of a
// Terminal.new Kitty clipboard protocol (OSC 5522) write; an in-flight write keeps
// the limit it started with. Doesn't affect OSC 52. `none` restores the
// default of 64 MiB; `max_u64` removes the limit.
pub fn (mut t Terminal) set_kitty_clipboard_write_max_bytes(limit ?uint) ! {
	t.set_opt_size(.clipboard_write_max_bytes, limit)!
}

// set_kitty_image_medium_file enables or disables Kitty image loading via
// the file medium.
pub fn (mut t Terminal) set_kitty_image_medium_file(enabled bool) ! {
	t.set_opt(.kitty_image_medium_file, &enabled)!
}

// set_kitty_image_medium_shared_mem enables or disables Kitty image loading
// via the shared memory medium.
pub fn (mut t Terminal) set_kitty_image_medium_shared_mem(enabled bool) ! {
	t.set_opt(.kitty_image_medium_shared_mem, &enabled)!
}

// set_kitty_image_medium_temp_file enables Kitty image loading via the
// temporary file medium and allows files in `directory`, in addition to the
// system temporary directories (such as /tmp) that are always allowed.
// `none` disables the medium. An empty directory keeps the medium enabled
// for the system directories only.
pub fn (mut t Terminal) set_kitty_image_medium_temp_file(directory ?string) ! {
	t.set_opt_string(.kitty_image_medium_temp_file, directory)!
}

// set_kitty_image_storage_limit sets the Kitty image storage limit in bytes
// for all screens. Zero disables the Kitty graphics protocol, deleting all
// images and placements. `none` restores the default of 10 MB.
pub fn (mut t Terminal) set_kitty_image_storage_limit(limit ?u64) ! {
	if v := limit {
		t.set_opt(.kitty_image_storage_limit, &v)!
	} else {
		t.set_opt(.kitty_image_storage_limit, unsafe { nil })!
	}
}

// set_mode sets the current value of mode `m`. It doesn't change the value
// restored on reset; use `set_mode_default` for that.
pub fn (mut t Terminal) set_mode(m Mode, value bool) ! {
	t.set_opt_mode(.mode, m, value)!
}

// set_mode_default sets both the current value of mode `m` and the value
// it goes back to on reset (RIS restores every mode, DECSTR some of them).
// Modes that trigger actions or mirror other state can't have a default
// and return `.invalid_value`.
pub fn (mut t Terminal) set_mode_default(m Mode, value bool) ! {
	t.set_opt_mode(.mode_default, m, value)!
}

// set_pwd sets the terminal working directory manually. '' clears it.
pub fn (mut t Terminal) set_pwd(pwd string) ! {
	t.set_opt_string(.pwd, pwd)!
}

// set_resize_pull_scrollback controls whether a resize may pull rows out
// of scrollback back into the active area.
//
// When true (the default), growing rows reveals scrollback if the cursor is
// on the bottom row, and a column reflow that needs fewer rows reveals
// scrollback as well. When false, growing rows always appends blank rows at
// the bottom and a reflow keeps the top of the active area on the same
// content. Set it to false when the pty keeps its own screen buffer without
// scrollback (e.g. Windows ConPTY). Preserved across a full reset.
pub fn (mut t Terminal) set_resize_pull_scrollback(enabled bool) ! {
	t.set_opt(.resize_pull_scrollback, &enabled)!
}

// set_scrollback_max_bytes sets the approximate maximum scrollback
// allocation in bytes (page granularity). Lowering it may immediately drop
// history; zero disables scrollback. `none` restores the default of 10,000
// bytes (one page in practice); `max_u64` removes the limit.
pub fn (mut t Terminal) set_scrollback_max_bytes(limit ?uint) ! {
	t.set_opt_size(.scrollback_max_bytes, limit)!
}

// set_scrollback_max_lines sets the approximate maximum number of physical
// scrollback lines (page granularity). `none` or `max_u64` removes the line
// limit (there is none by default).
pub fn (mut t Terminal) set_scrollback_max_lines(limit ?uint) ! {
	t.set_opt_size(.scrollback_max_lines, limit)!
}

// set_selection sets the active screen selection; `none` clears it. The
// terminal converts it to tracked state immediately, so the selection's
// grid refs need not outlive this call.
pub fn (mut t Terminal) set_selection(sel ?Selection) ! {
	if s := sel {
		cs := s.to_c()
		t.set_opt(.selection, &cs)!
	} else {
		t.set_opt(.selection, unsafe { nil })!
	}
}

// set_terminfo_name sets the terminfo entry name reported for an XTGETTCAP
// "TN" query (e.g. "xterm-256color"), at most 128 bytes. '' clears it and
// leaves TN queries unanswered.
pub fn (mut t Terminal) set_terminfo_name(name string) ! {
	t.set_opt_string(.terminfo_name, name)!
}

// set_title sets the terminal title manually. '' clears it.
pub fn (mut t Terminal) set_title(title string) ! {
	t.set_opt_string(.title, title)!
}

// set_title_report enables or disables replies to CSI 21 t title queries.
// Disabled by default because a program could query a title it set and
// inject that text into the pty input stream.
pub fn (mut t Terminal) set_title_report(enabled bool) ! {
	t.set_opt(.title_report, &enabled)!
}

// set_unknown_max_bytes sets the bytes kept for each unsupported APC or OSC
// sequence passed to `on_unknown_sequence`. Zero (the default) disables
// capture. Longer sequences are still reported with `truncated` set.
pub fn (mut t Terminal) set_unknown_max_bytes(limit uint) ! {
	t.set_opt(.unknown_max_bytes, &limit)!
}

fn (t &Terminal) set_opt_size(opt TerminalOption, limit ?uint) ! {
	if v := limit {
		t.set_opt(opt, &v)!
	} else {
		t.set_opt(opt, unsafe { nil })!
	}
}

fn (t &Terminal) set_opt_bool(opt TerminalOption, value ?bool) ! {
	if v := value {
		t.set_opt(opt, &v)!
	} else {
		t.set_opt(opt, unsafe { nil })!
	}
}

fn (t &Terminal) set_opt_color(opt TerminalOption, c ?ColorRGB) ! {
	if v := c {
		cc := v.to_c()
		t.set_opt(opt, &cc)!
	} else {
		t.set_opt(opt, unsafe { nil })!
	}
}

// set_opt_string passes a borrowed GhosttyString; libghostty copies string
// options synchronously.
fn (t &Terminal) set_opt_string(opt TerminalOption, value ?string) ! {
	if v := value {
		s := gstr(v)
		t.set_opt(opt, &s)!
	} else {
		t.set_opt(opt, unsafe { nil })!
	}
}

fn (mut t Terminal) set_opt_mode(opt TerminalOption, m Mode, value bool) ! {
	cfg := C.GhosttyTerminalModeConfig{
		mode:  u16(m)
		value: value
	}
	t.set_opt(opt, &cfg)!
}
