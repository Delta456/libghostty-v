module libghostty

// Terminal search (`search.h`).
//
// ```v
// mut s := Search.new(t)!
// defer { s.free() }
// s.set_needle_string('fizz')!
// s.run()!
// println(s.match_count()!)
// for m in s.matches()! { /* … */ }
// ```

fn C.ghostty_search_new(allocator &C.GhosttyAllocator, out_search &&C.GhosttySearchImpl, terminal &C.GhosttyTerminalImpl) i32
fn C.ghostty_search_free(search &C.GhosttySearchImpl)
fn C.ghostty_search_tick(search &C.GhosttySearchImpl, out_status &i32) i32
fn C.ghostty_search_feed(search &C.GhosttySearchImpl) i32
fn C.ghostty_search_run(search &C.GhosttySearchImpl) i32
fn C.ghostty_search_select_next(search &C.GhosttySearchImpl) i32
fn C.ghostty_search_select_prev(search &C.GhosttySearchImpl) i32
fn C.ghostty_search_set(search &C.GhosttySearchImpl, option i32, value voidptr) i32
fn C.ghostty_search_get(search &C.GhosttySearchImpl, data i32, value voidptr) i32
fn C.ghostty_search_get_multi(search &C.GhosttySearchImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32

// SearchStatus describes whether a search can make progress without
// reading from its terminal (`GhosttySearchStatus`).
pub enum SearchStatus as i32 {
	// running means `tick` can make progress using data the search has
	// already copied from the terminal.
	running = 0
	// feed_required means `feed` must copy more terminal data before `tick`
	// can continue.
	feed_required = 1
	// complete means the search is caught up as of the most recent `feed`.
	// An idle search is also complete. Call `feed` again after the terminal
	// changes.
	complete = 2
}

// SearchScrollPolicy controls whether selecting a match moves the terminal
// viewport (`GhosttySearchScroll`).
pub enum SearchScrollPolicy as i32 {
	// if_needed moves the viewport only when the selected match is not
	// visible. This is the default.
	if_needed = 0
	// never leaves the viewport unchanged when a match is selected.
	never = 1
}

// SearchData identifies a low-level field readable with `Search.get_multi`
// (`GhosttySearchData`). Most callers should use the typed getters.
pub enum SearchData as i32 {
	invalid = 0
	// status is the current status (i32 SearchStatus).
	status = 1
	// needle is the current needle (C.GhosttyString); `.no_value` when idle.
	needle = 2
	// total_matches is the number of matches found so far on the active
	// screen, including scrollback (uint).
	total_matches = 3
	// selected_index is the selected match index (uint); `.no_value` when
	// nothing is selected.
	selected_index = 4
	// selected_match is the selected match (C.GhosttySelection); `.no_value`
	// when nothing is selected.
	selected_match = 5
	// matches are all matches on the active screen, newest to oldest
	// (C.GhosttySelectionBuffer).
	matches = 6
	// viewport_matches are the matches near the viewport
	// (C.GhosttySelectionBuffer).
	viewport_matches = 7
	// select_scroll is the current scroll policy (i32 SearchScrollPolicy).
	select_scroll = 8
}

// SearchConfig configures `Search.new`.
@[params]
pub struct SearchConfig {
pub:
	// needle, if non-empty, is set immediately (see `set_needle`).
	needle string
	// scroll_policy, if set, is applied with `set_scroll_policy`.
	scroll_policy ?SearchScrollPolicy
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// Search finds a byte sequence in a terminal's active screen and scrollback
// (`GhosttySearch`). It keeps results for both the primary and alternate
// screens; `feed` updates them as the terminal changes. Work can be split
// across calls so large scrollback does not block the caller.
//
// A Search uses, but does not own, its terminal; the two may be freed in
// either order. It is not thread-safe. `tick`, `get_multi`, the data
// getters and `set_scroll_policy` do not access the terminal and may run
// while another thread uses it (as long as no other thread uses the same
// Search). Every other operation must be serialized with all other
// operations on the terminal. Before passing a returned `Selection` to a
// `Terminal` method, make sure the terminal has not changed since.
@[heap; noinit]
pub struct Search {
mut:
	ptr &C.GhosttySearchImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
	// term is the terminal the search was created for: selecting a match
	// changes it, which must not happen from one of its callbacks.
	term &Terminal = unsafe { nil }
}

// Search.new creates a search bound to `t`. It is idle until a needle is
// set. Call `free()` when done. Must not run concurrently with other use of
// the terminal.
pub fn Search.new(t &Terminal, cfg SearchConfig) !&Search {
	mut s := &Search{
		allocator: cfg.allocator
		term:      t
	}
	check(C.ghostty_search_new(cfg.allocator, &s.ptr, t.ptr))!
	s.apply_config(cfg) or {
		s.free()
		return err
	}
	return s
}

// free releases the search (and state tracked by the terminal, if it is
// still alive). Calling free again is a safe no-op.
pub fn (mut s Search) free() {
	if !isnil(s.ptr) {
		C.ghostty_search_free(s.ptr)
		s.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttySearch` handle.
pub fn (s &Search) raw() &C.GhosttySearchImpl {
	return s.ptr
}

// tick performs a bounded amount of search work using only data already
// copied into the search, and returns the new status. Fails with
// `.invalid_value` if the terminal has been freed.
pub fn (mut s Search) tick() !SearchStatus {
	mut v := i32(0)
	check(C.ghostty_search_tick(s.ptr, &v))!
	return unsafe { SearchStatus(v) }
}

// feed copies recent terminal state into the search: it updates matches in
// the active screen and viewport, then copies another portion of
// scrollback when needed. Each call does a bounded amount of work.
pub fn (mut s Search) feed() ! {
	check(C.ghostty_search_feed(s.ptr))!
}

// run blocks until the search has processed the terminal's current
// contents. Convenient for one-shot searches; interactive applications
// should use `feed` and `tick`.
pub fn (mut s Search) run() ! {
	check(C.ghostty_search_run(s.ptr))!
}

// select_next updates the search from the terminal, then selects the next
// match toward older content, wrapping from the oldest back to the newest.
// Fails with `.no_value` when there are no matches, and with an error when
// called from a callback of the terminal or a writer reading it.
pub fn (mut s Search) select_next() ! {
	s.check_idle(@METHOD)!
	check(C.ghostty_search_select_next(s.ptr))!
}

// select_prev updates the search from the terminal, then selects the
// previous match toward newer content, wrapping from the newest back to
// the oldest. Fails with `.no_value` when there are no matches, and with an
// error when called from a callback of the terminal or a writer reading it.
pub fn (mut s Search) select_prev() ! {
	s.check_idle(@METHOD)!
	check(C.ghostty_search_select_prev(s.ptr))!
}

// set_needle sets the byte sequence to find. Matching is byte-for-byte
// except that ASCII letters compare case-insensitively. The needle is
// copied. An empty needle clears the search and its results; changing a
// non-empty needle restarts the search; setting an equivalent needle again
// keeps the current results.
pub fn (mut s Search) set_needle(needle []u8) ! {
	if needle.len == 0 {
		check(C.ghostty_search_set(s.ptr, i32(SearchOption.needle), unsafe { nil }))!
		return
	}
	v := gbytes(needle)
	check(C.ghostty_search_set(s.ptr, i32(SearchOption.needle), &v))!
}

// set_needle_string is `set_needle` for a string.
pub fn (mut s Search) set_needle_string(needle string) ! {
	s.set_needle(needle.bytes())!
}

// set_scroll_policy sets how selecting a match affects the viewport. It
// only changes search state and never reads the terminal.
pub fn (mut s Search) set_scroll_policy(policy SearchScrollPolicy) ! {
	v := i32(policy)
	check(C.ghostty_search_set(s.ptr, i32(SearchOption.select_scroll), &v))!
}

// get reads one raw data field into `value`, which must point to the type
// documented for `data`. Prefer the typed getters.
pub fn (s &Search) get(data SearchData, value voidptr) ! {
	check(C.ghostty_search_get(s.ptr, i32(data), value))!
}

// get_multi reads several raw data fields in one C call. Each element of
// `values` must point to storage of the C type documented for its key
// (status and scroll policy need `i32` storage, counts `uint`). Returns the
// number of fields written (`keys.len` on success).
pub fn (s &Search) get_multi(keys []SearchData, values []voidptr) !int {
	if !multi_args(keys.len, values.len)! {
		return 0
	}
	mut written := uint(0)
	check(C.ghostty_search_get_multi(s.ptr, uint(keys.len), &i32(keys.data), &voidptr(values.data),
		&written))!
	return int(written)
}

// status reports whether the search can make progress without another
// `feed`. A complete search may become stale after the terminal changes.
pub fn (s &Search) status() !SearchStatus {
	mut v := i32(0)
	s.get(.status, &v)!
	return unsafe { SearchStatus(v) }
}

// needle returns a copy of the current needle, or `none` when idle.
pub fn (s &Search) needle() ?[]u8 {
	mut v := C.GhosttyString{}
	s.get(.needle, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v.to_bytes()
}

// match_count returns the number of matches found so far on the active
// screen, including scrollback. It can grow until `status` is `.complete`.
pub fn (s &Search) match_count() !uint {
	mut v := uint(0)
	s.get(.total_matches, &v)!
	return v
}

// selected_index returns the selected match's index into `matches()`
// (0 is the newest match), or `none` when nothing is selected.
pub fn (s &Search) selected_index() ?uint {
	mut v := uint(0)
	s.get(.selected_index, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v
}

// selected_match returns the selected match, or `none` when nothing is
// selected. The next terminal mutation may invalidate it.
pub fn (s &Search) selected_match() ?Selection {
	mut v := C.GhosttySelection{}
	s.get(.selected_match, &v) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return v.to_v()
}

// matches returns the matches found so far on the active screen, including
// scrollback, from newest to oldest. The next terminal mutation may
// invalidate them.
pub fn (s &Search) matches() ![]Selection {
	return s.selections(.matches)
}

// viewport_matches returns matches near the viewport as of the most recent
// `feed`, for drawing highlights. It may include nearby off-screen matches
// that share a page with the viewport; convert endpoints to viewport
// coordinates and drop those outside the visible rows.
pub fn (s &Search) viewport_matches() ![]Selection {
	return s.selections(.viewport_matches)
}

// scroll_policy returns the policy used when a match is selected.
pub fn (s &Search) scroll_policy() !SearchScrollPolicy {
	mut v := i32(0)
	s.get(.select_scroll, &v)!
	return unsafe { SearchScrollPolicy(v) }
}

// selections reads either match list, querying the required capacity first.
fn (s &Search) selections(data SearchData) ![]Selection {
	mut buf := C.GhosttySelectionBuffer{
		ptr: unsafe { nil }
	}
	for _ in 0 .. 4 {
		r := C.ghostty_search_get(s.ptr, i32(data), &buf)
		if r == i32(Result.success) {
			return selections_from_buffer(buf)
		}
		if r != i32(Result.out_of_space) {
			check(r)!
		}
		need := int(buf.len)
		// GC-managed scratch storage; selections_from_buffer copies out.
		store := unsafe { vcalloc(need * int(sizeof(C.GhosttySelection))) }
		buf = C.GhosttySelectionBuffer{
			ptr: unsafe { &C.GhosttySelection(store) }
			cap: uint(need)
			len: 0
		}
	}
	return GhosttyError{
		result: .out_of_space
	}
}

// check_idle fails while a callback of the search's terminal is running:
// selecting a match changes the terminal's selection and viewport.
fn (s &Search) check_idle(call string) ! {
	if !isnil(s.term) {
		s.term.check_idle(call)!
	}
}

fn (mut s Search) apply_config(cfg SearchConfig) ! {
	if cfg.needle.len > 0 {
		s.set_needle_string(cfg.needle)!
	}
	if p := cfg.scroll_policy {
		s.set_scroll_policy(p)!
	}
}

enum SearchOption as i32 {
	invalid       = 0
	needle        = 1
	select_scroll = 4
}
