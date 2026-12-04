module libghostty

// Selections (`selection.h`).
//
// A `Selection` is an untracked snapshot of two grid references. The
// `Terminal.select_*` methods derive selections (word, line, all, command
// output) without installing them as the terminal's active selection, and
// the `Terminal.selection_*` methods compare, order, and adjust them.
//
// A `SelectionGesture` turns pointer events (press, drag, release, …) into
// selection snapshots, implementing click counting, word/line selection on
// double/triple click, and drag autoscroll.

// C.GhosttySelection is the C form of a `Selection`.
@[typedef]
pub struct C.GhosttySelection {
pub mut:
	start     C.GhosttyGridRef
	end       C.GhosttyGridRef
	rectangle bool
}

struct C.GhosttySelectionGestureImpl {}

struct C.GhosttySelectionGestureEventImpl {}

// GhosttySelectionBuffer is a caller-owned output buffer of selections.
@[typedef]
struct C.GhosttySelectionBuffer {
pub mut:
	ptr &C.GhosttySelection
	cap uint
	len uint
}

@[typedef]
struct C.GhosttyTerminalSelectWordOptions {
pub mut:
	size                    uint
	ref                     C.GhosttyGridRef
	boundary_codepoints     &u32
	boundary_codepoints_len uint
}

@[typedef]
struct C.GhosttyTerminalSelectWordBetweenOptions {
pub mut:
	size                    uint
	start                   C.GhosttyGridRef
	end                     C.GhosttyGridRef
	boundary_codepoints     &u32
	boundary_codepoints_len uint
}

@[typedef]
struct C.GhosttyTerminalSelectLineOptions {
pub mut:
	size                     uint
	ref                      C.GhosttyGridRef
	whitespace               &u32
	whitespace_len           uint
	semantic_prompt_boundary bool
}

@[typedef]
struct C.GhosttySelectionGestureBehaviors {
pub mut:
	single_click i32
	double_click i32
	triple_click i32
}

@[typedef]
struct C.GhosttySelectionGestureGeometry {
pub mut:
	columns       u32
	cell_width    u32
	padding_left  u32
	screen_height u32
}

fn C.ghostty_selection_gesture_event_new(allocator &C.GhosttyAllocator, out_event &&C.GhosttySelectionGestureEventImpl, event_type i32) i32

fn C.ghostty_selection_gesture_event_free(event &C.GhosttySelectionGestureEventImpl)

fn C.ghostty_selection_gesture_event_set(event &C.GhosttySelectionGestureEventImpl, option i32, value voidptr) i32

fn C.ghostty_selection_gesture_event(gesture &C.GhosttySelectionGestureImpl, terminal &C.GhosttyTerminalImpl, event &C.GhosttySelectionGestureEventImpl, out_selection &C.GhosttySelection) i32

fn C.ghostty_selection_gesture_new(allocator &C.GhosttyAllocator, out_gesture &&C.GhosttySelectionGestureImpl) i32

fn C.ghostty_selection_gesture_free(gesture &C.GhosttySelectionGestureImpl, terminal &C.GhosttyTerminalImpl)

fn C.ghostty_selection_gesture_reset(gesture &C.GhosttySelectionGestureImpl, terminal &C.GhosttyTerminalImpl)

fn C.ghostty_selection_gesture_get(gesture &C.GhosttySelectionGestureImpl, terminal &C.GhosttyTerminalImpl, data i32, value voidptr) i32

fn C.ghostty_selection_gesture_get_multi(gesture &C.GhosttySelectionGestureImpl, terminal &C.GhosttyTerminalImpl, count uint, keys &i32, values &voidptr, out_written &uint) i32

fn C.ghostty_terminal_select_word(terminal &C.GhosttyTerminalImpl, options &C.GhosttyTerminalSelectWordOptions, out_selection &C.GhosttySelection) i32

fn C.ghostty_terminal_select_word_between(terminal &C.GhosttyTerminalImpl, options &C.GhosttyTerminalSelectWordBetweenOptions, out_selection &C.GhosttySelection) i32

fn C.ghostty_terminal_select_line(terminal &C.GhosttyTerminalImpl, options &C.GhosttyTerminalSelectLineOptions, out_selection &C.GhosttySelection) i32

fn C.ghostty_terminal_select_all(terminal &C.GhosttyTerminalImpl, out_selection &C.GhosttySelection) i32

fn C.ghostty_terminal_select_output(terminal &C.GhosttyTerminalImpl, ref &C.GhosttyGridRef, out_selection &C.GhosttySelection) i32

fn C.ghostty_terminal_selection_adjust(terminal &C.GhosttyTerminalImpl, selection &C.GhosttySelection, adjustment i32) i32

fn C.ghostty_terminal_selection_order(terminal &C.GhosttyTerminalImpl, selection &C.GhosttySelection, out_order &i32) i32

fn C.ghostty_terminal_selection_ordered(terminal &C.GhosttyTerminalImpl, selection &C.GhosttySelection, desired i32, out_selection &C.GhosttySelection) i32

fn C.ghostty_terminal_selection_contains(terminal &C.GhosttyTerminalImpl, selection &C.GhosttySelection, point C.GhosttyPoint, out_contains &bool) i32

fn C.ghostty_terminal_selection_equal(terminal &C.GhosttyTerminalImpl, a &C.GhosttySelection, b &C.GhosttySelection, out_equal &bool) i32

// SelectionOrder describes the ordering of selection endpoints in terminal
// coordinates (`GhosttySelectionOrder`).
pub enum SelectionOrder as i32 {
	// forward means start is before end in top-left to bottom-right order.
	forward = 0
	// reverse means end is before start in top-left to bottom-right order.
	reverse = 1
	// mirrored_forward is a rectangular selection from top-right to bottom-left.
	mirrored_forward = 2
	// mirrored_reverse is a rectangular selection from bottom-left to top-right.
	mirrored_reverse = 3
}

// SelectionAdjust is an operation that moves a selection's logical end
// endpoint (`GhosttySelectionAdjust`).
pub enum SelectionAdjust as i32 {
	// left moves left to the previous non-empty cell, wrapping upward.
	left = 0
	// right moves right to the next non-empty cell, wrapping downward.
	right = 1
	// up moves up one row at the current column, or to the beginning of the
	// line if already at the top.
	up = 2
	// down moves down to the next non-blank row at the current column, or to
	// the end of the line if none exists.
	down = 3
	// home moves to the top-left cell of the screen.
	home = 4
	// end moves to the right edge of the last non-blank row on the screen.
	end = 5
	// page_up moves up by one terminal page height, or to home if that would
	// move past the top.
	page_up = 6
	// page_down moves down by one terminal page height, or to end if that
	// would move past the bottom.
	page_down = 7
	// beginning_of_line moves to the left edge of the current line.
	beginning_of_line = 8
	// end_of_line moves to the right edge of the current line.
	end_of_line = 9
}

// SelectionGestureBehavior is the selection behavior chosen for a
// gesture's click sequence (`GhosttySelectionGestureBehavior`).
pub enum SelectionGestureBehavior as i32 {
	// cell performs cell-granular drag selection.
	cell = 0
	// word performs word selection on press and word-granular drag selection.
	word = 1
	// line performs line selection on press and line-granular drag selection.
	line = 2
	// output performs semantic command-output selection on press and drag.
	output = 3
}

// SelectionGestureBehaviors configures the behavior selected for single-,
// double-, and triple-click gesture sequences
// (`GhosttySelectionGestureBehaviors`).
pub struct SelectionGestureBehaviors {
pub mut:
	single_click SelectionGestureBehavior = .cell
	double_click SelectionGestureBehavior = .word
	triple_click SelectionGestureBehavior = .line
}

// SelectionGestureGeometry is the display geometry used to interpret drag
// and autoscroll gesture events (`GhosttySelectionGestureGeometry`).
pub struct SelectionGestureGeometry {
pub mut:
	// columns is the number of columns in the rendered grid. Must be non-zero.
	columns u32
	// cell_width is the width of one cell in surface pixels. Must be non-zero.
	cell_width u32
	// padding_left is the left padding before the grid, in surface pixels.
	padding_left u32
	// screen_height is the height of the rendered surface in surface pixels.
	// Must be non-zero.
	screen_height u32
}

// SelectionGestureAutoscroll is the autoscroll direction requested by an
// active drag gesture (`GhosttySelectionGestureAutoscroll`).
pub enum SelectionGestureAutoscroll as i32 {
	// none means no autoscroll is requested.
	none = 0
	// up means the viewport should autoscroll upward.
	up = 1
	// down means the viewport should autoscroll downward.
	down = 2
}

// SelectionGestureData identifies a data field readable from a gesture
// (`GhosttySelectionGestureData`).
pub enum SelectionGestureData as i32 {
	invalid = 0
	// click_count is the current click count (u8). Zero means inactive.
	click_count = 1
	// dragged is whether the current or last left-click gesture dragged (bool).
	dragged = 2
	// autoscroll is the current autoscroll request (i32 SelectionGestureAutoscroll).
	autoscroll = 3
	// behavior is the current gesture behavior (i32 SelectionGestureBehavior).
	behavior = 4
	// anchor is the current left-click anchor (C.GhosttyGridRef). Reading it
	// fails with `.no_value` when there is no valid active anchor.
	anchor = 5
}

// SelectionGestureEventType is the fixed type of a gesture event
// (`GhosttySelectionGestureEventType`).
pub enum SelectionGestureEventType as i32 {
	press           = 0
	release         = 1
	drag            = 2
	autoscroll_tick = 3
	deep_press      = 4
}

// SelectionGestureEventOption identifies an option stored on a reusable
// gesture event (`GhosttySelectionGestureEventOption`).
pub enum SelectionGestureEventOption as i32 {
	invalid = 0
	// ref is the grid reference under the pointer (required for press and
	// drag, optional for release).
	ref = 1
	// position is the surface-space pointer position.
	position = 2
	// repeat_distance is the maximum repeat-click distance in pixels (f64).
	repeat_distance = 3
	// time_ns is the monotonic event time in nanoseconds (u64).
	time_ns = 4
	// repeat_interval_ns is the maximum interval between repeat clicks (u64).
	repeat_interval_ns = 5
	// word_boundary_codepoints are custom word-boundary codepoints, copied
	// into the event.
	word_boundary_codepoints = 6
	// behaviors is the click behavior table for a press event.
	behaviors = 7
	// rectangle is whether a drag or autoscroll tick produces a rectangular
	// selection (bool).
	rectangle = 8
	// geometry is the display geometry required by drag and autoscroll tick.
	geometry = 9
	// viewport is the viewport coordinate required by autoscroll tick.
	viewport = 10
}

// SelectWordOptions configures `Terminal.select_word`.
@[params]
pub struct SelectWordOptions {
pub:
	// ref is the grid reference under which to derive the word selection.
	ref GridRef
	// boundary_codepoints optionally replaces Ghostty's default
	// word-boundary codepoints. Leave empty to use the defaults.
	boundary_codepoints []u32
}

// SelectWordBetweenOptions configures `Terminal.select_word_between`.
@[params]
pub struct SelectWordBetweenOptions {
pub:
	// start is the starting grid reference of the inclusive search range.
	start GridRef
	// end is the ending grid reference of the inclusive search range.
	end GridRef
	// boundary_codepoints optionally replaces Ghostty's default
	// word-boundary codepoints. Leave empty to use the defaults.
	boundary_codepoints []u32
}

// SelectLineOptions configures `Terminal.select_line`.
@[params]
pub struct SelectLineOptions {
pub:
	// ref is the grid reference under which to derive the line selection.
	ref GridRef
	// whitespace optionally replaces Ghostty's default line-trim whitespace
	// codepoints. Leave empty to use the defaults.
	whitespace []u32
	// semantic_prompt_boundary bounds line selection at semantic prompt
	// state changes when true.
	semantic_prompt_boundary bool
}

// SelectionGestureConfig configures `SelectionGesture.new` and
// `SelectionGestureEvent.new`.
@[params]
pub struct SelectionGestureConfig {
pub:
	// allocator is an optional custom allocator (nil = default).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// Selection is a range of cells between two grid references. Like
// `GridRef`, it is only valid until the terminal is next mutated.
pub struct Selection {
pub mut:
	start     GridRef
	end       GridRef
	rectangle bool
}

// to_c converts the value to its C representation (`C.GhosttySelection` layout)
// for passing to libghostty.
fn (s Selection) to_c() C.GhosttySelection {
	return C.GhosttySelection{
		start:     s.start.raw
		end:       s.end.raw
		rectangle: s.rectangle
	}
}

// SelectionGesture is mutable state that interprets pointer gestures as
// selection snapshots (`GhosttySelectionGesture`). It is not thread-safe;
// serialize it with the terminal it is used with. Free with `free()`.
//
// The gesture remembers the terminal it was last used with, because
// libghostty needs it to release tracked references on reset and free.
// Freeing the terminal first is fine.
@[heap; noinit]
pub struct SelectionGesture {
mut:
	ptr  &C.GhosttySelectionGestureImpl = unsafe { nil }
	term &Terminal                      = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// SelectionGesture.new creates a selection gesture state machine.
pub fn SelectionGesture.new(cfg SelectionGestureConfig) !&SelectionGesture {
	mut g := &SelectionGesture{
		allocator: cfg.allocator
	}
	check(C.ghostty_selection_gesture_new(cfg.allocator, &g.ptr))!
	return g
}

// free releases the gesture, releasing references tracked in the terminal
// it was last used with if that terminal is still alive. Calling free again
// is a safe no-op.
pub fn (mut g SelectionGesture) free() {
	if !isnil(g.ptr) {
		C.ghostty_selection_gesture_free(g.ptr, g.term_ptr())
		g.ptr = unsafe { nil }
		g.term = unsafe { nil }
	}
}

// raw returns the underlying `GhosttySelectionGesture` handle.
pub fn (g &SelectionGesture) raw() &C.GhosttySelectionGestureImpl {
	return g.ptr
}

// reset cancels active gesture state and releases tracked terminal
// references without freeing the gesture.
pub fn (mut g SelectionGesture) reset() {
	C.ghostty_selection_gesture_reset(g.ptr, g.term_ptr())
}

// event applies a gesture event to the terminal and returns the resulting
// selection snapshot, or `none` when the event updates gesture state but
// does not currently produce a selection. An event missing what its action
// needs (a drag without geometry or a cell, for example) is a programming
// error and panics, like other misuse, and so is applying an event from a
// callback of `t` (an autoscroll tick scrolls the terminal).
pub fn (mut g SelectionGesture) event(t &Terminal, ev &SelectionGestureEvent) ?Selection {
	t.check_idle(@METHOD) or { panic(err) }
	g.term = t
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_selection_gesture_event(g.ptr, t.ptr, ev.ptr, &cs), &cs, @METHOD)
}

// get reads a raw data field into `value`, which must point to the type
// documented for `data`. Prefer the typed getters.
pub fn (g &SelectionGesture) get(t &Terminal, data SelectionGestureData, value voidptr) ! {
	check(C.ghostty_selection_gesture_get(g.ptr, t.ptr, i32(data), value))!
}

// get_multi reads several raw data fields in one C call. Each element of
// `values` must point to storage of the type documented for the matching
// key. Returns the number of fields written (`keys.len` on success).
pub fn (g &SelectionGesture) get_multi(t &Terminal, keys []SelectionGestureData, values []voidptr) !int {
	if !multi_args(keys.len, values.len)! {
		return 0
	}
	mut written := uint(0)
	check(C.ghostty_selection_gesture_get_multi(g.ptr, t.ptr, uint(keys.len), &i32(keys.data),
		&voidptr(values.data), &written))!
	return int(written)
}

// click_count returns the current click count. Zero means inactive.
pub fn (g &SelectionGesture) click_count(t &Terminal) !u8 {
	mut v := u8(0)
	g.get(t, .click_count, &v)!
	return v
}

// dragged reports whether the current or last left-click gesture dragged.
pub fn (g &SelectionGesture) dragged(t &Terminal) !bool {
	mut v := false
	g.get(t, .dragged, &v)!
	return v
}

// autoscroll returns the current autoscroll request.
pub fn (g &SelectionGesture) autoscroll(t &Terminal) !SelectionGestureAutoscroll {
	mut v := i32(0)
	g.get(t, .autoscroll, &v)!
	return unsafe { SelectionGestureAutoscroll(v) }
}

// behavior returns the current gesture behavior.
pub fn (g &SelectionGesture) behavior(t &Terminal) !SelectionGestureBehavior {
	mut v := i32(0)
	g.get(t, .behavior, &v)!
	return unsafe { SelectionGestureBehavior(v) }
}

// anchor returns the current left-click anchor as an untracked grid
// reference, or `none` when there is no valid active anchor.
pub fn (g &SelectionGesture) anchor(t &Terminal) ?GridRef {
	mut r := C.GhosttyGridRef{}
	g.get(t, .anchor, &r) or {
		expect_no_value(err, @METHOD)
		return none
	}
	return GridRef{r}
}

// term_ptr returns the C handle of the last-used terminal, or nil if there
// is none or it has been freed.
fn (g &SelectionGesture) term_ptr() &C.GhosttyTerminalImpl {
	if isnil(g.term) {
		return unsafe { nil }
	}
	return g.term.ptr
}

// SelectionGestureEvent is a reusable gesture input event
// (`GhosttySelectionGestureEvent`). Its type is fixed at creation; its
// options may change between calls. Free with `free()`.
@[heap; noinit]
pub struct SelectionGestureEvent {
mut:
	ptr &C.GhosttySelectionGestureEventImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// SelectionGestureEvent.new creates a reusable gesture event of a fixed type.
pub fn SelectionGestureEvent.new(event_type SelectionGestureEventType, cfg SelectionGestureConfig) !&SelectionGestureEvent {
	mut e := &SelectionGestureEvent{
		allocator: cfg.allocator
	}
	check(C.ghostty_selection_gesture_event_new(cfg.allocator, &e.ptr, i32(event_type)))!
	return e
}

// free releases the event. Calling free again is a safe no-op.
pub fn (mut e SelectionGestureEvent) free() {
	if !isnil(e.ptr) {
		C.ghostty_selection_gesture_event_free(e.ptr)
		e.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttySelectionGestureEvent` handle.
pub fn (e &SelectionGestureEvent) raw() &C.GhosttySelectionGestureEventImpl {
	return e.ptr
}

// clear_option clears an event option (sets it to NULL).
pub fn (mut e SelectionGestureEvent) clear_option(option SelectionGestureEventOption) ! {
	e.set_opt(option, unsafe { nil })!
}

// set_ref sets the grid reference under the pointer for a press, drag, or
// release event.
pub fn (mut e SelectionGestureEvent) set_ref(ref GridRef) ! {
	r := ref.raw
	e.set_opt(.ref, &r)!
}

// clear_ref clears the optional grid reference under the pointer.
pub fn (mut e SelectionGestureEvent) clear_ref() ! {
	e.clear_option(.ref)!
}

// set_position sets the surface-space pointer position for a press, drag,
// or autoscroll tick event.
pub fn (mut e SelectionGestureEvent) set_position(pos SurfacePosition) ! {
	p := C.GhosttySurfacePosition{
		x: pos.x
		y: pos.y
	}
	e.set_opt(.position, &p)!
}

// clear_position clears the pointer position.
pub fn (mut e SelectionGestureEvent) clear_position() ! {
	e.clear_option(.position)!
}

// set_repeat_distance sets the maximum repeat-click distance in pixels.
pub fn (mut e SelectionGestureEvent) set_repeat_distance(distance f64) ! {
	e.set_opt(.repeat_distance, &distance)!
}

// clear_repeat_distance clears the maximum repeat-click distance.
pub fn (mut e SelectionGestureEvent) clear_repeat_distance() ! {
	e.clear_option(.repeat_distance)!
}

// set_time_ns sets the monotonic event time in nanoseconds.
pub fn (mut e SelectionGestureEvent) set_time_ns(ns u64) ! {
	e.set_opt(.time_ns, &ns)!
}

// clear_time_ns clears the monotonic event time.
pub fn (mut e SelectionGestureEvent) clear_time_ns() ! {
	e.clear_option(.time_ns)!
}

// set_repeat_interval_ns sets the maximum interval between repeat clicks
// in nanoseconds.
pub fn (mut e SelectionGestureEvent) set_repeat_interval_ns(ns u64) ! {
	e.set_opt(.repeat_interval_ns, &ns)!
}

// clear_repeat_interval_ns clears the maximum repeat-click interval.
pub fn (mut e SelectionGestureEvent) clear_repeat_interval_ns() ! {
	e.clear_option(.repeat_interval_ns)!
}

// set_word_boundary_codepoints sets custom word-boundary codepoints for
// events that derive word selections. libghostty copies the values.
pub fn (mut e SelectionGestureEvent) set_word_boundary_codepoints(codepoints []u32) ! {
	cp := C.GhosttyCodepoints{
		ptr: u32_ptr(codepoints)
		len: uint(codepoints.len)
	}
	e.set_opt(.word_boundary_codepoints, &cp)!
}

// clear_word_boundary_codepoints restores Ghostty's default word boundaries.
pub fn (mut e SelectionGestureEvent) clear_word_boundary_codepoints() ! {
	e.clear_option(.word_boundary_codepoints)!
}

// set_behaviors sets the click behavior table for a press event.
pub fn (mut e SelectionGestureEvent) set_behaviors(b SelectionGestureBehaviors) ! {
	cb := C.GhosttySelectionGestureBehaviors{
		single_click: i32(b.single_click)
		double_click: i32(b.double_click)
		triple_click: i32(b.triple_click)
	}
	e.set_opt(.behaviors, &cb)!
}

// clear_behaviors restores Ghostty's default click behavior table.
pub fn (mut e SelectionGestureEvent) clear_behaviors() ! {
	e.clear_option(.behaviors)!
}

// set_rectangle sets whether a drag or autoscroll tick produces a
// rectangular selection.
pub fn (mut e SelectionGestureEvent) set_rectangle(rectangle bool) ! {
	e.set_opt(.rectangle, &rectangle)!
}

// clear_rectangle clears the rectangular-selection setting.
pub fn (mut e SelectionGestureEvent) clear_rectangle() ! {
	e.clear_option(.rectangle)!
}

// set_geometry sets the display geometry required by drag and autoscroll
// tick events.
pub fn (mut e SelectionGestureEvent) set_geometry(g SelectionGestureGeometry) ! {
	cg := C.GhosttySelectionGestureGeometry{
		columns:       g.columns
		cell_width:    g.cell_width
		padding_left:  g.padding_left
		screen_height: g.screen_height
	}
	e.set_opt(.geometry, &cg)!
}

// clear_geometry clears the display geometry.
pub fn (mut e SelectionGestureEvent) clear_geometry() ! {
	e.clear_option(.geometry)!
}

// set_viewport sets the viewport coordinate required by autoscroll tick
// events.
pub fn (mut e SelectionGestureEvent) set_viewport(viewport PointCoordinate) ! {
	cp := viewport.to_c()
	e.set_opt(.viewport, &cp)!
}

// clear_viewport clears the autoscroll tick viewport coordinate.
pub fn (mut e SelectionGestureEvent) clear_viewport() ! {
	e.clear_option(.viewport)!
}

fn (mut e SelectionGestureEvent) set_opt(option SelectionGestureEventOption, value voidptr) ! {
	check(C.ghostty_selection_gesture_event_set(e.ptr, i32(option), value))!
}

// select_word derives a word selection snapshot from a grid reference. The
// result is not installed as the terminal's active selection. Returns
// `none` when the reference has no selectable word content; a stale or
// empty reference panics.
pub fn (t &Terminal) select_word(opts SelectWordOptions) ?Selection {
	mut o := C.GhosttyTerminalSelectWordOptions{
		size:                    sizeof(C.GhosttyTerminalSelectWordOptions)
		ref:                     opts.ref.raw
		boundary_codepoints:     u32_ptr(opts.boundary_codepoints)
		boundary_codepoints_len: uint(opts.boundary_codepoints.len)
	}
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_terminal_select_word(t.ptr, &o, &cs), &cs, @METHOD)
}

// select_word_between derives the nearest word selection snapshot between
// two grid references, searching from `start` toward `end` inclusive.
// Returns `none` when no selectable word content exists between them.
pub fn (t &Terminal) select_word_between(opts SelectWordBetweenOptions) ?Selection {
	mut o := C.GhosttyTerminalSelectWordBetweenOptions{
		size:                    sizeof(C.GhosttyTerminalSelectWordBetweenOptions)
		start:                   opts.start.raw
		end:                     opts.end.raw
		boundary_codepoints:     u32_ptr(opts.boundary_codepoints)
		boundary_codepoints_len: uint(opts.boundary_codepoints.len)
	}
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_terminal_select_word_between(t.ptr, &o, &cs), &cs, @METHOD)
}

// select_line derives a line selection snapshot from a grid reference.
// Returns `none` when the reference has no selectable line content.
pub fn (t &Terminal) select_line(opts SelectLineOptions) ?Selection {
	mut o := C.GhosttyTerminalSelectLineOptions{
		size:                     sizeof(C.GhosttyTerminalSelectLineOptions)
		ref:                      opts.ref.raw
		whitespace:               u32_ptr(opts.whitespace)
		whitespace_len:           uint(opts.whitespace.len)
		semantic_prompt_boundary: opts.semantic_prompt_boundary
	}
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_terminal_select_line(t.ptr, &o, &cs), &cs, @METHOD)
}

// select_all derives a selection covering all selectable terminal content.
// Returns `none` when no selectable content exists.
pub fn (t &Terminal) select_all() ?Selection {
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_terminal_select_all(t.ptr, &cs), &cs, @METHOD)
}

// select_output derives a command-output selection (from semantic prompt
// marks) containing `ref`. Returns `none` when the reference is not inside
// selectable command output.
pub fn (t &Terminal) select_output(ref GridRef) ?Selection {
	r := ref.raw
	mut cs := C.GhosttySelection{}
	return selection_or_none(C.ghostty_terminal_select_output(t.ptr, &r, &cs), &cs, @METHOD)
}

// selection_adjust mutates `sel` using terminal selection semantics. It
// moves the logical end endpoint regardless of whether the selection is
// visually forward or reversed.
pub fn (t &Terminal) selection_adjust(mut sel Selection, adjustment SelectionAdjust) ! {
	mut cs := sel.to_c()
	check(C.ghostty_terminal_selection_adjust(t.ptr, &cs, i32(adjustment)))!
	sel = cs.to_v()
}

// selection_order returns the endpoint ordering of `sel`.
pub fn (t &Terminal) selection_order(sel Selection) !SelectionOrder {
	cs := sel.to_c()
	mut v := i32(0)
	check(C.ghostty_terminal_selection_order(t.ptr, &cs, &v))!
	return unsafe { SelectionOrder(v) }
}

// selection_ordered returns a copy of `sel` with endpoints ordered as
// requested. Mirrored orders are accepted but normalize like `.forward`.
pub fn (t &Terminal) selection_ordered(sel Selection, desired SelectionOrder) !Selection {
	cs := sel.to_c()
	mut out := C.GhosttySelection{}
	check(C.ghostty_terminal_selection_ordered(t.ptr, &cs, i32(desired), &out))!
	return out.to_v()
}

// selection_contains reports whether `p` is inside `sel`, using the
// terminal's linear and rectangular selection semantics.
pub fn (t &Terminal) selection_contains(sel Selection, p Point) !bool {
	cs := sel.to_c()
	mut v := false
	check(C.ghostty_terminal_selection_contains(t.ptr, &cs, p.to_c(), &v))!
	return v
}

// selection_equal reports whether two selections are equal according to
// the terminal's selection semantics.
pub fn (t &Terminal) selection_equal(a Selection, b Selection) !bool {
	ca := a.to_c()
	cb := b.to_c()
	mut v := false
	check(C.ghostty_terminal_selection_equal(t.ptr, &ca, &cb, &v))!
	return v
}

// to_v converts a C selection to a `Selection`.
fn (s C.GhosttySelection) to_v() Selection {
	return Selection{
		start:     GridRef{s.start}
		end:       GridRef{s.end}
		rectangle: s.rectangle
	}
}

// selections_from_buffer copies the `len` selections of a C selection
// buffer into a V array.
fn selections_from_buffer(b C.GhosttySelectionBuffer) []Selection {
	mut out := []Selection{cap: int(b.len)}
	for i in 0 .. int(b.len) {
		out << (unsafe { b.ptr[i] }).to_v()
	}
	return out
}

@[inline]
fn u32_ptr(a []u32) &u32 {
	return if a.len > 0 { &u32(a.data) } else { &u32(unsafe { nil }) }
}

// selection_or_none finishes a `?Selection` getter: the selection the C call
// `r` wrote into `cs`, or `none` when there is none (see `present`).
fn selection_or_none(r i32, cs &C.GhosttySelection, context string) ?Selection {
	if !present(r, context) {
		return none
	}
	return cs.to_v()
}
