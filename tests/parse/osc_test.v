module main

import libghostty { OSCCommand, OSCCommandType, OSCParser, OSCTerminator }

fn osc_parse(mut p OSCParser, body string, end u8) OSCCommand {
	p.reset()
	p.feed_string(body)
	return p.end(end)
}

fn test_osc_parser_window_title() {
	mut p := OSCParser.new()!
	defer { p.free() }

	for b in '0;hello'.bytes() {
		p.next(b)
	}
	cmd := p.end(0x07)
	assert cmd.command_type() == .change_window_title
	assert cmd.window_title() or { 'none' } == 'hello'

	p.reset()
	p.feed('999999;unsupported'.bytes())
	assert p.end(0x07).command_type() == .invalid
}

fn test_osc_command_types_latest_protocols() {
	types := [OSCCommandType.kitty_clipboard_protocol, .kitty_dnd_protocol, .hierarchical_context,
		.kitty_desktop_notification]
	mut seen := map[i32]bool{}
	for ty in types {
		assert ty != .invalid
		assert i32(ty) !in seen
		seen[i32(ty)] = true
	}
	// The deprecated name must keep matching the command it was renamed to.
	assert libghostty.osc_command_context_signal == OSCCommandType.hierarchical_context
}

fn test_osc_parser_unknown() {
	mut p := OSCParser.new()!
	defer { p.free() }

	assert osc_parse(mut p, '7400;hello', 7).command_type() == .invalid
	p.set_unknown_max_bytes(8)!
	for tc in [[u8(7), u8(OSCTerminator.bel)], [u8(`\\`), u8(OSCTerminator.st)]] {
		c := osc_parse(mut p, '7400;hello', tc[0])
		assert c.command_type() == .unknown
		body := c.unknown_content() or { panic('no content') }
		assert body.bytestr() == '7400;hel'
		assert c.unknown_truncated() or { false }
		end := c.unknown_terminator() or { panic('no terminator') }
		assert i32(end) == i32(tc[1])
		osc_parse(mut p, '2;title', 7)
		assert body.bytestr() == '7400;hel', 'captured content was not copied'
	}
	// Cancelled sequences are discarded whether or not they contain a
	// recognized command.
	for end in [u8(0x18), 0x1a] {
		for body in ['7400;hello', '2;title'] {
			assert osc_parse(mut p, body, end).command_type() == .invalid
		}
	}
	// A recognized but malformed command must not turn into an extension.
	assert osc_parse(mut p, '22;not-a-shape', 7).command_type() != .unknown

	c := osc_parse(mut p, '2;title', 7)
	assert c.unknown_content() == none
	assert c.unknown_truncated() == none
	assert c.unknown_terminator() == none

	p.set_unknown_max_bytes(4096)!
	body := '7400;' + []u8{len: 3000}.bytestr()
	c2 := osc_parse(mut p, body, 7)
	got := c2.unknown_content() or { panic('allocated capture lost content') }
	assert got == body.bytes()
	assert !(c2.unknown_truncated() or { true })

	p.set_unknown_max_bytes(0)!
	assert osc_parse(mut p, '7400;hello', 7).command_type() == .invalid
}

fn test_osc_parser_config_unknown_max_bytes() {
	mut p := OSCParser.new(unknown_max_bytes: 64)!
	defer { p.free() }
	assert osc_parse(mut p, '7400;hello', 7).command_type() == .unknown
}

fn test_osc_parser_program_status() {
	mut p := OSCParser.new()!
	defer { p.free() }
	// The parser only identifies OSC 7501.
	for body in ['7501;state=working', '7501;?'] {
		assert osc_parse(mut p, body, 0x07).command_type() == .program_status, body
	}
}

fn test_osc_command_window_title() {
	mut p := OSCParser.new()!
	defer { p.free() }

	for title in ['hello world', 'tïtle ✓', '', 'nul\x00byte'] {
		cmd := osc_parse(mut p, '2;' + title, 0x07)
		assert cmd.command_type() == .change_window_title, title
		got := cmd.window_title() or { panic('no title for ${title}') }
		assert got == title
	}

	// Another command has no title, which is GHOSTTY_NO_VALUE rather than a
	// failure of the call itself.
	cmd := osc_parse(mut p, '1;icon', 0x07)
	assert cmd.window_title() == none
	mut s := C.GhosttyString{}
	cmd.data(.change_window_title_str, &s) or {
		assert libghostty.is_result(err, .no_value)
		return
	}
	assert false, 'expected no value'
}

fn test_invalid_or_cancelled_command_has_no_data() {
	// An invalid or cancelled sequence gives an empty command: every getter
	// returns none instead of failing.
	mut p := OSCParser.new()!
	defer { p.free() }
	for payload, terminator in {
		'0;title':              u8(0x18) // cancelled with CAN
		'garbage-no-semicolon': u8(0x07) // not a valid command
	} {
		cmd := osc_parse(mut p, payload, terminator)
		assert cmd.command_type() == .invalid
		assert cmd.window_title() == none
		assert cmd.unknown_content() == none
		assert cmd.unknown_truncated() == none
		assert cmd.unknown_terminator() == none
	}
}
