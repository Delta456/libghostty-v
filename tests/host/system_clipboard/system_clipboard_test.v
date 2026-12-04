module main

import libghostty.host.system_clipboard { Access, Backend, Config, SystemClipboard }
import encoding.base64
import libghostty { Terminal }

@[heap]
struct AskLog {
mut:
	calls []Access
}

@[heap]
struct PTYLog {
mut:
	out []u8
}

// FakeBackend keeps clipboard text in memory so tests never touch the real
// system clipboard.
@[heap]
struct FakeBackend {
mut:
	text   map[string]string
	copies int
	freed  bool
}

fn (mut b FakeBackend) copy(location libghostty.ClipboardLocation, text string) bool {
	b.text[location.str()] = text
	b.copies++
	return true
}

fn (mut b FakeBackend) paste(location libghostty.ClipboardLocation) string {
	return b.text[location.str()] or { '' }
}

fn (mut b FakeBackend) clear(location libghostty.ClipboardLocation) {
	b.text.delete(location.str())
}

fn (mut b FakeBackend) free() {
	b.freed = true
}

fn setup(cfg Config) !(&Terminal, &SystemClipboard, &FakeBackend, &PTYLog) {
	mut fake := &FakeBackend{}
	mut pty := &PTYLog{}
	mut t := Terminal.new(
		cols:         40
		rows:         5
		on_write_pty: fn [mut pty] (mut _ Terminal, data []u8) {
			pty.out << data
		}
	)!
	mut sc := SystemClipboard.attach(mut t, Config{
		...cfg
		backend: Backend(fake)
	})!
	return t, sc, fake, pty
}

fn osc52_write(text string) string {
	return '\x1b]52;c;${base64.encode_str(text)}\x07'
}

fn test_write_reaches_backend() {
	mut t, mut sc, fake, _ := setup()!
	defer {
		sc.free()
		t.free()
	}
	t.vt_write_string(osc52_write('hello clipboard'))
	assert fake.text['standard'] == 'hello clipboard'
}

fn test_write_denied_by_policy() {
	mut t, mut sc, fake, _ := setup(write: .deny)!
	defer {
		sc.free()
		t.free()
	}
	t.vt_write_string(osc52_write('nope'))
	assert fake.copies == 0
}

fn test_read_denied_by_default() {
	mut t, mut sc, mut fake, pty := setup()!
	defer {
		sc.free()
		t.free()
	}
	fake.text['standard'] = 'secret'
	t.vt_write_string('\x1b]52;c;?\x07')
	assert !pty.out.bytestr().contains(base64.encode_str('secret'))
}

fn test_listing_formats_needs_no_permission() {
	// Asking only which formats the clipboard holds (OSC 5522, MIME list
	// ".") is answered even though reading is denied, and never reveals the
	// text itself.
	for text in ['secret', ''] {
		mut t, mut sc, mut fake, pty := setup()!
		fake.text['standard'] = text
		t.vt_write_string('\x1b]5522;type=read:id=r1;${base64.encode_str('.')}\x1b\\')
		reply := pty.out.bytestr()
		assert reply.contains('status=DONE')
		// The listing has one format per line.
		assert reply.contains(base64.encode_str('text/plain\n')) == (text != '')
		assert !reply.contains(base64.encode_str('secret'))
		sc.free()
		t.free()
	}
}

fn test_read_allowed() {
	mut t, mut sc, mut fake, pty := setup(read: .allow)!
	defer {
		sc.free()
		t.free()
	}
	fake.text['standard'] = 'shared text'
	t.vt_write_string('\x1b]52;c;?\x07')
	assert pty.out.bytestr().contains(base64.encode_str('shared text'))
}

fn test_read_ask_uses_confirm() {
	mut asked := &AskLog{}
	mut t, mut sc, mut fake, pty := setup(
		read:    .ask
		confirm: fn [mut asked] (a Access) bool {
			asked.calls << a
			return true
		}
	)!
	defer {
		sc.free()
		t.free()
	}
	fake.text['standard'] = 'asked'
	t.vt_write_string('\x1b]52;c;?\x07')
	assert asked.calls.len == 1
	assert !asked.calls[0].write
	assert pty.out.bytestr().contains(base64.encode_str('asked'))
}

fn test_ask_without_confirm_denies() {
	mut t, mut sc, fake, _ := setup(write: .ask)!
	defer {
		sc.free()
		t.free()
	}
	t.vt_write_string(osc52_write('x'))
	assert fake.copies == 0
}

fn test_clear_and_free() {
	mut t, mut sc, mut fake, _ := setup()!
	fake.text['standard'] = 'old'
	// An OSC 52 write with empty data clears the clipboard.
	t.vt_write_string('\x1b]52;c;\x07')
	assert 'standard' !in fake.text
	sc.free()
	sc.free() // idempotent
	assert fake.freed
	// After free, the terminal no longer forwards clipboard writes.
	t.vt_write_string(osc52_write('after free'))
	assert 'standard' !in fake.text
	t.free()
}

// The handler survives the terminal being freed first.
fn test_free_after_terminal() {
	mut t, mut sc, fake, _ := setup()!
	t.free()
	sc.free()
	assert fake.freed
}

fn test_text_mime_types() {
	// text/plain with any parameters, and the X11 text targets, in any case.
	for m in ['text/plain', 'text/plain;charset=utf-8', 'text/plain ; charset=utf-8', 'TEXT/PLAIN',
		'UTF8_STRING', 'TEXT', 'STRING', 'utf8_string'] {
		assert system_clipboard.is_text_mime(m), m
	}
	// Near misses: another type that only starts with text/plain.
	for m in ['text/plainfoo', 'text/plain-x', 'image/png', 'text/html', 'application/octet-stream',
		''] {
		assert !system_clipboard.is_text_mime(m), m
	}
}
