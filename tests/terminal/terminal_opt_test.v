module main

import libghostty { ClipboardContent, ClipboardRead, ClipboardReadReply, ClipboardWrite, ClipboardWriteReply, ColorRGB, ColorScheme, CursorStyle, DesktopNotification, DeviceAttributes, ModeConfig, Palette, ProgramStatus, ProgressReport, ProgressState, RenderState, SemanticPrompt, SizeReportSize, Terminal, TerminalConfig, UnknownSequence, WindowResize }

// Ported from go-libghostty terminal_opt_test.go (option setters and
// effects). Render-state captures inside callbacks are omitted (other scope).

// EffectLog records effect callbacks. Closures capture a reference to it,
// since V closures capture variables by value.
@[heap]
struct EffectLog {
mut:
	out           []u8
	count         int
	bools         []bool
	order         []string
	writes        []ClipboardWrite
	reads         []ClipboardRead
	notifications []DesktopNotification
	reports       []ProgressReport
	statuses      []ProgramStatus
	sequences     []UnknownSequence
	prompts       []SemanticPrompt
	resizes       []WindowResize
	text          string
}

struct ProgressCase {
	sequence string
	state    ProgressState
	progress i8
}

struct PullCase {
	name   string
	pull   ?bool
	want_y u16
}

fn new_pty_terminal(mut log EffectLog, cfg TerminalConfig) !&Terminal {
	mut t := Terminal.new(cfg)!
	t.on_write_pty(fn [mut log] (mut _ Terminal, data []u8) {
		log.out << data
	})
	return t
}

fn test_terminal_set_title_and_pwd() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.set_title('my terminal')!
	assert t.title()! == 'my terminal'
	t.set_title('')!
	assert t.title()! == ''
	t.set_pwd('/tmp')!
	assert t.pwd()! == '/tmp'
	t.set_pwd('')!
	assert t.pwd()! == ''
}

fn test_terminal_set_colors() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	white := ColorRGB{255, 255, 255}
	black := ColorRGB{0, 0, 0}
	t.set_color_foreground(white)!
	t.set_color_background(black)!
	t.set_color_cursor(white)!
	assert t.color_background()? == black
	assert t.color_cursor()? == white
	t.set_color_foreground(none)!
	t.set_color_background(none)!
	t.set_color_cursor(none)!
	assert t.color_cursor() == none
}

// apc_terminal returns a terminal that stores Kitty images.
fn apc_terminal() !&Terminal {
	mut t := Terminal.new(cols: 20, rows: 5)!
	t.resize(20, 5, 8, 16)!
	t.set_kitty_image_storage_limit(u64(1024 * 1024))!
	return t
}

// kitty_rgb_image sends a 2x2 RGB Kitty image with id `id`. The APC limits
// count its payload, the 16 base64 characters after `;`.
fn kitty_rgb_image(mut t Terminal, id int) {
	t.vt_write_string('\x1b_Ga=t,f=24,s=2,v=2,i=${id},q=2;${'A'.repeat(16)}\x1b\\')
}

fn has_image(t &Terminal, id u32) bool {
	kg := t.kitty_graphics() or { return false }
	_ := kg.image(id) or { return false }
	return true
}

fn test_terminal_set_apc_max_bytes() {
	// A Kitty command longer than the limit isn't buffered whole, so the
	// image isn't stored; `none` restores the default, which allows it.
	mut t := apc_terminal()!
	defer { t.free() }
	t.set_apc_max_bytes(8)!
	kitty_rgb_image(mut t, 1)
	assert !has_image(t, 1)
	t.set_apc_max_bytes(none)!
	kitty_rgb_image(mut t, 2)
	assert has_image(t, 2)
}

fn test_terminal_set_apc_max_bytes_kitty() {
	mut t := apc_terminal()!
	defer { t.free() }
	t.set_apc_max_bytes_kitty(8)!
	kitty_rgb_image(mut t, 1)
	assert !has_image(t, 1)
	t.set_apc_max_bytes_kitty(16)!
	kitty_rgb_image(mut t, 2)
	assert has_image(t, 2)
	t.set_apc_max_bytes_kitty(none)!
	kitty_rgb_image(mut t, 3)
	assert has_image(t, 3)
}

fn test_terminal_kitty_clipboard_write_max_bytes() {
	mut t := Terminal.new(cols: 80, rows: 24, kitty_clipboard_write_max_bytes: 4)!
	defer { t.free() }
	assert t.kitty_clipboard_write_max_bytes()! == 4
	t.set_kitty_clipboard_write_max_bytes(none)!
	assert t.kitty_clipboard_write_max_bytes()! == 64 * 1024 * 1024
}

fn test_terminal_kitty_image_options() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.set_kitty_image_storage_limit(u64(1234)) or {
		// Kitty graphics may be disabled at build time.
		assert libghostty.is_result(err, .unsupported)
		return
	}
	assert t.kitty_image_storage_limit()! == 1234
	t.set_kitty_image_storage_limit(none)!
	assert t.kitty_image_storage_limit()! == 10_000_000
	t.set_kitty_image_medium_file(true)!
	assert t.kitty_image_medium_file()!
	t.set_kitty_image_medium_shared_mem(true)!
	assert t.kitty_image_medium_shared_mem()!
	t.set_kitty_image_medium_temp_file('/var/tmp/x')!
	assert t.kitty_image_medium_temp_file()! == '/var/tmp/x'
	t.set_kitty_image_medium_temp_file(none)!
	assert t.kitty_image_medium_temp_file()! == ''
}

fn test_terminal_with_bell() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:    80
		rows:    24
		on_bell: fn [mut log] (mut _ Terminal) {
			log.count++
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x07')
	assert log.count == 1
	t.vt_write_string('\x07\x07')
	assert log.count == 3
}

fn test_terminal_on_bell() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut log := &EffectLog{}
	t.on_bell(fn [mut log] (mut _ Terminal) {
		log.count++
	})
	t.vt_write_string('\x07')
	assert log.count == 1
	t.on_bell(none)
	t.vt_write_string('\x07')
	assert log.count == 1
}

fn test_terminal_with_render_hold() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:           80
		rows:           24
		on_render_hold: fn [mut log] (mut _ Terminal, held bool) {
			log.bools << held
		}
	)!
	defer { t.free() }
	// Repeating a mode transition must not emit duplicate notifications.
	t.vt_write_string('\x1b[?2026h\x1b[?2026h')
	t.vt_write_string('\x1b[?2026l\x1b[?2026l')
	// A full reset and a resize both end an active hold.
	t.vt_write_string('\x1b[?2026h')
	t.reset()
	t.vt_write_string('\x1b[?2026h')
	t.resize(81, 25, 8, 16)!
	// Direct mode changes don't report transitions.
	t.set_mode(libghostty.mode_synchronized_output, true)!
	t.set_mode(libghostty.mode_synchronized_output, false)!
	assert log.bools == [true, false, true, false, true, false]
}

fn test_terminal_on_render_hold() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut log := &EffectLog{}
	t.on_render_hold(fn [mut log] (mut _ Terminal, held bool) {
		log.bools << held
	})
	t.vt_write_string('\x1b[?2026h')
	t.on_render_hold(none)
	t.vt_write_string('\x1b[?2026l')
	assert log.bools == [true]
}

fn test_terminal_with_clipboard_write() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:               80
		rows:               24
		on_clipboard_write: fn [mut log] (mut _ Terminal, w ClipboardWrite) ClipboardWriteReply {
			log.writes << w
			return ClipboardWriteReply{
				result: .denied
			}
		}
	)!
	defer { t.free() }
	// OSC 52 is decoded (binary-safe) even when split across writes.
	t.vt_write_string('\x1b]52;c;aGVs')
	t.vt_write_string('bG8Ad29ybGQ=\x1b\\')
	assert log.writes.len == 1
	assert log.writes[0].location == .standard
	assert log.writes[0].contents.len == 1
	assert log.writes[0].contents[0].mime == 'text/plain'
	assert log.writes[0].contents[0].data == 'hello\x00world'.bytes()

	// An empty content list is a clear.
	t.vt_write_string('\x1b]52;s;\x1b\\')
	assert log.writes.len == 2
	assert log.writes[1].location == .selection
	assert log.writes[1].contents.len == 0

	// iTerm2 Copy uses the same callback.
	t.vt_write_string('\x1b]1337;Copy=:aVRlcm0=\x1b\\')
	assert log.writes.len == 3
	assert log.writes[2].contents[0].data == 'iTerm'.bytes()

	// Reads and malformed payloads are ignored.
	t.vt_write_string('\x1b]52;c;?\x1b\\')
	t.vt_write_string('\x1b]52;c;%%%\x1b\\')
	assert log.writes.len == 3

	// Callback data was copied into V memory.
	assert log.writes[0].contents[0].data == 'hello\x00world'.bytes()
}

fn test_terminal_on_clipboard_write() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut log := &EffectLog{}
	t.on_clipboard_write(fn [mut log] (mut _ Terminal, w ClipboardWrite) ClipboardWriteReply {
		log.count++
		log.writes << w
		return ClipboardWriteReply{
			result: .success
		}
	})
	t.vt_write_string('\x1b]52;p;eA==\x1b\\')
	assert log.count == 1
	assert log.writes[0].location == .primary
	t.on_clipboard_write(none)
	t.vt_write_string('\x1b]52;p;eA==\x1b\\')
	assert log.count == 1
}

fn test_terminal_clipboard_write_kitty_reply_and_grant() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:               80
		rows:               24
		on_clipboard_write: fn [mut log] (mut _ Terminal, w ClipboardWrite) ClipboardWriteReply {
			log.writes << w
			return ClipboardWriteReply{
				result:   .success
				remember: true
			}
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b]5522;type=write:id=g1:pw=c2VjcmV0:name=YXBw\x1b\\')
	t.vt_write_string('\x1b]5522;type=wdata\x1b\\')
	t.vt_write_string('\x1b]5522;type=write:id=g2:pw=c2VjcmV0:name=YXBw\x1b\\')
	t.vt_write_string('\x1b]5522;type=wdata\x1b\\')
	assert log.writes.len == 2
	assert log.writes[0].name == 'app'
	assert !log.writes[0].granted
	assert log.writes[0].can_remember
	assert log.writes[1].granted
	assert log.out.bytestr() == '\x1b]5522;type=write:status=DONE:id=g1\x1b\\' +
		'\x1b]5522;type=write:status=DONE:id=g2\x1b\\'
}

fn test_terminal_clipboard_read_replies() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:              80
		rows:              24
		on_clipboard_read: fn [mut log] (mut _ Terminal, r ClipboardRead) ClipboardReadReply {
			log.reads << r
			if r.list {
				return ClipboardReadReply{
					result:    .success
					available: ['text/plain', 'image/png']
				}
			}
			return ClipboardReadReply{
				result:   .success
				contents: [ClipboardContent{
					mime: 'text/plain'
					data: 'hello'.bytes()
				}]
			}
		}
	)!
	defer { t.free() }
	// OSC 52 asks for text and the reply keeps the BEL terminator.
	t.vt_write_string('\x1b]52;p;?\x07')
	assert log.reads.len == 1
	r := log.reads[0]
	assert r.location == .primary
	assert r.mimes == ['text/plain']
	assert !r.list && r.name == '' && !r.granted && !r.can_remember
	assert log.out.bytestr() == '\x1b]52;p;aGVsbG8=\x07'

	// Kitty's "." MIME asks for the available-target listing.
	log.out.clear()
	t.vt_write_string('\x1b]5522;type=read:id=list:name=YXBw;Lg==\x1b\\')
	assert log.reads.len == 2
	r2 := log.reads[1]
	assert r2.list && r2.mimes.len == 0 && r2.name == 'app'
	assert log.out.bytestr().contains(';dGV4dC9wbGFpbiBpbWFnZS9wbmcK\x1b\\')

	t.on_clipboard_read(none)
	log.out.clear()
	t.vt_write_string('\x1b]52;c;?\x1b\\')
	assert log.reads.len == 2
	assert log.out.len == 0
}

fn test_terminal_desktop_notification_effect() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:                    80
		rows:                    24
		on_desktop_notification: fn [mut log] (mut _ Terminal, n DesktopNotification) {
			log.notifications << n
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b]777;notify;Codex;')
	assert log.notifications.len == 0
	t.vt_write_string('Needs attention\x1b\\')
	assert log.notifications.len == 1
	assert log.notifications[0] == DesktopNotification{'Codex', 'Needs attention'}
	t.vt_write_string('\x1b]9;Build complete\x07')
	assert log.notifications.len == 2
	assert log.notifications[1] == DesktopNotification{'', 'Build complete'}
	assert log.notifications[0].title == 'Codex'
	t.on_desktop_notification(none)
	t.vt_write_string('\x1b]9;Ignored\x07')
	assert log.notifications.len == 2
}

fn test_terminal_progress_report_effect() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:               80
		rows:               24
		on_progress_report: fn [mut log] (mut _ Terminal, r ProgressReport) {
			log.reports << r
		}
	)!
	defer { t.free() }
	cases := [
		ProgressCase{'\x1b]9;4;0;\x1b\\', .remove, -1},
		ProgressCase{'\x1b]9;4;1;42\x07', .set, 42},
		ProgressCase{'\x1b]9;4;2;7\x1b\\', .error, 7},
		ProgressCase{'\x1b]9;4;3\x1b\\', .indeterminate, -1},
		ProgressCase{'\x1b]9;4;4;75\x1b\\', .pause, 75},
	]
	for i, c in cases {
		mid := c.sequence.len / 2
		t.vt_write_string(c.sequence[..mid])
		assert log.reports.len == i
		t.vt_write_string(c.sequence[mid..])
		assert log.reports.len == i + 1
		assert log.reports[i].state == c.state
		assert log.reports[i].progress == c.progress
	}
	t.on_progress_report(none)
	t.vt_write_string('\x1b]9;4;1;90\x1b\\')
	assert log.reports.len == cases.len
}

fn test_terminal_program_status_effect() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:              80
		rows:              24
		on_program_status: fn [mut log] (mut _ Terminal, s ProgramStatus) {
			log.statuses << s
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b]7501;state=blocked:kind=permission:app=terraform:msg=QXBwbHk/\x1b\\')
	t.vt_write_string('\x1b]7501;state=working:id=build/test:progress=42\x07')
	t.vt_write_string('\x1b]7501;state=clear:id=build\x1b\\')
	assert log.statuses == [
		ProgramStatus{
			state:    .blocked
			kind:     .permission
			progress: -1
			app:      'terraform'
			message:  'Apply?'
		},
		ProgramStatus{
			state:    .working
			kind:     .none
			progress: 42
			id:       'build/test'
		},
		ProgramStatus{
			state:    .clear
			kind:     .none
			progress: -1
			id:       'build'
		},
	]
	t.on_program_status(none)
	t.vt_write_string('\x1b]7501;state=idle\x1b\\')
	assert log.statuses.len == 3
}

fn test_terminal_program_status_query() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log, cols: 80, rows: 24)!
	defer { t.free() }
	// Without a callback the support query is unanswered.
	t.vt_write_string('\x1b]7501;?\x1b\\')
	assert log.out.len == 0
	t.on_program_status(fn (mut _ Terminal, _ ProgramStatus) {})
	t.vt_write_string('\x1b]7501;?\x1b\\')
	reply := log.out.bytestr()
	assert reply.starts_with('\x1b]7501;?:states=')
	for want in ['working', 'blocked', ':kinds=', 'permission'] {
		assert reply.contains(want)
	}
}

fn test_terminal_write_pty_da1() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:         80
		rows:         24
		on_write_pty: fn [mut log] (mut _ Terminal, data []u8) {
			log.out << data
		}
	)!
	defer { t.free() }
	// A DA1 query produces a response via write_pty.
	t.vt_write_string('\x1b[c')
	assert log.out.len > 0
	assert log.out.bytestr() == '\x1b[?62;22c'
}

fn test_terminal_write_pty_decrqm() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log, cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string('\x1b[?7$p')
	assert log.out.bytestr() == '\x1b[?7;1$y'
	log.out.clear()
	t.vt_write_string('\x1b[4h\x1b[4$p')
	assert log.out.bytestr() == '\x1b[4;1$y'
}

fn test_terminal_with_title_changed() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:             80
		rows:             24
		on_title_changed: fn [mut log] (mut t Terminal) {
			log.count++
			log.text = t.title() or { '' }
		}
	)!
	defer { t.free() }
	// OSC 2 sets the title.
	t.vt_write_string('\x1b]2;hello\x07')
	assert log.count == 1
	assert log.text == 'hello'
}

fn test_terminal_callbacks_set_and_cleared_at_runtime() {
	// new_pty_terminal collects write_pty replies in log.out.
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log, cols: 80, rows: 24)!
	defer { t.free() }
	t.on_title_changed(fn [mut log] (mut t Terminal) {
		log.count++
	})
	t.on_color_scheme(fn (mut _ Terminal) ?ColorScheme {
		return .dark
	})
	t.on_device_attributes(fn (mut _ Terminal) ?DeviceAttributes {
		return none // libghostty's defaults
	})
	t.vt_write_string('\x1b]2;one\x07\x1b[?996n')
	assert log.count == 1
	assert log.out.bytestr() == '\x1b[?997;1n' // dark
	log.out.clear()
	t.vt_write_string('\x1b[c')
	assert log.out.bytestr().starts_with('\x1b[?') // the default DA1 reply

	// Clearing a callback stops it, and libghostty stops answering the query.
	t.on_title_changed(none)
	t.on_color_scheme(none)
	log.out.clear()
	t.vt_write_string('\x1b]2;two\x07\x1b[?996n')
	assert log.count == 1
	assert log.out.len == 0
	assert t.title()! == 'two'
}

fn test_terminal_with_enquiry() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:       80
		rows:       24
		on_enquiry: fn (mut _ Terminal) []u8 {
			return 'hello'.bytes()
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x05')
	assert log.out.bytestr() == 'hello'
	// A second ENQ reuses (and replaces) the retained reply buffer.
	t.vt_write_string('\x05')
	assert log.out.bytestr() == 'hellohello'
}

fn test_terminal_with_xtversion() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:         80
		rows:         24
		on_xtversion: fn (mut _ Terminal) string {
			return 'myterm 1.0'
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b[>q')
	assert log.out.bytestr().contains('myterm 1.0')
}

fn test_terminal_size_and_color_scheme_effects() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:            80
		rows:            24
		on_size:         fn (mut _ Terminal) ?SizeReportSize {
			return SizeReportSize{
				rows:        24
				columns:     80
				cell_width:  10
				cell_height: 20
			}
		}
		on_color_scheme: fn (mut _ Terminal) ?ColorScheme {
			return .dark
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b[18t')
	assert log.out.bytestr() == '\x1b[8;24;80t'
	log.out.clear()
	t.vt_write_string('\x1b[?996n')
	assert log.out.bytestr() == '\x1b[?997;1n'
	log.out.clear()
	// Returning none suppresses the report.
	t.on_size(fn (mut _ Terminal) ?SizeReportSize {
		return none
	})
	t.vt_write_string('\x1b[18t')
	assert log.out.len == 0
}

fn test_terminal_device_attributes_custom() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:                 80
		rows:                 24
		on_device_attributes: fn (mut _ Terminal) ?DeviceAttributes {
			return DeviceAttributes{
				conformance_level: 64
				features:          [u16(1), 22]
			}
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b[c')
	assert log.out.bytestr() == '\x1b[?64;1;22c'
}

fn test_terminal_device_attributes_default() {
	// A handler returning none gets the library's default reply.
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:                 80
		rows:                 24
		on_device_attributes: fn (mut _ Terminal) ?DeviceAttributes {
			return none
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b[c')
	assert log.out.bytestr() == '\x1b[?62;22c'
}

fn test_terminal_set_color_palette() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut p := Palette{}
	for i in 0 .. 256 {
		p[i] = ColorRGB{u8(i), u8(i), u8(i)}
	}
	t.set_color_palette(p)!
	assert t.color_palette()![7] == ColorRGB{7, 7, 7}
	t.set_color_palette(none)!
	assert t.color_palette()! == libghostty.default_palette()
}

fn test_terminal_set_scrollback_limits() {
	mut t := Terminal.new(
		cols:                 80
		rows:                 24
		max_scrollback_bytes: 4096
		max_scrollback_lines: 100
	)!
	defer { t.free() }
	assert t.scrollback_max_bytes()? == 4096
	assert t.scrollback_max_lines()? == 100
	// The byte limit has a real default; the max value removes it.
	t.set_scrollback_max_bytes(none)!
	assert t.scrollback_max_bytes()? == 10_000
	t.set_scrollback_max_bytes(max_u64)!
	assert t.scrollback_max_bytes() == none
	t.set_scrollback_max_lines(none)!
	assert t.scrollback_max_lines() == none
}

fn test_terminal_default_cursor() {
	// The defaults are what DECSCUSR reset (CSI 0 q) selects.
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut rs := RenderState.new()!
	defer { rs.free() }
	t.set_default_cursor_style(CursorStyle.bar)!
	t.set_default_cursor_blink(true)!
	t.vt_write_string('\x1b[4q\x1b[0q') // steady underline, then reset
	rs.update(t)!
	assert rs.cursor_visual_style()! == .bar
	assert rs.cursor_blinking()!
	t.set_default_cursor_style(none)!
	t.set_default_cursor_blink(none)!
	t.vt_write_string('\x1b[4q\x1b[0q')
	rs.update(t)!
	assert rs.cursor_visual_style()! == .block
	assert !rs.cursor_blinking()!
}

fn test_terminal_additional_options() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	t.set_glyph_protocol(true)!
}

fn test_terminal_glyph_protocol_opt_in() {
	query := '\x1b_25a1;s\x1b\\'
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log, cols: 80, rows: 24)!
	defer { t.free() }
	t.vt_write_string(query)
	assert log.out.len == 0
	t.set_glyph_protocol(true)!
	t.vt_write_string(query)
	assert log.out.bytestr() == '\x1b_25a1;s;fmt=glyf\x1b\\'
	log.out.clear()
	t.set_glyph_protocol(false)!
	t.vt_write_string(query)
	assert log.out.len == 0
}

fn test_terminal_pwd_changed_effect() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:           80
		rows:           24
		on_pwd_changed: fn [mut log] (mut t Terminal) {
			log.count++
			log.text = t.pwd() or { '' }
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b]7;file:///tmp\x07')
	assert log.count == 1
	assert log.text == 'file:///tmp'
	t.on_pwd_changed(none)
	t.vt_write_string('\x1b]7;file:///var\x07')
	assert log.count == 1
}

fn test_terminal_mode_default() {
	mut t := Terminal.new(
		cols:          80
		rows:          24
		mode_defaults: [ModeConfig{libghostty.mode_grapheme_cluster, true}]
	)!
	defer { t.free() }
	assert t.mode(libghostty.mode_grapheme_cluster)!
	t.set_mode(libghostty.mode_grapheme_cluster, false)!
	t.reset()
	assert t.mode(libghostty.mode_grapheme_cluster)!
	t.set_mode_default(libghostty.mode_grapheme_cluster, false)!
	assert !t.mode(libghostty.mode_grapheme_cluster)!
	t.set_mode_default(libghostty.mode_alt_screen, true) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected a transition mode to reject a default'
}

fn test_terminal_title_report() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log, cols: 80, rows: 24, title_report: true)!
	defer { t.free() }
	t.vt_write_string('\x1b]2;safe title\x1b\\')
	t.vt_write_string('\x1b[21t')
	assert log.out.bytestr() == '\x1b]lsafe title\x1b\\'
	log.out.clear()
	t.set_title_report(false)!
	t.vt_write_string('\x1b[21t')
	assert log.out.len == 0
}

fn test_terminal_checksum_report() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log,
		cols:            80
		rows:            24
		checksum_report: true
		checksum_flags:  libghostty.ChecksumFlags.no_negate | .full_codepoint
	)!
	defer { t.free() }
	query := '\x1b[7;1;1;1;24;80*y'
	t.vt_write_string('hello')
	t.vt_write_string(query)
	got := log.out.bytestr()
	assert got.starts_with('\x1bP7!~') && got.ends_with('\x1b\\')
	assert got.len == '\x1bP7!~0000\x1b\\'.len
	log.out.clear()
	t.set_checksum_report(false)!
	t.vt_write_string(query)
	assert log.out.len == 0
}

fn test_terminal_checksum_flags() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	all := libghostty.ChecksumFlags.no_negate | .no_attributes | .keep_spaces | .unwritten_as_space | .full_codepoint
	t.set_checksum_flags(all)!
	unknown_bit := u8(1) << 5
	t.set_checksum_flags(unsafe { libghostty.ChecksumFlags(unknown_bit) }) or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected invalid_value for an undefined flag'
}

fn test_terminal_terminfo_name() {
	mut log := &EffectLog{}
	mut t := new_pty_terminal(mut log, cols: 80, rows: 24, terminfo_name: 'xterm')!
	defer { t.free() }
	query := '\x1bP+q544E\x1b\\'
	t.vt_write_string(query)
	assert log.out.bytestr() == '\x1bP1+r544E=787465726D\x1b\\'
	log.out.clear()
	t.set_terminfo_name('')!
	t.vt_write_string(query)
	assert log.out.len == 0
	if _ := t.set_terminfo_name('x'.repeat(129)) {
		assert false, 'expected a >128 byte name to be rejected'
	}
}

fn test_terminal_unknown_sequence_effect() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:                80
		rows:                24
		unknown_max_bytes:   8
		on_unknown_sequence: fn [mut log] (mut _ Terminal, s UnknownSequence) {
			log.sequences << s
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b_abc;')
	assert log.sequences.len == 0
	t.vt_write_string('xy\x1b\\')
	assert log.sequences.len == 1
	s0 := log.sequences[0] as libghostty.UnknownAPCSequence
	assert !s0.truncated && s0.content == 'abc;xy'.bytes()

	t.vt_write_string('\x1b_abcdefghijkl\x1b\\')
	assert log.sequences.len == 2
	s1 := log.sequences[1] as libghostty.UnknownAPCSequence
	assert s1.truncated
	assert s1.content == 'abcdefgh'.bytes()
	assert (log.sequences[0] as libghostty.UnknownAPCSequence).content == 'abc;xy'.bytes()

	t.on_unknown_sequence(none)
	t.vt_write_string('\x1b_ignored\x1b\\')
	assert log.sequences.len == 2

	t.on_unknown_sequence(fn [mut log] (mut _ Terminal, s UnknownSequence) {
		log.sequences << s
	})
	t.set_unknown_max_bytes(0)!
	t.vt_write_string('\x1b_disabled\x1b\\')
	assert log.sequences.len == 2
}

fn test_terminal_unknown_osc_effect() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:                10
		rows:                3
		unknown_max_bytes:   8
		on_unknown_sequence: fn [mut log] (mut _ Terminal, s UnknownSequence) {
			log.sequences << s
		}
	)!
	t.vt_write_string('\x1b]7400;')
	t.vt_write_string('hello\a\x1b]7401;ok\x1b\\')
	t.vt_write_string('\x1b]7402;cancel\x18\x1b]22;not-a-shape\a\x1b]2;title\a')
	assert log.sequences.len == 2
	first := log.sequences[0] as libghostty.UnknownOSCSequence
	second := log.sequences[1] as libghostty.UnknownOSCSequence
	assert first.content.bytestr() == '7400;hel'
	assert first.truncated && first.terminator == .bel
	assert second.content.bytestr() == '7401;ok'
	assert !second.truncated && second.terminator == .st
	t.set_unknown_max_bytes(0)!
	t.vt_write_string('\x1b]7400;ignored\a')
	assert log.sequences.len == 2
	t.free()
	assert first.content.bytestr() == '7400;hel'
}

fn test_terminal_resize_pull_scrollback() {
	cases := [
		PullCase{'default', none, 7},
		PullCase{'enabled', true, 7},
		PullCase{'disabled', false, 4},
	]
	for c in cases {
		mut t := Terminal.new(cols: 10, rows: 5, resize_pull_scrollback: c.pull)!
		for _ in 0 .. 10 {
			t.vt_write_string('line\r\n')
		}
		t.resize(10, 8, 8, 16)!
		assert t.cursor_y()! == c.want_y, c.name
		t.free()
	}
	// The setter toggles the behavior on a live terminal.
	mut t := Terminal.new(cols: 10, rows: 5)!
	defer { t.free() }
	t.set_resize_pull_scrollback(false)!
	for _ in 0 .. 10 {
		t.vt_write_string('line\r\n')
	}
	t.resize(10, 8, 8, 16)!
	assert t.cursor_y()! == 4
}

fn test_terminal_with_semantic_prompt() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:               80
		rows:               24
		on_semantic_prompt: fn [mut log] (mut _ Terminal, ev SemanticPrompt) {
			log.prompts << ev
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b]133;P;k=r\a')
	t.vt_write_string('\x1b]133;B\a')
	t.vt_write_string('\x1b]133;C;cmdline_url=ls%20-la\a')
	t.vt_write_string('\x1b]133;D;-1;err=boom\a')
	assert log.prompts == [
		SemanticPrompt{
			kind:        .prompt_start
			prompt_kind: .right
		},
		SemanticPrompt{
			kind:        .input_start
			prompt_kind: .primary
		},
		SemanticPrompt{
			kind:    .output_start
			command: 'ls -la'
		},
		SemanticPrompt{
			kind:          .command_end
			has_exit_code: true
			exit_code:     -1
			error:         'boom'
		},
	]
}

fn test_terminal_on_semantic_prompt() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut log := &EffectLog{}
	t.on_semantic_prompt(fn [mut log] (mut _ Terminal, ev SemanticPrompt) {
		log.prompts << ev
	})
	t.vt_write_string('\x1b]133;A\a')
	t.on_semantic_prompt(none)
	t.vt_write_string('\x1b]133;B\a')
	assert log.prompts.len == 1
	assert log.prompts[0].kind == .prompt_start
}

fn test_terminal_with_reset() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:               80
		rows:               24
		on_progress_report: fn [mut log] (mut _ Terminal, _ ProgressReport) {
			log.order << 'progress'
		}
		on_program_status:  fn [mut log] (mut _ Terminal, s ProgramStatus) {
			assert s.state == .clear && s.id == ''
			log.order << 'status'
		}
		on_reset:           fn [mut log] (mut _ Terminal) {
			log.order << 'reset'
		}
	)!
	defer { t.free() }
	// A soft reset (DECSTR) doesn't report a full reset.
	t.vt_write_string('\x1b[!p')
	assert log.order.len == 0
	// RIS reports progress removal and status clear before the reset.
	t.vt_write_string('\x1bc')
	assert log.order == ['progress', 'status', 'reset']
}

fn test_terminal_on_reset() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut log := &EffectLog{}
	t.on_reset(fn [mut log] (mut _ Terminal) {
		log.count++
	})
	t.vt_write_string('\x1bc')
	t.on_reset(none)
	t.vt_write_string('\x1bc')
	assert log.count == 1
}

fn test_terminal_with_window_resize() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:             80
		rows:             24
		on_window_resize: fn [mut log] (mut _ Terminal, r WindowResize) {
			log.resizes << r
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x1b[8;40;120t')
	t.vt_write_string('\x1b[8;0;100t')
	assert log.resizes == [WindowResize{.grid, 40, 120}, WindowResize{.grid, 0, 100}]
	// The request alone doesn't resize the terminal.
	assert t.cols()! == 80 && t.rows()! == 24
}

fn test_terminal_on_window_resize() {
	mut t := Terminal.new(cols: 80, rows: 24)!
	defer { t.free() }
	mut log := &EffectLog{}
	t.on_window_resize(fn [mut log] (mut _ Terminal, _ WindowResize) {
		log.count++
	})
	t.vt_write_string('\x1b[8;40;120t')
	t.on_window_resize(none)
	t.vt_write_string('\x1b[8;40;120t')
	assert log.count == 1
}
