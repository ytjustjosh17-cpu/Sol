class_name HomePage
extends Page
## Inside your home (1.2): a room drawn for each home on the ladder, from a
## rented room to the island palace, with the window showing the real time of
## day. Items you own are on show: paintings on the wall, a watch on the side
## table, a car in the garage, models and relics on the shelf.

var _room: Room
var _sub: Label
var _next: Label      # what the next home adds an hour
var _shown: Label
var _shown_head: Control
var _shown_card: Control
var _grid: GridContainer
var _shown_key := "-"
var _two: TwoColMove


func _init() -> void:
	super(String(Data.HOMES[Game.home][0]), true)
	wide = true   # wide screens: the room on the left, what's on show on the right


func build() -> void:
	if Kit.desktop:
		_d_build()
		return
	_sub = UI.label("", UI.FS_SECONDARY, UI.SUB)
	body.add_child(_sub)
	_next = UI.label("", UI.FS_SECONDARY, UI.SUB)
	_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_next)
	var c := card()
	_room = Room.new()
	_room.custom_minimum_size = Vector2(0, 400)
	c.add_child(_room)
	# What's on show: one set per row, name and how many you have.
	section("On show")
	_shown_head = body.get_child(body.get_child_count() - 1)
	var sc := card()
	_shown_card = sc.get_parent()
	var pad := padded(sc, 16, 0)
	_grid = GridContainer.new()
	_grid.columns = 1
	_grid.add_theme_constant_override("v_separation", 0)
	pad.add_child(_grid)
	_shown = UI.label("Nothing yet", UI.FS_SECONDARY, UI.SUB)
	_shown.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_shown)
	_two = TwoColMove.new(body, [_sub, _next, c.get_parent()], [_shown_head, _shown_card, _shown], 0.56)
	Kit.layout_changed.connect(func(_l: bool): refresh())
	_two.apply.call_deferred(Kit.wide)


func refresh() -> void:
	if _desk:
		_d_refresh()
		return
	if _room == null:
		return
	var h: Array = Data.HOMES[Game.home]
	_sub.text = "%s · home %d/%d" % [h[1], Game.home + 1, Data.HOMES.size()]
	if Game.home > 0:
		_sub.text = "%s · +%d%% income" % [h[1], int(round(Data.HOME_BONUS * 100.0 * float(Game.home)))]
	# What the next move adds an hour, now (Items shows its %).
	var more := ItemsPage.gain_h(Data.HOME_BONUS)
	_next.visible = Game.home < Data.HOMES.size() - 1 and more >= 1.0
	_next.text = "The next home adds %s" % UI.per_h(more, true)
	var parts: Array = []
	for col in Game.collections():
		var n := Game.collection_count(String(col["id"]))
		if n > 0:
			parts.append([String(col["id"]), String(col["name"]), n])
	_shown.visible = parts.is_empty()
	# Nothing on show yet: the room takes the space instead of a big gap.
	# Upright, the room takes about a third of the screen, so the first rows
	# of On show are in view too (400 left them under the bar on most phones).
	var vh := get_viewport_rect().size.y
	_room.custom_minimum_size.y = clampf(vh * 0.36, 200.0, 400.0) if not parts.is_empty() else clampf(vh * 0.6, 300.0, 540.0)
	if Kit.wide:
		# Wide, the room has its own column: as tall as fits under the title
		# (220 on a phone held sideways, up to 540 on a tall screen).
		_room.custom_minimum_size.y = clampf(get_viewport_rect().size.y - 170.0, 220.0, 540.0)
	_shown_head.visible = not parts.is_empty()
	_shown_card.visible = not parts.is_empty()
	var key := str(parts)
	if key != _shown_key:
		_shown_key = key
		for ch in _grid.get_children():
			ch.queue_free()
		for pt in parts:
			var cell := HBoxContainer.new()
			cell.custom_minimum_size = Vector2(0, 44)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.add_theme_constant_override("separation", 8)
			var art := ItemArt.new(pt[0], maxi(0, HomePage.best_item(pt[0])), 28.0)
			art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(art)
			var nm := UI.label(pt[1], UI.FS_SECONDARY)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			nm.clip_text = true
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cell.add_child(nm)
			var cnt := UI.label("%d of %d" % [pt[2], Game.collection(String(pt[0]))["items"].size()], UI.FS_SECONDARY, UI.SUB)
			cnt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(cnt)
			_grid.add_child(cell)
	_room.set_home(Game.home)


static func best_item(col: String) -> int:
	## The most valuable item you own in a collection, or -1.
	var c := Game.collection(col)
	if c.is_empty():
		return -1
	for i in range(c["items"].size() - 1, -1, -1):
		if Game.item_owned(col, i):
			return i
	return -1


class Room extends Control:
	## The drawn room, one for each home on the ladder. The back wall has a
	## window onto the view from that home (the city, the harbour, the sea,
	## the fields or the clouds) with the one sun at its real height, and the
	## furniture stands on a floor in perspective. Items you own are small
	## ItemArt pictures put on the plan's slots: a painting over the console
	## (or the fireplace), a watch on its top, models and relics on the
	## sideboard under the window, and the car in the garage behind a glass
	## wall from the town house up, or parked in the street outside before
	## that. A front layer dims it all at night and lets the lamps glow, so
	## the pieces belong to the room instead of sitting on top of it.
	var tier := -1
	var corner := UI.BG   # what shows past the rounded corners (the page behind)
	var _sig := ""
	var _front: Front
	var _car_out := false   # the car is parked in the street (drawn under the window frame)

	class Front extends Control:
		## Drawn over the pieces: the garage glass, the night and the lamps.
		var room   # the Room it covers

		func _draw() -> void:
			if room:
				room._draw_front(self)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		resized.connect(_place_items)

	func set_home(t: int) -> void:
		var sig := "%d|%s" % [t, SkyTime.key()]
		for col in ["art", "watches", "cars", "jets", "yachts", "islands", "relics"]:
			sig += "|%d" % HomePage.best_item(col)
		if sig == _sig:
			return
		_sig = sig
		tier = t
		_place_items()
		queue_redraw()

	# ---- the plan: one source for where furniture and pieces go ------------

	func _floor_y() -> float:
		return size.y * 0.8

	func _u() -> float:
		## Scale for fixed sizes: 1 in a 400 px tall room.
		return clampf(size.y / 400.0, 0.55, 1.35)

	func _garage() -> bool:
		return tier >= 3   # the town house and up

	func _fireplace() -> bool:
		return tier >= 6   # the country estate and up

	func _plan() -> Dictionary:
		var w := size.x
		var h := size.y
		var fy := _floor_y()
		var rich := float(tier) / float(Data.HOMES.size() - 1)   # 0 rented room .. 1 palace
		var p := {}
		# Left: a console table, a fireplace in the big houses, a crate by the
		# bed in the rented room. `left` is the surface the watch stands on.
		var lx := w * 0.04
		var lw := w * 0.23
		var ltop := fy - h * (0.3 if _fireplace() else (0.1 if tier == 0 else 0.15))
		p["left"] = Rect2(lx, ltop, lw, fy - ltop)
		if tier == 0:
			p["left"] = Rect2(lx + lw * 0.66, ltop, lw * 0.34, fy - ltop)   # the crate
		# The window, centred on the back wall; a glass wall high up.
		var ww := w * (0.24 + 0.14 * rich)
		if tier == 4 or tier == 7:
			ww = w * 0.4
		var cx := w * 0.5
		var board_top := fy - h * (0.1 if tier == 0 else 0.17)
		var wtop := h * (0.13 if tier <= 1 else 0.09)
		var win := Rect2(cx - ww * 0.5, wtop, ww, board_top - h * 0.08 - wtop)
		p["window"] = win
		p["board"] = Rect2(win.position.x - w * 0.01, board_top, win.size.x + w * 0.02, fy - board_top)
		p["sofa"] = Rect2(cx - ww * 0.5, fy - h * 0.05, ww, h * 0.15)   # in front of the sideboard, nearer to you
		p["garage"] = Rect2(w * 0.75, 0.0, w * 0.25, fy) if _garage() else Rect2()
		# The plant stands on the floor right of the sideboard; with no garage
		# a floor lamp stands between them.
		p["plant_x"] = (win.end.x + w * 0.75) * 0.5 if _garage() else w * 0.9
		p["lamp_x"] = -1.0 if _garage() else w * 0.77
		# The painting hangs over the left furniture, clear of the watch.
		var ws := clampf(28.0 * _u(), 18.0, 36.0)
		p["watch_size"] = ws
		var ptop := h * 0.1
		var pbot := ltop - ws - h * 0.04
		var lfull := Rect2(lx, ltop, lw, fy - ltop)
		var ps := clampf(minf(lfull.size.x * 0.95, (pbot - ptop) / 0.8), 24.0, 96.0 * _u())
		p["paint"] = Rect2(lx + (lw - ps) * 0.5, ptop - ps * 0.1, ps, ps)
		return p

	func _place_items() -> void:
		for ch in get_children():
			ch.queue_free()
		_front = null
		_car_out = false
		if size.x < 50.0 or tier < 0:
			return
		var p := _plan()
		var fy := _floor_y()
		# A painting on the wall over the left furniture.
		var art := HomePage.best_item("art")
		if art >= 0:
			var pr: Rect2 = p["paint"]
			_add(ItemArt.new("art", art, pr.size.x), pr.position)
		# A watch on the console, the crate or the mantel (right of the lamp).
		var watch := HomePage.best_item("watches")
		if watch >= 0:
			var l: Rect2 = p["left"]
			var ws: float = p["watch_size"]
			var wx := l.position.x + l.size.x * (0.5 if tier == 0 else 0.7) - ws * 0.5
			_add(ItemArt.new("watches", watch, ws), Vector2(wx, l.position.y - ws * 0.96))
		# The car: in the garage behind the glass, or in the street outside.
		var car := HomePage.best_item("cars")
		if car >= 0:
			if _garage():
				var g: Rect2 = p["garage"]
				var cs := minf(g.size.x * 1.02, g.size.y * 0.8)
				_add(ItemArt.new("cars", car, cs), Vector2(g.position.x + (g.size.x - cs) * 0.5 + cs * 0.02, fy - cs * 0.83))
			else:
				var win: Rect2 = p["window"]
				var cs2 := clampf(win.size.x * 0.32, 20.0, 64.0)
				var street := win.end.y - win.size.y * 0.05
				_add(ItemArt.new("cars", car, cs2), Vector2(win.position.x + win.size.x * 0.52 - cs2 * 0.5, street - cs2 * 0.83))
				_car_out = true
		# Models and relics stand on the sideboard, spread along its top.
		var pieces: Array = []
		for col in ["jets", "yachts", "islands", "relics"]:
			var i := HomePage.best_item(col)
			if i >= 0:
				pieces.append([col, i])
		if not pieces.is_empty():
			var b: Rect2 = p["board"]
			var n := pieces.size()
			var gap := 6.0 * _u()
			var ps := minf(clampf(32.0 * _u(), 18.0, 42.0), (b.size.x - 8.0 - gap * float(n - 1)) / float(n))
			var x := b.position.x + (b.size.x - (ps * float(n) + gap * float(n - 1))) * 0.5
			for pc in pieces:
				_add(ItemArt.new(pc[0], pc[1], ps), Vector2(x, b.position.y - ps * 0.94))
				x += ps + gap
		_front = Front.new()
		_front.room = self
		_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_front.size = size
		add_child(_front)

	func _add(c: Control, pos: Vector2) -> void:
		c.position = pos
		add_child(c)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAW and _front:
			_front.queue_redraw()

	# ---- colours -----------------------------------------------------------

	func _wall() -> Color:
		return [UI.WINDOW, UI.PANEL, UI.PANEL.lerp(UI.RAISED, 0.12), UI.PANEL.lerp(UI.RAISED, 0.2),
			UI.PANEL.lerp(UI.SIDE, 0.25), UI.PANEL.lerp(UI.RAISED, 0.28), UI.PANEL.lerp(UI.RAISED, 0.22),
			UI.PANEL.lerp(UI.SIDE, 0.15), UI.PANEL.lerp(UI.RAISED, 0.3)][clampi(tier, 0, 8)]

	func _wood() -> Color:
		return UI.RAISED.lerp(UI.GOLD, 0.14).darkened(0.2)

	func _wood_dk() -> Color:
		return UI.RAISED.lerp(UI.GOLD, 0.1).darkened(0.5)

	func _fabric() -> Color:
		return UI.HAZE.lerp(UI.TRACK, 0.45) if tier < 6 else UI.HAZE.lerp(UI.RAISED, 0.3)

	# ---- the back: walls, view, furniture -----------------------------------

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 50.0 or tier < 0:
			return
		var p := _plan()
		var fy := _floor_y()
		var u := _u()
		var wall := _wall()
		var win: Rect2 = p["window"]
		var room_w: float = w * 0.75 if _garage() else w
		# Wall, a little darker under the ceiling.
		draw_rect(Rect2(0, 0, w, fy), wall, true)
		for k in 4:
			draw_rect(Rect2(0, 0, w, h * (0.04 + 0.05 * k)), Color(UI.INK, 0.05), true)
		if tier in [3, 6, 8]:
			# Panelling on the lower wall: a dado rail and sunk panels.
			var ry := fy - h * 0.24
			draw_rect(Rect2(0, ry, room_w, 3.0 * u), Color(UI.INK, 0.3), true)
			draw_rect(Rect2(0, ry, room_w, 1.0), Color(UI.TEXT, 0.06), true)
			var pw := 46.0 * u
			var px := 10.0 * u
			while px + pw < room_w:
				draw_rect(Rect2(px, ry + 10.0 * u, pw, fy - ry - 22.0 * u), Color(UI.INK, 0.18), false, 1.5)
				px += pw + 12.0 * u
		if tier == 2:
			draw_rect(Rect2(0, h * 0.06, room_w, 2.0), Color(UI.INK, 0.3), true)   # a picture rail
		if tier >= 4:
			# A cornice along the ceiling; gold trim in the grandest homes.
			draw_rect(Rect2(0, 0, room_w, h * 0.03), wall.darkened(0.25), true)
			draw_rect(Rect2(0, h * 0.03, room_w, 1.5), Color(UI.TEXT, 0.07), true)
			if tier >= 7:
				draw_rect(Rect2(0, h * 0.03 - 2.0, room_w, 2.0), Color(UI.GOLD, 0.7), true)
		if _garage():
			_garage_back(p["garage"], fy)
		_floor(fy, room_w)
		# The window: the view, then the frame over it.
		_view(win)
		if not _car_out:
			_frame(self, win)
		# Daylight from the window on the floor (gone at night).
		var day := 1.0 - SkyTime.night()
		if day > 0.05:
			var lp := PackedVector2Array([Vector2(win.position.x, fy), Vector2(win.end.x, fy), Vector2(win.end.x + win.size.x * 0.3, h), Vector2(win.position.x + win.size.x * 0.1, h)])
			draw_colored_polygon(lp, Color(UI.FLASH, 0.05 * day))
		if tier >= 2 and tier != 4 and tier != 7:
			_curtains(win, p["board"].position.y)
		_ceiling_light(p, win)
		_left(p, fy)
		_board(p["board"])
		if tier >= 1:
			_rug(p["sofa"], fy)
			_sofa(p["sofa"])
		if tier >= 1:
			_plant(p["plant_x"], fy)
		if p["lamp_x"] > 0.0:
			_floor_lamp(p["lamp_x"], fy)

	func _floor(fy: float, room_w: float) -> void:
		## Boards (or wide stone tiles from the penthouse up) running back to
		## the window, darker at the back, with a skirting board.
		var w := size.x
		var h := size.y
		var tiles := tier >= 4
		var base := UI.RAISED.lerp(UI.SUB, 0.1) if tiles else _wood()
		draw_rect(Rect2(0, fy, w, h - fy), base, true)
		var vp := Vector2(w * 0.5, fy - h * 0.9)
		var step := w * (0.14 if tiles else 0.07)
		var xb := -w * 0.5
		while xb < w * 1.5:
			var t := (fy - vp.y) / (h - vp.y)
			var xt := vp.x + (xb - vp.x) * t
			draw_line(Vector2(xt, fy), Vector2(xb, h), Color(UI.INK, 0.22 if tiles else 0.3), 1.0, true)
			xb += step
		var y := fy
		var gap := (h - fy) * (0.16 if tiles else 0.11)
		while y < h:
			if tiles:
				draw_line(Vector2(0, y), Vector2(w, y), Color(UI.INK, 0.2), 1.0)
			y += gap
			gap *= 1.25
		for k in 3:   # the back of the floor in shade
			draw_rect(Rect2(0, fy, w, (h - fy) * (0.15 + 0.2 * k)), Color(UI.INK, 0.08), true)
		if tiles:
			draw_rect(Rect2(0, fy, w, 1.0), Color(UI.TEXT, 0.05), true)
		# Skirting board along the room's wall.
		draw_rect(Rect2(0, fy - h * 0.022, room_w, h * 0.022), _wall().darkened(0.3), true)
		draw_rect(Rect2(0, fy - h * 0.022, room_w, 1.0), Color(UI.TEXT, 0.06), true)

	func _garage_back(g: Rect2, fy: float) -> void:
		## The garage beyond a glass wall: its own darker walls, a roller door
		## on the back wall, a concrete floor and a strip light.
		var h := size.y
		var u := _u()
		draw_rect(g, UI.PANEL.lerp(UI.SIDE, 0.35), true)
		var door := Rect2(g.position.x + g.size.x * 0.1, h * 0.26, g.size.x * 0.8, fy - h * 0.26)
		draw_rect(door, UI.RAISED.lerp(UI.PANEL, 0.35), true)
		var sy := door.position.y + 5.0 * u
		while sy < door.end.y:
			draw_rect(Rect2(door.position.x, sy, door.size.x, 1.0), Color(UI.INK, 0.35), true)
			sy += 7.0 * u
		draw_rect(Rect2(door.position.x - 3.0, door.position.y - 3.0, door.size.x + 6.0, 3.0), Color(UI.INK, 0.4), true)
		draw_rect(Rect2(g.position.x + g.size.x * 0.2, h * 0.06, g.size.x * 0.6, 3.0 * u), Color(UI.TEXT, 0.55), true)   # the strip light
		draw_rect(Rect2(g.position.x, fy, g.size.x, h - fy), UI.SIDE.lerp(UI.TRACK, 0.35), true)
		for k in 3:
			draw_rect(Rect2(g.position.x, fy, g.size.x, (h - fy) * (0.2 + 0.25 * k)), Color(UI.INK, 0.08), true)

	func _frame(ci: CanvasItem, win: Rect2) -> void:
		## The window frame, glazing bars and sill. Arched bays in the villa
		## and the palace; thin dark mullions in a glass wall.
		var u := _u()
		var fr := UI.TRACK.lerp(UI.SUB, 0.25)
		var fw := 4.0 * u
		if tier == 5 or tier == 8:
			var bays := 3
			var bw := win.size.x / float(bays)
			var wall := _wall()
			for b in bays:
				var x0 := win.position.x + bw * float(b)
				var c := Vector2(x0 + bw * 0.5, win.position.y + bw * 0.5)
				# Fill the corners above each arch with wall.
				var arch := PackedVector2Array()
				for i in 17:
					var a := PI + PI * float(i) / 16.0
					arch.append(c + Vector2(cos(a), sin(a)) * bw * 0.5)
				var corners := PackedVector2Array([Vector2(x0, win.position.y), Vector2(x0 + bw, win.position.y)])
				for i in range(arch.size() - 1, -1, -1):
					corners.append(arch[i])
				ci.draw_colored_polygon(corners, wall)
				var line := arch.duplicate()
				line.insert(0, Vector2(x0, win.end.y))
				line.append(Vector2(x0 + bw, win.end.y))
				ci.draw_polyline(line, fr, fw, true)
				ci.draw_line(Vector2(x0 + bw * 0.5, c.y), Vector2(x0 + bw * 0.5, win.end.y), fr, fw * 0.5, true)
			ci.draw_rect(Rect2(win.position.x - 6.0 * u, win.end.y, win.size.x + 12.0 * u, 5.0 * u), fr.lightened(0.1), true)
			return
		if tier == 4 or tier == 7:
			var panes := 4
			for i in range(1, panes):
				var px := win.position.x + win.size.x * float(i) / float(panes)
				ci.draw_rect(Rect2(px - 1.0, win.position.y, 2.0, win.size.y), Color(UI.INK, 0.8), true)
			ci.draw_rect(win, Color(UI.INK, 0.8), false, 3.0 * u)
			return
		var cols := 2 if tier <= 1 else 3
		for i in range(1, cols):
			var px2 := win.position.x + win.size.x * float(i) / float(cols)
			ci.draw_rect(Rect2(px2 - fw * 0.3, win.position.y, fw * 0.6, win.size.y), fr, true)
		ci.draw_rect(Rect2(win.position.x, win.position.y + win.size.y * 0.42, win.size.x, fw * 0.6), fr, true)
		ci.draw_rect(win, fr, false, fw)
		ci.draw_rect(Rect2(win.position.x - 6.0 * u, win.end.y, win.size.x + 12.0 * u, 5.0 * u), fr.lightened(0.1), true)   # the sill
		ci.draw_rect(Rect2(win.position.x - 6.0 * u, win.end.y + 5.0 * u, win.size.x + 12.0 * u, 2.0), Color(UI.INK, 0.3), true)

	func _view(r: Rect2) -> void:
		## What you see through the window: sky, the sun at its real height
		## (low and dim at night, as in every scene), then the view of that
		## home, with lit windows after dark.
		var n := SkyTime.night()
		draw_rect(r, UI.SKY, true)
		for k in 3:   # a little haze low in the sky
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * (0.4 + 0.15 * k), r.size.x, r.size.y * (0.6 - 0.15 * k)), Color(UI.HAZE, 0.12 * (1.0 - n * 0.6)), true)
		if n > 0.3:
			var rs := RandomNumberGenerator.new()
			rs.seed = 7 + tier
			for i in 10:
				draw_rect(Rect2(r.position + Vector2(rs.randf() * r.size.x, rs.randf() * r.size.y * 0.35), Vector2(1.5, 1.5)), Color(UI.TEXT, 0.35 * n), true)
		var sun := SkyTime.sun_center(r.size.x, r.size.y, Vector2(r.size.x * 0.68, r.size.y * 0.3))
		var sr := minf(minf(r.size.x, r.size.y) * 0.2, 26.0 * _u())
		# Only a sun up in the sky: one sunk behind the skyline reads as a stray
		# red shard in a small window, so low and at night it is not drawn.
		if sun.y + sr > 0.0 and sun.y < r.size.y * 0.5:
			for piece in Geometry2D.intersect_polygons(UI.circle_poly(r.position + sun, sr, 48), UI.rect_poly(r)):
				Art.tri(self, piece, SkyTime.sun_colour())   # a clipped piece can be a sliver: Art.tri skips it
		var base := r.end.y
		var far := UI.FAR.lerp(UI.SKY, 0.35)
		var near := UI.FAR.lerp(UI.SIDE, 0.5)
		var lit := Color(UI.GOLD, 0.75 * n + 0.1)
		match tier:
			5, 8:
				# The sea to the horizon; a far headland or an islet.
				var hz := r.position.y + r.size.y * 0.62
				draw_rect(Rect2(r.position.x, hz, r.size.x, base - hz), UI.FAR.lerp(UI.HAZE, 0.3), true)
				for k in 4:
					draw_rect(Rect2(r.position.x + r.size.x * (0.1 + 0.22 * k), hz + (base - hz) * (0.25 + 0.18 * (k % 2)), r.size.x * 0.12, 1.5), Color(UI.TEXT, 0.12), true)
				var isl := r.position.x + r.size.x * (0.2 if tier == 5 else 0.75)
				draw_colored_polygon(PackedVector2Array([Vector2(isl - r.size.x * 0.12, hz), Vector2(isl - r.size.x * 0.04, hz - r.size.y * 0.05), Vector2(isl + r.size.x * 0.06, hz - r.size.y * 0.04), Vector2(isl + r.size.x * 0.12, hz)]), far)
				if tier == 5:   # the cliff edge, close by
					draw_colored_polygon(PackedVector2Array([Vector2(r.position.x, base), Vector2(r.position.x, base - r.size.y * 0.2), Vector2(r.position.x + r.size.x * 0.3, base - r.size.y * 0.14), Vector2(r.position.x + r.size.x * 0.45, base)]), near)
				else:   # palms on the island
					for px in [0.12, 0.88]:
						var bx: float = r.position.x + r.size.x * px
						draw_line(Vector2(bx, base), Vector2(bx + r.size.x * 0.03, base - r.size.y * 0.35), near, 2.5, true)
						for f in 4:
							var a := -PI + PI * float(f) / 3.0
							draw_line(Vector2(bx + r.size.x * 0.03, base - r.size.y * 0.35), Vector2(bx + r.size.x * 0.03 + cos(a) * r.size.x * 0.09, base - r.size.y * 0.35 + absf(sin(a)) * r.size.y * 0.08 + r.size.y * 0.03), near, 2.0, true)
			6:
				# Fields and hills, a far town on the skyline.
				_skyline(r, base - r.size.y * 0.3, 0.06, far, lit, 0.4)
				_hill(r, 0.62, 0.22, far.lerp(UI.HAZE, 0.3))
				_hill(r, 0.78, 0.16, near)
				for t in [0.2, 0.36, 0.8]:
					var tx: float = r.position.x + r.size.x * t
					var ty := r.position.y + r.size.y * 0.8
					draw_circle(Vector2(tx, ty), r.size.x * 0.04, UI.SIDE, true, -1.0, true)
			7:
				# Above the clouds: the tops of other towers poke through.
				for t in [0.15, 0.7]:
					var tx2: float = r.position.x + r.size.x * t
					draw_rect(Rect2(tx2, base - r.size.y * 0.5, r.size.x * 0.06, r.size.y * 0.5), far, true)
					draw_line(Vector2(tx2 + r.size.x * 0.03, base - r.size.y * 0.5), Vector2(tx2 + r.size.x * 0.03, base - r.size.y * 0.62), far, 1.5)
				for k in 3:
					var cy := base - r.size.y * (0.08 + 0.07 * k)
					# Long flat banks of cloud, softer further off.
					var cc := UI.TEXT.lerp(UI.SKY, 0.8 + 0.05 * k)
					draw_rect(Rect2(r.position.x, cy, r.size.x, base - cy), cc, true)
					for c in 4:
						var ccx := r.position.x + r.size.x * (0.12 + 0.26 * c + 0.09 * k)
						for piece in Geometry2D.intersect_polygons(UI.rounded_rect_poly(Rect2(ccx - r.size.x * 0.12, cy - r.size.y * 0.035, r.size.x * 0.24, r.size.y * 0.07), r.size.y * 0.035, 4), UI.rect_poly(r)):
							Art.tri(self, piece, cc)
			4:
				# High over the harbour: the city far below, the sea beyond.
				var hz2 := r.position.y + r.size.y * 0.66
				draw_rect(Rect2(r.position.x, hz2, r.size.x, base - hz2), UI.FAR.lerp(UI.HAZE, 0.25), true)
				_skyline(r, base, 0.2, far, lit, 0.6)
			_:
				# The city: far towers, then the street across the road.
				_skyline(r, base - r.size.y * 0.12, 0.5 if tier != 2 else 0.25, far, lit, 0.5)
				if tier == 1:   # Port Ellis: harbour cranes
					for t in [0.1, 0.32]:
						var cx: float = r.position.x + r.size.x * t
						draw_rect(Rect2(cx, base - r.size.y * 0.62, 2.0, r.size.y * 0.5), far, true)
						draw_rect(Rect2(cx - r.size.x * 0.08, base - r.size.y * 0.62, r.size.x * 0.16, 2.0), far, true)
				if tier == 2:   # terraced houses across the street
					var hx := r.position.x
					var hw := r.size.x * 0.25
					while hx < r.end.x:
						var top := base - r.size.y * 0.42
						draw_colored_polygon(PackedVector2Array([Vector2(hx, base), Vector2(hx, top), Vector2(hx + hw * 0.5, top - r.size.y * 0.1), Vector2(minf(hx + hw, r.end.x), top), Vector2(minf(hx + hw, r.end.x), base)]), near)
						draw_rect(Rect2(hx + hw * 0.3, top + r.size.y * 0.08, hw * 0.4, r.size.y * 0.1), lit if n > 0.3 else Color(UI.HAZE, 0.6), true)
						hx += hw + 1.0
				# The street below.
				draw_rect(Rect2(r.position.x, base - r.size.y * 0.06, r.size.x, r.size.y * 0.06), UI.SIDE, true)
				draw_rect(Rect2(r.position.x, base - r.size.y * 0.06, r.size.x, 1.0), Color(UI.TEXT, 0.12), true)
		if n > 0.0:
			draw_rect(r, Color(UI.INK, 0.15 * n), true)
		if SkyTime.weather() == "rain":
			for k in 9:
				var lx := r.position.x + r.size.x * (0.08 + 0.1 * k)
				draw_line(Vector2(lx, r.position.y + 6.0 + (k % 3) * 9.0), Vector2(lx - 2.0, r.position.y + 16.0 + (k % 3) * 9.0), Color(UI.SUB, 0.4), 1.0)
		elif SkyTime.weather() == "fog":
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * 0.45, r.size.x, r.size.y * 0.55), Color(UI.SUB, 0.12), true)
		# A faint reflection across the glass.
		draw_colored_polygon(PackedVector2Array([r.position + Vector2(r.size.x * 0.1, 0), r.position + Vector2(r.size.x * 0.22, 0), r.position + Vector2(r.size.x * 0.02, r.size.y * 0.5), r.position + Vector2(0, r.size.y * 0.5), r.position + Vector2(0, r.size.y * 0.3)]), Color(UI.TEXT, 0.03))

	func _skyline(r: Rect2, base: float, tall: float, col: Color, lit: Color, lights: float) -> void:
		## A row of towers along `base`, up to `tall` of the window high, with
		## a few lit windows.
		var rng := RandomNumberGenerator.new()
		rng.seed = 90 + tier
		var x := r.position.x
		while x < r.end.x:
			var bw := r.size.x * rng.randf_range(0.07, 0.15)
			var bh := r.size.y * rng.randf_range(tall * 0.3, tall)
			var rr := Rect2(x, base - bh, minf(bw, r.end.x - x), bh)
			draw_rect(rr, col, true)
			var wy := rr.position.y + 4.0
			while wy < base - 4.0 and rr.size.x > 6.0:
				var wx := rr.position.x + 3.0
				while wx < rr.end.x - 3.0:
					if rng.randf() < lights * 0.35:
						draw_rect(Rect2(wx, wy, 2.0, 2.0), lit, true)
					wx += 5.0
				wy += 6.0
			x += bw + 1.0

	func _hill(r: Rect2, top: float, lift: float, col: Color) -> void:
		var pts := PackedVector2Array([Vector2(r.position.x, r.end.y)])
		for i in 13:
			var t := float(i) / 12.0
			pts.append(Vector2(r.position.x + r.size.x * t, r.position.y + r.size.y * (top - lift * 0.5 * (1.0 + sin(t * 5.0 + top * 9.0)) * 0.5)))
		pts.append(r.end)
		draw_colored_polygon(pts, col)

	func _curtains(win: Rect2, bottom: float) -> void:
		## Drapes either side on a rod (gold from the villa up), with folds.
		var u := _u()
		var cw := win.size.x * 0.16
		var top := win.position.y - 8.0 * u
		var col := _fabric()
		for side in [0, 1]:
			var x0 := win.position.x - cw * 0.55 if side == 0 else win.end.x - cw * 0.45
			var tie := top + (bottom - top) * 0.6
			var inner := x0 + cw if side == 0 else x0
			var outer := x0 if side == 0 else x0 + cw
			var pts := PackedVector2Array([Vector2(outer, top), Vector2(inner, top), Vector2(lerpf(inner, outer, 0.55), tie), Vector2(lerpf(inner, outer, 0.3), bottom - 6.0 * u), Vector2(outer, bottom - 6.0 * u)])
			draw_colored_polygon(pts, col)
			for f in 3:
				var fx := lerpf(outer, inner, 0.25 + 0.22 * f)
				draw_line(Vector2(fx, top + 2.0), Vector2(lerpf(fx, outer, 0.3), bottom - 8.0 * u), Color(UI.INK, 0.2), 1.0, true)
			draw_circle(Vector2(lerpf(inner, outer, 0.5), tie), 2.5 * u, Color(UI.GOLD, 0.7) if tier >= 5 else col.darkened(0.3), true, -1.0, true)   # the tie-back
		draw_rect(Rect2(win.position.x - cw * 0.7, top - 3.0 * u, win.size.x + cw * 1.4, 3.0 * u), UI.GOLD.darkened(0.2) if tier >= 5 else UI.TRACK.lerp(UI.SUB, 0.3), true)

	func _ceiling_light(p: Dictionary, win: Rect2) -> void:
		var u := _u()
		var h := size.y
		if tier >= 4:
			# A chandelier over the room: a gold ring of small lights.
			var cx := win.position.x + win.size.x * 0.5
			var cy := h * 0.03 + 14.0 * u
			draw_line(Vector2(cx, 0), Vector2(cx, cy), UI.GOLD.darkened(0.3), 1.5, true)
			draw_arc(Vector2(cx, cy + 4.0 * u), 16.0 * u, 0.15, PI - 0.15, 16, UI.GOLD.darkened(0.15), 2.0, true)
			for k in 5:
				var a := 0.25 + (PI - 0.5) * float(k) / 4.0
				draw_circle(Vector2(cx + cos(a) * 16.0 * u, cy + 4.0 * u + sin(a) * 16.0 * u - 3.0 * u), 2.5 * u, UI.GOLD.lerp(UI.TEXT, 0.4), true, -1.0, true)
			return
		# A pendant over the left furniture: a bare bulb in the rented room.
		var l: Rect2 = p["paint"]
		var x := l.position.x + l.size.x * 0.5
		var y := h * 0.05
		draw_line(Vector2(x, 0), Vector2(x, y), Color(UI.INK, 0.7), 1.2, true)
		if tier == 0:
			draw_circle(Vector2(x, y + 4.0 * u), 4.0 * u, UI.GOLD.lerp(UI.TEXT, 0.5), true, -1.0, true)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(x - 3.0 * u, y), Vector2(x + 3.0 * u, y), Vector2(x + 10.0 * u, y + 9.0 * u), Vector2(x - 10.0 * u, y + 9.0 * u)]), UI.TRACK.lerp(UI.SUB, 0.2))

	func _left(p: Dictionary, fy: float) -> void:
		## The console table, the fireplace or the bed and crate.
		var u := _u()
		var h := size.y
		var l: Rect2 = p["left"]
		var wood := _wood()
		var dk := _wood_dk()
		if tier == 0:
			# A low bed against the wall, and the crate beside it.
			var bx := size.x * 0.04
			var bed := Rect2(bx, fy - h * 0.07, l.position.x - bx - 4.0 * u, h * 0.07)
			draw_rect(Rect2(bx, fy - h * 0.16, 5.0 * u, h * 0.16), dk, true)   # headboard
			draw_rect(bed, UI.TEXT.lerp(UI.PANEL, 0.62), true)
			draw_rect(Rect2(bed.position.x + bed.size.x * 0.32, bed.position.y - 2.0, bed.size.x * 0.68, bed.size.y + 2.0), _fabric(), true)   # the blanket
			draw_rect(Rect2(bed.position.x + 6.0 * u, bed.position.y - 6.0 * u, bed.size.x * 0.22, 8.0 * u), UI.TEXT.lerp(UI.PANEL, 0.45), true)   # pillow
			draw_rect(l, wood, true)
			draw_rect(Rect2(l.position.x, l.position.y, l.size.x, 2.0), Color(UI.TEXT, 0.1), true)
			draw_line(l.position + Vector2(3, 3), l.end - Vector2(3, 3), Color(UI.INK, 0.3), 1.0, true)
			return
		if _fireplace():
			# A stone surround, the mantel shelf, the firebox with a warm fire.
			var stone := UI.SUB.lerp(UI.PANEL, 0.62)
			draw_rect(l, stone, true)
			draw_rect(Rect2(l.position.x - 6.0 * u, l.position.y - 6.0 * u, l.size.x + 12.0 * u, 7.0 * u), stone.lightened(0.08), true)
			draw_rect(Rect2(l.position.x - 6.0 * u, l.position.y - 6.0 * u, l.size.x + 12.0 * u, 1.5), Color(UI.TEXT, 0.15), true)
			var fb := Rect2(l.position.x + l.size.x * 0.2, l.position.y + l.size.y * 0.35, l.size.x * 0.6, l.size.y * 0.65)
			draw_rect(fb, UI.INK, true)
			var fc := Vector2(fb.position.x + fb.size.x * 0.5, fb.end.y)
			var fh := fb.size.y * 0.6
			# Three tongues of flame, warm amber with a pale heart (red is the sun's alone).
			var fx := fb.size.x
			for t in [[-0.2, 0.55, 0.14], [0.02, 0.95, 0.18], [0.2, 0.7, 0.13]]:
				var bx: float = fc.x + fx * float(t[0])
				var th: float = fh * float(t[1])
				var tw: float = fx * float(t[2])
				draw_colored_polygon(PackedVector2Array([Vector2(bx - tw, fc.y), Vector2(bx - tw * 0.8, fc.y - th * 0.4), Vector2(bx - tw * 0.1, fc.y - th), Vector2(bx + tw * 0.5, fc.y - th * 0.55), Vector2(bx + tw, fc.y)]), UI.WARN)
			draw_colored_polygon(PackedVector2Array([fc + Vector2(-fx * 0.14, 0), fc + Vector2(-fx * 0.05, -fh * 0.42), fc + Vector2(fx * 0.04, -fh * 0.55), fc + Vector2(fx * 0.12, -fh * 0.25), fc + Vector2(fx * 0.15, 0)]), UI.GOLD.lerp(UI.TEXT, 0.35))
			draw_rect(Rect2(fb.position.x + 3.0, fb.end.y - 3.0 * u, fb.size.x - 6.0, 3.0 * u), dk, true)   # the log grate
			draw_rect(Rect2(l.position.x - 4.0 * u, fy - 3.0 * u, l.size.x + 8.0 * u, 3.0 * u), stone.darkened(0.2), true)   # the hearth
			return
		# A console table with a shelf of books, and a table lamp on top.
		draw_rect(Rect2(l.position.x, l.position.y, l.size.x, 5.0 * u), wood, true)
		draw_rect(Rect2(l.position.x, l.position.y, l.size.x, 1.0), Color(UI.TEXT, 0.12), true)
		for lx in [l.position.x + 3.0 * u, l.end.x - 6.0 * u]:
			draw_rect(Rect2(lx, l.position.y + 5.0 * u, 3.0 * u, l.size.y - 5.0 * u), dk, true)
		var sy := l.position.y + l.size.y * 0.6
		draw_rect(Rect2(l.position.x + 3.0 * u, sy, l.size.x - 6.0 * u, 3.0 * u), dk, true)
		var bx2 := l.position.x + 8.0 * u
		var books := [UI.HAZE, UI.TRACK, UI.SUB.lerp(UI.PANEL, 0.4), UI.GOLD.darkened(0.45), UI.HAZE.lightened(0.1)]
		for i in 5:
			var bh := l.size.y * (0.24 + 0.05 * float(i % 3))
			draw_rect(Rect2(bx2, sy - bh, 5.0 * u, bh), books[i], true)
			bx2 += 6.0 * u
		# The lamp: a base and a warm shade.
		var lx2 := l.position.x + l.size.x * 0.24
		var top := l.position.y
		draw_rect(Rect2(lx2 - 1.0, top - 16.0 * u, 2.0, 16.0 * u), dk, true)
		draw_rect(Rect2(lx2 - 5.0 * u, top - 3.0 * u, 10.0 * u, 3.0 * u), dk, true)
		draw_colored_polygon(PackedVector2Array([Vector2(lx2 - 5.0 * u, top - 26.0 * u), Vector2(lx2 + 5.0 * u, top - 26.0 * u), Vector2(lx2 + 9.0 * u, top - 15.0 * u), Vector2(lx2 - 9.0 * u, top - 15.0 * u)]), UI.GOLD.lerp(UI.PANEL, 0.35))

	func _board(b: Rect2) -> void:
		## The sideboard under the window: doors with gold pulls on a top
		## that catches the light; planks on two crates in the rented room.
		var u := _u()
		var wood := _wood()
		var dk := _wood_dk()
		if tier == 0:
			for cx in [b.position.x + 4.0 * u, b.end.x - b.size.x * 0.28 - 4.0 * u]:
				draw_rect(Rect2(cx, b.position.y + 4.0 * u, b.size.x * 0.28, b.size.y - 4.0 * u), dk, true)
			draw_rect(Rect2(b.position.x, b.position.y, b.size.x, 4.0 * u), wood, true)
			return
		draw_rect(Rect2(b.position.x, b.position.y, b.size.x, b.size.y - 5.0 * u), dk, true)
		var doors := 3 if b.size.x > 120.0 else 2
		var dw := (b.size.x - 8.0 * u) / float(doors)
		for d in doors:
			var r := Rect2(b.position.x + 4.0 * u + dw * float(d) + 1.5, b.position.y + 9.0 * u, dw - 3.0, b.size.y - 18.0 * u)
			draw_rect(r, wood.darkened(0.15), true)
			draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1.0), Color(UI.TEXT, 0.06), true)
			draw_rect(Rect2(r.position.x + r.size.x * 0.5 - 3.0 * u, r.position.y + 5.0 * u, 6.0 * u, 2.0 * u), UI.GOLD.darkened(0.1), true)
		draw_rect(Rect2(b.position.x - 3.0 * u, b.position.y, b.size.x + 6.0 * u, 5.0 * u), wood, true)
		draw_rect(Rect2(b.position.x - 3.0 * u, b.position.y, b.size.x + 6.0 * u, 1.0), Color(UI.TEXT, 0.14), true)
		for lx in [b.position.x + 6.0 * u, b.end.x - 9.0 * u]:
			draw_rect(Rect2(lx, b.end.y - 5.0 * u, 3.0 * u, 5.0 * u), dk.darkened(0.3), true)

	func _rug(s: Rect2, fy: float) -> void:
		var h := size.y
		var y0 := fy + (h - fy) * 0.2
		var y1 := h - (h - fy) * 0.06
		var x0 := s.position.x + s.size.x * 0.02
		var x1 := s.end.x - s.size.x * 0.02
		var sp := s.size.x * 0.08
		var pts := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1 + sp, y1), Vector2(x0 - sp, y1)])
		draw_colored_polygon(pts, UI.HAZE.lerp(UI.PANEL, 0.35))
		var edge := pts.duplicate()
		edge.append(pts[0])
		draw_polyline(edge, Color(UI.GOLD, 0.45) if tier >= 5 else Color(UI.TEXT, 0.08), 1.5, true)

	func _sofa(s: Rect2) -> void:
		## A low sofa seen from the front: a frame, two back cushions, two seat
		## cushions and rolled arms, each with light along its top edge.
		var u := _u()
		var col := _fabric().lerp(UI.SUB, 0.12)
		var frame := col.darkened(0.3)
		var arm := 11.0 * u
		var lit := Color(UI.TEXT, 0.12)
		var seam := Color(UI.INK, 0.35)
		# The frame behind the cushions.
		draw_rect(Rect2(s.position.x + arm * 0.5, s.position.y + s.size.y * 0.08, s.size.x - arm, s.size.y * 0.8), frame, true)
		var inner := s.size.x - arm * 2.0
		for q in 2:
			var x := s.position.x + arm + inner * 0.5 * float(q)
			var back := Rect2(x + 1.5, s.position.y, inner * 0.5 - 3.0, s.size.y * 0.5)
			draw_rect(back, col.darkened(0.08), true)
			draw_rect(Rect2(back.position.x, back.position.y, back.size.x, 1.5), lit, true)
			var seat := Rect2(x + 1.0, s.position.y + s.size.y * 0.48, inner * 0.5 - 2.0, s.size.y * 0.3)
			draw_rect(seat, col, true)
			draw_rect(Rect2(seat.position.x, seat.position.y, seat.size.x, 1.5), lit, true)
			draw_rect(Rect2(seat.position.x, seat.end.y - 1.0, seat.size.x, 1.0), seam, true)
		for ax in [s.position.x, s.end.x - arm]:
			var a := Rect2(ax, s.position.y + s.size.y * 0.28, arm, s.size.y * 0.6)
			draw_rect(a, col.darkened(0.12), true)
			draw_circle(Vector2(a.position.x + arm * 0.5, a.position.y), arm * 0.5, col.darkened(0.04), true, -1.0, true)
			draw_rect(Rect2(a.position.x + 1.0, a.position.y - arm * 0.5, arm - 2.0, 1.0), lit, true)
		for lx in [s.position.x + 4.0 * u, s.end.x - 7.0 * u]:
			draw_rect(Rect2(lx, s.end.y - s.size.y * 0.12, 3.0 * u, s.size.y * 0.12), _wood_dk(), true)
		if tier >= 3:
			# A cushion in gold, the one warm accent.
			var c := Rect2(s.position.x + arm + 4.0 * u, s.position.y + s.size.y * 0.26, 14.0 * u, 12.0 * u)
			draw_rect(c, UI.GOLD.lerp(UI.PANEL, 0.4), true)
			draw_rect(Rect2(c.position.x, c.position.y, c.size.x, 1.0), Color(UI.TEXT, 0.15), true)


	func _plant(x: float, fy: float) -> void:
		var u := _u()
		draw_rect(Rect2(x - 7.0 * u, fy - 14.0 * u, 14.0 * u, 14.0 * u), UI.TRACK.lerp(UI.SUB, 0.3), true)
		draw_rect(Rect2(x - 7.0 * u, fy - 14.0 * u, 14.0 * u, 1.0), Color(UI.TEXT, 0.12), true)
		var leaf := UI.UP.lerp(UI.INK, 0.6)
		for k in 7:
			var a := -PI * 0.5 + (float(k) - 3.0) * 0.38
			var l := (34.0 - absf(float(k) - 3.0) * 5.0) * u
			var tip := Vector2(x, fy - 14.0 * u) + Vector2(cos(a), sin(a)) * l
			var mid := (Vector2(x, fy - 14.0 * u) + tip) * 0.5
			var nrm := Vector2(-sin(a), cos(a)) * 4.0 * u
			draw_colored_polygon(PackedVector2Array([Vector2(x, fy - 14.0 * u), mid + nrm, tip, mid - nrm]), leaf if k % 2 == 0 else leaf.lightened(0.12))

	func _floor_lamp(x: float, fy: float) -> void:
		var u := _u()
		var dk := _wood_dk()
		draw_rect(Rect2(x - 1.0, fy - 70.0 * u, 2.0, 70.0 * u), dk, true)
		draw_rect(Rect2(x - 7.0 * u, fy - 3.0 * u, 14.0 * u, 3.0 * u), dk, true)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 7.0 * u, fy - 86.0 * u), Vector2(x + 7.0 * u, fy - 86.0 * u), Vector2(x + 12.0 * u, fy - 68.0 * u), Vector2(x - 12.0 * u, fy - 68.0 * u)]), UI.GOLD.lerp(UI.PANEL, 0.35))

	# ---- the front: garage glass, night, lamps, corners ----------------------

	func _draw_front(ci: CanvasItem) -> void:
		var w := size.x
		var h := size.y
		if w < 50.0 or tier < 0:
			return
		var p := _plan()
		var fy := _floor_y()
		var u := _u()
		if _car_out:
			_frame(ci, p["window"])   # the car is outside, behind the glazing bars
		if _garage():
			# The glass wall between the room and the garage.
			var g: Rect2 = p["garage"]
			ci.draw_rect(Rect2(g.position.x, 0, g.size.x, h), Color(UI.HAZE, 0.14), true)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(g.position.x + g.size.x * 0.15, 0), Vector2(g.position.x + g.size.x * 0.35, 0), Vector2(g.position.x, h * 0.5), Vector2(g.position.x, h * 0.25)]), Color(UI.TEXT, 0.04))
			var fr := UI.TRACK.lerp(UI.SUB, 0.2)
			ci.draw_rect(Rect2(g.position.x - 3.0 * u, 0, 5.0 * u, h), fr, true)
			ci.draw_rect(Rect2(g.position.x - 3.0 * u, 0, 1.0, h), Color(UI.TEXT, 0.1), true)
			ci.draw_rect(Rect2(g.position.x, fy - 1.0, g.size.x, 2.0), Color(UI.INK, 0.4), true)   # the threshold
		var n := SkyTime.night()
		if n > 0.05:
			ci.draw_rect(Rect2(Vector2.ZERO, size), Color(UI.INK, 0.3 * n), true)
			# Lamps glow warm, and the fire.
			var glows: Array = []
			if tier >= 4:
				var win: Rect2 = p["window"]
				glows.append([Vector2(win.position.x + win.size.x * 0.5, h * 0.03 + 20.0 * u), 70.0 * u])
			elif tier >= 1:
				var pr: Rect2 = p["paint"]
				glows.append([Vector2(pr.position.x + pr.size.x * 0.5, h * 0.05 + 8.0 * u), 50.0 * u])
			else:
				var pr2: Rect2 = p["paint"]
				glows.append([Vector2(pr2.position.x + pr2.size.x * 0.5, h * 0.05 + 4.0 * u), 60.0 * u])
			var l: Rect2 = p["left"]
			if _fireplace():
				glows.append([Vector2(l.position.x + l.size.x * 0.5, fy - l.size.y * 0.25), 60.0 * u])
			elif tier >= 1:
				glows.append([Vector2(l.position.x + l.size.x * 0.24, l.position.y - 20.0 * u), 46.0 * u])
			if p["lamp_x"] > 0.0:
				glows.append([Vector2(p["lamp_x"], fy - 76.0 * u), 60.0 * u])
			for gl in glows:
				for k in 5:
					ci.draw_circle(gl[0], float(gl[1]) * (1.0 - 0.18 * k), Color(UI.GOLD, 0.03 * n), true, -1.0, true)
			if _garage():
				var g2: Rect2 = p["garage"]
				ci.draw_rect(Rect2(g2.position.x + g2.size.x * 0.2, h * 0.06, g2.size.x * 0.6, 3.0 * u), Color(UI.TEXT, 0.4 * n), true)
		# Round the corners like every other card.
		for piece in Geometry2D.clip_polygons(UI.rect_poly(Rect2(Vector2.ZERO, size)), UI.rounded_rect_poly(Rect2(Vector2.ZERO, size), 16.0)):
			if not Geometry2D.is_polygon_clockwise(piece):
				Art.tri(ci, piece, corner)


# ---- desktop (Kit.desktop) ----------------------------------------------------
# Three figures (where, which home, its bonus), then the room with what's on
# show beside it (one line per set: picture, name, how many), or under it
# when the inspector is too narrow for both.

const SIDE_AT := 480.0     # own width from which the list stands beside the room
var _desk := false
var _d_where: DeskPanel.Stat
var _d_home: DeskPanel.Stat
var _d_bonus: DeskPanel.Stat
var _d_split: HBoxContainer
var _d_list: DeskPanel
var _d_rows: VBoxContainer
var _d_empty: Label


func _d_build() -> void:
	_desk = true
	var sp := DeskPanel.new()
	body.add_child(sp)
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 16)
	sp.body.add_child(g)
	_d_where = DeskPanel.Stat.new("Where")
	_d_home = DeskPanel.Stat.new("Home", "Move up in Items")
	_d_bonus = DeskPanel.Stat.new("Income bonus", "Each home up adds to all income")
	for st in [_d_where, _d_home, _d_bonus]:
		if g.get_child_count() > 0:
			g.add_child(DeskUI.hairline(true))
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(st)
	_d_split = HBoxContainer.new()
	_d_split.add_theme_constant_override("separation", 12)
	body.add_child(_d_split)
	_room = Room.new()
	_room.corner = UI.DESK_INSPECTOR   # it stands in the inspector
	_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room.size_flags_stretch_ratio = 1.5
	_d_split.add_child(_room)
	_d_list = DeskPanel.new("On show", true)
	_d_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_d_split.add_child(_d_list)
	_d_rows = VBoxContainer.new()
	_d_rows.add_theme_constant_override("separation", 0)
	_d_list.body.add_child(_d_rows)
	_d_empty = UI.label("Nothing on show yet", Kit.fs_secondary(), UI.SUB_DESK)
	_d_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var em := MarginContainer.new()
	em.add_theme_constant_override("margin_left", DeskPanel.PAD)
	em.add_theme_constant_override("margin_right", DeskPanel.PAD)
	em.add_child(_d_empty)
	_d_list.body.add_child(em)
	_d_split.resized.connect(_d_fit, CONNECT_DEFERRED)   # never move children mid-sort


func _d_fit() -> void:
	## Side by side when wide enough, else the list under the room.
	var side := body.size.x >= SIDE_AT
	if side and _d_list.get_parent() != _d_split:
		body.remove_child(_d_list)
		_d_split.add_child(_d_list)
	elif not side and _d_list.get_parent() == _d_split:
		_d_split.remove_child(_d_list)
		body.add_child(_d_list)
	_d_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_list.size_flags_stretch_ratio = 1.0
	_d_room_h()


func _d_room_h() -> void:
	## Beside the list the room takes the height the window gives it; above
	## the list it stays low enough for the list to show too.
	var side := _d_list.get_parent() == _d_split
	var want := clampf(get_viewport_rect().size.y - 300.0, 300.0, 460.0) if side else 320.0
	if absf(_room.custom_minimum_size.y - want) > 0.5:
		_room.custom_minimum_size.y = want


func _d_refresh() -> void:
	var h: Array = Data.HOMES[Game.home]
	_d_where.set_value(String(h[1]))
	_d_home.set_value("%d/%d" % [Game.home + 1, Data.HOMES.size()])
	var pct := int(round(Data.HOME_BONUS * 100.0 * float(Game.home)))
	_d_bonus.set_value(("+%d%%" % pct) if pct > 0 else "None", UI.TEXT if pct > 0 else UI.SUB_DESK)
	_d_room_h()
	var parts: Array = []
	for col in Game.collections():
		var n := Game.collection_count(String(col["id"]))
		if n > 0:
			parts.append([String(col["id"]), String(col["name"]), n])
	_d_empty.get_parent().visible = parts.is_empty()
	var key := str(parts)
	if key != _shown_key:
		_shown_key = key
		for ch in _d_rows.get_children():
			ch.queue_free()
		for i in parts.size():
			var pt: Array = parts[i]
			if i > 0:
				_d_rows.add_child(DeskUI.hairline())
			var m := MarginContainer.new()
			m.add_theme_constant_override("margin_left", DeskPanel.PAD)
			m.add_theme_constant_override("margin_right", DeskPanel.PAD)
			m.mouse_filter = Control.MOUSE_FILTER_PASS
			var c := Game.collection(String(pt[0]))
			var best := HomePage.best_item(String(pt[0]))
			m.tooltip_text = "Best: %s" % String(c["items"][best][0]) if best >= 0 else ""
			_d_rows.add_child(m)
			var cell := HBoxContainer.new()
			cell.custom_minimum_size.y = Kit.row_h()
			cell.add_theme_constant_override("separation", 10)
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			m.add_child(cell)
			var art := ItemArt.new(pt[0], maxi(0, best), 24.0)
			art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(art)
			var nm := UI.label(pt[1], Kit.fs_body())
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			nm.clip_text = true
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cell.add_child(nm)
			var cnt := UI.label("%d of %d" % [pt[2], c["items"].size()], Kit.fs_secondary(), UI.SUB_DESK)
			cnt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(cnt)
	_room.set_home(Game.home)
