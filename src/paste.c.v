module libghostty

import io

// Paste (`paste.h`): paste into a terminal with `Terminal.paste`, or
// validate and encode paste data without one (`paste_is_safe`,
// `paste_encode`).

@[typedef]
struct C.GhosttyPaste {
pub mut:
	size         uint
	location     i32 // GhosttyClipboardLocation
	source       i32 // GhosttyPasteSource
	mimes        &C.GhosttyString
	mimes_len    uint
	reader       C.GhosttyMimeReader
	allow_unsafe bool
}

fn C.ghostty_terminal_paste(terminal &C.GhosttyTerminalImpl, paste &C.GhosttyPaste, out_pasted &bool) i32
fn C.ghostty_paste_is_safe(data &char, len uint) bool
fn C.ghostty_paste_encode(data &char, data_len uint, bracketed bool, buf &u8, buf_len uint, out_written &uint) i32

// PasteSource identifies why paste content is being inserted
// (`GhosttyPasteSource`).
pub enum PasteSource as i32 {
	// clipboard is a user-initiated clipboard paste (keybind, menu, middle
	// click). When Kitty paste events (mode 5522) are enabled and a
	// clipboard-read callback is installed, the terminal sends an event
	// instead of writing text directly.
	clipboard = 0
	// text is text inserted some other way: IME commit, drag and drop,
	// scripted input. It is always written as text, never as a paste event.
	text = 1
}

// MIMEReaderFn streams the requested MIME representation into `w`
// (`GhosttyMimeReaderFn`). `w` is valid only for the duration of the call.
// Return an error when the representation cannot be read or `w` rejects a
// write.
pub type MIMEReaderFn = fn (mime string, mut w io.Writer) !

// Paste describes content to paste into a terminal (`GhosttyPaste`).
pub struct Paste {
pub:
	// location is the clipboard that supplied the content. Reported to the
	// program on a paste event; no effect on a text paste.
	location ClipboardLocation = .standard
	// source is why the paste happened.
	source PasteSource
	// mimes lists the available representation types in preferred order. A
	// text paste reads the first text type (such as `text/plain`); a paste
	// event lists every entry and reads none.
	mimes []string
	// reader streams a requested representation. Required when `mimes` is
	// non-empty. Called at most once per `Terminal.paste` call, for the text
	// representation being pasted, and never for a paste event.
	reader ?MIMEReaderFn
	// allow_unsafe permits text that could inject commands. Call `paste`
	// with this false first, confirm with the user on `.rejected`, then
	// retry with it true.
	allow_unsafe bool
}

// BorrowedWriter exposes a borrowed C GhosttyWriter as an io.Writer for the
// duration of one MIME reader callback.
struct BorrowedWriter {
	gw C.GhosttyWriter
mut:
	failed bool
}

// write passes all of `buf` to the C writer. GhosttyWriter has an
// all-or-error contract, so a refusal is reported as an error.
fn (mut w BorrowedWriter) write(buf []u8) !int {
	if buf.len == 0 {
		return 0
	}
	if w.failed {
		return error(mime_write_refused)
	}
	f := unsafe { CWriterFn(w.gw.write) }
	if !f(w.gw.userdata, buf.data, uint(buf.len)) {
		w.failed = true
		return error(mime_write_refused)
	}
	return buf.len
}

// paste applies the terminal's current paste modes and writes either the
// encoded text or a Kitty clipboard paste event through the terminal's
// write-pty callback. It returns whether anything was written: false means
// there was nothing to paste (no non-empty text representation). It returns
// a GhosttyError with `.invalid_value` if the terminal has no write-pty
// callback.
//
// paste refuses text that could run commands without the user meaning to.
// Normally that is text with a newline or carriage return, because the
// shell treats either one like the user pressing Enter. When the program
// has turned on bracketed paste mode, line breaks are safe, and only the
// sequence that ends a bracketed paste is refused. Refused text returns a
// GhosttyError with `.rejected` and nothing is written. Set
// `Paste.allow_unsafe` to paste it anyway.
//
// If the reader fails, its error is returned (in preference to
// libghostty's `.io_error`). The viewport is not scrolled.
pub fn (mut t Terminal) paste(p Paste) !bool {
	mimes := p.mimes.map(gstr(it))
	mut req := C.GhosttyPaste{
		size:         sizeof(C.GhosttyPaste)
		location:     i32(p.location)
		source:       i32(p.source)
		mimes:        if mimes.len > 0 { &C.GhosttyString(mimes.data) } else { unsafe { nil } }
		mimes_len:    uint(mimes.len)
		allow_unsafe: p.allow_unsafe
	}
	mut ctx := &MIMEReaderCtx{}
	if mimes.len > 0 {
		reader := p.reader or {
			return GhosttyError{
				result: .invalid_value
			}
		}
		ctx.reader = reader
		req.reader = C.GhosttyMimeReader{
			read:     voidptr(mime_reader_trampoline)
			userdata: ctx
		}
	}
	mut pasted := false
	t.enter(@METHOD)
	r := C.ghostty_terminal_paste(t.ptr, &req, &pasted)
	t.leave()
	if r == i32(Result.io_error) && ctx.err !is none {
		return ctx.err
	}
	check(r)!
	return pasted
}

// paste_is_safe reports whether `data` is safe to paste into a terminal.
//
// Data is unsafe if it contains a newline or carriage return, because the
// shell treats either one like the user pressing Enter and may run a
// command. Data is also unsafe if it contains the sequence that ends a
// bracketed paste (`ESC [201~`), because it lets the pasted text end the
// paste early and run whatever follows as a command. Empty data is safe.
//
// paste_is_safe is stricter than `Terminal.paste`: it doesn't know whether
// the terminal is in bracketed paste mode, so it treats line breaks as
// unsafe even when `paste` would allow them. Use it to warn the user about
// every paste that contains a line break, whatever mode the terminal is in.
pub fn paste_is_safe(data []u8) bool {
	if data.len == 0 {
		return true
	}
	return C.ghostty_paste_is_safe(&char(data.data), uint(data.len))
}

// paste_encode prepares `data` for writing to a terminal pty, applying
// Ghostty's paste rules: unsafe control bytes are replaced with spaces,
// bracketed paste markers are added when `bracketed` is true, and newlines
// become carriage returns when `bracketed` is false. `data` is copied first
// because the C encoder mutates its input in place. Use this when there is
// no terminal to paste into; otherwise prefer `Terminal.paste`.
pub fn paste_encode(data []u8, bracketed bool) ![]u8 {
	// Re-encoding the already-modified copy gives the same result, so the
	// same copy can be reused when the buffer has to grow.
	input := data.clone()
	ptr := if input.len > 0 { &char(input.data) } else { unsafe { &char(nil) } }
	n := uint(input.len)
	return encode_with_buf(input.len + 32, fn [ptr, n, bracketed] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_paste_encode(ptr, n, bracketed, buf, cap, written)
	})
}

type CWriterFn = fn (userdata voidptr, data &u8, len uint) bool

@[heap]
struct MIMEReaderCtx {
mut:
	reader ?MIMEReaderFn
	err    IError = none
}

// mime_write_refused is the error when a MIME writer accepts fewer bytes than
// it was given.
const mime_write_refused = 'libghostty: MIME writer refused write'

fn mime_reader_trampoline(userdata voidptr, mime C.GhosttyString, writer C.GhosttyWriter) bool {
	mut ctx := unsafe { &MIMEReaderCtx(userdata) }
	reader := ctx.reader or { return false }
	mut w := &BorrowedWriter{
		gw: writer
	}
	reader(mime.to_v(), mut w) or {
		ctx.err = err
		return false
	}
	if w.failed {
		// Treat a refused write as fatal even if the callback ignored it.
		ctx.err = error(mime_write_refused)
		return false
	}
	return true
}
