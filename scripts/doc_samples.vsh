#!/usr/bin/env -S v run

// Type-check the V code samples in the READMEs and in doc comments.
//
// Samples are the ```v blocks of README.md and the modules' READMEs, and the
// // ```v blocks of doc comments in src/, pty/ and host/. A sample with its own
// `fn main` is checked as the complete program it is. Any other sample is a
// fragment: it is checked inside a function, with `libghostty`'s types imported
// by name, and may use the variables in `context` without declaring them (the
// doc text around it introduces them). Add to `context` when a new fragment
// needs one.
//
// Usage: v run scripts/doc_samples.vsh [V module path]. Prints each failing
// sample with V's error and exits 1; prints "doc samples: N ok" otherwise.
// Each `v -check` is stopped after `check_timeout`.
import math
import os
import runtime
import regex
import release
import term
import time
import v.astquery

const root = repo_root()

// context lists the variables a fragment may use without declaring them, in
// the order they become the parameters of the fragment's function.
const context = [
	ContextVar{'t', 'mut t Terminal'},
	ContextVar{'rs', 'mut rs RenderState'},
	ContextVar{'ri', 'ri &RowIterator'},
	ContextVar{'rc', 'rc &RowCells'},
	ContextVar{'row', 'row Row'},
	ContextVar{'cell', 'cell Cell'},
	ContextVar{'style', 'style Style'},
	ContextVar{'palette', 'palette []ColorRGB'},
	ContextVar{'info', 'info ImageInfo'},
	ContextVar{'cell_width', 'cell_width i32'},
	ContextVar{'cell_height', 'cell_height i32'},
	ContextVar{'parser', 'mut parser SGRParser'},
	ContextVar{'data', 'data []u8'},
	ContextVar{'event', 'mut event KeyEvent'},
]

// Functions a fragment may call as placeholders for the reader's own code.
const stubs = 'fn draw(y int, x int, text string, fg ColorRGB, bg ?ColorRGB, st Style) {}\n'
const check_timeout = 300 * time.second

// ContextVar is a variable a fragment may use, and its declaration as a
// function parameter.
struct ContextVar {
	name  string
	param string
}

// Sample is one code block: where it starts (`file:line`), its code, and what
// V's parser finds in it.
struct Sample {
	place string
	code  string
mut:
	shape Shape
}

// Shape is what V's parser finds in a sample.
struct Shape {
	has_main bool
	imports  []Import
	declared []string // names declared with `:=` or as loop variables
	used     []string // every identifier, declared or not
}

// Import is one `import` of a sample, and the lines it takes up.
struct Import {
	mod        string
	names      []string // the names imported with `{ … }`
	first_line int
	last_line  int
}

// Span is the part of the fragments file that holds one fragment's code.
struct Span {
	first int // the line of the fragment's first line of code
	count int
}

fn main() {
	vpath := if os.args.len > 1 { os.args[1] } else { '@vlib|@vmodules' }
	mut samples := collect_samples()!
	types := public_types()!
	tmp := release.private_temp_dir('doc_samples')!
	mut programs := []Sample{}
	mut fragments := []Sample{}
	for i, mut sample in samples {
		sample.shape = read_shape(tmp, i, sample.code)!
		if sample.shape.has_main {
			programs << sample
		} else {
			fragments << sample
		}
	}
	// Each check is a separate `v -check`, so they run side by side: the
	// fragments in one thread, the programs in batches of one per CPU (each V
	// process needs its own memory, so not all at once).
	fragment_check := spawn check_fragments_or_report(tmp, fragments, types, vpath)
	mut failures := []string{}
	batch_size := runtime.nr_jobs()
	for first := 0; first < programs.len; first += batch_size {
		batch := programs[first..math.min(first + batch_size, programs.len)].clone()
		mut checks := []thread []string{}
		for i, program in batch {
			checks << spawn v_check(tmp, 'program${first + i}', program.code, vpath)
		}
		for i, errors in checks.wait() {
			for e in errors {
				failures << '${batch[i].place}: sample line ${e}'
			}
		}
	}
	failures << fragment_check.wait()
	os.rmdir_all(tmp) or {}
	if failures.len > 0 {
		println(failures.join('\n'))
		exit(1)
	}
	println('doc samples: ${samples.len} ok')
}

// collect_samples gives every sample: the README blocks, then the doc comment
// blocks. Doc comment blocks are found by reading the `//` lines, not through
// astquery's declaration docs: those miss samples in a comment that a blank
// line or an attribute separates from its declaration, and drop indentation.
fn collect_samples() ![]Sample {
	mut paths := ['${root}/README.md']
	paths << readmes_in(root)!
	paths << readmes_in('${root}/host')!
	paths << os.walk_ext('${root}/host', '.v').sorted()
	paths << release.files_in('${root}/pty', '.v')!
	paths << release.files_in('${root}/src', '.v')!
	mut samples := []Sample{}
	for path in paths {
		is_readme := path.ends_with('.md')
		prefix := if is_readme { '' } else { '// ' } // a doc comment's line prefix
		lines := os.read_lines(path)!
		for i := 0; i < lines.len; i++ {
			if lines[i] != '${prefix}```v' {
				continue
			}
			// The block runs to the next fence, as long as its lines carry the prefix.
			mut end := i + 1
			for end < lines.len && lines[end].starts_with(prefix.trim_space())
				&& !lines[end].starts_with('${prefix}```') {
				end++
			}
			if end == lines.len || !lines[end].starts_with('${prefix}```') {
				continue
			}
			mut code := []string{}
			for line in lines[i + 1..end] {
				code << if is_readme { line } else { line[2..].trim_string_left(' ') }
			}
			samples << Sample{
				place: '${path.all_after(root + '/')}:${i + 1}'
				code:  code.join('\n') + '\n'
			}
			i = end
		}
	}
	return samples
}

// readmes_in returns the README.md of each folder in `dir`, sorted.
fn readmes_in(dir string) ![]string {
	mut paths := []string{}
	for name in os.ls(dir)!.sorted() {
		path := os.join_path(dir, name, 'README.md')
		if os.is_file(path) {
			paths << path
		}
	}
	return paths
}

// public_types gives every public type of libghostty, for the fragments'
// selective import. It reads the declaration lines, because astquery's
// declarations leave out whether an item is `pub`.
fn public_types() !map[string]bool {
	mut type_re := regex.regex_opt(r'^pub \w+ [A-Z]\w*')!
	mut types := map[string]bool{}
	for path in release.files_in('${root}/src', '.v')! {
		for line in os.read_lines(path)! {
			start, end := type_re.match_string(line)
			if start == 0 && line.fields()[1] in ['struct', 'enum', 'type', 'interface']
				&& !line[end..].starts_with('.') {
				types[line[..end].all_after_last(' ')] = true
			}
		}
	}
	return types
}

// read_shape parses a sample, written to <tmp>/sample<n>.v, with V's parser.
// The parser reads a sample without a `fn main` as a script, so a fragment
// parses as it stands.
fn read_shape(tmp string, n int, code string) !Shape {
	path := os.join_path(tmp, 'sample${n}.v')
	os.write_file(path, code)!
	tree := astquery.parse(path)
	lines := code.split('\n')
	mut has_main := false
	mut imports := []Import{}
	for decl in astquery.declarations(tree) {
		if decl.kind == .fn && decl.name == 'main' && decl.receiver == '' {
			has_main = true
		} else if decl.kind == .import {
			text := lines[decl.line - 1..decl.end_line].join(' ')
			braced := if text.contains('{') { text.all_after('{').all_before_last('}') } else { '' }
			imports << Import{
				mod:        decl.name
				names:      braced.split(',').map(it.trim_space()).filter(it != '')
				first_line: decl.line
				last_line:  decl.end_line
			}
		}
	}
	declared, used := collect_names(code)
	return Shape{
		has_main: has_main
		imports:  imports
		declared: declared
		used:     used
	}
}

// collect_names returns the names a sample declares (with `:=` or as loop
// variables) and every word in it. It reads the text: the parser's public API
// says what a file declares at the top level, not inside a function body.
fn collect_names(code string) ([]string, []string) {
	mut word := regex.regex_opt(r'\w+') or { panic(err) }
	mut assignment := regex.regex_opt(r'\w+\s*:=') or { panic(err) }
	mut loop := regex.regex_opt(r'for \w+(, \w+)? in') or { panic(err) }
	mut declared := []string{}
	for found in assignment.find_all_str(code) {
		declared << word.find_all_str(found).last()
	}
	for found in loop.find_all_str(code) {
		words := word.find_all_str(found)
		declared << words[1..words.len - 1] // the names between `for` and `in`
	}
	return declared, word.find_all_str(code)
}

// check_fragments_or_report runs check_fragments, reporting an error it
// returns as one more failure, so it can run in its own thread.
fn check_fragments_or_report(tmp string, fragments []Sample, types map[string]bool,
	vpath string) []string {
	return check_fragments(tmp, fragments, types, vpath) or { ['fragments: ${err}'] }
}

// repo_root returns the repository whose samples are checked. `@FILE` is fixed
// when the checker is compiled, so the binary `make doc-samples` builds as
// `<root>/build/tools/doc_samples` finds its repository from its own path;
// under `v run` the binary lives in a temporary folder and the script's folder
// is used.
fn repo_root() string {
	tools := os.dir(os.real_path(os.executable()))
	if os.file_name(tools) == 'tools' && os.file_name(os.dir(tools)) == 'build' {
		return os.dir(os.dir(tools))
	}
	return os.dir(os.dir(os.real_path(@FILE)))
}

// v_check writes code to <tmp>/<name>/main.v and returns V's errors for it, as
// `<line>: <message>`. V's output goes to files, so a full pipe can't stall it.
fn v_check(tmp string, name string, code string, vpath string) []string {
	path := os.join_path(tmp, name, 'main.v')
	os.mkdir(os.dir(path)) or {}
	os.write_file(path, code) or { return ['0: ${err}'] }
	mut p := os.new_process('/bin/sh')
	p.set_args(['-c', 'exec v -check -path "\$1" "\$2" >"\$2.out" 2>"\$2.err"', 'sh', vpath, path])
	p.run()
	sw := time.new_stopwatch()
	for p.is_alive() && sw.elapsed() < check_timeout {
		time.sleep(20 * time.millisecond)
	}
	timed_out := p.is_alive()
	p.signal_kill()
	p.wait()
	output := (os.read_file(path + '.out') or { '' }) + (os.read_file(path + '.err') or { '' })
	mut error_re := regex.regex_opt(r'\.v:(\d+):\d+: error: ') or { panic(err) }
	mut errors := []string{}
	for line in term.strip_ansi(output).split_into_lines() {
		start, end := error_re.find(line)
		if start >= 0 {
			errors << '${error_re.get_group_by_id(line, 0)}: ${line[end..]}'
		}
	}
	if (timed_out || p.code != 0) && errors.len == 0 {
		msg := if timed_out {
			'v -check timed out after ${check_timeout}'
		} else {
			output.trim_space()
		}
		errors << '0: ' + if msg == '' { 'v -check failed' } else { msg }
	}
	return errors
}

// check_fragments checks all fragments in one file, each in a function of its
// own after the imports, and gives a failure for each of V's errors.
fn check_fragments(tmp string, fragments []Sample, types map[string]bool, vpath string) ![]string {
	mut imports := map[string][]string{} // imported names, by module
	mut funcs := ''
	mut spans := []Span{}
	for i, fragment in fragments {
		shape := fragment.shape
		mut import_lines := map[int]bool{}
		for imp in shape.imports {
			for line in imp.first_line .. imp.last_line + 1 {
				import_lines[line] = true
			}
			if imp.mod == 'libghostty' {
				continue // libghostty's types are imported below
			}
			// One import per module: V rejects the same module twice.
			imports[imp.mod] << imp.names.filter(it !in imports[imp.mod])
		}
		mut body := []string{}
		for j, line in fragment.code.trim_right('\n').split('\n') {
			if j + 1 !in import_lines {
				body << line
			}
		}
		text := body.join('\n')
		mut params := []string{}
		for variable in context {
			if variable.name in shape.used && variable.name !in shape.declared {
				params << variable.param
			}
		}
		funcs += 'fn sample_${i}(${params.join(', ')}) ! {\n'
		spans << Span{funcs.count('\n') + 1, body.len}
		funcs += text + '\n}\n\n'
	}
	mut header := ['import libghostty { ${types.keys().sorted().join(', ')} }']
	for mod in imports.keys().sorted() {
		names := imports[mod].sorted().join(', ')
		// A module imported without names gets a plain `import m`.
		header << 'import ${mod} { ${names} }'.replace(' {  }', '')
	}
	header_src := header.join('\n') + '\n\nfn main() {}\n\n' + stubs + '\n'
	offset := header_src.count('\n')
	mut failures := []string{}
	for e in v_check(tmp, 'fragments', header_src + funcs, vpath) {
		line := e.all_before(': ').int()
		msg := e.all_after(': ')
		failures << fragment_failure(line, msg, fragments, spans, offset)
	}
	return failures
}

// fragment_failure reports V's error at `line` of the fragments file against
// the fragment that holds that line, or against the wrapper code around them.
fn fragment_failure(line int, msg string, fragments []Sample, spans []Span, offset int) string {
	for j, span in spans {
		start := span.first + offset
		if line >= start && line < start + span.count {
			return '${fragments[j].place}: sample line ${line - start + 1}: ${msg}'
		}
	}
	return 'doc sample wrapper line ${line}: ${msg}'
}
