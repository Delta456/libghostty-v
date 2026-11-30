module libghostty

// Size reports (`size_report.h`): encode replies to in-band (mode 2048)
// and XTWINOPS (CSI 14/16/18/19 t) size queries.

@[typedef]
struct C.GhosttySizeReportSize {
pub mut:
	rows        u16
	columns     u16
	cell_width  u32
	cell_height u32
}

fn C.ghostty_size_report_encode(style i32, size &C.GhosttySizeReportSize, buf &u8, buf_len uint, out_written &uint) i32

// SizeReportStyle selects the output format of a size report
// (`GhosttySizeReportStyle`).
pub enum SizeReportStyle as i32 {
	// mode_2048 is the in-band size report (mode 2048).
	mode_2048 = 0
	// csi_14_t is the XTWINOPS text area size in pixels.
	csi_14_t = 1
	// csi_16_t is the XTWINOPS cell size in pixels.
	csi_16_t = 2
	// csi_18_t is the XTWINOPS text area size in characters.
	csi_18_t = 3
	// csi_19_t is the XTWINOPS screen size in characters, sent as
	// `ESC [ 9 ; rows ; cols t`. The terminal can't know the size of the
	// physical screen, so it reports the same size as `.csi_18_t`.
	csi_19_t = 4
}

// SizeReportSize is the terminal geometry used to answer size queries.
pub struct SizeReportSize {
pub mut:
	rows        u16 // terminal row count in cells
	columns     u16 // terminal column count in cells
	cell_width  u32 // width of one cell in pixels
	cell_height u32 // height of one cell in pixels
}

// to_c converts the value to its C representation (`C.GhosttySizeReportSize` layout)
// for passing to libghostty.
fn (s SizeReportSize) to_c() C.GhosttySizeReportSize {
	return C.GhosttySizeReportSize{
		rows:        s.rows
		columns:     s.columns
		cell_width:  s.cell_width
		cell_height: s.cell_height
	}
}

// size_report_encode encodes a terminal size report in the requested style.
//
// ```v
// r := libghostty.size_report_encode(.csi_18_t, rows: 24, columns: 80)!
// assert r.bytestr() == '\x1b[8;24;80t'
// ```
pub fn size_report_encode(style SizeReportStyle, size SizeReportSize) ![]u8 {
	st := i32(style)
	cs := size.to_c()
	return encode_with_buf(64, fn [st, cs] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_size_report_encode(st, &cs, buf, cap, written)
	})
}
