module libghostty

// Grid points (`point.h`).

@[typedef]
struct C.GhosttyPointCoordinate {
pub mut:
	x u16
	y u32
}

@[typedef]
union C.GhosttyPointValue {
pub mut:
	coordinate C.GhosttyPointCoordinate
}

@[typedef]
struct C.GhosttyPoint {
pub mut:
	tag   i32
	value C.GhosttyPointValue
}

// PointTag selects the coordinate space of a `Point` (`GhosttyPointTag`).
pub enum PointTag as i32 {
	// active is the active area: the bottom `rows` rows of the screen,
	// where the cursor lives. y=0 is the top of the active area.
	active = 0
	// viewport is the currently visible area (which may be scrolled up).
	viewport = 1
	// screen is the full screen including scrollback; y=0 is the oldest row.
	screen = 2
	// history is scrollback only; y=0 is the oldest scrollback row.
	history = 3
}

// PointCoordinate is a cell position: column `x`, row `y`.
pub struct PointCoordinate {
pub mut:
	x u16
	y u32
}

// to_c converts the value to its C representation (`C.GhosttyPointCoordinate` layout)
// for passing to libghostty.
fn (p PointCoordinate) to_c() C.GhosttyPointCoordinate {
	return C.GhosttyPointCoordinate{
		x: p.x
		y: p.y
	}
}

// Point is a cell position in a particular coordinate space.
pub struct Point {
pub mut:
	tag PointTag = .active
	x   u16
	y   u32
}

// to_c converts the value to its C representation (`C.GhosttyPoint` layout)
// for passing to libghostty.
fn (p Point) to_c() C.GhosttyPoint {
	mut out := C.GhosttyPoint{
		tag: i32(p.tag)
	}
	out.value.coordinate = C.GhosttyPointCoordinate{
		x: p.x
		y: p.y
	}
	return out
}

// point_active builds a Point in the active area (where the cursor lives).
pub fn point_active(x u16, y u32) Point {
	return Point{.active, x, y}
}

// point_viewport builds a Point in the visible viewport.
pub fn point_viewport(x u16, y u32) Point {
	return Point{.viewport, x, y}
}

// point_screen builds a Point in the full screen, scrollback included.
pub fn point_screen(x u16, y u32) Point {
	return Point{.screen, x, y}
}

// point_history builds a Point in the scrollback history only.
pub fn point_history(x u16, y u32) Point {
	return Point{.history, x, y}
}

// to_point builds a `Point` from a C coordinate in the `tag` coordinate space.
fn (c C.GhosttyPointCoordinate) to_point(tag PointTag) Point {
	return Point{
		tag: tag
		x:   c.x
		y:   c.y
	}
}
