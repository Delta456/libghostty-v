module main

import libghostty

fn test_color_scheme_report_encode() {
	assert libghostty.color_scheme_report_encode(.dark)!.bytestr() == '\x1b[?997;1n'
	assert libghostty.color_scheme_report_encode(.light)!.bytestr() == '\x1b[?997;2n'
}
