#!/usr/bin/env python3
"""Type-check the V code samples in the READMEs and in doc comments.

Samples are the ```v blocks of README.md and the modules' READMEs, and the
// ```v blocks of doc comments in src/, pty/ and host/. A sample with its own
`fn main` is checked as the complete program it is. Any other sample is a
fragment: it is checked inside a function, with `libghostty`'s types imported
by name, and may use the variables in CONTEXT without declaring them (the doc
text around it introduces them). Add to CONTEXT when a new fragment needs one.

Usage: scripts/doc_samples.py [V module path]. Prints each failing sample
with V's error and exits 1; prints "doc samples: N ok" otherwise.
"""
import glob
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Variables a fragment may use without declaring them, as function parameters.
CONTEXT = {
    "t": "mut t Terminal",
    "rs": "mut rs RenderState",
    "ri": "ri &RowIterator",
    "rc": "rc &RowCells",
    "row": "row Row",
    "cell": "cell Cell",
    "style": "style Style",
    "palette": "palette []ColorRGB",
    "info": "info ImageInfo",
    "cell_width": "cell_width i32",
    "cell_height": "cell_height i32",
    "parser": "mut parser SGRParser",
    "data": "data []u8",
}

# Functions a fragment may call as placeholders for the reader's own code.
STUBS = "fn draw(y int, x int, text string, fg ColorRGB, bg ?ColorRGB, st Style) {}\n"

IMPORT = re.compile(r"import libghostty(?: \{(.*)\})?\s*$")


def samples():
    """Yield (where, code) for every sample."""
    readmes = ["README.md"] + sorted(glob.glob("*/README.md", root_dir=ROOT)
                                     + glob.glob("host/*/README.md", root_dir=ROOT))
    for rel in readmes:
        text = open(os.path.join(ROOT, rel)).read()
        for m in re.finditer(r"^```v\n(.*?)^```", text, re.S | re.M):
            yield f"{rel}:{text[:m.start()].count(chr(10)) + 1}", m.group(1)
    files = sorted(glob.glob(f"{ROOT}/src/*.v") + glob.glob(f"{ROOT}/pty/*.v")
                   + glob.glob(f"{ROOT}/host/**/*.v", recursive=True))
    for path in files:
        text = open(path).read()
        rel = os.path.relpath(path, ROOT)
        for m in re.finditer(r"^// ```v\n((?://.*\n)*?)// ```", text, re.M):
            lines = [re.sub(r"^// ?", "", l) for l in m.group(1).rstrip("\n").split("\n")]
            yield f"{rel}:{text[:m.start()].count(chr(10)) + 1}", "\n".join(lines) + "\n"


def library_types():
    """Every public type of the libghostty module, for selective imports."""
    names = set()
    for path in glob.glob(f"{ROOT}/src/*.v"):
        names |= set(re.findall(r"^pub (?:struct|enum|type|interface) ([A-Z]\w*)\b(?!\.)",
                                open(path).read(), re.M))
    return names


def check(path, vpath):
    """Return V's errors for one file, as a list of (line, message)."""
    out = subprocess.run(["v", "-check", "-path", vpath, path], capture_output=True, text=True)
    errors = []
    for line in (out.stdout + out.stderr).splitlines():
        m = re.match(r".*?\.v:(\d+):\d+: error: (.*)", re.sub(r"\x1b\[[0-9;]*m", "", line))
        if m:
            errors.append((int(m.group(1)), m.group(2)))
    if out.returncode != 0 and not errors:
        errors.append((0, (out.stdout + out.stderr).strip() or "v -check failed"))
    return errors


def main():
    vpath = sys.argv[1] if len(sys.argv) > 1 else "@vlib|@vmodules"
    types = library_types()
    failures, count = [], 0
    fragments, programs = [], []
    for where, code in samples():
        count += 1
        (programs if re.search(r"^fn main\(", code, re.M) else fragments).append((where, code))

    with tempfile.TemporaryDirectory() as tmp:
        # Complete programs: one file each, checked as written.
        for i, (where, code) in enumerate(programs):
            d = os.path.join(tmp, f"program{i}")
            os.mkdir(d)
            path = os.path.join(d, "main.v")
            open(path, "w").write(code)
            for line, msg in check(path, vpath):
                failures.append(f"{where}: sample line {line}: {msg}")

        # Fragments: one function each, in a single file.
        imports, bodies, spans = {}, [], []
        for i, (where, code) in enumerate(fragments):
            body = []
            for l in code.rstrip("\n").split("\n"):
                if IMPORT.match(l):
                    continue  # libghostty's types are imported below
                m = re.match(r"import ([\w.]+)(?: \{(.*)\})?\s*$", l)
                if m:
                    # One import per module: V rejects the same module twice.
                    names = imports.setdefault(m.group(1), set())
                    names |= {n.strip() for n in (m.group(2) or "").split(",") if n.strip()}
                else:
                    body.append(l)
            text = "\n".join(body)
            declared = set(re.findall(r"\b(\w+)\s*:=", text)) | set(re.findall(r"for (?:\w+, )?(\w+) in", text))
            params = [p for name, p in CONTEXT.items() if name not in declared and re.search(rf"\b{name}\b", text)]
            head = f"fn sample_{i}({', '.join(params)}) ! {{"
            bodies.append((head, body))
            spans.append((where, len(body)))
        d = os.path.join(tmp, "fragments")
        os.mkdir(d)
        names = sorted(types)
        header = [f"import libghostty {{ {', '.join(names)} }}"]
        for mod, syms in sorted(imports.items()):
            header.append(f"import {mod} {{ {', '.join(sorted(syms))} }}" if syms else f"import {mod}")
        header += ["", "fn main() {}", "", STUBS]
        src = "\n".join(header) + "\n"
        starts = []
        for head, body in bodies:
            src += head + "\n"
            starts.append(src.count("\n") + 1)
            src += "\n".join(body) + "\n}\n\n"
        path = os.path.join(d, "main.v")
        open(path, "w").write(src)
        for line, msg in check(path, vpath):
            for (where, n), start in zip(spans, starts):
                if start <= line < start + n:
                    failures.append(f"{where}: sample line {line - start + 1}: {msg}")
                    break
            else:
                failures.append(f"doc sample wrapper line {line}: {msg}")

    if failures:
        print("\n".join(failures))
        sys.exit(1)
    print(f"doc samples: {count} ok")


if __name__ == "__main__":
    main()
