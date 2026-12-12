class_name MapView
extends Control
## The town map (1.8): your area's streets in Sol's own dusk, with one pin
## per company and the red sun as home. Drag to pan, pinch or wheel to
## zoom; a tap (a few units of wobble allowed) opens a pin. A drag or a
## pinch never opens one.
##
## The gestures are copied from RebirthMap (rebirth_map.gd, _gui_input):
## one transform for pan and zoom, a `_dragging` flag set by movement over
## 14 units (4 with a mouse) or by a second finger, and a tap only on release
## when not dragging and with fewer than two fingers down.
##
## Drawing: the area is baked into meshes once (land, parks, water,
## buildings, two road widths); panning and zooming only move `_canvas`, so
## nothing is re-recorded while you drag. Pins are drawn in screen space at
## one size (24 to see, 44 to tap) on `_over`.

signal pin_tapped(id: String)
signal empty_tapped
signal drag_started
signal credit_info

const PIN_R := 12.0        # the pin's disc (24 to see)
const HIT_R := 22.0        # and its tap circle (44)
const LIFT := 17.0         # the disc sits this far above its spot
const ZMIN := 0.8          # view scale: the cell fits the view at 1.0 (Data.MAP_ZOOM once helper A lands)
const ZMAX := 4.0
const LOD_BUILD := 1.6     # buildings show from this zoom
const LOD_THIN := 2.4      # and the finer road set from this one
const ROADS := [[0.0030, 0.0060], [0.0020, 0.0042]]   # [minor, major] width in cell units, per road set
const PAN_SPEED := 520.0   # arrow keys, units a second
const BTN := 48.0
const EDGE := 0.6          # pan a little past the cell's edge (its half is 0.5), no further

var desk := false
var fill := true           # an upright view: the cell fills it (fit to the height); the picker always fits
var zmin := ZMIN           # the picker zooms much further (map_picker.gd)
var zmax := ZMAX
var edge := EDGE
var zoom := 1.0:
	set(v):
		zoom = v
		_moved()
var pan := Vector2.ZERO:   # screen offset of the cell's centre from the view's centre
	set(v):
		pan = v
		_moved()
var home_zoom := 1.0
var inset_bottom := 0.0:   # a card covers this much of the map's foot: the buttons sit above it
	set(v):
		inset_bottom = v
		_place_controls()
		if _canvas != null and fill:
			pan = _clamped(pan, zoom)   # the card gone: back within the area
var inset_right := 0.0:    # and this much of its right side (a phone held sideways)
	set(v):
		inset_right = v
		_place_controls()
		if _canvas != null and fill:
			pan = _clamped(pan, zoom)   # the card gone: back within the area
var credit_text := "":
	set(v):
		credit_text = v
		if _credit != null:
			_credit.text = v
			_credit_box.visible = v != ""

var area: Object = null          # MapArea (helper B) or the stub below: tris, roads, home
var star := ""                   # a fresh game's first company: its pin is drawn bright so it is easy to find
var pins: Array = []             # Game.map_pins() shape: {id, kind, name, state, cost, units, stage, per_h}
var pos := {}                    # id -> Vector2 in cell space (0..1)
var home := Vector2(0.5, 0.5)
var filter := "all"
var matches: Callable            # (id, filter) -> bool; every pin matches when unset
var selected := ""

var _canvas: Node2D
var _over: Control
var _btns: BoxContainer
var _credit_box: HBoxContainer
var _credit: Label
var _meshes := {}                # kind -> ArrayMesh
var _lod := -1
var _touches := {}
var _pinch_d := 0.0
var _press := false
var _dragging := false
var _press_pos := Vector2.ZERO
var _hover := ""
var _mouse := Vector2(-1, -1)
var _last_base := 0.0


func _init(on_desk := false) -> void:
	desk = on_desk
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 240)
	_canvas = Canvas.new(self)
	add_child(_canvas)
	_over = Layer.new(self)
	add_child(_over)
	# + and - and Re-centre, 48 each, stacked at the foot of the right edge.
	_btns = BoxContainer.new()
	_btns.vertical = true
	_btns.add_theme_constant_override("separation", 6)
	_btns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [["zoom_in", "Zoom in", 1.25], ["zoom_out", "Zoom out", 0.8], ["recentre", "Back to home", 0.0]]:
		var b := UI.pill("", Color(UI.PANEL, 0.94), UI.TEXT, UI.FS_BODY, 24 if not desk else 8)
		b.name = String(spec[0])
		b.custom_minimum_size = Vector2(BTN, BTN)
		b.tooltip_text = String(spec[1])
		var ic := Icon.new(String(spec[0]), UI.TEXT, 20.0)
		ic.position = Vector2(14, 14)
		b.add_child(ic)
		var f: float = spec[2]
		b.pressed.connect(func():
			Kit.haptic("selection")
			if f == 0.0:
				recentre()
			else:
				zoom_step(f))
		_btns.add_child(b)
	add_child(_btns)
	# The map credit, bottom left: always shown on a real map, with (i) for the rest.
	_credit_box = HBoxContainer.new()
	_credit_box.add_theme_constant_override("separation", 0)
	_credit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_credit_box.visible = false
	_credit = UI.label("", UI.FS_CAPTION, UI.sub())
	_credit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_credit_box.add_child(_credit)
	var info := UI.pill("", Color(0, 0, 0, 0), UI.TEXT, UI.FS_BODY, 24)
	info.name = "credit_info"
	info.custom_minimum_size = Vector2(BTN, BTN)
	info.tooltip_text = "Map credit"
	var ii := Icon.new("info", UI.sub(), 18.0)
	ii.position = Vector2(15, 15)
	info.add_child(ii)
	info.pressed.connect(func(): credit_info.emit())
	_credit_box.add_child(info)
	add_child(_credit_box)
	if desk:
		set_process(true)
		mouse_exited.connect(func():
			_hover = ""
			_mouse = Vector2(-1, -1)
			_over.queue_redraw())


func _ready() -> void:
	# Kit lets every button pass presses on to what is behind it (so lists
	# scroll). On the map that would also tap the pin under a button: stop them.
	for b in _btns.get_children():
		(b as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	(_credit_box.get_child(1) as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	_moved()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _over != null:
		_over.size = size
		# The same point stays in the middle when the view changes size (a
		# list above it closes, the phone turns): pan is in units of base().
		if _last_base > 0.0 and base() != _last_base:
			pan = _clamped(pan * (base() / _last_base), zoom)
		_last_base = base()
		_place_controls()
		_fit_home()
		_moved()


var fit_pins := true   # the start zoom shows every pin round home (the picker starts on the world instead)


func _fit_home() -> void:
	## The start zoom: as close as every pin still shows round home, with room
	## for the discs and the buttons; and never so far out that two pins'
	## discs overlap (on a small phone that zooms in, and the outer pins are
	## a drag away). Never closer than LOD_THIN unless the pins need it,
	## never further than the whole cell. A view still at the start follows the new one.
	if not fit_pins or size.x <= 0.0 or size.y <= 0.0:
		return
	var was_home := at_home()
	var ext := Vector2(0.05, 0.05)
	for id in pos:
		ext = ext.max((Vector2(pos[id]) - home).abs())
	var room := size * 0.5 - Vector2(BTN + 20.0, PIN_R + LIFT + 12.0)
	var z := minf(room.x / (ext.x * base()), room.y / (ext.y * base()))
	z = minf(z, LOD_THIN - 0.01)
	z = maxf(z, sep_zoom())   # pins apart comes first (a short sideways map zooms past LOD_THIN)
	home_zoom = clampf(z, 1.0, zmax)
	if was_home:
		zoom = home_zoom
		pan = home_pan()


func sep_zoom() -> float:
	## The zoom at which the two closest pins (or a pin and home) sit a whole
	## disc apart, so no disc covers another.
	var pts: Array = pos.values()
	pts.append(home)
	var d := INF
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			d = minf(d, (pts[i] as Vector2).distance_to(pts[j]))
	if d == INF or d <= 0.0:
		return 1.0
	return (PIN_R * 2.0 + 4.0) / (d * base())


func show_controls(on: bool) -> void:
	## The zoom buttons (the picker hides them while it can't reach the map).
	_btns.visible = on


func _place_controls() -> void:
	if _btns == null:
		return
	# A column down the right side; where a card leaves no room above it
	# (a small phone), a row along the top, still clear of the card.
	_btns.vertical = true
	_btns.size = _btns.get_combined_minimum_size()
	if size.y - inset_bottom - _btns.size.y - 8.0 < 8.0:
		_btns.vertical = false
		_btns.size = _btns.get_combined_minimum_size()
	_btns.position = Vector2(size.x - inset_right - _btns.size.x - 8.0, maxf(8.0, size.y - inset_bottom - _btns.size.y - 8.0))
	_credit_box.size = _credit_box.get_combined_minimum_size()
	_credit_box.position = Vector2(10.0, maxf(0.0, size.y - inset_bottom - _credit_box.size.y))


# ---- data ---------------------------------------------------------------------

func set_area(a: Object) -> void:
	## A new area (or the made-up town): its meshes are built once, here.
	area = a
	_meshes.clear()
	if a == null:
		_canvas.queue_redraw()
		return
	var t0 := Time.get_ticks_msec()
	var tris: Dictionary = a.get("tris")
	var n := 0
	for k in ["land", "park", "water", "building"]:
		var v: PackedVector2Array = tris.get(k, PackedVector2Array())
		if v.size() >= 3:
			_meshes[k] = _tri_mesh(v)
			n += v.size() / 3
	var roads: Dictionary = a.get("roads")
	for li in ROADS.size():
		for ri in 2:
			var seg: PackedVector2Array = roads.get("minor" if ri == 0 else "major", PackedVector2Array())
			if seg.size() >= 2:
				_meshes["road%d%d" % [li, ri]] = _road_mesh(seg, float(ROADS[li][ri]))
				n += seg.size()
	var h = a.get("home")
	home = h if h is Vector2 else Vector2(0.5, 0.5)
	GameLog.info("map", "Baked in %d ms, %d triangles" % [Time.get_ticks_msec() - t0, n])
	_lod = -1
	_moved()


func set_pins(list: Array, places: Dictionary) -> void:
	pins = list
	if places != pos:
		pos = places
		_fit_home()
	if selected != "" and not pos.has(selected):
		selected = ""
	_over.queue_redraw()


static func _tri_mesh(v: PackedVector2Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


static func _road_mesh(seg: PackedVector2Array, w: float) -> ArrayMesh:
	## Each segment as a quad, its width in cell units (it grows with the zoom).
	var v := PackedVector2Array()
	v.resize((seg.size() / 2) * 6)
	var h := w * 0.5
	var k := 0
	for i in range(0, seg.size() - 1, 2):
		var a := seg[i]
		var b := seg[i + 1]
		var n := (b - a).orthogonal().normalized() * h
		v[k] = a + n
		v[k + 1] = b + n
		v[k + 2] = b - n
		v[k + 3] = a + n
		v[k + 4] = b - n
		v[k + 5] = a - n
		k += 6
	return _tri_mesh(v)


# ---- view ---------------------------------------------------------------------

func base() -> float:
	## Units per cell at zoom 1. The map: the cell fills the view (fit to the
	## longer side, so an upright phone has no empty bands above and below);
	## the picker: the whole world fits.
	return maxf(1.0, maxf(size.x, size.y) if fills() else minf(size.x, size.y))


func fills() -> bool:
	## Upright (a phone held upright): the cell fills the view's height, so
	## there are no empty bands above and below it. A wide view (sideways,
	## a tablet, a computer) shows the whole cell instead, so every pin is
	## in the start view.
	return fill and size.y > size.x


func to_screen(q: Vector2) -> Vector2:
	## A point in cell space to the map's own coordinates.
	return size * 0.5 + pan + (q - Vector2(0.5, 0.5)) * base() * zoom


func to_cell(p: Vector2) -> Vector2:
	return (p - size * 0.5 - pan) / (base() * zoom) + Vector2(0.5, 0.5)


func pin_screen(id: String) -> Vector2:
	## Where a pin's disc is drawn (its tap centre), in the map's coordinates.
	return to_screen(pos.get(id, Vector2(0.5, 0.5))) - Vector2(0, LIFT)


func home_pan(z := -1.0) -> Vector2:
	if z <= 0.0:
		z = home_zoom
	return _clamped(-(home - Vector2(0.5, 0.5)) * base() * z, z, 0.5)   # home never shows past the square's edge


func recentre() -> void:
	_glide_to(home_pan(), home_zoom)


func at_home() -> bool:
	return absf(zoom - home_zoom) < 0.001 and pan.distance_to(home_pan()) < 0.5


func zoom_step(f: float) -> void:
	## + and -: zoom about the middle of the map.
	var z := clampf(zoom * f, zoom_min(), zmax)
	_glide_to(pan * (z / zoom), z)


func pan_by(d: Vector2) -> void:
	pan = _clamped(pan + d, zoom)


func centre_on(id: String) -> void:
	## Glide so a pin sits in the middle (the desktop's list, a test).
	if pos.has(id):
		_glide_to(-(Vector2(pos[id]) - Vector2(0.5, 0.5)) * base() * zoom, zoom)


func _glide_to(p: Vector2, z: float) -> void:
	if Motion.reduced():
		zoom = z
		pan = _clamped(p, z)
		return
	var t := Motion.tween(self, "glide").set_parallel(true)
	t.tween_property(self, "pan", _clamped(p, z), Motion.d(Motion.STANDARD)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "zoom", z, Motion.d(Motion.STANDARD)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func _stop_glide() -> void:
	if has_meta("tw_glide"):
		var t = get_meta("tw_glide")
		if t is Tween and (t as Tween).is_valid():
			(t as Tween).kill()


func _clamped(p: Vector2, z: float, e := -1.0) -> Vector2:
	var ed := edge if e < 0.0 else e
	if not fill:
		var lim := ed * base() * z
		return p.clamp(Vector2(-lim, -lim), Vector2(lim, lim))
	# The view's edges may go a little past the cell's (edge - 0.5 of it), no
	# further, on each axis; a cell narrower than the view stays centred. A
	# card over the map's foot (or right side) lends that much more room, so
	# a pin near the edge can still sit clear of it.
	var lim2 := (Vector2.ONE * ed * base() * z - size * 0.5).max(Vector2.ZERO)
	return p.clamp(-lim2 - Vector2(inset_right, inset_bottom), lim2)


func _zoom_about(f: float, at: Vector2) -> void:
	var nz := clampf(zoom * f, zoom_min(), zmax)
	var k := nz / zoom
	# Keep the point under the fingers (or the pointer) still.
	var c := size * 0.5 + pan
	var np := pan + (at - c) * (1.0 - k)
	zoom = nz
	pan = _clamped(np, nz)


func zoom_min() -> float:
	## The map zooms out until the whole cell shows (no further); the picker
	## to its own zmin.
	if fills() and size.x > 0.0:
		return size.x / size.y
	return zmin


func lod() -> int:
	## 0 zoomed out, 1 buildings shown, 2 the finer road set too.
	return 2 if zoom >= LOD_THIN else (1 if zoom >= LOD_BUILD else 0)


func _moved() -> void:
	if _canvas == null or _over == null:
		return
	var s := base() * zoom
	_canvas.position = size * 0.5 + pan - Vector2(0.5, 0.5) * s
	_canvas.scale = Vector2(s, s)
	var l := lod()
	if l != _lod:
		_lod = l
		_canvas.queue_redraw()   # only when the zoom crosses a level, never while panning
	_over.queue_redraw()


func _process(delta: float) -> void:
	if desk:
		_key_pan(delta)


func _key_pan(delta: float) -> void:
	## The arrow keys move the map while it is on screen.
	if not is_visible_in_tree() or Kit.has_open():
		return
	var f := get_viewport().gui_get_focus_owner()
	if (f is LineEdit or f is TextEdit) and f.is_visible_in_tree():
		return
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_physical_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		v.y += 1.0
	if v != Vector2.ZERO:
		pan_by(-v.normalized() * PAN_SPEED * delta)


func _unhandled_key_input(e: InputEvent) -> void:
	## A computer: + and - zoom, Home re-centres.
	if not desk or not is_visible_in_tree() or Kit.has_open():
		return
	var k := e as InputEventKey
	if k == null or not k.pressed or k.is_command_or_control_pressed():
		return
	match k.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			zoom_step(1.25)
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_step(0.8)
		KEY_HOME:
			recentre()
		_:
			return
	get_viewport().set_input_as_handled()


# ---- input (RebirthMap's pattern) ----------------------------------------------

func _on_controls(p: Vector2) -> bool:
	## True for a point on the zoom buttons or the credit (a few units spare).
	for c in [_btns, _credit_box]:
		var cc := c as Control
		if cc != null and cc.visible and cc.get_rect().grow(4.0).has_point(p):
			return true
	return false


func dragging() -> bool:
	return _dragging


func _gui_input(e: InputEvent) -> void:
	# Two fingers: pinch to zoom (touch events), and the trackpad gesture.
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		_pinch_d = _pinch_dist()
		if _touches.size() >= 2:
			_start_drag()   # a pinch is never a tap
		accept_event()
		return
	if e is InputEventScreenDrag:
		_touches[e.index] = e.position
		if _touches.size() >= 2:
			var d := _pinch_dist()
			if _pinch_d > 0.0 and d > 0.0:
				_zoom_about(d / _pinch_d, _pinch_mid())
			_pinch_d = d
		accept_event()
		return
	if e is InputEventMagnifyGesture:
		_zoom_about(e.factor, e.position)
		accept_event()
		return
	if e is InputEventPanGesture and desk:
		pan_by(-e.delta * 12.0)
		accept_event()
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom_about(1.1, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom_about(1.0 / 1.1, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				if _on_controls(e.position):
					return   # the button handles it; never a tap on the map
				_stop_glide()   # a finger catches a gliding map, as on a phone
				_press = true
				_dragging = _touches.size() >= 2
				_press_pos = e.position
			else:
				if _press and not _dragging and _touches.size() < 2:
					_tap(e.position)
				_press = false
				_dragging = false
				if desk:
					mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if pin_at(e.position) != "" else Control.CURSOR_ARROW
		accept_event()
	elif e is InputEventMouseMotion and _press:
		if _touches.size() >= 2:
			accept_event()
			return
		# A few units of wobble is still a tap, not a drag (a mouse needs fewer).
		if not _dragging and e.position.distance_to(_press_pos) > (4.0 if desk else 14.0):
			_start_drag()
		if _dragging:
			pan_by(e.relative)
		accept_event()
	elif desk and e is InputEventMouseMotion:
		# Hover: the pin under the pointer shows its name and price.
		_mouse = e.position
		var h := "" if _on_controls(e.position) else pin_at(e.position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
		if h != _hover:
			_hover = h
			_over.queue_redraw()


func _start_drag() -> void:
	if not _dragging:
		_dragging = true
		_hover = ""
		drag_started.emit()


func _pinch_dist() -> float:
	if _touches.size() < 2:
		return 0.0
	var ps: Array = _touches.values()
	return (ps[0] as Vector2).distance_to(ps[1])


func _pinch_mid() -> Vector2:
	var ps: Array = _touches.values()
	return ((ps[0] as Vector2) + (ps[1] as Vector2)) * 0.5


func _tap(p: Vector2) -> void:
	if _on_controls(p):
		return
	var id := pin_at(p)
	if id != "":
		pin_tapped.emit(id)
	else:
		empty_tapped.emit()


func pin_at(p: Vector2) -> String:
	## The pin whose disc is nearest the point, within HIT_R (a 44 tap circle;
	## a mouse gets the drawn disc plus a little). Home is never a pin.
	var best := ""
	var best_d := (PIN_R + 4.0) if desk else HIT_R
	for pin in pins:
		var id := String(pin["id"])
		if not pos.has(id):
			continue
		var d := pin_screen(id).distance_to(p)
		if d <= best_d:
			best_d = d
			best = id
	return best


func _matches(id: String) -> bool:
	return filter == "all" or not matches.is_valid() or bool(matches.call(id, filter))


# ---- drawing --------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.BG)


func _paint_area(c: Node2D) -> void:
	## Cell space (0..1); _canvas's transform does the rest.
	c.draw_rect(Rect2(0, 0, 1, 1), UI.BG)
	var cols := {"land": UI.MAP_LAND, "park": UI.MAP_PARK, "water": UI.MAP_WATER, "building": UI.MAP_BUILD}
	for k in ["land", "park", "water"]:
		if _meshes.has(k):
			c.draw_mesh(_meshes[k], null, Transform2D.IDENTITY, cols[k])
	if _lod >= 1 and _meshes.has("building"):
		c.draw_mesh(_meshes["building"], null, Transform2D.IDENTITY, cols["building"])
	var li := 1 if _lod >= 2 else 0
	for ri in 2:
		var key := "road%d%d" % [li, ri]
		if _meshes.has(key):
			c.draw_mesh(_meshes[key], null, Transform2D.IDENTITY, UI.MAP_ROAD_BIG if ri == 1 else UI.MAP_ROAD)


func _paint_over(c: Control) -> void:
	## Screen space: the square's edge, home, the pins, the hover card.
	var tl := to_screen(Vector2.ZERO)
	var br := to_screen(Vector2.ONE)
	c.draw_rect(Rect2(tl, br - tl), UI.MAP_EDGE, false, 1.0)
	# Home: the red sun, the one red thing on the map.
	var hp := to_screen(home)
	c.draw_circle(hp, 16.0, Color(UI.RED, 0.16), true, -1.0, true)
	c.draw_circle(hp, 9.0, UI.RED, true, -1.0, true)
	var order: Array = []
	for pin in pins:
		if pos.has(String(pin["id"])):
			order.append(pin)
	# Lower pins over higher ones; the picked pin on top.
	order.sort_custom(func(a, b):
		if String(a["id"]) == selected or String(b["id"]) == selected:
			return String(b["id"]) == selected and String(a["id"]) != selected
		return Vector2(pos[String(a["id"])]).y < Vector2(pos[String(b["id"])]).y)
	var vis := Rect2(Vector2.ZERO, size).grow(PIN_R + LIFT + 8.0)
	for pin in order:
		var id := String(pin["id"])
		var spot := to_screen(pos[id])
		if not vis.has_point(spot):
			continue
		_paint_pin(c, pin, spot, _matches(id), id == selected)
	if desk and _hover != "" and not _dragging:
		_paint_hover(c, _hover)


static func id_of(pin: Dictionary) -> String:
	return String(pin["id"])


func _paint_pin(c: Control, pin: Dictionary, spot: Vector2, on: bool, sel: bool) -> void:
	var st := String(pin["state"])
	var fade := Color.WHITE if on else UI.MAP_FADE
	var r := PIN_R * (1.18 if sel else 1.0)
	var at := spot - Vector2(0, LIFT)
	var starred := id_of(pin) == star and st != "owned"
	var ring := UI.TEXT if (st != "locked" or starred) else UI.DIM
	var fill := UI.TEXT if st == "owned" else UI.PANEL
	var glyph := UI.INK if st == "owned" else (UI.TEXT if st == "buyable" else UI.SUB)
	if (st == "buyable" or starred) and on:
		c.draw_circle(at, r + 6.0, Color(UI.TEXT, 0.13), true, -1.0, true)   # the soft glow
	# The stem down to the spot, and the spot itself.
	c.draw_line(at + Vector2(0, r - 1.0), spot, ring * fade, 2.0, true)
	c.draw_circle(spot, 2.5, ring * fade, true, -1.0, true)
	c.draw_circle(at, r, fill * fade, true, -1.0, true)
	if st != "owned":
		c.draw_arc(at, r - 0.75, 0.0, TAU, 32, ring * fade, 1.5, true)
	if sel:
		c.draw_arc(at, r + 4.0, 0.0, TAU, 40, UI.TEXT * fade, 2.0, true)
	var tex := Icon.texture(String(Icon.KIND.get(String(pin["kind"]), "map-pin")))
	if tex != null:
		var g := r * 1.15
		c.draw_texture_rect(tex, Rect2(at - Vector2(g, g) * 0.5, Vector2(g, g)), false, glyph * fade)
	if st == "locked":
		# Coins on a small dark disc at the lower right: "save up", not shut.
		var lp := at + Vector2(r * 0.72, r * 0.72)
		c.draw_circle(lp, 7.0, UI.INK * fade, true, -1.0, true)
		var lt := Icon.texture("coins")
		if lt != null:
			c.draw_texture_rect(lt, Rect2(lp - Vector2(5, 5), Vector2(10, 10)), false, UI.SUB * fade)
	elif st == "owned":
		# How many units, small, under the pin's right shoulder.
		var t := str(int(pin.get("units", 0)))
		var f := UI.SEMI
		var fs := UI.FS_CAPTION
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Rect2(at + Vector2(r * 0.45, -r - 6.0), Vector2(w + 10.0, 17.0))
		c.draw_style_box(_badge_box(), box)
		c.draw_string(f, box.position + Vector2(5.0, 13.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT * fade)


static var _badge: StyleBoxFlat


static func _badge_box() -> StyleBoxFlat:
	if _badge == null:
		_badge = UI.box(UI.INK, 9)
		_badge.border_color = UI.TEXT
		_badge.set_border_width_all(1)
	return _badge


func _paint_hover(c: Control, id: String) -> void:
	## A computer: the pin's name and price beside the pointer.
	var pin := {}
	for p in pins:
		if String(p["id"]) == id:
			pin = p
	if pin.is_empty():
		return
	var line := String(pin["name"]) + "  " + (("%d units" % int(pin["units"])) if String(pin["state"]) == "owned" else Game.money_short(float(pin["cost"])))
	var f := UI.SEMI
	var fs := Kit.fs_secondary()
	var w := f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := pin_screen(id) + Vector2(PIN_R + 10.0, -14.0)
	var box := Rect2(at, Vector2(w + 20.0, 28.0))
	if box.end.x > size.x - 4.0:
		box.position.x = pin_screen(id).x - PIN_R - 10.0 - box.size.x
	c.draw_style_box(UI.box(Color(UI.PANEL, 0.96), 6), box)
	c.draw_string(f, box.position + Vector2(10.0, 19.0), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)


class Canvas extends Node2D:
	var m: MapView

	func _init(owner_view: MapView) -> void:
		m = owner_view

	func _draw() -> void:
		m._paint_area(self)


class Layer extends Control:
	var m: MapView

	func _init(owner_view: MapView) -> void:
		m = owner_view
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		m._paint_over(self)


# ---- the map's data ------------------------------------------------------------

static func made_up_area(seed_v: int, town: int) -> Object:
	## The made-up town (MapTownGen): Sol's own streets, no map data.
	return MapArea.made_up(seed_v, town)
