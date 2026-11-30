module libghostty

// KittyKeyFlags is the Kitty keyboard protocol flag set (`GhosttyKittyKeyFlags`).
// No flags (`KittyKeyFlags.empty()`) means the protocol is off.
@[flag]
pub enum KittyKeyFlags as u8 {
	disambiguate      // disambiguate escape codes
	report_events     // report key press, repeat and release
	report_alternates // report alternate key codes
	report_all        // report all keys, including ones the terminal handles
	report_associated // report the text a key produces
}

// kitty_key_all enables every Kitty keyboard protocol flag.
pub const kitty_key_all = KittyKeyFlags.disambiguate | .report_events | .report_alternates | .report_all | .report_associated

// KittyKeyFlags.empty returns a `KittyKeyFlags` with no flags set. Use it in your code,
// where V does not resolve the built-in `KittyKeyFlags.zero()`.
pub fn KittyKeyFlags.empty() KittyKeyFlags {
	return KittyKeyFlags.zero()
}
