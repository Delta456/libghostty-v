// Module system_clipboard connects a terminal's clipboard requests (OSC 52
// and the Kitty clipboard protocol, OSC 5522) to the system clipboard via
// V's `clipboard` module.
//
// ```v
// import libghostty.host.system_clipboard
//
// mut cb := system_clipboard.SystemClipboard.attach(mut t)!
// defer { cb.free() }
// ```
//
// Programs can write to the clipboard by default. Reading is denied by
// default, because a program that can read your clipboard can steal
// whatever you copied (passwords, tokens). Allow it with `read: .allow`, or
// decide per request with `confirm`.
//
// It is a separate module from `libghostty.host` because V's clipboard
// module needs X11 on Linux.
module system_clipboard

import clipboard
import libghostty { ClipboardContent, ClipboardRead, ClipboardReadReply, ClipboardWrite, ClipboardWriteReply, Terminal }

// Backend is where clipboard text is stored. The default uses V's
// `clipboard` module; tests and embedders can supply their own.
pub interface Backend {
	// copy replaces the clipboard content with `text`; false on failure.
mut:
	copy(location libghostty.ClipboardLocation, text string) bool
	// paste returns the clipboard text ('' if empty).
	paste(location libghostty.ClipboardLocation) string
	// clear empties the clipboard.
	clear(location libghostty.ClipboardLocation)
	// free releases the backend's resources.
	free()
}

// Policy says whether a kind of clipboard access is permitted.
pub enum Policy {
	deny
	allow
	ask // call `Config.confirm`; denied if no confirm function is set
}

// Access describes one clipboard request, for a `ConfirmFn`.
pub struct Access {
pub:
	// write is true for a write (copy), false for a read (paste).
	write    bool
	location libghostty.ClipboardLocation
	// name is the requesting program's name, if it gave one.
	name string
}

// ConfirmFn decides whether to allow one clipboard request, typically by
// asking the user. It runs synchronously while the terminal processes
// output.
pub type ConfirmFn = fn (access Access) bool

// Config configures `SystemClipboard.attach`.
@[params]
pub struct Config {
pub:
	// write is the policy for programs writing to the clipboard.
	write Policy = .allow
	// read is the policy for programs reading the clipboard.
	read Policy = .deny
	// confirm decides requests whose policy is `.ask`.
	confirm ?ConfirmFn
	// backend overrides the system clipboard (default: V's `clipboard`).
	backend ?Backend
}

// SystemClipboard is an attached clipboard handler. Keep it alive while the
// terminal is in use and call `free()` when done.
@[heap; noinit]
pub struct SystemClipboard {
mut:
	backend Backend
	cfg     Config
	term    &Terminal = unsafe { nil }
}

// SystemClipboard.attach installs clipboard read and write handlers on `t`.
pub fn SystemClipboard.attach(mut t Terminal, cfg Config) !&SystemClipboard {
	backend := cfg.backend or { Backend(VlibBackend.new()) }
	mut sc := &SystemClipboard{
		backend: backend
		cfg:     cfg
		term:    t
	}
	t.on_clipboard_write(fn [mut sc] (mut _ Terminal, w ClipboardWrite) ClipboardWriteReply {
		return sc.handle_write(w)
	})
	t.on_clipboard_read(fn [mut sc] (mut _ Terminal, r ClipboardRead) ClipboardReadReply {
		return sc.handle_read(r)
	})
	return sc
}

// free detaches the handlers from the terminal (if it is still alive) and
// releases the backend. Safe to call more than once.
pub fn (mut sc SystemClipboard) free() {
	if !isnil(sc.term) {
		if !isnil(sc.term.raw()) {
			sc.term.on_clipboard_write(none)
			sc.term.on_clipboard_read(none)
		}
		sc.term = unsafe { nil }
		sc.backend.free()
	}
}

fn (sc &SystemClipboard) permitted(policy Policy, access Access) bool {
	if policy == .ask {
		f := sc.cfg.confirm or { return false }
		return f(access)
	}
	return policy == .allow
}

fn (mut sc SystemClipboard) handle_write(w ClipboardWrite) ClipboardWriteReply {
	access := Access{
		write:    true
		location: w.location
		name:     w.name
	}
	if !w.granted && !sc.permitted(sc.cfg.write, access) {
		return ClipboardWriteReply{
			result: .denied
		}
	}
	if w.contents.len == 0 {
		sc.backend.clear(w.location)
		return ClipboardWriteReply{
			result: .success
		}
	}
	// Every entry is the same value; take the first text representation.
	for c in w.contents {
		if is_text_mime(c.mime) {
			ok := sc.backend.copy(w.location, c.data.bytestr())
			return ClipboardWriteReply{
				result: if ok { .success } else { .io_error }
			}
		}
	}
	return ClipboardWriteReply{
		result: .unsupported
	}
}

fn (mut sc SystemClipboard) handle_read(r ClipboardRead) ClipboardReadReply {
	// A request for only the list of formats (OSC 5522 `list` with no MIME
	// types) is answered without asking, as Kitty does and the header expects:
	// it tells whether text is there, not what it says.
	if r.list && r.mimes.len == 0 {
		return ClipboardReadReply{
			result:    .success
			available: sc.available(r.location)
		}
	}
	access := Access{
		write:    false
		location: r.location
		name:     r.name
	}
	if !r.granted && !sc.permitted(sc.cfg.read, access) {
		return ClipboardReadReply{
			result: .denied
		}
	}
	text := sc.backend.paste(r.location)
	mut contents := []ClipboardContent{}
	for m in r.mimes {
		if is_text_mime(m) {
			contents << ClipboardContent{
				mime: m
				data: text.bytes()
			}
			break
		}
	}
	return ClipboardReadReply{
		result:    .success
		contents:  contents
		available: if r.list { sc.available(r.location) } else { []string{} }
	}
}

// available lists the formats on the clipboard: text/plain when it holds
// text, nothing when it is empty.
fn (mut sc SystemClipboard) available(location libghostty.ClipboardLocation) []string {
	return if sc.backend.paste(location) != '' { ['text/plain'] } else { []string{} }
}

// VlibBackend stores text in the system clipboard through V's `clipboard`
// module. The `selection` and `primary` locations use the X11 PRIMARY
// selection where it exists, and the regular clipboard elsewhere.
pub struct VlibBackend {
mut:
	standard &clipboard.Clipboard = unsafe { nil }
	primary  &clipboard.Clipboard = unsafe { nil }
}

// VlibBackend.new opens the system clipboard.
pub fn VlibBackend.new() &VlibBackend {
	return &VlibBackend{
		standard: clipboard.new()
	}
}

// copy implements `Backend`.
pub fn (mut b VlibBackend) copy(location libghostty.ClipboardLocation, text string) bool {
	mut c := b.get(location)
	return c.copy(text)
}

// paste implements `Backend`.
pub fn (mut b VlibBackend) paste(location libghostty.ClipboardLocation) string {
	mut c := b.get(location)
	return c.paste()
}

// clear implements `Backend`.
pub fn (mut b VlibBackend) clear(location libghostty.ClipboardLocation) {
	mut c := b.get(location)
	c.clear_all()
}

// free implements `Backend`.
pub fn (mut b VlibBackend) free() {
	release_clipboard(mut b.standard)
	release_clipboard(mut b.primary)
	b.standard = unsafe { nil }
	b.primary = unsafe { nil }
}

fn (mut b VlibBackend) get(location libghostty.ClipboardLocation) &clipboard.Clipboard {
	if location == .standard {
		return b.standard
	}
	$if linux || freebsd || openbsd || netbsd || dragonfly {
		if isnil(b.primary) {
			b.primary = clipboard.new_primary()
		}
		return b.primary
	} $else {
		return b.standard
	}
}

// is_text_mime reports whether `m` is a text representation the system
// clipboard can hold: `text/plain` (with any parameters) or one of the X11
// text targets. MIME types compare case-insensitively.
fn is_text_mime(m string) bool {
	l := m.to_lower()
	return l.all_before(';').trim_space() == 'text/plain' || l in ['utf8_string', 'text', 'string']
}

// release_clipboard destroys `c` if it was opened. A clipboard whose display
// never opened (X11 with DISPLAY naming no server) must not be destroyed:
// V's X11 clipboard would destroy a window on a nil display and crash.
fn release_clipboard(mut c clipboard.Clipboard) {
	if !isnil(c) && c.check_availability() {
		c.destroy()
	}
}
