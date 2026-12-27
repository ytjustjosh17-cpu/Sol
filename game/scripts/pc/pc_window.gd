class_name PcWindow
extends Control
## A Helios OS window frame around one AppWindow: a grey bevelled frame, a
## title bar with the app's icon and name, a chunky close button (and
## minimise on a computer), and a sunken well the app sits in.
## On a computer the title bar drags the window (it stays on the desktop)
## and a press anywhere in it brings it to the front (PcShell does that).
## Its edges and corners (and the grip at the bottom right) resize it, never
## below the app's min_size nor off the desktop, and a double-click on the
## title maximises it and back (1.8; PcShell remembers both).
## On a phone it fills its page and does not move; close goes back. An upright
## phone (`bare`, set by PcAppPage) drops the frame and the close: the app
## takes the whole width, its icon and name sit in the cash pill's row, and
## Back is in the bottom bar.

signal close_pressed
signal minimise_pressed
signal drag_started
signal moved
signal resize_done              # a drag of an edge ended (PcShell remembers the size)
signal max_toggled              # maximised or back

var covered := false            # wholly under other windows: the app sleeps (PcShell._update_cover)

var app: AppWindow
var active := true
var movable := false
var bare := false                # an upright phone: no frame, edge to edge (PcAppPage)
var title_end := INF             # bare: the name stops here (the cash pill's left edge, window space)
var title_l: Label
var icon_v: PcIcons.View
var close_b: PcLook.BevelButton
var min_b: PcLook.BevelButton
var _drag := false
var _drag_from := Vector2.ZERO
var maximised := false
var restore_rect := Rect2()     # where it was before it was maximised
var home := Vector2.ZERO        # where it was last put (PcShell._fit_window)
var fit_at := Vector2.INF       # where the last fit left it
var fade: Control = null         # the soft fade over the app's bottom edge
var grip: Control = null         # the size grip (a computer)
var _rs := 0                     # the edges being dragged (EDGE_* bits), 0 = none
var _rs_rect := Rect2()
var _rs_from := Vector2.ZERO
const EDGE_L := 1
const EDGE_R := 2
const EDGE_T := 4
const EDGE_B := 8
const GRIP := 14.0               # the corner zones and the size grip
const UNMAX_SLOP := 8.0          # a maximised window's title must be dragged this far to come down
var _press_at := Vector2.ZERO


func _init(a: AppWindow, can_move := false) -> void:
	app = a
	movable = can_move
	mouse_filter = Control.MOUSE_FILTER_STOP
	name = "Window_" + a.app_id
	set_meta("tap_layer", true)   # Kit._stray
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
	fade = Fade.new()
	add_child(fade)
	a.close_requested.connect(func(): close_pressed.emit())
	if movable and Kit.desktop:
		grip = Grip.new(self)
		add_child(grip)
	resized.connect(_layout)


func _ready() -> void:
	_layout()


static func edge() -> float:
	## The frame's border: bevel plus a strip of face.
	return 4.0 if Kit.desktop else 5.0


func set_bare(on: bool) -> void:
	if on == bare:
		return
	bare = on
	close_b.visible = not on
	_layout()


func set_title_end(x: float) -> void:
	if absf(x - title_end) >= 0.5:
		title_end = x
		_layout()


func bar_rect() -> Rect2:
	if bare:
		return Rect2(0.0, 0.0, size.x, PcLook.title_h())
	var e := edge()
	return Rect2(e, e, size.x - e * 2.0, PcLook.title_h())


func client_rect() -> Rect2:
	if bare:
		return Rect2(0.0, PcLook.title_h(), size.x, maxf(0.0, size.y - PcLook.title_h()))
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
	icon_v.position = Vector2(bar.position.x + (float(AppWindow.pad()) if bare else 8.0), bar.position.y + (bar.size.y - isz) * 0.5)
	icon_v.size = Vector2(isz, isz)
	var tx := icon_v.position.x + isz + 8.0
	title_l.position = Vector2(tx, bar.position.y)
	var room := maxf(0.0, (minf(title_end - 12.0, bar.end.x - AppWindow.pad()) if bare else x - 6.0) - tx)
	title_l.size = Vector2(room, bar.size.y)
	if not Kit.desktop:
		# Bare, the name is the page's title: the title face where it fits, else the bar's own.
		var w := UI.DISPLAY.get_string_size(title_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.FS_FIGURE).x
		var big := bare and w <= room
		if big != title_l.has_meta("big"):
			if big:
				title_l.set_meta("big", true)
			else:
				title_l.remove_meta("big")
			title_l.add_theme_font_override("font", UI.DISPLAY if big else UI.SEMI)
			title_l.add_theme_font_size_override("font_size", UI.FS_FIGURE if big else UI.FS_BODY)
	var c := client_rect()
	if app.get_parent() == self:   # r6: not while the app fills a phone page (PcAppPage.set_full): a turn shrank Landfall
		app.position = c.position
		app.size = c.size
	fade.position = Vector2(c.position.x, c.end.y - Fade.H)
	fade.size = Vector2(c.size.x, Fade.H)
	if grip != null:
		grip.size = Vector2(GRIP, GRIP)
		grip.position = size - Vector2(GRIP, GRIP) - Vector2(1, 1)
		grip.visible = not maximised
	queue_redraw()


func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	title_l.add_theme_color_override("font_color", UI.TEXT if on else UI.TEXT.lerp(UI.SUB, 0.45))
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if bare:
		draw_rect(client_rect(), UI.PANEL, true)   # the name sits on the page itself
		return
	if Kit.desktop:
		# A short shadow from above: the window stands off the desktop.
		draw_rect(Rect2(4, 6, size.x, size.y), Color(UI.SHADOW, 0.35), true)
	# A thin frame in one token colour round a plain panel (no bevel).
	draw_rect(r, UI.PANEL, true)
	var bar := bar_rect()
	draw_rect(bar, PcLook.TITLE_ON if active else PcLook.TITLE_OFF, true)
	# A fine line of light along the bar's top: the glass of an old screen.
	draw_rect(Rect2(bar.position, Vector2(bar.size.x, 1.0)), Color(UI.TEXT, 0.18 if active else 0.08), true)
	if Kit.desktop:
		draw_rect(r, UI.DIM if active else Color(UI.DIM, 0.6), false, 1.0)
	# A phone: no outline (with the inset title bar it read as two frames).


func _gui_input(e: InputEvent) -> void:
	if not movable:
		return
	var mb := e as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed and mb.double_click and Kit.desktop and bar_rect().has_point(mb.position):
			_drag = false
			toggle_max()
			accept_event()
		elif mb.pressed and Kit.desktop and edges_at(mb.position) != 0:
			begin_resize(edges_at(mb.position), mb.global_position)
			accept_event()
		elif mb.pressed and bar_rect().has_point(mb.position):
			_drag = true
			_press_at = mb.global_position
			_drag_from = mb.global_position - global_position
			drag_started.emit()
			accept_event()
		elif not mb.pressed and _rs != 0:
			end_resize()
			accept_event()
		elif not mb.pressed and _drag:
			_drag = false
			accept_event()
		return
	var mm := e as InputEventMouseMotion
	if mm == null:
		return
	if (_drag or _rs != 0) and Kit.let_go(mm):
		_drag = false
		end_resize()
	if _rs != 0:
		resize_to(mm.global_position)
		accept_event()
	elif _drag:
		if maximised:
			if mm.global_position.distance_to(_press_at) < UNMAX_SLOP:
				return   # a click's jitter (a double-click to restore) is not a drag
			_unmax_under(mm.global_position)
		move_to(mm.global_position - _drag_from - get_parent_control().global_position)
		accept_event()
	elif Kit.desktop:
		mouse_default_cursor_shape = cursor_for(edges_at(mm.position))


func edges_at(p: Vector2) -> int:
	## Which edges a press at `p` (window space) takes: the frame's outer
	## strip, with GRIP-long corners. None while maximised.
	if not (movable and Kit.desktop) or maximised:
		return 0
	var e := edge() + 2.0
	var out := 0
	var near_l := p.x < e
	var near_r := p.x > size.x - e
	var near_t := p.y < edge()
	var near_b := p.y > size.y - e - 2.0
	if near_l or (near_t or near_b) and p.x < GRIP:
		out |= EDGE_L
	if near_r or (near_t or near_b) and p.x > size.x - GRIP:
		out |= EDGE_R
	if near_t or (near_l or near_r) and p.y < GRIP:
		out |= EDGE_T
	if near_b or (near_l or near_r) and p.y > size.y - GRIP:
		out |= EDGE_B
	return out


static func cursor_for(edges: int) -> Control.CursorShape:
	match edges:
		EDGE_L, EDGE_R:
			return Control.CURSOR_HSIZE
		EDGE_T, EDGE_B:
			return Control.CURSOR_VSIZE
		EDGE_L | EDGE_T, EDGE_R | EDGE_B:
			return Control.CURSOR_FDIAGSIZE
		EDGE_R | EDGE_T, EDGE_L | EDGE_B:
			return Control.CURSOR_BDIAGSIZE
	return Control.CURSOR_ARROW


func min_size() -> Vector2:
	## The app's least size (its frame round it), never more than the desktop.
	var room := get_parent_control().size if get_parent_control() != null else size
	return app.min_size.max(Vector2(220, 160)).min(room).round()


func begin_resize(edges: int, at: Vector2) -> void:
	_rs = edges
	_rs_rect = Rect2(position, size)
	_rs_from = at
	_drag = false
	drag_started.emit()


func resize_to(at: Vector2) -> void:
	## The dragged edges follow the pointer; the opposite edges stay put. Never
	## below min_size(), never past the desktop's edges.
	var room := get_parent_control().size if get_parent_control() != null else size
	var mn := min_size()
	var d := at - _rs_from
	var r := _rs_rect
	var x0 := r.position.x
	var x1 := r.end.x
	var y0 := r.position.y
	var y1 := r.end.y
	if _rs & EDGE_L:
		x0 = clampf(x0 + d.x, minf(0.0, x1 - mn.x), x1 - mn.x)
	if _rs & EDGE_R:
		x1 = clampf(x1 + d.x, x0 + mn.x, maxf(room.x, x0 + mn.x))
	if _rs & EDGE_T:
		y0 = clampf(y0 + d.y, minf(0.0, y1 - mn.y), y1 - mn.y)
	if _rs & EDGE_B:
		y1 = clampf(y1 + d.y, y0 + mn.y, maxf(room.y, y0 + mn.y))
	var nr := Rect2(Vector2(x0, y0), Vector2(x1 - x0, y1 - y0))
	nr.position = nr.position.round()
	nr.size = nr.size.round()
	if nr != Rect2(position, size):
		position = nr.position
		size = nr.size
		moved.emit()


func end_resize() -> void:
	if _rs == 0:
		return
	_rs = 0
	resize_done.emit()


func resizing() -> bool:
	return _rs != 0


func toggle_max() -> void:
	set_max(not maximised)


func set_max(on: bool) -> void:
	## Maximised: the whole desktop (the taskbar stays). Back: where it was.
	if on == maximised or not movable:
		return
	var room := get_parent_control().size if get_parent_control() != null else size
	if on:
		restore_rect = Rect2(position, size)
		maximised = true
		position = Vector2.ZERO
		size = room
	else:
		maximised = false
		var r := restore_rect if restore_rect.size.x > 0.0 else Rect2(position, size * 0.7)
		size = r.size.min(room).max(min_size())
		var hi := Vector2(maxf(0.0, room.x - size.x), maxf(0.0, room.y - size.y))
		position = r.position.clamp(Vector2.ZERO, hi).round()
	_layout()
	max_toggled.emit()
	moved.emit()


func _unmax_under(at: Vector2) -> void:
	## A drag on a maximised window's title: back to its own size, the
	## pointer at the same share along the title bar.
	var share := clampf((at.x - global_position.x) / maxf(1.0, size.x), 0.0, 1.0)
	set_max(false)
	_drag_from = Vector2(size.x * share, _drag_from.y)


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


## A soft fade over the app's bottom edge: the content melts into the frame.
## Never takes a tap.
class Fade:
	extends Control
	const H := 18.0

	func _init() -> void:
		name = "Fade"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var clear := Color(UI.PANEL, 0.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]),
			PackedColorArray([clear, clear, UI.PANEL, UI.PANEL]))


## The size grip at the bottom right (a computer): drag to resize from the
## corner. Drawn as three short diagonal ridges in the frame's colours.
class Grip:
	extends Control
	var win: PcWindow

	func _init(w: PcWindow) -> void:
		win = w
		name = "Grip"
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE

	func _gui_input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				win.begin_resize(PcWindow.EDGE_R | PcWindow.EDGE_B, mb.global_position)
			else:
				win.end_resize()
			accept_event()
			return
		var mm := e as InputEventMouseMotion
		if mm != null and win.resizing() and Kit.let_go(mm):
			win.end_resize()
		elif mm != null and win.resizing():
			win.resize_to(mm.global_position)
			accept_event()

	func _draw() -> void:
		for k in 3:
			var o := 3.0 + k * 4.0
			draw_line(Vector2(size.x - 1.0, o), Vector2(o, size.y - 1.0), PcLook.HI, 1.0)
			draw_line(Vector2(size.x - 1.0, o + 1.0), Vector2(o + 1.0, size.y - 1.0), PcLook.LO, 1.0)
