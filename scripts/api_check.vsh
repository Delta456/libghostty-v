#!/usr/bin/env -S v run

// Compare the C API declared by the libghostty-vt headers against the
// `fn C.ghostty_*` declarations in these bindings.
//
// Usage: v run scripts/api_check.vsh [INCLUDE_DIR]
//   INCLUDE_DIR defaults to the module's include/ (the headers it compiles
//   against).
//
// Prints functions that exist upstream but are not bound ("missing") and
// functions the bindings declare that no longer exist upstream ("stale").
// Exits non-zero if anything is stale or missing (excluding wasm-only APIs).
import arrays
import os
import regex

// root is the checkout to check, found when the program starts (see find_root).
const root = find_root()

fn main() {
	include_dir := if os.args.len > 1 && os.args[1] != '' {
		os.args[1]
	} else {
		root + '/include'
	}
	headers_dir := os.join_path(include_dir, 'ghostty', 'vt')
	if !os.is_dir(headers_dir) {
		eprintln('no headers at ${headers_dir}')
		exit(2)
	}
	upstream := upstream_functions(headers_dir)!
	bound := bound_functions()!
	missing := upstream.filter(it !in bound)
	stale := bound.filter(it !in upstream)
	println('upstream functions: ${upstream.len}   bound: ${bound.len}')
	if missing.len > 0 {
		println('\n== missing (upstream, not bound) ==\n${missing.join('\n')}')
	}
	if stale.len > 0 {
		println('\n== stale (bound, no longer upstream) ==\n${stale.join('\n')}')
	}
	if missing.len + stale.len > 0 {
		exit(1)
	}
	println('API coverage complete.')
}

// find_root returns the checkout that holds this checker. `make` builds it into
// `<root>/build/tools/`, and since `@FILE` is fixed when it is compiled, a binary in a
// copied checkout would read the old one: so a binary there checks the checkout around
// it, and anything else (`v run`) the one this script is in.
fn find_root() string {
	exe := os.executable()
	name := os.file_name(@FILE).all_before_last('.')
	tools := os.dir(exe)
	if os.file_name(exe) == name && os.file_name(tools) == 'tools'
		&& os.file_name(os.dir(tools)) == 'build' {
		return os.dir(os.dir(tools))
	}
	return os.dir(os.dir(os.real_path(@FILE)))
}

// upstream_functions returns the sorted names of the GHOSTTY_API functions in the
// headers under `headers_dir`, leaving out the wasm-only helpers.
fn upstream_functions(headers_dir string) ![]string {
	mut text := ''
	for path in os.walk_ext(headers_dir, '.h') {
		if os.base(path) != 'wasm.h' {
			text += os.read_file(path)!
		}
	}
	// Strip comments first, so example code in doc comments isn't mistaken for API.
	mut block_comment := regex.regex_opt(r'/\*[^*]*\*+([^/*][^*]*\*+)*/')!
	text = block_comment.replace(text, '')
	code := text.split_into_lines().map(it.all_before('//')).join(' ')
	// A declaration runs from GHOSTTY_API to its first `(`, which follows the name.
	mut declaration := regex.regex_opt(r'GHOSTTY_API[^;(]*\(')!
	mut name := regex.regex_opt(r'ghostty_[a-z0-9_]+ *\($')!
	mut names := []string{}
	for decl in declaration.find_all_str(code) {
		for found in name.find_all_str(decl) {
			names << found.trim_right(' (')
		}
	}
	return arrays.distinct(names).sorted()
}

// bound_functions returns the sorted names of the `fn C.ghostty_xxx(` declarations
// in src/.
fn bound_functions() ![]string {
	mut c_fn := regex.regex_opt(r'^fn C\.ghostty_[a-z0-9_]+\(')!
	mut names := []string{}
	for path in os.walk_ext(os.join_path(root, 'src'), '.v') {
		for line in os.read_lines(path)! {
			if c_fn.matches_string(line) {
				names << line.all_after('fn C.').all_before('(')
			}
		}
	}
	return arrays.distinct(names).sorted()
}
