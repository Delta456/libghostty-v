module libghostty

// Device attributes and color scheme types (`device.h`).

@[typedef]
struct C.GhosttyDeviceAttributesPrimary {
pub mut:
	conformance_level u16
	features          [64]u16
	num_features      uint
}

@[typedef]
struct C.GhosttyDeviceAttributesSecondary {
pub mut:
	device_type      u16
	firmware_version u16
	rom_cartridge    u16
}

@[typedef]
struct C.GhosttyDeviceAttributesTertiary {
pub mut:
	unit_id u32
}

@[typedef]
struct C.GhosttyDeviceAttributes {
pub mut:
	primary   C.GhosttyDeviceAttributesPrimary
	secondary C.GhosttyDeviceAttributesSecondary
	tertiary  C.GhosttyDeviceAttributesTertiary
}

// ColorScheme is the terminal's light/dark preference (`GhosttyColorScheme`).
pub enum ColorScheme as i32 {
	// light indicates a light color scheme.
	light = 0
	// dark indicates a dark color scheme.
	dark = 1
}

// DA1 conformance levels (Pp parameter, `GHOSTTY_DA_CONFORMANCE_*`).

// da_conformance_vt100 is the DA1 conformance level a VT100 reports.
pub const da_conformance_vt100 = u16(1)

// da_conformance_vt101 is the DA1 conformance level a VT101 reports.
pub const da_conformance_vt101 = u16(1)

// da_conformance_vt102 is the DA1 conformance level a VT102 reports.
pub const da_conformance_vt102 = u16(6)

// da_conformance_vt125 is the DA1 conformance level a VT125 reports.
pub const da_conformance_vt125 = u16(12)

// da_conformance_vt131 is the DA1 conformance level a VT131 reports.
pub const da_conformance_vt131 = u16(7)

// da_conformance_vt132 is the DA1 conformance level a VT132 reports.
pub const da_conformance_vt132 = u16(4)

// da_conformance_vt220 is the DA1 conformance level a VT220 reports.
pub const da_conformance_vt220 = u16(62)

// da_conformance_vt240 is the DA1 conformance level a VT240 reports.
pub const da_conformance_vt240 = u16(62)

// da_conformance_vt320 is the DA1 conformance level a VT320 reports.
pub const da_conformance_vt320 = u16(63)

// da_conformance_vt340 is the DA1 conformance level a VT340 reports.
pub const da_conformance_vt340 = u16(63)

// da_conformance_vt420 is the DA1 conformance level a VT420 reports.
pub const da_conformance_vt420 = u16(64)

// da_conformance_vt510 is the DA1 conformance level a VT510 reports.
pub const da_conformance_vt510 = u16(65)

// da_conformance_vt520 is the DA1 conformance level a VT520 reports.
pub const da_conformance_vt520 = u16(65)

// da_conformance_vt525 is the DA1 conformance level a VT525 reports.
pub const da_conformance_vt525 = u16(65)

// da_conformance_level_2 is the DA1 conformance level for level 2 terminals.
pub const da_conformance_level_2 = u16(62)

// da_conformance_level_3 is the DA1 conformance level for level 3 terminals.
pub const da_conformance_level_3 = u16(63)

// da_conformance_level_4 is the DA1 conformance level for level 4 terminals.
pub const da_conformance_level_4 = u16(64)

// da_conformance_level_5 is the DA1 conformance level for level 5 terminals.
pub const da_conformance_level_5 = u16(65)

// DA1 feature codes (Ps parameters, `GHOSTTY_DA_FEATURE_*`).

// da_feature_columns_132 is the DA1 feature code for 132-column mode.
pub const da_feature_columns_132 = u16(1)

// da_feature_printer is the DA1 feature code for a printer port.
pub const da_feature_printer = u16(2)

// da_feature_regis is the DA1 feature code for ReGIS graphics.
pub const da_feature_regis = u16(3)

// da_feature_sixel is the DA1 feature code for Sixel graphics.
pub const da_feature_sixel = u16(4)

// da_feature_selective_erase is the DA1 feature code for selective erase.
pub const da_feature_selective_erase = u16(6)

// da_feature_user_defined_keys is the DA1 feature code for user-defined keys.
pub const da_feature_user_defined_keys = u16(8)

// da_feature_national_replacement is the DA1 feature code for national replacement character sets.
pub const da_feature_national_replacement = u16(9)

// da_feature_technical_characters is the DA1 feature code for the technical character set.
pub const da_feature_technical_characters = u16(15)

// da_feature_locator is the DA1 feature code for locator (mouse) reports.
pub const da_feature_locator = u16(16)

// da_feature_terminal_state is the DA1 feature code for terminal state interrogation.
pub const da_feature_terminal_state = u16(17)

// da_feature_windowing is the DA1 feature code for windowing.
pub const da_feature_windowing = u16(18)

// da_feature_horizontal_scrolling is the DA1 feature code for horizontal scrolling.
pub const da_feature_horizontal_scrolling = u16(21)

// da_feature_ansi_color is the DA1 feature code for ANSI color.
pub const da_feature_ansi_color = u16(22)

// da_feature_rectangular_editing is the DA1 feature code for rectangular editing.
pub const da_feature_rectangular_editing = u16(28)

// da_feature_ansi_text_locator is the DA1 feature code for ANSI text locator.
pub const da_feature_ansi_text_locator = u16(29)

// da_feature_clipboard is the DA1 feature code for clipboard access (OSC 52).
pub const da_feature_clipboard = u16(52)

// DA2 device type identifiers (Pp parameter, `GHOSTTY_DA_DEVICE_TYPE_*`).

// da_device_type_vt100 is the DA2 device type of a VT100.
pub const da_device_type_vt100 = u16(0)

// da_device_type_vt220 is the DA2 device type of a VT220.
pub const da_device_type_vt220 = u16(1)

// da_device_type_vt240 is the DA2 device type of a VT240.
pub const da_device_type_vt240 = u16(2)

// da_device_type_vt330 is the DA2 device type of a VT330.
pub const da_device_type_vt330 = u16(18)

// da_device_type_vt340 is the DA2 device type of a VT340.
pub const da_device_type_vt340 = u16(19)

// da_device_type_vt320 is the DA2 device type of a VT320.
pub const da_device_type_vt320 = u16(24)

// da_device_type_vt382 is the DA2 device type of a VT382.
pub const da_device_type_vt382 = u16(32)

// da_device_type_vt420 is the DA2 device type of a VT420.
pub const da_device_type_vt420 = u16(41)

// da_device_type_vt510 is the DA2 device type of a VT510.
pub const da_device_type_vt510 = u16(61)

// da_device_type_vt520 is the DA2 device type of a VT520.
pub const da_device_type_vt520 = u16(64)

// da_device_type_vt525 is the DA2 device type of a VT525.
pub const da_device_type_vt525 = u16(65)

// DeviceAttributes is the reply to DA1/DA2/DA3 queries.
pub struct DeviceAttributes {
pub mut:
	// primary (DA1): conformance level and feature list.
	conformance_level u16
	features          []u16 // at most 64
	// secondary (DA2)
	device_type      u16
	firmware_version u16
	rom_cartridge    u16
	// tertiary (DA3)
	unit_id u32
}

// to_c converts the value to its C representation (`C.GhosttyDeviceAttributes` layout)
// for passing to libghostty.
fn (d DeviceAttributes) to_c() C.GhosttyDeviceAttributes {
	mut out := C.GhosttyDeviceAttributes{}
	out.primary.conformance_level = d.conformance_level
	n := if d.features.len > 64 { 64 } else { d.features.len }
	for i in 0 .. n {
		out.primary.features[i] = d.features[i]
	}
	out.primary.num_features = uint(n)
	out.secondary.device_type = d.device_type
	out.secondary.firmware_version = d.firmware_version
	out.secondary.rom_cartridge = d.rom_cartridge
	out.tertiary.unit_id = d.unit_id
	return out
}
