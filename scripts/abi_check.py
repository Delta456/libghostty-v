#!/usr/bin/env python3
"""Check the V bindings' C declarations against libghostty-vt's own ABI
description (`ghostty_type_json()`).

Usage: scripts/abi_check.py [--types build/types.json] [--keys]

Checks:
  * every V enum that mirrors a C enum (`pub enum Foo as i32` <-> `GhosttyFoo`)
    has the same members with the same values. A missing member means a value
    libghostty can return has no V name; a different value is an ABI bug.
  * every field declared in `struct C.GhosttyX` / `union C.GhosttyX` exists in
    C and has the same size as the V field type.
With --keys, also prints the value type of every get/set key of every
`*Data` / `*Option` enum, which is what the out-parameters in the bindings
must match.

Exit status is non-zero when an error is found.
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# V enum name -> C enum name, where the V name isn't just the C name minus
# the `Ghostty` prefix.
ENUM_ALIASES = {
    'Result': 'GhosttyResult',
    'Underline': 'GhosttySgrUnderline',
    'BuildInfoKey': 'GhosttyBuildInfo',
    'SearchScrollPolicy': 'GhosttySearchScroll',
    'PromptKind': 'GhosttySemanticPromptPromptKind',
    'WindowResizeKind': 'GhosttyTerminalResizeWindowTag',
    'ScrollViewportTag': 'GhosttyTerminalScrollViewportTag',
    'RenderRowData': 'GhosttyRenderStateRowData',
}
# (C enum, C member) -> V member, for members that had to be renamed because
# the natural name is a V keyword.
MEMBER_ALIASES = {
    ('GhosttyRenderStateDirty', 'FALSE'): 'clean',
    ('GhosttyOptionAsAlt', 'FALSE'): 'false_',
    ('GhosttyOptionAsAlt', 'TRUE'): 'true_',
    ('GhosttyKey', 'FN'): '@fn',
    ('GhosttySearchScroll', 'NONE'): 'never',
}
# Letter keys are `key_a` … `key_z` in V (GHOSTTY_KEY_A …).
MEMBER_ALIASES.update({('GhosttyKey', c): 'key_' + c.lower() for c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'})
INT_MAX = 2147483647
# C enums intentionally represented differently in V (not as a V enum).
NOT_MIRRORED_OK = set()

# `@[flag]` enums and the prefix of the C constants holding their bits. A V
# flag member's bit is its position (1 << index), so the order must match C.
FLAG_ENUMS = {
    'Mods': 'GHOSTTY_MODS_',
    'KittyKeyFlags': 'GHOSTTY_KITTY_KEY_',
    'FormatterExtras': 'GHOSTTY_FORMATTER_EXTRA_',
    'ImageLayerMask': 'GHOSTTY_IMAGE_LAYER_MASK_',
    'Boundary': 'GHOSTTY_TERMINAL_BOUNDARY_',
}
# Flag enums whose bits the C headers don't name (ChecksumFlags follows
# xterm's XTCHECKSUM parameter, which the header only describes).
FLAG_ENUMS_WITHOUT_C_BITS = {'ChecksumFlags'}

PRIM_SIZES = {
    'u8': 1, 'i8': 1, 'bool': 1, 'char': 1, 'u16': 2, 'i16': 2,
    'u32': 4, 'i32': 4, 'f32': 4, 'rune': 4,
    'u64': 8, 'i64': 8, 'f64': 8, 'uint': 8, 'int': 8, 'voidptr': 8,
    'usize': 8, 'isize': 8,
}


def load_types(path):
    if path and os.path.exists(path):
        with open(path) as f:
            return json.load(f)
    # Build a tiny C program that prints the JSON: the module's headers
    # (include/), and the library from pkg-config or the in-tree build, the
    # same way the V module links it.
    inc = os.path.join(ROOT, 'include')
    lib = os.path.join(ROOT, 'build/ghostty-vt/lib/libghostty-vt.a')
    try:
        libs = subprocess.check_output(
            ['pkg-config', '--libs', 'libghostty-vt-static'],
            text=True, stderr=subprocess.DEVNULL).split()
    except (subprocess.CalledProcessError, FileNotFoundError):
        libs = [lib]
    flags = ['-I' + inc, '-DGHOSTTY_STATIC'] + libs
    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, 'tj.c')
        exe = os.path.join(tmp, 'tj')
        with open(src, 'w') as f:
            f.write('#include <stdio.h>\n#include <ghostty/vt.h>\n'
                    'int main(void){fputs(ghostty_type_json(),stdout);return 0;}\n')
        subprocess.check_call(['cc', src, '-o', exe] + flags)
        return json.loads(subprocess.check_output([exe], text=True))


# C name prefixes that V names may drop (Dirty is GhosttyRenderStateDirty,
# Screen is GhosttyTerminalScreen). Tried after the exact name.
C_PREFIXES = ['RenderState', 'Render', 'Terminal']


def v_sources():
    return sorted(p for p in glob.glob(os.path.join(ROOT, 'src', '*.v')) if not p.endswith('_test.v'))


def strip_comments(text):
    return re.sub(r'//[^\n]*', '', text)


def parse_v_enums(text):
    out = {}
    for m in re.finditer(r'(?:pub\s+)?enum\s+(\w+)(?:\s+as\s+(\w+))?\s*\{(.*?)\n\}', text, re.S):
        name, body = m.group(1), m.group(3)
        members = {}
        for line in body.splitlines():
            mm = re.match(r'\s*(@?\w+)\s*(?:=\s*(-?(?:0x[0-9a-fA-F]+|\d+)(?:\s*<<\s*\d+)?))?\s*$', line)
            if mm:
                val = mm.group(2)
                members[mm.group(1)] = eval(val) if val is not None else None
        out[name] = (m.group(2), members)
    return out


def parse_v_c_structs(text):
    out = {}
    for m in re.finditer(r'(?:pub\s+)?(struct|union)\s+C\.(\w+)\s*\{(.*?)\n\}', text, re.S):
        kind, name, body = m.groups()
        fields = {}
        for line in body.splitlines():
            line = line.strip()
            if not line or line.endswith(':'):
                continue
            mm = re.match(r'(\w+)\s+(.+?)(?:\s*=.*)?$', line)
            if mm:
                fields[mm.group(1)] = mm.group(2).strip()
        out[name] = (kind, fields)
    return out


def v_type_size(t, types):
    t = t.strip()
    if t.startswith('&') or t.startswith('?&'):
        return 8
    m = re.match(r'\[(\d+)\](.+)', t)
    if m:
        inner = v_type_size(m.group(2), types)
        return None if inner is None else int(m.group(1)) * inner
    if t in PRIM_SIZES:
        return PRIM_SIZES[t]
    if t.startswith('C.'):
        c = types.get(t[2:])
        return c.get('size') if c else None
    return None


def c_constants():
    """Every named integer constant in the headers (#defines and enum
    members), with expressions such as `(1u << GHOSTTY_X)` resolved."""
    text = ''
    for p in glob.glob(os.path.join(ROOT, 'include', 'ghostty', '**', '*.h'), recursive=True):
        text += open(p).read() + '\n'
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S).replace('\\\n', ' ')
    raw = dict(re.findall(r'#define\s+(GHOSTTY_\w+)[ \t]+([^\n]+)', text))
    raw.update(re.findall(r'\b(GHOSTTY_\w+)\s*=\s*([^,\n}]+)', text))
    values = {}

    def resolve(name, depth=0):
        if name in values or depth > 20:
            return values.get(name)
        expr = re.sub(r'\b(GHOSTTY_\w+)\b', lambda m: str(resolve(m.group(1), depth + 1)), raw[name])
        expr = re.sub(r'(?<=[0-9a-fA-F])[uU]\b', '', expr)
        if re.fullmatch(r'[0-9xa-fA-F()<|& \t]+', expr):
            values[name] = eval(expr)
        return values.get(name)

    for name in raw:
        resolve(name)
    return values


def check_flag_enums(text, errors, notes):
    """Check each `@[flag]` enum member's bit against the C constant of the
    same name."""
    consts = c_constants()
    for m in re.finditer(r'@\[flag\]\s*(?:pub\s+)?enum\s+(\w+)[^{]*\{(.*?)\n\}', text, re.S):
        name, body = m.group(1), m.group(2)
        members = re.findall(r'^\s*(\w+)\s*$', body, re.M)
        if name in FLAG_ENUMS_WITHOUT_C_BITS:
            continue
        prefix = FLAG_ENUMS.get(name)
        if prefix is None:
            errors.append(f'flag enum {name}: add the prefix of its C bit constants to FLAG_ENUMS')
            continue
        for i, member in enumerate(members):
            cname = prefix + member.upper()
            if cname not in consts:
                errors.append(f'flag enum {name}.{member}: no C constant {cname}')
            elif consts[cname] != 1 << i:
                errors.append(f'flag enum {name}.{member} is bit {i} (= {1 << i}), but {cname} = {consts[cname]}')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--types', default=None, help='read a saved type_json dump instead of querying the library')
    ap.add_argument('--keys', action='store_true')
    args = ap.parse_args()

    doc = load_types(args.types)
    types = doc['types']
    text = '\n'.join(strip_comments(open(p).read()) for p in v_sources())
    module_enums = {}
    for p in v_sources():
        module_enums.update(parse_v_enums(strip_comments(open(p).read())))
    errors, notes = [], []
    # Comments stripped, but keep the flag attribute and member lines.
    check_flag_enums(text, errors, notes)

    # --- enums ---------------------------------------------------------------
    v_enums = module_enums
    mirrored = set()
    by_lower = {name.lower(): name for name in types}
    for vname, (backing, members) in sorted(v_enums.items()):
        cname = ENUM_ALIASES.get(vname)
        if cname is None:
            # The exact name first, then with a prefix V drops.
            candidates = ['Ghostty' + vname] + ['Ghostty' + pre + vname for pre in C_PREFIXES]
            # Case-insensitive: V spells acronyms in capitals (OSCCommandType),
            # libghostty in title case (GhosttyOscCommandType).
            candidates = [by_lower.get(c.lower(), c) for c in candidates]
            cname = next((c for c in candidates if types.get(c, {}).get('kind') == 'enum'), candidates[0])
        c = types.get(cname)
        if not c or c['kind'] != 'enum':
            continue
        mirrored.add(cname)
        if backing not in ('i32', 'u32', 'u8', 'u16'):
            errors.append(f'enum {vname}: backing type is {backing or "int (64-bit)"}, C {cname} is {c["underlying"]}')
        elif backing == 'u8' and c['size'] != 1 and cname != 'GhosttyStyleColorTag':
            errors.append(f'enum {vname}: backed by u8 but C {cname} is {c["size"]} bytes')
        # *_MAX_VALUE members only force the enum to be int-sized.
        cvals = {k: v for k, v in c['values'].items() if v != INT_MAX}
        vvals = dict(members)
        for cm, cv in cvals.items():
            vm = MEMBER_ALIASES.get((cname, cm), cm.lower())
            if vm not in vvals:
                errors.append(f'enum {vname}: missing member for {cname}.{cm} = {cv}')
            elif vvals[vm] is not None and vvals[vm] != cv:
                errors.append(f'enum {vname}.{vm} = {vvals[vm]}, but {cname}.{cm} = {cv}')
        cnames = {MEMBER_ALIASES.get((cname, cm), cm.lower()) for cm in cvals}
        for vm in vvals:
            if vm not in cnames:
                errors.append(f'enum {vname}.{vm}: no such member in {cname}')
    for cname, c in sorted(types.items()):
        if c['kind'] == 'enum' and cname not in mirrored and cname not in NOT_MIRRORED_OK and len(c['values']) > 1:
            notes.append(f'C enum {cname} has no V enum mirror (fine if represented another way)')

    # --- structs -------------------------------------------------------------
    for sname, (kind, fields) in sorted(parse_v_c_structs(text).items()):
        c = types.get(sname)
        if not c:
            if fields and not sname.endswith('Impl'):
                notes.append(f'{kind} C.{sname}: not described by type_json')
            continue
        cfields = c.get('fields', {})
        for fname, ftype in fields.items():
            cf = cfields.get(fname)
            if cf is None:
                errors.append(f'{kind} C.{sname}.{fname}: no such field in C')
                continue
            vs = v_type_size(ftype, types)
            if vs is None:
                notes.append(f'{kind} C.{sname}.{fname}: cannot size V type `{ftype}`')
            elif vs != cf['size']:
                errors.append(f'{kind} C.{sname}.{fname}: V `{ftype}` is {vs} bytes, C is {cf["size"]} ({cf.get("type")})')

    # --- key tables ----------------------------------------------------------
    if args.keys:
        for cname, c in sorted(types.items()):
            if c['kind'] == 'enum' and c.get('keys'):
                print(f'== {cname}')
                for k, kv in c['keys'].items():
                    extra = {x: kv[x] for x in kv if x not in ('direction', 'type')}
                    print(f'   {k:<40} {kv["direction"]:<5} {kv["type"]} {extra if extra else ""}')
        print()

    print(f'library {doc.get("library_version")} ({doc.get("commit")}): '
          f'{len(v_enums)} V enums, {len(mirrored)} mirror C enums')
    for n in notes:
        print('note:', n)
    for e in errors:
        print('ERROR:', e)
    if not errors:
        print('ABI check passed.')
    return 1 if errors else 0


if __name__ == '__main__':
    sys.exit(main())
