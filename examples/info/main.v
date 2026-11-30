// info: which libghostty-vt the program loaded and how it was built, plus a
// short look at the C ABI description that binding generators read. The
// values depend on your build.
//
// ```sh
// make run-info
// ```
module main

import x.json2
import libghostty

// ABI is the part of `type_json` this example reads: each C type by name.
struct ABI {
	types map[string]CType
}

// CType is one C type; this example only reads its size in bytes.
struct CType {
	size int
}

fn main() {
	versions()
	build()!
	abi()!
}

// versions: the bindings work with a library of the same major version
// that is at least as new as their headers.
fn versions() {
	println('1. Versions')
	println('  loaded library:   ${libghostty.version()}')
	println('  bindings headers: ${libghostty.header_version}')
	// Already checked at program start; calling it again just reports.
	libghostty.check_library_version() or {
		println('  compatible:       no (${err})')
		return
	}
	println('  compatible:       yes')
}

// build: how the library was compiled, and which optional features it has.
fn build() ! {
	println('\n2. Build')
	b := libghostty.get_build_info()!
	println('  version ${b.version_major}.${b.version_minor}.${b.version_patch}')
	if b.version_pre != '' {
		println('  pre-release: ${b.version_pre}')
	}
	if b.version_build != '' {
		println('  build: ${b.version_build}')
	}
	println('  optimize mode: ${b.optimize}')
	features := {
		'SIMD':              b.simd
		'Kitty graphics':    b.kitty_graphics
		'tmux control mode': b.tmux_control_mode
		'snapshots':         b.feature_snapshot
		'formatter':         b.feature_formatter
		'selection':         b.feature_selection
		'search':            b.feature_search
		'render state':      b.feature_render_state
		'input encoding':    b.feature_input_encode
		'color utilities':   b.feature_color
		'grid refs':         b.feature_grid_introspection
		'glyph protocol':    b.feature_glyph_protocol
	}
	for name, on in features {
		yes_no := if on { 'yes' } else { 'no' }
		println('  ${name:-18} ${yes_no}')
	}
}

// abi: `type_json` describes every C type of the library as JSON, so other
// languages can generate bindings without parsing the headers.
fn abi() ! {
	println('\n3. C ABI description (type_json)')
	text := libghostty.type_json()
	desc := json2.decode[ABI](text)!
	println('  ${text.len} bytes of JSON describing ${desc.types.len} types')
	scrollbar := desc.types['GhosttyTerminalScrollbar'] or { return error('no scrollbar type') }
	println('  for example, GhosttyTerminalScrollbar is ${scrollbar.size} bytes')
}
