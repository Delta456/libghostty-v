#!/usr/bin/env -S v run

// Check (or fix) the order of top-level items in the binding sources.
//
// Each file is grouped by type, in this order (the rules are also in AGENTS.md):
//
//   1. module, imports, `#flag`/`#include` and C declarations (`fn C.…`,
//      `struct C.…`), mirroring the header,
//   2. public consts, enums and types that have no methods in this file,
//   3. one section per type with methods: the type, its public constants, its
//      static methods (`T.new`), its public methods, then its private methods,
//   4. methods on types declared in another file of the module (public first),
//   5. public free functions,
//   6. methods on C structs (the `to_v()` converters),
//   7. private consts, types and free functions.
//
// Sections have no divider comments: each type's doc comment starts the
// section. The fixer removes any `// --- … ---` divider it finds.
//
// V's own parser finds the items: where each one starts and ends, and what it
// is (C declaration, type, static method, method of a type, function, const).
// The few things the parser doesn't keep are read from the text, each with its
// reason where it is read. A file the parser reports an error in is neither
// checked nor reordered, since its items can't be trusted. A script (a file with
// top-level statements) is left alone: its statements run in file order.
//
// Usage:
//   v run scripts/layout_check.vsh [PATH ...]        report misplaced items
//   v run scripts/layout_check.vsh --fix [PATH ...]  reorder files in place
//
// PATH defaults to the module sources, tests and examples. In `module main`
// files nothing is `pub`, so every item is treated as public. The check
// prints nothing and exits 0 when the layout is clean, so `make vet` treats
// any output as a failure.
import os
import v.astquery
import v.flat
import v.parser
import v.pref

const root = repo_root()
const default_paths = ['src', 'pty', 'host', 'tests', 'examples']

// The top-level node kinds that declare something (a top-level `asm` block
// defines code like a function does). Any other kind at the top level is a
// statement, which makes the file a script.
const declaration_kinds = [
	flat.NodeKind.module_decl,
	.import_decl,
	.directive,
	.c_fn_decl,
	.fn_decl,
	.struct_decl,
	.enum_decl,
	.interface_decl,
	.type_decl,
	.const_decl,
	.global_decl,
	.asm_stmt,
]

// ItemKind says which part of the layout an item belongs to.
enum ItemKind {
	header     // module, imports, `#` directives and C declarations
	value      // a const, or a type without methods in this file
	type_decl  // a type with methods in this file
	type_const // a const that uses a type declared above it
	static     // a static method (`fn T.new`) of a type of this file
	method     // a method of a type of this file
	ext_method // a method of a type declared in another file
	free       // a free function
	c_method   // a method on a C struct
	trailing   // comments after the last item
}

// Item is a top-level item: its leading comment lines, its body (starting at
// line `first` of the file) and its place.
struct Item {
	lead  []string
	body  []string
	first int
mut:
	kind     ItemKind
	typ      string
	public   bool
	is_const bool
}

// TopNode is a top-level node as the parser gives it: its kind, its value (a
// name, `Type.method` or `Type@static@name`), and the lines it starts and ends
// on. `column` is where the parser places it, which is the name for an enum.
struct TopNode {
	kind   flat.NodeKind
	value  string
	line   int
	column int
	end    int
}

fn main() {
	args := os.args[1..]
	mut paths := args.filter(it != '--fix')
	if paths.len == 0 {
		paths = default_paths.clone()
	}
	files := source_files(paths)
	if '--fix' in args {
		mut failed := false
		for file in files {
			changed := fix(file) or {
				eprintln('${rel(file)}: not reordered: ${err.msg()}')
				failed = true
				continue
			}
			if changed {
				println('reordered ${rel(file)}')
			}
		}
		exit(if failed { 1 } else { 0 })
	}
	mut problems := []string{}
	for file in files {
		problems << check(file)!
	}
	for problem in problems {
		println(problem)
	}
	exit(if problems.len > 0 { 1 } else { 0 })
}

// repo_root gives the repository root. `make` builds this checker into
// `<root>/build/tools/`, so the running binary's place gives the root even if the
// checkout has moved since it was built. Under `v run` the binary is a temporary
// file, and the script's own folder, `<root>/scripts`, gives it instead.
fn repo_root() string {
	tools := os.dir(os.real_path(os.executable()))
	if os.file_name(tools) == 'tools' && os.file_name(os.dir(tools)) == 'build' {
		return os.dir(os.dir(tools))
	}
	return os.dir(os.dir(os.real_path(@FILE)))
}

// source_files gives the `.v` files to look at: each path that is a file, and
// the `.v` files under each one that is a folder. Relative paths start at the
// repository root.
fn source_files(paths []string) []string {
	mut files := []string{}
	for path in paths {
		full := os.norm_path(if os.is_abs_path(path) { path } else { os.join_path(root, path) })
		if os.is_file(full) {
			files << full
		} else {
			files << os.walk_ext(full, '.v', hidden: true).sorted()
		}
	}
	return files
}

// fix reorders the items of the file at `path` and reports whether it changed.
// It refuses, and exits, if the reordered file would differ from the original
// by anything other than order, blank lines and dividers.
fn fix(path string) !bool {
	text := os.read_file(path)!.replace('\r\n', '\n')
	items := analyse(path, text)!
	if items.len == 0 {
		return false
	}
	keys := sort_keys(items)
	order := []int{len: items.len, init: index}.sorted(keys[a] < keys[b]
		|| (keys[a] == keys[b] && a < b))
	mut out := []string{}
	mut prev := -2
	for idx in order {
		item := items[idx]
		// Items that touched in the original (consecutive imports or C
		// declarations) stay together if they are still neighbours.
		joined := prev == idx - 1 && item.lead.len == 0
		prev = idx
		mut block := item.lead.filter(!is_divider(it))
		for block.len > 0 && block[0] == '' {
			block.delete(0)
		}
		block << item.body
		if block.len > 0 && !joined {
			out << ''
		}
		out << block
	}
	mut result := out.join('\n').trim('\n') + '\n'
	for result.contains('\n\n\n') {
		result = result.replace('\n\n\n', '\n\n')
	}
	before := text.split('\n').filter(it.trim_space() != '' && !is_divider(it)).sorted()
	after := result.split('\n').filter(it.trim_space() != '').sorted()
	if before != after {
		eprintln('${path}: refusing to rewrite, the reordered file would change its content')
		exit(1)
	}
	if result == text {
		return false
	}
	// Write through a temporary file, so a crash can't leave a half-written source.
	tmp := path + '.layout_check.tmp'
	mode := os.stat(path)!.get_mode().bitmask()
	os.write_file(tmp, result)!
	os.chmod(tmp, int(mode)) or {
		os.rm(tmp) or {}
		return err
	}
	os.rename(tmp, path) or {
		os.rm(tmp) or {}
		return err
	}
	return true
}

// analyse splits the file at `path`, whose text is `text`, into items and
// classifies each one. It gives no items for a script, and an error for a file
// the parser reports an error in.
fn analyse(path string, text string) ![]Item {
	a := parse(path)!
	lines := text.trim_right('\n').split('\n')
	nodes := top_nodes(a)
	// An item starts on the line of each top-level declaration. The parser
	// folds a top-level `$if` into the branch it takes and gives that branch's
	// declarations as top-level ones; v fmt indents them, and never a real
	// top-level item, so an indented line doesn't start an item.
	mut starts := map[int]TopNode{}
	for node in nodes {
		if node.kind in declaration_kinds && !is_indented(lines, node.line)
			&& node.line !in starts {
			starts[node.line] = node
		}
	}
	// A top-level `$if`, `$match` or `$compile_error` is found by its first line,
	// which starts with `$` outside any comment or declaration (a multi-line
	// string could hold such a line too). The parser folds a `$if` away and gives
	// the others as expressions. It belongs with the header, like a `#` directive.
	comments := comment_lines(a)
	spans := starts.values()
	mut comptime := map[int]bool{}
	for i, line in lines {
		if line.starts_with('$') && !comments[i + 1]
			&& !spans.any(i + 1 > it.line && i + 1 <= it.end) {
			starts[i + 1] = TopNode{
				kind: .directive
				line: i + 1
				end:  i + 1
			}
			comptime[i + 1] = true
		}
	}
	// Anything else at the top level is a statement, wherever the parser places
	// it (it can give a statement the position of the item after it).
	if nodes.any(it.kind !in declaration_kinds && it.kind !in [.block, .empty, .comptime_if]
		&& !comptime[it.line]) {
		return []Item{}
	}
	mut items := split(lines, starts, comments)
	local_types := items.filter(it.kind == .type_decl).map(it.typ)
	types_with_methods := items.filter(it.kind in [.method, .static]).map(it.typ)
	// In `module main` (tests, examples) nothing is `pub`: every item counts
	// as public, so tests and their helpers stay together in file order. A
	// file without a `module` line is in `module main` too.
	is_main := !nodes.any(it.kind == .module_decl && it.value != 'main')
	mut types_so_far := []string{}
	mut references := map[string][]int{}
	for mut item in items {
		if item.kind == .type_decl && item.typ !in types_with_methods {
			item.kind = .value
		} else if item.kind in [.static, .method] && item.typ !in local_types {
			item.kind = .ext_method
		}
		if item.kind == .type_decl {
			item.public = false
		} else if item.kind != .header {
			item.public = item.public || is_main
		}
		if item.kind == .type_decl {
			types_so_far << item.typ
		}
		if item.kind == .value && item.is_const && item.public {
			// A constant of a type defined above it (`kitty_key_all`) stays
			// in that type's section.
			if owner := latest_type_used(a, item, types_so_far, mut references) {
				item.kind = .type_const
				item.typ = owner
			}
		}
	}
	return items
}

// parse parses the file at `path` with V's parser, set up as `astquery.parse`
// sets it up. It builds the parser itself because astquery.parse drops the
// parser's diagnostics, and a file with an error comes back with items missing.
fn parse(path string) !&flat.FlatAst {
	mut prefs := pref.new_preferences()
	prefs.enable_globals = true
	// The formatter's settings keep the comments and the end of each function
	// body in the tree.
	prefs.is_fmt = true
	mut p := parser.Parser.new(prefs)
	a := p.parse_file(path)
	for diagnostic in p.diagnostics {
		if diagnostic.severity !in ['warning:', 'notice:'] {
			return error("V's parser reports line ${diagnostic.line}: ${diagnostic.message}")
		}
	}
	return a
}

// top_nodes gives the top-level nodes of the parsed file, in file order.
fn top_nodes(a &flat.FlatAst) []TopNode {
	mut nodes := []TopNode{}
	for raw_id in a.file_node_ids {
		file_node := a.node(flat.NodeId(raw_id))
		if file_node.kind != .file || file_node.children_count == 0 {
			continue
		}
		file := a.source_files[file_node.pos.id] or { continue }
		for id in a.children_of(file_node) {
			node := a.node(id)
			start := file.position(node.pos)
			// A function's position is its name; where its body ends is kept apart.
			end := a.formatter_node_ends[int(id)] or { int(node.pos.end) }
			nodes << TopNode{
				kind:   node.kind
				value:  node.value
				line:   start.line
				column: start.column
				end:    file.position_at(end).line
			}
		}
	}
	return nodes
}

// is_indented reports whether line number `n` (from 1) of `lines` starts with
// a space or a tab.
fn is_indented(lines []string, n int) bool {
	line := lines[n - 1] or { return false }
	return line.len > 0 && line[0] in [` `, `\t`]
}

// comment_lines gives the numbers of the lines that are part of a comment that
// starts a line.
fn comment_lines(a &flat.FlatAst) map[int]bool {
	mut lines := map[int]bool{}
	for comment in a.comments {
		file := a.source_files[comment.pos.id] or { continue }
		start := file.position(comment.pos)
		if start.column == 1 {
			for n in start.line .. start.line + comment.text.count('\n') + 1 {
				lines[n] = true
			}
		}
	}
	return lines
}

// is_lead reports whether line number `n` (from 1) of `lines` can lead an
// item: a blank line, a comment line or an attribute. Attributes are read from
// the text because the parser keeps them without their place.
fn is_lead(lines []string, n int, comments map[int]bool) bool {
	line := lines[n - 1] or { return false }
	return line.trim_space() == '' || comments[n] || line.starts_with('@[')
}

// split cuts `lines` into items, one starting at each line of `starts`. An item
// takes the comment, attribute and blank lines right above its first line,
// back to where the item before it ends, and runs to where the next item's do
// begin. Comment lines after the last item make a trailing item.
fn split(lines []string, starts map[int]TopNode, comments map[int]bool) []Item {
	first_lines := starts.keys().sorted()
	mut lead_starts := []int{}
	for k, first in first_lines {
		mut n := first
		if k > 0 {
			before := starts[first_lines[k - 1]]
			for n - 1 > int_max(before.line, before.end) && is_lead(lines, n - 1, comments) {
				n--
			}
		} else {
			n = 1
		}
		lead_starts << n
	}
	mut items := []Item{}
	for k, first in first_lines {
		mut next := lines.len + 1
		if k + 1 < first_lines.len {
			next = lead_starts[k + 1]
		} else {
			last := starts[first]
			for next - 1 > int_max(first, last.end) && is_lead(lines, next - 1, comments) {
				next--
			}
		}
		node := starts[first]
		head := lines[first - 1]
		kind, typ := classify(node, head)
		items << Item{
			lead:     lines[lead_starts[k] - 1..first - 1]
			body:     lines[first - 1..next - 1]
			first:    first
			kind:     kind
			typ:      typ
			public:   head.starts_with('pub ') // the parser drops visibility
			is_const: node.kind == .const_decl
		}
		if k + 1 == first_lines.len && next <= lines.len {
			items << Item{
				lead:  lines[next - 1..]
				first: lines.len + 1
				kind:  .trailing
			}
		}
	}
	return items
}

// classify gives the kind of the item that `node` starts on line `head`, and
// the type it belongs to.
fn classify(node TopNode, head string) (ItemKind, string) {
	// The parser marks a V function without a body (a built-in like
	// `array.filter`) as an interop one, with `V:` before its name.
	if node.kind == .c_fn_decl && node.value.starts_with('V:') {
		return classify(TopNode{
			...node
			kind:  .fn_decl
			value: node.value[2..]
		}, head)
	}
	match node.kind {
		.fn_decl {
			if node.value.contains('@static@') {
				return .static, base_type(node.value.all_before('@static@'))
			}
			if node.value.contains('.') {
				receiver := node.value.all_before_last('.')
				if receiver.starts_with('C.') {
					return .c_method, receiver
				}
				return .method, base_type(receiver)
			}
			return .free, ''
		}
		.struct_decl, .enum_decl, .interface_decl, .type_decl {
			// Only an interop type (`struct C.Foo`) has a dot in its name. The parser
			// names `enum C.Foo` just `C`, so an enum's name is read from the text.
			name := if node.kind == .enum_decl {
				spelled_name(head, node.column)
			} else {
				node.value
			}
			if name.contains('.') {
				return .header, ''
			}
			return .type_decl, name
		}
		.const_decl, .global_decl, .asm_stmt {
			return .value, ''
		}
		else {
			return .header, ''
		}
	}
}

// spelled_name gives the dotted name that starts at `column` (from 1) of `line`.
fn spelled_name(line string, column int) string {
	mut end := column - 1
	for end < line.len && (line[end].is_alnum() || line[end] in [`_`, `.`]) {
		end++
	}
	return line[column - 1..end]
}

// base_type gives the type a receiver names, without its generic parameters
// (`Stack` for `Stack[T]`). A receiver like `[]string` or `map[string]int`
// isn't a named type and stays as it is.
fn base_type(receiver string) string {
	if receiver.starts_with('[') || receiver.starts_with('map[') {
		return receiver
	}
	return receiver.all_before('[')
}

// latest_type_used gives the last of `types` that the parser finds named in
// `item`'s body, if any. `references` keeps the lines each type is named on.
fn latest_type_used(a &flat.FlatAst, item Item, types []string,
	mut references map[string][]int) ?string {
	last := item.first + item.body.len - 1
	for i := types.len - 1; i >= 0; i-- {
		typ := types[i]
		if typ !in references {
			references[typ] = astquery.references(a, typ).map(it.line)
		}
		if references[typ].any(it >= item.first && it <= last) {
			return typ
		}
	}
	return none
}

// sort_keys gives each item's sort key, following the layout in the header
// comment.
fn sort_keys(items []Item) []i64 {
	types := items.filter(it.kind == .type_decl).map(it.typ)
	ext_types := items.filter(it.kind == .ext_method).map(it.typ)
	return items.map(sort_key(it, types, ext_types))
}

// sort_key orders an item by its section, then by its type's place in the
// file, then by its place within the type's section, as one number.
fn sort_key(item Item, types []string, ext_types []string) i64 {
	type_place := types.index(item.typ)
	mut section := 7
	mut place := -1
	mut order := -1
	match item.kind {
		.header {
			section = 0
		}
		.value {
			if item.public {
				section = 1
			} else {
				section = 6
				order = 0
			}
		}
		.type_decl {
			section, place, order = 2, type_place, 0
		}
		.type_const {
			section, place, order = 2, type_place, 1
		}
		.static {
			section, place = 2, type_place
			order = if item.public { 2 } else { 4 }
		}
		.method {
			section, place = 2, type_place
			order = if item.public { 3 } else { 4 }
		}
		.ext_method {
			section, place = 3, ext_types.index(item.typ)
			order = if item.public { 0 } else { 1 }
		}
		.free {
			if item.public {
				section = 4
			} else {
				section = 6
				order = 1
			}
		}
		.c_method {
			section = 5
		}
		.trailing {}
	}
	return i64(section) * 1_000_000_000 + (place + 1) * 10 + order + 1
}

// is_divider reports whether `line` is a `// --- … ---` section divider.
fn is_divider(line string) bool {
	return line.starts_with('// --- ') && line[7..].ends_with('---')
}

// check gives a message for each item of the file at `path` that is out of
// place, or one saying why the file can't be checked.
fn check(path string) ![]string {
	items := analyse(path, os.read_file(path)!.replace('\r\n', '\n')) or {
		return ['${rel(path)}: not checked: ${err.msg()}']
	}
	keys := sort_keys(items)
	// Keep a longest run of keys already in order (not necessarily adjacent);
	// every other item is one that has to move.
	mut run_len := []int{len: keys.len, init: 1}
	mut prev_in_run := []int{len: keys.len, init: -1}
	for k in 0 .. keys.len {
		for j in 0 .. k {
			if keys[j] <= keys[k] && run_len[j] + 1 > run_len[k] {
				run_len[k] = run_len[j] + 1
				prev_in_run[k] = j
			}
		}
	}
	mut run_end := -1
	for i, n in run_len {
		if run_end < 0 || n > run_len[run_end] {
			run_end = i
		}
	}
	mut in_order := []bool{len: items.len}
	for i := run_end; i >= 0; i = prev_in_run[i] {
		in_order[i] = true
	}
	mut problems := []string{}
	for i, item in items {
		if item.body.len > 0 && !in_order[i] {
			head := item.body[0].all_before('{').trim_space()
			problems << '${rel(path)}:${item.first}: ${describe(item)} is out of place: ${head}'
		}
	}
	return problems
}

// describe says what an item is and where it belongs.
fn describe(item Item) string {
	vis := if item.public { 'public' } else { 'private' }
	typ := item.typ
	return match item.kind {
		.header {
			'C declaration (belongs at the top)'
		}
		.value {
			if item.public {
				'public type or const without methods (belongs before the type sections)'
			} else {
				'private type or const (belongs with the private helpers at the end)'
			}
		}
		.type_decl {
			'type ${typ} (belongs before its methods)'
		}
		.type_const {
			'constant of ${typ} (belongs right after ${typ})'
		}
		.static {
			'${vis} static method of ${typ} (belongs right after ${typ}, before its other methods)'
		}
		.method {
			"${vis} method of ${typ} (belongs in ${typ}'s section, public before private)"
		}
		.ext_method {
			"${vis} method of ${typ} (belongs after this file's type sections)"
		}
		.free {
			if item.public {
				'public function (belongs after the type sections)'
			} else {
				'private function (belongs with the private helpers at the end)'
			}
		}
		.c_method {
			'method on a C struct (belongs before the private helpers)'
		}
		.trailing {
			'item'
		}
	}
}

// rel gives `path` relative to the repository root when it is inside it.
fn rel(path string) string {
	return if path.starts_with(root + '/') { path.all_after(root + '/') } else { path }
}
