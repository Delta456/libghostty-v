module main

import libghostty { ClipboardContent, ClipboardRead, ClipboardReadReply, ClipboardWrite, ClipboardWriteReply, Formatter, SnapshotDecoder, Terminal }

@[heap]
struct EffectLog {
mut:
	out    []u8
	bells  int
	titles int
}

@[heap]
struct ClipLog {
mut:
	writes []ClipboardWrite
	reads  []ClipboardRead
	out    []u8
}

// Changes is what a callback saw when it tried to change its own terminal.
struct Changes {
mut:
	errors []string
}

// RegisteringWriter registers a bell callback on `t` while a formatter
// writes to it.
struct RegisteringWriter {
mut:
	t   &Terminal
	log &EffectLog
}

// write implements `io.Writer`.
fn (mut w RegisteringWriter) write(buf []u8) !int {
	mut log := w.log
	mut t := w.t
	t.on_bell(fn [mut log] (mut _ Terminal) {
		log.bells++
	})
	return buf.len
}

// A terminal decoded from a snapshot is built without `new`, so
// registering an effect on it must also install the userdata pointer the
// trampolines dereference.
fn test_effect_on_snapshot_decoded_terminal() {
	mut src := Terminal.new(cols: 20, rows: 5)!
	defer { src.free() }
	src.vt_write('hello'.bytes())
	snap := src.snapshot_bytes()!
	mut d := SnapshotDecoder.from_bytes(snap)!
	defer { d.free() }
	mut t := d.decode()!
	defer { t.free() }
	mut log := &EffectLog{}
	t.on_write_pty(fn [mut log] (mut _ Terminal, data []u8) {
		log.out << data
	})
	t.on_bell(fn [mut log] (mut _ Terminal) {
		log.bells++
	})
	t.vt_write('\x1b[5n\x07'.bytes())
	assert log.out.bytestr() == '\x1b[0n'
	assert log.bells == 1
}

// Closures (and the data they capture) are referenced from C only through
// the Terminal; a collection between registration and use must not free them.
fn test_effect_closures_survive_gc() {
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	lp := register_effects_for_gc_test(mut t)!
	for _ in 0 .. 3 {
		gc_collect()
		_ := []u8{len: 1 << 20, init: 0xaa}
	}
	t.vt_write('\x05\x1b[>q'.bytes())
	log := unsafe { &EffectLog(voidptr(lp)) }
	assert log.out.bytestr().starts_with('answer-20')
	assert log.out.bytestr().contains('vterm-5')
}

// register_effects_for_gc_test returns the log only as an integer, so the
// closures are the sole references to the captured heap data.
fn register_effects_for_gc_test(mut t Terminal) !u64 {
	mut log := &EffectLog{}
	answer := 'answer-${t.cols()!}'
	version := 'vterm-${t.rows()!}'
	t.on_write_pty(fn [mut log] (mut _ Terminal, data []u8) {
		log.out << data
	})
	t.on_enquiry(fn [answer] (mut _ Terminal) []u8 {
		return answer.bytes()
	})
	t.on_xtversion(fn [version] (mut _ Terminal) string {
		return version
	})
	return u64(voidptr(log))
}

fn test_effect_enquiry_and_xtversion() {
	mut log := &EffectLog{}
	mut t := Terminal.new(
		cols:         20
		rows:         5
		on_write_pty: fn [mut log] (mut _ Terminal, data []u8) {
			log.out << data
		}
		on_enquiry:   fn (mut _ Terminal) []u8 {
			return 'ENQ!'.bytes()
		}
		on_xtversion: fn (mut _ Terminal) string {
			return 'myterm 1.0'
		}
	)!
	defer { t.free() }
	t.vt_write('\x05'.bytes())
	assert log.out.bytestr() == 'ENQ!'
	log.out.clear()
	t.vt_write('\x1b[>q'.bytes())
	assert log.out.bytestr().contains('myterm 1.0')
	// Empty replies: ENQ sends nothing, XTVERSION falls back to the default.
	t.on_enquiry(fn (mut _ Terminal) []u8 {
		return []u8{}
	})
	t.on_xtversion(fn (mut _ Terminal) string {
		return ''
	})
	log.out.clear()
	t.vt_write('\x05'.bytes())
	assert log.out.len == 0
	t.vt_write('\x1b[>q'.bytes())
	assert log.out.bytestr().contains('libghostty')
}

fn test_effect_cleared_while_registered() {
	mut log := &EffectLog{}
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	t.on_bell(fn [mut log] (mut tt Terminal) {
		log.bells++
		// Clearing from inside the callback must be safe.
		tt.on_bell(none)
	})
	t.vt_write('\x07'.bytes())
	t.vt_write('\x07'.bytes())
	assert log.bells == 1
}

fn test_effect_registered_from_a_callback() {
	// A callback registered from another callback works from the next call
	// on, like one registered outside.
	mut log := &EffectLog{}
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	t.on_title_changed(fn [mut log] (mut tt Terminal) {
		tt.on_bell(fn [mut log] (mut _ Terminal) {
			log.bells++
		})
	})
	t.vt_write_string('\x1b]2;hi\x07')
	t.vt_write_string('\x07')
	assert log.bells == 1
	// And from a callback during the same write: the bell that follows in
	// that write isn't reported yet (the registration waits for the write to
	// return), the next one is.
	mut t2 := Terminal.new(cols: 20, rows: 5)!
	defer { t2.free() }
	t2.on_title_changed(fn [mut log] (mut tt Terminal) {
		tt.on_bell(fn [mut log] (mut _ Terminal) {
			log.bells += 10
		})
	})
	t2.vt_write_string('\x1b]2;hi\x07\x07')
	t2.vt_write_string('\x07')
	assert log.bells == 11
}

fn test_effect_registered_after_free_is_ignored() {
	mut t := Terminal.new(cols: 20, rows: 5)!
	t.free()
	t.on_bell(fn (mut _ Terminal) {})
	t.on_bell(none)
	assert isnil(t.raw())
}

fn test_effects_registered_together_from_a_callback() {
	// Every registration a callback makes is applied, not just one of them.
	mut log := &EffectLog{}
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	t.on_bell(fn [mut log] (mut tt Terminal) {
		tt.on_title_changed(fn [mut log] (mut _ Terminal) {
			log.titles++
		})
		tt.on_write_pty(fn [mut log] (mut _ Terminal, data []u8) {
			log.out << data
		})
	})
	t.vt_write_string('\x07')
	t.vt_write_string('\x1b]2;x\x07\x1b[5n')
	assert log.titles == 1
	assert log.out.bytestr() == '\x1b[0n'
}

fn test_effect_cleared_from_a_callback_can_be_registered_again() {
	// A clearing applied once the write returned stays applied once: a
	// callback registered afterwards keeps working.
	mut log := &EffectLog{}
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	t.on_bell(fn (mut _ Terminal) {})
	t.on_title_changed(fn (mut tt Terminal) {
		tt.on_bell(none)
	})
	t.vt_write_string('\x1b]2;x\x07')
	t.on_bell(fn [mut log] (mut _ Terminal) {
		log.bells++
	})
	t.vt_write_string('\x07')
	t.vt_write_string('\x07')
	assert log.bells == 2
}

fn test_effect_registered_from_a_formatter_writer() {
	mut log := &EffectLog{}
	mut t := Terminal.new(cols: 20, rows: 5)!
	defer { t.free() }
	t.vt_write_string('hello')
	mut f := Formatter.new(t)!
	defer { f.free() }
	mut w := RegisteringWriter{
		t:   t
		log: log
	}
	f.format(mut w)!
	t.vt_write_string('\x07')
	assert log.bells == 1
}

fn test_effect_clipboard_write_and_read() {
	mut log := &ClipLog{}
	mut t := Terminal.new(
		cols:               20
		rows:               5
		on_write_pty:       fn [mut log] (mut _ Terminal, data []u8) {
			log.out << data
		}
		on_clipboard_write: fn [mut log] (mut _ Terminal, w ClipboardWrite) ClipboardWriteReply {
			log.writes << w
			return ClipboardWriteReply{
				result: .success
			}
		}
		on_clipboard_read:  fn [mut log] (mut _ Terminal, r ClipboardRead) ClipboardReadReply {
			log.reads << r
			return ClipboardReadReply{
				result:   .success
				contents: [ClipboardContent{
					mime: 'text/plain'
					data: 'pasted'.bytes()
				}]
			}
		}
	)!
	defer { t.free() }
	// OSC 52 write of base64("hi").
	t.vt_write('\x1b]52;c;aGk=\x07'.bytes())
	assert log.writes.len == 1
	assert log.writes[0].location == .standard
	assert log.writes[0].contents.len == 1
	assert log.writes[0].contents[0].data.bytestr() == 'hi'
	// OSC 52 read; reply is base64("pasted").
	t.vt_write('\x1b]52;c;?\x07'.bytes())
	assert log.reads.len == 1
	assert log.reads[0].mimes == ['text/plain']
	assert log.out.bytestr().contains('cGFzdGVk')
}

fn test_effect_cannot_change_its_own_terminal() {
	// Setters and scrolling from a callback would change the terminal while
	// libghostty is processing; they fail instead.
	mut seen := &Changes{}
	mut t := Terminal.new(
		cols:    10
		rows:    2
		on_bell: fn [mut seen] (mut t Terminal) {
			t.set_scrollback_max_lines(5) or { seen.errors << err.msg() }
			t.scroll_viewport_top() or { seen.errors << err.msg() }
		}
	)!
	defer { t.free() }
	t.vt_write_string('\x07')
	assert seen.errors.len == 2
	for e in seen.errors {
		assert e.contains('called from a callback of the same terminal')
	}
	// Outside a callback they work.
	t.set_scrollback_max_lines(5)!
	t.scroll_viewport_top()!
}
