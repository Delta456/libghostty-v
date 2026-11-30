// shell_integration: what shells tell a terminal besides text: hyperlinks,
// prompt and output marks, the working directory; and a cell followed into
// the scrollback.
//
// ```sh
// make run-shell-integration
// ```
module main

import libghostty { Formatter, Terminal }

const cols = 32

// OSC 133 ; A: a prompt starts here.
const prompt_start = '\x1b]133;A\x07'

// OSC 133 ; B: what the user types starts here.
const input_start = '\x1b]133;B\x07'

// OSC 133 ; C: the command's output starts here.
const output_start = '\x1b]133;C\x07'

// OSC 133 ; D ; 0: the command finished with exit code 0.
const command_done = '\x1b]133;D;0\x07'

fn main() {
	hyperlinks()!
	semantic_prompts()!
	working_directory()!
	tracked_cell()!
}

// hyperlinks: a link is invisible text attached to cells, which a terminal
// looks up when the user clicks one.
fn hyperlinks() ! {
	println('1. Hyperlinks (OSC 8)')
	mut t := Terminal.new(cols: cols, rows: 2)!
	defer { t.free() }
	t.vt_write_string('Read the ' + link('https://ghostty.org/docs', 'docs') + ' first.')
	text := row_text(t, 0)!
	println('  screen shows: "${text}"')
	// "docs" starts at column 9, after "Read the ".
	on_docs := t.grid_ref(libghostty.point_active(9, 0))!.hyperlink_uri() or { '' }
	println('  click on "docs" opens: ${on_docs}')
}

// semantic_prompts: the shell marks where its prompt, the typed command
// and the command's output are, so the terminal can tell them apart.
fn semantic_prompts() ! {
	println('\n2. Semantic prompts (OSC 133)')
	mut t := Terminal.new(
		cols:               cols
		rows:               5
		on_semantic_prompt: fn (mut _ Terminal, ev libghostty.SemanticPrompt) {
			code := if ev.has_exit_code { ', exit code ${ev.exit_code}' } else { '' }
			println('  shell marked: ${ev.kind}${code}')
		}
	)!
	defer { t.free() }
	t.vt_write_string(prompt_start + '$ ' + input_start + 'ls\r\n' + output_start)
	t.vt_write_string('notes.txt\r\nsrc\r\n' + command_done)
	t.vt_write_string(prompt_start + '$ ' + input_start)
	for y in 0 .. 4 {
		text := row_text(t, y)!
		kind := t.grid_ref(libghostty.point_active(0, u32(y)))!.cell()!.semantic()!
		println('  row ${y} "${text}" starts with ${kind}')
	}
	typed := t.grid_ref(libghostty.point_active(2, 0))!.cell()!.semantic()!
	println('  the "ls" on row 0 is ${typed}')
	// Selecting a command's output, e.g. to copy it, from any row inside it.
	sel := t.select_output(t.grid_ref(libghostty.point_active(0, 1))!) or {
		return error('no command output at row 1')
	}
	mut f := Formatter.new(t, selection: sel)!
	defer { f.free() }
	output := f.format_string()!.replace('\n', ' + ')
	println('  output of "ls": ${output}')
	at_prompt := t.cursor_at_prompt()!
	println('  cursor is at a prompt again: ${at_prompt}')
}

// working_directory: the shell reports its directory as a file:// URL, so a
// new tab can open in the same place.
fn working_directory() ! {
	println('\n3. Working directory (OSC 7)')
	mut t := Terminal.new(
		cols:           cols
		rows:           2
		on_pwd_changed: fn (mut t Terminal) {
			pwd := t.pwd() or { '?' }
			println('  shell moved to: ${pwd}')
		}
	)!
	defer { t.free() }
	t.vt_write_string(report_pwd('/home/user'))
	t.vt_write_string(report_pwd('/home/user/src'))
}

// tracked_cell: a tracked grid ref follows its cell while new output pushes
// it into the scrollback, where a plain point would point at other text.
fn tracked_cell() ! {
	println('\n4. Tracked grid refs')
	mut t := Terminal.new(cols: cols, rows: 3)!
	defer { t.free() }
	t.vt_write_string('error: disk full\r\n')
	mut tracked := t.track_grid_ref(libghostty.point_active(7, 0))!
	defer { tracked.free() }
	t.vt_write_string('one\r\ntwo\r\nthree\r\nfour\r\nfive\r\n')
	println('  5 more lines pushed "error: disk full" into the scrollback')
	letter := tracked.snapshot()!.text()!
	history_row := tracked.point(.history)!.y
	println('  tracked cell still holds "${letter}", now at history row ${history_row}')
	on_screen := if _ := tracked.point(.active) { 'yes' } else { 'no' }
	println('  still on the visible screen: ${on_screen}')
}

// link returns `text` linked to `url` (OSC 8).
fn link(url string, text string) string {
	return '\x1b]8;;${url}\x1b\\${text}\x1b]8;;\x1b\\'
}

// report_pwd returns the OSC 7 sequence a shell sends after `cd path`.
fn report_pwd(path string) string {
	return '\x1b]7;file://host${path}\x1b\\'
}

// row_text returns the text of row `y` of the active screen.
fn row_text(t &Terminal, y int) !string {
	ref := t.grid_ref(libghostty.point_active(0, u32(y)))!
	line := t.select_line(ref: ref) or { return '' }
	mut f := Formatter.new(t, selection: line)!
	defer { f.free() }
	return f.format_string()!
}
