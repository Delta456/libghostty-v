#!/usr/bin/env -S v run

// Move the bindings to a new libghostty-vt release.
//
// Usage: v run scripts/update_libghostty.vsh NEW_VERSION [ZIG_VERSION]
//   e.g. v run scripts/update_libghostty.vsh 1.0.3
//
// 1. downloads the release's SHA256SUMS (checking its minisign signature
//    when minisign is installed) and writes the version, the tarball sums
//    and the Zig version into ghostty.pin. ZIG_VERSION defaults to the
//    release's minimum_zig_version (build.zig.zon).
// 2. builds libghostty-vt from the new release (build/ghostty-vt)
// 3. writes the C header diff old..new to build/header-diff.patch and copies
//    the new headers into include/, which the module compiles against
// 4. runs the API coverage check (new/removed functions) and the ABI check
// 5. runs the test suite
//
// It never edits binding code: read the report, update the *.c.v files,
// then re-run `make api-check test`. Commit ghostty.pin and include/ with
// the binding changes.
//
// Exits with 0 when the bindings build and pass against the new release, and
// with 1 otherwise.
import os
import regex
import release

const root_dir = os.dir(os.dir(os.real_path(@FILE)))
const usage = 'usage: update_libghostty.vsh NEW_VERSION [ZIG_VERSION]'

fn main() {
	os.chdir(root_dir) or { panic(err) }
	new := os.args[1] or { '' }
	if new == '' {
		fail(usage)
	}
	old := release.pin()['GHOSTTY_VERSION']

	sums := release.sums(new) or { fail(err.msg()) }
	src_sum := release.sum(sums, 'libghostty-vt-${new}.tar.gz')
	deps_sum := release.sum(sums, 'libghostty-vt-${new}-deps.tar.gz')
	if src_sum == '' || deps_sum == '' {
		fail('!! SHA256SUMS of ${new} lists no source or dependency tarball')
	}
	mut zig := os.args[2] or { '' }
	if zig == '' {
		zig = minimum_zig_version(new)
	}
	update_pin({
		'GHOSTTY_VERSION':     new
		'GHOSTTY_SHA256':      src_sum
		'GHOSTTY_DEPS_SHA256': deps_sum
		'ZIG_VERSION':         zig
	})
	println('>> pin: ${old} -> ${new} (Zig ${zig})')

	prefix := '${root_dir}/build/ghostty-vt'
	if release.run([@VEXE, 'run', 'scripts/build_libghostty.vsh', prefix]) != 0 {
		// Part of the report on standard output, like its summary at the end.
		println('!! build failed (see above)')
		exit(1)
	}
	os.setenv('PKG_CONFIG_PATH', '${prefix}/lib/pkgconfig', true)

	_, patch := release.capture(['diff', '-ru', 'include/ghostty', '${prefix}/include/ghostty'])
	os.write_file('build/header-diff.patch', patch) or { panic(err) }
	println('>> header diff: build/header-diff.patch (${changed_lines(patch)} changed lines)')
	os.rmdir_all('include/ghostty') or {}
	os.cp_all('${prefix}/include/ghostty', 'include/ghostty', false) or { panic(err) }
	_, license := release.capture(['tar', '-xzf', 'build/dl/libghostty-vt-${new}.tar.gz',
		'libghostty-vt-${new}/LICENSE', '-O'])
	os.write_file('include/LICENSE', license) or { panic(err) }
	println('>> headers copied into include/')

	println('\n>> API coverage')
	// The summary reports the ABI check's failure as the API check's.
	mut api_status := release.run([@VEXE, 'run', 'scripts/api_check.vsh', 'include'])
	println('\n>> ABI (enum values, struct layouts)')
	if release.run([@VEXE, 'run', 'scripts/abi_check.vsh']) != 0 {
		api_status = 1
	}
	println('\n>> tests')
	test_status := release.run(['make', 'test'])

	println('')
	if api_status == 0 && test_status == 0 {
		println('OK: bindings build and pass against libghostty-vt ${new}')
	} else {
		println('Needs work: api_check=${api_status} tests=${test_status} — ' +
			'see above and build/header-diff.patch')
		exit(1)
	}
}

// fail prints `msg` and exits with 1.
@[noreturn]
fn fail(msg string) {
	eprintln(msg)
	exit(1)
}

// minimum_zig_version returns the minimum_zig_version in the build.zig.zon of
// release `version`, whose source tarball it downloads and checks.
fn minimum_zig_version(version string) string {
	tarball := release.tarball(version) or { fail(err.msg()) }
	_, zon := release.capture(['tar', '-xzf', tarball, 'libghostty-vt-${version}/build.zig.zon',
		'-O'])
	mut re := regex.regex_opt(r'minimum_zig_version *= *"([^"]+)"') or { panic(err) }
	start, _ := re.find(zon)
	if start < 0 {
		fail('!! no minimum_zig_version in build.zig.zon; pass ZIG_VERSION')
	}
	return re.get_group_by_id(zon, 0)
}

// update_pin sets the ghostty.pin settings named in `values`, keeping every
// other line as it is.
fn update_pin(values map[string]string) {
	mut lines := (os.read_file('ghostty.pin') or { panic(err) }).split('\n')
	for i, line in lines {
		name := line.all_before('=')
		if line.contains('=') && name in values {
			lines[i] = '${name}=${values[name]}'
		}
	}
	os.write_file('ghostty.pin', lines.join('\n')) or { panic(err) }
}

// changed_lines counts the lines that a unified diff removes or adds, leaving
// out its `---` and `+++` file headers.
fn changed_lines(patch string) int {
	mut count := 0
	for line in patch.split_into_lines() {
		if line.len > 1 && line[0] in [`-`, `+`] && line[1] !in [`-`, `+`] {
			count++
		}
	}
	return count
}
