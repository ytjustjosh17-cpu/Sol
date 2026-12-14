class_name JackpotShow
extends Control
## The casino jackpot moment (1.11.x), over the whole window on a phone and a
## PC: the screen dims, the red sun swells and bursts (its cut opens into the
## Split sun, docs/DESIGN.md Logo) into gold rays, "JACKPOT" lands in display
## type, the amount counts up, and gold coins shower down. About 3.6 s; a tap,
## a click or a key skips it (and goes no further), and it frees itself.
## Less motion: a calm fade in and out of the sun mark, the word and the
## amount, no swell, rays or coins.
## One Control drawn in _draw from fixed arrays (no nodes per frame, no
## GPU particles), driven by ONE tween on its clock, so it redraws only while
## it plays. Every particle's place is worked out from the clock alone, so
## hold_at(t) can freeze any moment for a test or a screenshot.
##   JackpotShow.play(self, amount, title)        from a casino game
##   JackpotShow.debug_show(get_tree(), 1.0e9)     tests and shots

const LIFE := 3.6          # the whole show
const LIFE_CALM := 2.2     # Less motion
const FADE_IN := 0.3
const FADE_OUT := 0.5
const SWELL := 0.6         # the sun swells until it bursts
const SPLIT := 0.3         # the cut opening after the burst
const LAND := 0.72         # JACKPOT starts to land
const LAND_LEN := 0.34
const COUNT_AT := 1.0      # the amount starts counting
const COUNT_LEN := 1.5
const SKIP_LEN := 0.2      # a tap fades it out this fast
const DIM_A := 0.95        # how dark the game goes behind it
const RAYS := 24
const BURST_COINS := 26
const RAIN_COINS := 34
const SPARKS := 40
const GRAVITY := 1100.0
const DRAG := 1.5          # coins drift down at GRAVITY / DRAG
const SPARK_DRAG := 4.0
const SPARK_LIFE := 0.9
# Type: the word fits the width up to these; the amount is a named size.
const WORD_MAX := 96
const WORD_MAX_DESK := 132
const AMOUNT_FS := 44
const AMOUNT_FS_DESK := 64
const WORD := "JACKPOT"

var amount := 0.0
var game_title := ""
var _t := 0.0
var _out := 1.0            # the skip fade (1 = shown)
var _calm := false
var _held := false         # hold_at(): frozen, silent
var _leaving := false
var _burst_done := false
var _tw: Tween
# Particles: launch data only; places come from the clock (_at()).
var _o := PackedVector2Array()       # origin (a burst coin: offset from the sun)
var _v := PackedVector2Array()       # launch velocity
var _start := PackedFloat32Array()   # launch time
var _r := PackedFloat32Array()       # radius
var _ph := PackedFloat32Array()      # flip phase
var _spin := PackedFloat32Array()    # flip speed
var _kind := PackedByteArray()       # 0 burst coin, 1 rain coin, 2 spark


static func play(host: Node, value: float, title: String) -> JackpotShow:
	## The show over the whole window (on Kit's layer, above every page and
	## the bars), with its sound and buzz. The money is already paid.
	var s := JackpotShow.new(value, title)
	host.get_tree().root.get_node("Kit").add_child(s)
	Kit.haptic("success")
	Kit.sound("win_big")
	return s


static func debug_show(tree: SceneTree, value := 1.0e9, title := "Sun Forge") -> JackpotShow:
	## Tests and screenshots: the show as a jackpot would start it.
	return play(tree.root, value, title)


func _init(value := 0.0, title := "") -> void:
	amount = value
	game_title = title
	mouse_filter = Control.MOUSE_FILTER_STOP
	_calm = Motion.reduced()
	if not _calm:
		_make_particles()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tw = create_tween()
	_tw.tween_method(_set_t, 0.0, life(), life())
	_tw.tween_callback(queue_free)


func life() -> float:
	return LIFE_CALM if _calm else LIFE


func hold_at(t: float) -> void:
	## Freeze the show at t seconds (tests, screenshots). Silent; a tap still
	## skips it.
	_held = true
	_burst_done = true
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_set_t(clampf(t, 0.0, life()))


func skip() -> void:
	## A tap: a quick fade, then gone. The amount shows in full as it goes.
	if _leaving:
		return
	_leaving = true
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_t = maxf(_t, COUNT_AT + COUNT_LEN) if _t < life() - FADE_OUT else _t
	_tw = create_tween()
	_tw.tween_method(_set_out, _out, 0.0, SKIP_LEN)
	_tw.tween_callback(queue_free)


func _set_t(t: float) -> void:
	_t = t
	if not _burst_done and not _calm and t >= SWELL:
		_burst_done = true
		Kit.sound("coin")
	queue_redraw()


func _set_out(a: float) -> void:
	_out = a
	queue_redraw()


# ---- input: a tap, click or key skips, and stops here -----------------------

func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
		skip()
	accept_event()   # nothing under the show sees the tap (or its release)


func _input(e: InputEvent) -> void:
	# Keys (a PC's Space would spin again): any key skips, none reaches the game.
	var k := e as InputEventKey
	if k == null:
		return
	if k.pressed and not k.echo:
		skip()
	get_viewport().set_input_as_handled()


# ---- particles ---------------------------------------------------------------

func _make_particles() -> void:
	## A fixed set made once. Its own seeded generator: the same show every
	## time (and the shared one stays as tests left it).
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in BURST_COINS:
		var a := rng.randf_range(-PI * 0.96, -PI * 0.04) if i % 4 != 0 else rng.randf_range(0.15, PI - 0.15)
		_add(Vector2.ZERO, Vector2(cos(a), sin(a)) * rng.randf_range(420.0, 980.0), SWELL, rng.randf_range(7.0, 11.0), rng, 0)
	for i in RAIN_COINS:
		var x := rng.randf()   # a share of the width, placed when drawn
		_add(Vector2(x, 0.0), Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(120.0, 360.0)),
			0.85 + rng.randf_range(0.0, 1.5), rng.randf_range(6.0, 10.0), rng, 1)
	for i in SPARKS:
		var a := rng.randf() * TAU
		_add(Vector2.ZERO, Vector2(cos(a), sin(a)) * rng.randf_range(600.0, 1500.0), SWELL, rng.randf_range(1.2, 2.6), rng, 2)


func _add(o: Vector2, v: Vector2, at: float, r: float, rng: RandomNumberGenerator, kind: int) -> void:
	_o.append(o)
	_v.append(v)
	_start.append(at)
	_r.append(r)
	_ph.append(rng.randf() * TAU)
	_spin.append(rng.randf_range(5.0, 11.0) * (1.0 if rng.randf() < 0.5 else -1.0))
	_kind.append(kind)


static func _at(o: Vector2, v: Vector2, tau: float, k: float, g: float) -> Vector2:
	## Where a launched piece is after tau seconds, with gravity g and air
	## drag k (it drifts down at g / k): the clock alone sets it.
	var term := Vector2(0.0, g / k)
	return o + term * tau + (v - term) * (1.0 - exp(-k * tau)) / k


# ---- drawing -----------------------------------------------------------------

static func _ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 5.0)   # quint out, the game's arrival curve


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0 or h < 2.0:
		return
	var m := minf(w, h)
	var sc := clampf(m / 390.0, 0.8, 1.8)   # particles and rays grow with the window
	var fade := clampf(minf(_t / FADE_IN, (life() - _t) / FADE_OUT), 0.0, 1.0) * _out
	draw_rect(Rect2(Vector2.ZERO, size), Color(UI.BG, DIM_A * fade))

	# The stack: sun, JACKPOT, the amount, the game's name; centred a little high.
	var big := Kit.desktop
	var rad := clampf(m * 0.12, 30.0, 92.0)
	var wf: Font = UI.DISPLAY
	var wmax := float(WORD_MAX_DESK if big else WORD_MAX)
	var w100 := wf.get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
	var wfs := int(clampf(100.0 * w * 0.84 / maxf(w100, 1.0), float(UI.FS_TITLE), wmax))
	var afs: int = AMOUNT_FS_DESK if big else AMOUNT_FS
	var cap_w := wfs * 0.72      # Tanker's capitals stand about this tall
	var cap_a := afs * 0.72
	var sun_h := SunMark.TALL * rad
	var g1 := rad * 0.75
	var g2 := wfs * 0.36
	var g3 := afs * 0.5
	var total := sun_h + g1 + cap_w + g2 + cap_a + g3 + UI.FS_CAPTION
	var top := h * 0.47 - total * 0.5
	var sun_c := Vector2(w * 0.5, top + sun_h * 0.5)
	var word_y := top + sun_h + g1 + cap_w
	var amt_y := word_y + g2 + cap_a
	var cap_y := amt_y + g3 + UI.FS_CAPTION

	if _calm:
		SunMark.paint(self, sun_c, rad, true, Color(UI.RED, fade), Color(UI.TEXT, fade))
		_text(wf, WORD, wfs, word_y, Color(UI.GOLD, fade), 1.0)
		_amount(afs, amt_y, amount, fade, 1.0)
		_caption(cap_y, fade)
		return

	var after := _t - SWELL   # seconds since the burst (negative before)
	# Light: a soft gold bloom and turning rays from the sun after the burst.
	if after >= 0.0:
		var grow := _ease_out(after / 0.5)
		var reach := maxf(w, h) * 0.95 * grow
		for i in 5:
			var rr := rad * (1.6 + i * 0.9) * (0.6 + 0.4 * grow)
			draw_circle(sun_c, rr, Color(UI.GOLD, 0.035 * fade))
		var turn := _t * 0.12
		for i in RAYS:
			var a := TAU * float(i) / RAYS + turn
			var long := 1.0 if i % 2 == 0 else 0.62
			var half := 0.03 if i % 2 == 0 else 0.018
			var tip := reach * long
			var p1 := sun_c + Vector2(cos(a - half), sin(a - half)) * tip
			var p2 := sun_c + Vector2(cos(a + half), sin(a + half)) * tip
			var base := Color(UI.GOLD, 0.16 * fade)
			draw_polygon(PackedVector2Array([sun_c, p1, p2]),
				PackedColorArray([base, Color(UI.GOLD, 0.0), Color(UI.GOLD, 0.0)]))
		# The burst: a flash of warm light and two rings running out.
		var flash := clampf(1.0 - after / 0.3, 0.0, 1.0)
		if flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(UI.GOLD, 0.16 * flash * flash * fade))
		for k in 2:
			var rt := (after - k * 0.12) / 0.8
			if rt > 0.0 and rt < 1.0:
				var e := _ease_out(rt)
				var col := UI.TEXT if k == 0 else UI.GOLD
				draw_arc(sun_c, rad * 1.2 + m * 0.75 * e, 0.0, TAU, 96, Color(col, 0.55 * (1.0 - rt) * fade), maxf(1.0, 3.0 * (1.0 - rt)), true)

	# The sun: swells (whole disc), bursts, and its cut opens into the mark.
	if after < 0.0:
		var k := _ease_out(_t / SWELL)
		var r := rad * (0.15 + 1.07 * k) + rad * 0.03 * sin(_t * 40.0) * k   # a last tremble before it bursts
		draw_circle(sun_c, r, Color(UI.RED, fade))
	else:
		var k := _ease_out(after / SPLIT)
		var r := rad * lerpf(1.22, 1.0, k)
		_split_sun(sun_c, r, k, fade)

	# Sparks and coins (behind the words, so the amount always reads).
	_particles(sun_c, w, h, sc, fade)

	# JACKPOT lands: from big and faint to its size, on the arrival curve.
	var lt := (_t - LAND) / LAND_LEN
	if lt > 0.0:
		var e := _ease_out(lt)
		var s := lerpf(1.7, 1.0, e)
		_text(wf, WORD, wfs, word_y, Color(UI.GOLD, clampf(lt * 2.0, 0.0, 1.0) * fade), s)
		# A thin gold rule runs out from under the word as it lands.
		var rl := _ease_out((_t - LAND - LAND_LEN * 0.6) / 0.5)
		if rl > 0.0:
			var ww := wf.get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, wfs).x
			var half_w := ww * 0.5 * rl
			draw_rect(Rect2(w * 0.5 - half_w, word_y + wfs * 0.16, half_w * 2.0, maxf(2.0, wfs * 0.025)), Color(UI.GOLD, 0.7 * fade))
	# The amount counts up (one clock, quint out) and the game's name follows.
	var ct := (_t - COUNT_AT) / COUNT_LEN
	if ct > 0.0:
		var a := clampf((_t - COUNT_AT) / 0.25, 0.0, 1.0) * fade
		var land := clampf((_t - COUNT_AT - COUNT_LEN) / 0.3, 0.0, 1.0)
		var pop := 1.0 + 0.06 * sin(PI * land) if land > 0.0 and land < 1.0 else 1.0
		_amount(afs, amt_y, amount * _ease_out(ct), a, pop)
		_caption(cap_y, clampf((_t - COUNT_AT - 0.3) / 0.4, 0.0, 1.0) * fade)


func _split_sun(c: Vector2, r: float, k: float, a: float) -> void:
	## The disc cut on its horizon, the halves sliding apart as k goes 0 to 1;
	## at k = 1 it is exactly SunMark.paint().
	if k >= 1.0:
		SunMark.paint(self, c, r, true, Color(UI.RED, a), Color(UI.TEXT, a))
		return
	var dx := SunMark.SHIFT * r * k
	var hg := SunMark.gap(r) * k
	if hg > 0.3:
		draw_rect(Rect2(c.x - dx - r, c.y - hg, 2.0 * (dx + r), 2.0 * hg), Color(UI.TEXT, a * k))
	var col := Color(UI.RED, a)
	draw_colored_polygon(SunMark.half(c + Vector2(-dx, -hg), r, true), col)
	draw_colored_polygon(SunMark.half(c + Vector2(dx, hg), r, false), col)


func _particles(sun_c: Vector2, w: float, h: float, sc: float, fade: float) -> void:
	var dark := UI.GOLD.darkened(0.38)
	var ring := UI.GOLD.darkened(0.22)
	for i in _o.size():
		var tau := _t - _start[i]
		if tau <= 0.0:
			continue
		var kind := _kind[i]
		if kind == 2:
			if tau > SPARK_LIFE:
				continue
			var p := sun_c + _at(Vector2.ZERO, _v[i] * sc, tau, SPARK_DRAG, GRAVITY * 0.3 * sc)
			var sa := (1.0 - tau / SPARK_LIFE) * fade
			draw_circle(p, _r[i] * sc, Color(UI.TEXT if i % 3 else UI.GOLD, sa))
			continue
		var p: Vector2
		if kind == 0:
			p = sun_c + _at(Vector2.ZERO, _v[i] * sc, tau, DRAG, GRAVITY * sc)
		else:
			p = _at(Vector2(_o[i].x * w, -24.0 * sc), _v[i] * sc, tau, DRAG, GRAVITY * sc)
		var cr := _r[i] * sc
		if p.y > h + cr * 2.0 or p.x < -cr * 2.0 or p.x > w + cr * 2.0:
			continue
		# A coin turning in the air: squash its width by the flip, a darker
		# back, a pressed ring on the face and a small pale glint.
		var flip := cos(_ph[i] + _spin[i] * tau)
		var sx := maxf(absf(flip), 0.14)
		draw_set_transform(p, sin(_ph[i]) * 0.5, Vector2(sx, 1.0))
		if flip >= 0.0:
			draw_circle(Vector2.ZERO, cr, Color(UI.GOLD, fade))
			draw_arc(Vector2.ZERO, cr * 0.66, 0.0, TAU, 18, Color(ring, fade), maxf(1.0, cr * 0.16))
			draw_circle(Vector2(-cr * 0.34, -cr * 0.36), cr * 0.2, Color(UI.TEXT, 0.7 * fade * sx))
		else:
			draw_circle(Vector2.ZERO, cr, Color(dark, fade))
			draw_arc(Vector2.ZERO, cr * 0.66, 0.0, TAU, 18, Color(ring, 0.8 * fade), maxf(1.0, cr * 0.12))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _text(f: Font, s: String, fs: int, base_y: float, col: Color, scale_k: float) -> void:
	## A centred line on its baseline, scaled about its middle (the landing).
	if col.a <= 0.0:
		return
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var mid := Vector2(size.x * 0.5, base_y - fs * 0.36)
	draw_set_transform(mid, 0.0, Vector2(scale_k, scale_k))
	var at := Vector2(-tw * 0.5, base_y - mid.y)
	# A dark edge keeps it crisp over the rays and coins.
	draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(4, int(fs * 0.08)), Color(UI.BG, col.a * 0.85))
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _amount(fs: int, base_y: float, v: float, a: float, scale_k: float) -> void:
	var s := "+" + Game.money_short(v)
	_text(UI.caps_font(s), s, fs, base_y, Color(UI.TEXT, a), scale_k)


func _caption(base_y: float, a: float) -> void:
	if a <= 0.0 or game_title == "":
		return
	var s := game_title.to_upper()
	var f: Font = UI.SEMI
	var fs := UI.FS_CAPTION
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2((size.x - tw) * 0.5, base_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.sub(), a))
