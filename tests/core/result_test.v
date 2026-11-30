module main

import libghostty { Result }

fn test_known_result_messages() {
	libghostty.check(i32(Result.invalid_value)) or {
		assert err.msg() == 'ghostty: invalid value'
		assert err.code() == -2
		assert libghostty.is_result(err, .invalid_value)
		assert !libghostty.is_result(err, .no_value)
		return
	}
	assert false, 'expected an error'
}

fn test_success_is_not_an_error() {
	libghostty.check(0) or { assert false, 'success must not be an error' }
}

// A result code unknown to this version of the bindings (e.g. one added by a
// newer libghostty) must still produce a usable error, not crash.
fn test_unknown_result_code() {
	libghostty.check(-42) or {
		assert err.msg() == 'ghostty: result=-42'
		assert err.code() == -42
		return
	}
	assert false, 'expected an error'
}

fn test_is_result_with_other_errors() {
	assert !libghostty.is_result(error('plain'), .invalid_value)
}
