module libghostty

fn C.ghostty_version() &char

// Header version (`version.h`).
//
// The version of the libghostty-vt headers these bindings were written
// against. These are fixed at compile time. `version()` and
// `get_build_info()` report the library that is actually loaded, which can
// differ when linking the shared library.
//
// A program works with any library of the same major version that is at
// least as new as the headers. An older library may be missing functions
// that newer headers declare.
//
// These always hold the number of the release, even in a development build.
// For example, a development build before 1.1.0 reports "1.1.0" here while
// `version()` returns the full "1.1.0-dev+abc1234".

// header_version_major is the major version of the headers
// (`GHOSTTY_VT_VERSION_MAJOR`).
pub const header_version_major = 1

// header_version_minor is the minor version of the headers
// (`GHOSTTY_VT_VERSION_MINOR`).
pub const header_version_minor = 0

// header_version_patch is the patch version of the headers
// (`GHOSTTY_VT_VERSION_PATCH`).
pub const header_version_patch = 2

// header_version is the version of the headers as a string, such as
// "1.0.0" (`GHOSTTY_VT_VERSION`). It never has a pre-release or build
// suffix such as "-dev".
pub const header_version = '1.0.2'

// version returns the full version of the loaded library, such as
// "1.1.0-dev+9a018f5cc". It is the same text as
// `BuildInfo.version_string`, but needs no query and cannot fail.
//
// Compare it with `header_version` to see what these bindings were written
// against. The two can differ when linking the shared library: every 1.x
// release uses the same shared library name, so the system can load an
// older 1.x library than the one the bindings expect.
pub fn version() string {
	return unsafe { cstring_to_vstring(C.ghostty_version()) }
}

// version_at_least reports whether the headers are at least `major.minor.patch`
// (`GHOSTTY_VT_VERSION_AT_LEAST`).
pub fn version_at_least(major int, minor int, patch int) bool {
	return header_version_major > major
		|| (header_version_major == major && (header_version_minor > minor
			|| (header_version_minor == minor && header_version_patch >= patch)))
}

// check_library_version fails unless the loaded library can be used with
// these bindings: the same major version as the headers, and at least as
// new (an older library may lack functions, options or data keys the
// bindings use). It runs automatically at program start; call it yourself
// to report the problem differently.
pub fn check_library_version() ! {
	major := build_info_uint(.version_major)!
	minor := build_info_uint(.version_minor)!
	patch := build_info_uint(.version_patch)!
	if !library_version_compatible(major, minor, patch) {
		return error('libghostty: these bindings need libghostty-vt ${header_version_major}.x, ${header_version} or newer, but the loaded library is ${version()}')
	}
}

// library_version_compatible applies the rule of `check_library_version`.
fn library_version_compatible(major uint, minor uint, patch uint) bool {
	if major != header_version_major {
		return false
	}
	if minor != header_version_minor {
		return minor > header_version_minor
	}
	return patch >= header_version_patch
}

// init checks the loaded library before the program starts using it: a
// mismatched library fails here with a clear message, not later with
// wrong results or errors deep inside some call.
fn init() {
	check_library_version() or {
		eprintln(err.msg())
		exit(1)
	}
}
