class_name TowerCard
extends Control
## The tap card: headquarters tower against the flat red sun. Scales to any size.
## Tap anywhere on the card (outside its buttons) to earn.

const FLOAT_FS := 22   # a "+£" number rising off the tower (off the scale, named: R19)
const COLS := 4
const RADIUS := 24.0

signal tapped(value: float, crit: bool)   # a paid tap (click or key), for the desktop log


static func radius() -> float:
	## Corners of the card: 24 on phones, the panel corners on a computer.
	return float(Kit.radius()) + 2.0 if Kit.desktop else RADIUS

var _order: Array = []
var _rows := 0
var _flash_index := -1
var _flash_time := 0.0
var _float_count := 0
var _flicker_index := -1
var _flicker_time := 0.0
var _flicker_wait := 3.0
var _wave := -1.0
var _beacon_on := true
var tier := 0          # wealth tier 0-5, from net worth (see _tier_now)
var _tier_t := 0.0
const TIERS := [1.0e6, 1.0e8, 1.0e10, 1.0e12, 1.0e14]
# R2 hunt: small eras between the first pound and the first tier, so the
# scene changes early too (more lit floors next door, a low block at the far
# left, stars at night). Static shapes in the tower's one draw: no frame cost.
const ERAS := [1.0e4, 1.0e5, 1.0e7]
var era := 0           # 0-3, from net worth (see _era_now)


var _sky: Control
var _fx_back: SceneFx
var _fx_front: SceneFx
var _swap_t := 2.0
var _sky_boost := false
var _sky_t := 0.0
var _sky_key := ""
var _flash_layer: Control
var _fx_top: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_sky = TowerSky.new()
	_sky.show_behind_parent = true
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_sky)
	if Kit.desktop:
		# 1.4: a computer's card comes alive (Settings > Effects, Normal or
		# High): light, clouds and birds behind the tower; traffic, dust and
		# sparks in front. Phones never get these layers.
		_fx_back = SceneFx.new(self, SceneFx.BACK, radius())
		_fx_back.traffic = false
		add_child(_fx_back)
	_flash_layer = TapFlash.new(self)
	add_child(_flash_layer)   # the tapped window lights here, so a tap never redraws the whole tower
	add_child(SkyTime.Layer.new())   # rain or fog on top, when the weather turns
	var street := StreetLife.new()
	street.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(street)   # a car now and then; its own layer, so the tower isn't redrawn
	if Kit.desktop:
		_fx_front = SceneFx.new(self, SceneFx.FRONT, radius())
		add_child(_fx_front)
	# Rising numbers, the combo counter and their confetti live on their own
	# layer: a child coming or going redraws its parent, and the tower is
	# the costliest thing on the card to draw.
	_fx_top = Control.new()
	_fx_top.name = "TapLayer"
	_fx_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fx_top)
	tier = _tier_now()
	era = _era_now()
	Game.changed.connect(_on_game_changed)
	Game.auto_tapped.connect(_on_auto_tapped)
	resized.connect(_reshape)


var _lit_key := ""


func _on_game_changed() -> void:
	## Income ticks change the game ten times a second; the tower only needs
	## a redraw when the number of lit windows or the tier actually changes.
	var k := "%d|%d|%d" % [lit_count(), tier, era]
	if k != _lit_key:
		_lit_key = k
		queue_redraw()


func fx_sun() -> Array:
	## For SceneFx: the sun as TowerSky draws it, the night and the street line.
	var w := size.x
	var h := size.y
	var clear := 1.0 if SkyTime.weather() == "clear" else 0.35
	return [SkyTime.sun_center(w, h, Vector2(w * 0.78, h * 0.24)), minf(w * 0.42, h * 0.34), SkyTime.sun_colour(), SkyTime.night(), h - 10.0, 1.0, clear]


func _rich() -> bool:
	## Computer, effects Normal or High.
	return _fx_front != null and _fx_front._level >= 1


func _reshape() -> void:
	var g := _geo()
	_rows = maxi(1, int((size.y - g["top"] - 24.0) / g["pitch_y"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	_order = range(COLS * _rows)
	for i in range(_order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = _order[i]
		_order[i] = _order[j]
		_order[j] = t
	queue_redraw()


func _geo() -> Dictionary:
	var w := size.x
	var h := size.y
	# 170 wide at most on a phone; a tall card (tablets) lets it grow a little,
	# so the tower never looks lost in a big sky.
	var tw := clampf(w * 0.34, 96.0, clampf(h * 0.26, 170.0, 220.0))
	if Kit.desktop:
		# A computer's card is much bigger: the tower grows with it, so it
		# never stands small in a wide sky.
		tw = clampf(minf(w * 0.3, h * 0.26), minf(170.0, w * 0.45), 360.0)   # a card squeezed by the side panel keeps its tower inside
	var tx := w * 0.6 - tw / 2.0
	var top := h * (0.27 - 0.025 * float(tier))   # the tower gets taller with each wealth tier
	var win_w := tw * 0.125
	return {"tw": tw, "tx": tx, "top": top, "win_w": win_w, "win_h": win_w * 0.72,
		"pitch_x": tw * 0.21, "pitch_y": win_w * 1.5, "pad": tw * 0.1}


func lit_count() -> int:
	var total := COLS * _rows
	# More windows lit after dark.
	return clampi((Game.level - 1) * 3 + Game.companies() * 2 + 2 + int(Game.level_progress() * 3.0) + int(SkyTime.night() * COLS * 3), 1, total)


func _window_rect(i: int, g: Dictionary) -> Rect2:
	var col := i % COLS
	var row := i / COLS
	return Rect2(g["tx"] + g["pad"] + col * g["pitch_x"], g["top"] + 18.0 + row * g["pitch_y"], g["win_w"], g["win_h"])


func _fill_clipped(poly: PackedVector2Array, clip: PackedVector2Array, c: Color) -> void:
	for piece in Geometry2D.intersect_polygons(poly, clip):
		if piece.size() >= 3:
			Art.tri(self, piece, c)


func _draw() -> void:
	if size.x < 100.0 or size.y < 48.0 or _rows == 0:
		return
	Art.begin(self)   # the tower in one draw call (1.3 performance)
	_draw_tower()
	Art.finish(self)


func _draw_tower() -> void:
	var w := size.x
	var h := size.y
	var g := _geo()
	var clip := UI.rounded_rect_poly(Rect2(Vector2.ZERO, size), radius())
	# The sky, sun, skyline and pylon live on _sky (drawn behind, only when needed).
	var tx: float = g["tx"]
	var tw: float = g["tw"]
	var top: float = g["top"]
	if era >= 3:
		# Stars come out at night (a few, still, clear of the sun).
		var nt := SkyTime.night()
		if nt > 0.25:
			var sun_c := SkyTime.sun_center(w, h, Vector2(w * 0.78, h * 0.24))
			var srng := RandomNumberGenerator.new()
			srng.seed = 5150
			for si in 16:
				var sp := Vector2(srng.randf_range(0.04, 0.96) * w, srng.randf_range(0.04, 0.3) * h)
				if sp.distance_to(sun_c) > h * 0.2:
					Art.quad(self, Rect2(sp, Vector2(2.0, 2.0)), Color(UI.TEXT, 0.55 * nt))
	if era >= 2:
		# A low block at the far left, two floors lit.
		var lx := w * 0.03
		var lw := minf(tw * 0.34, tx - tw * (0.66 if tier >= 1 else 0.1) - lx)
		if lw >= 14.0:
			var lt := h * 0.62
			_fill_clipped(UI.rect_poly(Rect2(lx, lt, lw, h)), clip, UI.SIDE)
			for fl in 4:
				var on2 := fl == 1 or fl == 3
				if lt + 14.0 + fl * 14.0 > h:
					break   # a very low card (split screen): never under its foot
				Art.quad(self, Rect2(lx + 5.0, lt + 10.0 + fl * 14.0, lw - 10.0, 4.0), Color(UI.RED, 0.55) if on2 else UI.WINDOW)
	# Wealth tiers: the skyline around the tower grows as net worth does.
	if tier >= 1:
		# A second, older block behind on the left.
		var bx := tx - tw * 0.62
		var bt := top + h * 0.12
		_fill_clipped(UI.rect_poly(Rect2(bx, bt, tw * 0.55, h)), clip, UI.SIDE)
		var wy := bt + 12.0
		while wy < h - 20.0:
			for c in 3:
				var on := (int(wy) / 7 + c) % 5 == 0
				Art.quad(self, Rect2(bx + 8.0 + c * tw * 0.15, wy, tw * 0.07, 4.0), Color(UI.RED, 0.55) if on else UI.WINDOW)
			wy += 14.0
		if tier >= 4:
			# A sky bridge joins it to the tower.
			_fill_clipped(UI.rect_poly(Rect2(bx + tw * 0.55, bt + h * 0.12, tw * 0.07 + 4.0, 10.0)), clip, UI.INK)
			Art.quad(self, Rect2(bx + tw * 0.55, bt + h * 0.12 + 4.0, tw * 0.07 + 4.0, 2.0), Color(UI.RED, 0.8))
	if tier >= 3 or SkyTime.night() > 0.5:
		# Searchlights sweeping up from the roof (faint; always on at night).
		for k in 2:
			var o := Vector2(tx + tw * (0.2 + k * 0.6), top)
			var ang := -PI / 2.0 + (0.28 if k == 1 else -0.28)
			var d := Vector2(cos(ang), sin(ang)) * h
			var side := Vector2(-d.y, d.x).normalized() * h * 0.09
			_fill_clipped(PackedVector2Array([o, o + d + side, o + d - side]), clip, Color(UI.TEXT, 0.05 + 0.05 * SkyTime.night()))
	# Roof: plant room, water tank on legs, antenna with a red light.
	_fill_clipped(UI.rect_poly(Rect2(tx + tw * 0.15, top - tw * 0.12, tw * 0.3, tw * 0.12)), clip, UI.INK)
	var tank := Rect2(tx + tw * 0.62, top - tw * 0.16, tw * 0.18, tw * 0.1)
	_fill_clipped(UI.rect_poly(tank), clip, UI.INK)
	for lx in [tank.position.x + 2.0, tank.end.x - 4.0]:
		_fill_clipped(UI.rect_poly(Rect2(lx, tank.end.y, 2.0, tw * 0.06)), clip, UI.INK)
	var mast_x := tx + tw * 0.3
	var mast_top := top - tw * 0.55
	_fill_clipped(UI.rect_poly(Rect2(mast_x - 1.0, mast_top, 2.5, tw * 0.45)), clip, UI.INK)
	_fill_clipped(UI.rect_poly(Rect2(mast_x - 5.0, mast_top + tw * 0.12, 11.0, 2.0)), clip, UI.INK)
	var beacon_on := Game.reduce_motion or fmod(Time.get_ticks_msec() / 1000.0, 2.0) < 1.2
	if beacon_on and mast_top >= 3.0:   # (a very low card cuts the mast)
		Art.disc(self, Vector2(mast_x + 0.25, mast_top), 3.0, UI.RED)
	if tier >= 2:
		# Red aircraft lights on the roof corners.
		Art.quad(self, Rect2(tx - 2.0, top - 4.0, 4.0, 4.0), UI.RED)
		Art.quad(self, Rect2(tx + tw - 2.0, top - 4.0, 4.0, 4.0), UI.RED)
	if tier >= 5:
		# A crown: the top floors lit red all round, and a slim spire.
		Art.quad(self, Rect2(tx, top + 6.0, tw, 3.0), UI.RED)
		_fill_clipped(PackedVector2Array([Vector2(tx + tw * 0.62, top - tw * 0.16), Vector2(tx + tw * 0.71, top - tw * 0.85), Vector2(tx + tw * 0.8, top - tw * 0.16)]), clip, UI.INK)
	# Body with a ledge at the top and the shaded side.
	_fill_clipped(UI.rect_poly(Rect2(tx - 4.0, top, tw + 8.0, 6.0)), clip, UI.INK)
	_fill_clipped(UI.rect_poly(Rect2(tx, top, tw, h)), clip, UI.INK)
	_fill_clipped(UI.rect_poly(Rect2(tx + tw, top + 8.0, tw * 0.1, h)), clip, UI.SIDE)
	# Concrete panel seams on the face, and slim pillars between the window
	# columns that catch a little light.
	var seam := Color(UI.HAZE, 0.35)
	for k in [0.5]:
		Art.quad(self, Rect2(tx + tw * k - 0.5, top + 8.0, 1.0, h - 10.0 - top - 8.0), seam)
	for c2 in range(1, COLS):
		var px: float = tx + g["pad"] + c2 * g["pitch_x"] - (g["pitch_x"] - g["win_w"]) * 0.5
		Art.quad(self, Rect2(px - 1.0, top + 10.0, 2.0, h - 10.0 - top - 10.0), Color(UI.HAZE, 0.22))
	# The sun catches the roof ledge and the corner facing it.
	Art.quad(self, Rect2(tx - 4.0, top, tw + 8.0, 1.5), Color(UI.RED, 0.55))
	Art.quad(self, Rect2(tx + tw + tw * 0.1 - 1.5, top + 8.0, 1.5, h - 10.0 - top - 8.0), Color(UI.RED, 0.35))
	# Ground floor: a lit glass lobby under a canopy.
	var lob := Rect2(tx + tw * 0.18, h - 10.0 - 26.0, tw * 0.64, 26.0)
	_fill_clipped(UI.rect_poly(lob), clip, Color(UI.FLASH, 0.22))
	for d in 4:
		Art.quad(self, Rect2(lob.position.x + lob.size.x * float(d) / 4.0, lob.position.y, 1.5, lob.size.y), UI.INK)
	_fill_clipped(UI.rect_poly(Rect2(lob.position.x - 6.0, lob.position.y - 4.0, lob.size.x + 12.0, 4.0)), clip, UI.INK)
	Art.quad(self, Rect2(lob.position.x - 6.0, lob.position.y - 4.0, lob.size.x + 12.0, 1.0), Color(UI.RED, 0.45))
	if tier >= 2:
		# A setback crown band of lit glass near the top.
		Art.quad(self, Rect2(tx + 3.0, top + 9.0, tw - 6.0, 4.0), Color(UI.FLASH, 0.18))
	if tier >= 3:
		# A helipad ring on the roof.
		Art._f(self).draw_arc(Vector2(tx + tw * 0.5, top - 2.0), tw * 0.16, PI, TAU, 24, Color(UI.TEXT, 0.35), 1.5, true)
	var py: float = g["pitch_y"]
	var fy: float = top + 18.0 - py * 0.25
	while fy < h - 10.0:
		Art.quad(self, Rect2(tx + 2.0, fy, tw - 4.0, 1.0), seam)
		fy += py
	# Air-con boxes hanging off a few floors on the shaded side.
	for row in [3, 7, 12]:
		var ay: float = top + 18.0 + row * py
		if ay < h - 30.0:
			_fill_clipped(UI.rect_poly(Rect2(tx + tw + tw * 0.1, ay, tw * 0.09, g["win_h"])), clip, UI.INK)
	# Cables from the roof edge out across the sun, sagging.
	for k in 3:
		var a := Vector2(tx + tw, top + 4.0 + k * 10.0)
		var b := Vector2(w + 8.0, h * (0.06 + k * 0.09))
		Art._wire(self, a, b, h * (0.015 + k * 0.01), clip, UI.INK, 1.3)
	# Street: ground strip and a lamp on the right (one at the far left read
	# as a stray dash against the pylon, so it went).
	_fill_clipped(UI.rect_poly(Rect2(0, h - 10.0, w, 10.0)), clip, UI.SIDE)   # lighter than the page, so the card's rounded foot shows
	for lx in [w * 0.95]:
		_fill_clipped(UI.rect_poly(Rect2(lx, h - 46.0, 2.0, 36.0)), clip, UI.INK)
		_fill_clipped(UI.rect_poly(Rect2(lx - 6.0, h - 48.0, 10.0, 3.0)), clip, UI.INK)
		Art.quad(self, Rect2(lx - 5.0, h - 45.0, 8.0, 2.0), Color(UI.FLASH, 0.5))
	var lit := {}
	for k in range(mini(lit_count(), _order.size())):
		lit[_order[k]] = true
	for i in range(COLS * _rows):
		var r := _window_rect(i, g)
		if r.end.y > h - 42.0:
			continue   # the ground floor is the lobby
		var c := UI.WINDOW
		if lit.has(i):
			c = UI.RED
		if i == _flicker_index and _flicker_time > 0.0:
			c = UI.WINDOW if lit.has(i) else Color(UI.RED, 0.6)
		if _wave >= 0.0:
			var row_pos := float(i / COLS) / float(maxi(1, _rows))
			if absf((1.0 - row_pos) - _wave) < 0.12:
				c = UI.FLASH
		_window(r, c)
	_neighbour(w, h, clip)


func _neighbour(w: float, h: float, clip: PackedVector2Array) -> void:
	## The block next door on the right (1.10.x): concrete with one ribbon
	## window a floor (two floors lit), a parapet and a plant room on the
	## roof, the sun on its edges, and a slim blade sign on brackets. It
	## stands on the street and runs out of the card.
	var nb := Rect2(w * 0.86, h * 0.46, w * 0.2, h * 0.54 - 10.0)
	_fill_clipped(UI.rect_poly(nb), clip, UI.WINDOW.lerp(UI.INK, 0.3))
	_fill_clipped(UI.rect_poly(Rect2(nb.position.x - 3.0, nb.position.y, nb.size.x + 6.0, 5.0)), clip, UI.INK)
	_fill_clipped(UI.rect_poly(Rect2(nb.position.x + nb.size.x * 0.3, nb.position.y - h * 0.035, nb.size.x * 0.32, h * 0.035)), clip, UI.INK)
	_fill_clipped(UI.rect_poly(Rect2(nb.position.x - 3.0, nb.position.y, nb.size.x + 6.0, 1.5)), clip, Color(UI.RED, 0.5))
	_fill_clipped(UI.rect_poly(Rect2(nb.position.x, nb.position.y + 5.0, 1.5, nb.size.y - 5.0)), clip, Color(UI.RED, 0.28))
	var fh := clampf(h * 0.04, 12.0, 24.0)   # one floor
	var y := nb.position.y + 5.0 + fh * 0.7
	var f := 0
	while y < h - 10.0 - fh * 0.9:
		var band := Rect2(nb.position.x + 7.0, y, nb.size.x, fh * 0.4)
		_fill_clipped(UI.rect_poly(band), clip, Color(UI.HAZE, 0.42))
		if f == 3 or f == 4:   # two lit floors, side by side
			_fill_clipped(UI.rect_poly(Rect2(band.position, Vector2(nb.size.x * (0.5 if f == 3 else 0.32), band.size.y))), clip, Color(UI.RED, 0.62))
		elif (era >= 1 and f == 6) or (era >= 2 and f == 1):   # more floors lit as the firm grows
			_fill_clipped(UI.rect_poly(Rect2(band.position, Vector2(nb.size.x * 0.4, band.size.y))), clip, Color(UI.RED, 0.62))
		var mx := band.position.x + fh * 0.9
		while mx < w:
			Art.quad(self, Rect2(mx, band.position.y, 1.0, band.size.y), Color(UI.INK, 0.55))   # mullions
			mx += fh * 0.9
		y += fh
		f += 1
	# The blade sign: made-up marks on red, held off the wall on two brackets.
	var sw := maxf(12.0, w * 0.03)
	var sign := Rect2(nb.position.x - sw - 4.0, nb.position.y + h * 0.07, sw, h * 0.15)
	for by in [sign.position.y + 4.0, sign.end.y - 7.0]:
		_fill_clipped(UI.rect_poly(Rect2(sign.end.x, by, 5.0, 3.0)), clip, UI.INK)
	_fill_clipped(UI.rect_poly(sign.grow(4.0)), clip, Color(UI.RED, 0.1))
	_fill_clipped(UI.rect_poly(sign.grow(1.5)), clip, UI.INK)
	_fill_clipped(UI.rect_poly(sign), clip, Color(UI.RED, 0.85))
	for m in 3:
		var my := sign.position.y + sign.size.y * (0.18 + 0.26 * float(m))
		_fill_clipped(UI.rect_poly(Rect2(sign.position.x + sw * 0.28, my, sw * 0.44, sign.size.y * 0.12)), clip, Color(UI.INK, 0.85))


func _window(r: Rect2, c: Color, ci: CanvasItem = null) -> void:
	## One window: a soft glow when lit, a brighter top pane, a mullion, a sill;
	## dark windows show a faint reflection of the sky. `ci` draws it on
	## another layer (the tap flash).
	if ci == null:
		ci = self
	if c == UI.RED or c == UI.FLASH:
		Art.quad(ci, r.grow(2.0), Color(c, 0.16))
		Art.quad(ci, r, c)
		Art.quad(ci, Rect2(r.position, Vector2(r.size.x, r.size.y * 0.38)), c.lerp(UI.FLASH, 0.3))
	else:
		Art.quad(ci, r, c)
		Art.quad(ci, Rect2(r.position, Vector2(r.size.x * 0.4, 1.5)), Color(UI.HAZE, 0.6))
	Art.quad(ci, Rect2(r.position.x + r.size.x * 0.5 - 0.5, r.position.y, 1.0, r.size.y), Color(UI.INK, 0.5))
	Art.quad(ci, Rect2(r.position.x - 1.0, r.end.y, r.size.x + 2.0, 1.0), Color(UI.HAZE, 0.75))


func _draw_flash(ci: CanvasItem) -> void:
	## The tapped window, lit on its own layer over the tower.
	if _flash_time <= 0.0 or _flash_index < 0 or _rows == 0 or size.x < 100.0 or size.y < 48.0:
		return
	var r := _window_rect(_flash_index, _geo())
	if r.end.y > size.y - 42.0:
		return   # the ground floor is the lobby
	_window(r, UI.FLASH, ci)


func _process(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time -= delta
		if _flash_time <= 0.0:
			_flash_layer.queue_redraw()
	# Taps only count; what they show is done here, once a frame.
	if _combo != _combo_shown:
		_show_combo()
	if _pend_n > 0:
		_flush_float()
	# Ambient life: now and then one window flickers. Off with Reduce Motion.
	if not Game.reduce_motion and is_visible_in_tree():
		_flicker_wait -= delta
		if _flicker_wait <= 0.0 and _rows > 0:
			_flicker_wait = randf_range(0.8, 2.2) if _rich() else randf_range(2.5, 6.0)
			_flicker_index = randi() % (COLS * _rows)
			_flicker_time = 0.35
			queue_redraw()
		if _flicker_time > 0.0:
			_flicker_time -= delta
			if _flicker_time <= 0.0:
				queue_redraw()
		if _rich():
			# Lights go on and off around the tower: one lit window swaps with
			# a dark one now and then, so the count (and the pay) never moves.
			_swap_t -= delta
			if _swap_t <= 0.0:
				_swap_t = randf_range(1.2, 3.0) if _fx_front._level >= 2 else randf_range(2.5, 5.0)
				_swap_lights()
	if Game.boost_active() != _sky_boost:
		_sky_boost = Game.boost_active()
		_sky.queue_redraw()
	_sky_t -= delta
	if _sky_t <= 0.0:
		# Time of day, weather and the skyline of owned companies: check twice a minute.
		_sky_t = 30.0
		var k := "%s|%d|%d|%d|%d" % [SkyTime.key(), Game.companies(), _stage_sum(), tier, Game.megas_done()]   # 1.3: the city grows with stages; C3: landmarks
		if k != _sky_key:
			_sky_key = k
			_sky.queue_redraw()
			queue_redraw()
	_tier_t -= delta
	if _tier_t <= 0.0:
		_tier_t = 2.0
		var tn := _tier_now()
		if tn != tier:
			tier = tn
			_reshape()
		var en := _era_now()
		if en != era:
			era = en
			queue_redraw()
	# Roof light blinks: redraw only when it switches.
	var on := fmod(Time.get_ticks_msec() / 1000.0, 2.0) < 1.2
	if on != _beacon_on and not Game.reduce_motion and is_visible_in_tree():
		_beacon_on = on
		queue_redraw()
	if _wave >= 0.0:
		_wave += delta * 1.6
		if _wave > 1.2:
			_wave = -1.0
		queue_redraw()


func _swap_lights() -> void:
	var lit := mini(lit_count(), _order.size())
	if lit <= 0 or lit >= _order.size():
		return
	var a := randi() % lit
	var b := lit + randi() % (_order.size() - lit)
	var t = _order[a]
	_order[a] = _order[b]
	_order[b] = t
	queue_redraw()


func _stage_sum() -> int:
	var t := 0
	for bid in Game.biz.keys():
		t += int(Game.biz[bid]["stage"])
	return t


func _tier_now() -> int:
	var nw := Game.net_worth()
	var t := 0
	for v in TIERS:
		if nw >= v:
			t += 1
	return t


func _era_now() -> int:
	var nw := Game.net_worth()
	var e := 0
	for v in ERAS:
		if nw >= v:
			e += 1
	return e


func celebrate() -> void:
	## A wave of light runs up the tower (level up).
	if not Game.reduce_motion:
		_wave = 0.0
	if not Motion.reduced():
		_top().add_child(Confetti.new(Vector2(size.x * 0.5, size.y * 0.3), 60, true))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _on_button(event.position):
			return  # Level up, Boost and the like: only the tower itself taps
		_do_tap(event.position)
		accept_event()


func spawn_sun() -> void:
	## Float a golden sun across the card (see golden_sun.gd).
	var s := GoldenSun.new()
	add_child(s)
	s.start(size)


func _on_button(pos: Vector2) -> bool:
	## True when the press lands on one of the card's own buttons.
	var gp := get_global_transform() * pos
	for ch in get_children():
		if ch is BaseButton and ch.is_visible_in_tree() and (ch as Control).get_global_rect().has_point(gp):
			return true
	return false


# ---- taps: count now, show once a frame ---------------------------------------
# An auto clicker can send 1,000 clicks a second. Game.tap() pays at most 7 of
# them; a click itself only counts (the combo, Game.tap, the paid sum), and
# what it shows is capped: sound and buzz every FX_GAP_MS, a new lit window
# every FLASH_GAP_MS, one "+£" number per FLOAT_GAP_MS adding up the paid taps
# in it (at most FLOAT_MAX on the card), one spark burst a frame. Ordinary
# tapping (under 10 a second) looks exactly as before: every tap gets its own.
const FX_GAP_MS := 70
const FLASH_GAP_MS := 50
const FLOAT_GAP_MS := 120
const FLOAT_MAX := 8
const CRIT_MERGE_MS := 300
var _fx_ms := -10000
var _flash_ms := -10000
var _float_ms := -10000
var _pend_v := 0.0       # paid since the last "+£" number
var _pend_bank := false  # some of it went to the bank (Auto deposit): the number shows the bank icon
var _pend_n := 0
var _pend_pos := Vector2.ZERO
var _burst_frame := -1


func _do_tap(pos: Vector2) -> void:
	# The combo counts this tap first, so its bonus applies to it.
	_secret_sun(pos)
	_combo_tick(pos)
	var v := Game.tap(Game.combo_mult(_combo))
	_tap_fx(pos, v)


func _secret_sun(pos: Vector2) -> void:
	## Secrets: nine taps in a row on the sun (the moon at night).
	var fx := fx_sun()
	var inside := pos.distance_to(fx[0]) <= float(fx[1]) * 0.4
	var night := float(fx[3]) > 0.5
	if not inside:
		SecretSpot.reset("sun")
		SecretSpot.reset("moon")
	elif night:
		SecretSpot.hit("moon", 9)
	else:
		SecretSpot.hit("sun", 9)


func key_tap(event: InputEvent) -> float:
	## Desktop: a key that taps the tower (Space). Only a fresh press counts
	## towards the combo and lights the tower; Game.key_tap pays nothing for
	## a held key (echo) or a release.
	var ok := Game.key_tap_ok(event)
	if not ok:
		return Game.key_tap(event)   # pays nothing; kept so Game sees every key
	var pos := _key_pos()
	_combo_tick(pos)
	var v := Game.key_tap(event, Game.combo_mult(_combo))
	_tap_fx(pos, v)
	return v


# ---- the auto clicker's taps, seen ----------------------------------------
# Each auto tap lights a window and leaves a small ring where it "clicked".
# Off in Settings (Auto clicker taps) and with Less motion; at most
# AUTO_FX_MAX rings a second, so a fast level never floods the tower.

const AUTO_FX_MAX := 6.0
var _auto_fx_ms := -10000


static func auto_fx_on() -> bool:
	return not bool(Game.ui.get("auto_fx_off", false))


func _on_auto_tapped(n: int, _v: float) -> void:
	if n <= 0 or not auto_fx_on() or Motion.reduced() or not is_visible_in_tree() or _rows == 0:
		return
	var ms := Time.get_ticks_msec()
	if ms - _auto_fx_ms < int(1000.0 / AUTO_FX_MAX):
		return
	_auto_fx_ms = ms
	var g := _geo()
	var i := randi() % (COLS * _rows)
	var r := _window_rect(i, g)
	if r.end.y > size.y - 42.0:
		return   # the lobby
	_flash_index = i
	_flash_time = 0.12
	_flash_layer.queue_redraw()
	var ring := AutoRing.new()
	ring.position = r.get_center()
	_top().add_child(ring)


class AutoRing extends Control:
	## One auto tap: a small ring that opens and fades where it clicked.
	var t := 0.0
	const LIFE := 0.4

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_meta("auto_ring", true)

	func _process(delta: float) -> void:
		t += delta
		if t >= LIFE:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := clampf(t / LIFE, 0.0, 1.0)
		var e := 1.0 - (1.0 - k) * (1.0 - k)
		draw_arc(Vector2.ZERO, lerpf(3.0, 13.0, e), 0.0, TAU, 24, Color(UI.FLASH, 0.9 * (1.0 - k)), 1.5, true)
		draw_circle(Vector2.ZERO, lerpf(2.5, 0.5, e), Color(UI.TEXT, 1.0 - k))


func _key_pos() -> Vector2:
	## Where a key tap shows: somewhere on the tower's face.
	if size.x < 100.0 or size.y < 48.0:
		return size * 0.5
	var g := _geo()
	var tx: float = g["tx"]
	var tw: float = g["tw"]
	var top: float = g["top"]
	return Vector2(tx + tw * randf_range(0.2, 0.8), lerpf(top + 40.0, size.y - 60.0, randf()))


func _tap_fx(pos: Vector2, v: float) -> void:
	var ms := Time.get_ticks_msec()
	# Very fast tapping (or a tapping app): sound and buzz at most ~14 a second.
	if ms - _fx_ms >= FX_GAP_MS:
		_fx_ms = ms
		Kit.sound("tap")
		Kit.tap_buzz()   # Settings > Tap buzz (off unless chosen)
	# A lit window: a new one at most 20 times a second, held while taps go on.
	_flash_time = 0.12
	if ms - _flash_ms >= FLASH_GAP_MS and _rows > 0:
		_flash_ms = ms
		_flash_index = randi() % (COLS * _rows)
		_flash_layer.queue_redraw()
	if v <= 0.0:
		return   # an unpaid extra tap: no "+£0", nothing more
	tapped.emit(v, Game.last_tap_crit)
	var f := Engine.get_process_frames()
	if _fx_front != null and (f != _burst_frame or Game.last_tap_crit):
		_burst_frame = f
		_fx_front.burst(pos, Game.last_tap_crit)
	var banked := Game.auto_deposit and Game.last_banked > 0.0
	if Game.last_tap_crit:
		_spawn_crit(pos, v, banked)
	else:
		_pend_bank = _pend_bank or banked
		_pend_v += v
		_pend_n += 1
		_pend_pos = pos
		_flush_float()


func _top() -> Control:
	## The tap layer, kept on top of anything added to the card since (its
	## buttons, a golden sun), as the numbers always were.
	if _fx_top.get_index() != get_child_count() - 1:
		move_child(_fx_top, -1)
	return _fx_top


func _flush_float() -> void:
	## Shows the paid taps waiting as one "+£" number, when the last one is
	## old enough and there is room on the card (else _process tries again).
	var ms := Time.get_ticks_msec()
	if ms - _crit_ms < 400:
		_pend_v = 0.0   # the big tap number is showing: don't draw over it
		_pend_n = 0
		_pend_bank = false
		return
	if ms - _float_ms < FLOAT_GAP_MS or _float_count >= FLOAT_MAX:
		return
	_float_ms = ms
	var v := _pend_v
	var bk := _pend_bank
	_pend_v = 0.0
	_pend_n = 0
	_pend_bank = false
	_spawn_float(_pend_pos, v, bk)


# ---- tap combo: taps in a row pay more, up to x3 (Game.combo_now) ------------

const COMBO_GAP_MS := 900
const COMBO_MARKS := [50, 100, 250, Data.COMBO_FULL, 500, 1000]
var _combo := 0
var _combo_ms := 0
var _combo_l: Label
var _combo_shown := 0
var _combo_mark := false
var _combo_pos := Vector2.ZERO
var _combo_tw: Tween


func _combo_tick(pos: Vector2) -> void:
	## Every tap counts, paid or not (the count is the pay's combo); the
	## counter on screen is redrawn once a frame (_show_combo).
	var t := Time.get_ticks_msec()
	_combo = _combo + 1 if t - _combo_ms < COMBO_GAP_MS else 1
	_combo_ms = t
	if _combo in COMBO_MARKS:
		_combo_mark = true
		_combo_pos = pos
	if _combo == Data.EGG_COMBO:
		Game.find_secret("combo")   # a secret: a long unbroken combo


func _show_combo() -> void:
	_combo_shown = _combo
	if _combo_tw != null and _combo_tw.is_valid():
		_combo_tw.kill()   # taps again while it fades: it stays
	if _combo_l == null:
		_combo_l = UI.display("", 30, UI.TEXT)
		_combo_l.add_theme_color_override("font_outline_color", UI.INK)
		_combo_l.add_theme_constant_override("outline_size", 8)
		_combo_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_top().add_child(_combo_l)
		var timer := Timer.new()
		timer.wait_time = 0.25
		timer.autostart = true
		timer.timeout.connect(_combo_fade)
		add_child(timer)
	_combo_l.size = Vector2(300, 40)
	_combo_l.position = Vector2(size.x - 316, 10)
	_combo_l.visible = _combo >= 10
	_combo_l.modulate.a = 1.0
	var cm := Game.combo_now(_combo)
	_combo_l.text = ("%d combo  ×%.1f" % [_combo, cm]) if cm > 1.0 else "%d combo" % _combo
	# Other boosts on too: they add up, and the second line says the total a tap gets.
	var tot := Game.tap_stack(cm)
	if tot > maxf(cm, 1.0) + 0.01:
		_combo_l.text += "\nall boosts " + Game.x_text(tot)
		_combo_l.size = Vector2(300, 80)
	if _combo_mark:
		_combo_mark = false
		# Stays TEXT: red would vanish against the sun behind it.
		Kit.haptic("medium")
		Motion.pop(_combo_l, 1.25)
		if not Motion.reduced():
			_top().add_child(Confetti.new(_combo_pos, 40, true))


func _combo_fade() -> void:
	if _combo_l and _combo_l.visible and Time.get_ticks_msec() - _combo_ms > COMBO_GAP_MS:
		_combo = 0
		_combo_shown = 0
		_combo_tw = create_tween()
		_combo_tw.tween_property(_combo_l, "modulate:a", 0.0, Motion.d(0.4))
		_combo_tw.tween_callback(func(): _combo_l.visible = false)


var _crit_l: Label
var _crit_sum := 0.0


static func bank_mark(l: Label, side: float) -> void:
	## A tap that went to the bank (Auto deposit): the bank icon before its
	## "+£", fading and rising with it.
	var ic := Icon.new("bank", UI.TEXT, side)
	ic.name = "Bank"
	ic.position = Vector2(-side - 4.0, (l.get_combined_minimum_size().y - side) * 0.5)
	l.add_child(ic)


func _spawn_crit(pos: Vector2, v: float, banked := false) -> void:
	## Critical tap: a bigger red number, a burst and a crisp sound. Big taps
	## close together (only an auto clicker manages that) add up on the one
	## number still rising instead of stacking new ones.
	Kit.sound("crit")
	var ms := Time.get_ticks_msec()
	if ms - _crit_ms < CRIT_MERGE_MS and is_instance_valid(_crit_l) and _crit_l.visible:
		_crit_sum += v
		_crit_l.text = "BIG TAP +" + Game.money_short(_crit_sum)
		return
	Kit.tap_buzz(true)
	if Motion.reduced():
		return
	var l := UI.label("BIG TAP +" + Game.money_short(v), UI.FS_FIGURE, UI.TEXT, true)
	l.add_theme_font_override("font", UI.DISPLAY)
	if banked:
		bank_mark(l, 22.0)
	# Dark outline and a soft dark backing, so it reads on the red sun as
	# well as the dark sky.
	l.add_theme_color_override("font_outline_color", UI.INK)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, 0.55 if Kit.desktop else 0.8), 12, 12, 4))   # phone: a clear backing, not a faint smear
	_top().add_child(l)
	# Clear of the small "+£" numbers: those near the tap fade out at once,
	# new ones wait a moment, and the big one sits higher, kept on the card.
	_crit_ms = ms
	_crit_l = l
	_crit_sum = v
	for f in _fx_top.get_children():
		if f is Label and f.has_meta("tap_float"):
			f.visible = false   # older numbers, the last big one too, step aside
	l.set_meta("tap_float", true)
	var lw := l.get_combined_minimum_size().x
	l.position = Vector2(clampf(pos.x - lw * 0.5, 8.0, maxf(8.0, size.x - lw - 8.0)), maxf(8.0, pos.y - 96.0))
	l.pivot_offset = Vector2(lw * 0.5, 16)
	l.scale = Vector2(0.6, 0.6)
	_float_count += 1
	_top().add_child(Confetti.new(pos, 18, true))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)  # reduced-checked
	tw.tween_property(l, "position:y", l.position.y - 90.0, 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)  # reduced-checked
	# Fully readable for most of its rise, then a quick fade (a linear fade
	# left it ghosted over the tower for most of its second).
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func():
		_float_count -= 1
		l.queue_free())


var _crit_ms := -10000


func _spawn_float(pos: Vector2, v: float, banked := false) -> void:
	if Motion.reduced():
		return  # no rising numbers with Reduce motion on
	if Time.get_ticks_msec() - _crit_ms < 400:
		return  # the big tap number is showing: don't draw over it
	var l := UI.label("+" + Game.money_short(v), FLOAT_FS, UI.TEXT, true)
	# Dark outline: readable over lit windows and the red sun alike.
	l.add_theme_color_override("font_outline_color", UI.INK)
	l.add_theme_constant_override("outline_size", 6)
	if banked:
		bank_mark(l, 18.0)
	l.set_meta("tap_float", true)
	_top().add_child(l)
	l.position = pos + Vector2(-30, -40)
	# Under the combo counter, never through it (the counter sits in the
	# card's top band while a combo runs).
	var top_y := 58.0 if _combo_l != null and _combo_l.visible and not Kit.desktop else -1.0e6
	l.position.y = maxf(l.position.y, top_y)
	var rise := minf(70.0, l.position.y - top_y)
	_float_count += 1
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - rise, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)  # reduced-checked
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func():
		_float_count -= 1
		l.queue_free())


class TapFlash extends Control:
	## The tapped window's light, on its own layer: a tap redraws this one
	## window, never the whole tower (an auto clicker taps every frame).
	var card

	func _init(c) -> void:
		card = c
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		card._draw_flash(self)


class TowerSky extends Control:
	## Static backdrop for the tower; redraws on resize or when the boost starts or ends.
	func _init() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 100.0 or h < 100.0:
			return
		var clip := UI.rounded_rect_poly(Rect2(Vector2.ZERO, size), TowerCard.radius())
		var sun_col := SkyTime.sun_colour()
		if Game.boost_active():
			sun_col = sun_col.lightened(0.12)
		var sun_c := SkyTime.sun_center(w, h, Vector2(w * 0.78, h * 0.24))
		Art.begin(self)   # sky, sun and city in one draw call (1.3 performance)
		# The sky and the sun only: the city is this card's own, in calm
		# layers (1.10.x): the further back, the closer to the sky's colour.
		Art.backdrop(self, Rect2(Vector2.ZERO, size), clip, sun_c, minf(w * 0.42, h * 0.34), sun_col, 4401, {"sky": "none", "pylon": false, "birds": false})
		var mine := _owned()
		_far(w, h, clip, mine.size())
		_landmarks(w, h)   # C3: finished megaprojects, far behind the city
		_mid(w, h, clip, mine.size())
		_pylon(w, h, clip)
		_skyline(w, h, clip, mine)
		SkyTime.shade(self, Rect2(Vector2.ZERO, size), clip)
		Art.finish(self)

	func _owned() -> Array:
		var mine: Array = []
		for b in Game.businesses():
			var bid := String(b["id"])
			if Game.owns(bid):
				mine.append([bid, String(b["kind"]), int(Game.biz[bid]["stage"])])
		return mine

	func _far(w: float, h: float, clip: PackedVector2Array, owned: int) -> void:
		## The far city: a few broad, plain blocks a shade off the sky. No
		## windows, so the tower stays the hero. It rises a little as you own more.
		var rng := RandomNumberGenerator.new()
		rng.seed = 7302
		var base := h - 10.0
		var col := UI.SKY.lerp(UI.HAZE, 0.6)
		var grow := 1.0 + 0.3 * minf(1.0, float(owned) / 16.0)
		var x := -rng.randf_range(0.0, 0.04) * w
		while x < w:
			var bw := rng.randf_range(0.1, 0.17) * w
			var bh := rng.randf_range(0.12, 0.24) * h * grow
			var top := base - bh
			Art._fill(self, UI.rect_poly(Rect2(x, top, bw, bh)), clip, col)
			if rng.randf() < 0.45:   # a setback on top
				var sw := bw * rng.randf_range(0.35, 0.6)
				Art._fill(self, UI.rect_poly(Rect2(x + (bw - sw) * rng.randf(), top - bh * 0.14, sw, bh * 0.14)), clip, col)
			x += bw + rng.randf_range(0.0, 0.04) * w

	func _mid(w: float, h: float, clip: PackedVector2Array, owned: int) -> void:
		## The middle distance: fewer, darker blocks with a parapet. No windows:
		## lit windows belong to your own companies in front.
		var rng := RandomNumberGenerator.new()
		rng.seed = 9021
		var base := h - 10.0
		var col := UI.SKY.lerp(UI.FAR, 0.55)
		var grow := 1.0 + 0.25 * minf(1.0, float(owned) / 16.0)
		var u := clampf(h * 0.011, 3.0, 6.0)   # one window
		var x := rng.randf_range(0.0, 0.05) * w
		while x < w:
			var bw := rng.randf_range(0.06, 0.1) * w
			var bh := rng.randf_range(0.07, 0.15) * h * grow
			var top := base - bh
			Art._fill(self, UI.rect_poly(Rect2(x, top, bw, bh)), clip, col)
			Art._fill(self, UI.rect_poly(Rect2(x - 1.0, top, bw + 2.0, maxf(2.0, u * 0.5))), clip, col)
			x += bw + rng.randf_range(0.04, 0.1) * w

	func _pylon(w: float, h: float, clip: PackedVector2Array) -> void:
		## The pylon and its cables, in front of the far city, behind your own.
		if w < 220.0:
			return
		var tips := Art.pylon(self, Vector2(w * 0.13, h - h * 0.02), h * 0.5, clip)
		for t in tips:
			Art._wire(self, t, t + Vector2(w * 1.1, -h * 0.02), h * 0.08, clip, UI.INK, maxf(1.0, h * 0.006))
			Art._wire(self, t + Vector2(-w * 0.5, -h * 0.01), t, h * 0.05, clip, UI.INK, maxf(1.0, h * 0.006))

	func _landmarks(w: float, h: float) -> void:
		## C3: one landmark for each finished megaproject (Data.MEGAPROJECTS
		## order), in the far haze either side of the tower, behind the city.
		var n := Game.megas_done()
		if n <= 0:
			return
		var clip := UI.rounded_rect_poly(Rect2(Vector2.ZERO, size), TowerCard.radius())
		var base := h - 10.0
		var col := UI.HAZE.lerp(UI.FAR, 0.2)   # lighter than the back row, so it reads against the sky
		var xs := [0.07, 0.92, 0.17, 0.97, 0.24]
		for i in mini(n, Data.MEGAPROJECTS.size()):
			var x: float = w * float(xs[i])
			var u := h * 0.075   # one unit of landmark: tall enough to rise over the street
			var polys: Array = []
			match String(Data.MEGAPROJECTS[i]["id"]):
				"port":   # a rocket on its pad
					polys.append(PackedVector2Array([Vector2(x - u * 0.5, base), Vector2(x - u * 0.5, base - u * 5.0), Vector2(x, base - u * 6.2), Vector2(x + u * 0.5, base - u * 5.0), Vector2(x + u * 0.5, base)]))
					polys.append(UI.rect_poly(Rect2(x - u * 1.4, base - u * 0.6, u * 2.8, u * 0.6)))
				"sea":   # a dome on the water
					var dome := PackedVector2Array()
					for k in 13:
						var a := PI + PI * float(k) / 12.0
						dome.append(Vector2(x + cos(a) * u * 2.2, base - u * 0.4 + sin(a) * u * 2.2))
					polys.append(dome)
					polys.append(UI.rect_poly(Rect2(x - u * 2.6, base - u * 0.4, u * 5.2, u * 0.4)))
				"rail":   # two pylons and the deck
					polys.append(UI.rect_poly(Rect2(x - u * 1.8, base - u * 4.2, u * 0.4, u * 4.2)))
					polys.append(UI.rect_poly(Rect2(x + u * 1.4, base - u * 4.2, u * 0.4, u * 4.2)))
					polys.append(UI.rect_poly(Rect2(x - u * 2.6, base - u * 3.4, u * 5.2, u * 0.35)))
				"fusion":   # a cooling tower
					polys.append(PackedVector2Array([Vector2(x - u * 1.6, base), Vector2(x - u * 0.9, base - u * 3.6), Vector2(x + u * 0.9, base - u * 3.6), Vector2(x + u * 1.6, base)]))
				_:   # the Moon Mine's dish on a mast
					polys.append(UI.rect_poly(Rect2(x - u * 0.2, base - u * 4.0, u * 0.4, u * 4.0)))
					polys.append(PackedVector2Array([Vector2(x - u * 1.4, base - u * 5.0), Vector2(x + u * 1.4, base - u * 5.0), Vector2(x, base - u * 3.8)]))
			for poly in polys:
				Art._fill(self, poly, clip, col)

	# Each kind of company has its own building: [width, height] as shares of
	# one plot (wide and low for a shop or a stadium, slim and tall for TV or
	# IT), with its own roof in _roof().
	const SHAPES := {
		"shop": [1.3, 0.6], "van": [1.3, 0.5], "taxi": [1.0, 0.8], "ship": [1.4, 0.6],
		"factory": [1.4, 0.62], "crane": [1.0, 0.85], "dealer": [1.4, 0.5], "gym": [1.15, 0.75],
		"screen": [0.85, 1.35], "hotel": [1.0, 1.3], "mast": [0.8, 1.0], "bank": [1.25, 0.95],
		"stadium": [1.6, 0.48], "mine": [1.0, 0.7], "rig": [1.1, 0.6], "plane": [0.9, 0.9],
		"rocket": [0.8, 0.85], "fusion": [1.3, 0.8], "orbital": [1.0, 1.1], "gaming": [1.15, 1.05],
	}

	func _skyline(w: float, h: float, clip: PackedVector2Array, mine: Array) -> void:
		## Your city (1.3; redrawn 1.10.x): one building for each company you
		## own, in the gaps either side of the tower. Each kind has its own
		## shape and roof (a mast for TV, a dome for the bank, a crane for
		## construction), grows taller with its stage and lights whole floors as
		## it grows, never scattered dots. The most grown stand in front; when
		## the front is full a lighter row stands behind. Drawn once (the sky
		## only redraws when a company opens or grows).
		if mine.is_empty():
			return
		mine.sort_custom(func(a, b): return int(a[2]) > int(b[2]) if int(a[2]) != int(b[2]) else String(a[0]) < String(b[0]))
		var base := h - 10.0   # the street
		var zones: Array = [[4.0, w * 0.26], [w * 0.70, w * 0.85]]
		var card := get_parent()
		if card is TowerCard:
			var gg: Dictionary = card._geo()
			var tx: float = gg["tx"]
			var tw: float = gg["tw"]
			var left_end: float = tx - tw * (0.62 if int(card.tier) >= 1 else 0.0) - 4.0
			zones = [[6.0, maxf(40.0, left_end)], [tx + tw * 1.24, w * 0.85]]
		if w >= 480.0:
			# A wide card keeps its pylon clear: the city stands either side of it.
			var pl := w * 0.13 - h * 0.09
			var pr := w * 0.13 + h * 0.09
			var l_end: float = zones[0][1]
			zones = [[6.0, pl], [pr, l_end], zones[1]]
		var plot := clampf(h * 0.068, 24.0, 44.0) if w >= 480.0 else clampf(h * 0.05, 18.0, 24.0)
		var gap := plot * 0.3
		# Rows of [zone, [items]]: fill the front first, then the row behind.
		var rows: Array = [[], []]
		var free: Array = [[], []]
		for row in 2:
			for z in zones:
				rows[row].append([])
				free[row].append(maxf(0.0, float(z[1]) - float(z[0])))
		for item in mine:
			var sh: Array = SHAPES.get(String(item[1]), [1.0, 1.0])
			var bw: float = plot * float(sh[0])
			var done := false
			for row in 2:
				var best := -1
				for zi in zones.size():
					var ratio: float = float(free[row][zi]) / maxf(1.0, float(zones[zi][1]) - float(zones[zi][0]))
					if float(free[row][zi]) >= bw + gap and (best < 0 or ratio > float(free[row][best]) / maxf(1.0, float(zones[best][1]) - float(zones[best][0]))):
						best = zi
				if best >= 0:
					free[row][best] = float(free[row][best]) - bw - gap
					rows[row][best].append(item)
					done = true
					break
			if not done:
				break   # the plots are full: the rest wait for a bigger card
		var night := SkyTime.night() > 0.5
		for row in [1, 0]:   # the row behind first
			for zi in zones.size():
				var items: Array = rows[row][zi]
				if items.is_empty():
					continue
				var z0 := float(zones[zi][0])
				var zw := float(zones[zi][1]) - z0
				var total := 0.0
				for it in items:
					total += plot * float((SHAPES.get(String(it[1]), [1.0, 1.0]) as Array)[0])
				var sp := minf((zw - total) / float(items.size() + 1), plot * 1.2)
				var x := z0 + (zw - total - sp * float(items.size() - 1)) * 0.5
				if row == 1:
					x += plot * 0.5   # half a plot over, so it shows between the front row
				for it in items:
					var sh: Array = SHAPES.get(String(it[1]), [1.0, 1.0])
					var bw: float = plot * float(sh[0])
					_company(String(it[0]), String(it[1]), int(it[2]), Rect2(x, 0, bw, float(sh[1])), base, h, row, clip, night)   # size.y: the height share
					x += bw + sp
		# Haze in front so the tower stays the hero.
		Art._fill(self, UI.rect_poly(Rect2(0, base - h * 0.34, w, h * 0.34)), clip, Color(UI.HAZE, 0.05))

	func _company(bid: String, kind: String, stage: int, plot: Rect2, base: float, h: float, row: int, clip: PackedVector2Array, night: bool) -> void:
		## One company's building: its body, roof, a rim of sunlight on top and
		## a grid of windows whose lit floors sit together.
		var bw := plot.size.x
		var bh := h * (0.11 + 0.012 * float(stage)) * plot.size.y * (1.22 if row == 1 else 1.0)
		var r := Rect2(plot.position.x, base - bh, bw, bh)
		var body := UI.FAR.lerp(UI.SIDE, 0.6) if row == 0 else UI.HAZE.lerp(UI.FAR, 0.8)
		Art._fill(self, UI.rect_poly(r), clip, body)
		_roof(kind, r, clip, body)
		Art._fill(self, UI.rect_poly(Rect2(r.position.x, r.position.y, bw, 1.0)), clip, Color(UI.RED, 0.32 if row == 0 else 0.18))
		var cols := clampi(int(bw / 16.0), 2, 4)
		var ww := maxf(3.0, bw / float(cols) * 0.46)
		var wh := maxf(2.0, ww * 0.6)
		var pitch := maxf(7.0, wh * 2.6)
		var floors := int((bh - pitch * 1.4) / pitch)
		if floors <= 0:
			return
		var lit_n := clampi(1 + stage / 4, 1, maxi(1, floors / 2))   # one to three lit floors, never most of them
		var start := absi(hash(bid)) % maxi(1, floors - lit_n + 1)
		var dim := Color(UI.HAZE, 0.3 if row == 0 else 0.2)
		var lit := Color(UI.RED, (0.85 if night else 0.66) * (0.6 if row == 1 else 1.0))
		for f in floors:
			var wy := r.position.y + pitch * 0.9 + float(f) * pitch
			var on := f >= start and f < start + lit_n
			for c in cols:
				var wx := r.position.x + bw * (float(c) + 0.5) / float(cols) - ww * 0.5
				Art.quad(self, Rect2(wx, wy, ww, wh), lit if on else dim)
		if stage >= Data.MAX_STAGE and row == 0:
			Art.disc(self, Vector2(r.get_center().x, r.position.y - _roof_h(kind, bw) - 2.5), 1.8, UI.RED)   # a beacon on a gold company

	func _roof_h(kind: String, bw: float) -> float:
		## How far the roof rises above the body (for the gold beacon).
		match kind:
			"mast", "rocket", "crane": return bw * 1.1
			"bank", "fusion": return bw * 0.32
			"mine", "orbital", "plane": return bw * 0.6
			"screen", "hotel", "gaming": return bw * 0.3
		return 3.0

	func _roof(kind: String, r: Rect2, clip: PackedVector2Array, col: Color) -> void:
		var x0 := r.position.x
		var x1 := r.end.x
		var y := r.position.y
		var cx := r.get_center().x
		var bw := r.size.x
		var t := maxf(1.5, bw * 0.06)   # a thin member: masts, booms, legs
		var polys: Array = []
		match kind:
			"mast":   # TV: a tall mast with two cross arms
				polys.append(UI.rect_poly(Rect2(cx - t * 0.5, y - bw * 1.1, t, bw * 1.1)))
				polys.append(UI.rect_poly(Rect2(cx - bw * 0.22, y - bw * 0.75, bw * 0.44, t)))
				polys.append(UI.rect_poly(Rect2(cx - bw * 0.14, y - bw * 0.95, bw * 0.28, t)))
			"rocket":   # a slim rocket on the roof
				polys.append(PackedVector2Array([Vector2(cx - bw * 0.12, y), Vector2(cx - bw * 0.12, y - bw * 0.85), Vector2(cx, y - bw * 1.1), Vector2(cx + bw * 0.12, y - bw * 0.85), Vector2(cx + bw * 0.12, y)]))
			"bank", "fusion":   # a dome on a drum
				polys.append(UI.rect_poly(Rect2(cx - bw * 0.36, y - bw * 0.08, bw * 0.72, bw * 0.08)))
				var pts := PackedVector2Array()
				for k in 13:
					var a := PI + PI * float(k) / 12.0
					pts.append(Vector2(cx + cos(a) * bw * 0.3, y - bw * 0.07 + sin(a) * bw * 0.25))
				polys.append(pts)
			"stadium":   # floodlight masts at both ends
				for fx in [x0 + t, x1 - t * 2.0]:
					polys.append(UI.rect_poly(Rect2(fx, y - bw * 0.35, t, bw * 0.35)))
					polys.append(UI.rect_poly(Rect2(fx - t, y - bw * 0.38, t * 3.0, t * 1.4)))
			"factory", "shop":   # a sawtooth roof (and a chimney on the factory)
				for k in 3:
					var sx := x0 + bw * float(k) / 3.0
					polys.append(PackedVector2Array([Vector2(sx, y), Vector2(sx + bw / 3.0, y), Vector2(sx + bw / 3.0, y - bw * 0.16)]))
				if kind == "factory":
					polys.append(UI.rect_poly(Rect2(x1 - bw * 0.2, y - bw * 0.55, bw * 0.1, bw * 0.55)))
			"van", "ship":   # a pitched depot roof
				polys.append(PackedVector2Array([Vector2(x0, y), Vector2(cx, y - bw * 0.16), Vector2(x1, y)]))
			"crane":   # a tower crane: mast, jib and counterweight
				polys.append(UI.rect_poly(Rect2(x0 + bw * 0.7, y - bw * 1.1, t, bw * 1.1)))
				polys.append(UI.rect_poly(Rect2(x0 - bw * 0.25, y - bw * 1.1, bw * 1.35, t)))
				polys.append(UI.rect_poly(Rect2(x1 - bw * 0.05, y - bw * 1.1 + t, bw * 0.15, t * 2.0)))
			"hotel", "gaming", "screen":   # a crown: a narrower top storey
				polys.append(UI.rect_poly(Rect2(x0 + bw * 0.15, y - bw * 0.3, bw * 0.7, bw * 0.3)))
				if kind == "gaming":
					polys.append(UI.rect_poly(Rect2(x0 + bw * 0.3, y - bw * 0.5, bw * 0.4, bw * 0.2)))
			"mine":   # a headframe
				polys.append(PackedVector2Array([Vector2(cx - bw * 0.3, y), Vector2(cx - t * 0.5, y - bw * 0.6), Vector2(cx + t * 0.5, y - bw * 0.6), Vector2(cx - bw * 0.3 + t * 1.5, y)]))
				polys.append(UI.rect_poly(Rect2(cx - t * 0.5, y - bw * 0.6, t, bw * 0.6)))
				Art.disc(self, Vector2(cx, y - bw * 0.6), bw * 0.1, col)
			"rig":   # a tank and a flare stack
				polys.append(UI.rect_poly(Rect2(x0 + bw * 0.1, y - bw * 0.22, bw * 0.4, bw * 0.22)))
				polys.append(UI.rect_poly(Rect2(x1 - bw * 0.25, y - bw * 0.75, t, bw * 0.75)))
			"plane", "orbital":   # a control tower cab, or a dish
				polys.append(UI.rect_poly(Rect2(cx - t * 0.6, y - bw * 0.45, t * 1.2, bw * 0.45)))
				if kind == "plane":
					polys.append(PackedVector2Array([Vector2(cx - bw * 0.3, y - bw * 0.45), Vector2(cx + bw * 0.3, y - bw * 0.45), Vector2(cx + bw * 0.22, y - bw * 0.6), Vector2(cx - bw * 0.22, y - bw * 0.6)]))
				else:
					polys.append(PackedVector2Array([Vector2(cx - bw * 0.4, y - bw * 0.62), Vector2(cx + bw * 0.4, y - bw * 0.62), Vector2(cx, y - bw * 0.38)]))
			_:   # taxi, dealer, gym: a parapet with a plant box
				polys.append(UI.rect_poly(Rect2(x0 - 1.0, y - t, bw + 2.0, t)))
				polys.append(UI.rect_poly(Rect2(x0 + bw * 0.55, y - t - bw * 0.18, bw * 0.3, bw * 0.18)))
		for poly in polys:
			Art._fill(self, poly, clip, col)


class StreetLife extends Control:
	## A car drives along the street every so often, headlights on. Drawn at
	## 10 frames a second on its own layer and only while it is passing; still
	## with Less motion on. Never takes a tap.
	var _t := 0.0
	var _acc := 0.0
	const CYCLE := 14.0
	const DRIVE := 5.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or Game.reduce_motion:
			return
		_t += delta
		if fmod(_t, CYCLE) > DRIVE + 0.2:
			return   # nothing on the street: no redraws
		_acc += delta
		# Phones step the car at 10 frames a second to save the battery; a
		# computer moves it every frame (1.4).
		if _acc >= 0.1 or Kit.desktop:
			_acc = 0.0
			queue_redraw()

	func _draw() -> void:
		if Game.reduce_motion:
			return
		var p := fmod(_t, CYCLE) / DRIVE
		if p > 1.0:
			return
		var w := size.x
		var h := size.y
		var x := lerpf(w + 30.0, -60.0, p)   # right to left, towards the tower's foot
		var y := h - 10.0
		var a := clampf(minf(x - 20.0, w - 20.0 - x) / 24.0, 0.0, 1.0)
		if a <= 0.0:
			return
		var cw := 34.0
		var ch := 11.0
		draw_rect(Rect2(x - 24.0, y - 4.0, 24.0, 2.0), Color(UI.FLASH, 0.22 * a), true)   # light on the road ahead
		draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x, y - ch * 0.55), Vector2(x + cw * 0.22, y - ch), Vector2(x + cw * 0.7, y - ch), Vector2(x + cw, y - ch * 0.5), Vector2(x + cw, y)]), Color(UI.INK, a))
		draw_rect(Rect2(x + cw * 0.28, y - ch * 0.85, cw * 0.36, ch * 0.3), Color(UI.WINDOW, a), true)
		draw_rect(Rect2(x, y - ch * 0.45, 2.5, 2.0), Color(UI.FLASH, a), true)
		draw_rect(Rect2(x + cw - 2.0, y - ch * 0.45, 2.0, 2.0), Color(UI.RED, a), true)
		for wx in [x + cw * 0.22, x + cw * 0.78]:
			draw_circle(Vector2(wx, y), 3.5, Color(UI.INK, a))

