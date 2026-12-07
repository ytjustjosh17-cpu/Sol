class_name MapPicker
extends Page
## Choosing your area (1.8): a plain world map in Sol's colours with a bright
## square in the middle. Pan and zoom until the square covers your town, then
## Use this area: only that rough square (one zoom-12 tile, about 5 to 10 km)
## is kept, on this device. Search finds towns and cities, and only when you
## press Search. Where you pan and what you type are never saved.
## No GPS, ever. Nothing is fetched until this page is open.

signal chosen      # the square was kept: the map loads that area
signal made_up     # the player chose the made-up town instead

const CELL_Z := MapNet.MAP_CELL_Z
const CELL_MIN_PX := 40.0      # the square must be at least this big on screen to be chosen
const PICK_ZMAX := 6000.0      # zoom: the world fits the view at 1

var view: PickView
var _search: LineEdit
var _search_b: Button
var _results: VBoxContainer
var _note: Label
var _use: Button
var _privacy: Label
var _offline: PanelContainer
var _search_row: HBoxContainer
var _split: HBoxContainer      # sideways: [title, search, Use | map, privacy line]
var _left: VBoxContainer
var _right: VBoxContainer
var net: MapNet
var _state := "checking"       # "checking" | "online" | "offline"


func _init() -> void:
	super("Your area", true)
	if Kit.desktop:
		set_meta("desk_full", true)


# ---- place, network and the world ---------------------------------------------
# The square goes to MapStore (its own file, never the save); search and the
# online check go through the page's own MapNet. Nothing here is logged or
# saved: not the pan, not the zoom, not the search text or its results.

static func place() -> Variant:
	return MapStore.place()


static func set_place(cell: Vector2i) -> void:
	MapStore.set_place(cell)


func online() -> bool:
	return _state == "online"


func checking() -> bool:
	return _state == "checking"


func map_net() -> MapNet:
	if net == null:
		net = MapNet.new()
		net.name = "MapNet"
		add_child(net)
		net.probe_done.connect(_on_probe)
		net.search_done.connect(_on_results)
		net.search_failed.connect(_on_search_failed)
	return net


func check_online() -> void:
	## The real check: can the map service be reached? Until it answers the
	## page waits quietly (no offline panel flashing up).
	_state = "checking"
	map_net().probe()
	refresh()


func _on_probe(ok: bool) -> void:
	_state = "online" if ok else "offline"
	_privacy.text = privacy_text()
	view.credit_text = String(map_net().credit()) if ok else ""
	refresh()


func source_name() -> String:
	return String(map_net().source_info()["name"])


func search_name() -> String:
	return MapNet.search_name()


func privacy_text() -> String:
	return MapNet.privacy_text(source_name())


func _start_search(text: String) -> void:
	## One request per press; results come to _on_results (memory only).
	map_net().search(text)


func _on_search_failed(why: String) -> void:
	_note.text = {"long": "That is a long name. Try the town or city on its own.", "busy": "Search is busy. Try again in a minute.", "bad": "Search didn't work. Try again later."}.get(why, "Search needs the internet. Try again later.")
	_note.visible = true


static func world_land() -> PackedVector2Array:
	## The bundled low-detail world outline (Natural Earth, no names), as
	## triangles in world 0..1.
	return MapWorld.land_tris()


static func cell_of(w: Vector2) -> Vector2i:
	return MapGeo.cell_of(w)


static func cell_rect(c: Vector2i) -> Rect2:
	return MapGeo.cell_rect(c)


# ---- page ------------------------------------------------------------------------

func build() -> void:
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED   # the map moves, not the page
	if Kit.desktop:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 8)
	body.add_child(sh)
	_search_row = sh
	_search = LineEdit.new()
	_search.placeholder_text = "Town or city"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = 48 if not Kit.desktop else Kit.ctrl_h()
	_search.add_theme_font_override("font", UI.REG)
	_search.add_theme_font_size_override("font_size", Kit.fs_body())
	_search.add_theme_color_override("font_color", UI.TEXT)
	_search.add_theme_color_override("font_placeholder_color", UI.sub())
	_search.add_theme_color_override("caret_color", UI.TEXT)
	for st in ["normal", "focus"]:
		var sb := UI.box(UI.PANEL, Kit.radius() if Kit.desktop else 24, 16, 0)
		sb.set_border_width_all(1)
		sb.border_color = UI.DIM if st == "normal" else UI.TEXT
		_search.add_theme_stylebox_override(st, sb)
	_search.text_submitted.connect(func(_t): search())   # Enter is the same as Search, never as you type
	sh.add_child(_search)
	_search_b = button("Search", false, search)
	_search_b.size_flags_horizontal = Control.SIZE_FILL
	_search_b.custom_minimum_size.x = 96
	sh.add_child(_search_b)
	_results = VBoxContainer.new()
	_results.add_theme_constant_override("separation", 0)
	body.add_child(_results)
	_note = UI.label("", Kit.fs_caption(), UI.sub())
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	body.add_child(_note)
	view = PickView.new(Kit.desktop)
	view.zmin = 0.8
	view.zmax = PICK_ZMAX
	view.edge = 0.5
	view.home_zoom = 1.0
	view.credit_text = ""   # shown once the map service answers
	view.credit_info.connect(_credit)
	view.moved.connect(_paint_use)
	body.add_child(view)
	_privacy = UI.label(privacy_text(), UI.FS_CAPTION, UI.sub())
	_privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_privacy)
	_use = button("Use this area", true, use_area)
	_use.name = "UseArea"
	body.add_child(_use)
	# Offline: a calm panel over the world, with the made-up town as the way on.
	_offline = PanelContainer.new()
	_offline.name = "Offline"
	_offline.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL, 0.96), 16, 16, 14))
	_offline.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_offline)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 8)
	_offline.add_child(ov)
	var ol := UI.label("Can't reach the map right now. Play on a made-up town and choose your area later in Settings.", Kit.fs_secondary(), UI.TEXT)
	ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov.add_child(ol)
	var mu := button("Use a made-up town", false, func():
		made_up.emit()
		pop_page.emit())
	mu.name = "MadeUp"
	ov.add_child(mu)
	resized.connect(func(): _fit.call_deferred())
	_privacy.resized.connect(func(): _fit.call_deferred())
	body.minimum_size_changed.connect(func(): _fit.call_deferred())
	_split = HBoxContainer.new()
	_split.add_theme_constant_override("separation", 16)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 10)
	_left.custom_minimum_size.x = 220
	_split.add_child(_left)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 8)
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.add_child(_right)
	Kit.layout_changed.connect(func(_l: bool): _arrange())
	Kit.layout_changed.connect(func(_l: bool): _fit.call_deferred())
	# Opens on the world, or on the square already chosen. Never on a saved pan.
	var c = place()
	if c is Vector2i:
		view.look_at_cell(c)
	check_online()


func _ready() -> void:
	super()
	if not Kit.desktop:
		_arrange()
	for b in _offline.find_children("*", "BaseButton", true, false):
		(b as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	_fit.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _split != null and is_instance_valid(_split) and _split.get_parent() == null:
		_split.free()   # only in the tree when sideways


func _arrange() -> void:
	## Upright: one column. Sideways (Kit.short): the title, search and Use
	## this area on the left; the map and its privacy line on the right.
	var side := MapPage.sideways()
	var lefts: Array = [_title_label, _search_row, _results, _note, _use]
	var rights: Array = [view, _privacy]
	if side and _split.get_parent() == null:
		for n in lefts:
			if n != null and n.get_parent() == body:
				body.remove_child(n)
				_left.add_child(n)
		for n in rights:
			body.remove_child(n)
			_right.add_child(n)
		body.add_child(_split)
	elif not side and _split.get_parent() != null:
		body.remove_child(_split)
		for n in lefts + rights:
			if n != null and n.get_parent() != null and n.get_parent() != body:
				n.get_parent().remove_child(n)
				body.add_child(n)
		body.move_child(_use, -1)
	if _title_label != null:
		_title_label.add_theme_font_size_override("font_size", UI.FS_FIGURE if side else UI.FS_TITLE)
	if not Kit.desktop:
		# Upright, a little more room at the foot: the first-time guide's slim line sits above the tab bar and must not cover "Use this area".
		_margin.add_theme_constant_override("margin_bottom", 24 if Kit.rail else 116)
	_fit.call_deferred()


func _fit() -> void:
	await get_tree().process_frame
	if not is_instance_valid(view) or not is_inside_tree():
		return
	if not Kit.desktop and MapPage.sideways() != (_split.get_parent() != null):
		_arrange()
		return
	view.custom_minimum_size.y = MapPage.fit_height(self, view, 160.0 if MapPage.sideways() else 220.0)
	if Kit.desktop:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	await get_tree().process_frame
	if not is_instance_valid(view):
		return
	refresh()
	await get_tree().process_frame
	if is_instance_valid(view):
		refresh()   # wrapped words know their height now


func refresh() -> void:
	if view == null:
		return
	var on := online()
	_offline.visible = _state == "offline"
	view.show_controls(on)
	if _offline.visible:
		var vr := Rect2(view.global_position - global_position, view.size)
		var w := minf(Kit.sheet_width(), vr.size.x - 16.0)
		_offline.size = Vector2(w, 0)
		_offline.size = Vector2(w, _offline.get_combined_minimum_size().y)
		# At the map's foot, so the world above it stays in sight.
		_offline.position = vr.position + Vector2((vr.size.x - w) * 0.5, maxf(8.0, vr.size.y - _offline.size.y - 8.0))
	_paint_use()


func _paint_use() -> void:
	if _use == null:
		return
	var can := online() and view.square_px() >= CELL_MIN_PX
	_use.text = "Use this area" if view.square_px() >= CELL_MIN_PX else "Zoom in to choose"
	Page.set_enabled(_use, can)


func search() -> void:
	## Only on Search (or Enter): one look-up per press, towns and cities only.
	var t := _search.text.strip_edges()
	if t == "":
		return
	_search.release_focus()
	for c in _results.get_children():
		c.queue_free()
	_start_search(t)


func _on_results(results: Array) -> void:
	## [{label, p: Vector2 world}]: in memory only, never logged or saved.
	_privacy.text = privacy_text()   # names the search that answered
	for c in _results.get_children():
		c.queue_free()
	_note.visible = results.is_empty()
	_note.text = "No town by that name." if results.is_empty() else ""
	for r in results.slice(0, 5):
		var row := Kit.list_row(String(r["label"]))
		var wp: Vector2 = r["p"]
		row.pressed.connect(func():
			for c in _results.get_children():
				c.queue_free()
			view.look_at_world(wp))
		_results.add_child(row)


func use_area() -> void:
	if _use.get_meta("blocked", false):
		Motion.shake(_use)
		Kit.toast("Zoom in until the square covers your town" if online() else ("Checking the map service" if checking() else "Can't reach the map right now"))
		return
	set_place(view.cell())
	chosen.emit()
	pop_page.emit()


func _credit() -> void:
	Kit.sheet("Map credit", MapNet.credit_text(String(map_net().source_info()["id"])),
		[{"text": "Close", "style": "secondary", "call": func(): pass}])


# ---- the world view ----------------------------------------------------------------

class PickView extends MapView:
	## World space (Web Mercator, 0..1) in place of a cell. The bright square
	## is the zoom-12 tile under the middle of the view, drawn at its true
	## size; zoomed out it is a small ring that says "zoom in".
	signal moved

	func _init(on_desk := false) -> void:
		super(on_desk)
		custom_minimum_size = Vector2(0, 160)
		home = Vector2(0.5, 0.5)
		fit_pins = false
		fill = false   # the whole world fits; empty bands are fine here

	func _moved() -> void:
		super()
		moved.emit()

	func cell() -> Vector2i:
		return MapPicker.cell_of(to_cell(size * 0.5))

	func square_px() -> float:
		return base() * zoom / float(1 << MapPicker.CELL_Z)

	func look_at_world(w: Vector2, z := -1.0) -> void:
		## Centre on a world point (a search result, the chosen square).
		if z <= 0.0:
			z = clampf(220.0 * float(1 << MapPicker.CELL_Z) / maxf(1.0, base()), zmin, zmax)
		zoom = z
		pan = _clamped(-(w - Vector2(0.5, 0.5)) * base() * z, z)

	func look_at_cell(c: Vector2i) -> void:
		look_at_world(MapPicker.cell_rect(c).get_center())

	func home_pan(_z := -1.0) -> Vector2:
		return Vector2.ZERO

	var _land: ArrayMesh

	func _paint_area(c: Node2D) -> void:
		c.draw_rect(Rect2(0, 0, 1, 1), UI.MAP_WATER)
		if _land == null:
			var t := MapPicker.world_land()
			if t.size() >= 3:
				_land = MapView._tri_mesh(t)
		if _land != null:
			c.draw_mesh(_land, null, Transform2D.IDENTITY, UI.MAP_LAND)

	func _paint_over(c: Control) -> void:
		# Lines of longitude and latitude every 30 degrees, faintly over the
		# world outline: a sense of place.
		var tl := to_screen(Vector2.ZERO)
		var br := to_screen(Vector2.ONE)
		var line := Color(UI.MAP_ROAD, 0.6)
		for i in range(0, 13):
			var x := lerpf(tl.x, br.x, float(i) / 12.0)
			if x > -1.0 and x < size.x + 1.0:
				c.draw_line(Vector2(x, maxf(tl.y, 0.0)), Vector2(x, minf(br.y, size.y)), line, 1.0)
		for lat in range(-60, 90, 30):
			var y := lerpf(tl.y, br.y, _merc_y(float(lat)))
			if y > -1.0 and y < size.y + 1.0:
				c.draw_line(Vector2(maxf(tl.x, 0.0), y), Vector2(minf(br.x, size.x), y), line, 1.0)
		c.draw_rect(Rect2(tl, br - tl), UI.MAP_EDGE, false, 1.0)
		# The square: true size when it can be seen, else a ring to zoom into.
		var mid := size * 0.5
		var px := square_px()
		if px >= 12.0:
			var r := MapPicker.cell_rect(cell())
			var a := to_screen(r.position)
			var b := to_screen(r.end)
			c.draw_rect(Rect2(a, b - a), Color(UI.TEXT, 0.08))
			c.draw_rect(Rect2(a, b - a), UI.TEXT, false, 2.0)
		else:
			c.draw_arc(mid, 14.0, 0.0, TAU, 40, UI.TEXT, 2.0, true)
			c.draw_circle(mid, 2.0, UI.TEXT, true, -1.0, true)

	static func _merc_y(lat: float) -> float:
		var r := deg_to_rad(clampf(lat, -85.05113, 85.05113))
		return (1.0 - log(tan(r) + 1.0 / cos(r)) / PI) * 0.5
