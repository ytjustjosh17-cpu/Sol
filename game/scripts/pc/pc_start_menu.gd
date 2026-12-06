class_name PcStartMenu
extends Control
## The Start menu: a bevelled panel over the taskbar with a dark band down
## its left side (the OS name running up it) and one row per installed app,
## then Turn off. It fills the desktop with a clear catcher, so a press
## anywhere else closes it; it sits on Kit's pop-up stack, so Esc and Back
## close it too.

signal picked(id: String)
signal turn_off

const BAND_W := 30.0
var panel: Control
var rows: Array = []   # the row buttons, in order


func _init() -> void:
	name = "StartMenu"
	mouse_filter = Control.MOUSE_FILTER_STOP   # the catcher: a press outside closes
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func build(apps: Array, at_bottom: float) -> void:
	## `apps`: the installed app ids, in order. The panel's foot sits on
	## `at_bottom` (the taskbar's top), at the left.
	var row_h := 32.0 if Kit.desktop else 52.0
	var w := 236.0 if Kit.desktop else 252.0
	panel = Control.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.draw.connect(_draw_panel)
	add_child(panel)
	var y := 6.0
	var items: Array = []
	for id in apps:
		items.append([id, PcApi.app_name(id)])
	items.append(["", "Turn off"])
	for it in items:
		var id: String = it[0]
		if id == "":
			y += 9.0   # the rule above Turn off
		var b := Item.new(it[1], id)
		b.position = Vector2(BAND_W + 4.0, y)
		b.size = Vector2(w - BAND_W - 8.0, row_h)
		b.pressed.connect(func():
			Kit.tick()
			if id == "":
				turn_off.emit()
			else:
				picked.emit(id))
		panel.add_child(b)
		rows.append(b)
		y += row_h
	var h := y + 6.0
	panel.size = Vector2(w, h)
	panel.position = Vector2(2.0, maxf(0.0, at_bottom - h))


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed:
		close()
		accept_event()
	var st := e as InputEventScreenTouch
	if st != null and st.pressed:
		close()
		accept_event()


func close() -> void:
	if is_queued_for_deletion():
		return
	Kit.remove_overlay(self)
	queue_free()


func _draw_panel() -> void:
	var r := Rect2(Vector2.ZERO, panel.size)
	PcLook.bevel(panel, r, true)
	var band := Rect2(3, 3, BAND_W, r.size.y - 6)
	panel.draw_rect(band, PcLook.TITLE_ON, true)
	# The OS name running up the band, in Tanker.
	var fs := UI.FS_BODY if not Kit.desktop else Kit.fs_body()
	var f: Font = UI.DISPLAY
	var txt := PcApi.os_name().to_upper()
	panel.draw_set_transform(Vector2(band.position.x + band.size.x * 0.5 + fs * 0.36, band.end.y - 10.0), -PI * 0.5)
	panel.draw_string(f, Vector2.ZERO, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
	panel.draw_set_transform(Vector2.ZERO)
	# The rule above Turn off.
	if rows.size() >= 2:
		var last: Control = rows[-1]
		var ly := last.position.y - 5.0
		panel.draw_rect(Rect2(BAND_W + 8.0, ly, r.size.x - BAND_W - 14.0, 1.0), PcLook.LO, true)
		panel.draw_rect(Rect2(BAND_W + 8.0, ly + 1.0, r.size.x - BAND_W - 14.0, 1.0), PcLook.HI, true)


## One row: the app's icon and name; the dark title colour under the mouse
## or finger.
class Item:
	extends Button
	var id := ""

	func _init(t: String, app_id: String) -> void:
		id = app_id
		text = t
		name = "Item_" + (app_id if app_id != "" else "off")
		flat = true
		focus_mode = Control.FOCUS_NONE
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_theme_font_override("font", UI.SEMI)
		add_theme_font_size_override("font_size", PcLook.font_size())
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = PcLook.TITLE_ON if s in ["hover", "pressed"] else Color(0, 0, 0, 0)
			sb.content_margin_left = 40 if not Kit.desktop else 32
			add_theme_stylebox_override(s, sb)
		add_theme_color_override("font_color", UI.INK)
		add_theme_color_override("font_hover_color", UI.TEXT)
		add_theme_color_override("font_pressed_color", UI.TEXT)
		add_theme_color_override("font_hover_pressed_color", UI.TEXT)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW

	func _draw() -> void:
		var side := 22.0 if Kit.desktop else 26.0
		var r := Rect2(Vector2(6, (size.y - side) * 0.5), Vector2(side, side))
		if id == "":
			# Turn off: the sun setting into a line.
			var c := r.get_center() + Vector2(0, 2)
			draw_arc(c, side * 0.34, PI, TAU, 20, UI.INK if not (is_hovered() or is_pressed()) else UI.TEXT, 2.5, true)
			draw_rect(Rect2(r.position.x + 1.0, c.y, side - 2.0, 2.5), UI.INK if not (is_hovered() or is_pressed()) else UI.TEXT, true)
			return
		PcIcons.paint(self, id, r)
