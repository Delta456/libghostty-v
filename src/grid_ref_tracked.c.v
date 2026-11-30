module libghostty

// Tracked grid references (`grid_ref_tracked.h`).

fn C.ghostty_tracked_grid_ref_free(ref &C.GhosttyTrackedGridRefImpl)
fn C.ghostty_tracked_grid_ref_has_value(ref &C.GhosttyTrackedGridRefImpl) bool
fn C.ghostty_tracked_grid_ref_point(ref &C.GhosttyTrackedGridRefImpl, tag i32, out_point &C.GhosttyPointCoordinate) i32
fn C.ghostty_tracked_grid_ref_set(ref &C.GhosttyTrackedGridRefImpl, terminal &C.GhosttyTerminalImpl, point C.GhosttyPoint) i32
fn C.ghostty_tracked_grid_ref_snapshot(ref &C.GhosttyTrackedGridRefImpl, out_ref &C.GhosttyGridRef) i32

// TrackedGridRef is an owned grid reference that follows its cell as the
// terminal changes. Obtain one from `Terminal.track_grid_ref` and release
// it with `free()`.
//
// A tracked reference may lose its value if the referenced grid contents
// are discarded, such as after a terminal reset or scrollback pruning, or
// when the owning terminal is freed. In that state `has_value()` returns
// false and `snapshot()` / `point()` return an error with `.no_value`. The
// same handle can be moved to a new terminal point with `set()`.
@[heap; noinit]
pub struct TrackedGridRef {
mut:
	ptr &C.GhosttyTrackedGridRefImpl = unsafe { nil }
}

// free releases the tracked grid reference. It is safe to call more than
// once, and may be called after the owning terminal has been freed.
pub fn (mut g TrackedGridRef) free() {
	if !isnil(g.ptr) {
		C.ghostty_tracked_grid_ref_free(g.ptr)
		g.ptr = unsafe { nil }
	}
}

// raw returns the underlying `GhosttyTrackedGridRef` handle.
pub fn (g &TrackedGridRef) raw() &C.GhosttyTrackedGridRefImpl {
	return g.ptr
}

// has_value reports whether the tracked reference currently has a
// meaningful location. It returns false after the owning terminal is freed,
// after the tracked cell is discarded, or after `free()`.
pub fn (g &TrackedGridRef) has_value() bool {
	if isnil(g.ptr) {
		return false
	}
	return C.ghostty_tracked_grid_ref_has_value(g.ptr)
}

// point converts the tracked reference to a point in the requested
// coordinate system. If the reference no longer has a value, or cannot be
// represented in that coordinate system, this returns an error with
// `.no_value`.
//
// The reference is resolved against the screen that currently owns it,
// which may differ from the terminal's active screen if the terminal has
// switched between primary and alternate screens.
pub fn (g &TrackedGridRef) point(tag PointTag) !Point {
	mut c := C.GhosttyPointCoordinate{}
	check(C.ghostty_tracked_grid_ref_point(g.ptr, i32(tag), &c))!
	return c.to_point(tag)
}

// set moves the tracked reference to a new point in its owning terminal,
// which must be the terminal that created it. The point is resolved against
// the terminal's currently active screen. On success any prior no-value
// state is cleared; on error the reference is left unchanged.
pub fn (mut g TrackedGridRef) set(t &Terminal, p Point) ! {
	check(C.ghostty_tracked_grid_ref_set(g.ptr, t.ptr, p.to_c()))!
}

// snapshot returns an untracked `GridRef` for the tracked reference's
// current location. It has the same borrowed lifetime as
// `Terminal.grid_ref`: use it immediately and don't retain it across later
// terminal mutations. Returns `.no_value` if the tracked location was
// discarded.
pub fn (g &TrackedGridRef) snapshot() !GridRef {
	mut r := GridRef{}
	check(C.ghostty_tracked_grid_ref_snapshot(g.ptr, &r.raw))!
	return r
}
