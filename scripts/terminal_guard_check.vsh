#!/usr/bin/env -S v run

// Check that every C call that changes a terminal, or runs its callbacks, is guarded.
//
// libghostty doesn't notice a callback (or a writer the bindings stream into)
// changing the terminal that is running it. The bindings refuse that in V:
// `Terminal.enter` / `leave` around calls that run callbacks, and
// `check_idle` before calls that change the terminal (see AGENTS.md,
// "Re-entrancy"). A guard added at some sites and not at others is easy to
// miss, so every `fn C.ghostty_*` the module declares is classified in
// `scripts/terminal_calls.txt`, and this script checks each call site:
//
//   none       touches no terminal (encoders, parsers, colors, ...)
//   read       only reads a terminal; allowed anywhere
//   track      registers or drops a pin or search in the terminal's page list;
//              allowed anywhere (see the table's header)
//   release    frees a terminal; `Terminal.free` checks for itself that the
//              terminal isn't busy
//   change     changes a terminal: the calling function must call
//              `check_idle`, `enter` or `before_update`
//   callbacks  can run the terminal's callbacks or a V reader/writer: the
//              calling function must call `enter` or `while_reading`
//
// A call site may instead carry a `// terminal-guard: <reason>` line in the
// comment block directly above it, saying where the guard is or why none is
// needed. A C function declared in src/ but missing from the table, or listed
// but no longer declared, is an error, so a new binding can't skip the
// question.
//
// Declarations, call sites and guard calls come from V's parser (`v.astquery`),
// so a name in a comment or a string is neither a call nor a guard: a guard
// counts only where the code calls it. Comments aren't in the AST, so the
// `// terminal-guard:` exemption is read from the source lines. The check finds
// a guard anywhere in the calling function, not that the guard runs before the
// call, and it reads only src/.
//
// Usage: v run scripts/terminal_guard_check.vsh [--list]   (--list prints every site)
// `make vet` builds it once into build/tools/ and runs the binary.
import os
import v.astquery
import v.flat

const root = repo_root()
const table_path = os.join_path(root, 'scripts', 'terminal_calls.txt')
const classes = ['none', 'read', 'track', 'release', 'change', 'callbacks']
// guards are spelled as they are called: `name(` is a function or method call,
// `.name(` only a method call (`enter` is also a key name).
const guards = {
	'change':    ['check_idle(', '.enter(', 'before_update(']
	'callbacks': ['.enter(', 'while_reading(']
}
const exemption = '// terminal-guard:'

fn main() {
	table, mut errors := read_table()!
	list := '--list' in os.args
	mut declared := map[string]bool{}
	mut unguarded := []string{}
	files := os.ls(os.join_path(root, 'src'))!.filter(it.ends_with('.v')).sorted()
	parsed := files.map(SourceFile.parse(it)!)
	for file in parsed {
		for name in file.c_functions() {
			declared[name] = true
		}
	}
	mut names := declared.keys()
	names << table.keys().filter(it !in declared)
	for file in parsed {
		for site in file.call_sites(names) {
			cls := table[site.name] or { 'None' }
			func := file.enclosing(site.line)
			header := if func.line > 0 {
				file.lines[func.line - 1].trim_space()
			} else {
				'(top level)'
			}
			if list {
				println('src/${file.name}:${site.line}: ${site.name} [${cls}] in ${header}')
			}
			if cls !in guards || file.exempt(site.line) {
				continue
			}
			if func.line == 0 || !guards[cls].any(file.calls_in(it, func)) {
				unguarded << 'src/${file.name}:${site.line}: ${site.name} (${cls}) is called in ' +
					'`${header}` without ${guards[cls].join(' or ')}'
			}
		}
	}
	for name in declared.keys().filter(it !in table).sorted() {
		errors << '${name}: declared in src/ but not classified in scripts/terminal_calls.txt'
	}
	for name in table.keys().filter(it !in declared).sorted() {
		errors << '${name}: classified in scripts/terminal_calls.txt but not declared in src/'
	}
	errors << unguarded
	for e in errors {
		println(e)
	}
	exit(if errors.len > 0 { 1 } else { 0 })
}

// repo_root returns the repository the checker works on. `@FILE` is fixed when
// the checker is compiled, so the binary `make vet` builds as
// `<root>/build/tools/<name>` finds its repository from its own path; under
// `v run` the binary lives in a temporary folder and the script's folder is used.
fn repo_root() string {
	tools := os.dir(os.real_path(os.executable()))
	if os.file_name(tools) == 'tools' && os.file_name(os.dir(tools)) == 'build' {
		return os.dir(os.dir(tools))
	}
	return os.dir(os.dir(os.real_path(@FILE)))
}

// read_table reads scripts/terminal_calls.txt into a map from C function name
// to class, and returns the errors found in its lines.
fn read_table() !(map[string]string, []string) {
	mut table := map[string]string{}
	mut errors := []string{}
	for i, line in os.read_lines(table_path)! {
		f := line.all_before('#').fields()
		if f.len == 0 {
			continue
		}
		if f.len != 2 || f[1] !in classes {
			errors << '${table_path}:${i + 1}: want "<function> <class>", ' +
				'class one of ${classes.join(', ')}'
			continue
		}
		if f[0] in table {
			errors << '${table_path}:${i + 1}: ${f[0]} is listed twice'
		}
		table[f[0]] = f[1]
	}
	return table, errors
}

// SourceFile is one parsed file of src/: its AST, its declarations in source
// order, and its lines for the comments the AST leaves out.
struct SourceFile {
	name  string
	text  string
	lines []string
	ast   &flat.FlatAst
	decls []astquery.Declaration
}

// SourceFile.parse parses `src/<name>`.
fn SourceFile.parse(name string) !SourceFile {
	path := os.join_path(root, 'src', name)
	text := os.read_file(path)!
	ast := astquery.parse(path)
	mut decls := astquery.declarations(ast)
	decls.sort(a.line < b.line)
	return SourceFile{
		name:  name
		text:  text
		lines: text.split_into_lines()
		ast:   ast
		decls: decls
	}
}

// c_functions returns the `ghostty_*` C functions the file declares. The
// parser names a declaration `fn C.ghostty_x` as `C:ghostty_x`.
fn (f &SourceFile) c_functions() []string {
	return f.decls.filter(it.kind == .fn && it.name.starts_with('C:ghostty_')).map(it.name[2..])
}

// CallSite is one mention of a C function outside its declaration.
struct CallSite {
	name   string
	line   int
	column int
}

// call_sites returns the mentions of the C functions `names` in the file, in
// source order. A V function of the same name is not a C call, so the parser's
// position must follow `C.`. The text search only skips files that can't
// mention a name; the parser decides what is a mention.
fn (f &SourceFile) call_sites(names []string) []CallSite {
	mut sites := []CallSite{}
	for name in names {
		if !f.text.contains(name) {
			continue
		}
		for o in astquery.references(f.ast, name) {
			if !o.declaration && f.at(o.line, o.column - 2, o.column) == 'C.' {
				sites << CallSite{name, o.line, o.column}
			}
		}
	}
	sites.sort_with_compare(fn (a &CallSite, b &CallSite) int {
		if a.line != b.line {
			return a.line - b.line
		}
		return a.column - b.column
	})
	return sites
}

// at returns the text of 1-based `line` from 1-based column `from` up to, not
// including, column `to`, or '' when that range is not on the line.
fn (f &SourceFile) at(line int, from int, to int) string {
	if line < 1 || line > f.lines.len || from < 1 || to - 1 > f.lines[line - 1].len {
		return ''
	}
	return f.lines[line - 1][from - 1..to - 1]
}

// Span is the lines of a function, 1-based and inclusive; line 0 means none.
struct Span {
	line int
	end  int
}

// enclosing returns the span of the V function or method whose body holds
// `line`; a call in a closure belongs to the function that contains it. The
// parser reports only a function's signature line as its end, so a function
// runs until the next declaration of the file (or its end).
fn (f &SourceFile) enclosing(line int) Span {
	for i, d in f.decls {
		if d.kind !in [.fn, .method] || d.name.starts_with('C:') || d.line > line {
			continue
		}
		mut end := f.lines.len
		for next in f.decls[i + 1..] {
			if next.line > d.line {
				end = next.line - 1
				break
			}
		}
		end = int_max(end, d.end_line)
		if line <= end {
			return Span{d.line, end}
		}
	}
	return Span{}
}

// calls_in reports whether the code inside `span` calls `guard`, spelled as in
// `guards`: a mention of the name that the parser reads as a function (`ident`)
// or a method (`selector`), followed by its argument list.
fn (f &SourceFile) calls_in(guard string, span Span) bool {
	kinds := if guard.starts_with('.') { ['selector'] } else { ['ident', 'selector'] }
	for o in astquery.references(f.ast, guard.trim('.(')) {
		if !o.declaration && o.line >= span.line && o.line <= span.end
			&& o.node_kind in kinds && f.at(o.line, o.end_column, o.end_column + 1) == '(' {
			return true
		}
	}
	return false
}

// exempt reports whether the comment block directly above `line` holds a
// `// terminal-guard:` line.
fn (f &SourceFile) exempt(line int) bool {
	mut j := line - 2
	for j >= 0 && f.lines[j].trim_space().starts_with('//') {
		if f.lines[j].trim_space().starts_with(exemption) {
			return true
		}
		j--
	}
	return false
}
