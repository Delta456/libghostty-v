module libghostty

// OSC parser (`osc.h`).
//
// An OSCParser incrementally parses the bytes between `ESC ]` and the
// terminator of an Operating System Command sequence:
//
// ```v
// mut p := OSCParser.new()!
// defer { p.free() }
// p.feed_string('0;hello')
// cmd := p.end(0x07)
// if cmd.command_type() == .change_window_title {
//     println(cmd.window_title() or { '' })
// }
// ```

fn C.ghostty_osc_new(allocator &C.GhosttyAllocator, parser &&C.GhosttyOscParserImpl) i32

fn C.ghostty_osc_free(parser &C.GhosttyOscParserImpl)

fn C.ghostty_osc_reset(parser &C.GhosttyOscParserImpl)

fn C.ghostty_osc_set(parser &C.GhosttyOscParserImpl, option i32, value voidptr) i32

fn C.ghostty_osc_next(parser &C.GhosttyOscParserImpl, b u8)

fn C.ghostty_osc_end(parser &C.GhosttyOscParserImpl, terminator u8) &C.GhosttyOscCommandImpl

fn C.ghostty_osc_command_type(command &C.GhosttyOscCommandImpl) i32

fn C.ghostty_osc_command_data(command &C.GhosttyOscCommandImpl, data i32, out voidptr) i32

// OSCCommandType identifies a parsed Operating System Command
// (`GhosttyOscCommandType`).
pub enum OSCCommandType as i32 {
	// invalid identifies an invalid, unsupported, or cancelled command.
	invalid = 0
	// change_window_title changes the window title.
	change_window_title = 1
	// change_window_icon changes the window icon.
	change_window_icon = 2
	// semantic_prompt carries semantic prompt metadata.
	semantic_prompt = 3
	// clipboard_contents accesses clipboard contents.
	clipboard_contents = 4
	// report_pwd reports the present working directory.
	report_pwd = 5
	// mouse_shape changes the pointer shape.
	mouse_shape = 6
	// color_operation performs a color query or update.
	color_operation = 7
	// kitty_color_protocol uses Kitty's color protocol.
	kitty_color_protocol = 8
	// show_desktop_notification requests a desktop notification.
	show_desktop_notification = 9
	// hyperlink_start begins an OSC 8 hyperlink.
	hyperlink_start = 10
	// hyperlink_end ends an OSC 8 hyperlink.
	hyperlink_end = 11
	// conemu_sleep is a ConEmu sleep command.
	conemu_sleep = 12
	// conemu_show_message_box is a ConEmu message-box command.
	conemu_show_message_box = 13
	// conemu_change_tab_title is a ConEmu tab-title command.
	conemu_change_tab_title = 14
	// conemu_progress_report is a ConEmu progress command.
	conemu_progress_report = 15
	// conemu_wait_input is a ConEmu wait-input command.
	conemu_wait_input = 16
	// conemu_guimacro is a ConEmu GUI macro command.
	conemu_guimacro = 17
	// conemu_run_process is a ConEmu process command.
	conemu_run_process = 18
	// conemu_output_environment_variable is a ConEmu environment variable command.
	conemu_output_environment_variable = 19
	// conemu_xterm_emulation is a ConEmu xterm-emulation command.
	conemu_xterm_emulation = 20
	// conemu_comment is a ConEmu comment command.
	conemu_comment = 21
	// kitty_text_sizing uses Kitty's text-sizing protocol.
	kitty_text_sizing = 22
	// kitty_clipboard_protocol uses Kitty's clipboard protocol.
	kitty_clipboard_protocol = 23
	// kitty_dnd_protocol uses Kitty's drag-and-drop protocol.
	kitty_dnd_protocol = 24
	// hierarchical_context is an OSC 3008 hierarchical context command.
	// Programs use it to tell the terminal when they enter or leave a
	// context, such as a shell session or a command, and to attach details
	// about that context. Contexts can nest inside each other. See
	// https://uapi-group.org/specifications/specs/osc_context/.
	hierarchical_context = 25
	// kitty_desktop_notification uses Kitty's desktop notification protocol.
	kitty_desktop_notification = 26
	// unknown identifies an OSC command whose number the parser does not
	// recognize. Enable capture with `OSCParser.set_unknown_max_bytes`.
	unknown = 27
	// program_status identifies an OSC 7501 program status report, or a
	// program asking whether the terminal supports those reports. The parser
	// doesn't decode the report itself; a terminal with a program-status
	// callback does.
	program_status = 28
}

// osc_command_context_signal is the old name for
// `OSCCommandType.hierarchical_context`. Deprecated: use that instead.
pub const osc_command_context_signal = OSCCommandType.hierarchical_context

// OSCCommandData identifies typed data extractable from an OSC command with
// `OSCCommand.data` (`GhosttyOscCommandData`).
pub enum OSCCommandData as i32 {
	// invalid is an invalid data query.
	invalid = 0
	// change_window_title_str extracts a window title as a `C.GhosttyString`.
	// The bytes are not NUL-terminated and belong to the parser, so they
	// remain valid only until the next operation on it. Use
	// `OSCCommand.window_title` for a copy.
	change_window_title_str = 1
	// unknown_content extracts an unknown command's body as a
	// `C.GhosttyString`. The bytes belong to the parser. Use
	// `OSCCommand.unknown_content` for a copy.
	unknown_content = 2
	// unknown_truncated extracts whether an unknown command's content was
	// shortened by the capture limit or an allocation failure (`bool`).
	unknown_truncated = 3
	// unknown_terminator extracts how an unknown command ended
	// (`OSCTerminator`, as `i32`).
	unknown_terminator = 4
}

// OSCParserConfig configures `OSCParser.new`.
@[params]
pub struct OSCParserConfig {
pub:
	// unknown_max_bytes, if set, is applied with `set_unknown_max_bytes`.
	unknown_max_bytes ?uint
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// OSCParser incrementally parses the bytes inside an OSC sequence
// (`GhosttyOscParser`). Call `free()` when done.
@[heap; noinit]
pub struct OSCParser {
mut:
	ptr &C.GhosttyOscParserImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// OSCParser.new creates a reusable OSC parser.
pub fn OSCParser.new(cfg OSCParserConfig) !&OSCParser {
	mut p := &OSCParser{
		allocator: cfg.allocator
	}
	check(C.ghostty_osc_new(cfg.allocator, &p.ptr))!
	if n := cfg.unknown_max_bytes {
		p.set_unknown_max_bytes(n) or {
			p.free()
			return err
		}
	}
	return p
}

// free releases the parser. Commands borrowed from it become invalid.
// Calling free again is a safe no-op.
pub fn (mut p OSCParser) free() {
	if !isnil(p.ptr) {
		C.ghostty_osc_free(p.ptr)
		p.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyOscParser` handle.
pub fn (p &OSCParser) raw() &C.GhosttyOscParserImpl {
	return p.ptr
}

// reset clears the current sequence without changing parser options.
// Call reset before parsing another sequence. Commands returned by earlier
// calls to `end` are no longer valid.
pub fn (mut p OSCParser) reset() {
	C.ghostty_osc_reset(p.ptr)
}

// next feeds one byte from the OSC sequence body into the parser.
pub fn (mut p OSCParser) next(b u8) {
	C.ghostty_osc_next(p.ptr, b)
}

// feed feeds every byte of `data` into the parser (a loop over `next`).
pub fn (mut p OSCParser) feed(data []u8) {
	for b in data {
		C.ghostty_osc_next(p.ptr, b)
	}
}

// feed_string is `feed` for a string.
pub fn (mut p OSCParser) feed_string(s string) {
	for i in 0 .. s.len {
		C.ghostty_osc_next(p.ptr, s[i])
	}
}

// end finishes parsing the current sequence and returns its command.
// `terminator` is the byte that ended the sequence: usually BEL (0x07), or
// the backslash (0x5c) that ends an `ESC \` string terminator. Commands that
// send a reply, such as color queries, end the reply the same way the
// request ended.
//
// A program can also cancel a sequence partway through by sending CAN (0x18)
// or SUB (0x1a). Pass that byte as the terminator; the sequence is then
// discarded, even if the bytes before the cancel form a complete command.
// This matches the behavior of xterm.
//
// If the sequence is invalid or was cancelled, the returned command has type
// `.invalid`. The command is valid until the next call to a method on `p`.
// Call `reset` before parsing the next sequence.
pub fn (mut p OSCParser) end(terminator u8) OSCCommand {
	return OSCCommand{
		ptr: C.ghostty_osc_end(p.ptr, terminator)
	}
}

// set_unknown_max_bytes sets the maximum number of bytes retained for each
// OSC sequence whose command number the parser does not recognize. Zero, the
// default, disables capture. A positive limit enables `.unknown` commands.
//
// Longer sequences are still reported, but contain only the first `limit`
// bytes; `OSCCommand.unknown_truncated` reports whether content was lost.
// Recognized commands are never reported as unknown, even when their
// contents are invalid.
//
// The limit remains set across calls to `reset`. Set it before feeding a
// sequence, since a sequence already in progress may keep the previous
// limit. Limits up to 2048 bytes use the parser's existing buffer; larger
// limits may allocate memory for each unknown sequence.
pub fn (mut p OSCParser) set_unknown_max_bytes(limit uint) ! {
	v := limit
	check(C.ghostty_osc_set(p.ptr, i32(OSCOption.unknown_max_bytes), &v))!
}

// OSCCommand is a borrowed command produced by `OSCParser.end`. It remains
// valid until the next parser operation other than command introspection.
pub struct OSCCommand {
	ptr &C.GhosttyOscCommandImpl = unsafe { nil }
}

// raw returns the underlying borrowed `GhosttyOscCommand` handle (may be nil
// for invalid commands).
pub fn (c OSCCommand) raw() &C.GhosttyOscCommandImpl {
	return c.ptr
}

// command_type returns the parsed command type.
pub fn (c OSCCommand) command_type() OSCCommandType {
	return unsafe { OSCCommandType(C.ghostty_osc_command_type(c.ptr)) }
}

// data extracts a low-level typed value into `out`, which must point to the
// output type documented for `data` in osc.h. Only success writes to `out`.
// A GhosttyError with `.no_value` means the command has no data of this
// kind, for example asking a window title command for unknown content.
pub fn (c OSCCommand) data(data OSCCommandData, out voidptr) ! {
	check(C.ghostty_osc_command_data(c.ptr, i32(data), out))!
}

// window_title returns a copy of the title carried by a change-window-title
// command, or `none` for any other command.
pub fn (c OSCCommand) window_title() ?string {
	if isnil(c.ptr) {
		return none // an invalid or cancelled sequence has no data
	}
	mut v := C.GhosttyString{}
	c.data(.change_window_title_str, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v.to_v()
}

// unknown_content returns a copy of an unknown command's body, including its
// command number and excluding the sequence delimiters. For example, the OSC
// sequence "\x1b]7400;hello\a" has the body "7400;hello". Returns `none` if
// the command is not `.unknown`.
pub fn (c OSCCommand) unknown_content() ?[]u8 {
	if isnil(c.ptr) {
		return none // an invalid or cancelled sequence has no data
	}
	mut v := C.GhosttyString{}
	c.data(.unknown_content, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v.to_bytes()
}

// unknown_truncated reports whether an unknown command's content was
// shortened by the capture limit or a memory allocation failure. Returns
// `none` if the command is not `.unknown`.
pub fn (c OSCCommand) unknown_truncated() ?bool {
	if isnil(c.ptr) {
		return none // an invalid or cancelled sequence has no data
	}
	mut v := false
	c.data(.unknown_truncated, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v
}

// unknown_terminator returns how an unknown command ended. Use the same
// terminator when replying to the command. Returns `none` if the command is
// not `.unknown`.
pub fn (c OSCCommand) unknown_terminator() ?OSCTerminator {
	if isnil(c.ptr) {
		return none // an invalid or cancelled sequence has no data
	}
	mut v := i32(0)
	c.data(.unknown_terminator, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return unsafe { OSCTerminator(v) }
}

enum OSCOption as i32 {
	invalid           = 0
	unknown_max_bytes = 1
}
