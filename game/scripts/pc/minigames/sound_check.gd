extends MiniGame
## Sound check: a mixing desk. Hold anywhere (or Space) to bring the mic up,
## let go to let it fall. Keep the needle in the green; at the top it peaks
## (amber), which is lost sound. The voice gets louder and softer, so the
## rise speed changes, and half way the audience claps (the twist): for a
## few seconds the level climbs on its own, so you hold less. Scoring starts
## when the meter first reaches the green (or after a short while), and is
## how long it stayed there.

const MID := 0.66           # the green zone's middle
const ZONE := 0.1           # half its width (calm: 40% wider)
const FALL_Z := 0.08        # marks fall to nothing this far outside it
const PEAK := 0.97          # at or over this: peaking, no marks
const DROP := 0.5           # fall speed when let go (calm: 60%)
const START_GRACE := 2.5    # seconds before scoring starts anyway (calm: longer)
const CLAP_AT := 0.5        # the applause, this far through the round
const CLAP_S := 3.5         # and this long (calm: longer)
const CLAP_PUSH := 0.3      # how fast it lifts the level on its own (calm: 60%)

var level := 0.0
var holding := false
var peaking := false
var q_now := 0.0
var scoring := false
var clap := 0.0             # the applause now, 0..1
var _a := Vector2.ZERO
var _sum := 0.0
var _n := 0.0
var _key_down := false
var _told := false
var _peak_t := -10.0
var _vu := 0.0              # the VU needle (it lags the level a little)


func _init() -> void:
	super()
	id = "sound"
	hint = "Hold the mouse or Space. Keep it green" if Kit.desktop else "Hold. Keep it in the green"
	how = "%s to bring the mic up, let go to let it fall. Keep the needle in the green, off the amber. Watch for applause." % ("Hold the mouse button or Space" if Kit.desktop else "Hold anywhere")
	hint_icon = "speaker-high"
	uses_key = true
	key_hint = "Space:hold"


func _reset() -> void:
	level = 0.0
	_vu = 0.0
	holding = false
	_key_down = false
	peaking = false
	scoring = false
	clap = 0.0
	_told = false
	_peak_t = -10.0
	_sum = 0.0
	_n = 0.0
	q_now = 0.0
	_a = Vector2(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))


func rise() -> float:
	## How fast the meter climbs while held: the voice gets louder and softer.
	var tau := pt * spd
	return (0.62 + 0.3 * sin(tau * 0.8 + _a.x) + 0.12 * sin(tau * 2.1 + _a.y)) * spd


func half_zone() -> float:
	return ZONE * wide


func clap_now() -> float:
	## The applause: eases in and out over CLAP_S (calm: longer).
	var start := play_len * CLAP_AT
	var len := CLAP_S / spd
	var k := (pt - start) / len
	if k <= 0.0 or k >= 1.0:
		return 0.0
	return clampf(minf(k, 1.0 - k) * 5.0, 0.0, 1.0)


func _step(dt: float) -> void:
	var on := holding or _key_down
	if not _told and pt >= play_len * CLAP_AT - 0.6:
		_told = true
		announce("Applause: hold less")
	clap = clap_now()
	level = clampf(level + ((rise() if on else -DROP * spd) + CLAP_PUSH * spd * clap) * dt, 0.0, 1.0)
	_vu = lerpf(_vu, level, 1.0 - exp(-14.0 * dt)) if not reduced else level
	var was := peaking
	peaking = level >= PEAK
	if peaking and not was and pt - _peak_t > 0.8:
		_peak_t = pt
		pop("Peak", needle_point(), UI.WARN)
	q_now = 0.0 if peaking else q_band(absf(level - MID), half_zone(), FALL_Z)
	if not scoring and (absf(level - MID) <= half_zone() or pt >= START_GRACE / spd):
		scoring = true
	if scoring:
		_sum += q_now * dt
		_n += dt
		zone(q_now >= 0.999, dt, needle_point())


func _quality() -> float:
	return _sum / maxf(0.001, _n) if _n > 0.0 else 0.0


func _press(_p: Vector2) -> void:
	holding = true


func _release(_p: Vector2) -> void:
	holding = false


func _key(down_now: bool) -> void:
	_key_down = down_now


func _split(area: Rect2) -> Array:
	## The hold button under the desk; beside it when the game is wide and short.
	if area.size.x > area.size.y * 1.6:
		var w := 120.0
		return [Rect2(area.position, Vector2(area.size.x - w - 8.0, area.size.y)), Rect2(area.end.x - w, area.position.y, w, area.size.y)]
	var h := 104.0
	return [Rect2(area.position, Vector2(area.size.x, area.size.y - h - 8.0)), Rect2(area.position.x, area.end.y - h, area.size.x, h)]


func meter_px() -> float:
	## The bar meter's width in pixels (the whole 0..1).
	return (_parts(Rect2(Vector2.ZERO, stage_rect.size))[1] as Rect2).size.x


func hold_rect() -> Rect2:
	## The big round button (the whole game takes the hold; this is where it shows).
	var d := minf(96.0, minf(ctrl_rect.size.x, ctrl_rect.size.y) - 8.0)
	return Rect2(ctrl_rect.get_center() - Vector2(d, d) * 0.5, Vector2(d, d))


func tap_targets() -> Array:
	return [hold_rect()]


func _parts(r: Rect2) -> Array:
	## [VU dial box, bar meter, desk strip] in stage coords: the dial over
	## the bar, or beside it when the stage is short.
	var mh := 36.0
	var desk_h := clampf(r.size.y * 0.22, 56.0, 110.0)
	var desk := Rect2(r.position.x, r.end.y - desk_h, r.size.x, desk_h)
	var room_h := desk.position.y - r.position.y
	if room_h < 240.0 and r.size.x < 480.0:
		# Short and narrow (the smallest phone): no dial, the bar across.
		var w0 := minf(r.size.x - 40.0, 560.0)
		var bar0 := Rect2(r.get_center().x - w0 * 0.5, r.position.y + (room_h - mh) * 0.5, w0, mh)
		return [Rect2(r.position, Vector2.ZERO), bar0, desk]
	if room_h < 240.0:
		var dh := room_h - 24.0
		var dw := minf(dh * 1.7, r.size.x * 0.36)
		var dial := Rect2(r.position.x + 16.0, r.position.y + 12.0, dw, dw / 1.7)
		var bx := dial.end.x + 28.0
		var bw := minf(r.end.x - 20.0 - bx, 560.0)
		var bar := Rect2(bx, dial.get_center().y - mh * 0.5, bw, mh)
		return [dial, bar, desk]
	var mw := minf(r.size.x - 40.0, 560.0)
	var bar2 := Rect2(r.get_center().x - mw * 0.5, desk.position.y - mh - 28.0, mw, mh)
	var room := bar2.position.y - r.position.y - 24.0
	var dw2 := minf(minf(r.size.x - 40.0, room * 1.7), 420.0)
	var dial2 := Rect2(r.get_center().x - dw2 * 0.5, r.position.y + maxf(8.0, (room - dw2 / 1.7) * 0.5 + 8.0), dw2, dw2 / 1.7)
	return [dial2, bar2, desk]


func needle_point() -> Vector2:
	## The bar meter's needle, in game coords (pops show there).
	var b: Rect2 = _parts(Rect2(Vector2.ZERO, stage_rect.size))[1]
	return stage_rect.position + Vector2(b.position.x + level * b.size.x, b.position.y)


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.BG)
	var parts := _parts(r)
	_dial(cv, parts[0])
	_bar(cv, parts[1])
	_desk(cv, parts[2])


func _dial(cv: Control, d: Rect2) -> void:
	## The VU meter: a lit face, an arc with the green and amber bands, and a
	## needle on a pivot below the face.
	if d.size.y < 30.0:
		return
	rrect(cv, d, 10.0, UI.RAISED)
	var face := d.grow(-6.0)
	rrect(cv, face, 8.0, Color(UI.LAMP_WARM, 0.14 + (0.1 * clap if not reduced else 0.0)))
	rrect(cv, face, 8.0, Color(UI.WINDOW, 0.82))
	var piv := Vector2(face.get_center().x, face.end.y + face.size.y * 0.25)
	var rad := face.size.y * 0.95
	var a0 := -PI * 0.5 - 0.75
	var a1 := -PI * 0.5 + 0.75
	var ang := func(v: float) -> float: return lerpf(a0, a1, clampf(v, 0.0, 1.0))
	cv.draw_arc(piv, rad, a0, a1, 48, Color(UI.TEXT, 0.4), 2.0, true)
	cv.draw_arc(piv, rad - 5.0, ang.call(MID - half_zone()), ang.call(MID + half_zone()), 24, UI.UP, 8.0, true)
	cv.draw_arc(piv, rad - 5.0, ang.call(PEAK - 0.05), a1, 12, UI.WARN, 8.0, true)
	for i in 11:
		var a: float = ang.call(i / 10.0)
		var tall := 10.0 if i % 5 == 0 else 6.0
		cv.draw_line(piv + Vector2.from_angle(a) * (rad + 2.0), piv + Vector2.from_angle(a) * (rad + 2.0 + tall), Color(UI.TEXT, 0.5), 1.5)
	var fs := Kit.fs_caption()
	cv.draw_string(UI.SEMI, Vector2(face.position.x, face.end.y - 8.0), "VU", HORIZONTAL_ALIGNMENT_CENTER, face.size.x, fs, UI.SUB)
	var na: float = ang.call(_vu)
	var tip := piv + Vector2.from_angle(na) * (rad + 4.0)
	var from := piv + Vector2.from_angle(na) * (rad * 0.35)
	cv.draw_line(from, tip, Color(UI.WARN if peaking else UI.TEXT, 1.0), 2.5, true)
	# The face's lower edge hides the pivot.
	rrect_line(cv, d, 10.0, Color(UI.TEXT, 0.18), 1.5)


func _bar(cv: Control, b: Rect2) -> void:
	## The bar meter: segments lit to the level, the green zone (bracketed, a
	## shape and not just a colour), the amber peak and the needle.
	var on := (holding or _key_down) and playing()
	var segs := 24
	var sw := b.size.x / segs
	var lo := MID - half_zone()
	var hi := MID + half_zone()
	for i in segs:
		var a := (i + 0.5) / segs
		var lit := a <= level
		var col := UI.TRACK
		if a >= PEAK - 0.05:
			col = UI.WARN if lit else Color(UI.WARN, 0.25)
		elif a >= lo and a <= hi:
			col = UI.UP if lit else Color(UI.UP, 0.5)
		elif lit:
			col = UI.TEXT
		cv.draw_rect(Rect2(b.position.x + i * sw + 1.0, b.position.y, sw - 3.0, b.size.y), col)
	var zx0 := b.position.x + lo * b.size.x
	var zx1 := b.position.x + hi * b.size.x
	cv.draw_rect(Rect2(zx0 - 2.0, b.position.y - 3.0, zx1 - zx0 + 2.0, b.size.y + 6.0), UI.UP, false, 2.0)
	for yy in [b.position.y - 8.0, b.end.y + 8.0]:
		cv.draw_line(Vector2(zx0, yy), Vector2(zx1, yy), UI.UP, 2.0)
		var dd := 5.0 if yy < b.position.y else -5.0
		cv.draw_line(Vector2(zx0, yy), Vector2(zx0, yy + dd), UI.UP, 2.0)
		cv.draw_line(Vector2(zx1, yy), Vector2(zx1, yy + dd), UI.UP, 2.0)
	if peaking and playing():
		rrect_line(cv, b.grow(6.0), 6.0, UI.WARN, 2.0)
	var nx := b.position.x + level * b.size.x
	cv.draw_line(Vector2(nx, b.position.y - 14.0), Vector2(nx, b.end.y + 14.0), UI.TEXT if on or level > 0.0 else UI.SUB, 3.0)


func _desk(cv: Control, d: Rect2) -> void:
	## The desk: a row of channel strips, each a knob and a fader; the mic's
	## channel (the middle one) rides with the level, the crowd's lifts in
	## the applause.
	cv.draw_rect(d, UI.PANEL)
	cv.draw_line(d.position, Vector2(d.end.x, d.position.y), Color(UI.TEXT, 0.14), 1.0)
	var n := clampi(int(d.size.x / 46.0), 4, 12)
	var cw := d.size.x / n
	var mic := n / 2
	var crowd := mic + 1
	for i in n:
		var cx := d.position.x + cw * (i + 0.5)
		var kr := minf(7.0, cw * 0.18)
		var ky := d.position.y + 8.0 + kr
		cv.draw_circle(Vector2(cx, ky), kr, UI.RAISED)
		var ka := -PI * 0.5 + (i * 0.9 - 1.6)
		cv.draw_line(Vector2(cx, ky), Vector2(cx, ky) + Vector2.from_angle(ka) * kr, UI.SUB, 1.5)
		var lab := float(Kit.fs_caption()) + 6.0 if d.size.y >= 80.0 else 0.0   # room for the MIC and CROWD words under the faders
		var slot := Rect2(cx - 1.5, ky + kr + 8.0, 3.0, maxf(10.0, d.end.y - ky - kr - 12.0 - lab))
		cv.draw_rect(slot, UI.BG)
		var v := 0.35 + 0.1 * sin(i * 1.7)
		if i == mic:
			v = level
		elif i == crowd:
			v = 0.15 + 0.8 * clap
		var fy := slot.end.y - v * slot.size.y
		var cap := Rect2(cx - minf(9.0, cw * 0.3), fy - 4.0, minf(18.0, cw * 0.6), 8.0)
		rrect(cv, cap, 2.0, UI.TEXT if i == mic else UI.SUB)
		if d.size.y >= 80.0 and (i == mic or (i == crowd and cw >= 56.0)):   # the words only where they fit
			var fs := Kit.fs_caption()
			var word := "MIC" if i == mic else "CROWD"
			cv.draw_string(UI.SEMI, Vector2(cx - cw * 0.5, d.end.y - 5.0), word, HORIZONTAL_ALIGNMENT_CENTER, cw, fs, UI.SUB if i == mic else Color(UI.SUB, 0.5 + 0.5 * clap))


func _draw_ctrl(cv: Control, _r: Rect2) -> void:
	var b := hold_rect()
	b.position -= ctrl_rect.position
	var on := (holding or _key_down) and playing()
	var c := b.get_center()
	var rad := b.size.x * 0.5
	if on:
		cv.draw_circle(c, rad + (0.0 if reduced else 3.0), Color(UI.TEXT, 0.15))
		cv.draw_circle(c, rad, UI.TEXT)
	else:
		cv.draw_circle(c, rad, UI.PANEL)
		cv.draw_arc(c, rad - 1.0, 0.0, TAU, 48, Color(UI.TEXT, 0.6), 2.0, true)
	var ic := Icon.texture("speaker-high", on)
	if ic:
		var s := rad * 0.8
		cv.draw_texture_rect(ic, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, UI.INK if on else UI.TEXT)
