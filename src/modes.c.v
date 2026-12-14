module libghostty

// Terminal modes (`modes.h`).
//
// `ghostty_mode_new`, `ghostty_mode_value` and `ghostty_mode_ansi` are
// static inline in the header, so they are reimplemented in V here.

// ModeReportState is the state reported in a DECRPM reply
// (`GhosttyModeReportState`).
pub enum ModeReportState as i32 {
	// not_recognized means the mode is not recognized.
	not_recognized = 0
	// set means the mode is set (enabled).
	set = 1
	// reset means the mode is reset (disabled).
	reset = 2
	// permanently_set means the mode is permanently set.
	permanently_set = 3
	// permanently_reset means the mode is permanently reset.
	permanently_reset = 4
}

// Mode identifies a terminal mode: the low 15 bits are the mode number and
// bit 15 is set for ANSI modes (`SM`/`RM`) and clear for DEC private modes
// (`DECSET`/`DECRST`). Mirrors `GhosttyMode`.
pub type Mode = u16

// Well-known modes (`GHOSTTY_MODE_*`).

// mode_disable_keyboard is keyboard action mode (disable keyboard).
pub const mode_disable_keyboard = Mode(2 | 0x8000)

// mode_insert is insert mode.
pub const mode_insert = Mode(4 | 0x8000)

// mode_send_receive_mode is send/receive mode.
pub const mode_send_receive_mode = Mode(12 | 0x8000)

// mode_linefeed is linefeed/new line mode.
pub const mode_linefeed = Mode(20 | 0x8000)

// mode_cursor_keys is cursor keys mode.
pub const mode_cursor_keys = Mode(1)

// mode_132_column is 132/80 column mode.
pub const mode_132_column = Mode(3)

// mode_slow_scroll is slow scroll mode.
pub const mode_slow_scroll = Mode(4)

// mode_reverse_colors is reverse video mode.
pub const mode_reverse_colors = Mode(5)

// mode_origin is origin mode.
pub const mode_origin = Mode(6)

// mode_wraparound is auto-wrap mode.
pub const mode_wraparound = Mode(7)

// mode_autorepeat is auto-repeat keys mode.
pub const mode_autorepeat = Mode(8)

// mode_mouse_event_x10 is X10 mouse reporting mode.
pub const mode_mouse_event_x10 = Mode(9)

// mode_cursor_blinking is cursor blink mode.
pub const mode_cursor_blinking = Mode(12)

// mode_cursor_visible is cursor visible mode (DECTCEM).
pub const mode_cursor_visible = Mode(25)

// mode_enable_mode_3 allows 132 column mode.
pub const mode_enable_mode_3 = Mode(40)

// mode_reverse_wrap is reverse wrap mode.
pub const mode_reverse_wrap = Mode(45)

// mode_alt_screen_legacy is alternate screen (legacy, mode 47).
pub const mode_alt_screen_legacy = Mode(47)

// mode_keypad_keys is application keypad mode.
pub const mode_keypad_keys = Mode(66)

// mode_backarrow_key_mode is backarrow key mode (DECBKM).
pub const mode_backarrow_key_mode = Mode(67)

// mode_enable_left_and_right_margin is left/right margin mode.
pub const mode_enable_left_and_right_margin = Mode(69)

// mode_mouse_event_normal is normal mouse tracking mode.
pub const mode_mouse_event_normal = Mode(1000)

// mode_mouse_event_button is button-event mouse tracking mode.
pub const mode_mouse_event_button = Mode(1002)

// mode_mouse_event_any is any-event mouse tracking mode.
pub const mode_mouse_event_any = Mode(1003)

// mode_focus_event enables focus in/out events.
pub const mode_focus_event = Mode(1004)

// mode_mouse_format_utf8 is UTF-8 mouse format mode.
pub const mode_mouse_format_utf8 = Mode(1005)

// mode_mouse_format_sgr is SGR mouse format mode.
pub const mode_mouse_format_sgr = Mode(1006)

// mode_mouse_alternate_scroll is alternate scroll mode.
pub const mode_mouse_alternate_scroll = Mode(1007)

// mode_mouse_format_urxvt is URxvt mouse format mode.
pub const mode_mouse_format_urxvt = Mode(1015)

// mode_mouse_format_sgr_pixels is SGR-Pixels mouse format mode.
pub const mode_mouse_format_sgr_pixels = Mode(1016)

// mode_ignore_keypad_with_numlock ignores keypad with NumLock.
pub const mode_ignore_keypad_with_numlock = Mode(1035)

// mode_alt_esc_prefix makes Alt key send ESC prefix.
pub const mode_alt_esc_prefix = Mode(1036)

// mode_alt_sends_escape makes Alt send escape.
pub const mode_alt_sends_escape = Mode(1039)

// mode_reverse_wrap_extended is extended reverse wrap mode.
pub const mode_reverse_wrap_extended = Mode(1045)

// mode_alt_screen is alternate screen mode (mode 1047).
pub const mode_alt_screen = Mode(1047)

// mode_save_cursor saves cursor position (DECSC, mode 1048).
pub const mode_save_cursor = Mode(1048)

// mode_alt_screen_save_cursor_clear_enter is alt screen + save cursor + clear (mode 1049).
pub const mode_alt_screen_save_cursor_clear_enter = Mode(1049)

// mode_bracketed_paste is bracketed paste mode.
pub const mode_bracketed_paste = Mode(2004)

// mode_synchronized_output is synchronized output mode.
pub const mode_synchronized_output = Mode(2026)

// mode_grapheme_cluster is grapheme cluster mode.
pub const mode_grapheme_cluster = Mode(2027)

// mode_report_color_scheme enables color scheme reporting.
pub const mode_report_color_scheme = Mode(2031)

// mode_report_visibility enables terminal visibility reporting.
pub const mode_report_visibility = Mode(2033)

// mode_in_band_size_reports enables in-band size reports.
pub const mode_in_band_size_reports = Mode(2048)

// mode_kitty_paste_events enables Kitty clipboard protocol paste events.
pub const mode_kitty_paste_events = Mode(5522)

// mode_win32_input is win32-input-mode (mode 9001). A Windows console host
// turns it on to ask for keyboard input as Windows key records instead of
// as plain bytes.
//
// The terminal only records whether this mode is on. It does not change
// how keys are encoded, and `KeyEncoder.set_from_terminal` ignores it. To
// send key records, check this mode with `Terminal.mode` and set the
// encoder's `.win32_input` option yourself.
pub const mode_win32_input = Mode(9001)

// Mode.new builds a Mode from its number and whether it is an ANSI mode.
pub fn Mode.new(value u16, ansi bool) Mode {
	return Mode((value & 0x7FFF) | (u16(ansi) << 15))
}

// value returns the mode number.
pub fn (m Mode) value() u16 {
	return u16(m) & 0x7FFF
}

// ansi reports whether this is an ANSI (rather than DEC private) mode.
pub fn (m Mode) ansi() bool {
	return (u16(m) >> 15) != 0
}
