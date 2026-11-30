module libghostty

// Mouse events (`mouse/event.h`).

struct C.GhosttyMouseEventImpl {}

@[typedef]
struct C.GhosttyMousePosition {
pub mut:
	x f32
	y f32
}

fn C.ghostty_mouse_event_new(allocator &C.GhosttyAllocator, event &&C.GhosttyMouseEventImpl) i32
fn C.ghostty_mouse_event_free(event &C.GhosttyMouseEventImpl)
fn C.ghostty_mouse_event_set_action(event &C.GhosttyMouseEventImpl, action i32) i32
fn C.ghostty_mouse_event_get_action(event &C.GhosttyMouseEventImpl) i32
fn C.ghostty_mouse_event_set_button(event &C.GhosttyMouseEventImpl, button i32) i32
fn C.ghostty_mouse_event_clear_button(event &C.GhosttyMouseEventImpl) i32
fn C.ghostty_mouse_event_get_button(event &C.GhosttyMouseEventImpl, out_button &i32) i32
fn C.ghostty_mouse_event_set_mods(event &C.GhosttyMouseEventImpl, mods u16) i32
fn C.ghostty_mouse_event_get_mods(event &C.GhosttyMouseEventImpl) u16
fn C.ghostty_mouse_event_set_position(event &C.GhosttyMouseEventImpl, position C.GhosttyMousePosition) i32
fn C.ghostty_mouse_event_get_position(event &C.GhosttyMouseEventImpl) C.GhosttyMousePosition

// MouseAction is the type of mouse event (`GhosttyMouseAction`).
pub enum MouseAction as i32 {
	// press indicates a mouse button was pressed.
	press = 0
	// release indicates a mouse button was released.
	release = 1
	// motion indicates the mouse moved.
	motion = 2
}

// MouseButton identifies which mouse button was involved in an event
// (`GhosttyMouseButton`). `str()` gives its canonical name (`left`,
// `four`, …) and `parse_mouse_button` is the inverse.
pub enum MouseButton as i32 {
	unknown = 0
	left    = 1
	right   = 2
	middle  = 3
	four    = 4
	five    = 5
	six     = 6
	seven   = 7
	eight   = 8
	nine    = 9
	ten     = 10
	eleven  = 11
}

// MouseEventConfig configures `MouseEvent.new`. Unset fields keep
// libghostty's defaults (press, no button, no mods, position 0,0).
@[params]
pub struct MouseEventConfig {
pub:
	action    ?MouseAction
	button    ?MouseButton
	mods      ?Mods
	position  ?MousePosition
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// MousePosition is a mouse position in surface-space pixels
// (`GhosttyMousePosition`).
pub struct MousePosition {
pub mut:
	x f32
	y f32
}

fn (p MousePosition) to_c() C.GhosttyMousePosition {
	return C.GhosttyMousePosition{
		x: p.x
		y: p.y
	}
}

// MouseEvent is a normalized mouse input event containing action, button,
// modifiers, and surface-space position. It is mutable and reusable, but
// not safe for concurrent use. Call `free()` when done.
@[heap; noinit]
pub struct MouseEvent {
mut:
	ptr &C.GhosttyMouseEventImpl = unsafe { nil }
	// allocator is kept so the GC can't reclaim a custom allocator while
	// libghostty still uses it (allocator.h: the library does not copy it).
	allocator &C.GhosttyAllocator = unsafe { nil }
}

// MouseEvent.new creates a mouse event, optionally pre-filled from `cfg`.
//
// ```v
// mut ev := MouseEvent.new(action: .press, button: .left, position: MousePosition{50, 40})!
// defer { ev.free() }
// ```
pub fn MouseEvent.new(cfg MouseEventConfig) !&MouseEvent {
	mut e := &MouseEvent{
		allocator: cfg.allocator
	}
	check(C.ghostty_mouse_event_new(cfg.allocator, &e.ptr))!
	e.apply(cfg) or {
		e.free()
		return err
	}
	return e
}

// free releases the mouse event. Safe to call more than once.
pub fn (mut e MouseEvent) free() {
	if !isnil(e.ptr) {
		C.ghostty_mouse_event_free(e.ptr)
		e.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyMouseEvent` handle.
pub fn (e &MouseEvent) raw() &C.GhosttyMouseEventImpl {
	return e.ptr
}

// set_action sets the mouse action (press, release, motion).
pub fn (mut e MouseEvent) set_action(action MouseAction) ! {
	check(C.ghostty_mouse_event_set_action(e.ptr, i32(action)))!
}

// action returns the mouse action (press, release, motion).
pub fn (e &MouseEvent) action() MouseAction {
	return unsafe { MouseAction(C.ghostty_mouse_event_get_action(e.ptr)) }
}

// set_button sets the mouse button for the event.
pub fn (mut e MouseEvent) set_button(button MouseButton) ! {
	check(C.ghostty_mouse_event_set_button(e.ptr, i32(button)))!
}

// clear_button clears the event button, setting it to "none". Use this for
// motion events with no button pressed.
pub fn (mut e MouseEvent) clear_button() ! {
	check(C.ghostty_mouse_event_clear_button(e.ptr))!
}

// button returns the mouse button, or `none` if no button is set (e.g. a
// motion-only event).
pub fn (e &MouseEvent) button() ?MouseButton {
	mut b := i32(0)
	if !present(C.ghostty_mouse_event_get_button(e.ptr, &b), @METHOD) {
		return none
	}
	return unsafe { MouseButton(b) }
}

// set_mods sets the keyboard modifiers held during the mouse event.
pub fn (mut e MouseEvent) set_mods(mods Mods) ! {
	check(C.ghostty_mouse_event_set_mods(e.ptr, u16(mods)))!
}

// mods returns the keyboard modifiers held during the mouse event.
pub fn (e &MouseEvent) mods() Mods {
	return unsafe { Mods(C.ghostty_mouse_event_get_mods(e.ptr)) }
}

// set_position sets the event position in surface-space pixels.
pub fn (mut e MouseEvent) set_position(pos MousePosition) ! {
	check(C.ghostty_mouse_event_set_position(e.ptr, pos.to_c()))!
}

// position returns the event position in surface-space pixels.
pub fn (e &MouseEvent) position() MousePosition {
	p := C.ghostty_mouse_event_get_position(e.ptr)
	return MousePosition{
		x: p.x
		y: p.y
	}
}

fn (mut e MouseEvent) apply(cfg MouseEventConfig) ! {
	if v := cfg.action {
		e.set_action(v)!
	}
	if v := cfg.button {
		e.set_button(v)!
	}
	if v := cfg.mods {
		e.set_mods(v)!
	}
	if v := cfg.position {
		e.set_position(v)!
	}
}

// parse_mouse_button returns the MouseButton for a canonical name such as
// `left`, `right` or `four`.
pub fn parse_mouse_button(s string) !MouseButton {
	return MouseButton.from_string(s) or {
		return error('libghostty: unknown mouse button "${s}"')
	}
}
