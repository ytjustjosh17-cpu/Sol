class_name Segmented
extends PanelContainer
## A row of choices. Three looks, picked when it is made:
##   Segmented.new(labels)          "fill": iOS-style segments on a panel. Keep
##                                  this for choices inside a sheet.
##   Segmented.new(labels, "tabs")  page tabs: the words alone, the chosen one
##                                  in TEXT with a 2 px bar under it, and one
##                                  hairline under the whole row.
##   Segmented.new(labels, "bare")  a quiet range picker (chart 1D / 1W / All):
##                                  small words, a short bar under the chosen.
## Every look keeps 48 px tap targets, `index`, `select()` and `changed`.
## On a computer tabs and range words get 14 px either side of the word.

signal changed(index: int)

const FILL_FS := 14   # words in a filled segment (off the scale, named: R19)
const BAR_H := 2.0

var _buttons: Array = []
var index := 0
var look := "fill"


func _init(labels: Array, style := "fill") -> void:
	look = style
	var h := HBoxContainer.new()
	add_child(h)
	if look == "fill":
		var track := UI.box(UI.PANEL, 10, 2, 2)
		if not Kit.desktop:
			# A phone: a hairline round the track, so the choices read as one
			# control on a sheet or card of the same colour (not loose words).
			track.set_border_width_all(1)
			track.border_color = UI.RAISED
		add_theme_stylebox_override("panel", track)
		custom_minimum_size = Vector2(0, 52)
		h.add_theme_constant_override("separation", 2)
	else:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		custom_minimum_size = Vector2(0, 48)
		h.add_theme_constant_override("separation", (24 if look == "tabs" else 8) if not Kit.desktop else 4)
		if look == "bare":
			h.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in range(labels.size()):
		var b := Button.new()
		b.text = labels[i]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 48)
		match look:
			"fill":
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.add_theme_font_size_override("font_size", FILL_FS)
			"tabs":
				b.custom_minimum_size.x = 48   # a short word ("All") still gets a full target
				b.add_theme_font_size_override("font_size", UI.FS_BODY)
				if i == 0 and not Kit.desktop:
					# A phone: the first word starts at the content edge, even a
					# short one ("Buy") that its 48 px target would centre.
					b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_:
				b.custom_minimum_size.x = 48
				b.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
		b.pressed.connect(func():
			if i != index:   # the chosen one again (a double tap) changes nothing
				select(i, true))
		h.add_child(b)
		_buttons.append(b)
	select(0)


func select(i: int, emit := false) -> void:
	index = i
	for k in range(_buttons.size()):
		var b: Button = _buttons[k]
		var on := k == i
		var bg: StyleBox
		if look == "fill":
			bg = UI.box(UI.RAISED, 8) if on else StyleBoxEmpty.new()
		elif Kit.desktop:
			bg = _pad(StyleBoxEmpty.new())   # a computer: the target reaches past the word
		else:
			bg = StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, bg)
		b.add_theme_font_override("font", UI.SEMI if on else UI.REG)
		for k2 in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k2, UI.TEXT if on else UI.sub())
		if Kit.desktop:
			_desk_look(b, on)
	queue_redraw()
	if emit:
		Kit.tick(5)
		changed.emit(i)


func _desk_look(b: Button, on: bool) -> void:
	## A computer: every choice answers the mouse. Under it a faint wash and
	## the word in TEXT (the chosen filled one a step lighter); pressed, the
	## selected wash. Phones never see this.
	b.set_meta("own_hover", true)
	var hov := _pad(UI.box(UI.RAISED.lerp(UI.TEXT, 0.08) if on and look == "fill" else UI.HOVER, 8))
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", _pad(UI.box(UI.RAISED if on and look == "fill" else UI.SELECTED, 8)))
	b.add_theme_stylebox_override("hover_pressed", hov)
	for k in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, UI.TEXT)


func set_label(i: int, text: String) -> void:
	## Changes one choice's words ("Mergers 2/6") without rebuilding; the bar
	## under the chosen one follows.
	if i >= 0 and i < _buttons.size() and (_buttons[i] as Button).text != text:
		(_buttons[i] as Button).text = text
		queue_redraw()


func button(i: int) -> Button:
	## One choice's button (a tooltip, a test).
	return _buttons[i] if i >= 0 and i < _buttons.size() else null


func _pad(sb: StyleBox) -> StyleBox:
	## Desktop tabs and range pickers: 14 either side of the word, so the
	## mouse has a real target and the hover wash frames the word.
	if look != "fill":
		sb.content_margin_left = 14
		sb.content_margin_right = 14
	return sb


func _draw() -> void:
	if look == "fill" or _buttons.is_empty():
		return
	if look == "tabs":
		draw_rect(Rect2(0, size.y - 1.0, size.x, 1.0), UI.RAISED)
	var b: Button = _buttons[clampi(index, 0, _buttons.size() - 1)]
	var r := b.get_global_rect()
	var x := r.position.x - get_global_rect().position.x
	var w := r.size.x
	if look == "bare":
		x += w * 0.5 - 8.0
		w = 16.0
	else:
		# Under the word itself, not the whole tap target.
		var tw := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
		x += 0.0 if b.alignment == HORIZONTAL_ALIGNMENT_LEFT else (w - tw) * 0.5
		w = tw
	draw_rect(Rect2(x, size.y - BAR_H - (0.0 if look == "tabs" else 6.0), w, BAR_H), UI.TEXT)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_SORT_CHILDREN:
		queue_redraw()
