module main

import libghostty { SysLogLevel, Terminal }

struct LogSink {
mut:
	lines []string
}

fn test_sys_set_log_callback() {
	mut sink := &LogSink{}
	libghostty.sys_set_log(fn [mut sink] (level SysLogLevel, scope string, message string) {
		sink.lines << '${level}(${scope}): ${message}'
	})!
	// Unimplemented sequences may be logged (depending on the build mode);
	// either way this must not crash.
	mut t := Terminal.new(cols: 10, rows: 2)!
	t.vt_write_string('\x1b[?9999h\x1b]9999;x\x07\x1b[999z')
	t.free()
	eprintln('sys log captured ${sink.lines.len} line(s)')
	for l in sink.lines {
		assert l.len > 0
	}
	libghostty.sys_set_log(none)!
}
