module libghostty

// Mouse types shared between the encoder and the terminal (`mouse.h`).

// MouseShape is a mouse pointer shape requested by the program running in
// the terminal (OSC 22, `GhosttyMouseShape`). `Terminal.mouse_shape()`
// returns the current request.
//
// The shapes correspond to W3C cursor names. The host application chooses
// the native pointer to display, since not every platform supports every
// shape. These values describe the mouse pointer rather than the terminal
// text cursor.
pub enum MouseShape as i32 {
	// default is the default pointer, usually an arrow.
	default = 0
	// context_menu indicates that a context menu is available.
	context_menu = 1
	// help indicates that help is available.
	help = 2
	// pointer indicates a link, usually with a pointing hand.
	pointer = 3
	// progress indicates work in progress while interaction remains
	// available.
	progress = 4
	// wait indicates that the program is busy and interaction must wait.
	wait = 5
	// cell indicates that cells can be selected.
	cell = 6
	// crosshair is a crosshair for precise selection.
	crosshair = 7
	// text indicates selectable horizontal text.
	text = 8
	// vertical_text indicates selectable vertical text.
	vertical_text = 9
	// alias indicates that a shortcut or alias will be created.
	alias = 10
	// copy indicates that an item will be copied.
	copy = 11
	// move indicates that an item will be moved.
	move = 12
	// no_drop indicates that an item cannot be dropped here.
	no_drop = 13
	// not_allowed indicates that the requested action is not allowed.
	not_allowed = 14
	// grab indicates that an item can be grabbed.
	grab = 15
	// grabbing indicates that an item is being dragged.
	grabbing = 16
	// all_scroll indicates that scrolling is available in any direction.
	all_scroll = 17
	// col_resize indicates that a column can be resized horizontally.
	col_resize = 18
	// row_resize indicates that a row can be resized vertically.
	row_resize = 19
	// n_resize indicates resizing toward the north.
	n_resize = 20
	// e_resize indicates resizing toward the east.
	e_resize = 21
	// s_resize indicates resizing toward the south.
	s_resize = 22
	// w_resize indicates resizing toward the west.
	w_resize = 23
	// ne_resize indicates resizing toward the northeast.
	ne_resize = 24
	// nw_resize indicates resizing toward the northwest.
	nw_resize = 25
	// se_resize indicates resizing toward the southeast.
	se_resize = 26
	// sw_resize indicates resizing toward the southwest.
	sw_resize = 27
	// ew_resize indicates resizing toward the east or west.
	ew_resize = 28
	// ns_resize indicates resizing toward the north or south.
	ns_resize = 29
	// nesw_resize indicates resizing toward the
	// northeast or southwest.
	nesw_resize = 30
	// nwse_resize indicates resizing toward the
	// northwest or southeast.
	nwse_resize = 31
	// zoom_in indicates that the view can be enlarged.
	zoom_in = 32
	// zoom_out indicates that the view can be reduced.
	zoom_out = 33
}
