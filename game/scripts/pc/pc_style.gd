class_name PcStyle
extends RefCounted
## Make the PC yours (1.8 part 6): the wallpaper, the taskbar's accent, where
## the desktop icons sit and how big each window is. Cosmetic only: nothing
## here pays or speeds anything up.
##
## Everything lives in Game.ui (no save version): it rides in saves and
## backup codes, and a rebirth keeps it (ui is in REBIRTH_KEEP), so bought
## wallpapers are kept as cosmetics. A reset starts afresh. Only what differs
## from the default is stored, as plain JSON (strings, numbers, arrays):
##   pc_wall      the chosen wallpaper id ("" or missing = City at dusk)
##   pc_walls     bought wallpaper ids (free ones are never stored)
##   pc_accent    the taskbar accent id (missing = Teal)
##   pc_icons_m   phone: app id -> [column, row] on the icon grid
##   pc_icons_d   computer: the same (its grid is a different size)
##   pc_win       computer: app id -> [width, height] of its window
##   pc_max       computer: app ids whose window was left maximised

const DEFAULT_WALL := "dusk"
const DEFAULT_ACCENT := "teal"


# ---- wallpapers ---------------------------------------------------------------

static func walls() -> Array:
	return Data.PC_WALLPAPERS


static func wall_name(id: String) -> String:
	return String(Data.pc_wallpaper(id).get("name", id.capitalize()))


static func is_free(id: String) -> bool:
	var w := Data.pc_wallpaper(id)
	return not w.is_empty() and float(w["price"]) <= 0.0


static func price(id: String) -> float:
	## What it costs now (0 when free). The label shows this and the buy pays it.
	var w := Data.pc_wallpaper(id)
	if w.is_empty() or is_free(id):
		return 0.0
	return float(w["price"])   # 1.12.x: one set price


static func _owned_list() -> Array:
	var v = Game.ui.get("pc_walls", [])
	return v if typeof(v) == TYPE_ARRAY else []


static func owned(id: String) -> bool:
	if Data.pc_wallpaper(id).is_empty():
		return false
	return is_free(id) or _owned_list().has(id)


static func current() -> String:
	## The wallpaper on the desktop: the chosen one while it is known and
	## owned, else City at dusk.
	var id := String(Game.ui.get("pc_wall", DEFAULT_WALL)) if typeof(Game.ui.get("pc_wall", "")) == TYPE_STRING else DEFAULT_WALL
	return id if owned(id) else DEFAULT_WALL


static func use(id: String) -> bool:
	## Puts an owned wallpaper on the desktop.
	if not owned(id):
		return false
	if id == DEFAULT_WALL:
		Game.ui.erase("pc_wall")
	else:
		Game.ui["pc_wall"] = id
	Game.flush_changes()
	Game.save_game()   # r12: as set_accent
	return true


static func buy_block(id: String) -> String:
	## Why it can't be bought now ("" = it can).
	if Data.pc_wallpaper(id).is_empty():
		return "Unknown"
	if owned(id):
		return "Owned"
	var p := price(id)
	if Game.cash < p:
		return "Need %s more" % Game.money_short(p - Game.cash)
	return ""


static func buy(id: String, p: float) -> bool:
	## Buys a wallpaper at `p` (the price shown) and puts it up. The caller
	## guards the tap with BusinessPage.once(). Refused unless `p` is today's
	## price (a stale label never charges a different number).
	if buy_block(id) != "" or not is_equal_approx(p, price(id)) or p <= 0.0:
		return false
	Game.cash -= p
	var got := _owned_list().duplicate()
	got.append(id)
	Game.ui["pc_walls"] = got
	Game.ui["pc_wall"] = id
	GameLog.info("pc", "Wallpaper %s bought (%s)" % [id, Game.money(p)])
	Game.flush_changes()
	Game.save_game()
	return true


# ---- the taskbar's accent -----------------------------------------------------

static func accent() -> String:
	var v = Game.ui.get("pc_accent", DEFAULT_ACCENT)
	if typeof(v) != TYPE_STRING:
		return DEFAULT_ACCENT
	for a in Data.PC_ACCENTS:
		if String(a["id"]) == String(v):
			return String(v)
	return DEFAULT_ACCENT


static func set_accent(id: String) -> void:
	var known := false
	for a in Data.PC_ACCENTS:
		known = known or String(a["id"]) == id
	if not known:
		return
	if id == DEFAULT_ACCENT:
		Game.ui.erase("pc_accent")
	else:
		Game.ui["pc_accent"] = id
	Game.flush_changes()
	Game.save_game()   # r12: lost if the app was closed hard, as nothing marked it


# ---- desktop icons --------------------------------------------------------------

static func icons_key() -> String:
	return "pc_icons_d" if Kit.desktop else "pc_icons_m"


static func icon_cells() -> Dictionary:
	## app id -> Vector2i(column, row), as saved (unchecked against the grid).
	var out := {}
	var v = Game.ui.get(icons_key(), {})
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in v:
		var c = v[k]
		if typeof(c) == TYPE_ARRAY and (c as Array).size() == 2 and typeof(c[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(c[1]) in [TYPE_INT, TYPE_FLOAT]:
			out[String(k)] = Vector2i(maxi(0, int(c[0])), maxi(0, int(c[1])))
	return out


static func set_icon_cells(cells: Dictionary) -> void:
	var d := {}
	for k in cells:
		var c: Vector2i = cells[k]
		d[String(k)] = [c.x, c.y]
	Game.ui[icons_key()] = d
	Game._save_soon = true   # r14: a layout was lost if the app was closed hard


static func tidy_icons() -> void:
	## Back in their first order (built-in apps first, then the rest).
	Game.ui.erase(icons_key())
	Game._save_soon = true
	Game.flush_changes()


static func icons_moved() -> bool:
	return not icon_cells().is_empty()


# ---- window sizes (a computer) ----------------------------------------------------

static func win_size(id: String) -> Vector2:
	## The size the player last gave this app's window (ZERO = never resized).
	var v = Game.ui.get("pc_win", {})
	if id == "" or typeof(v) != TYPE_DICTIONARY or not (v as Dictionary).has(id):
		return Vector2.ZERO
	var s = v[id]
	if typeof(s) != TYPE_ARRAY or (s as Array).size() != 2 or not (typeof(s[0]) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(s[1]) in [TYPE_INT, TYPE_FLOAT]):
		return Vector2.ZERO
	return Vector2(clampf(float(s[0]), 100.0, 8000.0), clampf(float(s[1]), 100.0, 8000.0))


static func set_win_size(id: String, s: Vector2) -> void:
	if id == "":
		return
	var v = Game.ui.get("pc_win", {})
	var d: Dictionary = (v as Dictionary).duplicate() if typeof(v) == TYPE_DICTIONARY else {}
	d[id] = [roundi(s.x), roundi(s.y)]
	Game.ui["pc_win"] = d
	Game._save_soon = true


static func win_max(id: String) -> bool:
	var v = Game.ui.get("pc_max", [])
	return id != "" and typeof(v) == TYPE_ARRAY and (v as Array).has(id)


static func set_win_max(id: String, on: bool) -> void:
	if id == "":
		return
	var v = Game.ui.get("pc_max", [])
	var a: Array = (v as Array).duplicate() if typeof(v) == TYPE_ARRAY else []
	a.erase(id)
	if on:
		a.append(id)
	if a.is_empty():
		Game.ui.erase("pc_max")
	else:
		Game.ui["pc_max"] = a
	Game._save_soon = true


# ---- drawing the wallpapers --------------------------------------------------------

static func paint(ci: CanvasItem, r: Rect2, id: String, thumb := false) -> void:
	## One wallpaper filling `r` (made-up scenes in Sol's tokens, one red sun
	## each). A thumbnail gets the quieter sun (a list is not eight red suns).
	if r.size.x < 4.0 or r.size.y < 4.0:
		return
	var red := Art.MUTED_RED if thumb else UI.RED
	var w := r.size.x
	var h := r.size.y
	var o := r.position
	var clip := UI.rect_poly(r)
	Art.begin(ci)
	ci.draw_rect(r, PcLook.DESK, true)
	match id:
		"plain":
			# Quiet teal: a calm field, a low horizon and a small sun.
			Art.quad(ci, Rect2(o + Vector2(0, h * 0.72), Vector2(w, h * 0.28)), UI.FAR)
			Art.quad(ci, Rect2(o + Vector2(0, h * 0.72), Vector2(w, 1.0)), Color(UI.HAZE, 0.9))
			var sr := clampf(minf(w, h) * 0.09, 6.0, 70.0)
			var sc := o + Vector2(w * 0.74, h * 0.72 - sr * 1.6)
			_glow(ci, sc, sr, red)
		"hills":
			var sr := clampf(minf(w, h) * 0.15, 8.0, 130.0)
			Art.backdrop(ci, r, clip, o + Vector2(w * 0.72, h * 0.4), sr, red, 31, {"sky": "hills", "ground": "field", "pylon": false}, red)
			Art.quad(ci, Rect2(o + Vector2(0, h - 2.0), Vector2(w, 2.0)), UI.FAR)
		"harbour":
			var sr := clampf(minf(w, h) * 0.16, 8.0, 140.0)
			Art.backdrop(ci, r, clip, o + Vector2(w * 0.55, h * 0.5), sr, red, 47, {"sky": "cranes", "ground": "water", "pylon": false}, red)
		"towers":
			var sr := clampf(minf(w, h) * 0.13, 8.0, 120.0)
			Art.backdrop(ci, r, clip, o + Vector2(w * 0.78, h * 0.3), sr, red, 59, {"sky": "dense", "ground": "street", "pylon": w > 520.0, "pylon_x": 0.08}, red)
			Art.quad(ci, Rect2(o + Vector2(0, h - maxf(2.0, h * 0.02)), Vector2(w, maxf(2.0, h * 0.02))), UI.INK)
		"night":
			_night(ci, r, red)
		"grid":
			_grid(ci, r, red)
		"eclipse":
			_eclipse(ci, r, red)
		_:
			# City at dusk (the first wallpaper, as 1.7 had it).
			var sr := clampf(minf(w, h) * 0.17, 8.0 if thumb else 28.0, 150.0)
			var sc := o + Vector2(w * (0.70 if w > h else 0.66), h * 0.50)
			Art.backdrop(ci, r, clip, sc, sr, red, 23, {"sky": "city", "ground": "water", "pylon": w > 520.0, "pylon_x": 0.9}, red)
	Art.finish(ci)


static func _glow(ci: CanvasItem, c: Vector2, r: float, red: Color) -> void:
	for i in 6:
		var k := float(6 - i) / 6.0
		Art.disc(ci, c, r * (1.0 + 0.35 * k), Color(red, 0.035))
	Art.disc(ci, c, r, red)


static func _stars(ci: CanvasItem, r: Rect2, n: int, top_share: float, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in n:
		var p := r.position + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y * top_share)
		var s := 1.0 if rng.randf() < 0.8 else 2.0
		Art.quad(ci, Rect2(p.round(), Vector2(s, s)), Color(UI.TEXT, rng.randf_range(0.25, 0.7)))


static func _night(ci: CanvasItem, r: Rect2, red: Color) -> void:
	## Starry night: a deep sky, stars, far hills and the sun just setting.
	var o := r.position
	var w := r.size.x
	var h := r.size.y
	ci.draw_rect(r, UI.BG, true)
	for i in 16:
		Art.quad(ci, Rect2(o + Vector2(0, h * (0.3 + i * 0.03)), Vector2(w, h * (0.7 - i * 0.03))), Color(UI.SKY, 0.09))
	_stars(ci, r, int(clampf(w * h / 2500.0, 20.0, 260.0)), 0.65, 71)
	var horizon := h * 0.78
	var sr := clampf(minf(w, h) * 0.12, 6.0, 110.0)
	var sc := o + Vector2(w * 0.7, horizon + sr * 0.35)
	_glow(ci, sc, sr, red)
	# Hills in front hide the sun's foot.
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	var pts := PackedVector2Array([o + Vector2(0, h)])
	var n := 9
	for i in n + 1:
		pts.append(o + Vector2(w * i / float(n), horizon + h * rng.randf_range(-0.04, 0.03)))
	pts.append(o + Vector2(w, h))
	Art.tri(ci, pts, UI.FAR)
	Art.quad(ci, Rect2(o + Vector2(0, h * 0.9), Vector2(w, h * 0.1)), UI.INK)


static func _grid(ci: CanvasItem, r: Rect2, red: Color) -> void:
	## Sun grid: a striped sun on the horizon over a floor of lines running
	## away to it.
	var o := r.position
	var w := r.size.x
	var h := r.size.y
	var hz := h * 0.6
	_stars(ci, r, int(clampf(w * h / 5000.0, 10.0, 120.0)), 0.45, 83)
	var sr := clampf(minf(w, h) * 0.22, 10.0, 200.0)
	var vx := w * (0.6 if w < h else 0.55)   # right of the icons
	var sc := o + Vector2(vx, hz - sr * 0.15)
	_glow(ci, sc, sr, red)
	# Bands cut across the sun's lower half, thicker nearer the horizon.
	var y := sc.y + sr * 0.1
	var k := 0
	while y < hz:
		var t := maxf(1.0, sr * (0.03 + k * 0.025))
		Art.quad(ci, Rect2(sc.x - sr - 2.0, y, sr * 2.0 + 4.0, t), PcLook.DESK)
		y += t + maxf(2.0, sr * 0.1)
		k += 1
	Art.quad(ci, Rect2(o + Vector2(0, hz), Vector2(w, h - hz)), UI.INK)
	Art.flush(ci)   # lines draw at once: what is queued goes first
	var line := Color(UI.HAZE, 1.0)
	var lw := maxf(1.0, h / 400.0)
	ci.draw_line(o + Vector2(0, hz), o + Vector2(w, hz), Color(red, 0.6), lw)
	var vp := o + Vector2(vx, hz)
	for i in range(-14, 15):
		var bx := vx + float(i) * w * 0.12
		ci.draw_line(vp, o + Vector2(bx, h), line, lw)
	var d := 0.06
	while d < 1.0:
		var yy := hz + (h - hz) * d
		ci.draw_line(o + Vector2(0, yy), o + Vector2(w, yy), line, lw)
		d = d * 1.6 + 0.02


static func _eclipse(ci: CanvasItem, r: Rect2, red: Color) -> void:
	## Eclipse: a dark disc rimmed by the sun's red ring, quiet rings round it.
	var o := r.position
	var w := r.size.x
	var h := r.size.y
	ci.draw_rect(r, UI.BG, true)
	_stars(ci, r, int(clampf(w * h / 4000.0, 12.0, 160.0)), 1.0, 97)
	var sr := clampf(minf(w, h) * 0.2, 10.0, 190.0)
	var c := o + Vector2(w * 0.62, h * 0.44)
	Art.flush(ci)
	for i in 4:
		ci.draw_arc(c, sr * (1.6 + i * 0.45), 0.0, TAU, 96, Color(UI.HAZE, 0.5 - i * 0.1), maxf(1.0, sr / 90.0), true)
	_glow(ci, c, sr * 1.04, red)
	Art.disc(ci, c + Vector2(sr * 0.04, -sr * 0.02), sr * 0.97, UI.INK)
	Art.quad(ci, Rect2(o + Vector2(0, h * 0.92), Vector2(w, h * 0.08)), UI.FAR)


## A Control that shows one wallpaper (the desktop, a thumbnail).
class Wall:
	extends Control
	var id := ""
	var thumb := false

	func _init(wall_id := "", small := false) -> void:
		id = wall_id
		thumb = small
		name = "Wallpaper"
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func set_id(wall_id: String) -> void:
		if wall_id != id:
			id = wall_id
			queue_redraw()

	func _draw() -> void:
		PcStyle.paint(self, Rect2(Vector2.ZERO, size), id if id != "" else PcStyle.current(), thumb)
