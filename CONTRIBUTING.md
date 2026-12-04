# Contributing to libghostty-v

## Working from a checkout

```sh
git clone https://github.com/delta456/libghostty-v && cd libghostty-v
make lib                                   # build libghostty-vt (scripts/build_libghostty.vsh)
ln -s "$PWD" ~/.vmodules/libghostty        # optional: make `import libghostty` resolve here
```

The Makefile doesn't need the link: it points V at the checkout through a
link in `~/.cache/libghostty-v/vmodules-<checksum of the checkout's path>`,
one per checkout.

## Development

```sh
make lib          # build libghostty-vt from the pinned release (a no-op once built)
make test         # everything in tests/ (tcc)
make test-gcc     # the same with gcc
make test-dynamic # against the shared library
make api-check    # bound functions vs include/, ABI vs the library, include/ vs the build
make examples     # build every example; make run-encode-input runs one
make run-examples # build and run every example once (ghostling: make ghostling-smoke)
make vet          # V's linter and the file layout check; must print nothing
make doc-samples  # type-check the code samples in the READMEs and doc comments
make docs         # HTML API docs in build/docs (open index.html)
make check        # test, test-gcc, vet, doc-samples, api-check and run-examples: run before calling a change done
make clean        # remove build outputs (distclean also removes the library and Zig)
make readme-demo  # re-record the README's demo (docs/demo.svg) with examples/record
```

CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs `make
check`, `make test-dynamic`, `make ghostling-smoke` and `make docs` with V's
latest master on every push and pull request, and daily. The bindings must
compile with V master, so a failure there that no change of yours explains
usually means V changed.

Tests live in [`tests/`](tests/), grouped by area (`tests/terminal/`,
`tests/render/`, …), and use the module the way an application would.

[AGENTS.md](AGENTS.md) describes how the bindings are written: the C interop
rules for V 0.5, naming, error handling, file layout and the V compiler bugs
to avoid. Read it before changing a `.c.v` file.

## Updating libghostty

The bindings are pinned to one libghostty-vt release (`ghostty.pin`), and
`include/` holds that release's C headers. Releases are listed in the
[release notes](https://lib.ghostty.org/vt/release-notes.html); pin releases
only, never Ghostty's main branch.

```sh
v run scripts/update_libghostty.vsh 1.0.3   # the new version
```

This downloads the release's `SHA256SUMS` (checking its signature when
[minisign](https://jedisct1.github.io/minisign/) is installed), writes the
version, the tarball sums and the release's Zig version into `ghostty.pin`,
rebuilds the library, writes the C header diff to `build/header-diff.patch`,
copies the new headers into `include/`, and runs:

- `scripts/api_check.vsh`, which lists functions in `include/` that aren't
  bound yet ("missing") and bound functions that were removed ("stale").
- `scripts/abi_check.vsh` (`v run scripts/abi_check.vsh`), which compares every V enum and C struct
  declaration with libghostty's own machine-readable ABI description
  (`ghostty_type_json()`). It reports changed or new enum values, and struct
  fields whose size changed. `--keys` prints the value type of every get/set
  key, which is what out-parameters must match.
- `make test`, which catches changed behaviour. V compiles to C against the
  real headers, so changed signatures also show up as C compile errors.

Then edit the affected `src/<header>.c.v` files (file names match the
headers, so the diff tells you which files to touch). A good way to find the
changes is to diff [go-libghostty](https://tangled.org/mitchellh.com/go-libghostty)'s
update to the same release, port the Go changes, and re-run
`make api-check test`. Commit `ghostty.pin` and `include/` with the binding
changes, and update `header_version` in `src/version.c.v`.

`v run scripts/header_diff.vsh OLD [NEW]` shows the header changes between any two
releases. To try an unreleased Ghostty commit, build a Git checkout of it
instead of the pinned release:
`GHOSTTY_SRC=/path/to/ghostty v run scripts/build_libghostty.vsh`.
