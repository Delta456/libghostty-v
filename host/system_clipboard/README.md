# libghostty.host.system_clipboard

Connects a terminal's clipboard requests (OSC 52 and the Kitty clipboard
protocol, OSC 5522) to the system clipboard, using V's `clipboard` module.

```v
import libghostty.host.system_clipboard { SystemClipboard }
import libghostty { Terminal }

mut t := Terminal.new()!
defer { t.free() }
mut cb := SystemClipboard.attach(mut t)!
defer { cb.free() }
```

Programs may write to the clipboard; reading is denied by default, because a
program that can read your clipboard can steal what you copied. Allow reads
with `read: .allow`, or decide per request with a `confirm` callback.
A custom `Backend` replaces the system clipboard (tests use one).
