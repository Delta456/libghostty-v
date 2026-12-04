module main

import libghostty { Formatter, GridRef, Point, Search, SearchData, SearchStatus, Terminal }

// SelectErrors collects the errors a callback saw, through a reference.
struct SelectErrors {
mut:
	msgs []string
}

fn search_point_of(t &Terminal, r GridRef) !Point {
	return t.point_from_grid_ref(r, .active)!
}

fn test_search_lifecycle_and_results() {
	mut t := Terminal.new(cols: 10, rows: 4)!
	defer { t.free() }
	t.vt_write_string('Fizz\r\nBuzz\r\nFIZZ')

	mut s := Search.new(t)!
	defer { s.free() }

	assert s.status()! == .complete, 'idle search should be complete'
	assert s.needle() == none

	s.set_needle_string('fizz')!
	assert s.tick()! == .feed_required
	s.run()!

	assert s.match_count()! == 2
	assert s.selected_index() == none
	matches := s.matches()!
	assert matches.len == 2
	newest := search_point_of(t, matches[0].start)!
	oldest := search_point_of(t, matches[1].start)!
	assert newest.y == 2 && oldest.y == 0, 'expected newest-to-oldest rows 2,0'

	assert s.viewport_matches()!.len == 2

	s.select_next()!
	assert s.selected_index() or { 99 } == 0
	sel := s.selected_match() or { panic('expected a selected match') }
	mut f := Formatter.new(t, selection: sel)!
	defer { f.free() }
	assert f.format_string()! == 'FIZZ'

	mut raw_count := uint(0)
	mut raw_index := uint(0)
	mut raw_status := i32(-1)
	written := s.get_multi([SearchData.total_matches, .selected_index, .status], [
		voidptr(&raw_count),
		voidptr(&raw_index),
		voidptr(&raw_status),
	])!
	assert written == 3
	assert raw_count == 2
	assert raw_index == 0
	assert raw_status == i32(SearchStatus.complete)

	s.select_next()!
	assert s.selected_index() or { 99 } == 1
	s.select_prev()!
	assert s.selected_index() or { 99 } == 0

	assert s.scroll_policy()! == .if_needed
	s.set_scroll_policy(.never)!
	assert s.scroll_policy()! == .never
	s.set_scroll_policy(.if_needed)!
	assert s.scroll_policy()! == .if_needed

	s.set_needle([])!
	assert s.needle() == none
	s.select_next() or {
		assert libghostty.is_result(err, .no_value)
		return
	}
	assert false, 'expected selecting without matches to fail'
}

fn test_search_config() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	defer { t.free() }
	t.vt_write_string('abc abc')
	mut s := Search.new(t, needle: 'abc', scroll_policy: .never)!
	defer { s.free() }
	assert (s.needle() or { []u8{} }).bytestr() == 'abc'
	assert s.scroll_policy()! == .never
	s.run()!
	assert s.match_count()! == 2
}

fn test_search_terminal_may_close_first() {
	mut t := Terminal.new(cols: 10, rows: 4)!
	t.vt_write_string('searchable')
	mut s := Search.new(t)!
	s.set_needle_string('search')!
	s.run()!
	t.free()
	if _ := s.feed() {
		assert false, 'expected feed after terminal close to fail'
	} else {
		assert libghostty.is_result(err, .invalid_value)
	}
	assert (s.needle() or { []u8{} }).bytestr() == 'search', 'needle retained after terminal close'
	s.free()
	s.free()
}

fn test_search_tick_after_terminal_close() {
	mut t := Terminal.new(cols: 10, rows: 3)!
	mut s := Search.new(t)!
	defer { s.free() }
	t.free()
	s.tick() or {
		assert libghostty.is_result(err, .invalid_value)
		return
	}
	assert false, 'expected a closed-terminal error'
}

// test_search_select_no_matches checks that selecting with nothing to select
// is `.no_value`, which is how a find bar knows not to highlight anything.
fn test_search_select_no_matches() {
	mut t := Terminal.new(cols: 20, rows: 3)!
	defer { t.free() }
	mut s := Search.new(t)!
	defer { s.free() }
	mut ok := true
	s.select_next() or {
		assert libghostty.is_result(err, .no_value)
		ok = false
	}
	assert !ok
	ok = true
	s.select_prev() or {
		assert libghostty.is_result(err, .no_value)
		ok = false
	}
	assert !ok
	assert s.matches()!.len == 0
}

fn test_select_from_a_callback_fails() {
	mut log := &SelectErrors{}
	mut t := Terminal.new(cols: 20, rows: 3)!
	defer { t.free() }
	t.vt_write_string('needle\r\n')
	mut s := Search.new(t, needle: 'needle')!
	defer { s.free() }
	t.on_bell(fn [mut s, mut log] (mut _ Terminal) {
		s.select_next() or { log.msgs << err.msg() }
		s.select_prev() or { log.msgs << err.msg() }
	})
	t.vt_write_string('\x07')
	assert log.msgs.len == 2
	assert log.msgs.all(it.contains('called from a callback')), log.msgs.str()
	s.select_next()! // fine once the write returned
}
