class_name DeskTable
extends VBoxContainer
## A sortable table for desktop pages (Kit.desktop): a header of column
## names (click to sort, again to flip), then rows Kit.row_h() high with a
## hairline between them, a hover wash and a selected row. Rows are reused
## on every set_rows(), so a page can call it on each refresh (4 a second)
## without rebuilding anything.
##   var t := DeskTable.new([
##       {"key": "name", "title": "Company"},                         # takes the spare room
##       {"key": "units", "title": "Units", "width": 72, "align": "right"},
##       {"key": "inc", "title": "Income/h", "width": 110, "align": "right", "tip": "Before boosts"},
##   ], "inc", false)
##   t.row_clicked.connect(func(id): ...)
##   t.set_rows([{"id": "taxi", "cells": {"name": "Cabs", "units": "15", "inc": "£2.1K"},
##       "sort": {"units": 15, "inc": 2100.0}, "tip": "Click for details"}])
## A cell may be a Control instead of text (a logo with a name, a bar, a
## button); it is moved into its slot. "sort" values are compared as numbers
## when both are numbers, else as text without case; missing ones use the
## cell's text. "lead" in a row puts a Control (a 24 px logo) before the
## first cell. "dim": true greys the row's text (locked, not owned).
## Ids may be text or numbers. set_column_visible("units", false) hides a
## column (its header and cells) without rebuilding; a hidden column's spare
## room goes to the others.

signal row_clicked(id)
signal row_double_clicked(id)
signal row_context(id, at: Vector2)   # right click (at = global mouse position)
signal sort_changed(key: String, ascending: bool)

var columns: Array = []
var sort_key := ""
var sort_asc := true
var selected = null           # the id of the chosen row (null: none)
var selectable := true        # a click marks the row as chosen
var row_height := 0           # 0 = Kit.row_h()
var pad := 16                 # left and right padding of rows and header

var _head: HBoxContainer
var _head_btns: Array = []
var _rows_box: VBoxContainer
var _pool: Array = []         # row Buttons, reused
var _data: Array = []         # the rows as last given, sorted
var _empty_l: Label
var _head_line: ColorRect   # the hairline under the header
var _head_lead: Control       # room in the header over the rows' "lead" pictures, so names line up
var _hidden := {}             # column key -> true while hidden (set_column_visible)


func _init(cols: Array, sort_by := "", ascending := true) -> void:
	columns = cols
	sort_key = sort_by
	sort_asc = ascending
	add_theme_constant_override("separation", 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", pad)
	hm.add_theme_constant_override("margin_right", pad)
	add_child(hm)
	_head = HBoxContainer.new()
	_head.add_theme_constant_override("separation", 12)
	_head.custom_minimum_size.y = 36
	hm.add_child(_head)
	_head_lead = Control.new()
	_head_lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head_lead.visible = false
	_head.add_child(_head_lead)
	for c in columns:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_theme_font_override("font", UI.SEMI)
		b.add_theme_font_size_override("font_size", Kit.fs_caption())
		for k in ["font_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			b.add_theme_color_override(k, UI.sub())
		b.add_theme_color_override("font_hover_color", UI.TEXT)
		b.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
		# Not flat, so Godot draws the hover: a quiet wash that reaches a
		# little past the words (the text itself stays put over the cells).
		for st in ["normal", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var wash := UI.box(UI.HOVER, 6)
		wash.expand_margin_left = 6
		wash.expand_margin_right = 6
		for st in ["hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, wash)
		b.set_meta("own_hover", true)
		b.alignment = _align(c)
		b.tooltip_text = str(c.get("tip", ""))
		_size_cell(b, c)
		var key := str(c.get("key", ""))
		if bool(c.get("sortable", true)):
			b.pressed.connect(func(): sort_by(key, not sort_asc if sort_key == key else _default_asc(c)))
		else:
			b.disabled = true
		_head.add_child(b)
		_head_btns.append(b)
	_head_line = DeskUI.hairline()
	add_child(_head_line)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 0)
	add_child(_rows_box)
	_empty_l = UI.label("", Kit.fs_secondary(), UI.sub())
	_empty_l.visible = false
	_empty_l.custom_minimum_size.y = Kit.row_h()
	_empty_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var em := MarginContainer.new()
	em.add_theme_constant_override("margin_left", pad)
	em.add_child(_empty_l)
	add_child(em)
	_paint_head()


static func _default_asc(c: Dictionary) -> bool:
	## Numbers sort biggest first on the first click; words A to Z.
	return str(c.get("align", "left")) != "right"


static func _align(c: Dictionary) -> HorizontalAlignment:
	match str(c.get("align", "left")):
		"right":
			return HORIZONTAL_ALIGNMENT_RIGHT
		"center":
			return HORIZONTAL_ALIGNMENT_CENTER
	return HORIZONTAL_ALIGNMENT_LEFT


static func _size_cell(n: Control, c: Dictionary) -> void:
	var w := float(c.get("width", 0))
	if w > 0.0:
		n.custom_minimum_size.x = w
		n.size_flags_horizontal = Control.SIZE_FILL
	else:
		n.custom_minimum_size.x = float(c.get("min", 80))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.size_flags_stretch_ratio = float(c.get("ratio", 1.0))


func set_header_visible(on: bool) -> void:
	## Shows or hides the column names and the hairline under them (a short
	## table under a panel title that already says what it lists).
	(_head.get_parent() as Control).visible = on
	_head_line.visible = on


func set_empty_text(t: String) -> void:
	## What the table says when it has no rows ("No companies yet").
	_empty_l.text = t
	_empty_l.visible = _data.is_empty() and t != ""


func sort_by(key: String, ascending := true) -> void:
	sort_key = key
	sort_asc = ascending
	_paint_head()
	_data = _sorted(_data)
	_fill()
	sort_changed.emit(key, ascending)


func _paint_head() -> void:
	for i in columns.size():
		var c: Dictionary = columns[i]
		var b: Button = _head_btns[i]
		var t := str(c.get("title", ""))
		if str(c.get("key", "")) == sort_key and sort_key != "":
			t = (t + "  " + ("▲" if sort_asc else "▼")) if str(c.get("align", "left")) != "right" else (("▲" if sort_asc else "▼") + "  " + t)
			for k in ["font_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(k, UI.TEXT)
		else:
			for k in ["font_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(k, UI.sub())
		b.text = t


func set_rows(rows: Array) -> void:
	## Give the rows (see the top of this file). Same ids keep their place
	## in the sort; the chosen row stays chosen while its id is there.
	_data = _sorted(rows)
	_fill()


func _sort_value(r: Dictionary, key: String):
	var s: Dictionary = r.get("sort", {})
	if s.has(key):
		return s[key]
	var cell = (r.get("cells", {}) as Dictionary).get(key, "")
	return str(cell) if not cell is Control else ""


func _sorted(rows: Array) -> Array:
	if sort_key == "":
		return rows.duplicate()
	var out := rows.duplicate()
	var key := sort_key
	var asc := sort_asc
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va = _sort_value(a, key)
		var vb = _sort_value(b, key)
		var na := typeof(va) == TYPE_INT or typeof(va) == TYPE_FLOAT
		var nb := typeof(vb) == TYPE_INT or typeof(vb) == TYPE_FLOAT
		if na and nb:
			if float(va) == float(vb):
				return str(a.get("id", "")) < str(b.get("id", ""))
			return float(va) < float(vb) if asc else float(va) > float(vb)
		var sa := str(va).to_lower()
		var sb := str(vb).to_lower()
		if sa == sb:
			return str(a.get("id", "")) < str(b.get("id", ""))
		return sa < sb if asc else sa > sb)
	return out


func _fill() -> void:
	while _pool.size() < _data.size():
		_pool.append(_new_row())
	for i in _pool.size():
		var row: Button = _pool[i]
		if i >= _data.size():
			row.visible = false
			continue
		row.visible = true
		_put(row, _data[i])
	_empty_l.visible = _data.is_empty() and _empty_l.text != ""
	_fit_head_lead()


func _fit_head_lead() -> void:
	## The header starts its first name where the rows' first cell starts:
	## past the widest lead picture any row shows.
	var w := 0.0
	for b in _pool:
		if not (b as Control).visible:
			continue
		var lead: Control = ((b as Control).get_child(0) as Control).get_child(0).get_child(0)
		if lead.visible:
			w = maxf(w, lead.get_combined_minimum_size().x)
	_head_lead.custom_minimum_size.x = w
	_head_lead.visible = w > 0.0


func _new_row() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = row_height if row_height > 0 else Kit.row_h()
	b.set_meta("own_hover", true)
	var line := StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0)
	line.border_width_bottom = 1
	line.border_color = UI.DESK_LINE
	var hov := line.duplicate() as StyleBoxFlat
	hov.bg_color = UI.HOVER
	var sel := line.duplicate() as StyleBoxFlat
	sel.bg_color = UI.SELECTED
	var sel_hov := line.duplicate() as StyleBoxFlat   # the chosen row under the mouse: half a hover step deeper
	sel_hov.bg_color = Color(UI.SELECTED, UI.SELECTED.a + UI.HOVER.a * 0.5)
	b.set_meta("sb", [line, hov, sel, sel_hov])
	_style_row(b, false)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", pad)
	m.add_theme_constant_override("margin_right", pad)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	var lead := HBoxContainer.new()
	lead.name = "Lead"
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lead.visible = false
	h.add_child(lead)
	for c in columns:
		var slot := HBoxContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.alignment = BoxContainer.ALIGNMENT_END if str(c.get("align", "")) == "right" else (BoxContainer.ALIGNMENT_CENTER if str(c.get("align", "")) == "center" else BoxContainer.ALIGNMENT_BEGIN)
		_size_cell(slot, c)
		var l := UI.label("", Kit.fs_body(), UI.TEXT)
		l.horizontal_alignment = _align(c)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if bool(c.get("semibold", false)):
			l.add_theme_font_override("font", UI.SEMI)
		slot.add_child(l)
		slot.visible = not _hidden.has(str(c.get("key", "")))
		h.add_child(slot)
	b.pressed.connect(func():
		var id = _row_id(b)
		if selectable:
			select(id)
		row_clicked.emit(id))
	b.gui_input.connect(func(e: InputEvent):
		# The keyboard (DeskFocus): the menu key or Shift+F10 opens the row's
		# right-click menu; Enter presses the row (a click).
		var kk := e as InputEventKey
		if kk != null and kk.pressed and not kk.echo and (kk.keycode == KEY_MENU or (kk.keycode == KEY_F10 and kk.shift_pressed)):
			b.accept_event()
			var r := b.get_global_rect()
			row_context.emit(_row_id(b), r.position + Vector2(minf(r.size.x * 0.5, 160.0), r.size.y * 0.5))
			return
		var mb := e as InputEventMouseButton
		if mb == null or not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			if Kit.stray(b):
				return   # r16: a double click on an icon opened a row of the window it had just opened
			row_double_clicked.emit(_row_id(b))
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			row_context.emit(_row_id(b), mb.global_position))
	_rows_box.add_child(b)
	return b


static func _row_id(b: Node) -> Variant:
	## The id a row shows, or null. set_meta("id", null) removes the meta, and
	## get_meta(key, null) then logs an error each call (null counts as "no
	## default"), so ask has_meta first.
	return b.get_meta("id") if b.has_meta("id") else null


func _style_row(b: Button, on: bool) -> void:
	# Only on a change: setting a theme override, even the same one, redraws
	# the row (a table refreshed every frame redrew all its rows, 1.8).
	if b.has_meta("styled") and bool(b.get_meta("styled")) == on:
		return
	b.set_meta("styled", on)
	var sb: Array = b.get_meta("sb")
	var base: StyleBox = sb[2] if on else sb[0]
	for st in ["normal", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, base)
	b.add_theme_stylebox_override("hover", sb[3] if on else sb[1])
	b.add_theme_stylebox_override("pressed", sb[2])


func _put(b: Button, r: Dictionary) -> void:
	var id = r.get("id", null)
	b.set_meta("id", id)
	b.tooltip_text = str(r.get("tip", ""))
	_style_row(b, selectable and selected != null and id == selected)
	var h: HBoxContainer = (b.get_child(0) as Control).get_child(0)
	var lead: HBoxContainer = h.get_child(0)
	var want_lead = r.get("lead", null)
	if want_lead is Control:
		if lead.get_child_count() == 0 or lead.get_child(0) != want_lead:
			for ch in lead.get_children():
				lead.remove_child(ch)
			if want_lead.get_parent() != null:
				want_lead.get_parent().remove_child(want_lead)
			(want_lead as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			lead.add_child(want_lead)
		lead.visible = true
	else:
		lead.visible = false
	var cells: Dictionary = r.get("cells", {})
	var dim := bool(r.get("dim", false))
	for i in columns.size():
		var slot: HBoxContainer = h.get_child(i + 1)
		var l: Label = slot.get_child(0)
		var cell = cells.get(str(columns[i].get("key", "")), "")
		if cell is Control:
			l.visible = false
			if slot.get_child_count() < 2 or slot.get_child(1) != cell:
				while slot.get_child_count() > 1:
					slot.remove_child(slot.get_child(1))
				if cell.get_parent() != null:
					cell.get_parent().remove_child(cell)
				slot.add_child(cell)
		else:
			while slot.get_child_count() > 1:
				slot.remove_child(slot.get_child(1))
			l.visible = true
			var t := str(cell)
			if l.text != t:
				l.text = t
			var col: Color = UI.sub() if dim else (r.get("colors", {}) as Dictionary).get(str(columns[i].get("key", "")), UI.TEXT)
			if not l.has_theme_color_override("font_color") or l.get_theme_color("font_color") != col:
				l.add_theme_color_override("font_color", col)   # only on a change: an override set again redraws


func select(id) -> void:
	## Marks the row with this id as chosen (null clears it).
	selected = id
	for b in _pool:
		if (b as Button).visible:
			_style_row(b, selectable and id != null and _row_id(b) == id)


func set_column_visible(key: String, on: bool) -> void:
	## Shows or hides one column (its header and every row's cell), with no
	## rebuild: a narrow inspector can drop a column and get it back.
	if on == not _hidden.has(key):
		return
	if on:
		_hidden.erase(key)
	else:
		_hidden[key] = true
	for i in columns.size():
		if str(columns[i].get("key", "")) != key:
			continue
		(_head_btns[i] as Control).visible = on
		for b in _pool:
			var h: HBoxContainer = ((b as Control).get_child(0) as Control).get_child(0)
			(h.get_child(i + 1) as Control).visible = on


func is_column_visible(key: String) -> bool:
	return not _hidden.has(key)


func row_count() -> int:
	return _data.size()


func row_button(id) -> Button:
	## The row showing this id (for tests and for pointing at it), or null.
	for b in _pool:
		if (b as Button).visible and _row_id(b) == id:
			return b
	return null
