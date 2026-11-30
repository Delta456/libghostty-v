module libghostty

// Color scheme reports (`color_scheme.h`). The ColorScheme enum itself
// lives in device.c.v.

fn C.ghostty_color_scheme_report_encode(scheme i32, buf &u8, buf_len uint, out_written &uint) i32

// color_scheme_report_encode encodes a color scheme report
// (`CSI ? 997 ; 1 n` for dark, `CSI ? 997 ; 2 n` for light), the reply to a
// `CSI ? 996 n` query and the unsolicited notification sent while
// `mode_report_color_scheme` is enabled.
pub fn color_scheme_report_encode(scheme ColorScheme) ![]u8 {
	s := i32(scheme)
	return encode_with_buf(32, fn [s] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_color_scheme_report_encode(s, buf, cap, written)
	})
}
