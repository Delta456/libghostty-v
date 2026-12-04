#!/usr/bin/env -S v run

// Build libghostty-vt from the release pinned in ghostty.pin.
//
// Usage: v run scripts/build_libghostty.vsh [PREFIX]
//
//   PREFIX            install prefix (default: $GHOSTTY_PREFIX or ./build/ghostty-vt)
//   ZIG               zig executable; if unset, a zig on PATH with the pinned
//                     major.minor is used, else the pinned Zig is downloaded
//                     into ./build/zig-<target>-<version>
//   GHOSTTY_CPU       target CPU (default: baseline, so programs that link the
//                     library run on any CPU of the architecture; `native` is
//                     faster but only for this machine and newer ones)
//   GHOSTTY_OPTIMIZE  Zig optimize mode (default: ReleaseFast)
//   GHOSTTY_SRC       build this Ghostty checkout instead of the pinned release
//                     (for trying unreleased commits; needs network access for
//                     its Zig packages)
//   GHOSTTY_KEEP_BUILD_FILES=1  keep the unpacked sources and Zig's caches
//                     (several hundred MB) after a successful build
//
// The release's source and dependency tarballs are downloaded once into
// ./build/dl, checked against the SHA-256 sums in ghostty.pin, and built
// offline (`zig build --system`), as Ghostty's PACKAGING-LIBGHOSTTY.md
// describes. Only curl and tar are needed.
//
// With the default PREFIX the V module finds the library by itself. For any
// other PREFIX, point pkg-config at it:
//   export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
//
// Exits with 0 once the library is built (or already was), with the exit
// status of curl, tar or zig when one of them fails, and with 1 on any other
// error.
import os
import release

const root_dir = os.dir(os.dir(os.real_path(@FILE)))
const build_dir = os.join_path(root_dir, 'build')
const dl_dir = os.join_path(build_dir, 'dl')
const default_prefix = '${build_dir}/ghostty-vt'

// zig_minisign_key is the key that signs Zig's releases, from
// https://ziglang.org/download/.
const zig_minisign_key = 'RWSGOq2NVecA2UPNdBUZykf1CCb147pkmdtYxgb3Ti+JO/wCYvhbAb/U'

// zig_targets maps a host's `uname` system and machine to the target name in
// Zig's downloads.
const zig_targets = {
	'Linux-x86_64':  'x86_64-linux'
	'Linux-aarch64': 'aarch64-linux'
	'Darwin-x86_64': 'x86_64-macos'
	'Darwin-arm64':  'aarch64-macos'
	'FreeBSD-amd64': 'x86_64-freebsd'
}

fn main() {
	build() or {
		// An empty message means the failed command has already said why.
		if err.msg() != '' {
			eprintln(err.msg())
		}
		exit(err.code())
	}
}

// build builds and installs the library. Its error's code is the exit status.
fn build() ! {
	pin := release.pin()
	version := pin['GHOSTTY_VERSION']
	sums := '${pin['GHOSTTY_SHA256']} ${pin['GHOSTTY_DEPS_SHA256']}'
	// Absolute, since Zig runs inside the source folder.
	prefix := os.abs_path(first_non_empty(os.args[1] or { '' }, os.getenv('GHOSTTY_PREFIX'),
		default_prefix))
	cpu := first_non_empty(os.getenv('GHOSTTY_CPU'), 'baseline')
	optimize := first_non_empty(os.getenv('GHOSTTY_OPTIMIZE'), 'ReleaseFast')
	checkout := os.getenv('GHOSTTY_SRC')
	os.mkdir_all(build_dir) or { panic(err) }

	// The stamp says what PREFIX holds, so that the same build isn't done twice.
	stamp_file := '${prefix}/libghostty-v.stamp'
	mut stamp := '${version} ${sums} cpu=${cpu} optimize=${optimize}'
	if checkout != '' {
		stamp = 'src=${checkout} ${stamp}'
	}
	// A checkout can change under the same path, so it is always built.
	if checkout == '' && read_stamp(stamp_file) == stamp {
		println('>> libghostty-vt ${version} (cpu: ${cpu}) is already built in ${prefix}')
		return
	}

	zig := find_zig(pin['ZIG_VERSION'])!
	println('>> zig: ${zig} (${zig_version(zig)})')

	mut build_args := ['-Doptimize=${optimize}', '-Dcpu=${cpu}', '--prefix', prefix]
	src := if checkout != '' { checkout } else { '${build_dir}/libghostty-vt-${version}' }
	deps := '${build_dir}/libghostty-vt-${version}-deps'
	if checkout != '' {
		// A Git checkout builds the Ghostty app unless told to build the library.
		build_args << '-Demit-lib-vt'
		println('>> building the checkout ${src} (not the pinned release)')
	} else {
		tarball := 'libghostty-vt-${version}.tar.gz'
		deps_tarball := 'libghostty-vt-${version}-deps.tar.gz'
		fetch(version, tarball, pin['GHOSTTY_SHA256'])!
		fetch(version, deps_tarball, pin['GHOSTTY_DEPS_SHA256'])!
		// Unpack afresh whenever the pinned sums change.
		unpacked_stamp := '${src}/.libghostty-v-unpacked'
		if read_stamp(unpacked_stamp) != sums {
			os.rmdir_all(src) or {}
			os.rmdir_all(deps) or {}
			for name in [tarball, deps_tarball] {
				run_checked(['tar', '-xzf', '${dl_dir}/${name}', '-C', build_dir])!
			}
			os.write_file(unpacked_stamp, sums + '\n') or { panic(err) }
		}
		build_args << ['--system', deps]
	}

	println('>> building libghostty-vt ${version} (cpu: ${cpu}) -> ${prefix}')
	// Remove the previous build's headers, so a header a new release dropped
	// doesn't linger (only ours: PREFIX may be shared, like /usr/local).
	os.rmdir_all('${prefix}/include/ghostty') or {}
	// And the stamp, so a build that fails from here on isn't taken for a finished one.
	os.rm(stamp_file) or {}
	os.setenv('ZIG_GLOBAL_CACHE_DIR', '${build_dir}/zig-cache', true)
	os.setenv('ZIG_LOCAL_CACHE_DIR', '${build_dir}/zig-cache/local', true)
	cwd := os.getwd()
	os.chdir(src) or { panic(err) }
	run_checked([zig, 'build', ...build_args])!
	os.chdir(cwd) or { panic(err) }
	os.write_file(stamp_file, stamp + '\n') or { panic(err) }

	// The unpacked release and the caches are only needed to build again; the
	// tarballs stay in build/dl, so a later build re-creates them quickly.
	if checkout == '' && os.getenv('GHOSTTY_KEEP_BUILD_FILES') == '' {
		for dir in [src, deps, '${build_dir}/zig-cache'] {
			os.rmdir_all(dir) or {}
		}
	}
	pc_lines := os.read_lines('${prefix}/lib/pkgconfig/libghostty-vt.pc') or { [] }
	version_lines := pc_lines.filter(it.starts_with('Version'))
	println('>> done: ${version_lines.join('\n')}\n')
	if prefix == default_prefix {
		println('The libghostty V module finds this build automatically; nothing else to set up.')
	} else {
		println('To use this build, point pkg-config at it:')
		println('  export PKG_CONFIG_PATH="${prefix}/lib/pkgconfig"')
	}
}

// first_non_empty returns the first of `values` that isn't empty, or ''.
fn first_non_empty(values ...string) string {
	for value in values {
		if value != '' {
			return value
		}
	}
	return ''
}

// read_stamp returns a stamp file's line, or '' if there is none.
fn read_stamp(path string) string {
	return (os.read_file(path) or { '' }).trim_right('\n')
}

// find_zig returns the zig to build with: $ZIG if set, else a zig on PATH with
// the same major.minor as `version`, else Zig `version`, downloaded into build/
// unless it already is.
fn find_zig(version string) !string {
	zig := os.getenv('ZIG')
	if zig.contains('/') || zig.contains(os.path_separator) {
		// A path rather than a name on PATH: the build runs in another folder.
		return os.abs_path(zig)
	}
	if zig != '' {
		return zig
	}
	series := version.all_before_last('.') // 0.17.1 -> 0.17
	if os.exists_in_system_path('zig') && zig_version('zig').starts_with('${series}.') {
		return 'zig'
	}
	host := os.uname()
	target := zig_targets['${host.sysname}-${host.machine}'] or {
		return error_with_code('unsupported host; set ZIG=/path/to/zig-${version}', 1)
	}
	zig_dir := '${build_dir}/zig-${target}-${version}'
	if !os.is_executable('${zig_dir}/zig') {
		fetch_zig(target, version)!
		run_checked(['tar', '-xJf', '${dl_dir}/zig-${target}-${version}.tar.xz', '-C', build_dir])!
	}
	return '${zig_dir}/zig'
}

// zig_version returns what `zig version` prints.
fn zig_version(zig string) string {
	_, out := release.capture([zig, 'version'])
	return out.trim_right('\n')
}

// fetch_zig downloads the Zig tarball for `target` into build/dl and checks it
// against the SHA-256 in ziglang.org's release index, and against Zig's
// minisign signature when minisign is installed.
fn fetch_zig(target string, version string) ! {
	name := 'zig-${target}-${version}.tar.xz'
	url := 'https://ziglang.org/download/${version}/${name}'
	file := '${dl_dir}/${name}'
	part := '${file}.part'
	signature := '${file}.minisig'
	println('>> downloading Zig ${version} (${target})')
	os.mkdir_all(dl_dir)!
	code, index := release.capture(['curl', '-fsSL', 'https://ziglang.org/download/index.json'])
	if code != 0 {
		return error_with_code('', code)
	}
	want := index_shasum(index, url)
	if want == '' {
		msg := "!! Zig's release index has no ${name}; set ZIG=/path/to/zig-${version}"
		return error_with_code(msg, 1)
	}
	run_checked(['curl', '-fsSL', '-o', part, url])!
	if (release.sha256_of(part) or { '' }) != want {
		os.rm(part) or {}
		msg := "!! ${name} doesn't match the SHA-256 in Zig's release index; " +
			'it has been deleted'
		return error_with_code(msg, 1)
	}
	if os.exists_in_system_path('minisign') {
		run_checked(['curl', '-fsSL', '-o', signature, '${url}.minisig'])!
		verify := ['minisign', '-Vm', part, '-x', signature, '-P', zig_minisign_key, '-q']
		if release.run(verify) != 0 {
			os.rm(part) or {}
			os.rm(signature) or {}
			return error_with_code('!! bad signature on ${name}', 1)
		}
	}
	os.rename(part, file) or { panic(err) }
}

// index_shasum returns the SHA-256 that Zig's release index (index.json) gives
// for the tarball at `url`, or '' if it has none. The index puts every value on
// its own line, the tarball's "shasum" after its URL, so it is read line by line.
fn index_shasum(index string, url string) string {
	mut after_url := false
	for line in index.split('\n') {
		if line.contains('"${url}"') {
			after_url = true
		} else if after_url && line.contains('"shasum"') {
			// "shasum": "<hex>",
			return line.replace_each(['"', '', ',', '']).fields()[1] or { '' }
		}
	}
	return ''
}

// run_checked runs a command with our standard input, output and error. If it
// fails, the error's code is its exit status and the message is empty, since
// the command has printed its own.
fn run_checked(args []string) ! {
	code := release.run(args)
	if code != 0 {
		return error_with_code('', code)
	}
}

// fetch downloads `name` from the release into build/dl (once) and checks it
// against the pinned sum.
fn fetch(version string, name string, want string) ! {
	file := '${dl_dir}/${name}'
	if !os.is_file(file) {
		println('>> downloading ${name}')
		code := release.download('${release.url(version)}/${name}', file)
		if code != 0 {
			return error_with_code('', code)
		}
	}
	got := release.sha256_of(file) or { '' }
	if got != want {
		os.rm(file) or {}
		msg := '!! ${name}: SHA-256 is ${got}, ghostty.pin expects ${want}\n' +
			'!! the download was corrupted or tampered with; it has been deleted, ' +
			'run again to retry'
		return error_with_code(msg, 1)
	}
}
