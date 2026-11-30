module main

import libghostty { Result }

@[heap]
struct CallCount {
mut:
	n int
}

// A real allocation failure must be reported as OUT_OF_MEMORY, not retried
// as if the buffer were too small (only OUT_OF_SPACE reports a needed size).
fn test_encode_with_buf_out_of_memory_is_an_error() {
	mut calls := &CallCount{}
	libghostty.encode_with_buf(16, fn [mut calls] (buf &u8, cap uint, written &uint) i32 {
		calls.n++
		return i32(Result.out_of_memory)
	}) or {
		assert libghostty.is_result(err, .out_of_memory)
		assert calls.n == 1
		return
	}
	assert false, 'expected an error'
}

fn test_encode_with_buf_grows_on_out_of_space() {
	mut calls := &CallCount{}
	out := libghostty.encode_with_buf(4, fn [mut calls] (buf &u8, cap uint, written &uint) i32 {
		calls.n++
		if cap < 10 {
			unsafe {
				*written = 10
			}
			return i32(Result.out_of_space)
		}
		unsafe {
			vmemset(buf, `x`, 10)
			*written = 10
		}
		return 0
	})!
	assert out == 'xxxxxxxxxx'.bytes()
	assert calls.n == 2
}

fn test_gstr_gbytes_empty() {
	s := libghostty.gstr('')
	assert s.len == 0
	b := libghostty.gbytes([]u8{})
	assert b.len == 0
	assert s.to_v() == ''
	assert b.to_bytes().len == 0
}

fn test_present_maps_absent_results_to_false() {
	assert libghostty.present(i32(libghostty.Result.success), 'test')
	assert !libghostty.present(i32(libghostty.Result.no_value), 'test')
	// A feature left out of the library build.
	assert !libghostty.present(i32(libghostty.Result.unsupported), 'test')
}

fn test_expect_no_value_accepts_absent_results() {
	libghostty.expect_no_value(libghostty.GhosttyError{ result: .no_value }, 'test')
	libghostty.expect_no_value(libghostty.GhosttyError{ result: .unsupported }, 'test')
}
