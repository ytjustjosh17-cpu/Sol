class_name DeskKeys
extends RefCounted
## Every key on a computer (Kit.desktop), in one list. The key sheet (F1 or
## ?), Settings > Keys, Earn's quiet key lines and the sidebar's key hints
## all read from here, so they never disagree. main.gd's key functions do
## what this says; desktop_test checks the two match.

## [group, [[key, what it does], ...]]
const GROUPS := [
	["Sections", [
		["1 to 9", "Earn, Business, Goals, My PC, Property, Bank, Items, Achievements, Stats"],
		["0", "Map"],
		["R", "Rebirth"],
		["C", "Casino"],
		["P", "Profile"],
		["Ctrl+,", "Settings"],
	]],
	["Moving around", [
		["Tab", "Next button"],
		["Shift+Tab", "Last button"],
		["Arrows", "Move between buttons and rows"],
		["Enter", "Press the lit button, or a window's main one"],
		["Esc", "Back, or close a window"],
		["Mouse back", "Back"],
	]],
	["Earn", [
		["Space", "Tap the tower"],
	]],
	["Casino", [
		["1 to 9, 0, -, =", "Open a game from the lobby"],
		["Space", "Play"],
		["Up, Down", "Bet more or less"],
		["I", "Rules"],
		["A", "Auto"],
		["Q", "Quick"],
		["M", "Sound on or off"],
		["Esc", "Back to the lobby"],
	]],
	["Window", [
		["F1 or ?", "All keys"],
		["F11", "Full screen"],
		["Alt+Enter", "Full screen"],
	]],
]

## Section keys past the first nine (main.gd's section numbers): 0 the Map
## (1.8), R, C and P. They are left to the game while a casino game is open.
const SECTION_KEYS := {15: KEY_0, 14: KEY_R, 6: KEY_C, 4: KEY_P}

## Earn's empty Recent list shows these first lines.
const EARN := [["Space", "Tap"], ["1 to 9", "Sections"], ["Esc", "Back"], ["F1", "All keys"]]


static func all() -> Array:
	## Every [key, words] pair, in order.
	var out: Array = []
	for g in GROUPS:
		for k in g[1]:
			out.append(k)
	return out


static func key_name(section: int) -> String:
	## "0", "R", "C", "P" for the sections past the first nine, else "".
	if not SECTION_KEYS.has(section):
		return ""
	return OS.get_keycode_string(int(SECTION_KEYS[section]))


static func section_of(code: Key) -> int:
	## The section a letter opens, or -1.
	for s in SECTION_KEYS:
		if int(SECTION_KEYS[s]) == int(code):
			return int(s)
	return -1


static func is_help(k: InputEventKey) -> bool:
	## F1, or "?" on any keyboard (matched by the character, not the key).
	if k == null or k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return false
	return k.keycode == KEY_F1 or k.unicode == 63


static func build_list(cols := 2) -> Control:
	## The groups as quiet panels' worth of rows: a key cap and its words,
	## in `cols` columns (the key sheet uses two, Settings one).
	var grid := GridContainer.new()
	grid.name = "KeyList"
	grid.columns = maxi(1, cols)
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 16)
	for g in GROUPS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		col.add_child(UI.label(String(g[0]), Kit.fs_caption(), UI.sub(), true))
		for k in g[1]:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			var cap := EarnDesk.key_cap(String(k[0]))
			cap.custom_minimum_size.x = 104
			h.add_child(cap)
			var l := UI.label(String(k[1]), Kit.fs_body(), UI.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(l)
			col.add_child(h)
		grid.add_child(col)
	return grid


static func open_sheet() -> void:
	## F1 or ?: every key in one window. Once open, F1 again does nothing.
	## A phone has no keyboard: its sheet would wrap every two letters.
	if not Kit.desktop:
		return
	var list := build_list(2)
	list.set_meta("wide_sheet", true)
	Kit.sheet("Keys", "Each casino game shows its own keys under its main button.", [
		{"text": "Done", "style": "primary"},
	], true, list)
