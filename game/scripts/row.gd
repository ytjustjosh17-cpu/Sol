class_name Row
extends Button
## Tappable list row: optional icon or art, title and subtitle on the left,
## value and note on the right, then a chevron.

var title_l: Label
var sub_l: Label
var value_l: Label
var note_l: Label
var lead: Control
var lock_i: Icon       # small lock before the value (set_locked); made when first shown
var _vh: HBoxContainer
var _h: HBoxContainer
var _m: MarginContainer
var _left: VBoxContainer
var _right: VBoxContainer


func _init(icon := "", art := "", chevron := true) -> void:
	focus_mode = Control.FOCUS_NONE
	var desk := Kit.desktop
	# Phones: flat (no fill at all). A computer: not flat, so Godot draws the
	# hover and pressed boxes below (a flat button never draws its boxes).
	flat = not desk
	add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	add_theme_stylebox_override("hover", UI.box(UI.HOVER, 6) if desk else StyleBoxEmpty.new())
	add_theme_stylebox_override("pressed", UI.box(Color(1, 1, 1, 0.05), 6 if desk else 0))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if desk:
		set_meta("own_hover", true)
	custom_minimum_size = Vector2(0, Kit.row_h(true) if desk else 60)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 12 if desk else 16)
	m.add_theme_constant_override("margin_right", 12 if desk else 14)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(m)
	_m = m
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	_h = h
	if icon != "":
		lead = Icon.new(icon, UI.TEXT, 18.0 if desk else 22.0)
		lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(lead)
	elif art != "":
		lead = Art.Scene.new(art, 8.0)
		lead.custom_minimum_size = Vector2(40, 30) if desk else Vector2(52, 40)
		lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(lead)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 2)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(left)
	_left = left
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(th)
	title_l = UI.label("", Kit.fs_body())
	# A long name ends in "..." instead of pushing the value off the card.
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A long one-line name trims with "..." (set in set_texts, so titles a
	# page makes wrap, like headlines, are left alone).
	th.add_child(title_l)
	sub_l = UI.label("", Kit.fs_caption(), UI.sub())
	sub_l.clip_text = true
	sub_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	left.add_child(sub_l)
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 2)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)
	_right = right
	var vh := HBoxContainer.new()
	vh.alignment = BoxContainer.ALIGNMENT_END
	vh.add_theme_constant_override("separation", 6)
	vh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(vh)
	_vh = vh
	value_l = UI.label("", Kit.fs_body())
	value_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vh.add_child(value_l)
	note_l = UI.label("", Kit.fs_caption(), UI.sub())
	note_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(note_l)
	if chevron:
		var c := Icon.new("chevron", UI.faint(), 14.0 if desk else 16.0)
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(c)


func set_texts(t: String, s := "", v := "", n := "") -> void:
	title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if title_l.autowrap_mode == TextServer.AUTOWRAP_OFF else TextServer.OVERRUN_NO_TRIMMING
	title_l.text = t
	# One row height everywhere: 56 px, 60 with a second line (a page can pin
	# its own with set_meta("fixed_h", true)).
	if not has_meta("fixed_h"):
		custom_minimum_size.y = Kit.row_h(s != "")
	sub_l.text = s
	sub_l.visible = s != ""
	value_l.text = v
	note_l.text = n
	note_l.visible = n != ""


func set_texts_change(t: String, s: String, v: String, pct: float) -> void:
	## set_texts with the price change as the note in one go, so the note isn't
	## cleared and set again on every refresh (lists refresh 4 times a second).
	set_texts(t, s, v, change_text(pct))
	_note_colour(UI.change_color(pct))


static func change_text(pct: float) -> String:
	## Fewer decimals for a big move ("+123%", "+12.3%", "+1.23%"), so the
	## note keeps its width (a +123.48% day once ran off a Stocks row).
	var a := absf(pct)
	return ("▲ +" if pct >= 0.0 else "▼ −") + (("%.0f%%" % a) if a >= 100.0 else (("%.1f%%" % a) if a >= 10.0 else "%.2f%%" % a))


var _note_col := Color(0, 0, 0, 0)


func _note_colour(c: Color) -> void:
	## Only touch the theme when the colour really changes (each override redraws).
	if c != _note_col:
		_note_col = c
		note_l.add_theme_color_override("font_color", c)


func set_lead(c: Control) -> void:
	## Puts a custom badge (e.g. an AssetTile) at the start of the row.
	if lead:
		lead.queue_free()
	lead = c
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_h.add_child(c)
	_h.move_child(c, 0)


func set_bold(on := true) -> void:
	## Semibold title and value (list rows that name a thing: shares, coins, homes).
	title_l.add_theme_font_override("font", UI.SEMI if on else UI.REG)
	value_l.add_theme_font_override("font", UI.SEMI if on else UI.REG)


func set_locked(on: bool) -> void:
	## A small lock before the value: you can't buy this one yet.
	if lock_i == null:
		if not on:
			return
		lock_i = Icon.new("lock", UI.sub(), 15.0)
		lock_i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_vh.add_child(lock_i)
		_vh.move_child(lock_i, 0)
	lock_i.visible = on


func align_top(pad := 12) -> void:
	## For wrapped titles (headlines): both columns start at the first line,
	## so the value lines up with it instead of floating in the middle.
	_left.alignment = BoxContainer.ALIGNMENT_BEGIN
	_right.alignment = BoxContainer.ALIGNMENT_BEGIN
	_m.add_theme_constant_override("margin_top", pad)
	_m.add_theme_constant_override("margin_bottom", pad)
	grow_to_fit()


func wrap_sub() -> void:
	## A long second line wraps (Extra text on 320), never "...".
	sub_l.clip_text = false
	sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grow_to_fit()


func grow_to_fit() -> void:
	## The row gets as tall as its wrapped text (a Button doesn't size to its
	## children by itself). Pins the height, so set_texts leaves it alone.
	set_meta("fixed_h", true)
	if not _m.minimum_size_changed.is_connected(_grow):
		_m.minimum_size_changed.connect(_grow)
	_grow.call_deferred()


func _grow() -> void:
	# Three lines of text keep some air above and below, like two do.
	custom_minimum_size.y = maxf(Kit.row_h(Kit.desktop and sub_l.visible), _m.get_combined_minimum_size().y + (6.0 if Kit.desktop else 16.0))


func caption_on_top() -> void:
	## The second line moves above the title, as a small caption ("News · DPW").
	## It spans the whole row (1.10.5): the space above the value is free, so
	## a long caption ("News · Transport · Huge") is never cut off by the move.
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m.remove_child(_h)
	_m.add_child(v)
	_left.remove_child(sub_l)
	v.add_child(sub_l)
	v.add_child(_h)
