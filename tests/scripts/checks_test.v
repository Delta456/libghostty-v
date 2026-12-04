module main

// Tests of the checks in scripts/ that `make vet`, `make api-check` and
// `make doc-samples` run. Each case copies the parts of the repository a check
// reads into a scratch tree, plants one fault there, and runs the built check
// from `<tree>/build/tools/`, where it takes that tree as the repository. The
// real checkout is never changed.
import os
import crypto.rand

const repo = os.dir(os.dir(os.dir(@FILE)))
// work holds the scratch trees and any check this test had to build itself.
const work = make_work_dir()

// Tree is a scratch copy of the repository for one case.
struct Tree {
	root string
}

// Tree.new copies src/, include/, pty/, host/, scripts/, README.md and v.mod
// into a new tree, links the built libghostty-vt, and installs the named checks.
fn Tree.new(name string, checks []string) Tree {
	root := os.join_path(work, name)
	os.mkdir_all(os.join_path(root, 'build', 'tools')) or { panic(err) }
	for dir in ['src', 'include', 'pty', 'host', 'scripts'] {
		os.cp_all(os.join_path(repo, dir), os.join_path(root, dir), false) or { panic(err) }
	}
	for file in ['README.md', 'v.mod'] {
		os.cp(os.join_path(repo, file), os.join_path(root, file)) or { panic(err) }
	}
	os.symlink(os.join_path(repo, 'build', 'ghostty-vt'), os.join_path(root, 'build', 'ghostty-vt')) or {
		panic(err)
	}
	for check in checks {
		bin := os.join_path(root, 'build', 'tools', check)
		os.cp(built_check(check), bin) or { panic(err) }
		os.chmod(bin, 0o755) or { panic(err) }
	}
	return Tree{root}
}

// replace changes the one occurrence of `old` in the tree's file `rel` to `new`.
fn (t Tree) replace(rel string, old string, new string) {
	path := os.join_path(t.root, rel)
	text := os.read_file(path) or { panic(err) }
	assert text.count(old) == 1, '${rel}: want one `${old}`, found ${text.count(old)}'
	os.write_file(path, text.replace(old, new)) or { panic(err) }
}

// append adds `text` to the end of the tree's file `rel`.
fn (t Tree) append(rel string, text string) {
	path := os.join_path(t.root, rel)
	os.write_file(path, (os.read_file(path) or { panic(err) }) + text) or { panic(err) }
}

// run runs a check installed in the tree with `args` and returns its exit
// status and its output, standard error included.
fn (t Tree) run(check string, args ...string) (int, string) {
	res := exec_merged([os.join_path(t.root, 'build', 'tools', check), ...args])
	return res.exit_code, res.output
}

fn test_api_check_passes_on_the_repository() {
	t := Tree.new('api_clean', ['api_check'])
	code, out := t.run('api_check', os.join_path(t.root, 'include'))
	assert code == 0, out
	assert out.contains('API coverage complete.')
}

fn test_api_check_reports_a_stale_and_a_missing_function() {
	t := Tree.new('api_stale', ['api_check'])
	t.replace('src/build_info.c.v', 'fn C.ghostty_build_info(', 'fn C.ghostty_build_infoz(')
	code, out := t.run('api_check', os.join_path(t.root, 'include'))
	assert code == 1, out
	assert out.contains('== missing (upstream, not bound) ==\nghostty_build_info\n'), out
	assert out.contains('== stale (bound, no longer upstream) ==\nghostty_build_infoz'), out
}

fn test_api_check_reads_the_tree_include_by_default() {
	t := Tree.new('api_default', ['api_check'])
	t.append('include/ghostty/vt/key/event.h', '\nGHOSTTY_API int ghostty_new_default(void);\n')
	for args in [[]string{}, ['']] {
		code, out := t.run('api_check', ...args)
		assert code == 1, '${args}: ${out}'
		assert out.contains('== missing (upstream, not bound) ==\nghostty_new_default\n'), out
		assert !out.contains('== stale'), out
	}
}

fn test_api_check_reports_only_a_stale_function() {
	t := Tree.new('api_only_stale', ['api_check'])
	t.append('src/color.c.v', '\nfn C.ghostty_zz_fake(a i32) i32\n')
	code, out := t.run('api_check', os.join_path(t.root, 'include'))
	assert code == 1, out
	assert out.contains('== stale (bound, no longer upstream) ==\nghostty_zz_fake'), out
	assert !out.contains('== missing'), out
}

// A binary outside `<root>/build/tools/`, or not named after its script, checks
// the checkout its script was compiled from (the clean repository), not the tree.
fn test_api_check_checks_its_own_tree_only_from_build_tools() {
	t := Tree.new('api_root', ['api_check'])
	t.append('src/color.c.v', '\nfn C.ghostty_zz_fake(a i32) i32\n')
	code, out := t.run('api_check')
	assert code == 1 && out.contains('ghostty_zz_fake'), out
	bin := os.join_path(t.root, 'build', 'tools', 'api_check')
	for rel in ['build/tools/other_name', 'build/notools/api_check', 'notbuild/tools/api_check'] {
		copy := os.join_path(t.root, rel)
		os.mkdir_all(os.dir(copy)) or { panic(err) }
		os.cp(bin, copy) or { panic(err) }
		os.chmod(copy, 0o755) or { panic(err) }
		res := exec_merged([copy])
		assert res.exit_code == 0 && res.output.contains('API coverage complete.'), '${rel}: ${res.output}'
	}
}

fn test_api_check_reads_declarations_not_comments_or_wasm() {
	t := Tree.new('api_new', ['api_check'])
	t.append('include/ghostty/vt/key/event.h', '\n/* GHOSTTY_API int ghostty_in_comment(void); */\n' +
		'// GHOSTTY_API int ghostty_in_line_comment(void);\nGHOSTTY_API int ghostty_new_one(void);\n')
	t.append('include/ghostty/vt/wasm.h', '\nGHOSTTY_API int ghostty_wasm_only(void);\n')
	code, out := t.run('api_check', os.join_path(t.root, 'include'))
	assert code == 1, out
	assert out.contains('== missing (upstream, not bound) ==\nghostty_new_one\n'), out
	assert !out.contains('== stale'), out
	for name in ['ghostty_in_comment', 'ghostty_in_line_comment', 'ghostty_wasm_only'] {
		assert !out.contains(name), out
	}
}

fn test_api_check_refuses_a_folder_without_headers() {
	t := Tree.new('api_nodir', ['api_check'])
	code, out := t.run('api_check', os.join_path(t.root, 'nonexistent'))
	assert code == 2, out
	assert out.contains('no headers at ')
}

fn test_abi_check_passes_on_the_repository() {
	t := Tree.new('abi_clean', ['abi_check'])
	code, out := t.run('abi_check')
	assert code == 0, out
	assert out.contains('ABI check passed.')
}

fn test_abi_check_reports_enum_differences() {
	t := Tree.new('abi_enum', ['abi_check'])
	t.replace('src/build_info.c.v', '\trelease_small = 2\n', '\trelease_small = 5\n')
	t.replace('src/build_info.c.v', '\trelease_fast  = 3\n', '\trelease_fast  = 3\n\textra = 9\n')
	code, out := t.run('abi_check')
	assert code == 1, out
	assert out.contains('ERROR: enum OptimizeMode.release_small = 5, but GhosttyOptimizeMode.'), out
	assert out.contains('ERROR: enum OptimizeMode.extra: no such member in GhosttyOptimizeMode'), out
}

fn test_abi_check_reports_flag_order_and_field_size() {
	t := Tree.new('abi_flag', ['abi_check'])
	t.replace('src/mods.c.v', '\tshift      // Shift is pressed.\n\tctrl       // Control is pressed.\n',
		'\tctrl       // Control is pressed.\n\tshift      // Shift is pressed.\n')
	t.replace('src/color.c.v', 'struct C.GhosttyColorRgb {\npub mut:\n\tr u8\n',
		'struct C.GhosttyColorRgb {\npub mut:\n\tr u16\n')
	code, out := t.run('abi_check')
	assert code == 1, out
	assert out.contains('ERROR: flag enum Mods.ctrl is bit 0 (= 1), but GHOSTTY_MODS_CTRL = 2'), out
	assert out.contains('ERROR: struct C.GhosttyColorRgb.r: V `u16` is 2 bytes, C is 1 (u8)'), out
}

fn test_layout_check_reports_and_fixes_a_misplaced_item() {
	t := Tree.new('layout', ['layout_check'])
	file := os.join_path(t.root, 'fixture.v')
	os.write_file(file, 'module main\n\nfn helper() {}\n\n// Box is a type.\nstruct Box {}\n\n' +
		'// open is a method.\nfn (b Box) open() {}\n') or { panic(err) }
	code, out := t.run('layout_check', file)
	assert code == 1, out
	assert out == 'fixture.v:3: public function (belongs after the type sections) is out of place: ' +
		'fn helper()\n', out
	code2, out2 := t.run('layout_check', '--fix', file)
	assert code2 == 0 && out2.contains('reordered'), out2
	assert os.read_file(file)! == 'module main\n\n// Box is a type.\nstruct Box {}\n\n' +
		'// open is a method.\nfn (b Box) open() {}\n\nfn helper() {}\n'
	code3, out3 := t.run('layout_check', file)
	assert code3 == 0 && out3 == '', out3
}

fn test_layout_check_skips_files_it_cannot_parse_and_scripts() {
	t := Tree.new('layout_skip', ['layout_check'])
	broken := os.join_path(t.root, 'broken.v')
	os.write_file(broken, 'module main\n\nfn f( {\n') or { panic(err) }
	code, out := t.run('layout_check', broken)
	assert code == 1 && out.contains('broken.v: not checked: '), out
	script := os.join_path(t.root, 'script.vsh')
	os.write_file(script, 'fn helper() {}\n\nprintln(1)\n\nstruct Late {}\n') or { panic(err) }
	code2, out2 := t.run('layout_check', script)
	assert code2 == 0 && out2 == '', out2
}

fn test_terminal_guard_check_passes_on_the_repository() {
	t := Tree.new('guard_clean', ['terminal_guard_check'])
	code, out := t.run('terminal_guard_check')
	assert code == 0 && out == '', out
}

fn test_terminal_guard_check_reports_a_missing_guard() {
	t := Tree.new('guard_missing', ['terminal_guard_check'])
	t.replace('src/terminal.c.v', "\tt.check_idle('Terminal.scroll_viewport')!\n",
		"\t// check_idle('Terminal.scroll_viewport') in a comment is no guard\n")
	code, out := t.run('terminal_guard_check')
	assert code == 1, out
	assert out.contains('ghostty_terminal_scroll_viewport (change) is called in ' +
		'`fn (mut t Terminal) scroll_viewport'), out
}

fn test_terminal_guard_check_takes_an_exemption_comment() {
	t := Tree.new('guard_exempt', ['terminal_guard_check'])
	// Above the function, not directly above the call: it does not count.
	t.replace('src/terminal.c.v', "\tt.check_idle('Terminal.scroll_viewport')!\n", '')
	t.replace('src/terminal.c.v', 'fn (mut t Terminal) scroll_viewport(',
		'// terminal-guard: a test exemption\nfn (mut t Terminal) scroll_viewport(')
	code, out := t.run('terminal_guard_check')
	assert code == 1 && out.contains('ghostty_terminal_scroll_viewport (change)'), out
	t.replace('src/terminal.c.v', '\tcheck(C.ghostty_terminal_scroll_viewport(',
		'\t// The view moves.\n\t// terminal-guard: a test exemption\n' +
			'\tcheck(C.ghostty_terminal_scroll_viewport(')
	code2, out2 := t.run('terminal_guard_check')
	assert code2 == 0 && out2 == '', out2
}

fn test_terminal_guard_check_requires_every_c_function_classified() {
	t := Tree.new('guard_table', ['terminal_guard_check'])
	t.append('src/color.c.v', '\nfn C.ghostty_zz_new(a i32) i32\n')
	t.replace('scripts/terminal_calls.txt', 'ghostty_terminal_scroll_viewport change',
		'ghostty_terminal_scroll_viewport changes')
	code, out := t.run('terminal_guard_check')
	assert code == 1, out
	assert out.contains('ghostty_zz_new: declared in src/ but not classified'), out
	assert out.contains('terminal_calls.txt:'), out
	assert out.contains('want "<function> <class>"'), out
}

fn test_doc_samples_passes_and_reports_a_broken_sample() {
	t := Tree.new('samples', ['doc_samples'])
	mods := os.join_path(work, 'samples_mods')
	os.mkdir_all(mods) or { panic(err) }
	os.symlink(t.root, os.join_path(mods, 'libghostty')) or { panic(err) }
	vpath := '${mods}|@vlib|@vmodules'
	code, out := t.run('doc_samples', vpath)
	assert code == 0 && out.contains('doc samples: '), out
	t.append('README.md', '\n```v\nn := 1\nundefined_name(n)\n```\n')
	t.append('src/color.c.v', '\n// sample_holder shows a broken doc comment sample:\n// ```v\n' +
		'// fn main() {\n//     println(no_such_value)\n// }\n// ```\nfn sample_holder() {}\n')
	// A README in a folder between the first and the last one listed, and one a
	// level down.
	t.append('host/README.md', '\n```v\nundefined_in_host()\n```\n')
	t.append('host/system_clipboard/README.md', '\n```v\nundefined_in_clipboard()\n```\n')
	code2, out2 := t.run('doc_samples', vpath)
	assert code2 == 1, out2
	assert out2.contains('README.md:'), out2
	assert out2.contains('sample line 2: ') && out2.contains('undefined_name'), out2
	assert out2.contains('host/README.md:') && out2.contains('undefined_in_host'), out2
	assert out2.contains('host/system_clipboard/README.md:')
		&& out2.contains('undefined_in_clipboard'), out2
	assert out2.contains('src/color.c.v:'), out2
	assert out2.contains('no_such_value'), out2
}

// On GitHub the checkout is `…/libghostty-v/libghostty-v`. V's `os.glob`
// returns the parent folder too for such a path, which the checks then failed
// to read. The checks read only the `.v` files of src/: a file with another
// ending stays unread.
fn test_checks_run_in_a_path_that_repeats_a_folder_name() {
	t := Tree.new(os.join_path('repeat', 'repeat'), ['abi_check', 'doc_samples'])
	os.write_file(os.join_path(t.root, 'src', 'notes.txt'), 'pub struct NotAType {}\n') or {
		panic(err)
	}
	code, out := t.run('abi_check')
	assert code == 0 && out.contains('ABI check passed.'), out
	mods := os.join_path(work, 'repeat_mods')
	os.mkdir_all(mods) or { panic(err) }
	os.symlink(t.root, os.join_path(mods, 'libghostty')) or { panic(err) }
	code2, out2 := t.run('doc_samples', '${mods}|@vlib|@vmodules')
	assert code2 == 0 && out2.contains('doc samples: '), out2
}

// make_work_dir makes the folder the scratch trees go in, inside V's own
// temporary folder, which belongs to this user.
fn make_work_dir() string {
	dir := os.join_path(os.vtmp_dir(), 'checks_test-${rand.bytes(8) or { panic(err) }.hex()}')
	os.mkdir_all(dir) or { panic(err) }
	return dir
}

// built_check gives a binary of the check `name`: the one `make` built into
// build/tools/ when it is newer than its script and the `release` module, else
// one this test builds into its own folder.
fn built_check(name string) string {
	script := os.join_path(repo, 'scripts', '${name}.vsh')
	made := os.join_path(repo, 'build', 'tools', name)
	sources := [script, os.join_path(repo, 'scripts', 'release', 'release.v')]
	if os.is_file(made) && sources.all(os.file_last_mod_unix(it) <= os.file_last_mod_unix(made)) {
		return made
	}
	own := os.join_path(work, 'tools', name)
	if !os.is_file(own) {
		os.mkdir_all(os.dir(own)) or { panic(err) }
		res := exec_merged([@VEXE, '-skip-running', '-o', own, script])
		assert res.exit_code == 0, res.output
	}
	return own
}

// exec_merged runs `args` (no shell reads them) with standard error sent to
// standard output, and returns the result.
fn exec_merged(args []string) os.Result {
	return os.exec(['/bin/sh', '-c', 'exec "\$0" "\$@" 2>&1', ...args])
}

fn testsuite_end() {
	os.rmdir_all(work) or {}
}
