module libghostty

// Result mirrors `GhosttyResult`, the status code returned by most
// libghostty-vt functions.
pub enum Result as i32 {
	success        = 0
	out_of_memory  = -1
	invalid_value  = -2
	out_of_space   = -3
	no_value       = -4
	io_error       = -5
	limit_exceeded = -6
	rejected       = -7
	unsupported    = -8
}

// GhosttyError is the error returned (via V's `!` result type) whenever a
// libghostty-vt call fails. Its `result` field holds the `Result` code:
//
// ```v
// t.resize(0, 0, 0, 0) or {
//     if err is GhosttyError && err.result == .invalid_value { /* … */ }
// }
// ```
pub struct GhosttyError {
	Error
pub:
	result Result
}

// msg returns a human readable description of the error.
//
// It matches on the raw code rather than the enum so a result code added by
// a newer libghostty (and so missing from `Result`) still gets a message
// instead of falling through an exhaustive enum match.
pub fn (e GhosttyError) msg() string {
	return match i32(e.result) {
		0 { 'ghostty: success' }
		-1 { 'ghostty: out of memory' }
		-2 { 'ghostty: invalid value' }
		-3 { 'ghostty: out of space' }
		-4 { 'ghostty: no value' }
		-5 { 'ghostty: I/O error' }
		-6 { 'ghostty: limit exceeded' }
		-7 { 'ghostty: rejected' }
		-8 { 'ghostty: unsupported' }
		else { 'ghostty: result=${i32(e.result)}' }
	}
}

// code returns the raw `GhosttyResult` value.
pub fn (e GhosttyError) code() int {
	return int(e.result)
}

// is_result reports whether `err` is a GhosttyError carrying `r`.
pub fn is_result(err IError, r Result) bool {
	if err is GhosttyError {
		return err.result == r
	}
	return false
}

// check converts a raw `GhosttyResult` into a V result.
@[inline]
fn check(r i32) ! {
	if r != 0 {
		return GhosttyError{
			result: unsafe { Result(r) }
		}
	}
}

// expect_no_value is the `or` block of a `?T` getter: it returns when `err`
// means the value is absent, so the getter can return `none`, and panics on
// any other error. Absent is `GHOSTTY_NO_VALUE`, or `GHOSTTY_UNSUPPORTED`:
// `init` checks at startup that the library is at least as new as the
// bindings, so that can only be a feature left out of this libghostty build
// (`-Dvt-features`). Other errors only come from a bug (a freed or invalid
// handle, missing input) and must not pass for "no value".
fn expect_no_value(err IError, context string) {
	if is_result(err, .no_value) || is_result(err, .unsupported) {
		return
	}
	panic('libghostty: ${context}: ${err.msg()}')
}

// present maps a C result for a `?T` getter: true on success, false when
// the value is absent (see `expect_no_value`), and a panic otherwise.
fn present(r i32, context string) bool {
	check(r) or {
		expect_no_value(err, context)
		return false
	}
	return true
}

// check_allow is `check` that also accepts `ok`: size queries with a nil
// buffer report `.out_of_space`, and some calls `.no_value`, on success.
fn check_allow(r i32, ok Result) ! {
	if r != i32(ok) {
		check(r)!
	}
}

// multi_args checks the two slices of a `get_multi` call: an error when
// their lengths differ, false when they are empty (nothing to ask C for).
fn multi_args(keys int, values int) !bool {
	if keys != values {
		return error('libghostty: keys and values must have the same length')
	}
	return keys > 0
}
