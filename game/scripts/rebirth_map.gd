class_name RebirthMap
extends Control
## The rebirth tree map (RebirthPage.TreeView). Built for 600+ nodes:
## - the links, nodes and rings are drawn once into tiles in tree space and
##   moved by one transform, so a pan redraws nothing and a zoom redraws only
##   the tiles on screen when the size has changed enough (ZOOM_STEP);
##   off-screen tiles are hidden, so only what is on screen is drawn;
## - node states are worked out once per change of the tree (not per node
##   per frame), hit tests use a grid, and names show only at readable zoom;
## - on a computer: wheel zoom at the pointer, drag to pan, arrows or WASD
##   to pan, + and - to zoom, Home to centre, Ctrl+F or the box to find a
##   node, a minimap to jump around, and a card under the pointer.

signal node_tapped(id: String)

const ZMIN := 0.18          # phone: far enough out to see the whole tree
const ZMAX := 1.6
const ZMIN_DESK := 0.12
const ZOOM_STEP := 1.15     # tiles redraw once the zoom moves this far from their drawing
const TILE := 640.0         # tile size, in tree pixels
const GRID := 120.0         # hit-test grid cell, in tree pixels
const PAN_SPEED := 900.0    # keys: screen pixels a second
const LABEL_INSET := 10.0   # desktop: names keep this far inside the map's edges
const LABEL_CLEAR := 6.0    # and at least this far from any node
const NAME_ZOOM_KEY := 0.9  # desktop: keystone and notable names from this zoom
const NAME_ZOOM_ALL := 1.25 # and every name from here (phones a little closer)
const BASE_R := {"core": 30.0, "key": 22.0, "unlock": 20.0, "notable": 17.0, "small": 12.0}

var zoom := 0.62:
	set(v):
		zoom = v
		_moved()
var pan := Vector2.ZERO:      # screen offset of the centre from the view middle
	set(v):
		pan = v
		_moved()
var home_pan := Vector2.ZERO   # phone: the start view centres the tree below the zoom buttons
var home_zoom := 0.62   # the starting zoom: smaller on a short (sideways) map so names have room
var _auto := true       # untouched since it opened: the view sits on what you can buy
var desk := false       # a computer: search, minimap, keys, a card under the pointer
## Phone: the key panel in the map's bottom left. Off when the page shows
## the key beside the map (wide), so it never sits over nodes on a short map.
var show_legend := true:
	set(v):
		show_legend = v
		queue_redraw()
var selected := ""      # desktop: the node shown in the panel
var label_rects: Array = []   # where the branch names went (for the tests)

var _press := false
var _press_pos := Vector2.ZERO
var _dragging := false
var _mini_drag := false
var _touches := {}
var _pinch_d := 0.0
var _flash_id := ""
var _flash_t := 0.0
var _btns: BoxContainer   # phone: -, + and, once moved, re-centre (taps there never reach the map)
var _home_btn: Button
var _hover_id := ""
var _mouse := Vector2(-1, -1)
var _zmin := ZMIN

var _world: Node2D
var _rings: Node2D
var _link_tiles: Array = []
var _node_tiles: Array = []
var _over: Control
var _mini: Control
var _search: LineEdit
var _results: VBoxContainer

# Node states, worked out once per change of the tree.
var _st := PackedInt32Array()
var _sig := 0
var _sig_frame := -1
var _ready_state := false

# Built once for every map: indexes into RebirthTree.nodes().
static var _ids := PackedStringArray()
static var _pos := PackedVector2Array()
static var _kind := PackedStringArray()
static var _br := PackedStringArray()
static var _index := {}
static var _links: Array = []        # [i, j] pairs, each once
static var _link_of := {}            # i -> Array of linked indexes
static var _grid := {}               # Vector2i -> Array of indexes (hit tests)
static var _tile_nodes := {}         # Vector2i -> Array of indexes
static var _tile_links := {}         # Vector2i -> Array of link indexes
static var _extent := 0.0
static var _unit := {}


static func _prepare() -> void:
	if not _ids.is_empty():
		return
	var ns: Array = RebirthTree.nodes()
	for i in ns.size():
		var n: Dictionary = ns[i]
		_ids.append(String(n["id"]))
		_pos.append(Vector2(float(n["x"]), float(n["y"])))
		_kind.append(String(n["kind"]))
		_br.append(String(n["branch"]))
		_index[String(n["id"])] = i
	for i in ns.size():
		_link_of[i] = []
	for i in ns.size():
		for l in ns[i]["links"]:
			var j := int(_index[String(l)])
			(_link_of[i] as Array).append(j)
			if i < j:
				_links.append([i, j])
	for i in _pos.size():
		var c := Vector2i(floori(_pos[i].x / GRID), floori(_pos[i].y / GRID))
		if not _grid.has(c):
			_grid[c] = []
		(_grid[c] as Array).append(i)
		var t := Vector2i(floori(_pos[i].x / TILE), floori(_pos[i].y / TILE))
		if not _tile_nodes.has(t):
			_tile_nodes[t] = []
		(_tile_nodes[t] as Array).append(i)
		_extent = maxf(_extent, _pos[i].length())
	for li in _links.size():
		var m: Vector2 = (_pos[_links[li][0]] + _pos[_links[li][1]]) * 0.5
		var t := Vector2i(floori(m.x / TILE), floori(m.y / TILE))
		if not _tile_links.has(t):
			_tile_links[t] = []
		(_tile_links[t] as Array).append(li)
	for k in ["small", "notable", "key", "unlock"]:
		var u := _shape(k, Vector2.ZERO, 1.0)
		var closed := u.duplicate()
		closed.append(u[0])
		_unit[k] = [u, closed]


static var OWNED := UI.SUB.lerp(UI.TEXT, 0.4)   # owned: bright but soft on the teal (tokens only, R1)


static func look(st: int) -> Array:
	## [fill, rim, ink] for a node in state st, in the identity's teal tones:
	## owned bright, can buy a bright TEXT rim (amber means a warning and gold
	## the casino, so neither marks a node), open but too dear a soft rim,
	## locked dim. Red is the centre's alone (the one sun). Branches differ
	## by icon and name, not colour. The map, the minimap and both keys read
	## this, so the key always matches what is drawn.
	match st:
		2:
			return [OWNED, UI.TEXT, UI.INK]
		1:
			return [UI.RAISED, UI.TEXT, UI.TEXT]
		0:
			return [UI.PANEL, Color(UI.SUB, 0.85), UI.SUB]
	return [UI.WINDOW, UI.DIM, UI.DIM]


static func link_look(sa: int, sb: int) -> Array:
	## [colour, width] for the line between two nodes in states sa and sb.
	if sa == 2 and sb == 2:
		return [Color(OWNED, 0.8), 2.5]   # your path
	if (sa == 2 and sb == 1) or (sb == 2 and sa == 1):
		return [Color(UI.TEXT, 0.85), 2.0]   # the way on: a node you can buy now
	if sa == 2 or sb == 2:
		return [Color(UI.SUB, 0.45), 1.5]
	return [Color(UI.SUB, 0.16), 1.5]


static func swatch(ci: CanvasItem, c: Vector2, st: int, r := 6.0) -> void:
	## A key's mark for state st, drawn as the map draws a node.
	var lk := look(st)
	if st == 1:
		ci.draw_circle(c, r + 3.5, Color(UI.TEXT, 0.22))   # can buy: a halo and a heavy rim (weight, not colour)
	ci.draw_circle(c, r, lk[0])
	if st < 0:
		for k in 6:   # locked: dashed, as the map draws it
			var a := TAU * float(k) / 6.0
			ci.draw_arc(c, r, a, a + TAU / 12.0, 4, lk[1], 1.5, true)
	else:
		ci.draw_arc(c, r, 0.0, TAU, 24, lk[1], 2.5 if st == 1 else 1.5, true)


static func dashes(pts: PackedVector2Array) -> PackedVector2Array:
	## Every other segment of a closed outline, as pairs for draw_multiline.
	var out := PackedVector2Array()
	for k in range(0, pts.size() - 1, 2):
		out.append(pts[k])
		out.append(pts[k + 1])
	return out


func _init(on_desk := false) -> void:
	Kit.watch(self)
	_prepare()
	custom_minimum_size = Vector2(0, 420)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	desk = on_desk
	_zmin = ZMIN_DESK if desk else ZMIN
	_st.resize(_ids.size())
	_world = Node2D.new()
	add_child(_world)
	_rings = Ring.new(self)
	_world.add_child(_rings)
	for t in _tile_links.keys():
		var tl := Tile.new(self, t, true)
		_world.add_child(tl)
		_link_tiles.append(tl)
	for t in _tile_nodes.keys():
		var tn := Tile.new(self, t, false)
		_world.add_child(tn)
		_node_tiles.append(tn)
	if desk:
		_mini = Layer.new(self, "_paint_mini")   # under the overlay, which draws the view's frame on it
		add_child(_mini)
	_over = Layer.new(self, "_paint_over")
	add_child(_over)
	if desk:
		_build_search()
		set_process(true)
		mouse_exited.connect(func():
			_hover_id = ""
			_mouse = Vector2(-1, -1)
			_over.queue_redraw())
		return
	# Zoom and centre buttons, 48 px (a finger's width), in a row along the map's top
	# right edge, above the start view's nodes (branch names keep clear of them; drag the map to see
	# anything under them).
	var col := HBoxContainer.new()
	_btns = col
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [["o", 0.0], ["−", 0.8], ["+", 1.25]]:
		var b := UI.pill("" if spec[0] == "o" else String(spec[0]), UI.RAISED, UI.TEXT, 20, 14)
		b.custom_minimum_size = Vector2(48, 48)
		var f: float = spec[1]
		if spec[0] == "o":
			var ic := Icon.new("home", UI.TEXT, 22.0)
			ic.position = Vector2(13, 13)
			b.add_child(ic)
			b.visible = false   # at the start view there is nothing to go back to
			_home_btn = b
		b.pressed.connect(func():
			Kit.haptic("selection")
			if f == 0.0:
				_glide_to(home_pan, home_zoom)
			else:
				zoom_step(f))
		col.add_child(b)
	add_child(col)


func _ready() -> void:
	# Kit lets every button pass presses on to what is behind it (so lists
	# scroll). Here that opened the node under the button: stop them.
	if _btns != null:
		for b in _btns.get_children():
			(b as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	_moved()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _over != null:
		_over.size = size
		if _mini != null:
			var side := clampf(minf(size.x, size.y) * 0.22, 120.0, 220.0)
			_mini.size = Vector2(side, side)
			_mini.position = Vector2(LABEL_INSET, size.y - side - LABEL_INSET)
			_mini.visible = size.x >= 420.0 and size.y >= 320.0
			_mini.queue_redraw()
		if size.y > 0.0:
			var hz := clampf(minf(size.x, size.y) / 365.0 * 0.62, 0.45, 0.62)
			if is_equal_approx(zoom, home_zoom):
				zoom = hz   # still at the start view: follow the new size
			home_zoom = hz
		if _btns != null:
			var hp := _clear_pan()
			if pan.is_equal_approx(home_pan):
				pan = hp   # still at the start view: keep it clear of the buttons
			home_pan = hp
		if _auto and size.y > 0.0:
			pan = open_pan()
		_moved()


# ---- view ---------------------------------------------------------------------

func open_pan() -> Vector2:
	## Where the map opens: on the spot that shows the most nodes you can buy
	## now (the nearest to the middle of equal ones), so a grown tree never
	## opens on nodes you already own. The start view stays when it shows
	## at least half as many, or nothing can be bought.
	_sync_state()
	var buys: Array = []
	for i in _ids.size():
		if _st[i] == 1:
			buys.append(_pos[i] * home_zoom)
	if buys.is_empty():
		return home_pan
	var best := home_pan
	var most := _shown(buys, home_pan) * 2   # the start view counts double
	for p in buys:
		var at := _clamped(-p, home_zoom)
		var n := _shown(buys, at)
		if n > most or (n == most and best != home_pan and at.length() < best.length()):
			most = n
			best = at
	return best


func _shown(buys: Array, at: Vector2) -> int:
	## How many of these sit well inside the map, panned to `at`.
	var half := size * 0.5 - Vector2(36, 60)   # clear of the edges, + and -, and the key
	var n := 0
	for p in buys:
		var q: Vector2 = p + at
		if absf(q.x) <= half.x and absf(q.y) <= half.y:
			n += 1
	return n


func _clear_pan() -> Vector2:
	## The start view's place: the nearest spot to the middle where no node
	## sits under + and -.
	var w := 48.0 * 2.0 + 6.0
	var r := Rect2(size.x - w - 8.0, 8.0, w, 48.0).grow(12.0 * home_zoom)
	for step in 14:
		for x in [0.0, -4.0 * step, 4.0 * step]:
			for y in [4.0 * step, 0.0, -4.0 * step]:
				var at := size * 0.5 + Vector2(x, y)
				var hit := false
				for p in _pos:
					if r.has_point(at + p * home_zoom):
						hit = true
						break
				if not hit:
					return Vector2(x, y)
	return Vector2.ZERO


func _place_btns() -> void:
	## + and - in the top right corner, and the way back beside them once the
	## map has moved.
	if _btns == null or _btns.get_parent() != self:
		return
	var away := not (pan.distance_to(home_pan) < 1.0 and absf(zoom - home_zoom) < 0.005)
	if _home_btn != null and _home_btn.visible != away:
		_home_btn.visible = away
	_btns.size = _btns.get_combined_minimum_size()
	_btns.position = Vector2(size.x - _btns.size.x - 8.0, 8.0)


func _moved() -> void:
	## Pan or zoom changed (input, a glide, a test): move the drawing, redraw
	## the tiles that are on screen and out of date, and the overlay.
	if _world == null or _over == null:
		return
	_world.position = size * 0.5 + pan
	_world.scale = Vector2(zoom, zoom)
	_place_btns()
	_sync_tiles()
	_over.queue_redraw()


func _sync_tiles() -> void:
	_sync_state()
	if zoom <= 0.0:
		return
	var vis := Rect2((-size * 0.5 - pan) / zoom, size / zoom).grow(40.0 / zoom)
	var rings: Ring = _rings
	if rings.rec_zoom <= 0.0 or _far(rings.rec_zoom):
		rings.rec_zoom = zoom
		rings.queue_redraw()
	for t in _link_tiles + _node_tiles:
		var tile: Tile = t
		var on := tile.area.intersects(vis)
		tile.visible = on
		if on and (tile.rec_sig != _sig or tile.rec_zoom <= 0.0 or _far(tile.rec_zoom)):
			tile.rec_sig = _sig
			tile.rec_zoom = zoom
			tile.queue_redraw()


var _shown_sig := 0


func redraw_if_changed() -> void:
	## A page refresh (up to 4 a second) redraws the map only when the tree
	## or the points to spend have changed: all the map shows of the game.
	var s := hash([Game.rebirth.get("nodes", {}).hash(), Game.rbp_free()])
	if s != _shown_sig:
		_shown_sig = s
		queue_redraw()


func _far(z: float) -> bool:
	return maxf(zoom / z, z / zoom) > ZOOM_STEP


func _sync_state() -> bool:
	## Works out every node's state again when the tree or the points change
	## (checked at most once a frame; a hash of the owned ids is cheap).
	var f := Engine.get_process_frames()
	if _ready_state and f == _sig_frame:
		return false
	_sig_frame = f
	var nd: Dictionary = Game.rebirth.get("nodes", {})
	var free := Game.rbp_free()
	var sig := hash([nd.hash(), free])
	if _ready_state and sig == _sig:
		return false
	_ready_state = true
	_sig = sig
	var nodes: Array = RebirthTree.nodes()
	var owned := PackedByteArray()
	owned.resize(_ids.size())
	for i in _ids.size():
		owned[i] = 1 if (i == 0 or nd.has(_ids[i])) else 0
	for i in _ids.size():
		if owned[i] == 1:
			_st[i] = 2
			continue
		var open := false
		for j in _link_of[i]:
			if owned[j] == 1:
				open = true
				break
		_st[i] = (1 if free >= int(nodes[i]["cost"]) else 0) if open else -1
	if _mini != null:
		_mini.queue_redraw()
	return true


func _state(id: String) -> int:
	## 2 owned, 1 can be bought now, 0 open but too dear, -1 locked.
	_sync_state()
	return _st[int(_index.get(id, 0))] if _index.has(id) else -1


func _rscale() -> float:
	return clampf(zoom / 0.62, 0.3, 1.6)


func _reach_of(kind: String) -> float:
	## How far a node's drawing reaches: its shape plus any outer ring.
	var r: float = float(BASE_R.get(kind, 12.0)) * _rscale()
	match kind:
		"unlock":
			return r + 6.0
		"key":
			return r + 5.0
		"notable":
			return r * 1.25 + 1.0
	return r + 1.0


func _reach(n: Dictionary) -> float:
	return _reach_of(String(n["kind"]))


func to_screen(n: Dictionary) -> Vector2:
	return size * 0.5 + pan + Vector2(float(n["x"]), float(n["y"])) * zoom


func _scr(i: int) -> Vector2:
	return size * 0.5 + pan + _pos[i] * zoom


func zoom_step(f: float) -> void:
	## + and -: zoom about the middle of the map.
	var z := clampf(zoom * f, _zmin, ZMAX)
	_glide_to(pan * (z / zoom), z)


func fit_zoom() -> float:
	## The zoom that shows the whole tree (its outer keystones and their names).
	var reach := _extent + RebirthTree.STEP * 0.45
	return clampf(minf(size.x, size.y) * 0.5 / reach, _zmin, ZMAX)


func fit() -> void:
	_glide_to(Vector2.ZERO, fit_zoom())


func home() -> void:
	_glide_to(home_pan, home_zoom)


func centre_on(id: String, z := -1.0) -> void:
	## Glide so a node sits in the middle of the map.
	if not _index.has(id):
		return
	if z <= 0.0:
		z = maxf(zoom, home_zoom)
	_glide_to(-_pos[int(_index[id])] * z, z)


func flash(id: String) -> void:
	_flash_id = id
	_flash_t = 1.0
	set_process(true)


func _glide_to(p: Vector2, z: float) -> void:
	_auto = false
	var t := create_tween().set_parallel(true)
	t.tween_property(self, "pan", _clamped(p, z), Motion.d(Motion.STANDARD)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "zoom", z, Motion.d(Motion.STANDARD)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func _clamped(p: Vector2, z: float) -> Vector2:
	var lim := (_extent + RebirthTree.STEP * 0.6) * z
	return p.clamp(Vector2(-lim, -lim), Vector2(lim, lim))


func _zoom_about(f: float, at: Vector2) -> void:
	var nz := clampf(zoom * f, _zmin, ZMAX)
	var k := nz / zoom
	# Keep the point under the fingers (or the pointer) still.
	var c := size * 0.5 + pan
	var np := pan + (at - c) * (1.0 - k)
	zoom = nz
	pan = _clamped(np, nz)


func _process(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - delta * 1.6)
		_over.queue_redraw()
	elif not desk:
		set_process(false)
	if desk:
		_key_pan(delta)


func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return (f is LineEdit or f is TextEdit) and f.is_visible_in_tree()


func _key_pan(delta: float) -> void:
	## Arrows or WASD move the map while it is on screen.
	if not is_visible_in_tree() or _typing() or Kit.has_open():
		return
	# r6: while a button has the keyboard focus, the arrows move the focus
	# (DeskFocus), not the map too; WASD still pans.
	var fo := get_viewport().gui_get_focus_owner()
	var arrows := fo == null or fo == self
	var v := Vector2.ZERO
	if (arrows and Input.is_physical_key_pressed(KEY_LEFT)) or Input.is_physical_key_pressed(KEY_A):
		v.x -= 1.0
	if (arrows and Input.is_physical_key_pressed(KEY_RIGHT)) or Input.is_physical_key_pressed(KEY_D):
		v.x += 1.0
	if (arrows and Input.is_physical_key_pressed(KEY_UP)) or Input.is_physical_key_pressed(KEY_W):
		v.y -= 1.0
	if (arrows and Input.is_physical_key_pressed(KEY_DOWN)) or Input.is_physical_key_pressed(KEY_S):
		v.y += 1.0
	if v != Vector2.ZERO:
		pan = _clamped(pan - v.normalized() * PAN_SPEED * delta, zoom)


func _unhandled_key_input(e: InputEvent) -> void:
	## + and - zoom, Home centres, Ctrl+F finds a node.
	if not desk or not is_visible_in_tree() or Kit.has_open():
		return
	var k := e as InputEventKey
	if k == null or not k.pressed:
		return
	match k.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			zoom_step(1.25)
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_step(0.8)
		KEY_HOME:
			home()
		KEY_F:
			if not k.is_command_or_control_pressed():
				return
			_search.grab_focus()
			_search.select_all()
		_:
			return
	get_viewport().set_input_as_handled()


# ---- input --------------------------------------------------------------------

func _on_buttons(p: Vector2) -> bool:
	## True for a point on the zoom and centre buttons (with a few pixels spare).
	return _btns != null and _btns.get_parent() == self and _btns.get_rect().grow(4.0).has_point(p)


func _on_mini(p: Vector2) -> bool:
	return _mini != null and _mini.visible and _mini.get_rect().has_point(p)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventGesture:
		_auto = false
	# Two fingers: pinch to zoom (touch events), and the trackpad gesture.
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		_pinch_d = _pinch_dist()
		if _touches.size() >= 2:
			_dragging = true   # a pinch is never a tap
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
		pan = _clamped(pan - e.delta * 12.0, zoom)
		accept_event()
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom_about(1.1, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom_about(1.0 / 1.1, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				if _on_buttons(e.position):
					return   # the button handles it; never a tap on the map
				if _search != null and _search.has_focus():
					_search.release_focus()
				if _on_mini(e.position):
					_mini_drag = true
					_mini_jump(e.position)
					accept_event()
					return
				_press = true
				_dragging = false
				_press_pos = e.position
			else:
				if _mini_drag:
					_mini_drag = false
				elif _press and not _dragging and _touches.size() < 2 and not Kit.stray(self):
					_tap(e.position)
				_press = false
				if desk:
					mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _node_at(e.position) != "" else Control.CURSOR_MOVE
		accept_event()
		return
	if e is InputEventMouseMotion and Kit.let_go(e):
		_mini_drag = false
		_press = false
	if e is InputEventMouseMotion and _mini_drag:
		_mini_jump(e.position)
		accept_event()
	elif desk and e is InputEventMouseMotion and not _press:
		# Hover: the node under the pointer lights up and its card shows.
		_mouse = e.position
		var h := "" if _on_mini(e.position) else _node_at(e.position)
		if h != _hover_id:
			_hover_id = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_MOVE
		_over.queue_redraw()
	elif e is InputEventMouseMotion and _press:
		if _touches.size() >= 2:
			accept_event()
			return
		# A few pixels of wobble is still a tap, not a drag (a mouse needs fewer).
		if not _dragging and e.position.distance_to(_press_pos) > (4.0 if desk else 14.0):
			_dragging = true
			_hover_id = ""
			if desk:
				mouse_default_cursor_shape = Control.CURSOR_DRAG
		if _dragging:
			pan = _clamped(pan + e.relative, zoom)
		accept_event()


func _pinch_dist() -> float:
	if _touches.size() < 2:
		return 0.0
	var ps: Array = _touches.values()
	return (ps[0] as Vector2).distance_to(ps[1])


func _pinch_mid() -> Vector2:
	var ps: Array = _touches.values()
	return ((ps[0] as Vector2) + (ps[1] as Vector2)) * 0.5


func _tap(p: Vector2) -> void:
	if _on_buttons(p):
		return
	var best := _node_at(p)
	if best != "":
		node_tapped.emit(best)


func _node_at(p: Vector2) -> String:
	## The node under a point (finger-sized on a phone: 30 px around it; a mouse 8).
	var best := ""
	var best_d := 8.0 if desk else 30.0
	var rs := _rscale()
	var q := (p - size * 0.5 - pan) / zoom
	var span := (best_d + 30.0 * rs) / zoom
	var c0 := Vector2i(floori((q.x - span) / GRID), floori((q.y - span) / GRID))
	var c1 := Vector2i(floori((q.x + span) / GRID), floori((q.y + span) / GRID))
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			var cell: Array = _grid.get(Vector2i(cx, cy), [])
			for i in cell:
				var r: float = float(BASE_R[_kind[i]]) * rs
				var d := _scr(i).distance_to(p)
				if d < best_d + r and d - r < best_d:
					best_d = d - r
					best = _ids[i]
	return best


func _get_tooltip(_at: Vector2) -> String:
	return ""   # a computer shows its own card under the pointer (_paint_card)


func _mini_rect() -> Array:
	## The minimap's scale and centre: [scale, centre in its own space].
	var side := _mini.size.x
	return [(side * 0.5 - 8.0) / (_extent + RebirthTree.STEP * 0.4), Vector2(side, side) * 0.5]


func _mini_jump(p: Vector2) -> void:
	## A click or drag on the minimap centres the map there.
	var mr := _mini_rect()
	var q: Vector2 = (p - _mini.position - mr[1]) / float(mr[0])
	pan = _clamped(-q * zoom, zoom)


# ---- search (desktop) ---------------------------------------------------------

func _build_search() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(LABEL_INSET, LABEL_INSET)
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_search = LineEdit.new()
	_search.placeholder_text = "Find a node"
	_search.custom_minimum_size = Vector2(240, 36)
	_search.clear_button_enabled = true
	_search.tooltip_text = "Name or effect (Ctrl+F)"
	_search.add_theme_font_override("font", UI.REG)
	_search.add_theme_font_size_override("font_size", Kit.fs_body())   # (search is PC only)
	_search.add_theme_color_override("font_color", UI.TEXT)
	_search.add_theme_color_override("font_placeholder_color", UI.sub())
	_search.add_theme_color_override("caret_color", UI.TEXT)
	for st in ["normal", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(UI.PANEL, 0.94)
		sb.border_color = UI.DESK_EDGE if st == "normal" else Color(UI.TEXT, 0.5)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 12
		sb.content_margin_right = 8
		_search.add_theme_stylebox_override(st, sb)
	_search.text_changed.connect(func(_t): _find())
	_search.text_submitted.connect(func(_t):
		if _results.get_child_count() > 0:
			_go_to(String(_results.get_child(0).get_meta("id"))))
	_search.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			_search.text = ""
			_find()
			_search.release_focus()
			_search.accept_event())
	box.add_child(_search)
	_results = VBoxContainer.new()
	_results.add_theme_constant_override("separation", 0)
	box.add_child(_results)


func matches(q: String, most := 6) -> Array:
	## Node ids whose name (then branch, then effect) matches, best first.
	q = q.strip_edges().to_lower()
	if q == "":
		return []
	var hits: Array = []
	var bnames := {}
	for b in RebirthTree.BRANCHES:
		bnames[String(b[0])] = String(b[1]).to_lower()
	for n in RebirthTree.nodes():
		var id := String(n["id"])
		if id == "core":
			continue
		var nm := String(n["name"]).to_lower()
		var score := -1
		if nm.begins_with(q):
			score = 0
		elif (" " + nm).contains(" " + q):
			score = 1
		elif nm.contains(q):
			score = 2
		elif String(bnames.get(String(n["branch"]), "")).begins_with(q):
			score = 3
		elif RebirthTree.describe(n["fx"]).to_lower().contains(q):
			score = 4
		if score >= 0:
			hits.append([score, int(n["cost"]), id])
	hits.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for h in hits.slice(0, most):
		out.append(h[2])
	return out


func _find() -> void:
	for c in _results.get_children():
		_results.remove_child(c)
		c.queue_free()
	for id in matches(_search.text):
		var n := RebirthTree.node(id)
		var st := _state(id)
		var b := Button.new()
		b.text = "%s   %s" % [n["name"], "Owned" if st == 2 else "%s points" % Game.group(int(n["cost"]))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(260, 36)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.add_theme_font_override("font", UI.REG)
		b.add_theme_font_size_override("font_size", UI.FS_CAPTION)
		b.add_theme_color_override("font_color", UI.TEXT if st >= 1 else UI.sub())
		b.add_theme_color_override("font_hover_color", UI.TEXT)
		for s in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(UI.PANEL, 0.96) if s == "normal" else UI.RAISED
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			b.add_theme_stylebox_override(s, sb)
		b.set_meta("id", id)
		b.pressed.connect(func(): _go_to(id))
		_results.add_child(b)


func _go_to(id: String) -> void:
	## Fly to a node, pick it and show it in the panel.
	_search.release_focus()
	for c in _results.get_children():
		_results.remove_child(c)
		c.queue_free()
	centre_on(id, clampf(maxf(zoom, 1.0), _zmin, ZMAX))
	selected = id
	flash(id)
	node_tapped.emit(id)


# ---- drawing ------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.WINDOW)
	_sig_frame = -1   # asked from outside (a buy, a rebirth): check the tree again even this frame
	_sync_tiles()   # a redraw asked for from outside (the tree changed): bring the tiles up to date
	_over.queue_redraw()


func _node_look(i: int) -> Array:
	## [fill, ring, ink] for node i in its state.
	return look(_st[i])


func _paint_tile(t: Tile) -> void:
	## One tile of links or nodes, in tree space (the world's transform puts
	## it on screen). Sizes are divided by the zoom it is drawn at.
	var z := t.rec_zoom
	var rs := clampf(z / 0.62, 0.3, 1.6)
	var pen := Pen.new(t)   # the whole tile in one go: it is drawn once and moved many times
	if t.links:
		for li in _tile_links.get(t.cell, []):
			var a: int = _links[li][0]
			var b: int = _links[li][1]
			var sa := _st[a]
			var sb := _st[b]
			var ll := link_look(sa, sb)
			pen.draw_line(_pos[a], _pos[b], ll[0], float(ll[1]) / z, true)
		pen.done()
		return
	if _stamps_zoom != z:
		_stamps_zoom = z
		_stamps = {}
	pen.looks = _stamps
	var icons := {}   # picture -> [[box, colour], ...], drawn over the shapes, one picture at a time
	for i in _tile_nodes.get(t.cell, []):
		var p := _pos[i]
		var kind := _kind[i]
		var r: float = float(BASE_R[kind]) * rs / z
		if i == 0:
			SunMark.paint(pen, p, r / SunMark.REACH)   # the centre is Sol's mark, inside the node's old disc (its reach and tap area)
			continue
		var st := _st[i]
		var look := _node_look(i)
		var unit: Array = _unit[kind]
		# Its shape: the same for every node of this kind and state at this zoom.
		pen.stamp([kind, st, look], p, _paint_node.bind(kind, st, look, unit, r, z))
		var screen_r: float = float(BASE_R[kind]) * rs
		if screen_r >= 9.0:
			var tex := Icon.texture(Icon.MAP.get(_icon(i), _icon(i)), st == 2)
			if tex:
				var sz := r * 1.1
				if not icons.has(tex):
					icons[tex] = []
				(icons[tex] as Array).append([Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), look[2]])
	pen.done()
	for tex in icons:
		for e in icons[tex]:
			t.draw_texture_rect(tex, e[0], false, e[1])


var _stamps := {}   # each look of a node at _stamps_zoom, for every tile
var _stamps_zoom := -1.0


static func _paint_node(pen: Pen, kind: String, st: int, look: Array, unit: Array, r: float, z: float) -> void:
	## A node round (0, 0): its glow, disc and rims.
	if kind == "key":
		# Keystones stand out: a soft glow.
		pen.draw_circle(Vector2.ZERO, r + 12.0 / z, Color(UI.TEXT, 0.12 if st == 2 else 0.05))
	if st == 1:
		pen.draw_colored_polygon(Transform2D(0.0, Vector2(r + 5.0 / z, r + 5.0 / z), 0.0, Vector2.ZERO) * (unit[0] as PackedVector2Array), Color(UI.TEXT, 0.2))
	var xf := Transform2D(0.0, Vector2(r, r), 0.0, Vector2.ZERO)
	pen.draw_colored_polygon(xf * (unit[0] as PackedVector2Array), look[0])
	if st >= 0:
		pen.draw_polyline(xf * (unit[1] as PackedVector2Array), look[1], (3.0 if st == 1 else 2.0) / z, true)   # can buy: a heavier rim
	else:
		pen.draw_multiline(dashes(xf * (unit[1] as PackedVector2Array)), look[1], 1.2 / z, true)   # locked: a dashed rim, not only a dimmer one (a3 M8)
	if kind == "unlock":
		pen.draw_arc(Vector2.ZERO, r + 5.0 / z, 0.0, TAU, 40, Color(look[1], 0.6), 2.0 / z, true)   # unlocks: an outer ring in the state's rim
	elif kind == "key":
		var ro := r + 4.0 / z
		pen.draw_polyline(Transform2D(0.0, Vector2(ro, ro), 0.0, Vector2.ZERO) * (unit[1] as PackedVector2Array), Color(look[1], 0.8 if st >= 0 else 0.6), 1.2 / z, true)   # a second rim


func _icon(i: int) -> String:
	return String(RebirthTree.nodes()[i]["icon"])


func _paint_rings(c: Node2D, z: float) -> void:
	## Faint rings for depth, like a star chart; the Rim a little stronger.
	var pen := Pen.new(c)
	for k in RebirthTree.RINGS:
		var r: float = RebirthTree.STEP * float(k)
		if is_equal_approx(float(k), RebirthTree.RIM_R):
			var n_b := RebirthTree.BRANCHES.size()
			var wedge := TAU / float(n_b)
			for bi in n_b:
				var a0 := -PI / 2.0 + wedge * (float(bi) - 0.5)
				pen.draw_arc(Vector2.ZERO, r, a0 + 0.02, a0 + wedge - 0.02, 48, Color(UI.TEXT, 0.07), 3.0 / z, true)
		else:
			pen.draw_arc(Vector2.ZERO, r, 0.0, TAU, 160, Color(UI.TEXT, 0.05), 1.0 / z, true)
	pen.done()


func _visible_nodes(margin: float) -> Array:
	## [index, screen position] of every node on screen (or within margin).
	var out: Array = []
	var area := Rect2(Vector2.ZERO, size).grow(margin)
	var c := size * 0.5 + pan
	for i in _pos.size():
		var s := c + _pos[i] * zoom
		if area.has_point(s):
			out.append([i, s])
	return out


class Clear:
	## Screen-space grid of the nodes on show, to ask how close a box comes to one.
	const CELL := 48.0
	var cells := {}
	var most := 0.0
	var map: RebirthMap

	func _init(m: RebirthMap, vis: Array) -> void:
		map = m
		for v in vis:
			var i: int = v[0]
			var s: Vector2 = v[1]
			var r := m._reach_of(RebirthMap._kind[i])
			most = maxf(most, r)
			var k := Vector2i(floori(s.x / CELL), floori(s.y / CELL))
			if not cells.has(k):
				cells[k] = []
			(cells[k] as Array).append([s, r])

	func gap(box: Rect2, limit := 40.0) -> float:
		## The gap between a box and the nearest node (capped at limit).
		var best := limit
		var g := box.grow(most + limit)
		for cx in range(floori(g.position.x / CELL), floori(g.end.x / CELL) + 1):
			for cy in range(floori(g.position.y / CELL), floori(g.end.y / CELL) + 1):
				for e in cells.get(Vector2i(cx, cy), []):
					var q: Vector2 = e[0]
					var d := Vector2(clampf(q.x, box.position.x, box.end.x), clampf(q.y, box.position.y, box.end.y)).distance_to(q) - float(e[1])
					best = minf(best, d)
		return best


func label_clearance(box: Rect2) -> float:
	## The gap between a name's box and the nearest node (every node; tests).
	var best := 1.0e6
	for n in RebirthTree.nodes():
		var q := to_screen(n)
		var cx := clampf(q.x, box.position.x, box.end.x)
		var cy := clampf(q.y, box.position.y, box.end.y)
		best = minf(best, Vector2(cx, cy).distance_to(q) - _reach(n))
	return best


func _paint_over(c: Control) -> void:
	## Everything in screen space over the tiles: rings round the picked and
	## hovered nodes, names, prices, the minimap's frame, the card.
	_sync_state()
	var vis := _visible_nodes(40.0)
	var clear := Clear.new(self, vis)
	var rs := _rscale()
	for v in vis:
		var i: int = v[0]
		var id := _ids[i]
		var p: Vector2 = v[1]
		var r: float = float(BASE_R[_kind[i]]) * rs
		if desk and (id == selected or id == _hover_id):
			c.draw_arc(p, r + 8.0, 0.0, TAU, 40, Color(UI.TEXT, 0.9 if id == selected else 0.35), 2.0, true)
		if id == _flash_id and _flash_t > 0.0:
			c.draw_arc(p, r + 4.0 + (1.0 - _flash_t) * 18.0, 0.0, TAU, 40, Color(UI.TEXT, _flash_t), 3.0, true)
	_edge_fade(c)
	var taken: Array = []
	if desk:
		_labels_desk(c, clear)
	else:
		_labels_phone(c, clear)
	taken.append_array(label_rects)
	_names(c, vis, clear, taken)
	if not desk:
		if show_legend:
			_draw_legend(c)
		_round_corners(c, 16.0)
	if _mini != null and _mini.visible:
		_mini_frame(c)
	if desk and _hover_id != "" and not _dragging and _mouse.x >= 0.0:
		_paint_card(c, _hover_id)


func _names(c: Control, vis: Array, clear: Clear, taken: Array) -> void:
	## Names and prices at a readable zoom: keystones, notables and unlocks
	## first, then (closer in) every node. A name that would touch a node,
	## another name or the edge is left out; prices of nodes you can buy
	## now come first.
	var near := zoom >= (NAME_ZOOM_KEY if desk else 1.0)
	var all := zoom >= (NAME_ZOOM_ALL if desk else 1.4)
	var price := zoom >= 0.85
	if not near and not price:
		return
	var f: Font = UI.SEMI
	var fs := Kit.fs_caption() if desk else 12
	var inner := Rect2(Vector2(LABEL_INSET, LABEL_INSET), size - Vector2(LABEL_INSET, LABEL_INSET) * 2.0)
	var keep_out: Array = []
	if _btns != null:
		keep_out.append(_btns.get_rect().grow(6.0))
	if not desk and show_legend:
		keep_out.append(_legend_rect().grow(6.0))
	if _mini != null and _mini.visible:
		keep_out.append(_mini.get_rect().grow(6.0))
	if _search != null:
		keep_out.append(Rect2(_search.get_parent().position, _search.get_parent().size).grow(6.0))
	var order := {"key": 0, "unlock": 0, "notable": 1, "small": 2}
	var jobs: Array = []
	for v in vis:
		var i: int = v[0]
		if i == 0:
			continue
		var k := _kind[i]
		if price and _st[i] == 1:
			jobs.append([-1, i, v[1], true])
		if all or (near and k != "small"):
			jobs.append([int(order[k]), i, v[1], false])
	jobs.sort_custom(func(a, b): return a[0] < b[0])
	var shown := 0
	var done_price := {}
	for j in jobs:
		if shown >= 160:
			break
		var i: int = j[1]
		var p: Vector2 = j[2]
		var is_price: bool = j[3]
		var txt := Game.group(int(RebirthTree.nodes()[i]["cost"])) + " points" if is_price else String(RebirthTree.nodes()[i]["name"])
		var font: Font = f if is_price or _kind[i] != "small" else UI.REG
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var th := 16.0 if desk else 15.0
		var r := _reach_of(_kind[i])
		var below := 3.0 + (14.0 if done_price.has(i) else 0.0)
		var spots := [p + Vector2(-tw * 0.5, r + below), p + Vector2(-tw * 0.5, -r - below - th),
			p + Vector2(r + 6.0, -th * 0.5), p + Vector2(-r - 6.0 - tw, -th * 0.5)]
		for s in spots:
			var box := Rect2(s, Vector2(tw, th))
			if not inner.encloses(box):
				continue
			var hit := false
			for o in taken + keep_out:
				if (o as Rect2).grow(2.0).intersects(box):
					hit = true
					break
			if hit or clear.gap(box, 4.0) < 2.0:
				continue
			taken.append(box)
			var st := _st[i]
			var col: Color = UI.TEXT if st >= 1 else UI.sub()
			var tp := Vector2(box.position.x, box.end.y - 3.0)
			c.draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(UI.WINDOW, 0.95))
			c.draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			shown += 1
			if is_price:
				done_price[i] = true
			break


func _paint_card(c: Control, id: String) -> void:
	## Desktop: what the node under the pointer gives and costs, beside it.
	var n := RebirthTree.node(id)
	if n.is_empty():
		return
	var title := String(n["name"])
	var body := "The centre of your tree" if id == "core" else RebirthTree.describe(n["fx"], Game.rb_real(n["fx"], Game.node_owned(id)), Game.node_owned(id))
	var st := _state(id)
	var tail := ""
	var tail_col: Color = UI.sub()
	if id != "core":
		if st == 2:
			tail = "Owned"
			tail_col = UI.TEXT
		elif st == 1:
			tail = "%s points" % Game.group(int(n["cost"]))
			tail_col = UI.TEXT
		elif st == 0:
			tail = "%s points · You have %s" % [Game.group(int(n["cost"])), Game.group(Game.rbp_free())]
		else:
			tail = "%s points · Buy a linked node first" % Game.group(int(n["cost"]))
	var w := 280.0
	var pad := 12.0
	var tf: Font = UI.SEMI
	var bf: Font = UI.REG
	var lines := bf.get_multiline_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, Kit.fs_caption()).y
	var h := pad * 2.0 + 20.0 + 4.0 + lines + (22.0 if tail != "" else 0.0)
	var at := _mouse + Vector2(18.0, 18.0)
	if at.x + w > size.x - 8.0:
		at.x = _mouse.x - w - 18.0
	if at.y + h > size.y - 8.0:
		at.y = _mouse.y - h - 18.0
	at = at.clamp(Vector2(8, 8), Vector2(maxf(8.0, size.x - w - 8.0), maxf(8.0, size.y - h - 8.0)))
	var rect := Rect2(at, Vector2(w, h))
	c.draw_colored_polygon(UI.rounded_rect_poly(rect.grow(1.0), 11.0), UI.DESK_EDGE)
	c.draw_colored_polygon(UI.rounded_rect_poly(rect, 10.0), Color(UI.PANEL, 0.97))
	c.draw_rect(Rect2(at + Vector2(0, 10), Vector2(3, h - 20)), UI.RED if id == "core" else look(st)[1])
	var y := at.y + pad + 14.0
	c.draw_string(tf, Vector2(at.x + pad, y), title, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, Kit.fs_body() if Kit.desktop else 15, UI.TEXT)
	y += 8.0
	c.draw_multiline_string(bf, Vector2(at.x + pad, y + 12.0), body, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, Kit.fs_caption(), -1, UI.sub())
	if tail != "":
		c.draw_string(tf, Vector2(at.x + pad, at.y + h - pad - 2.0), tail, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, Kit.fs_caption(), tail_col)


func _paint_mini(c: Control) -> void:
	## The minimap: the whole tree as dots, owned ones bright, the ones you
	## can buy in gold, the centre red.
	_sync_state()
	var side := c.size.x
	var rect := Rect2(Vector2.ZERO, c.size)
	c.draw_colored_polygon(UI.rounded_rect_poly(rect, 10.0), Color(UI.PANEL, 0.92))
	var mr := _mini_rect()
	var k: float = mr[0]
	var o: Vector2 = mr[1]
	c.draw_arc(o, RebirthTree.STEP * RebirthTree.RIM_R * k, 0.0, TAU, 64, Color(UI.TEXT, 0.08), 1.0, true)
	for i in _pos.size():
		var st := _st[i]
		var q := o + _pos[i] * k
		var col: Color = UI.RED if i == 0 else (OWNED if st == 2 else (Color(UI.TEXT, 0.55) if st == 1 else Color(UI.SUB, 0.45 if st == 0 else 0.3)))
		var r := 2.2 if (_kind[i] == "key" or i == 0) else (1.6 if st >= 1 else 1.1)
		c.draw_rect(Rect2(q - Vector2(r, r), Vector2(r, r) * 2.0), col)
	if side > 0.0:
		c.draw_polyline(UI.rounded_rect_poly(rect, 10.0) + PackedVector2Array([UI.rounded_rect_poly(rect, 10.0)[0]]), UI.DESK_EDGE, 1.0, true)


func _mini_frame(c: Control) -> void:
	## The part of the tree on screen, as a frame on the minimap.
	var mr := _mini_rect()
	var k: float = mr[0]
	var o: Vector2 = _mini.position + mr[1]
	var tl := (-size * 0.5 - pan) / zoom
	var fr := Rect2(o + tl * k, size / zoom * k).intersection(_mini.get_rect().grow(-2.0))
	if fr.size.x > 0.0 and fr.size.y > 0.0:
		c.draw_rect(fr, Color(UI.TEXT, 0.08))
		c.draw_rect(fr, Color(UI.TEXT, 0.7), false, 1.0)


func _edge_fade(c: Control) -> void:
	## The map fades out at its edges, so nodes cut by the border never
	## show as odd half shapes in the corners.
	var steps := 6
	for i in steps:
		var a := 0.16 * float(steps - i) / float(steps)
		var d := float(i) * 4.0
		var col := Color(UI.WINDOW, a)
		c.draw_rect(Rect2(0, d, size.x, 4.0), col)
		c.draw_rect(Rect2(0, size.y - d - 4.0, size.x, 4.0), col)
		c.draw_rect(Rect2(d, 0, 4.0, size.y), col)
		c.draw_rect(Rect2(size.x - d - 4.0, 0, 4.0, size.y), col)


func _legend_rect() -> Rect2:
	## Bottom left; two rows when one would not fit the map's width.
	var s := Legend.size_for(maxf(120.0, size.x - 36.0))
	var h := s.y + 6.0
	return Rect2(Vector2(8.0, size.y - 8.0 - h), Vector2(s.x + 20.0, h))


func _draw_legend(c: Control) -> void:
	## What the node looks mean, on a small panel in the bottom left.
	var lr := _legend_rect()
	c.draw_colored_polygon(UI.rounded_rect_poly(lr, 14.0), Color(UI.PANEL, 0.92))
	Legend.paint(c, lr.position + Vector2(10.0, 3.0 + Legend.ROW * 0.5), maxf(120.0, size.x - 36.0))


func _round_corners(c: Control, r: float) -> void:
	## Masks the four corners with the page colour, so the map reads as a
	## rounded card like every other one (nodes slide under the curve).
	for k in 4:
		var corner := Vector2(0.0 if k % 3 == 0 else size.x, 0.0 if k < 2 else size.y)
		var inward := Vector2(1.0 if corner.x == 0.0 else -1.0, 1.0 if corner.y == 0.0 else -1.0)
		var cc := corner + inward * r
		var pts := PackedVector2Array([corner])
		var a0 := atan2(-inward.y, 0.0)
		var steps := 8
		for i in steps + 1:
			var ang := a0 + (PI / 2.0) * float(i) / float(steps) * (1.0 if inward.x * inward.y < 0.0 else -1.0)
			pts.append(cc + Vector2(cos(ang), sin(ang)) * r)
		c.draw_colored_polygon(pts, UI.BG)


func _labels_phone(c: Control, clear: Clear) -> void:
	## Each branch name sits right beside its own trunk (never between two
	## branches), on whichever side has more room.
	var f: Font = UI.SEMI
	var fs := 12
	var keep_out := _btns.get_rect().grow(8.0) if _btns and _btns.get_parent() == self else Rect2()
	var keep_out2 := _legend_rect().grow(6.0)
	label_rects = []
	for br in RebirthTree.BRANCHES:
		var txt := String(br[1]).to_upper()
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var th := 14.0
		var g1 := RebirthTree.node("%s_t1" % br[0])
		var g2 := RebirthTree.node("%s_t2" % br[0])
		var out := Vector2(float(g2["x"]), float(g2["y"])).normalized()
		var perp := Vector2(-out.y, out.x)
		# How far the box reaches towards the trunk, so its near edge sits
		# a fixed 8 px from the line whatever the branch's angle.
		var reach := absf(perp.x) * tw * 0.5 + absf(perp.y) * th * 0.5
		var best := Rect2()
		var best_score := -1.0e9
		var spots := [(to_screen(g1) + to_screen(g2)) * 0.5, to_screen(g2)]
		if show_legend and absf(out.x) < 0.1 and spots[0].y > keep_out2.position.y - 10.0:
			spots.append(Vector2(to_screen(g1).x, keep_out2.position.y - 10.0))   # just above the key
		for at in spots:
			for sd in [1.0, -1.0]:
				var mid: Vector2 = at + perp * sd * (reach + 8.0 + 4.0)
				var box := Rect2(mid - Vector2(tw, th) * 0.5, Vector2(tw, th))
				var score := clear.gap(box, 200.0)
				if box.intersects(keep_out) or box.intersects(keep_out2):
					score -= 200.0
				if box.position.x < 4.0 or box.end.x > size.x - 4.0 or box.position.y < 4.0 or box.end.y > size.y - 4.0:
					score -= 100.0
				if score > best_score:
					best_score = score
					best = box
		# Never cut off at the map's edge: slide back inside.
		best.position.x = clampf(best.position.x, 4.0, maxf(4.0, size.x - best.size.x - 4.0))
		best.position.y = clampf(best.position.y, 4.0, maxf(4.0, size.y - best.size.y - 4.0))
		# Zoomed far out the trunks crowd together: a name that would sit on
		# one already placed is left out rather than printed over it.
		var clash := false
		for done in label_rects:
			if (done as Rect2).grow(4.0).intersects(best):
				clash = true
				break
		# Never under the zoom buttons or the key, and zoomed out a name that would sit
		# on nodes is left out too (the tree is too dense for it there).
		if clash or best.intersects(keep_out) or (show_legend and best.intersects(keep_out2)) or (zoom < home_zoom * 0.75 and clear.gap(best, 10.0) < 0.0):
			continue
		label_rects.append(best)
		var tp := Vector2(best.position.x, best.end.y - 2.0)
		# A dark halo keeps the name readable over lines and nodes.
		c.draw_string_outline(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(UI.WINDOW, 0.95))
		c.draw_string(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)


func _labels_desk(c: Control, clear: Clear) -> void:
	## Desktop: each branch name beside its own trunk, at the first place
	## (a step out from the centre, then further) that is clear of every node, the map's edges
	## and the other names. With no clear place in view, it is left out
	## (the branch's nodes say their branch in their cards).
	var f: Font = UI.SEMI
	var fs := Kit.fs_caption()
	var th := 16.0
	var inner := Rect2(Vector2(LABEL_INSET, LABEL_INSET), size - Vector2(LABEL_INSET, LABEL_INSET) * 2.0)
	var keep_out: Array = []
	if _mini != null and _mini.visible:
		keep_out.append(_mini.get_rect().grow(6.0))
	if _search != null:
		keep_out.append(Rect2(_search.get_parent().position, _search.get_parent().size).grow(6.0))
	label_rects = []
	for br in RebirthTree.BRANCHES:
		var txt := String(br[1]).to_upper()
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var chain: Array = [RebirthTree.node("%s_g" % br[0])]
		for k in range(1, 6):
			chain.append(RebirthTree.node("%s_t%d" % [br[0], k]))
		var out := Vector2(float(chain[5]["x"]), float(chain[5]["y"])).normalized()
		var perp := Vector2(-out.y, out.x)
		var reach := absf(perp.x) * tw * 0.5 + absf(perp.y) * th * 0.5
		var found := Rect2()
		var ok := false
		for k in [1, 2, 3, 0, 4]:   # a step out from the centre first, where the names have room
			var at: Vector2 = (to_screen(chain[k]) + to_screen(chain[k + 1])) * 0.5
			for off in [10.0, 20.0, 34.0]:
				for sd in [1.0, -1.0]:
					var mid: Vector2 = at + perp * sd * (reach + off)
					var box := Rect2(mid - Vector2(tw, th) * 0.5, Vector2(tw, th))
					if not inner.encloses(box):
						continue
					var hit := false
					for o in label_rects + keep_out:
						if (o as Rect2).grow(4.0).intersects(box):
							hit = true
							break
					if hit or clear.gap(box, LABEL_CLEAR + 1.0) < LABEL_CLEAR:
						continue
					found = box
					ok = true
					break
				if ok:
					break
			if ok:
				break
		if not ok:
			continue
		label_rects.append(found)
		var tp := Vector2(found.position.x, found.end.y - 2.0)
		c.draw_string_outline(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(UI.WINDOW, 0.95))
		c.draw_string(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB_DESK)


static func _shape(kind: String, p: Vector2, r: float) -> PackedVector2Array:
	## Circle for small, diamond for notable, hexagon for keystones,
	## an eight-point star for unlocks.
	var pts := PackedVector2Array()
	if kind == "unlock":
		for i in 16:
			var a := TAU * float(i) / 16.0 - PI / 2.0
			pts.append(p + Vector2(cos(a), sin(a)) * r * (1.0 if i % 2 == 0 else 0.72))
		return pts
	var n := 20
	var rot := 0.0
	if kind == "notable":
		n = 4
	elif kind == "key":
		n = 6
		rot = PI / 6.0
	for i in n:
		var a := rot + TAU * float(i) / float(n) - (PI / 2.0 if kind == "notable" else 0.0)
		pts.append(p + Vector2(cos(a), sin(a)) * r * (1.25 if kind == "notable" else 1.0))
	return pts


class Tile extends Node2D:
	## A square of the tree (links or nodes) drawn in tree space.
	var view: RebirthMap
	var cell: Vector2i
	var links := false
	var area: Rect2
	var rec_zoom := 0.0
	var rec_sig := 0

	func _init(v: RebirthMap, c: Vector2i, is_links: bool) -> void:
		view = v
		cell = c
		links = is_links
		# Links leave their tile by up to half their length; nodes by their size.
		area = Rect2(Vector2(c) * RebirthMap.TILE, Vector2.ONE * RebirthMap.TILE).grow(120.0)

	func _draw() -> void:
		view._paint_tile(self)


class Ring extends Node2D:
	var view: RebirthMap
	var rec_zoom := 0.0

	func _init(v: RebirthMap) -> void:
		view = v

	func _draw() -> void:
		view._paint_rings(self, rec_zoom)


class Layer extends Control:
	## A screen-space layer over the tiles that calls back into the map.
	var view: RebirthMap
	var fn := ""

	func _init(v: RebirthMap, f: String) -> void:
		view = v
		fn = f
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		view.call(fn, self)


class Legend:
	## What the node looks mean, drawn on the map's bottom-left panel (and
	## in one line on a computer's narrow panel). Every state the map draws.
	const ITEMS := [["Owned", 2], ["Can buy", 1], ["Can't afford", 0], ["Locked", -1]]
	const GAP := 12.0
	const ROW := 22.0

	static func fs() -> int:
		return Kit.fs_caption()

	static func _w(it: Array) -> float:
		return 13.0 + UI.REG.get_string_size(String(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs()).x

	static func rows(max_w := INF) -> Array:
		## The items in rows no wider than max_w (one row when they fit).
		var out: Array = [[]]
		var x := 0.0
		for it in ITEMS:
			var w := _w(it)
			if not (out[-1] as Array).is_empty() and x + GAP + w > max_w:
				out.append([])
				x = 0.0
			x += (GAP if not (out[-1] as Array).is_empty() else 0.0) + w
			(out[-1] as Array).append(it)
		return out

	static func size_for(max_w := INF) -> Vector2:
		var wide := 0.0
		var rs := rows(max_w)
		for row in rs:
			var x := 0.0
			for it in row:
				x += _w(it) + GAP
			wide = maxf(wide, x - GAP)
		return Vector2(wide, ROW * float(rs.size()))

	static func width() -> float:
		return size_for().x

	static func paint(ci: CanvasItem, at: Vector2, max_w := INF) -> void:
		## at: the left end of the first row's middle line.
		var f: Font = UI.REG
		var cy := at.y
		for row in rows(max_w):
			var cx := at.x + 6.0
			for it in row:
				var st: int = it[1]
				RebirthMap.swatch(ci, Vector2(cx, cy), st)
				ci.draw_string(f, Vector2(cx + 11.0, cy + 5.0), String(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs(), UI.sub())
				cx += _w(it) + GAP
			cy += ROW
