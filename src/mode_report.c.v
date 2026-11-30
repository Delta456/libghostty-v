module libghostty

fn C.ghostty_mode_report_encode(mode u16, state i32, buf &u8, buf_len uint, out_written &uint) i32

// mode_report_encode encodes a DECRPM response (`CSI ? Pa ; Ps $ y` for DEC
// private modes, `CSI Pa ; Ps $ y` for ANSI modes) for `mode` and `state`.
// No terminal is needed.
//
// ```v
// r := libghostty.mode_report_encode(libghostty.mode_cursor_visible, .set)!
// assert r.bytestr() == '\x1b[?25;1$y'
// ```
pub fn mode_report_encode(mode Mode, state ModeReportState) ![]u8 {
	m := u16(mode)
	st := i32(state)
	return encode_with_buf(32, fn [m, st] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_mode_report_encode(m, st, buf, cap, written)
	})
}
