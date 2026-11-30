module libghostty

import io

// Formatting terminal contents as plain text, VT sequences, or HTML
// (`formatter.h`).

fn C.ghostty_formatter_terminal_new(allocator &C.GhosttyAllocator, formatter &&C.GhosttyFormatterImpl, terminal &C.GhosttyTerminalImpl) i32
fn C.ghostty_formatter_set(formatter &C.GhosttyFormatterImpl, option i32, value voidptr) i32
fn C.ghostty_formatter_get(formatter &C.GhosttyFormatterImpl, option i32, out voidptr) i32
fn C.ghostty_formatter_format(formatter &C.GhosttyFormatterImpl, writer C.GhosttyWriter) i32
fn C.ghostty_formatter_format_buf(formatter &C.GhosttyFormatterImpl, buf &u8, buf_len uint, out_written &uint) i32
fn C.ghostty_formatter_format_alloc(formatter &C.GhosttyFormatterImpl, allocator &C.GhosttyAllocator, out_ptr &&u8, out_len &uint) i32
fn C.ghostty_formatter_free(formatter &C.GhosttyFormatterImpl)

// FormatterFormat is the output format (`GhosttyFormatterFormat`).
pub enum FormatterFormat as i32 {
	plain = 0
	vt    = 1
	html  = 2
}

// FormatterConfig configures `Formatter.new`. Unset fields keep
// libghostty's defaults (plain text, trimmed, not unwrapped, whole screen,
// `formatter_extras_default`).
@[params]
pub struct FormatterConfig {
pub:
	format    ?FormatterFormat
	unwrap    ?bool
	trim      ?bool
	selection ?Selection
	extras    ?FormatterExtras
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// FormatterExtras selects extra terminal state written in VT output
// (`GhosttyFormatterExtras`): `extras: .style | .hyperlink`. Plain text
// ignores them. HTML uses only `.palette`, which adds a `<style>` block
// defining all 256 palette colors (the C header says HTML ignores extras,
// but libghostty 1.0.2 writes it); pass `FormatterExtras.empty()` for a bare
// fragment.
@[flag]
pub enum FormatterExtras as u32 {
	palette          // the color palette
	modes            // terminal modes
	scrolling_region // the scrolling region
	tabstops         // tab stops
	pwd              // the working directory
	keyboard         // keyboard modes
	cursor           // the cursor position and style
	style            // cell styles
	hyperlink        // hyperlinks
	protection       // character protection
	kitty_keyboard   // Kitty keyboard flags
	charsets         // character sets
}

// formatter_extras_all writes every extra: the closest copy of the terminal.
pub const formatter_extras_all = FormatterExtras.palette | .modes | .scrolling_region | .tabstops | .pwd | .keyboard | .cursor | .style | .hyperlink | .protection | .kitty_keyboard | .charsets

// formatter_extras_default is what a new formatter writes: the palette, the
// cursor's style and the cursor's hyperlink (the pen the next text is written
// with, not the cells' styles, which VT output always has).
pub const formatter_extras_default = FormatterExtras.palette | .style | .hyperlink

// FormatterExtras.empty returns a `FormatterExtras` with no flags set. Use it in your code,
// where V does not resolve the built-in `FormatterExtras.zero()`.
pub fn FormatterExtras.empty() FormatterExtras {
	return FormatterExtras.zero()
}

// Formatter turns a terminal's screen contents into text. It borrows the
// terminal: the terminal must outlive the formatter, and output reflects
// the terminal state at the time `format*` is called.
@[heap; noinit]
pub struct Formatter {
mut:
	ptr       &C.GhosttyFormatterImpl = unsafe { nil }
	allocator &C.GhosttyAllocator     = unsafe { nil }
	// term is the terminal libghostty borrows: formatting after it is freed
	// would read freed memory, so the format calls check it first.
	term &Terminal = unsafe { nil }
}

// Formatter.new creates a formatter over the active screen of `t`.
//
// ```v
// mut f := Formatter.new(t, format: .plain, trim: true)!
// defer { f.free() }
// println(f.format_string()!)
// ```
pub fn Formatter.new(t &Terminal, cfg FormatterConfig) !&Formatter {
	mut f := &Formatter{
		allocator: cfg.allocator
		term:      t
	}
	check(C.ghostty_formatter_terminal_new(cfg.allocator, &f.ptr, t.ptr))!
	f.apply_config(cfg) or {
		f.free()
		return err
	}
	return f
}

// free releases the formatter. Safe to call more than once.
pub fn (mut f Formatter) free() {
	if !isnil(f.ptr) {
		C.ghostty_formatter_free(f.ptr)
		f.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyFormatter` handle.
pub fn (f &Formatter) raw() &C.GhosttyFormatterImpl {
	return f.ptr
}

// set_format sets the output format.
pub fn (mut f Formatter) set_format(format FormatterFormat) ! {
	v := i32(format)
	check(C.ghostty_formatter_set(f.ptr, i32(FormatterOption.emit), &v))!
}

// get_format returns the current output format.
pub fn (f &Formatter) get_format() !FormatterFormat {
	mut v := i32(0)
	check(C.ghostty_formatter_get(f.ptr, i32(FormatterOption.emit), &v))!
	return unsafe { FormatterFormat(v) }
}

// set_unwrap joins soft-wrapped rows into one logical line when true.
pub fn (mut f Formatter) set_unwrap(unwrap bool) ! {
	check(C.ghostty_formatter_set(f.ptr, i32(FormatterOption.unwrap), &unwrap))!
}

// get_unwrap reports whether soft-wrapped rows are joined into one line.
pub fn (f &Formatter) get_unwrap() !bool {
	mut v := false
	check(C.ghostty_formatter_get(f.ptr, i32(FormatterOption.unwrap), &v))!
	return v
}

// set_trim trims trailing whitespace from each line when true.
pub fn (mut f Formatter) set_trim(trim bool) ! {
	check(C.ghostty_formatter_set(f.ptr, i32(FormatterOption.trim), &trim))!
}

// get_trim reports whether trailing whitespace is trimmed from each line.
pub fn (f &Formatter) get_trim() !bool {
	mut v := false
	check(C.ghostty_formatter_get(f.ptr, i32(FormatterOption.trim), &v))!
	return v
}

// set_selection limits output to a selection. Pass `none` to format the
// whole screen again.
pub fn (mut f Formatter) set_selection(sel ?Selection) ! {
	if s := sel {
		cs := s.to_c()
		check(C.ghostty_formatter_set(f.ptr, i32(FormatterOption.selection), &cs))!
	} else {
		check(C.ghostty_formatter_set(f.ptr, i32(FormatterOption.selection), unsafe { nil }))!
	}
}

// get_selection returns the selection the formatter is limited to, or
// `none` when it formats the whole screen.
pub fn (f &Formatter) get_selection() ?Selection {
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_formatter_get(f.ptr, i32(FormatterOption.selection), &cs), &cs,
		@METHOD)
}

// set_extras sets the extra terminal state included in VT output.
pub fn (mut f Formatter) set_extras(extras FormatterExtras) ! {
	v := u32(extras)
	check(C.ghostty_formatter_set(f.ptr, i32(FormatterOption.extras), &v))!
}

// get_extras returns the extra terminal state included in VT output.
pub fn (f &Formatter) get_extras() !FormatterExtras {
	mut v := u32(0)
	check(C.ghostty_formatter_get(f.ptr, i32(FormatterOption.extras), &v))!
	return unsafe { FormatterExtras(v) }
}

// format streams the formatted output into `w`.
pub fn (mut f Formatter) format(mut w io.Writer) ! {
	f.check_terminal()!
	ptr := f.ptr
	f.term.while_reading(@METHOD, fn [mut w, ptr] () ! {
		with_writer(mut w, fn [ptr] (gw C.GhosttyWriter) i32 {
			return C.ghostty_formatter_format(ptr, gw)
		})!
	})!
}

// format_bytes returns the formatted output as bytes.
pub fn (mut f Formatter) format_bytes() ![]u8 {
	f.check_terminal()!
	mut out := &u8(unsafe { nil })
	mut len := uint(0)
	check(C.ghostty_formatter_format_alloc(f.ptr, f.allocator, &out, &len))!
	return take_alloc(f.allocator, out, len)
}

// format_string returns the formatted output as a string.
pub fn (mut f Formatter) format_string() !string {
	return f.format_bytes()!.bytestr()
}

// format_size returns the number of bytes `format_into` needs for the
// current terminal contents and options.
pub fn (mut f Formatter) format_size() !int {
	f.check_terminal()!
	mut written := uint(0)
	r := C.ghostty_formatter_format_buf(f.ptr, unsafe { nil }, 0, &written)
	check_allow(r, .out_of_space)!
	return int(written)
}

// format_into formats into a caller-provided buffer and returns the number
// of bytes written. Returns a GhosttyError with `.out_of_space` if `buf` is
// too small; `format_size` gives the size needed.
pub fn (mut f Formatter) format_into(mut buf []u8) !int {
	f.check_terminal()!
	mut written := uint(0)
	check(C.ghostty_formatter_format_buf(f.ptr, buf.data, uint(buf.len), &written))!
	return int(written)
}

// check_terminal fails with `.invalid_value` once the borrowed terminal has
// been freed (libghostty would read freed memory).
fn (f &Formatter) check_terminal() ! {
	if isnil(f.term) || isnil(f.term.ptr) {
		return GhosttyError{
			result: .invalid_value
		}
	}
}

fn (mut f Formatter) apply_config(cfg FormatterConfig) ! {
	if v := cfg.format {
		f.set_format(v)!
	}
	if v := cfg.unwrap {
		f.set_unwrap(v)!
	}
	if v := cfg.trim {
		f.set_trim(v)!
	}
	if v := cfg.selection {
		f.set_selection(v)!
	}
	if v := cfg.extras {
		f.set_extras(v)!
	}
}

enum FormatterOption as i32 {
	invalid   = 0
	emit      = 1
	unwrap    = 2
	trim      = 3
	selection = 4
	extras    = 5
}
