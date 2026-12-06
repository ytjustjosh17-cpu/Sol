class_name PcWindow
extends Control
## A Helios OS window frame around one AppWindow: a grey bevelled frame, a
## title bar with the app's icon and name, a chunky close button (and
## minimise on a computer), and a sunken well the app sits in.
## On a computer the title bar drags the window (it stays on the desktop)
## and a press anywhere in it brings it to the front (PcShell does that).
## On a phone it fills its page and does not move; close goes back.

signal close_pressed
signal minimise_pressed
signal drag_started
signal moved

var covered := false            # wholly under other windows: the app sleeps (PcShell._update_cover)

var app: AppWindow
var active := true
var movable := false
var title_l: Label
var icon_v: PcIcons.View
var close_b: PcLook.BevelButton
var min_b: PcLook.BevelButton
var _drag := false
var _drag_from := Vector2.ZERO


func _init(a: AppWindow, can_move := false) -> void:
	app = a
	movable = can_move
	mouse_filter = Control.MOUSE_FILTER_STOP
	name = "Window_" + a.app_id
	icon_v = PcIcons.View.new(a.app_id, 24.0 if not Kit.desktop else 18.0, String(PcApi.app(a.app_id).get("icon", "")))
	add_child(icon_v)
	title_l = UI.label(a.title(), UI.FS_BODY if not Kit.desktop else Kit.fs_body(), UI.TEXT, true)
	title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_l.clip_text = true
	title_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title_l)
	close_b = PcLook.BevelButton.new("", "close")
	close_b.name = "Close"
	close_b.pressed.connect(func():
		Kit.tick()
		close_pressed.emit())
	add_child(close_b)
	if Kit.desktop:
		DeskUI.tip(close_b, "Close  (Esc)")
		min_b = PcLook.BevelButton.new("", "min")
		min_b.name = "Minimise"
		min_b.pressed.connect(func():
			Kit.tick()
			minimise_pressed.emit())
		DeskUI.tip(min_b, "Minimise")
		add_child(min_b)
	add_child(app)
	a.close_requested.connect(func(): close_pressed.emit())
	resized.connect(_layout)


func _ready() -> void:
	_layout()


static func edge() -> float:
	## The frame's border: bevel plus a strip of face.
	return 4.0 if Kit.desktop else 5.0


func bar_rect() -> Rect2:
	var e := edge()
	return Rect2(e, e, size.x - e * 2.0, PcLook.title_h())


func client_rect() -> Rect2:
	var e := edge()
	var top := e + PcLook.title_h() + e
	return Rect2(e + 2.0, top + 2.0, size.x - e * 2.0 - 4.0, size.y - top - e - 4.0)


func _layout() -> void:
	var bar := bar_rect()
	var bs := PcLook.btn()
	var face := Vector2(4, 5) if not Kit.desktop else Vector2(2, 3)   # the bevel drawn inside the tap target
	var x := bar.end.x - bs.x - (0.0 if not Kit.desktop else 3.0)
	var y := bar.position.y + (bar.size.y - bs.y) * 0.5
	close_b.position = Vector2(x, y)
	close_b.size = bs
	close_b.face_inset = face
	if min_b != null:
		x -= bs.x + 2.0
		min_b.position = Vector2(x, y)
		min_b.size = bs
		min_b.face_inset = face
	var isz := icon_v.custom_minimum_size.x
	icon_v.position = Vector2(bar.position.x + 8.0, bar.position.y + (bar.size.y - isz) * 0.5)
	icon_v.size = Vector2(isz, isz)
	var tx := icon_v.position.x + isz + 8.0
	title_l.position = Vector2(tx, bar.position.y)
	title_l.size = Vector2(maxf(0.0, x - tx - 6.0), bar.size.y)
	var c := client_rect()
	app.position = c.position
	app.size = c.size
	queue_redraw()


func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	title_l.add_theme_color_override("font_color", UI.TEXT if on else UI.TEXT.lerp(UI.SUB, 0.45))
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if Kit.desktop:
		# A short shadow from above: the window stands off the desktop.
		draw_rect(Rect2(4, 6, size.x, size.y), Color(UI.SHADOW, 0.35), true)
	PcLook.bevel(self, r, true)
	var bar := bar_rect()
	draw_rect(bar, PcLook.TITLE_ON if active else PcLook.TITLE_OFF, true)
	# A fine line of light along the bar's top: the glass of an old screen.
	draw_rect(Rect2(bar.position, Vector2(bar.size.x, 1.0)), Color(UI.TEXT, 0.18 if active else 0.08), true)
	var c := client_rect().grow(2.0)
	PcLook.sunken(self, c, PcLook.WELL)


func _gui_input(e: InputEvent) -> void:
	if not movable:
		return
	var mb := e as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed and bar_rect().has_point(mb.position):
			_drag = true
			_drag_from = mb.global_position - global_position
			drag_started.emit()
			accept_event()
		elif not mb.pressed and _drag:
			_drag = false
			accept_event()
		return
	var mm := e as InputEventMouseMotion
	if mm != null and _drag:
		move_to(mm.global_position - _drag_from - get_parent_control().global_position)
		accept_event()


func move_to(p: Vector2) -> void:
	## Keeps the title bar on the desktop: at least 64 of it showing.
	var room := get_parent_control().size if get_parent_control() != null else size
	p.x = clampf(p.x, -size.x + 96.0, room.x - 96.0)
	p.y = clampf(p.y, 0.0, maxf(0.0, room.y - PcLook.title_h() - edge() * 2.0))
	if position != p.round():
		position = p.round()
		moved.emit()


func set_covered(on: bool) -> void:
	## Hidden under other windows: the app is hidden too, so it stops
	## refreshing (see PcShell._update_cover); shown and refreshed again
	## as soon as any of it can be seen.
	if on == covered:
		return
	covered = on
	app.visible = not on
