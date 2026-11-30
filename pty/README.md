# libghostty.pty

Runs a program in a pseudo-terminal (POSIX `posix_openpt`), so its output can be
fed to a terminal and its input written back, the way a terminal emulator
does. It doesn't import libghostty itself, so any program can use it.

```v
import libghostty.pty { Pty }
import libghostty { Terminal }

mut p := Pty.start(['ls', '--color=always'], cols: 80, rows: 24)!
defer { p.free() }
mut t := Terminal.new(cols: 80, rows: 24)!
defer { t.free() }
t.on_write_pty(fn [mut p] (mut _ Terminal, data []u8) {
	p.write(data) or {} // replies to queries go back to the program
})
code := p.copy_to(mut t)! // feed all output until the program exits
```

- `Pty.start`, `Pty.start_shell`, `SpawnConfig` (size, environment, working
  directory).
- `Pty`: `read`, `read_timeout`, `wait_readable`, `write`, `write_string`,
  `resize`, `exit_code`, `wait`, `kill`, `copy_to`, `fd`, `free`, and
  `flush` / `pending` for your own event loop.

Writing never blocks: input the program can't take yet (a large paste, say)
is queued and sent while you read its output, so a program that echoes its
input can't stall your app.

Linux, macOS and the BSDs. Windows (ConPTY) is not supported.
