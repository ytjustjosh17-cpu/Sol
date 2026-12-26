class_name ContextMenu
extends Control
## A small menu at the mouse for desktop pages (Kit.desktop): right-click on a
## table row, or a drop-down under a header button. Drawn in the game's own
## style on Kit's layer (no Godot pop-up window), so it scales with the rest.
##   ContextMenu.open(at, [
##       {"text": "Open"},                                  # "call" runs on click
##       {"text": "Service · £2.2K", "call": f, "disabled": true, "tip": "Need £400 more"},
##       {"sep": true},
##   ])
## Esc, a click outside it (not passed on), the mouse's back button or a pick
## closes it. It stays inside the window, opening up or left when there is no
## room. While open it is on Kit's pop-up stack (Kit.has_open() is true, so
## number keys and Enter leave the page alone). The one right-click menu:
## pages never build their own or reach into Kit's stack.

const W_MIN := 200.0
const ITEM_H := 32.0
const PAD := 4.0

var _card: PanelContainer
var _box: VBoxContainer
var _opener := 0   # what had the keyboard focus, by id


static func open(at: Vector2, items: Array, min_w := W_MIN) -> ContextMenu:
	var m := ContextMenu.new()
	var f := Kit.get_viewport().gui_get_focus_owner()
	m._opener = f.get_instance_id() if f != null else 0
	m._build(items, min_w)
	Kit.add_child(m)
	Kit.add_overlay(m, m.close)
	m.get_viewport().size_changed.connect(m.close)   # the row it points at has moved, and it could be off the window
	m._place.call_deferred(at)
	return m


func _build(items: Array, min_w: float) -> void:
	name = "ContextMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # a click outside closes it and goes no further
	_card = PanelContainer.new()
	var sb := UI.box(UI.PANEL, 8, PAD, PAD)
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_LINE
	sb.shadow_color = UI.SHADOW
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 2)
	_card.add_theme_stylebox_override("panel", sb)
	_card.custom_minimum_size.x = min_w
	_card.modulate.a = 0.0
	add_child(_card)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 0)
	_card.add_child(_box)
	for it in items:
		var d: Dictionary = it
		if bool(d.get("sep", false)):
			var m := MarginContainer.new()
			m.add_theme_constant_override("margin_top", 4)
			m.add_theme_constant_override("margin_bottom", 4)
			m.add_child(DeskUI.hairline())
			_box.add_child(m)
			continue
		_box.add_child(_item(d))


func _item(d: Dictionary) -> Button:
	var b := Button.new()
	b.text = String(d.get("text", ""))
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = ITEM_H
	b.tooltip_text = String(d.get("tip", ""))
	b.set_meta("own_hover", true)
	b.add_theme_font_override("font", UI.REG)
	b.add_theme_font_size_override("font_size", Kit.fs_body())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, UI.TEXT)
	b.add_theme_color_override("font_disabled_color", UI.DIM_DESK)
	var base := UI.box(Color(0, 0, 0, 0), 6, 12, 0)
	b.add_theme_stylebox_override("normal", base)
	b.add_theme_stylebox_override("disabled", base)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 6, 12, 0))
	b.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 6, 12, 0))
	b.disabled = bool(d.get("disabled", false))
	if b.disabled and b.tooltip_text != "":
		b.mouse_filter = Control.MOUSE_FILTER_PASS   # a greyed line still says why
	var call: Callable = d.get("call", Callable())
	b.pressed.connect(func():
		Kit.hold_spot(b.get_global_rect())   # a double click's second click stops here
		close()
		if call.is_valid():
			Kit.tick()
			call.call())
	return b


func _place(at: Vector2) -> void:
	## At the mouse, kept inside the window (flips up or left near an edge).
	if not is_inside_tree():
		return
	var sz := _card.get_combined_minimum_size()
	var room := size
	var p := at + Vector2(2, 2)
	if p.x + sz.x > room.x - 8.0:
		p.x = maxf(8.0, at.x - sz.x - 2.0)
	if p.y + sz.y > room.y - 8.0:
		p.y = maxf(8.0, at.y - sz.y - 2.0)
	_card.position = p.round()
	_card.size = sz
	if Motion.reduced():
		_card.modulate.a = 1.0
		return
	var t := _card.create_tween()
	t.tween_property(_card, "modulate:a", 1.0, 0.08)


func close() -> void:
	if is_queued_for_deletion():
		return
	Kit.remove_overlay(self)
	queue_free()
	if _opener != 0:
		Kit._refocus.call_deferred(_opener)   # the keyboard carries on from the row (a dialog the line opened comes first)


func _gui_input(e: InputEvent) -> void:
	# A click (any button) outside the card closes it; the click stops here.
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed:
		accept_event()
		close()


func _input(e: InputEvent) -> void:
	# While open, keys belong to the menu: Esc closes it, the rest (number
	# keys, Space) do nothing underneath it.
	var k := e as InputEventKey
	if k == null:
		return
	Game.note_input(e)   # Game's own _input never sees a handled key (LAYOUT.md "Keys")
	get_viewport().set_input_as_handled()
	if k.pressed and k.keycode == KEY_ESCAPE:
		close()
