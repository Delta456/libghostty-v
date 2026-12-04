# Developer targets for working on the bindings. Users of the module don't
# need make: `scripts/build_libghostty.vsh` builds the library they link.

PREFIX   ?= $(CURDIR)/build/ghostty-vt
# sq quotes a path for the shell, so spaces, `$`, backquotes and quotes in it
# reach commands as they are: $(call sq,$(CURDIR)).
sq = '$(subst ','\'',$(1))'
# V finds `import libghostty` through a folder named `libghostty` on its module
# path. The link lives outside the repo: a link inside it would point back at
# the repo and make recursive tools (v doc -m, find, …) loop. Each checkout
# gets its own folder (named by a checksum of its path), so two checkouts
# don't take over each other's link.
VMODPATH := $(or $(XDG_CACHE_HOME),$(HOME)/.cache)/libghostty-v/vmodules-$(shell printf %s $(call sq,$(CURDIR)) | cksum | cut -d' ' -f1)
export PKG_CONFIG_PATH := $(PREFIX)/lib/pkgconfig:$(PKG_CONFIG_PATH)
VFLAGS   ?=
VPATHARG := -path $(call sq,$(VMODPATH)|@vlib|@vmodules)
# ghostling needs V's gg, i.e. the X11/GL/EGL dev packages; it has its own targets.
EXAMPLES := $(filter-out ghostling,$(notdir $(wildcard examples/*)))
# Extra flags for building ghostling, e.g. -cflags "-I/path/to/egl/include".
GG_FLAGS ?=
MODULES  := src pty host
EXAMPLE_BINS := $(addprefix build/,$(EXAMPLES))
# How many examples `make examples` builds at once: half the CPUs, so the
# machine stays cool (V's own test runner already uses most of them).
JOBS     ?= $(shell n=$$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2); echo $$(( (n + 1) / 2 )))

.PHONY: FORCE vmodpath tools docs doc-samples lib headers readme-demo test test-gcc test-dynamic api-check check examples run-examples ghostling ghostling-smoke fmt vet clean distclean

# Build libghostty-vt from the release pinned in ghostty.pin. The script
# returns at once when $(PREFIX) already holds that build.
lib:
	@v run scripts/build_libghostty.vsh $(call sq,$(PREFIX))

test: lib vmodpath
	v $(VFLAGS) $(VPATHARG) test tests

test-gcc: lib vmodpath
	v -cc gcc $(VFLAGS) $(VPATHARG) test tests

test-dynamic: lib vmodpath
	LD_LIBRARY_PATH=$(call sq,$(PREFIX)/lib) v -d ghostty_dynamic $(VFLAGS) $(VPATHARG) test tests

# The checks parse V code with V's own parser, which takes a few seconds to
# compile, so each is built once into build/tools/ and rebuilt when it (or the
# scripts' own `release` module) changes.
build/tools/%: scripts/%.vsh scripts/release/release.v
	@mkdir -p build/tools
	v -skip-running -o $@ $<

# Build every check at once, side by side; each target below runs one of them.
CHECKS := api_check abi_check layout_check terminal_guard_check doc_samples
tools:
	@$(MAKE) --no-print-directory -j$(words $(CHECKS)) $(addprefix build/tools/,$(CHECKS))

api-check: lib tools
	build/tools/api_check include
	build/tools/abi_check
	@diff -r include/ghostty $(call sq,$(PREFIX)/include/ghostty) >/dev/null \
		|| { printf '%s\n' "include/ differs from the headers of "$(call sq,$(PREFIX))": run 'make headers'"; exit 1; }
	@echo "include/ matches the built library's headers."

# Copy the headers of the library built from ghostty.pin into include/ (the
# module compiles against include/; commit the result).
headers: lib
	rm -rf include/ghostty
	cp -r $(call sq,$(PREFIX)/include/ghostty) include/
	v=$$(grep -E '^GHOSTTY_VERSION=' ghostty.pin | cut -d= -f2); \
		tar -xzf "build/dl/libghostty-vt-$$v.tar.gz" "libghostty-vt-$$v/LICENSE" -O > include/LICENSE

# HTML API docs for the public modules, in build/docs (open index.html).
# .vdocignore keeps build/, tests/ and examples/ out.
docs:
	rm -rf build/docs
	v doc -m -f html -readme -no-timestamp -o build/docs .
	mkdir -p build/docs/docs && cp docs/*.svg build/docs/docs/  # images the README shows

# Re-record the README's demo (docs/demo.svg) with the record example.
readme-demo: lib vmodpath
	v $(VFLAGS) $(VPATHARG) -o build/record examples/record
	./build/record -o docs/demo.svg

# Everything that must pass before a change is done.
check: test test-gcc vet doc-samples api-check run-examples

# Type-check the code samples in the READMEs and doc comments.
doc-samples: lib vmodpath tools
	@build/tools/doc_samples $(call sq,$(VMODPATH)|@vlib|@vmodules)

# Always re-point the link, so it follows whichever checkout runs make.
vmodpath:
	@mkdir -p $(call sq,$(VMODPATH)) && ln -sfn $(call sq,$(CURDIR)) $(call sq,$(VMODPATH)/libghostty)

examples: lib vmodpath
	@$(MAKE) --no-print-directory -j$(JOBS) $(EXAMPLE_BINS)
	@echo "Built. Run one with ./build/<name> (e.g. ./build/encode_input), or make run-<name> (e.g. make run-encode-input); make ghostling builds the GUI one."

# Run every example once, in a scratch folder (kitty writes a PNG there),
# stopping at the first that fails. shell and record need a command to run.
# Each example is its own target, so `make examples` builds them side by side.
$(EXAMPLE_BINS): build/%: FORCE
	@echo ">> examples/$* -> $@"
	@v $(VFLAGS) $(VPATHARG) -o $@ examples/$*

FORCE:

run-examples: examples
	@set -e; tmp="$$(mktemp -d)"; trap 'rm -rf "$$tmp"' EXIT; cd "$$tmp"; \
	for e in $(filter-out shell record,$(EXAMPLES)); do echo ">> $$e"; $(call sq,$(CURDIR))/build/"$$e" >/dev/null; done; \
	echo ">> shell"; $(call sq,$(CURDIR)/build/shell) echo hello >/dev/null; \
	echo ">> record"; $(call sq,$(CURDIR)/build/record) -o demo.svg -- printf hello >/dev/null

# The graphical terminal emulator example (opens a window running $$SHELL).
ghostling: lib vmodpath
	v $(VFLAGS) $(VPATHARG) $(GG_FLAGS) -o build/ghostling examples/ghostling

# Headless self-test of ghostling (no window).
ghostling-smoke: ghostling
	./build/ghostling --smoke

# make run-encode-input runs examples/encode_input: names use hyphens, the
# folders underscores. The name is checked first, so a typo fails at once
# instead of after `lib`.
run-%:
	@[ -d "examples/$(subst -,_,$*)" ] || { \
		echo "No example '$*'. Examples: $(subst _,-,$(EXAMPLES) ghostling)"; exit 1; }
	@$(MAKE) --no-print-directory lib vmodpath
	v $(VFLAGS) $(VPATHARG) run examples/$(subst -,_,$*)

fmt:
	v fmt -w .

# Lint: must print nothing (no notices or warnings). `v vet` exits 0 even
# when it reports notices, so fail on any output.
vet: tools
	@out="$$(v fmt -verify $(MODULES) tests examples scripts 2>&1; v vet $(MODULES) tests examples 2>&1; build/tools/layout_check 2>&1; build/tools/terminal_guard_check 2>&1)"; if [ -n "$$out" ]; then echo "$$out"; exit 1; fi; echo "vet: clean"

# Remove build outputs (example binaries, docs), keeping the compiled
# libghostty-vt, the downloaded release tarballs and Zig, which are slow to redo.
clean:
	find build -maxdepth 1 -type f -delete 2>/dev/null || true
	rm -rf build/docs build/tools

# Remove everything, including libghostty-vt and the downloaded toolchain.
distclean:
	rm -rf build
