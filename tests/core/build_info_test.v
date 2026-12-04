module main

import libghostty

fn test_get_build_info() {
	info := libghostty.get_build_info()!
	assert info.version_string != ''
	assert info.version_major != 0 || info.version_minor != 0 || info.version_patch != 0
	assert info.optimize in [.debug, .release_safe, .release_small, .release_fast]
}

// test_version checks that every way of reading the version agrees. The
// headers and the library come from the same commit in this build, so a
// mismatch means a version lookup is wired up wrong.
fn test_version() {
	info := libghostty.get_build_info()!
	assert libghostty.version() == info.version_string
	assert libghostty.header_version == header_version_from_parts()
	lib, headers := libghostty.version(), libghostty.header_version
	assert lib.starts_with(headers), 'library ${lib} does not match headers ${headers}'
	assert info.version_major == uint(libghostty.header_version_major)
	assert libghostty.version_at_least(libghostty.header_version_major,
		libghostty.header_version_minor, libghostty.header_version_patch)
	assert libghostty.version_at_least(0, 99, 99)
	assert !libghostty.version_at_least(libghostty.header_version_major + 1, 0, 0)
}

// test_build_info_features checks the feature keys. The library these
// bindings build against has every feature, and other tests rely on them.
fn test_build_info_features() {
	info := libghostty.get_build_info()!
	assert info.feature_snapshot
	assert info.feature_formatter
	assert info.feature_selection
	assert info.feature_search
	assert info.feature_render_state
	assert info.feature_input_encode
	assert info.feature_color
	assert info.feature_grid_introspection
	assert info.feature_glyph_protocol
}

fn test_build_info_raw_invalid() {
	mut v := false
	libghostty.build_info_raw(.invalid, &v) or { return }
	assert false, 'expected invalid key to fail'
}

fn test_header_version_matches_library() {
	// Catches a pin bump that forgot to update the header_version constants.
	v := libghostty.version()
	assert v == libghostty.header_version || v.starts_with(libghostty.header_version + '-')
	assert libghostty.header_version == header_version_from_parts()
}

fn test_library_version_compatibility_rule() {
	maj := uint(libghostty.header_version_major)
	min := uint(libghostty.header_version_minor)
	pat := uint(libghostty.header_version_patch)
	assert libghostty.library_version_compatible(maj, min, pat) // the same release
	assert libghostty.library_version_compatible(maj, min, pat + 1) // a newer patch
	assert libghostty.library_version_compatible(maj, min + 1, 0) // a newer minor
	assert !libghostty.library_version_compatible(maj + 1, 0, 0) // a new major
	if pat > 0 {
		assert !libghostty.library_version_compatible(maj, min, pat - 1) // older
	}
	if min > 0 {
		assert !libghostty.library_version_compatible(maj, min - 1, 99) // older minor
	}
	if maj > 0 {
		assert !libghostty.library_version_compatible(maj - 1, 99, 99) // older major
	}
}

fn test_loaded_library_passes_the_check() {
	libghostty.check_library_version()!
}

// header_version_from_parts builds "major.minor.patch" from the header
// version constants.
fn header_version_from_parts() string {
	major := libghostty.header_version_major
	minor := libghostty.header_version_minor
	patch := libghostty.header_version_patch
	return '${major}.${minor}.${patch}'
}
