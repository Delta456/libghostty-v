module libghostty

// Focus encoding (`focus.h`): encode focus in/out events into terminal
// escape sequences (CSI I / CSI O) for focus reporting mode (mode 1004).

fn C.ghostty_focus_encode(event i32, buf &u8, buf_len uint, out_written &uint) i32

// FocusEvent is a focus gained or lost event for focus reporting mode
// (`GhosttyFocusEvent`). `str()` gives `gained` / `lost`;
// `parse_focus_event` is the inverse.
pub enum FocusEvent as i32 {
	// gained indicates the terminal window gained focus.
	gained = 0
	// lost indicates the terminal window lost focus.
	lost = 1
}

// parse_focus_event returns the FocusEvent for `gained` or `lost`.
pub fn parse_focus_event(s string) !FocusEvent {
	return FocusEvent.from_string(s) or {
		return error('libghostty: unknown focus event "${s}"')
	}
}

// focus_encode encodes a focus event into a terminal escape sequence.
// Only send it when the program has enabled `mode_focus_event`.
pub fn focus_encode(event FocusEvent) ![]u8 {
	ev := i32(event)
	return encode_with_buf(16, fn [ev] (buf &u8, cap uint, written &uint) i32 {
		return C.ghostty_focus_encode(ev, buf, cap, written)
	})
}
