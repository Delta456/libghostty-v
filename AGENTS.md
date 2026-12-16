# libghostty V bindings — contributor / agent guide

## Commands

- Build libghostty-vt (pinned in `ghostty.pin`): `make lib`
  (`scripts/build_libghostty.vsh`, into `build/ghostty-vt`, which the module
  finds by itself; a custom `PREFIX` needs `PKG_CONFIG_PATH`)
- Test: `make test` (also `make test-gcc` before finishing). `make check`
  runs everything CI runs except `test-dynamic`, `ghostling-smoke` and `docs`
  (`.github/workflows/ci.yml`). CI uses V's latest master, and the bindings
  must compile with it; a V change that breaks them is fixed here, or worked
  around and listed under "V compiler bugs to avoid". Tests need the
  module on V's path, which the Makefile sets up (a `libghostty` link in
  `~/.cache/libghostty-v/vmodules-<checksum>`, one per checkout, outside the
  repo so recursive tools don't loop).
- Format: `v fmt -w .`
- Lint: `make vet` must print nothing. It runs `v fmt -verify` (so the
  checks below read code in the layout `v fmt` writes), `v vet`,
  `scripts/layout_check.vsh`, which checks the file layout below, and
  `scripts/terminal_guard_check.vsh` (see Re-entrancy). Builds and tests must
  also be free of compiler notices/warnings. The checks in `scripts/` are V
  scripts (`v run scripts/<name>.vsh`), so working on the bindings needs no
  Python: V, a C compiler, make and the usual shell tools (curl, tar, diff).
  They read V code with V's own parser (`v.astquery`; `layout_check` also
  walks the raw `v.flat` tree), and `make` builds each once into
  `build/tools/`. These are compiler APIs that can
  change on V master: when `make vet` or `make api-check` fails to compile a
  check, update the script.
- Doc samples: `make doc-samples` (`scripts/doc_samples.vsh`, part of `make
  check`) type-checks every ```` ```v ```` block in the READMEs and doc
  comments (see Docs below).
- C headers: `include/` holds the headers of the release in `ghostty.pin`,
  and the module always compiles against them (only the library is looked
  up). `make headers` refreshes them from the pinned build;
  `update_libghostty.vsh` does it on a pin bump. Never edit them by hand.
- API coverage vs headers: `v run scripts/api_check.vsh include`; ABI (enum values,
  struct layouts) vs the real library: `v run scripts/abi_check.vsh`. `make
  api-check` runs both and checks that `include/` matches the built library.
- Header changes between releases: `v run scripts/header_diff.vsh OLD [NEW]`
  (versions, e.g. `1.0.1`; downloads and verifies the source tarballs)
- The library is built from the pinned release's signed source tarballs
  (`ghostty.pin`: version and SHA-256 sums), offline with `zig build
  --system`, for `-Dcpu=baseline`. Move to a new release with
  `v run scripts/update_libghostty.vsh VERSION`; `GHOSTTY_SRC=<checkout>` builds an
  unreleased commit instead.

## Layout

The package is one module, `libghostty`, whose files are in `src/` (`v.mod`
has `base_url: 'src'`; V doesn't allow comments inside `v.mod`). Files are
named after the C header they bind (`ghostty/vt/key/event.h` →
`src/key_event.c.v`, `ghostty/vt/terminal.h` → `src/terminal.c.v` plus
`terminal_opt`, `terminal_data`, `terminal_effect`, … for its parts).

Three optional modules sit next to `src/`, as folders V finds as submodules:

| Module | Folder | Contents |
| --- | --- | --- |
| `libghostty.pty` | `pty/` | pseudo-terminal process helper (C helper in `pty/pty_helper.h` does fork/exec); imports nothing |
| `libghostty.host` | `host/` | opt-in host hooks backed by V's stdlib (crypto.rand, log) and a PNG-only build of V's stb_image with a capped allocator (`host/png_decoder.c`) |
| `libghostty.host.system_clipboard` | `host/system_clipboard/` | OSC 52 / 5522 ↔ system clipboard (V `clipboard`, X11 on Linux), pluggable `Backend` |

`libghostty` never imports them, so programs that don't use them don't link
X11 or a PNG decoder. Their tests must not touch the real system clipboard
(use a fake `Backend`) and must not open windows. V doesn't find submodules
inside `src/`, so new optional modules also go next to it.

Rules:
- One namespace: names must be unique across `src/`, so where a bare name
  would be ambiguous it carries its area (`RenderCell`, `RenderRow`,
  `RenderStateConfig`, `TerminalConfig`, `RenderColors`) while the raw grid
  values keep the plain name (`Cell`, `Row`).
- Interop plumbing is private (`check`, `gstr`, `gbytes`, `encode_with_buf`,
  `take_alloc`, `with_writer`, `expect_no_value`, `present`, … in
  `result.c.v`, `types.c.v`, `allocator.c.v`, `io.c.v`; C linkage in
  `c.c.v`), so it isn't part of the API. Converters between value types and
  their C structs are methods: `c.to_v()` on the C struct, `v.to_c()` on the
  V type.
- Constructors are static methods on the type they create:
  `Terminal.new(cols: 80)`, `Formatter.new(t)`, `RenderState.new()`,
  `KeyEncoder.new()`, `Pty.start(argv)`, `SnapshotDecoder.from_bytes(data)`.
  No module-level `new_*` functions. Handle structs are `@[heap; noinit]`, so
  the constructor is the only way to get one.
- Bitmasks are `@[flag]` enums (`Mods`, `KittyKeyFlags`, `FormatterExtras`,
  `ImageLayerMask`, `Boundary`, `ChecksumFlags`): `mods: .ctrl | .shift`,
  `m.has(.alt)`. Only possible because each C mask uses contiguous bits from
  bit 0, in declaration order. Each has a `T.empty()` for "no flags" (V's
  built-in `T.zero()` isn't resolvable from other modules). Combinations are
  constants of the enum type (`kitty_key_all`, `formatter_extras_default`).
- C tagged unions become sum types: `StyleColor = DefaultColor | PaletteColor |
  ColorRGB`, `UnknownSequence = UnknownAPCSequence | UnknownOSCSequence`,
  `SGRAttribute = SGRReset | SGRToggle | SGRUnderline | SGRColor |
  SGRUnknown`. Keep the C tag enum private and convert by matching on the
  raw integer; a tag the bindings don't know is skipped, never mis-decoded.
- Users and tests write `import libghostty { Terminal, Formatter }` for
  types and `libghostty.point_active(0, 0)` for functions and constants.
  Inside function-type aliases, the optional modules qualify types
  (`?libghostty.SizeReportSize`): V resolves them in the scope of the file
  that uses the alias.
- Tests live in `tests/`, grouped by area (`tests/terminal/`, `tests/render/`,
  `tests/input/`, …) and named after the file they test:
  `src/formatter.c.v` → `tests/terminal/formatter_test.v`. Files that only
  make sense together share one, named after what they cover (`key_test.v`
  for `key_encoder` and `key_event`, `mode_test.v` for `modes` and
  `mode_report`). Every test file is
  `module main` and imports what it tests (`import libghostty`), so tests
  exercise the API the way users do. V lets test files call the module's
  private functions, but not read private struct fields; test behaviour,
  not fields. Examples: `examples/<name>/main.v`.

Each file is grouped by type, in this order (`make vet` checks it and
`v run scripts/layout_check.vsh --fix` reorders a file). Sections have no
`// --- …` divider comments; a type's doc comment starts its section:
1. raw C declarations for that header (`fn C.ghostty_*`, `struct C.Ghostty*`),
2. public enums, consts and value types that have no methods in the file,
3. one section per type with methods: the type, its public constants, its
   static methods (`T.new`), its public methods, then its private methods,
4. methods on types declared in another file of the module (`Terminal`
   methods outside `terminal.c.v`), public first,
5. public free functions,
6. methods on C structs (the `to_v()` converters),
7. private consts, types and free functions.

Tests and examples follow the same layout. They are `module main`, where
nothing is `pub`, so every item counts as public: test functions and their
helpers stay together, in file order, after the types. Types they
define get constructors as static methods too (`Session.new`, not
`new_session`); only a helper that builds another module's type, such as a
`!&Terminal` fixture, stays a function.

Reference implementation to port from: go-libghostty
(https://tangled.org/mitchellh.com/go-libghostty), which also has one file
per header (in a single Go package). Port its doc comments (adapted to V
naming) and its tests.

## C interop rules (V 0.5.x)

- **`int` is 64-bit in V 0.5.** Never use `int` for a C `int`/enum. Use
  `i32` for C enums and `GhosttyResult`, `uint` for `size_t`, `int` only
  for `intptr_t`/`ptrdiff_t`. Do not use `usize`/`isize` (deprecated).
  `uintptr_t` → `u64`.
- **Opaque handles**: declare `pub struct C.GhosttyXxxImpl {}` (no
  `@[typedef]`) and use `&C.GhosttyXxxImpl` wherever C uses `GhosttyXxx`.
  Out-params `GhosttyXxx*` become `&&C.GhosttyXxxImpl`. Shared handle
  structs live in `src/types.c.v`; header-specific ones in their own file.
- **Typedef'd structs/unions**: `@[typedef] pub struct C.GhosttyXxx { pub mut: … }`
  / `@[typedef] pub union C.GhosttyXxx { … }`. Field types must match C
  exactly in size. Fields you never touch may be omitted, because V uses the
  C `sizeof` — except where you construct the value and the field matters.
- **Sized structs** (first field `size_t size`): always initialise with
  `C.GhosttyXxx{ size: sizeof(C.GhosttyXxx) }` before passing to C.
- **Enums**: V enums with explicit values mirroring C: `pub enum Foo as i32 { … }`.
  Pass to C as `i32(e)`; convert back with `unsafe { Foo(v) }`. Bitmask
  typedefs (e.g. `uint16_t GhosttyMods`) become `@[flag]` enums backed by
  the same width (`pub enum Mods as u16`; see Layout). `#define` constants: re-declare as `pub const` with the
  literal value (don't reference `C.` macros in public consts).
- **Function pointers**: declare fields/params as `voidptr` and pass
  `voidptr(my_v_fn)`. The V callback must use the exact C ABI types
  (`voidptr`, `&u8`, `uint`, `i32`, `bool`, `&C.Xxx`). Callbacks receive a
  `userdata voidptr` pointing to a `@[heap]` V object.
- **Strings**: `C.GhosttyString` in: use `gstr(s)` / `gbytes(b)`
  (`types.c.v`). Out: `.to_v()` / `.to_bytes()` copy. `const char*` NUL
  strings: `unsafe { cstring_to_vstring(p) }`.
- **Buffers**: functions of shape `(…, uint8_t* buf, size_t len, size_t* written)`
  → use `encode_with_buf(initial, fn (buf &u8, cap uint, w &uint) i32 { … })`
  (`types.c.v`), which grows on OUT_OF_SPACE. `*_alloc` functions → use
  `take_alloc(allocator, ptr, len)` (`allocator.c.v`).
- **Writers/readers**: `with_writer(mut w, fn (gw C.GhosttyWriter) i32 { … })`
  adapts a V `io.Writer` (`io.c.v`). `new_reader_ctx(r)` adapts an `io.Reader`.
- **Closures**: V closures must list captures: `fn [ptr] (…) { … }`.
  Captures are copies: `fn [mut buf] (…) { buf << x }` appends to the
  closure's own copy of an array, and the caller never sees it. Collect
  callback output through a reference (`mut log := &Log{}`, `log.out << x`).
- **Enum values from C**: a value cast from C (`unsafe { Foo(v) }`) may be
  one a newer libghostty added. Never feed it to an exhaustive `match` or
  rely on `.str()` for logic: match on the raw integer with an `else` arm.
  An unmatched exhaustive `match` yields garbage or crashes.
- **Lifetimes and the GC**: V's Boehm GC does not scan libghostty's memory.
  Anything C keeps a pointer to after the call returns (custom allocators,
  callback userdata, closures, reply buffers, reader contexts, key event
  text) must also be referenced from a live V object, normally a field of
  the handle that owns it. Anything C only borrows during the call can be a
  local.
- **Borrowing handles**: a handle that libghostty ties to a terminal for
  its whole life (`Formatter`, `SnapshotDecoder`) keeps a `&Terminal` field
  and checks `term.ptr` before each call, returning `.invalid_value` once the
  terminal is freed (C would read freed memory). Short-lived views that C
  already invalidates on any terminal change (`GridRef`, `KittyGraphics`)
  only document the rule.
- **Re-entrancy**: libghostty doesn't check for a callback writing to its own
  terminal. `Terminal` methods that run callbacks (`vt_write*`, `paste`,
  `reset`, `resize`) wrap the C call in `t.enter(@METHOD)` / `t.leave()`,
  which panics on re-entry. Wrap any new such method the same way. Other
  calls that change the terminal go through `set_opt` or `scroll_viewport`,
  which return an error from a callback (`check_idle`), and `free()` panics
  there; route new mutating calls through them, or call `check_idle`.
  Every `fn C.ghostty_*` is classified in `scripts/terminal_calls.txt`
  (none, read, track, release, change, callbacks), and `make vet` fails when
  a change or callbacks call sits in a function without its guard, or a
  declared C function isn't classified. Classify each new binding there.
- **Shared iterators**: `rows()` hands out `RenderRow` values that share one
  C row iterator. Each records the iterator's move count and fails once it
  has moved on (`check_current`), so a stale row errors instead of reading
  another row. Do the same for any new value backed by a shared iterator.
- **V compiler bugs to avoid** (found here; remove an entry once V master
  has the fix):
  - `is_empty()` of a `@[flag]` enum directly in a string interpolation, and
    `has()`/`all()` there on a `mut` parameter, produce broken C: store the
    result in a variable first (vlang/v#34547).
  - A function named like a C library function that a header the program
    includes declares (`pause`, in `unistd.h`) clashes with it in the
    generated C: pick another name.
  - `os.glob` also returns entries of the upper folder when two neighbouring
    parts of the pattern are the same (`*/*`, or a checkout in
    `…/libghostty-v/libghostty-v`): list the files with `os.ls`, as
    `release.files_in` does (vlang/v#34554).
- **V behaviour to know**: an `or {}` block can't yield an option
  (`f() or { p.next() }` where `next` returns `?T`): use a loop. V has no
  `\e` escape (it stays a backslash and an `e`): write ESC as `\x1b`. When
  the C compiler fails, V retries with another one: rerun with
  `-no-retry-compilation` to see only the first one's error.
- **V keywords**: `spawn`, `select`, `none`, `false`, `fn` can't be function
  or enum member names (`pty.Pty.start`, `select_col`, `.never`, `.clean`,
  `.@fn`). In string literals `$name` is interpolation: use `\$` or raw
  strings (`r'…'`) for shell snippets.

## V API rules

- Errors: every `GhosttyResult` goes through `check(r)!`, which returns
  a `GhosttyError{ result: Result }`. Test with `is_result(err, .no_value)`.
- Getters that may legitimately have no value (C returns `GHOSTTY_NO_VALUE`)
  return `?T` (V has no `!?T`). Everything else returns `!T`. A `?T` getter
  returns `none` when the value is absent and panics on any other error (a
  freed or invalid handle, missing input). Absent is `NO_VALUE`, or
  `UNSUPPORTED`: a feature left out of the libghostty build
  (`-Dvt-features`). Write its error path as
  `get(…) or { expect_no_value(err, @METHOD) return none }`, or
  `if !present(C.ghostty_…(…), @METHOD) { return none }` for a raw result.
- Library version: the module's `init()` (`version.c.v`) runs `check_library_version()` at
  program start and exits with a message unless the loaded libghostty has
  the headers' major version and is at least as new. Everything else may
  rely on that (no unknown keys, so `UNSUPPORTED` means a disabled feature).
- Constructors: `pub fn Xxx.new(…, cfg XxxConfig) !&Xxx` where `XxxConfig` is
  a `@[params]` struct (use `?T` fields for "leave at libghostty default",
  plus `allocator &C.GhosttyAllocator = unsafe { nil }` when C takes one).
  This replaces Go's functional options: `libghostty.Terminal.new(cols: 80, rows: 24)!`.
- Handle-owning types are `@[heap; noinit] pub struct Xxx { mut: ptr &C.XxxImpl … }`
  with `pub fn (mut x Xxx) free()` (idempotent, sets ptr to nil) and
  `pub fn (x &Xxx) raw() &C.XxxImpl`.
- Naming: snake_case for functions/fields, V enums with snake_case values.
  Acronyms in type names are all capitals (`ColorRGB`, `OSCParser`,
  `SGRAttribute`, `RowID`), as in V's `SSLConn` and `RGBA`, even where the
  C name is title case (`C.GhosttyColorRgb`, which keeps its C spelling).
  Abbreviations that aren't acronyms, and acronyms used as words, stay
  title case (`Img`, `Ctx`, `Xtversion`, `Pty`, as in the module name
  `libghostty.pty`).
  Go `SetFoo`/`Foo()` → V `set_foo()` / `foo()`. Go `Close()` → V `free()`.
- Value types are V-native structs (`ColorRGB`, `Point`, `Selection`, …)
  converted with `v.to_c()` and `c.to_v()` (methods on the C struct; public
  where users need them). `palette_from_c` stays a function: V has no
  methods on a fixed-size array type. Exception: `Style` wraps
  `C.GhosttyStyle` directly.
- Every public item gets a doc comment (`// name …`).

## Docs (`make docs`, V's `v doc`)

- A module's introduction is the `README.md` in its folder (`src/README.md`
  for `libghostty`, walking through the API by area): purpose, one
  short example that compiles, main entry points. `v doc` ignores comments
  above the `module` line, so don't rely on those.
- Code in doc comments goes in fenced blocks (`// ```v` … `// ````), as in
  V's own stdlib. Indented lines are joined into one paragraph.
- Samples must compile as a user would write them: library functions and
  constants qualified (`libghostty.point_active`), types by name. `make
  doc-samples` checks them. A sample with `fn main` is a whole program; any
  other is a fragment, checked inside a function, which may use the
  variables listed in `context` in `scripts/doc_samples.vsh` (`t`, `rs`, …)
  without declaring them.
- Declare C structs (`struct C.Ghostty…`) without `pub` unless code outside
  `src/` needs to name them (`C.GhosttyAllocator` for custom allocators,
  `C.GhosttySysImage` for `host`); public ones appear in the API docs.
  Shared ones belong in `types.c.v`.
- `.vdocignore` keeps `build/`, `tests/`, `examples/` and `scripts/` out
  of the docs. Never put a link back to the repo inside it: `v doc -m` follows
  links and loops.

### The main README

`README.md` is the package's front page, for people deciding whether to use
it and then getting started. Write it in plain words, for readers who don't
know terminal jargon yet:

- No version numbers or details that go stale (the pinned release lives in
  `ghostty.pin`), and nothing said twice.
- Point to other docs by what they're for, with the step to take: "read
  the [API guide](src/README.md)", "run `make docs` and open
  `build/docs/index.html`", not a bare file path or tool name.
- The Examples table lists every folder in `examples/`, each linked
  (``[`name/`](examples/name/)``), grouped by area. Each description is one
  short phrase starting with a verb that says what the example does
  ("Export the screen as plain text, escape sequences or HTML"), with no
  jargon such as "VT", "OSC 4/10/11" or "SGR": the example itself explains
  the details. Add a row when you add an example, and say how to run it if
  `make run-<name>` doesn't (as for `ghostling`). Run targets use hyphens
  (`make run-encode-input` for `examples/encode_input/`); the Makefile maps
  them to the folder.
- The "How it works" diagram, `docs/architecture.svg`, is drawn by hand,
  so nothing updates it. When you change the modules, a main type (its name
  or what it does) or how data flows between them, update the SVG, its
  `<desc>` and the image's alt text in the README to match. The demo at the
  top, `docs/demo.svg`, is re-recorded with `make readme-demo`.

## Updating libghostty

See "Updating libghostty" in CONTRIBUTING.md.
