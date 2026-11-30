module main

import libghostty { FocusEvent }

fn test_focus_encode_gained() {
	// Focus gained: CSI I
	assert libghostty.focus_encode(.gained)!.bytestr() == '\x1b[I'
}

fn test_focus_encode_lost() {
	// Focus lost: CSI O
	assert libghostty.focus_encode(.lost)!.bytestr() == '\x1b[O'
}

fn test_focus_event_string() {
	assert FocusEvent.gained.str() == 'gained'
	assert libghostty.parse_focus_event('lost')! == .lost
	if _ := libghostty.parse_focus_event('blurred') {
		assert false
	}
}
