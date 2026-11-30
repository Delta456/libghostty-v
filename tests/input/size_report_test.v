module main

import libghostty { SizeReportSize }

fn test_size_report_encode() {
	r := libghostty.size_report_encode(.csi_18_t,
		rows:        24
		columns:     80
		cell_width:  8
		cell_height: 16
	)!
	assert r.bytestr() == '\x1b[8;24;80t'
}

// CSI 19 t reports the text area in characters like CSI 18 t, but with its
// own response prefix.
fn test_size_report_encode_csi_19_t() {
	r := libghostty.size_report_encode(.csi_19_t,
		rows:        24
		columns:     80
		cell_width:  8
		cell_height: 16
	)!
	assert r.bytestr() == '\x1b[9;24;80t'
}

fn test_size_report_encode_pixels() {
	size := SizeReportSize{
		rows:        24
		columns:     80
		cell_width:  8
		cell_height: 16
	}
	assert libghostty.size_report_encode(.csi_16_t, size)!.bytestr() == '\x1b[6;16;8t'
	assert libghostty.size_report_encode(.csi_14_t, size)!.bytestr() == '\x1b[4;384;640t'
	assert libghostty.size_report_encode(.mode_2048, size)!.bytestr() == '\x1b[48;24;80;384;640t'
}
