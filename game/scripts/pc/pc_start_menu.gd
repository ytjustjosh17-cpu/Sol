class_name PcStartMenu
extends Control
## The Start menu: a dark teal panel with a bevelled rim over the taskbar,
## a header with Sol's red sun and the OS name (read across, not up a side
## band like an old system's), one row per installed app, then Turn off.
## It fills the desktop with a clear catcher, so a press anywhere else
## closes it; it sits on Kit's pop-up stack, so Esc and Back close it too.

signal picked(id: String)
signal turn_off

const FILL := UI.WINDOW   # the panel: Sol's dark teal (frames and buttons stay grey)
var panel: Control
var rows: Array = []   # the row buttons, in order
var _head := 0.0       # the header's height (0: no room for one)


func _init() -> void:
	name = "StartMenu"
	set_meta("tap_layer", true)   # Kit._stray
	mouse_filter = Control.MOUSE_FILTER_STOP   # the catcher: a press outside closes
	set_meta("keep_stop", true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func build(apps: Array, at_bottom: float) -> void:
	## `apps`: the installed app ids, in order. The panel's foot sits on
	## `at_bottom` (the taskbar's top), at the left.
	var row_h := 32.0 if Kit.desktop else 52.0
	var w := 236.0 if Kit.desktop else 252.0
	_head = head_h()
	panel = Control.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_meta("keep_stop", true)   # a press on the panel never reaches the catcher (it would close)
	panel.draw.connect(_draw_panel)
	add_child(panel)
	var y := 3.0 + _head + 6.0
	var items: Array = []
	for id in apps:
		items.append([id, PcApi.app_name(id)])
	items.append(["", "Turn off"])
	# A small phone: one column would run past the desktop's top, so the
	# apps go two across the desktop's width (Turn off keeps its own row).
	var cols := 1
	if not Kit.desktop and y + 9.0 + row_h * items.size() + 6.0 > at_bottom and get_parent() is Control:
		cols = 2
		w = maxf(w, (get_parent() as Control).size.x - 4.0)
	var col_w := (w - 12.0) / float(cols)
	# 1.11.12: still too tall (a 320 x 568 phone): the apps scroll in their
	# own list and Turn off stays pinned at the foot, so every row is reachable.
	var y0 := y
	var app_rows := ceili(float(items.size() - 1) / float(cols))
	var list := Control.new()
	list.name = "List"
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.custom_minimum_size = Vector2(w - 6.0, row_h * app_rows)
	# At least one row shows (sideways at Extra text the header and Turn off
	# leave less): the list still scrolls to every app.
	var room := maxf(at_bottom - y0 - 9.0 - row_h - 6.0, row_h)
	if not Kit.desktop and room < row_h * 1.5 and row_h * app_rows > room:
		# r8: a split screen: the apps get the header's room, so more than one
		# row shows (it looked like the whole list).
		y0 -= _head
		_head = 0.0
		room = maxf(at_bottom - y0 - 9.0 - row_h - 6.0, row_h)
	var scroll: ScrollContainer = null
	if row_h * app_rows > room:
		if not Kit.desktop and room >= row_h * 1.5:
			room = (floorf(room / row_h - 0.5) + 0.5) * row_h   # r8: half a row shows, so it reads as a list that goes on
		scroll = ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.scroll_deadzone = 10   # a finger wobbling on a tap is not a scroll
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if Kit.desktop else ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.mouse_filter = Control.MOUSE_FILTER_PASS
		scroll.position = Vector2(0.0, y0)
		scroll.size = Vector2(w - 6.0, room)
		scroll.clip_contents = true
		panel.add_child(scroll)
		scroll.add_child(list)
	else:
		list.position = Vector2(0.0, y0)
		list.size = list.custom_minimum_size
		panel.add_child(list)
	var k := 0
	for it in items:
		var id: String = it[0]
		var b := Item.new(it[1], id)
		if id == "":
			y = y0 + (scroll.size.y if scroll != null else row_h * app_rows) + 9.0   # the rule above Turn off
			b.position = Vector2(6.0, y)
			b.size = Vector2(w - 12.0, row_h)
			panel.add_child(b)
			y += row_h
		else:
			b.position = Vector2(6.0 + col_w * float(k % cols), row_h * float(k / cols))
			b.size = Vector2(col_w, row_h)
			list.add_child(b)
			k += 1
		b.pressed.connect(func():
			Kit.tick()
			Kit.hold_spot(b.get_global_rect())   # r16: a double click opened the app and whatever was behind the line
			if id == "":
				turn_off.emit()
			else:
				picked.emit(id))
		rows.append(b)
	var h := y + 6.0
	panel.size = Vector2(w, h)
	panel.position = Vector2(2.0, maxf(0.0, at_bottom - h))


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:   # a wheel scrolls, it doesn't close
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


static func head_h() -> float:
	return 40.0 if Kit.desktop else 52.0


func _draw_panel() -> void:
	var r := Rect2(Vector2.ZERO, panel.size)
	PcLook.bevel(panel, r, true, FILL)
	# The header: the red sun rising over a teal strip, the OS name beside it.
	if _head > 0.0:
		var head := Rect2(3, 3, r.size.x - 6, _head)
		panel.draw_rect(head, PcLook.TITLE_ON, true)
		panel.draw_rect(Rect2(head.position.x, head.end.y - 1.0, head.size.x, 1.0), Color(UI.TEXT, 0.18), true)
		var sr := head.size.y * 0.24
		SunMark.paint(panel, Vector2(head.position.x + 12.0 + sr, head.get_center().y), sr)
		var fs := UI.FS_BODY if not Kit.desktop else Kit.fs_body()
		var f: Font = UI.DISPLAY
		var txt := PcApi.os_name().to_upper()
		var ty := head.get_center().y + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5
		panel.draw_string(f, Vector2(head.position.x + 24.0 + sr * 2.0, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
	# The rule above Turn off.
	if rows.size() >= 2:
		var last: Control = rows[-1]
		var ly := last.position.y - 5.0
		panel.draw_rect(Rect2(10.0, ly, r.size.x - 20.0, 1.0), UI.TRACK, true)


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
		add_theme_color_override("font_color", UI.TEXT)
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
			draw_arc(c, side * 0.34, PI, TAU, 20, UI.TEXT, 2.5, true)
			draw_rect(Rect2(r.position.x + 1.0, c.y, side - 2.0, 2.5), UI.TEXT, true)
			return
		PcIcons.paint(self, id, r)
