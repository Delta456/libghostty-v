// Module release is what the scripts in scripts/ share to work with libghostty-vt
// releases (`import release`): reading ghostty.pin, downloading release files
// into build/dl, checking them against the release's signed SHA256SUMS, and
// running commands. Error messages start with `!!` and are meant to be printed
// as they are before the script exits.
module release

import crypto.rand
import crypto.sha256
import os
import time

// minisign_key is the key that signs libghostty-vt (and Ghostty) releases, from
// https://lib.ghostty.org/vt/installing.html.
pub const minisign_key = 'RWQlAjJC23149WL2sEpT/l0QKy7hMIFhYdQOFy0Z7z7PbneUgvlsnYcV'

const root_dir = os.dir(os.dir(os.dir(os.real_path(@FILE))))
const dl_dir = os.join_path(root_dir, 'build', 'dl')

// pin returns the settings in ghostty.pin (GHOSTTY_VERSION, GHOSTTY_SHA256, ...).
// A setting is a `NAME=value` line whose NAME has only capitals, digits and `_`;
// the value may be quoted, and loses its surrounding spaces and quotes. Every
// other line is a comment.
pub fn pin() map[string]string {
	mut settings := map[string]string{}
	lines := os.read_lines(os.join_path(root_dir, 'ghostty.pin')) or { panic(err) }
	for line in lines {
		name := line.all_before('=')
		if line.contains('=') && is_setting_name(name) {
			settings[name] = line.all_after('=').trim_space().trim('"\'')
		}
	}
	return settings
}

// url returns the download folder of a libghostty-vt release.
pub fn url(version string) string {
	return 'https://release.files.ghostty.org/libghostty-vt/${version}'
}

// sums downloads the release's SHA256SUMS into build/dl, once, and returns its
// path. Its signature is checked when minisign is installed; otherwise a warning
// says how to check it by hand.
pub fn sums(version string) !string {
	path := os.join_path(dl_dir, 'SHA256SUMS-${version}')
	signature := '${path}.minisig'
	if !os.is_file(path) {
		if download('${url(version)}/SHA256SUMS', path) != 0 {
			return error('!! no libghostty-vt release ${version}')
		}
		// Straight to its name: a missing or partial signature fails verification
		// just like a forged one.
		run(['curl', '-fsSL', '-o', signature, '${url(version)}/SHA256SUMS.minisig'])
	}
	if !os.exists_in_system_path('minisign') {
		eprintln('!! minisign not installed: ' +
			'the SHA256SUMS signature of ${version} was not checked.')
		eprintln('!!   check it with: minisign -V -P ${minisign_key} -m ${path} -x ${signature}')
		return path
	}
	result := os.exec(['minisign', '-Vq', '-P', minisign_key, '-m', path, '-x', signature])
	eprint(result.output)
	if result.exit_code != 0 {
		os.rm(path) or {}
		os.rm(signature) or {}
		return error('!! SHA256SUMS of ${version}: bad signature')
	}
	eprintln('>> SHA256SUMS of ${version}: signature OK')
	return path
}

// sum returns the SHA-256 that the SHA256SUMS file `sums` lists for `file`, or ''
// unless it lists `file` exactly once.
pub fn sum(sums string, file string) string {
	lines := os.read_lines(sums) or { [] }
	mut found := []string{}
	for line in lines {
		fields := line.fields()
		if fields.len > 1 && fields[1] == file {
			found << fields[0]
		}
	}
	return if found.len == 1 { found[0] } else { '' }
}

// tarball downloads the source tarball of a release into build/dl, once, checks
// it against the release's SHA256SUMS, and returns its path.
pub fn tarball(version string) !string {
	name := 'libghostty-vt-${version}.tar.gz'
	want := sum(sums(version)!, name)
	file := os.join_path(dl_dir, name)
	if !os.is_file(file) {
		// A failed download leaves no file, which the check below rejects.
		download('${url(version)}/${name}', file)
	}
	if want == '' || (sha256_of(file) or { '' }) != want {
		os.rm(file) or {}
		return error('!! ${name} does not match its SHA256SUMS')
	}
	return file
}

// download fetches `url` into `file` and returns curl's exit status. curl writes
// `file`.part, which becomes `file` only once complete, so a failed download
// leaves nothing at `file`.
pub fn download(url string, file string) int {
	os.mkdir_all(os.dir(file)) or { panic(err) }
	part := '${file}.part'
	code := run(['curl', '-fsSL', '-o', part, url])
	if code == 0 {
		os.rename(part, file) or { panic(err) }
	}
	return code
}

// sha256_of returns the hex SHA-256 of a file, read in blocks.
pub fn sha256_of(path string) !string {
	mut f := os.open(path)!
	defer {
		f.close()
	}
	mut digest := sha256.new()
	mut buf := []u8{len: 1 << 20}
	for {
		n := f.read(mut buf) or {
			if err is os.Eof {
				break
			}
			return err
		}
		digest.write(buf[..n])!
	}
	return digest.sum([]).hex()
}

// capture runs a command and returns its exit status and standard output. Its
// standard error goes to ours.
pub fn capture(args []string) (int, string) {
	mut p := os.new_process(args[0])
	p.set_args(args[1..])
	p.set_redirect_stdio()
	p.run()
	$if !windows {
		// The command gets no input: close its standard input, so that a read
		// there ends at once instead of waiting forever.
		os.fd_close(p.stdio_fd[0])
		p.stdio_fd[0] = -1
	}
	defer {
		p.close()
	}
	// Read both pipes in turn: a command that fills one while we wait on the
	// other would never finish.
	mut out := ''
	for {
		alive := p.is_alive()
		mut got := false
		if s := p.pipe_read(.stdout) {
			out += s
			got = true
		}
		if s := p.pipe_read(.stderr) {
			eprint(s)
			got = true
		}
		if !got {
			if !alive {
				break
			}
			time.sleep(5 * time.millisecond)
		}
	}
	p.wait()
	return p.code, out
}

// run runs a command with our standard input, output and error, and returns its
// exit status: 127, after a message, if there is no such command.
pub fn run(args []string) int {
	if !os.exists_in_system_path(args[0]) {
		eprintln('${args[0]}: command not found')
		return 127
	}
	return os.system_args(args)
}

// private_temp_dir makes a new folder in the temporary folder that only this
// user can enter, and returns its path. The name has a random part and the
// folder must not exist yet, so nothing another account put there first is used.
pub fn private_temp_dir(name string) !string {
	path := os.join_path(os.temp_dir(), '${name}-${rand.bytes(8)!.hex()}')
	os.mkdir(path, mode: 0o700)!
	return path
}

// files_in returns the sorted paths of the entries of `dir` (not of its
// subfolders) whose names end in `ext`. The scripts use it instead of
// `os.glob`, which also returns a parent folder when two folders in a row of
// the path have the same name (`…/libghostty-v/libghostty-v`, as on CI).
pub fn files_in(dir string, ext string) ![]string {
	return os.ls(dir)!.filter(it.ends_with(ext)).sorted().map(os.join_path(dir, it))
}

// is_setting_name reports whether `name` can name a setting in ghostty.pin.
fn is_setting_name(name string) bool {
	return name != '' && name.bytes().all(it.is_capital() || it.is_digit() || it == `_`)
}
