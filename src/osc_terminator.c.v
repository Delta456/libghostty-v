module libghostty

// OSCTerminator is how an OSC sequence was terminated (`GhosttyOscTerminator`).
// Replies should use the same terminator as the request.
//
// These values identify terminators but are not byte values; `OSCParser.end`
// takes the terminating byte instead.
pub enum OSCTerminator as i32 {
	st  = 0 // ESC \ (string terminator)
	bel = 1 // BEL (0x07)
}
