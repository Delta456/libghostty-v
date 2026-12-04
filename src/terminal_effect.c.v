module libghostty

// Terminal effects: callbacks libghostty invokes while processing VT input
// (`terminal.h`).
//
// Each effect is a V closure stored in the (heap-allocated) Terminal. The
// terminal registers a C trampoline for it with userdata pointing at the
// Terminal; the trampoline copies all borrowed C data into V values before
// calling the closure, so callback arguments may be retained freely.
//
// Effects run synchronously inside `vt_write` / `vt_write_until` (and for
// some, `paste`, `reset` / `resize`). Reading terminal state from them is
// fine; changing the terminal is not (see `Terminal`).

@[typedef]
struct C.GhosttyTerminalUnknownStringSequence {
pub mut:
	truncated bool
	content   C.GhosttyString
}

@[typedef]
struct C.GhosttyTerminalUnknownOscSequence {
pub mut:
	truncated  bool
	content    C.GhosttyString
	terminator i32
}

@[typedef]
union C.GhosttyTerminalUnknownSequenceValue {
pub mut:
	apc C.GhosttyTerminalUnknownStringSequence
	osc C.GhosttyTerminalUnknownOscSequence
}

@[typedef]
struct C.GhosttyTerminalUnknownSequence {
pub mut:
	tag   i32
	value C.GhosttyTerminalUnknownSequenceValue
}

@[typedef]
struct C.GhosttyClipboardContent {
pub mut:
	mime C.GhosttyString
	data C.GhosttyString
}

@[typedef]
struct C.GhosttyClipboardWriteReply {
pub mut:
	size     uint
	result   i32
	remember bool
}

@[typedef]
struct C.GhosttyClipboardWrite {
pub mut:
	location     i32
	contents     &C.GhosttyClipboardContent
	contents_len uint
	name         C.GhosttyString
	granted      bool
	can_remember bool
	ctx          voidptr
	reply        fn (&C.GhosttyClipboardWrite, &C.GhosttyClipboardWriteReply)
}

@[typedef]
struct C.GhosttyClipboardReadReply {
pub mut:
	size          uint
	result        i32
	contents      &C.GhosttyClipboardContent
	contents_len  uint
	available     &C.GhosttyString
	available_len uint
	remember      bool
}

@[typedef]
struct C.GhosttyClipboardRead {
pub mut:
	location     i32
	mimes        &C.GhosttyString
	mimes_len    uint
	list         bool
	name         C.GhosttyString
	granted      bool
	can_remember bool
	ctx          voidptr
	reply        fn (&C.GhosttyClipboardRead, &C.GhosttyClipboardReadReply)
}

@[typedef]
struct C.GhosttyTerminalDesktopNotification {
pub mut:
	title C.GhosttyString
	body  C.GhosttyString
}

@[typedef]
struct C.GhosttyTerminalProgressReport {
pub mut:
	state    i32
	progress i8
}

@[typedef]
struct C.GhosttyTerminalProgramStatus {
pub mut:
	state    i32
	kind     i32
	progress i8
	id       C.GhosttyString
	app      C.GhosttyString
	title    C.GhosttyString
	message  C.GhosttyString
}

@[typedef]
struct C.GhosttyTerminalSemanticPrompt {
pub mut:
	kind          i32
	prompt_kind   i32
	has_exit_code bool
	exit_code     i32
	command       C.GhosttyString
	error         C.GhosttyString
}

@[typedef]
struct C.GhosttyTerminalResizeWindowGrid {
pub mut:
	rows    u16
	columns u16
}

@[typedef]
union C.GhosttyTerminalResizeWindowValue {
pub mut:
	grid C.GhosttyTerminalResizeWindowGrid
}

@[typedef]
struct C.GhosttyTerminalResizeWindow {
pub mut:
	tag   i32
	value C.GhosttyTerminalResizeWindowValue
}

// ClipboardLocation identifies a normalized clipboard
// (`GhosttyClipboardLocation`). Protocol-specific selectors are converted to
// one of these before callbacks run.
pub enum ClipboardLocation as i32 {
	standard  = 0
	selection = 1
	primary   = 2
}

// ClipboardContent is one MIME representation of clipboard content. `data`
// is decoded from its protocol encoding and binary-safe; empty data is an
// explicit empty representation.
pub struct ClipboardContent {
pub:
	mime string
	data []u8
}

// ClipboardWrite is a normalized, atomic clipboard write. Every entry in
// `contents` represents the same logical value and should be committed
// atomically. Empty `contents` requests that `location` be cleared.
pub struct ClipboardWrite {
pub:
	location ClipboardLocation
	contents []ClipboardContent
	// name is the writing program's name for permission prompts, if any.
	name string
	// granted is true if the terminal already holds a session grant for
	// this request; skip any permission prompt.
	granted bool
	// can_remember is true if the program supplied a session password, so
	// `ClipboardWriteReply.remember` is honored.
	can_remember bool
}

// ClipboardWriteResult is the outcome of a clipboard write
// (`GhosttyClipboardWriteResult`).
pub enum ClipboardWriteResult as i32 {
	success      = 0
	denied       = 1
	unsupported  = 2
	busy         = 3
	invalid_data = 4
	io_error     = 5
}

// ClipboardWriteReply answers a clipboard write. `remember` is honored only
// for a successful result when `ClipboardWrite.can_remember` is true.
pub struct ClipboardWriteReply {
pub:
	result   ClipboardWriteResult
	remember bool
}

// ClipboardRead is a synchronous request from the program for clipboard
// content (OSC 52 "?" or Kitty OSC 5522 read).
pub struct ClipboardRead {
pub:
	location ClipboardLocation
	// mimes are the requested MIME types in order of preference (OSC 52
	// requests "text/plain").
	mimes []string
	// list is true if the program also wants the available MIME types
	// (`ClipboardReadReply.available`).
	list         bool
	name         string
	granted      bool
	can_remember bool
}

// ClipboardReadResult is the outcome of a clipboard read
// (`GhosttyClipboardReadResult`).
pub enum ClipboardReadResult as i32 {
	success     = 0
	denied      = 1
	unsupported = 2
	busy        = 3
	io_error    = 4
}

// ClipboardReadReply answers a clipboard read. On success, `contents`
// should hold each requested representation the clipboard has; `available`
// is used when `ClipboardRead.list` is set. Non-success results answer the
// program with an empty clipboard / matching protocol status.
pub struct ClipboardReadReply {
pub:
	result    ClipboardReadResult
	contents  []ClipboardContent
	available []string
	remember  bool
}

// DesktopNotification is a request to show a desktop notification
// (OSC 9 or OSC 777). `title` is empty for OSC 9.
pub struct DesktopNotification {
pub:
	title string
	body  string
}

// ProgressState is the state of a progress report
// (`GhosttyTerminalProgressState`).
pub enum ProgressState as i32 {
	remove        = 0
	set           = 1
	error         = 2
	indeterminate = 3
	pause         = 4
}

// ProgressReport is a progress update sent via OSC 9;4.
// `progress` is 0-100, or -1 when not given.
pub struct ProgressReport {
pub:
	state    ProgressState
	progress i8
}

// ProgramStatusState is what a program reports it is doing
// (`GhosttyProgramStatusState`). Ignore unknown future states.
pub enum ProgramStatusState as i32 {
	idle    = 0
	working = 1
	done    = 2
	blocked = 3
	error   = 4
	clear   = 5
}

// ProgramStatusKind is what a blocked program needs from the user
// (`GhosttyProgramStatusKind`). Treat unknown kinds like `.none`.
pub enum ProgramStatusKind as i32 {
	none       = 0
	permission = 1
	question   = 2
	auth       = 3
}

// ProgramStatus is a program status report (OSC 7501). Fields the program
// didn't send are empty; `progress` is -1 when absent. `title` and
// `message` come from the program and must not be trusted.
//
// The terminal doesn't remember reports: keep one record per `id`; a new
// report replaces its record; a `.clear` report removes the record and
// every record nested under it (an empty id clears all). On a full reset
// the terminal sends a clear report with an empty id before `on_reset`.
pub struct ProgramStatus {
pub:
	state    ProgramStatusState
	kind     ProgramStatusKind
	progress i8
	id       string
	app      string
	title    string
	message  string
}

// SemanticPromptKind is the step of a shell command reported via OSC 133
// (`GhosttySemanticPromptKind`).
pub enum SemanticPromptKind as i32 {
	invalid      = 0
	prompt_start = 1
	input_start  = 2
	output_start = 3
	command_end  = 4
}

// PromptKind is which prompt a shell is drawing at `.prompt_start`
// (`GhosttySemanticPromptPromptKind`).
pub enum PromptKind as i32 {
	primary      = 0
	right        = 1
	continuation = 2
	secondary    = 3
}

// SemanticPrompt describes one step of a shell command (OSC 133).
// `prompt_kind` applies to prompt/input starts, `command` to output start,
// and `has_exit_code` / `exit_code` / `error` to command end.
pub struct SemanticPrompt {
pub:
	kind          SemanticPromptKind
	prompt_kind   PromptKind
	has_exit_code bool
	exit_code     i32
	command       string
	error         string
}

// WindowResizeKind is what a `WindowResize` asks for
// (`GhosttyTerminalResizeWindowTag`).
pub enum WindowResizeKind as i32 {
	// grid asks for a text area of `rows` × `columns` cells; zero keeps
	// the current value.
	grid = 0
}

// WindowResize is a request from the program to resize the window, such as
// CSI 8 ; rows ; columns t. The terminal does not resize itself.
pub struct WindowResize {
pub:
	kind    WindowResizeKind
	rows    u16
	columns u16
}

// UnknownAPCSequence is an unsupported APC string (content excludes the
// delimiters).
pub struct UnknownAPCSequence {
pub:
	truncated bool
	content   []u8
}

// UnknownOSCSequence is an OSC command whose number libghostty
// doesn't recognize. `content` starts with the OSC number (e.g. "7400;…").
// Replies should use the same `terminator`.
pub struct UnknownOSCSequence {
pub:
	truncated  bool
	content    []u8
	terminator OSCTerminator
}

// UnknownSequence is a sequence libghostty doesn't implement, passed to the
// `on_unknown_sequence` callback:
//
// ```v
// t.on_unknown_sequence(fn (mut _ Terminal, seq UnknownSequence) {
//     match seq {
//         UnknownAPCSequence { println('APC ${seq.content.bytestr()}') }
//         UnknownOSCSequence { println('OSC ${seq.content.bytestr()}') }
//     }
// })
// ```
pub type UnknownSequence = UnknownAPCSequence | UnknownOSCSequence

// WritePtyFn receives data the terminal writes back to the pty (query and
// mode reports, clipboard replies, …). Write chunks to the pty in order.
pub type WritePtyFn = fn (mut t Terminal, data []u8)

// BellFn is called when the terminal receives BEL (0x07).
pub type BellFn = fn (mut t Terminal)

// ClipboardWriteFn handles a normalized clipboard write (OSC 52, OSC 1337
// Copy, OSC 5522). It may block to ask for permission; the returned reply
// is delivered before the C callback returns.
pub type ClipboardWriteFn = fn (mut t Terminal, write ClipboardWrite) ClipboardWriteReply

// ClipboardReadFn handles a clipboard read request (OSC 52 "?", OSC 5522).
// It may block to ask for permission and must return its reply.
// Installing it also enables Kitty paste events (mode 5522).
pub type ClipboardReadFn = fn (mut t Terminal, read ClipboardRead) ClipboardReadReply

// DesktopNotificationFn handles OSC 9 / OSC 777 notification requests.
pub type DesktopNotificationFn = fn (mut t Terminal, notification DesktopNotification)

// TitleChangedFn is called after the title changes via OSC 0/2; read it
// with `t.title()`.
pub type TitleChangedFn = fn (mut t Terminal)

// PWDChangedFn is called after the working directory changes via OSC 7,
// OSC 9 or OSC 1337 CurrentDir; read it with `t.pwd()`.
pub type PWDChangedFn = fn (mut t Terminal)

// ProgressReportFn handles OSC 9;4 progress reports.
pub type ProgressReportFn = fn (mut t Terminal, report ProgressReport)

// ProgramStatusFn handles OSC 7501 program status reports. While set, the
// terminal also answers `OSC 7501 ; ?` support queries via write_pty.
pub type ProgramStatusFn = fn (mut t Terminal, status ProgramStatus)

// EnquiryFn returns the reply to ENQ (0x05); empty sends nothing.
pub type EnquiryFn = fn (mut t Terminal) []u8

// XtversionFn returns the XTVERSION (CSI > q) version string; empty uses
// the default "libghostty".
pub type XtversionFn = fn (mut t Terminal) string

// SizeFn answers XTWINOPS size queries (CSI 14/16/18/19 t) and in-band size
// reports (mode 2048). Return `none` to suppress the report.
pub type SizeFn = fn (mut t Terminal) ?SizeReportSize

// ColorSchemeFn answers color scheme queries (CSI ? 996 n). Return `none`
// to ignore the query.
pub type ColorSchemeFn = fn (mut t Terminal) ?ColorScheme

// DeviceAttributesFn answers DA1/DA2/DA3 queries (CSI c, CSI > c, CSI = c).
// Return `none` to answer with libghostty's defaults (a VT220 with color).
pub type DeviceAttributesFn = fn (mut t Terminal) ?DeviceAttributes

// UnknownSequenceFn receives APC/OSC sequences libghostty doesn't
// implement. Capture must be enabled with `set_unknown_max_bytes`. It may
// write replies to the pty but must not call `vt_write`.
pub type UnknownSequenceFn = fn (mut t Terminal, sequence UnknownSequence)

// RenderHoldFn is called when a render hold starts (`held` true) or ends.
// A hold (synchronized output, mode 2026) asks the renderer to keep showing
// the last complete frame. Only transitions caused by VT input, `reset` or
// `resize` are reported; libghostty doesn't time holds out.
pub type RenderHoldFn = fn (mut t Terminal, held bool)

// SemanticPromptFn is called when the shell reports a step of a command
// (OSC 133), after the screen has been updated.
pub type SemanticPromptFn = fn (mut t Terminal, event SemanticPrompt)

// ResetFn is called after the program performs a full reset (RIS, ESC c);
// not for soft resets or `Terminal.reset()`.
pub type ResetFn = fn (mut t Terminal)

// WindowResizeFn is called when the program asks to resize the window.
// Don't call `resize` from inside it; remember the request instead.
pub type WindowResizeFn = fn (mut t Terminal, request WindowResize)

// on_write_pty registers (or with `none`, clears) the write-pty effect.
pub fn (mut t Terminal) on_write_pty(f ?WritePtyFn) {
	t.cb_write_pty = f
	t.set_effect(.write_pty, f != none, voidptr(write_pty_trampoline))
}

// on_bell registers (or clears) the bell effect.
pub fn (mut t Terminal) on_bell(f ?BellFn) {
	t.cb_bell = f
	t.set_effect(.bell, f != none, voidptr(bell_trampoline))
}

// on_clipboard_write registers (or clears) the clipboard-write effect.
pub fn (mut t Terminal) on_clipboard_write(f ?ClipboardWriteFn) {
	t.cb_clipboard_write = f
	t.set_effect(.clipboard_write, f != none, voidptr(clipboard_write_trampoline))
}

// on_clipboard_read registers (or clears) the clipboard-read effect.
pub fn (mut t Terminal) on_clipboard_read(f ?ClipboardReadFn) {
	t.cb_clipboard_read = f
	t.set_effect(.clipboard_read, f != none, voidptr(clipboard_read_trampoline))
}

// on_desktop_notification registers (or clears) the desktop-notification effect.
pub fn (mut t Terminal) on_desktop_notification(f ?DesktopNotificationFn) {
	t.cb_desktop_notification = f
	t.set_effect(.desktop_notification, f != none, voidptr(desktop_notification_trampoline))
}

// on_title_changed registers (or clears) the title-changed effect.
pub fn (mut t Terminal) on_title_changed(f ?TitleChangedFn) {
	t.cb_title_changed = f
	t.set_effect(.title_changed, f != none, voidptr(title_changed_trampoline))
}

// on_pwd_changed registers (or clears) the pwd-changed effect.
pub fn (mut t Terminal) on_pwd_changed(f ?PWDChangedFn) {
	t.cb_pwd_changed = f
	t.set_effect(.pwd_changed, f != none, voidptr(pwd_changed_trampoline))
}

// on_progress_report registers (or clears) the progress-report effect.
pub fn (mut t Terminal) on_progress_report(f ?ProgressReportFn) {
	t.cb_progress_report = f
	t.set_effect(.progress_report, f != none, voidptr(progress_report_trampoline))
}

// on_program_status registers (or clears) the program-status effect. While
// cleared, programs see the protocol as unsupported.
pub fn (mut t Terminal) on_program_status(f ?ProgramStatusFn) {
	t.cb_program_status = f
	t.set_effect(.program_status, f != none, voidptr(program_status_trampoline))
}

// on_enquiry registers (or clears) the ENQ effect.
pub fn (mut t Terminal) on_enquiry(f ?EnquiryFn) {
	t.cb_enquiry = f
	t.set_effect(.enquiry, f != none, voidptr(enquiry_trampoline))
}

// on_xtversion registers (or clears) the XTVERSION effect.
pub fn (mut t Terminal) on_xtversion(f ?XtversionFn) {
	t.cb_xtversion = f
	t.set_effect(.xtversion, f != none, voidptr(xtversion_trampoline))
}

// on_size registers (or clears) the size-report effect.
pub fn (mut t Terminal) on_size(f ?SizeFn) {
	t.cb_size = f
	t.set_effect(.size, f != none, voidptr(size_trampoline))
}

// on_color_scheme registers (or clears) the color-scheme effect.
pub fn (mut t Terminal) on_color_scheme(f ?ColorSchemeFn) {
	t.cb_color_scheme = f
	t.set_effect(.color_scheme, f != none, voidptr(color_scheme_trampoline))
}

// on_device_attributes registers (or clears) the device-attributes effect.
pub fn (mut t Terminal) on_device_attributes(f ?DeviceAttributesFn) {
	t.cb_device_attributes = f
	t.set_effect(.device_attributes, f != none, voidptr(device_attributes_trampoline))
}

// on_unknown_sequence registers (or clears) the unknown-sequence effect.
// Capture must also be enabled with `set_unknown_max_bytes`.
pub fn (mut t Terminal) on_unknown_sequence(f ?UnknownSequenceFn) {
	t.cb_unknown_sequence = f
	t.set_effect(.unknown_sequence, f != none, voidptr(unknown_sequence_trampoline))
}

// on_render_hold registers (or clears) the render-hold effect.
pub fn (mut t Terminal) on_render_hold(f ?RenderHoldFn) {
	t.cb_render_hold = f
	t.set_effect(.render_hold, f != none, voidptr(render_hold_trampoline))
}

// on_semantic_prompt registers (or clears) the semantic-prompt effect.
pub fn (mut t Terminal) on_semantic_prompt(f ?SemanticPromptFn) {
	t.cb_semantic_prompt = f
	t.set_effect(.semantic_prompt, f != none, voidptr(semantic_prompt_trampoline))
}

// on_reset registers (or clears) the full-reset effect.
pub fn (mut t Terminal) on_reset(f ?ResetFn) {
	t.cb_reset = f
	t.set_effect(.reset, f != none, voidptr(reset_trampoline))
}

// on_window_resize registers (or clears) the window-resize effect.
pub fn (mut t Terminal) on_window_resize(f ?WindowResizeFn) {
	t.cb_window_resize = f
	t.set_effect(.resize_window, f != none, voidptr(window_resize_trampoline))
}

// set_effect registers `trampoline` for `opt`, or clears it. libghostty
// accepts every callback option of a live terminal; the only failure is a
// call from one of the terminal's callbacks (or a writer reading it), where
// the terminal must not change. Such a call is kept in `pending_effects` and
// applied when the running call returns (`apply_pending_effects`). Until
// then a trampoline libghostty already calls sees the new `cb_*` value: a
// cleared callback stops at once and a replacing one runs at once, while a
// callback whose option had none starts once the running call returns.
//
// The userdata pointer is (re)installed with every registration: terminals
// not built by `Terminal.new` (e.g. decoded from a snapshot) have none, and
// the trampolines dereference it.
fn (t &Terminal) set_effect(opt TerminalOption, enabled bool, trampoline voidptr) {
	if isnil(t.ptr) {
		return
	}
	mut m := unsafe { t }
	if t.busy != '' || t.reading != '' {
		m.pending_effects = m.pending_effects.filter(it.opt != opt)
		m.pending_effects << PendingEffect{opt, enabled, trampoline}
		return
	}
	if enabled {
		t.set_opt(.userdata, voidptr(t)) or { panic(err) }
	}
	t.set_opt(opt, if enabled { trampoline } else { unsafe { nil } }) or { panic(err) }
}

// apply_pending_effects applies the registrations made while a callback or
// writer was running, once the terminal is idle again.
fn (mut t Terminal) apply_pending_effects() {
	if t.pending_effects.len == 0 || t.busy != '' || t.reading != '' {
		return
	}
	pending := t.pending_effects
	t.pending_effects = []PendingEffect{}
	for p in pending {
		t.set_effect(p.opt, p.enabled, p.trampoline)
	}
}

// effect_string keeps `data` alive in the terminal (libghostty reads the
// returned string after the callback returns) and returns a view of it.
fn (mut t Terminal) effect_string(data []u8) C.GhosttyString {
	t.effect_buf = data.clone()
	return gbytes(t.effect_buf)
}

// PendingEffect is a registration made from a callback, applied afterwards.
struct PendingEffect {
	opt        TerminalOption
	enabled    bool
	trampoline voidptr
}

// UnknownSequenceTag mirrors `GhosttyTerminalUnknownSequenceTag`.
enum UnknownSequenceTag as i32 {
	apc = 0
	osc = 1
}

@[inline]
fn terminal_from_userdata(userdata voidptr) &Terminal {
	return unsafe { &Terminal(userdata) }
}

fn write_pty_trampoline(_ voidptr, userdata voidptr, data &u8, len uint) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_write_pty {
		buf := if len == 0 || isnil(data) {
			[]u8{}
		} else {
			unsafe { data.vbytes(int(len)).clone() }
		}
		f(mut t, buf)
	}
}

fn bell_trampoline(_ voidptr, userdata voidptr) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_bell {
		f(mut t)
	}
}

fn clipboard_write_trampoline(_ voidptr, userdata voidptr, w &C.GhosttyClipboardWrite) {
	if isnil(w) {
		return
	}
	mut t := terminal_from_userdata(userdata)
	f := t.cb_clipboard_write or {
		reply_clipboard_write(w, ClipboardWriteReply{ result: .unsupported })
		return
	}
	if w.contents_len > 0 && isnil(w.contents) {
		reply_clipboard_write(w, ClipboardWriteReply{ result: .invalid_data })
		return
	}
	mut contents := []ClipboardContent{cap: int(w.contents_len)}
	for i in 0 .. int(w.contents_len) {
		c := unsafe { &w.contents[i] }
		contents << ClipboardContent{
			mime: c.mime.to_v()
			data: c.data.to_bytes()
		}
	}
	reply := f(mut t, ClipboardWrite{
		location:     unsafe { ClipboardLocation(w.location) }
		contents:     contents
		name:         w.name.to_v()
		granted:      w.granted
		can_remember: w.can_remember
	})
	reply_clipboard_write(w, reply)
}

fn reply_clipboard_write(w &C.GhosttyClipboardWrite, reply ClipboardWriteReply) {
	if isnil(w.reply) {
		return
	}
	cr := C.GhosttyClipboardWriteReply{
		size:     sizeof(C.GhosttyClipboardWriteReply)
		result:   i32(reply.result)
		remember: reply.remember
	}
	w.reply(w, &cr)
}

fn clipboard_read_trampoline(_ voidptr, userdata voidptr, r &C.GhosttyClipboardRead) {
	// Without a descriptor there is no reply function; returning without a
	// reply selects libghostty's denied fallback.
	if isnil(r) {
		return
	}
	mut t := terminal_from_userdata(userdata)
	f := t.cb_clipboard_read or {
		reply_clipboard_read(r, ClipboardReadReply{ result: .unsupported })
		return
	}
	if r.mimes_len > 0 && isnil(r.mimes) {
		reply_clipboard_read(r, ClipboardReadReply{ result: .io_error })
		return
	}
	mut mimes := []string{cap: int(r.mimes_len)}
	for i in 0 .. int(r.mimes_len) {
		mimes << unsafe { r.mimes[i] }.to_v()
	}
	reply := f(mut t, ClipboardRead{
		location:     unsafe { ClipboardLocation(r.location) }
		mimes:        mimes
		list:         r.list
		name:         r.name.to_v()
		granted:      r.granted
		can_remember: r.can_remember
	})
	reply_clipboard_read(r, reply)
}

// reply_clipboard_read borrows V memory for the reply arrays; libghostty
// only reads them during the synchronous reply call.
fn reply_clipboard_read(r &C.GhosttyClipboardRead, reply ClipboardReadReply) {
	if isnil(r.reply) {
		return
	}
	mut cr := C.GhosttyClipboardReadReply{
		size:      sizeof(C.GhosttyClipboardReadReply)
		result:    i32(reply.result)
		remember:  reply.remember
		contents:  unsafe { nil }
		available: unsafe { nil }
	}
	mut contents := []C.GhosttyClipboardContent{}
	mut available := []C.GhosttyString{}
	if reply.result == .success {
		for c in reply.contents {
			contents << C.GhosttyClipboardContent{
				mime: gstr(c.mime)
				data: gbytes(c.data)
			}
		}
		for a in reply.available {
			available << gstr(a)
		}
		if contents.len > 0 {
			cr.contents = &C.GhosttyClipboardContent(contents.data)
			cr.contents_len = uint(contents.len)
		}
		if available.len > 0 {
			cr.available = &C.GhosttyString(available.data)
			cr.available_len = uint(available.len)
		}
	}
	r.reply(r, &cr)
}

fn desktop_notification_trampoline(_ voidptr, userdata voidptr, n &C.GhosttyTerminalDesktopNotification) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_desktop_notification {
		if isnil(n) {
			return
		}
		f(mut t, DesktopNotification{
			title: n.title.to_v()
			body:  n.body.to_v()
		})
	}
}

fn title_changed_trampoline(_ voidptr, userdata voidptr) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_title_changed {
		f(mut t)
	}
}

fn pwd_changed_trampoline(_ voidptr, userdata voidptr) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_pwd_changed {
		f(mut t)
	}
}

fn progress_report_trampoline(_ voidptr, userdata voidptr, r &C.GhosttyTerminalProgressReport) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_progress_report {
		if isnil(r) {
			return
		}
		f(mut t, ProgressReport{
			state:    unsafe { ProgressState(r.state) }
			progress: r.progress
		})
	}
}

fn program_status_trampoline(_ voidptr, userdata voidptr, r &C.GhosttyTerminalProgramStatus) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_program_status {
		if isnil(r) {
			return
		}
		f(mut t, ProgramStatus{
			state:    unsafe { ProgramStatusState(r.state) }
			kind:     unsafe { ProgramStatusKind(r.kind) }
			progress: r.progress
			id:       r.id.to_v()
			app:      r.app.to_v()
			title:    r.title.to_v()
			message:  r.message.to_v()
		})
	}
}

fn unknown_sequence_trampoline(_ voidptr, userdata voidptr, seq &C.GhosttyTerminalUnknownSequence) {
	mut t := terminal_from_userdata(userdata)
	f := t.cb_unknown_sequence or { return }
	if isnil(seq) {
		return
	}
	// A kind added by a newer libghostty has no V type yet; it isn't reported.
	value := match seq.tag {
		i32(UnknownSequenceTag.apc) {
			apc := unsafe { seq.value.apc }
			UnknownSequence(UnknownAPCSequence{
				truncated: apc.truncated
				content:   apc.content.to_bytes()
			})
		}
		i32(UnknownSequenceTag.osc) {
			osc := unsafe { seq.value.osc }
			UnknownSequence(UnknownOSCSequence{
				truncated:  osc.truncated
				content:    osc.content.to_bytes()
				terminator: unsafe { OSCTerminator(osc.terminator) }
			})
		}
		else {
			return
		}
	}
	f(mut t, value)
}

fn render_hold_trampoline(_ voidptr, userdata voidptr, held bool) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_render_hold {
		f(mut t, held)
	}
}

fn semantic_prompt_trampoline(_ voidptr, userdata voidptr, ev &C.GhosttyTerminalSemanticPrompt) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_semantic_prompt {
		if isnil(ev) {
			return
		}
		f(mut t, SemanticPrompt{
			kind:          unsafe { SemanticPromptKind(ev.kind) }
			prompt_kind:   unsafe { PromptKind(ev.prompt_kind) }
			has_exit_code: ev.has_exit_code
			exit_code:     ev.exit_code
			command:       ev.command.to_v()
			error:         ev.error.to_v()
		})
	}
}

fn reset_trampoline(_ voidptr, userdata voidptr) {
	mut t := terminal_from_userdata(userdata)
	if f := t.cb_reset {
		f(mut t)
	}
}

fn window_resize_trampoline(_ voidptr, userdata voidptr, req &C.GhosttyTerminalResizeWindow) {
	mut t := terminal_from_userdata(userdata)
	f := t.cb_window_resize or { return }
	if isnil(req) {
		return
	}
	// Only read the union member matching the tag; unknown tags are still
	// delivered with only `kind` set.
	mut rows, mut columns := u16(0), u16(0)
	if req.tag == i32(WindowResizeKind.grid) {
		grid := unsafe { req.value.grid }
		rows = grid.rows
		columns = grid.columns
	}
	f(mut t, WindowResize{
		kind:    unsafe { WindowResizeKind(req.tag) }
		rows:    rows
		columns: columns
	})
}

fn enquiry_trampoline(_ voidptr, userdata voidptr) C.GhosttyString {
	mut t := terminal_from_userdata(userdata)
	f := t.cb_enquiry or { return C.GhosttyString{} }
	return t.effect_string(f(mut t))
}

fn xtversion_trampoline(_ voidptr, userdata voidptr) C.GhosttyString {
	mut t := terminal_from_userdata(userdata)
	f := t.cb_xtversion or { return C.GhosttyString{} }
	return t.effect_string(f(mut t).bytes())
}

fn size_trampoline(_ voidptr, userdata voidptr, out &C.GhosttySizeReportSize) bool {
	mut t := terminal_from_userdata(userdata)
	f := t.cb_size or { return false }
	s := f(mut t) or { return false }
	unsafe {
		*out = s.to_c()
	}
	return true
}

fn color_scheme_trampoline(_ voidptr, userdata voidptr, out &i32) bool {
	mut t := terminal_from_userdata(userdata)
	f := t.cb_color_scheme or { return false }
	s := f(mut t) or { return false }
	unsafe {
		*out = i32(s)
	}
	return true
}

fn device_attributes_trampoline(_ voidptr, userdata voidptr, out &C.GhosttyDeviceAttributes) bool {
	mut t := terminal_from_userdata(userdata)
	f := t.cb_device_attributes or { return false }
	d := f(mut t) or { return false }
	unsafe {
		*out = d.to_c()
	}
	return true
}
