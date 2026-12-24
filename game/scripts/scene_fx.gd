class_name SceneFx
extends Control
## Computer only (1.4): living layers over the Earn tower and the big company
## pictures, at the screen's own frame rate. Effects level Normal or High (Kit
## fx_level) turns them on; Low, phones and tests without Kit never see them.
##
## BACK sits between the sky and the tower (show_behind_parent): light shafts
## from the sun, a breathing glow, flat cloud bars drifting across the sun and
## a flock of birds, moving a touch with the mouse (parallax). FRONT sits on
## top: traffic in two lanes, dust in the sunlight and sparks on taps.
##
## The host draws the still picture once; this layer only moves things over
## it. It asks the host for the sun with host.fx_sun() -> [centre, radius,
## colour, night 0..1, street y]. Nothing here names the Game or Kit autoloads
## (Art loads this class in tests that run before autoloads exist).

enum { BACK, FRONT }

# A picture narrower than this (a card in a grid of them, the Property
# section shows a dozen) moves at SMALL_FPS, not every frame: a dozen layers
# redrawn every frame cost the owner's PC a quarter of its frame rate (1.8).
const HERO_W := 420.0
const SMALL_FPS := 15.0
# The light shafts and the sun's glow sway and breathe slowly: their own layer
# redraws this often, not every frame (1.10.5; the steps are under a pixel).
const SLOW_FPS := 10.0

static var force_level := -2   # tests and renders: pin the effects level (-2 = read Kit)

var layer := BACK
var host: Control
var radius := 16.0
var traffic := true     # the host has a street along its foot
var sky_on_top := false:  # FRONT only: no BACK layer, so the light and birds go here
	set(v):
		sky_on_top = v
		if v:
			_add_slow()
var _t := 37.0          # starts mid-way, so the first frame already has life on it
var _level := -1
var _check := 0.0
var _mouse := Vector2.ZERO
var _sparks: Array = []   # [pos, vel, life, max_life, colour]
var _motes := PackedVector2Array()
var _sun: Array = []
var _sun_t := 0.0
var _acc := 0.0
var _slow: Control      # the shafts and the glow, behind this layer's own drawing
var _slow_acc := 0.0


func _init(h: Control = null, l := BACK, r := 16.0) -> void:
	host = h
	layer = l
	radius = r
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if l == BACK:
		show_behind_parent = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for i in 48:
		_motes.append(Vector2(rng.randf(), rng.randf()))
	resized.connect(_on_resized)
	if l == BACK or sky_on_top:
		_add_slow()


func _add_slow() -> void:
	if _slow != null:
		return
	_slow = Control.new()
	_slow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slow.show_behind_parent = true   # under the clouds and birds, as before
	_slow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slow.draw.connect(_slow_draw)
	add_child(_slow)


func _redraw() -> void:
	queue_redraw()
	if _slow != null:
		_slow.queue_redraw()


func _on_resized() -> void:
	_sun = []
	_redraw()


# ---- run-time look-ups (no autoload names at parse time) -------------------

static func _root_node(n: String) -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null(n)
	return null


static func desktop() -> bool:
	var k := _root_node("Kit")
	return k != null and bool(k.get("desktop"))


static func level() -> int:
	## -1 on a phone (or no Kit), else the effects level: 0 Low, 1 Normal, 2 High.
	var k := _root_node("Kit")
	if k == null or not bool(k.get("desktop")):
		return -1
	if force_level > -2:
		return force_level
	return int(k.call("fx_level"))


static func still() -> bool:
	## Less motion on: the layers stay, frozen.
	var g := _root_node("Game")
	return g != null and bool(g.get("reduce_motion"))


func on_screen() -> bool:
	if not is_visible_in_tree() or size.x < 20.0:
		return false
	return get_global_rect().intersects(get_viewport_rect())


# ---- per frame --------------------------------------------------------------

func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = 1.0
		var lv := level()
		if lv != _level:
			_level = lv
			_redraw()
	if _level < 1 or not on_screen():
		return
	_sun_t -= delta
	if _sun_t <= 0.0 or _sun.is_empty():
		_sun_t = 2.0
		var fresh: Array = host.call("fx_sun") if host != null and host.has_method("fx_sun") else []
		if fresh != _sun:
			_sun = fresh
			_redraw()
	if still():
		if not _sparks.is_empty():
			_sparks.clear()
			queue_redraw()
		return
	_t += delta
	# The mouse leads the parallax, eased so it glides.
	var m := get_local_mouse_position()
	var target := Vector2.ZERO
	if Rect2(Vector2.ZERO, size).has_point(m):
		target = (m / size - Vector2(0.5, 0.5)) * 2.0
	_mouse = _mouse.lerp(target, clampf(delta * 2.5, 0.0, 1.0))
	var alive: Array = []
	for s in _sparks:
		s[2] -= delta
		if s[2] > 0.0:
			s[1] += Vector2(0, 520.0) * delta
			s[1] *= 1.0 - 1.6 * delta
			s[0] += s[1] * delta
			alive.append(s)
	_sparks = alive
	_acc += delta
	if size.x >= HERO_W or _acc >= 1.0 / SMALL_FPS:
		_acc = 0.0
		queue_redraw()
	_slow_acc += delta
	if _slow != null and _slow_acc >= 1.0 / SLOW_FPS:
		_slow_acc = 0.0
		_slow.queue_redraw()


func burst(at: Vector2, big: bool) -> void:
	## Sparks off the tower: a few on a tap (High), a shower on a big tap.
	if _level < 1 or still() or layer != FRONT:
		return
	if not big and _level < 2:
		return
	var n := (26 if _level >= 2 else 16) if big else 5
	if _sparks.size() > 160:
		return
	for i in n:
		var a := randf_range(-PI * 0.95, -PI * 0.05)
		var sp := randf_range(140.0, 420.0 if big else 220.0)
		var life := randf_range(0.35, 0.8 if big else 0.45)
		var c := UI.FLASH if randf() < 0.45 else UI.RED
		_sparks.append([at, Vector2(cos(a), sin(a)) * sp, life, life, c])


# ---- drawing ----------------------------------------------------------------

func _ready_sun() -> bool:
	if _level < 1 or size.x < 100.0 or size.y < 60.0:
		return false
	if _sun.is_empty():
		_sun = host.call("fx_sun") if host != null and host.has_method("fx_sun") else []
	return _sun.size() >= 5


func _night() -> float:
	# Rain or fog dims the sun's light and the dust in it.
	var clear: float = float(_sun[6]) if _sun.size() > 6 else 1.0
	return 1.0 - (1.0 - float(_sun[3])) * clear


func _slow_draw() -> void:
	## The slow layer: light shafts and the glow (drawn first, as before).
	if _ready_sun():
		_shafts(_slow, _sun[0], _sun[1], _sun[2], _night())


func _draw() -> void:
	if not _ready_sun():
		return
	var sc: Vector2 = _sun[0]
	var sr: float = _sun[1]
	var night := _night()
	var street: float = _sun[4]
	if layer == BACK:
		_clouds(sc, sr, night)
		_birds(night, 1.0)
	else:
		if sky_on_top:
			# A picture with no back layer: the light and the birds go on top
			# (the shafts on the slow layer, under these).
			_clouds(sc, sr, night, 0.32)
			_birds(night, 0.8)
		_motes_draw(sc, sr, night)
		if traffic:
			_traffic(street, night, float(_sun[5]) if _sun.size() > 5 else 1.0)
		_sparks_draw()


func _clip_poly() -> PackedVector2Array:
	return UI.rounded_rect_poly(Rect2(Vector2.ZERO, size), radius)


func _shafts(ci: CanvasItem, sc: Vector2, sr: float, scol: Color, night: float) -> void:
	## Long faint rays fanning out from the sun, swaying slowly; and a glow
	## that breathes. Gone at night.
	var day := 1.0 - night
	if day <= 0.05:
		return
	var clip := _clip_poly()
	var n := 7 if _level >= 2 else 5
	var reach := size.length() * 1.1
	for i in n:
		var base := PI * 0.55 + PI * 0.9 * float(i) / float(n - 1)
		var a := base + sin(_t * 0.07 + float(i) * 1.7) * 0.06
		var half := 0.025 + 0.012 * sin(_t * 0.11 + float(i))
		var p0 := sc + Vector2(cos(a), sin(a)) * sr * 0.95
		var p1 := sc + Vector2(cos(a - half), sin(a - half)) * reach
		var p2 := sc + Vector2(cos(a + half), sin(a + half)) * reach
		var alpha := (0.035 + 0.02 * (0.5 + 0.5 * sin(_t * 0.3 + float(i) * 2.3))) * day
		for piece in Geometry2D.intersect_polygons(PackedVector2Array([p0, p1, p2]), clip):
			if piece.size() >= 3:
				Art.tri(ci, piece, Color(UI.FLASH.lerp(scol, 0.5), alpha))   # a clipped piece can be a sliver: Art.tri skips it
	if sky_on_top:
		return   # over a finished picture the glow would tint what stands in front of the sun
	var breath := 0.5 + 0.5 * sin(_t * 0.6)
	for k in 3:
		var rr := sr * (1.04 + 0.07 * float(k) + 0.03 * breath)
		ci.draw_circle(sc, rr, Color(scol, (0.05 - 0.013 * float(k)) * day), true, -1.0, true)


func _clouds(sc: Vector2, sr: float, night: float, alpha_k := 1.0) -> void:
	## Banks of flat cloud bars, the old poster look: they cross the sun as
	## teal stripes, with a lit top edge where they cross the sky. Three
	## depths, each drifting at its own pace and sliding with the mouse
	## (parallax).
	var n := 4 if _level >= 2 else 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	# Darkened at night like the sky behind them (SkyTime.shade).
	var body := Color(UI.SKY.lerp(UI.INK, 0.42 * night), (0.72 - 0.2 * night) * alpha_k)
	var edge := Color(UI.HAZE.lerp(UI.INK, 0.42 * night), (0.55 - 0.25 * night) * alpha_k)
	for i in n:
		var depth := 0.5 + 0.25 * float(i % 3)
		var bw := size.x * rng.randf_range(0.2, 0.34) * depth
		var th := maxf(3.0, size.y * 0.026 * depth)
		var y := clampf(sc.y + sr * rng.randf_range(-0.7, 0.6), size.y * 0.08, size.y * 0.62)
		var span := size.x + bw * 1.6 + 40.0
		var speed := 3.0 + 6.0 * depth
		var x := fmod(rng.randf() * span + _t * speed, span) - bw * 1.3 - 20.0
		x += _mouse.x * 16.0 * depth
		var my := _mouse.y * 5.0 * depth
		var bars: int = 3 if depth > 0.6 else 2
		for b in bars:
			var w := bw * (1.0 - 0.3 * float(b))
			var bx := x + bw * (0.1 * float(b) + (0.22 if b == 1 else 0.0))
			var by := y + float(b) * th * 1.9
			_streak(Rect2(bx, by - 1.0 + my, w, th), by - 1.0, edge)
			_streak(Rect2(bx, by + my, w, th), by, body)


func _streak(r: Rect2, ph: float, c: Color) -> void:
	## One flat cloud: a level base, a soft hump on top, long tapering ends.
	## Its shape (ph: the hump's phase, its height before the mouse moved it)
	## is made once and moved (FxMesh).
	if r.end.x < 0.0 or r.position.x > size.x:
		return
	var key := "cl%.2f|%.2f|%.2f" % [r.size.x, r.size.y, ph]
	var m := FxMesh.cached(key)
	if not FxMesh.has(key):
		var pts := PackedVector2Array()
		var n := 14
		for i in n + 1:
			var t := float(i) / float(n)
			var hump := pow(sin(PI * t), 0.6) * (0.75 + 0.25 * sin(t * 9.0 + ph))
			pts.append(Vector2(r.size.x * t, r.size.y - r.size.y * hump))
		pts.append(Vector2(r.size.x * 0.96, r.size.y))
		pts.append(Vector2(r.size.x * 0.04, r.size.y))
		m = FxMesh.poly(key, pts)
	FxMesh.at(self, m, r.position, c)


func _birds(night: float, scale_k: float) -> void:
	## A small flock in a loose V crosses now and then (14 s of every 40),
	## high in the sky, wings beating out of step. Nothing in between: lone
	## birds hanging still read as stray marks (1.10.x).
	var cyc := 40.0
	var p := fmod(_t + 30.0, cyc) / 14.0   # the first one comes some 13 s in
	if p > 1.0:
		return
	var ink := Color(UI.INK, 0.75 - 0.3 * night)
	var n := 7 if _level >= 2 else 5
	var lead := Vector2(lerpf(-60.0, size.x + 90.0, p), size.y * 0.16 + sin(_t * 0.4) * size.y * 0.015)
	lead += _mouse * Vector2(10.0, 4.0)
	for i in n:
		var row := (i + 1) / 2
		var side := -1.0 if i % 2 == 1 else 1.0
		var at := lead + Vector2(-row * 11.0, side * row * 5.5) * scale_k
		_bird(at, (2.4 - 0.1 * float(row)) * scale_k, _t * 7.0 + float(i) * 1.3, ink)


func _bird(at: Vector2, s: float, phase: float, c: Color) -> void:
	if at.x < -10.0 or at.x > size.x + 10.0:
		return
	# The wing beat in 32 steps, each shape made once (FxMesh).
	var f := int(posmod(phase, TAU) / TAU * 32.0) % 32
	var key := "bd%.3f|%d" % [s, f]
	var m := FxMesh.cached(key)
	if not FxMesh.has(key):
		var flap := sin(float(f) / 32.0 * TAU) * 0.8
		m = FxMesh.line(key, PackedVector2Array([Vector2(-s * 1.6, -s * flap), Vector2(-s * 0.4, s * 0.15), Vector2.ZERO, Vector2(s * 0.4, s * 0.15), Vector2(s * 1.6, -s * flap)]), 1.4)
	FxMesh.at(self, m, at, c)


func _motes_draw(sc: Vector2, sr: float, night: float) -> void:
	## Dust in the sunlight: slow specks rising and twinkling near the sun.
	var n := 44 if _level >= 2 else 20
	if size.y < 300.0:
		n = n / 3
	var day := 1.0 - 0.7 * night
	for i in mini(n, _motes.size()):
		var m := _motes[i]
		var x := fmod(m.x * size.x + sin(_t * 0.2 + float(i)) * 12.0 + _mouse.x * 8.0, size.x)
		var y := fmod(m.y * size.y - _t * (4.0 + float(i % 5) * 2.0) + size.y * 10.0, size.y)
		var near := clampf(1.0 - Vector2(x, y).distance_to(sc) / (sr * 2.4), 0.0, 1.0)
		var a := (0.08 + 0.5 * near) * (0.5 + 0.5 * sin(_t * 1.3 + float(i) * 2.1)) * day
		if a < 0.03 or x < radius * 0.5 or x > size.x - radius * 0.5:
			continue
		FxMesh.at(self, FxMesh.circle((1.1 + float(i % 3) * 0.35) * (1.0 if size.y >= 300.0 else 0.6)), Vector2(x, y), Color(UI.FLASH, a))


func _traffic(street: float, night: float, scale_k := 1.0) -> void:
	## Two lanes: near cars right to left, far cars (smaller, darker) left to
	## right, a bus now and then on High. Each fades in at the card's edges.
	var lanes := [[street, -1.0, 1.0], [street - 4.0 * scale_k, 1.0, 0.72]]
	var count := 6 if _level >= 2 else 3
	for i in count:
		var lane: Array = lanes[i % 2]
		var k: float = float(lane[2]) * scale_k
		var speed := (70.0 + 23.0 * float(i % 3)) * k
		var span := size.x + 260.0
		var off := float(i) * span / float(count) * 1.37
		var d := fmod(_t * speed + off, span) - 120.0
		var x: float = d if float(lane[1]) > 0.0 else size.x - d
		var bus := _level >= 2 and i == 3
		_car(x, float(lane[0]), float(lane[1]), k, bus, night)


func _car(x: float, y: float, dir: float, k: float, bus: bool, night: float) -> void:
	var cw := (60.0 if bus else 34.0) * k
	var ch := (18.0 if bus else 11.0) * k
	var x0 := x - cw * 0.5
	var edge := radius + 8.0
	var a := clampf(minf(x0 - edge, size.x - edge - x0 - cw) / 24.0, 0.0, 1.0)
	if a <= 0.0:
		return
	var far := float(dir > 0.0)
	var body := Color(UI.INK.lerp(UI.SIDE, 0.6 * far), a)
	var front := x0 + cw if dir > 0.0 else x0
	var back := x0 if dir > 0.0 else x0 + cw
	# The headlights' throw on the road ahead.
	# Night in quarter steps: at dusk night creeps up every frame, and a
	# smooth beam length made a new shape each frame (the shape cache grew).
	var beam := 46.0 * k * (1.0 + snappedf(night, 0.25))
	var tip := front + beam * dir
	var bk := "bm%.3f|%.2f|%.2f" % [ch, beam * dir, tip - front]
	var bm := FxMesh.cached(bk)
	if not FxMesh.has(bk):
		bm = FxMesh.poly(bk, PackedVector2Array([Vector2(0.0, -ch * 0.5), Vector2(tip - front, -ch * 0.15), Vector2(tip - front, 0.0), Vector2(0.0, -ch * 0.3)]))
	FxMesh.at(self, bm, Vector2(front, y), Color(UI.FLASH, (0.14 + 0.14 * night) * a))
	if bus:
		draw_rect(Rect2(x0, y - ch, cw, ch), body, true)
		var wx := x0 + 4.0
		while wx < x0 + cw - 8.0:
			draw_rect(Rect2(wx, y - ch * 0.82, cw * 0.09, ch * 0.34), Color(UI.FLASH, (0.35 + 0.3 * night) * a), true)
			wx += cw * 0.13
	else:
		var ck := "car%.3f|%.3f|%d" % [cw, ch, int(dir)]
		var cm := FxMesh.cached(ck)
		if not FxMesh.has(ck):
			var pts := PackedVector2Array()
			for q in [[0.0, 1.0], [0.0, 0.5], [0.22, 0.0], [0.7, 0.0], [1.0, 0.45], [1.0, 1.0]]:
				var fx: float = q[0] if dir > 0.0 else 1.0 - q[0]
				pts.append(Vector2(cw * fx, -ch + ch * float(q[1])))
			cm = FxMesh.poly(ck, pts)
		FxMesh.at(self, cm, Vector2(x0, y), body)
		draw_rect(Rect2(x0 + cw * (0.28 if dir > 0.0 else 0.36), y - ch * 0.85, cw * 0.36, ch * 0.3), Color(UI.WINDOW, a), true)
	draw_rect(Rect2(front - (2.5 if dir > 0.0 else 0.0), y - ch * 0.45, 2.5, 2.0), Color(UI.FLASH, a), true)
	draw_rect(Rect2(back - (0.0 if dir > 0.0 else 2.0), y - ch * 0.45, 2.0, 2.0), Color(UI.RED, a), true)
	for wf in [0.2, 0.8]:
		FxMesh.at(self, FxMesh.circle(3.5 * k), Vector2(x0 + cw * wf, y), Color(UI.INK, a))


func _sparks_draw() -> void:
	for s in _sparks:
		var life: float = s[2] / s[3]
		var p: Vector2 = s[0]
		var v: Vector2 = s[1]
		draw_line(p, p - v * 0.03, Color(s[4], life), 2.0, true)
