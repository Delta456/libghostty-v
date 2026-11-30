# libghostty.host

Connects libghostty's host hooks to V's standard library, so features that
need help from the host program work without writing callbacks:

- PNG decoding (`stbi`): Kitty graphics images sent as PNG are rejected
  unless a decoder is installed.
- Secure random (`crypto.rand`): an optional override of the system source
  libghostty already uses for Kitty clipboard (OSC 5522) one-time passwords;
  only needed on targets without one.
- Logging (`log`): libghostty's diagnostics go to V's logger.

```v
import libghostty.host

host.install_defaults()! // once, at startup
```

To leave a hook out, pass `png: false`, `random: false` or `logging: false`;
`uninstall_defaults()` removes them again. Each hook (`decode_png`,
`random_secure`, `log_message`) can also be installed on its own, e.g.
`libghostty.sys_set_decode_png(host.decode_png)!`.

The system clipboard handler is in `libghostty.host.system_clipboard`, a
separate module because V's clipboard needs X11 on Linux.
