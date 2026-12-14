#!/usr/bin/env -S v run

// Check the V bindings' C declarations against libghostty-vt's ABI description
// (`ghostty_type_json()`):
// - V enums mirroring C enums have the same members and values,
// - `@[flag]` enum bits (1 << index) equal the header constants,
// - every field of `struct C.GhosttyX` / `union C.GhosttyX` exists in C with the
//   V type's size.
// --keys also prints the value type of each get/set key of the `*Data` / `*Option`
// enums. Without --types FILE (or if it is missing), a tiny C program built against
// include/ and the library prints the JSON. Exits non-zero on an error.
//
// Usage: v run scripts/abi_check.vsh [--types FILE] [--keys]
import json2
import os
import release
import strconv

// root is the checkout to check, found when the program starts (see find_root).
const root = find_root()
const static_lib = '${root}/build/ghostty-vt/lib/libghostty-vt.a'
const usage = 'usage: v run scripts/abi_check.vsh [--types FILE] [--keys]'

// V enum name -> C enum name, where the V name isn't the C name minus `Ghostty`.
const enum_aliases = {
	'Result':             'GhosttyResult'
	'Underline':          'GhosttySgrUnderline'
	'BuildInfoKey':       'GhosttyBuildInfo'
	'SearchScrollPolicy': 'GhosttySearchScroll'
	'PromptKind':         'GhosttySemanticPromptPromptKind'
	'WindowResizeKind':   'GhosttyTerminalResizeWindowTag'
	'ScrollViewportTag':  'GhosttyTerminalScrollViewportTag'
	'RenderRowData':      'GhosttyRenderStateRowData'
}

// `CEnum.MEMBER` -> V member, where the natural name is a V keyword. Letter keys
// (GHOSTTY_KEY_A …) are `key_a` … in V.
const member_aliases = {
	'GhosttyRenderStateDirty.FALSE': 'clean'
	'GhosttyOptionAsAlt.FALSE':      'false_'
	'GhosttyOptionAsAlt.TRUE':       'true_'
	'GhosttyKey.FN':                 '@fn'
	'GhosttySearchScroll.NONE':      'never'
}

// `@[flag]` enums and the prefix of the C constants holding their bits. A V flag
// member's bit is its position (1 << index), so the order must match C. ChecksumFlags
// follows xterm's XTCHECKSUM, whose bits the headers don't name, so it has no prefix.
const flag_enums = {
	'Mods':            'GHOSTTY_MODS_'
	'KittyKeyFlags':   'GHOSTTY_KITTY_KEY_'
	'FormatterExtras': 'GHOSTTY_FORMATTER_EXTRA_'
	'ImageLayerMask':  'GHOSTTY_IMAGE_LAYER_MASK_'
	'Boundary':        'GHOSTTY_TERMINAL_BOUNDARY_'
	'ChecksumFlags':   ''
}

// Sizes of the V primitive types: V's `int` is 64-bit, `uint` is size_t.
const prim_sizes = {
	'u8':      1
	'i8':      1
	'bool':    1
	'char':    1
	'u16':     2
	'i16':     2
	'u32':     4
	'i32':     4
	'f32':     4
	'rune':    4
	'u64':     8
	'i64':     8
	'f64':     8
	'uint':    8
	'int':     8
	'voidptr': 8
	'usize':   8
	'isize':   8
}

// C name prefixes that V names may drop (Dirty is GhosttyRenderStateDirty).
const c_prefixes = ['', 'RenderState', 'Render', 'Terminal']

// `*_MAX_VALUE` members only force a C enum to be int-sized; V doesn't mirror them.
const c_enum_max_value = 2147483647

// type_json_program writes `ghostty_type_json()` to the file named by its argument.
const type_json_program = '#include <stdio.h>
#include <ghostty/vt.h>
int main(int c, char **v) {
	FILE *f = c > 1 ? fopen(v[1], "w") : NULL;
	return !f || fputs(ghostty_type_json(), f) < 0 || fclose(f);
}
'

// TypesDoc is the JSON that `ghostty_type_json()` returns.
struct TypesDoc {
	library_version string
	commit          string
	types           map[string]CType
}

// CType describes one C enum, struct or union.
struct CType {
	kind       string
	size       int
	underlying string
	values     map[string]i64
	fields     map[string]CItem // struct fields
	keys       map[string]CItem // get/set keys; elem and count for arrays
}

// CItem is a struct field or a get/set key.
struct CItem {
	size      int
	typ       string @[json: 'type']
	direction string
	elem      string
	count     int
}

// VEnum is an enum declared in the bindings.
struct VEnum {
	backing string
	flag    bool
mut:
	members []string
	values  map[string]i64 // the members with an explicit value
}

// Bindings holds the declarations read from src/.
struct Bindings {
mut:
	enums   map[string]VEnum
	structs map[string]map[string]string // `struct C.X` / `union C.X` -> field -> V type
}

fn main() {
	types_path, show_keys := parse_args(os.args[1..])
	doc := load_types(types_path) or { die(1, 'abi_check: cannot get the type JSON: ${err}') }
	bindings := read_bindings()
	constants := header_constants()

	mut errors := check_flag_enums(bindings.enums, constants)
	mirrored := check_enums(bindings.enums, doc, mut errors)
	mut notes := check_structs(bindings.structs, doc, mut errors)

	mut key_table := []string{}
	for cname in doc.types.keys().sorted() {
		c := doc.types[cname] or { continue }
		if c.kind == 'enum' && cname !in mirrored && c.values.len > 1 {
			notes << 'C enum ${cname} has no V enum mirror (fine if represented another way)'
		}
		if c.kind == 'enum' && c.keys.len > 0 {
			key_table << '== ${cname}'
		}
		for key, item in c.keys {
			array := if item.elem != '' { ' [${item.count}]${item.elem}' } else { '' }
			key_table << '   ${key:-40} ${item.direction:-5} ${item.typ}${array}'
		}
	}
	if show_keys {
		println(key_table.join_lines())
		println('')
	}

	println('library ${doc.library_version} (${doc.commit}): ${bindings.enums.len} V enums, ' +
		'${mirrored.len} mirror C enums')
	for note in notes {
		println('note: ${note}')
	}
	for msg in errors {
		println('ERROR: ${msg}')
	}
	if errors.len > 0 {
		exit(1)
	}
	println('ABI check passed.')
}

// find_root returns the checkout that holds this checker. `make` builds it into
// `<root>/build/tools/`, and since `@FILE` is fixed when it is compiled, a binary in a
// copied checkout would read the old one: so a binary there checks the checkout around
// it, and anything else (`v run`) the one this script is in.
fn find_root() string {
	exe := os.executable()
	name := os.file_name(@FILE).all_before_last('.')
	tools := os.dir(exe)
	if os.file_name(exe) == name && os.file_name(tools) == 'tools'
		&& os.file_name(os.dir(tools)) == 'build' {
		return os.dir(os.dir(tools))
	}
	return os.dir(os.dir(os.real_path(@FILE)))
}

// parse_args returns the --types FILE ('' if not given) and whether --keys was given.
fn parse_args(args []string) (string, bool) {
	mut types_path := ''
	types_at := args.index('--types')
	if types_at >= 0 {
		types_path = args[types_at + 1] or { '' }
		if types_path == '' || types_path.starts_with('--') {
			die(2, usage)
		}
	}
	for arg in args {
		if arg !in ['--keys', '--types', types_path] {
			die(2, usage)
		}
	}
	return types_path, '--keys' in args
}

// die prints `msg` to stderr and exits with `status`.
@[noreturn]
fn die(status int, msg string) {
	eprintln(msg)
	exit(status)
}

// load_types reads the type JSON from `path`, or builds a tiny C program that writes
// it, against include/ and the library from pkg-config or build/.
fn load_types(path string) !TypesDoc {
	if text := os.read_file(path) {
		return json2.decode[TypesDoc](text)!
	}
	tmp := release.private_temp_dir('abi_check')!
	defer {
		os.rmdir_all(tmp) or {}
	}
	os.write_file('${tmp}/tj.c', type_json_program)!
	mut compile := ['cc', '${tmp}/tj.c', '-o', '${tmp}/tj', '-I${root}/include', '-DGHOSTTY_STATIC']
	pkg_config := os.exec(['pkg-config', '--libs', 'libghostty-vt-static'])
	if pkg_config.exit_code == 0 {
		compile << pkg_config.output.fields()
	} else {
		compile << static_lib
	}
	for cmd in [compile, ['${tmp}/tj', '${tmp}/types.json']] {
		res := os.exec(cmd)
		if res.exit_code != 0 {
			return error('`${cmd.join(' ')}` failed:\n${res.output}')
		}
	}
	return json2.decode[TypesDoc](os.read_file('${tmp}/types.json')!)!
}

// read_bindings collects the V enums and the fields of the `struct C.X` / `union C.X`
// declarations in src/. Each block ends at the next line starting with `}`.
fn read_bindings() Bindings {
	mut bindings := Bindings{}
	for path in release.files_in('${root}/src', '.v') or { [] } {
		if path.ends_with('_test.v') {
			continue
		}
		source := os.read_lines(path) or { die(1, 'abi_check: cannot read ${path}') }
		lines := source.map(it.all_before('//').trim_right(' \t\r'))
		for i := 0; i < lines.len; i++ {
			// Attributes may also start the declaration's line: `@[typedef] struct C.X {`.
			mut attrs := attributes_above(lines, i)
			mut head := lines[i].trim_space()
			for head.starts_with('@[') {
				attrs << attribute_names(head)
				head = head.all_after(']').trim_space()
			}
			head = head.trim_string_left('pub ').trim_space()
			words := head.all_before('{').fields()
			if !head.ends_with('{') || words.len !in [2, 4] {
				continue
			}
			mut end := i + 1
			for end < lines.len && !lines[end].starts_with('}') {
				end++
			}
			// Drop blank lines and `pub mut:` style visibility labels.
			body := lines[i + 1..end].map(it.trim_space()).filter(it != '' && !it.ends_with(':'))
			if words[0] == 'enum' && (words.len == 2 || words[2] == 'as') {
				bindings.enums[words[1]] = parse_enum(words, attrs, body)
			} else if words.len == 2 && words[0] in ['struct', 'union']
				&& words[1].starts_with('C.') {
				bindings.structs[words.join(' ')] = parse_fields(body)
			}
			i = end
		}
	}
	return bindings
}

// attributes_above returns the attributes on the lines above line `i`, up to the
// first line that is neither blank (comments are already stripped) nor an attribute.
fn attributes_above(lines []string, i int) []string {
	mut attrs := []string{}
	for k := i - 1; k >= 0; k-- {
		line := lines[k].trim_space()
		if line != '' && !line.starts_with('@[') {
			break
		}
		attrs << attribute_names(line)
	}
	return attrs
}

// attribute_names returns the names in a `@[a; b]` attribute line.
fn attribute_names(line string) []string {
	return line.find_between('@[', ']').split(';').map(it.trim_space())
}

// parse_enum reads an enum's members from its body; `words` is its header
// (`enum Name` or `enum Name as i32`).
fn parse_enum(words []string, attrs []string, body []string) VEnum {
	mut venum := VEnum{
		backing: if words.len == 4 { words[3] } else { 'int (64-bit)' }
		flag:    'flag' in attrs
	}
	for line in body {
		name := line.all_before('=').trim_space()
		// Skip member attributes and anything that isn't a single-word member.
		if line.starts_with('@[') || name.contains(' ') {
			continue
		}
		venum.members << name
		if line.contains('=') {
			venum.values[name] = int_expr(line.all_after('='), {}) or {
				die(1, 'abi_check: bad value: ${line}')
			}
		}
	}
	return venum
}

// parse_fields maps each field of a C struct or union body to its V type.
fn parse_fields(body []string) map[string]string {
	mut fields := map[string]string{}
	for line in body {
		words := line.fields()
		if words.len < 2 {
			continue
		}
		name := words[0]
		fields[name] = line.trim_string_left(name).all_before('=').trim_space()
	}
	return fields
}

// header_constants returns the headers' `#define GHOSTTY_X …` and enum
// `GHOSTTY_X = …` constants, name -> unevaluated value.
fn header_constants() map[string]string {
	mut constants := map[string]string{}
	for path in os.walk_ext('${root}/include/ghostty', '.h').sorted() {
		mut text := os.read_file(path) or { die(1, 'abi_check: cannot read ${path}') }
		for text.contains('/*') {
			text = text.all_before('/*') + ' ' + text.all_after('/*').all_after('*/')
		}
		for raw_line in text.replace('\\\n', ' ').split_into_lines() {
			line := raw_line.trim_space()
			words := line.fields()
			if words.len > 1 && words[0] == '#define' && words[1].starts_with('GHOSTTY_') {
				constants[words[1]] = line.all_after(words[1])
			} else if line.starts_with('GHOSTTY_') && line.contains('=') {
				constants[line.all_before('=').trim_space()] = line.all_after('=').all_before(',')
			}
		}
	}
	return constants
}

// check_flag_enums checks that each `@[flag]` enum member's bit equals its C constant.
fn check_flag_enums(enums map[string]VEnum, constants map[string]string) []string {
	mut errors := []string{}
	for name, venum in enums {
		if !venum.flag {
			continue
		}
		prefix := flag_enums[name] or {
			errors << 'flag enum ${name}: add the prefix of its C bit constants to flag_enums'
			continue
		}
		if prefix == '' {
			continue
		}
		for i, member in venum.members {
			cname := prefix + member.to_upper()
			bit := i64(1) << i
			value := int_expr(constants[cname] or { '' }, constants) or {
				errors << 'flag enum ${name}.${member}: no C constant ${cname}'
				continue
			}
			if value != bit {
				errors << 'flag enum ${name}.${member} is bit ${i} (= ${bit}), but ${cname} = ${value}'
			}
		}
	}
	return errors
}

// check_enums compares each V enum with the C enum it mirrors, adding to `errors`,
// and returns the names of the mirrored C enums.
fn check_enums(enums map[string]VEnum, doc TypesDoc, mut errors []string) map[string]bool {
	mut c_enums := map[string]string{} // lower-case name -> name
	for cname, c in doc.types {
		if c.kind == 'enum' {
			c_enums[cname.to_lower()] = cname
		}
	}
	mut mirrored := map[string]bool{}
	for vname in enums.keys().sorted() {
		venum := enums[vname] or { continue }
		cname := c_enum_name(vname, c_enums) or { continue }
		c := doc.types[cname] or { continue }
		if c.kind != 'enum' {
			continue
		}
		mirrored[cname] = true
		if venum.backing !in ['i32', 'u32', 'u8', 'u16'] {
			errors << 'enum ${vname}: backing type is ${venum.backing}, C ${cname} is ${c.underlying}'
		} else if venum.backing == 'u8' && c.size != 1 && cname != 'GhosttyStyleColorTag' {
			errors << 'enum ${vname}: backed by u8 but C ${cname} is ${c.size} bytes'
		}
		mut c_members := []string{}
		for cmember, cvalue in c.values {
			if cvalue == c_enum_max_value {
				continue
			}
			vmember := v_member_name(cname, cmember)
			c_members << vmember
			// A member without an explicit value takes C's, so only explicit ones can differ.
			vvalue := venum.values[vmember] or { cvalue }
			if vmember !in venum.members {
				errors << 'enum ${vname}: missing member for ${cname}.${cmember} = ${cvalue}'
			} else if vvalue != cvalue {
				errors << 'enum ${vname}.${vmember} = ${vvalue}, but ${cname}.${cmember} = ${cvalue}'
			}
		}
		for member in venum.members {
			if member !in c_members {
				errors << 'enum ${vname}.${member}: no such member in ${cname}'
			}
		}
	}
	return mirrored
}

// c_enum_name finds the C enum that V enum `vname` mirrors. The match ignores case,
// since V writes OSCCommandType where C has GhosttyOscCommandType.
fn c_enum_name(vname string, c_enums map[string]string) ?string {
	if alias := enum_aliases[vname] {
		return alias
	}
	for prefix in c_prefixes {
		if cname := c_enums['ghostty${prefix}${vname}'.to_lower()] {
			return cname
		}
	}
	return none
}

// v_member_name is the V name of member `cmember` of C enum `cname`.
fn v_member_name(cname string, cmember string) string {
	if alias := member_aliases['${cname}.${cmember}'] {
		return alias
	}
	if cname == 'GhosttyKey' && cmember.len == 1 {
		return 'key_' + cmember.to_lower()
	}
	return cmember.to_lower()
}

// check_structs checks that each field of the bound C structs and unions exists in C
// with the V type's size, adding to `errors`, and returns notes on what it couldn't
// check.
fn check_structs(structs map[string]map[string]string, doc TypesDoc, mut errors []string) []string {
	mut notes := []string{}
	for sname, fields in structs {
		c := doc.types[sname.all_after('C.')] or {
			// Opaque handles (`…Impl`) and empty declarations have nothing to check.
			if fields.len > 0 && !sname.ends_with('Impl') {
				notes << '${sname}: not described by type_json'
			}
			continue
		}
		for fname, ftype in fields {
			cfield := c.fields[fname] or {
				errors << '${sname}.${fname}: no such field in C'
				continue
			}
			vsize := v_type_size(ftype, doc.types) or {
				notes << '${sname}.${fname}: cannot size V type `${ftype}`'
				continue
			}
			if vsize != cfield.size {
				errors << '${sname}.${fname}: V `${ftype}` is ${vsize} bytes, ' +
					'C is ${cfield.size} (${cfield.typ})'
			}
		}
	}
	return notes
}

// int_expr evaluates the integer expressions of the V enums and the headers' flag
// constants: `3`, `0x10`, `1u`, `(a << b)`, `a | b` and `GHOSTTY_*` names (defined in
// `names`).
fn int_expr(s string, names map[string]string) ?i64 {
	expr := s.replace_each(['(', '', ')', '']).trim_space()
	if expr.contains('|') {
		mut value := i64(0)
		for part in expr.split('|') {
			value |= int_expr(part, names)?
		}
		return value
	}
	if expr.contains('^') {
		return int_expr(expr.all_before('^'), names)? ^ int_expr(expr.all_after('^'), names)?
	}
	if expr.contains('&') {
		return int_expr(expr.all_before('&'), names)? & int_expr(expr.all_after('&'), names)?
	}
	if expr.contains('<<') {
		value := int_expr(expr.all_before('<<'), names)?
		shift := int_expr(expr.all_after('<<'), names)?
		return i64(u64(value) << shift)
	}
	if expr.starts_with('~') {
		return ~int_expr(expr[1..], names)?
	}
	if expr.starts_with('GHOSTTY_') {
		return int_expr(names[expr] or { return none }, names)
	}
	return strconv.parse_int(expr.trim_right('uU'), 0, 64) or { return none }
}

// v_type_size is the size in bytes of a V field type.
fn v_type_size(typ string, types map[string]CType) ?int {
	count := typ.find_between('[', ']')
	if typ.starts_with('[') && count != '' && count.bytes().all(it.is_digit()) {
		return count.int() * v_type_size(typ.all_after(']'), types)?
	}
	if typ.starts_with('&') || typ.starts_with('?&') {
		return 8
	}
	if typ.starts_with('C.') {
		return (types[typ[2..]] or { return none }).size
	}
	return prim_sizes[typ] or { return none }
}
