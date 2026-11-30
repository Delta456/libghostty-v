module libghostty

// Mods is a set of keyboard modifiers (`GhosttyMods`):
// `mods: .ctrl | .shift`, `m.has(.alt)`. The `*_side` flags say the right-hand
// key is the one pressed and only count together with their modifier.
@[flag]
pub enum Mods as u16 {
	shift      // Shift is pressed.
	ctrl       // Control is pressed.
	alt        // Alt/Option is pressed.
	super      // Super/Command/Windows is pressed.
	caps_lock  // Caps Lock is active.
	num_lock   // Num Lock is active.
	shift_side // the right Shift (with .shift).
	ctrl_side  // the right Ctrl (with .ctrl).
	alt_side   // the right Alt (with .alt).
	super_side // the right Super (with .super).
}

// Mods.empty returns a `Mods` with no flags set. Use it in your code,
// where V does not resolve the built-in `Mods.zero()`.
pub fn Mods.empty() Mods {
	return Mods.zero()
}

// names returns the set modifiers joined with `+`, in a stable order:
// `(Mods.shift | .ctrl).names() == 'shift+ctrl'`; '' for none. It is the
// format `parse_mods` reads.
pub fn (m Mods) names() string {
	mut parts := []string{}
	for e in mod_names {
		if m.has(e.bit) {
			parts << e.name
		}
	}
	return parts.join('+')
}

// parse_mods parses a `+` or `,` separated list of modifier names, as made
// by `Mods.names()`, plus the aliases `cmd`/`command` (super), `opt`/`option`
// (alt) and `control` (ctrl). Whitespace and empty tokens are ignored; an
// empty string gives no modifiers.
pub fn parse_mods(s string) !Mods {
	mut out := Mods.zero()
	for raw in s.replace(',', '+').split('+') {
		tok := raw.trim_space()
		if tok == '' {
			continue
		}
		bit := match tok {
			'cmd', 'command' { Mods.super }
			'opt', 'option' { Mods.alt }
			'control' { Mods.ctrl }
			else { mod_bit(tok) or { return error('libghostty: unknown modifier "${tok}"') } }
		}
		out.set(bit)
	}
	return out
}

// mod_names lists every modifier with its name, in the order `names` uses.
const mod_names = [
	ModName{.shift, 'shift'},
	ModName{.ctrl, 'ctrl'},
	ModName{.alt, 'alt'},
	ModName{.super, 'super'},
	ModName{.caps_lock, 'caps_lock'},
	ModName{.num_lock, 'num_lock'},
	ModName{.shift_side, 'shift_side'},
	ModName{.ctrl_side, 'ctrl_side'},
	ModName{.alt_side, 'alt_side'},
	ModName{.super_side, 'super_side'},
]!

struct ModName {
	bit  Mods
	name string
}

fn mod_bit(name string) ?Mods {
	for e in mod_names {
		if e.name == name {
			return e.bit
		}
	}
	return none
}
