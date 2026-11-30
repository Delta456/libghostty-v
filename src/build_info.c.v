module libghostty

// Compile-time build configuration (`build_info.h`).

fn C.ghostty_build_info(data i32, out voidptr) i32

// OptimizeMode is the optimization mode the library was built with
// (`GhosttyOptimizeMode`).
pub enum OptimizeMode as i32 {
	debug         = 0
	release_safe  = 1
	release_small = 2
	release_fast  = 3
}

// BuildInfoKey identifies one build-info query for `build_info_raw`
// (`GhosttyBuildInfo`).
pub enum BuildInfoKey as i32 {
	invalid                    = 0
	simd                       = 1 // bool
	kitty_graphics             = 2 // bool
	tmux_control_mode          = 3 // bool
	optimize                   = 4 // GhosttyOptimizeMode (i32)
	version_string             = 5 // GhosttyString
	version_major              = 6 // size_t
	version_minor              = 7 // size_t
	version_patch              = 8 // size_t
	version_pre                = 9 // GhosttyString
	version_build              = 10 // GhosttyString
	feature_snapshot           = 11 // bool
	feature_formatter          = 12 // bool
	feature_selection          = 13 // bool
	feature_search             = 14 // bool
	feature_render_state       = 15 // bool
	feature_input_encode       = 16 // bool
	feature_color              = 17 // bool
	feature_grid_introspection = 18 // bool
	feature_glyph_protocol     = 19 // bool
}

// BuildInfo holds the compile-time build configuration of libghostty-vt.
// All values are constant for the lifetime of the process.
pub struct BuildInfo {
pub:
	// simd reports whether SIMD-accelerated code paths are enabled.
	simd bool
	// kitty_graphics reports whether Kitty graphics protocol support is available.
	kitty_graphics bool
	// tmux_control_mode reports whether tmux control mode support is available.
	tmux_control_mode bool
	// optimize is the optimization mode the library was built with.
	optimize OptimizeMode
	// version_string is the full version string (e.g. "1.2.3" or "1.2.3-dev+abcdef").
	version_string string
	// version_major is the major version number.
	version_major uint
	// version_minor is the minor version number.
	version_minor uint
	// version_patch is the patch version number.
	version_patch uint
	// version_pre is the pre-release metadata (e.g. "alpha", "dev"); empty if none.
	version_pre string
	// version_build is the build metadata (e.g. commit hash); empty if none.
	version_build string
	// feature_snapshot reports whether terminal snapshots are available.
	feature_snapshot bool
	// feature_formatter reports whether the formatter is available.
	feature_formatter bool
	// feature_selection reports whether selection APIs are available.
	feature_selection bool
	// feature_search reports whether terminal search is available.
	feature_search bool
	// feature_render_state reports whether the render state is available.
	feature_render_state bool
	// feature_input_encode reports whether key, mouse, focus, and paste
	// encoding are available.
	feature_input_encode bool
	// feature_color reports whether color utilities are available.
	feature_color bool
	// feature_grid_introspection reports whether grid references and the
	// cell and row accessors are available.
	feature_grid_introspection bool
	// feature_glyph_protocol reports whether applications can register
	// custom glyphs with the Glyph Protocol.
	feature_glyph_protocol bool
}

// build_info_raw runs a single `ghostty_build_info` query, writing into
// `out`, which must point to the type documented for `key`.
pub fn build_info_raw(key BuildInfoKey, out voidptr) ! {
	check(C.ghostty_build_info(i32(key), out))!
}

// get_build_info queries all compile-time build configuration values.
pub fn get_build_info() !BuildInfo {
	return BuildInfo{
		simd:                       build_info_bool(.simd)!
		kitty_graphics:             build_info_bool(.kitty_graphics)!
		tmux_control_mode:          build_info_bool(.tmux_control_mode)!
		optimize:                   unsafe { OptimizeMode(build_info_i32(.optimize)!) }
		version_string:             build_info_string(.version_string)!
		version_major:              build_info_uint(.version_major)!
		version_minor:              build_info_uint(.version_minor)!
		version_patch:              build_info_uint(.version_patch)!
		version_pre:                build_info_string(.version_pre)!
		version_build:              build_info_string(.version_build)!
		feature_snapshot:           build_info_feature(.feature_snapshot)!
		feature_formatter:          build_info_feature(.feature_formatter)!
		feature_selection:          build_info_feature(.feature_selection)!
		feature_search:             build_info_feature(.feature_search)!
		feature_render_state:       build_info_feature(.feature_render_state)!
		feature_input_encode:       build_info_feature(.feature_input_encode)!
		feature_color:              build_info_feature(.feature_color)!
		feature_grid_introspection: build_info_feature(.feature_grid_introspection)!
		feature_glyph_protocol:     build_info_feature(.feature_glyph_protocol)!
	}
}

fn build_info_bool(key BuildInfoKey) !bool {
	mut v := false
	build_info_raw(key, &v)!
	return v
}

// build_info_feature is build_info_bool, except that a library older than
// the headers (which doesn't know a newer key and so lacks the feature)
// reports false instead of failing.
fn build_info_feature(key BuildInfoKey) !bool {
	mut v := false
	r := C.ghostty_build_info(i32(key), &v)
	if r == i32(Result.unsupported) {
		return false
	}
	check(r)!
	return v
}

fn build_info_i32(key BuildInfoKey) !i32 {
	mut v := i32(0)
	build_info_raw(key, &v)!
	return v
}

fn build_info_uint(key BuildInfoKey) !uint {
	mut v := uint(0)
	build_info_raw(key, &v)!
	return v
}

fn build_info_string(key BuildInfoKey) !string {
	mut v := C.GhosttyString{}
	build_info_raw(key, &v)!
	return v.to_v()
}
