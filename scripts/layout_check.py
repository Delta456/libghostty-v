#!/usr/bin/env python3
"""Check (or fix) the order of top-level items in the binding sources.

Each file is grouped by type, in this order (the rules are also in AGENTS.md):

  1. module, imports, `#flag`/`#include` and C declarations (`fn C.…`,
     `struct C.…`), mirroring the header,
  2. public consts, enums and types that have no methods in this file,
  3. one section per type with methods: the type, its public constants, its
     static methods (`T.new`), its public methods, then its private methods,
  4. methods on types declared in another file of the module (public first),
  5. public free functions,
  6. methods on C structs (the `to_v()` converters),
  7. private consts, types and free functions.

Sections have no divider comments: each type's doc comment starts the
section. The fixer removes any `// --- … ---` divider it finds.

Usage:
  scripts/layout_check.py [PATH ...]        report misplaced items
  scripts/layout_check.py --fix [PATH ...]  reorder files in place

PATH defaults to the module sources, tests and examples. In `module main`
files nothing is `pub`, so every item is treated as public. The check
prints nothing and exits 0 when the layout is clean, so `make vet` treats
any output as a failure.
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DEFAULT = ["src", "pty", "host", "tests", "examples"]
# Divider comments the fixer removes.
DIVIDER = re.compile(r"// --- .*-{3,}$")

TYPE_DEF = re.compile(r"(?:pub )?(?:struct|enum|union|interface|type) ([A-Z]\w*)")
METHOD = re.compile(r"(pub )?fn \((?:mut )?\w+ &?((?:C\.)?\w+)\)")
STATIC = re.compile(r"(pub )?fn ([A-Z]\w*)\.\w+\(")
FREE_FN = re.compile(r"(pub )?fn \w+")
C_ITEM = re.compile(r"(?:pub )?(?:fn|struct|union|type|enum) C\.")


def line_depths(lines):
    """Bracket depth at the end of each line. The whole file is scanned as
    one, so strings (with `${...}` interpolations, which v fmt may split
    across lines), runes and comments are skipped. A line that ends inside a
    string counts one deeper, so the item it belongs to goes on."""
    depths, depth = [], 0
    # Open contexts: a quote character for a string, or the bracket depth at
    # which an interpolation (code inside a string) started.
    stack = []
    for line in lines:
        i = 0
        while i < len(line):
            c = line[i]
            if stack and isinstance(stack[-1], str):  # inside a string
                if c == "\\":
                    i += 1
                elif c == stack[-1]:
                    stack.pop()
                elif c == "$" and line[i + 1:i + 2] == "{":
                    stack.append(depth)
                    i += 1
            elif c == "/" and line[i + 1:i + 2] == "/":
                break
            elif c in "'\"":
                stack.append(c)
            elif c == "`":
                i += 1
                while i < len(line) and line[i] != "`":
                    i += 2 if line[i] == "\\" else 1
            elif c in "([{":
                depth += 1
            elif c == "}" and stack and stack[-1] == depth:
                stack.pop()  # the end of an interpolation: back in the string
            elif c in ")]}":
                depth -= 1
            i += 1
        depths.append(depth + (1 if stack else 0))
    return depths


def split(text):
    """Split a file into top-level items: (leading comment lines, body lines)."""
    lines = text.rstrip("\n").split("\n")
    depths = line_depths(lines)
    items, lead, i = [], [], 0
    while i < len(lines):
        line = lines[i]
        if line == "" or line.startswith("//") or line.startswith("@["):
            lead.append(line)
            i += 1
            continue
        body = []
        while True:
            body.append(lines[i])
            i += 1
            if depths[i - 1] <= 0 or i >= len(lines):
                break
        items.append((lead, body))
        lead = []
    if lead:
        items.append((lead, []))
    return items


def classify(body):
    """Return (kind, type name, public) for an item, before file context."""
    if not body:
        return ("trailing", None, None)  # comments after the last item
    head = body[0]
    if head.startswith(("module ", "import ", "#", "$")) or C_ITEM.match(head):
        return ("header", None, None)
    m = STATIC.match(head)
    if m and not m.group(2).startswith("C."):
        return ("static", m.group(2), bool(m.group(1)))
    m = METHOD.match(head)
    if m:
        public, typ = bool(m.group(1)), m.group(2)
        if typ.startswith("C."):
            return ("cconv", typ, public)
        return ("method", typ, public)
    if FREE_FN.match(head):
        return ("free", None, head.startswith("pub "))
    m = TYPE_DEF.match(head)
    if m:
        return ("typedef", m.group(1), None)
    return ("value", None, None)


def analyse(text):
    """Classify each item of a file: (lead, body, kind, type, public)."""
    items = split(text)
    raw = [classify(body) for _, body in items]
    local = {typ for kind, typ, _ in raw if kind == "typedef"}
    with_methods = {typ for kind, typ, _ in raw if kind in ("method", "static")}
    # In `module main` (tests, examples) nothing is `pub`: every item counts
    # as public, so tests and their helpers stay together in file order.
    is_main = any(body[:1] == ["module main"] for _, body in items)
    const_prefix = ("pub const ", "const ") if is_main else ("pub const ",)
    out, seen = [], []
    for (lead, body), (kind, typ, public) in zip(items, raw):
        if is_main and kind not in ("header", "typedef", "trailing"):
            public = True
        if kind == "typedef" and typ not in with_methods:
            kind = "value"
        if kind == "value":
            public = is_main or body[0].startswith("pub ")
        if kind in ("static", "method") and typ not in local:
            kind = "extmethod"
        if kind == "typedef":
            seen.append(typ)
        if kind == "value" and body[0].startswith(const_prefix):
            # A constant of a type defined above it (`kitty_key_all`) stays
            # in that type's section.
            text = "\n".join(body)
            owner = next((t for t in reversed(seen) if re.search(r"\b" + t + r"\b", text)), None)
            if owner:
                kind, typ = "typeconst", owner
        out.append((lead, body, kind, typ, public))
    return out


def rank(entry, type_order, ext_order):
    """Sort key for an item, following the layout in the module docstring."""
    _, _, kind, typ, public = entry
    if kind == "header":
        return (0,)
    if kind == "value":
        # Private consts and types are internals: they go with the helpers.
        return (1,) if public else (6, 0)
    if kind == "typedef":
        return (2, type_order[typ], 0)
    if kind == "typeconst":
        return (2, type_order[typ], 1)
    if kind == "static":
        # Constructors (`T.new`) first, then instance methods.
        return (2, type_order[typ], 2 if public else 4)
    if kind == "method":
        return (2, type_order[typ], 3 if public else 4)
    if kind == "extmethod":
        return (3, ext_order[typ], 0 if public else 1)
    if kind == "free" and public:
        return (4,)
    if kind == "cconv":
        return (5,)
    if kind == "free":
        return (6, 1)
    return (7,)  # trailing comments stay last


def orders(entries):
    type_order, ext_order = {}, {}
    for _, _, kind, typ, _ in entries:
        if kind == "typedef":
            type_order.setdefault(typ, len(type_order))
        elif kind == "extmethod":
            ext_order.setdefault(typ, len(ext_order))
    return type_order, ext_order


def in_order(keys):
    """Indices of a longest run of keys already in order (not necessarily
    adjacent); every other item is one that has to move."""
    best = [1] * len(keys)
    back = [-1] * len(keys)
    for i in range(len(keys)):
        for j in range(i):
            if keys[j] <= keys[i] and best[j] + 1 > best[i]:
                best[i], back[i] = best[j] + 1, j
    keep, i = set(), max(range(len(keys)), key=lambda k: best[k], default=-1)
    while i >= 0:
        keep.add(i)
        i = back[i]
    return keep


def check(path):
    entries = analyse(path.read_text())
    type_order, ext_order = orders(entries)
    rel = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
    keys = [rank(e, type_order, ext_order) for e in entries]
    keep = in_order(keys)
    line = 1
    for i, (lead, body, kind, typ, public) in enumerate(entries):
        line += len(lead)
        if body and i not in keep:
            yield f"{rel}:{line}: {describe(kind, typ, public)} is out of place: {body[0].split('{')[0].strip()}"
        line += len(body)


def describe(kind, typ, public):
    vis = "public" if public else "private"
    return {
        "header": "C declaration (belongs at the top)",
        "value": ("public type or const without methods (belongs before the type sections)" if public
                  else "private type or const (belongs with the private helpers at the end)"),
        "typedef": f"type {typ} (belongs before its methods)",
        "typeconst": f"constant of {typ} (belongs right after {typ})",
        "static": f"{vis} static method of {typ} (belongs right after {typ}, before its other methods)",
        "method": f"{vis} method of {typ} (belongs in {typ}'s section, public before private)",
        "extmethod": f"{vis} method of {typ} (belongs after this file's type sections)",
        "free": f"{vis} function (belongs {'after the type sections' if public else 'with the private helpers at the end'})",
        "cconv": "method on a C struct (belongs before the private helpers)",
    }.get(kind, "item")


def fix(path):
    text = path.read_text()
    entries = analyse(text)
    type_order, ext_order = orders(entries)
    keys = [rank(e, type_order, ext_order) for e in entries]
    out, prev = [], None
    for idx in sorted(range(len(entries)), key=lambda i: (keys[i], i)):
        lead, body = entries[idx][0], entries[idx][1]
        # Items that touched in the original (consecutive imports or C
        # declarations) stay together if they are still neighbours.
        joined = prev == idx - 1 and not lead
        prev = idx
        lead = [l for l in lead if not DIVIDER.match(l)]
        while lead and lead[0] == "":
            lead = lead[1:]
        block = lead + body
        if block:
            out += block if joined else [""] + block
    result = re.sub(r"\n{3,}", "\n\n", "\n".join(out).strip("\n") + "\n")
    before = sorted(l for l in text.split("\n") if l.strip() and not DIVIDER.match(l))
    after = sorted(l for l in result.split("\n") if l.strip())
    if before != after:
        raise SystemExit(f"{path}: refusing to rewrite, the reordered file would change its content")
    if result != text:
        path.write_text(result)
        return True
    return False


def sources(paths):
    for p in paths:
        p = pathlib.Path(p)
        if not p.is_absolute():
            p = ROOT / p
        if p.is_file():
            yield p
        else:
            yield from sorted(p.rglob("*.v"))


def main():
    args = sys.argv[1:]
    fixing = "--fix" in args
    paths = [a for a in args if a != "--fix"] or DEFAULT
    if fixing:
        for f in sources(paths):
            if fix(f):
                print(f"reordered {f.relative_to(ROOT) if f.is_relative_to(ROOT) else f}")
        return 0
    problems = [p for f in sources(paths) for p in check(f)]
    for p in problems:
        print(p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
