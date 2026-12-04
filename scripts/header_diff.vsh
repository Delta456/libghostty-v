#!/usr/bin/env -S v run

// Show how the libghostty-vt C headers changed between two releases.
//
// Usage: v run scripts/header_diff.vsh OLD_VERSION [NEW_VERSION]
//   NEW_VERSION defaults to the release in ghostty.pin, e.g.
//   v run scripts/header_diff.vsh 1.0.1        # 1.0.1 -> pinned
//   v run scripts/header_diff.vsh 1.0.1 1.0.2
// Downloads (once, into build/dl) and verifies the source tarballs.
//
// Exits with 0 once the diff is shown (whether or not the headers changed),
// with tar's exit status if it can't unpack a tarball, and with 1 on any
// other error.
import os
import release

const usage = 'usage: header_diff.vsh OLD_VERSION [NEW_VERSION]'

fn main() {
	old := os.args[1] or { '' }
	if old == '' {
		fail(usage)
	}
	new := os.args[2] or { release.pin()['GHOSTTY_VERSION'] }
	versions := [old, new]
	mut tarballs := []string{}
	for version in versions {
		tarballs << release.tarball(version) or { fail(err.msg()) }
	}

	// Unpack both into a fresh private folder, and diff there so that paths are short.
	tmp := release.private_temp_dir('header_diff') or { fail('!! ${err}') }
	os.chdir(tmp) or { panic(err) }
	mut code := 0
	for i, version in versions {
		code = release.run(['tar', '-xzf', tarballs[i], 'libghostty-vt-${version}/include'])
		if code != 0 {
			break
		}
	}
	if code == 0 {
		// diff exits with 1 when the headers differ, which is no error here.
		release.run(['diff', '-ru', 'libghostty-vt-${old}/include/ghostty',
			'libghostty-vt-${new}/include/ghostty'])
	}
	os.rmdir_all(tmp) or {}
	exit(code)
}

// fail prints `msg` and exits with 1.
@[noreturn]
fn fail(msg string) {
	eprintln(msg)
	exit(1)
}
