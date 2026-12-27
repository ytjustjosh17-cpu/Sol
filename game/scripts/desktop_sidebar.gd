class_name DeskSidebar
extends Control
## The desktop navigation (Kit.desktop): the sun and the name at the top,
## then every section under three quiet headings (Play, Money, You), and
## Settings and Quit at the foot. Labels show from Kit.SIDEBAR_AT units wide,
## the first nine with the number key that opens them at the right; below
## that it is a strip of icons with tooltips. A short window tightens the
## rows, and a very short one scrolls the list (Settings and Quit stay put).
## Keys 1 to 9 pick the same sections (main.gd, key_section()), R, C and
## P the rest (DeskKeys.SECTION_KEYS), Ctrl+, opens Settings. Casino
## shows from the start: dim with a lock until it opens, and a click then
## shows its locked page (as Items does). Quit asks first only while a
## casino round is in play or a window is open. It also brings the
## keyboard focus helper (DeskFocus).

signal section_selected(index: int)
signal quit_pressed

# [heading, [[index (main.gd's section), icon, label], ...]]. Indices 0 to 4
# are NavBar.TABS (2, Invest, has no item: My PC and Property stand in
# for it), 5 Goals, 6 Casino, 7 Settings, 8 and up the 1.4 sections (10 unused;
# 15 was the town map, 1.8 to 1.9).
const GROUPS := [
	["Play", [[0, "earn", "Earn"], [1, "business", "Business"], [5, "goal", "Goals"]]],
	["Money", [[8, "desktop", "My PC"], [9, "home", "Property"],
		[11, "bank", "Bank"], [3, "items", "Items"]]],
	["You", [[12, "trophy", "Achievements"], [13, "stats", "Stats"], [14, "sparkle", "Rebirth"],
		[6, "diamond", "Casino"], [4, "profile", "Profile"]]],
]
const SETTINGS := [7, "gear", "Settings"]
const ITEM_H := 40.0         # a row where the window is tall enough for all of them (760 units)
const ITEM_H_TIGHT := 30.0   # the least on a short window (under it the list scrolls)
const HEAD_H := 24.0         # a heading, 20 once the rows are under HEAD_FULL_AT
const HEAD_H_TIGHT := 20.0
const HEAD_FULL_AT := 36.0

var _btns := {}      # index -> Button
var _icons := {}     # index -> Icon
var _labels := {}    # index -> Label
var _dots := {}      # index -> Panel
var _keys := {}      # index -> Label (the key that opens it)
var _tips := {}      # index -> the tooltip without a dot's reason
var _want_dot := {}
var _heads: Array = []   # [Label, hairline] per heading
var _active := 0
var _full := true
var _row_h := ITEM_H
var _word: Label
var _sun: Control
const MARK_R := 8.0   # the Split sun's disc radius: 23 x 18 px
const MARK_X := 20.0
var _list: ScrollContainer
var quit_btn: Button
var _quit_icon: Icon
var _quit_label: Label
var _locked := {}    # index -> true while the section is shut (Casino before it opens)
var _badge_why := {}   # index -> the dot's reason (kept for the tooltip when keys renumber)
var _why := {}       # index -> when a shut section opens (C1: "Opens at £50K net worth")
var key_focus: DeskFocus


static func order() -> Array:
	## Every section in the order shown (not Settings).
	var out: Array = []
	for g in GROUPS:
		for it in g[1]:
			out.append(int(it[0]))
	return out


static var _live: Array = []   # the sections showing open now (a hidden or locked one has no number); empty until a sidebar knows


static func numbered() -> Array:
	## The sections keys 1 to 9 count through: the ones showing open, in the
	## order shown, less those with a key of their own (R, C and P). A hidden
	## or locked section takes no number, so the icons and the keys agree.
	return order().filter(func(i): return not DeskKeys.SECTION_KEYS.has(int(i)) and (_live.is_empty() or _live.has(int(i))))


static func key_section(n: int) -> int:
	## The section number key n (1 to 9) opens, or -1.
	var o := numbered()
	return int(o[n - 1]) if n >= 1 and n <= mini(9, o.size()) else -1


static func key_of(i: int) -> String:
	## The key shown beside a section ("1" to "9", "R", "C", "P", "Ctrl+,"), or "".
	if i == 7:
		return "Ctrl+,"
	if DeskKeys.SECTION_KEYS.has(i):
		return DeskKeys.key_name(i)
	var p := numbered().find(i)
	if p >= 0 and p < 9:
		return str(p + 1)
	return ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.DESK_SIDE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var edge := ColorRect.new()
	edge.color = UI.DESK_LINE
	edge.anchor_left = 1.0
	edge.anchor_right = 1.0
	edge.anchor_bottom = 1.0
	edge.offset_left = -1.0
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(edge)
	# The mark: the Split sun (SunMark) and the name, on the status bar's line.
	_sun = SunMark.new(MARK_R)
	_sun.position = Vector2(MARK_X, roundf((Kit.TOPBAR_H - _sun.size.y) * 0.5))
	add_child(_sun)
	_word = UI.display("SOL", 22)
	_word.position = Vector2(52, (Kit.TOPBAR_H - 30.0) * 0.5)
	add_child(_word)
	var egg := LogoEgg.new()   # a secret: ten clicks on the mark
	egg.name = "LogoEgg"
	egg.position = Vector2.ZERO
	egg.size = Vector2(120, Kit.TOPBAR_H)
	add_child(egg)
	var outer := VBoxContainer.new()
	outer.name = "Items"
	outer.add_theme_constant_override("separation", 2)
	outer.anchor_right = 1.0
	outer.anchor_bottom = 1.0
	outer.offset_left = 10
	outer.offset_right = -11
	outer.offset_top = Kit.TOPBAR_H + 4.0
	outer.offset_bottom = -10
	add_child(outer)
	_list = ScrollContainer.new()
	_list.name = "List"
	_list.scroll_deadzone = 10   # (rule R2; a mouse never drags)
	_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(_list)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(col)
	for g in GROUPS:
		col.add_child(_heading(String(g[0])))
		for it in g[1]:
			col.add_child(_item(it))
	outer.add_child(DeskUI.hairline())
	outer.add_child(_item(SETTINGS))
	outer.add_child(_quit())
	quit_btn.visible = not WebHost.on()   # 1.9: a browser tab is closed by the browser (the game saves as it goes)
	resized.connect(_fit_height)
	set_active(0)
	_renumber()
	# Casino opens mid-game (the Rebirth tree): show it open within a second.
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(func():
		if _locked.has(6) and Game.casino_open():
			set_shown(6, true))
	add_child(t)
	key_focus = DeskFocus.new()
	key_focus.name = "KeyFocus"
	add_child(key_focus)


func _heading(text: String) -> Control:
	## A quiet group name; in the icon strip, a short line instead.
	var box := Control.new()
	box.custom_minimum_size = Vector2(0, HEAD_H)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.label(text, Kit.fs_caption(), UI.faint(), true)
	l.name = "Heading"
	l.position = Vector2(12, 0)
	l.size = Vector2(160, HEAD_H)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l)
	var line := ColorRect.new()
	line.color = UI.DESK_LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = Vector2(12, 12)
	line.size = Vector2(20, 1)
	line.visible = false
	box.add_child(line)
	_heads.append([l, line, box])
	return box


func _item(it: Array) -> Button:
	var i := int(it[0])
	var b := Button.new()
	b.name = "Section%d" % i
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, ITEM_H)
	b.set_meta("own_hover", true)
	var k := key_of(i)
	b.tooltip_text = String(it[2]) + ("  (%s)" % k if k != "" else "")
	_tips[i] = b.tooltip_text
	b.pressed.connect(func():
		if _locked.has(i) and not (i == 6 and Game.casino_open()):
			_open_locked(i)
		else:
			section_selected.emit(i)
			if key_focus != null and key_focus.on:
				key_focus.into_page())
	var ic := Icon.new(String(it[1]), UI.sub(), 18.0)
	ic.position = Vector2(12, (ITEM_H - 18.0) * 0.5)
	b.add_child(ic)
	var l := UI.label(String(it[2]), Kit.fs_body(), UI.sub(), true)
	l.position = Vector2(42, 0)
	l.size = Vector2(140, ITEM_H)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l)
	# The key that opens it, quiet at the right ("1" to "9", "Ctrl+,"):
	# shown, not only in the tooltip.
	var key := UI.label(k, Kit.fs_caption(), UI.faint())
	key.name = "Key"
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key.anchor_left = 1.0
	key.anchor_right = 1.0
	key.anchor_bottom = 1.0
	key.offset_left = -64.0
	key.offset_right = -12.0
	b.add_child(key)
	_keys[i] = key
	var dot := Panel.new()
	dot.add_theme_stylebox_override("panel", UI.box(UI.RED, 3))
	dot.size = Vector2(6, 6)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.visible = false
	b.add_child(dot)
	b.resized.connect(func(): _place_dot(i))
	b.mouse_entered.connect(func(): _paint(i, true))
	b.mouse_exited.connect(func(): _paint(i, false))
	_btns[i] = b
	_icons[i] = ic
	_labels[i] = l
	_dots[i] = dot
	_want_dot[i] = false
	return b


func _quit() -> Button:
	## Quit: saves the game at once (the same save as closing the window)
	## and closes Sol. Quiet, never red, and not a section (not in _btns).
	var b := Button.new()
	b.name = "Quit"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, ITEM_H)
	b.set_meta("own_hover", true)
	b.tooltip_text = "Quit (saves first)"
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	b.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 8))
	b.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 8))
	_quit_icon = Icon.new("sign-out", UI.faint(), 18.0)
	_quit_icon.position = Vector2(12, (ITEM_H - 18.0) * 0.5)
	b.add_child(_quit_icon)
	_quit_label = UI.label("Quit", Kit.fs_body(), UI.faint(), true)
	_quit_label.position = Vector2(42, 0)
	_quit_label.size = Vector2(140, ITEM_H)
	_quit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(_quit_label)
	b.mouse_entered.connect(func():
		_quit_icon.set_style(UI.TEXT)
		_quit_label.add_theme_color_override("font_color", UI.TEXT))
	b.mouse_exited.connect(func():
		_quit_icon.set_style(UI.faint())
		_quit_label.add_theme_color_override("font_color", UI.faint()))
	b.pressed.connect(_on_quit)
	quit_btn = b
	return b


func _on_quit() -> void:
	## Quit at once, unless a casino round is in play or a window is open:
	## then one question first (a slip shouldn't end a hand).
	if not round_in_play() and not Kit.has_open():
		quit_pressed.emit()
		return
	Kit.tick()
	Kit.alert("Quit now?", "A round is still on. Sol settles it and saves first." if round_in_play() else "Sol saves first.", [
		{"text": "Keep playing", "style": "secondary"},
		{"text": "Quit", "style": "primary", "call": func(): quit_pressed.emit()},
	])


func round_in_play() -> bool:
	## A casino game on screen with a round going.
	return Lazy.casino_game_shown(get_tree(), true)


func _open_locked(i: int) -> void:
	## A shut section (Casino before it opens): its locked page, beside the
	## open section, as Items > Casino shows it. C1: Bank, Property and Goals
	## say when they open, in a toast.
	Kit.tick()
	var m := get_parent()
	if i == 6 and m != null and m.has_method("push"):
		m.call("push", Lazy.casino_page(), true)
	elif _why.has(i):
		Kit.toast("%s · %s" % [String((_labels[i] as Label).text), String(_why[i])])


static func row_h_for(room: float, rows: int) -> float:
	## The row height that fits `rows` rows, the headings and the gaps in a
	## sidebar `room` units high.
	var fixed := Kit.TOPBAR_H + 4.0 + 10.0 + 1.0 + 2.0 * float(rows + GROUPS.size())   # the mark, the foot, the hairline, the gaps
	var n := float(rows)
	var h := floorf((room - fixed - HEAD_H * GROUPS.size()) / n)
	if h < HEAD_FULL_AT:
		h = floorf((room - fixed - HEAD_H_TIGHT * GROUPS.size()) / n)
	return clampf(h, ITEM_H_TIGHT, ITEM_H)


func _fit_height() -> void:
	## Rows as tall as the window allows, ITEM_H at most and ITEM_H_TIGHT at
	## least; the list scrolls only if even that is not enough (Settings and
	## Quit stay at the foot).
	var h := row_h_for(size.y, _btns.size() + (1 if quit_btn.visible else 0)) if size.y > 0.0 else ITEM_H
	if absf(h - _row_h) < 0.5:
		return
	_row_h = h
	for b in _btns.values() + [quit_btn]:
		(b as Button).custom_minimum_size.y = h
		for c in (b as Button).get_children():
			if c is Icon:
				(c as Control).position.y = (h - 18.0) * 0.5
			elif c is Label and c.name != "Key":
				(c as Label).size.y = h
	var hh := HEAD_H if h >= HEAD_FULL_AT else HEAD_H_TIGHT
	for hd in _heads:
		(hd[2] as Control).custom_minimum_size.y = hh
		(hd[0] as Control).size.y = hh
	for i in _btns.keys():
		_place_dot(i)


func _place_dot(i: int) -> void:
	var d: Panel = _dots[i]
	if _full:
		# Just after the name, so it never sits on the key hint.
		var l: Label = _labels[i]
		var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		d.position = Vector2(l.position.x + w + 8.0, (_row_h - 6.0) * 0.5)
	else:
		d.position = Vector2(12.0 + 15.0, (_row_h - 18.0) * 0.5 - 2.0)


func _paint(i: int, hover := false) -> void:
	## Every item answers the mouse, the open section too: its highlight
	## deepens by half a hover step.
	var on := i == _active
	var b: Button = _btns[i]
	var fill := Color(0, 0, 0, 0)
	if on:
		fill = Color(UI.SELECTED, UI.SELECTED.a + (UI.HOVER.a * 0.5 if hover else 0.0))
	elif hover:
		fill = UI.HOVER
	var bg := UI.box(fill, 8)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, bg)
	var shut := _locked.has(i)
	(_icons[i] as Icon).set_style(UI.RED if on else (UI.TEXT if hover else (UI.faint() if shut else UI.sub())), on)
	(_labels[i] as Label).add_theme_color_override("font_color", UI.TEXT if on or hover else (UI.faint() if shut else UI.sub()))
	(_dots[i] as Panel).visible = bool(_want_dot[i]) and not on


func set_active(i: int) -> void:
	_active = i
	for k in _btns.keys():
		_paint(k, (_btns[k] as Button).is_hovered())
	if _btns.has(i) and _list != null and is_inside_tree() and _list.is_ancestor_of(_btns[i]):
		_list.ensure_control_visible.call_deferred(_btns[i])


func active() -> int:
	return _active


func set_badge(i: int, on: bool, why := "") -> void:
	## The red dot; `why` ("22 achievements to claim") joins the tooltip, so
	## the dot is never a riddle.
	if _btns.has(i):
		_want_dot[i] = on
		_badge_why[i] = why
		(_dots[i] as Panel).visible = on and i != _active
		(_btns[i] as Button).tooltip_text = String(_tips[i]) + ("\n" + why if on and why != "" else "")


func set_gate(i: int, open: bool, near: bool, why: String) -> void:
	## C1: Bank, Property and Goals. Hidden until about a third of the way
	## (never a wall of locks), then dim with a lock and `why`, then open.
	if not _btns.has(i):
		return
	var b: Button = _btns[i]
	if b.visible != (open or near):
		b.visible = open or near
	if not open:
		_why[i] = why
	else:
		_why.erase(i)
	set_shown(i, open, why)
	_renumber()


func set_shown(i: int, on: bool, why := "Opens in the Rebirth tree") -> void:
	## Casino is open (on) or shut. Shut, it still shows, dim, with a lock
	## where its key goes, so the player knows it is there.
	if not _btns.has(i):
		return
	if not on and _locked.has(i) and not String(_tips[i]).ends_with(why):
		_locked.erase(i)   # shut still, with new words: show them
	if on != _locked.has(i):   # already shown that way
		return
	if on:
		_locked.erase(i)
	else:
		_locked[i] = true
	var b: Button = _btns[i]
	var k := key_of(i)
	_tips[i] = String((_labels[i] as Label).text) + ("  (%s)" % k if on and k != "" else ("\n" + why if not on else ""))
	b.tooltip_text = _tips[i]
	(_keys[i] as Label).text = k if on else ""
	var lk: Control = b.get_node_or_null("Lock")
	if lk == null and not on:
		lk = LockMark.new()
		lk.name = "Lock"
		b.add_child(lk)
		# Right-aligned in the key column, centred on the row like the letters.
		var place := func(): lk.position = Vector2(b.size.x - 12.0 - lk.size.x, (b.size.y - lk.size.y) * 0.5).round()
		b.resized.connect(place)
		place.call()
	if lk != null:
		lk.visible = not on and _full
	_paint(i, b.is_hovered())
	_renumber()


func _renumber() -> void:
	## Keys 1 to 9 count only the sections showing open: when that set changes,
	## every key beside a section and its tooltip are written again.
	var live: Array = []
	for i in order():
		if is_shown(int(i)):
			live.append(int(i))
	if live == _live:
		return
	_live = live
	for i in _btns.keys():
		if _locked.has(i) or not _keys.has(i):
			continue
		var k := key_of(int(i))
		(_keys[i] as Label).text = k
		_tips[i] = String((_labels[i] as Label).text) + ("  (%s)" % k if k != "" else "")
		var b: Button = _btns[i]
		b.tooltip_text = _tips[i] + ("\n" + String(_badge_why.get(i, "")) if bool(_want_dot.get(i, false)) and String(_badge_why.get(i, "")) != "" else "")


func is_shown(i: int) -> bool:
	## Open and showing (a shut Casino shows, but its key does nothing).
	return _btns.has(i) and (_btns[i] as Button).visible and not _locked.has(i)


func is_locked(i: int) -> bool:
	return _locked.has(i)


func button(i: int) -> Button:
	return _btns.get(i, null)


func set_full(on: bool) -> void:
	## Labels (wide window) or icons only (narrow).
	_full = on
	_word.visible = on
	_sun.position.x = MARK_X if on else roundf((Kit.SIDEBAR_SLIM - _sun.size.x) * 0.5)
	var ix := 12.0 if on else (Kit.SIDEBAR_SLIM - 21.0 - 18.0) * 0.5
	for i in _btns.keys():
		(_labels[i] as Label).visible = on
		(_keys[i] as Label).visible = on
		var lk: Control = (_btns[i] as Button).get_node_or_null("Lock")
		if lk != null:
			lk.visible = on and _locked.has(i)
		(_icons[i] as Icon).position.x = ix
		_place_dot(i)
	for hd in _heads:
		(hd[0] as Label).visible = on
		(hd[1] as Control).visible = not on
		(hd[1] as Control).position.x = ix - 1.0
	_quit_label.visible = on
	_quit_icon.position.x = ix
	quit_btn.tooltip_text = "Quit (saves first)" if on else "Quit"


class LockMark:
	extends Control
	## A shut section's lock where its key goes, drawn in lines and a block
	## so it stays crisp at key size (the 256 px lock picture lost its strokes
	## shrunk to 13 px and read as a stray glyph).
	func _init() -> void:
		size = Vector2(10, 13)
		custom_minimum_size = size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := UI.faint()
		draw_rect(Rect2(0, 6, 10, 7), c, true)
		draw_arc(Vector2(5, 4.5), 3.0, PI, TAU, 12, c, 1.5, true)
		draw_line(Vector2(2, 4.5), Vector2(2, 6), c, 1.5)
		draw_line(Vector2(8, 4.5), Vector2(8, 6), c, 1.5)
