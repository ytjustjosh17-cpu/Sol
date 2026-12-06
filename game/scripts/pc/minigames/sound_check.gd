extends MiniGame
## Sound check: hold anywhere (or Space) to turn the mic up, let go to let it
## fall. Keep the meter in the green; at the top it peaks (amber), which is
## lost sound. The voice gets louder and softer, so the rise speed changes.
## Scoring starts when the meter first reaches the green (or after a short
## while), and is how long it stayed there.

const MID := 0.66           # the green zone's middle
const ZONE := 0.1           # half its width (calm: 40% wider)
const FALL_Z := 0.08        # marks fall to nothing this far outside it
const PEAK := 0.97          # at or over this: peaking, no marks
const DROP := 0.5           # fall speed when let go (calm: 60%)
const START_GRACE := 2.5    # seconds before scoring starts anyway (calm: longer)

var level := 0.0
var holding := false
var peaking := false
var q_now := 0.0
var scoring := false
var _a := Vector2.ZERO
var _sum := 0.0
var _n := 0.0
var _key_down := false


func _init() -> void:
	super()
	id = "sound"
	hint = "Hold the mouse or Space. Keep it green" if Kit.desktop else "Hold. Keep it in the green"
	how = "%s to turn the mic up, let go to let it fall. Keep the needle in the green, off the amber." % ("Hold the mouse button or Space" if Kit.desktop else "Hold anywhere")
	hint_icon = "speaker-high"
	uses_key = true
	play_len = 24.0


func _reset() -> void:
	level = 0.0
	holding = false
	_key_down = false
	peaking = false
	scoring = false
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


func _step(dt: float) -> void:
	var on := holding or _key_down
	level = clampf(level + (rise() if on else -DROP * spd) * dt, 0.0, 1.0)
	peaking = level >= PEAK
	q_now = 0.0 if peaking else q_band(absf(level - MID), half_zone(), FALL_Z)
	if not scoring and (absf(level - MID) <= half_zone() or pt >= START_GRACE / spd):
		scoring = true
	if scoring:
		_sum += q_now * dt
		_n += dt


func _quality() -> float:
	return _sum / maxf(0.001, _n) if _n > 0.0 else 0.0


func _press(_p: Vector2) -> void:
	holding = true


func _release(_p: Vector2) -> void:
	holding = false


func _key(down_now: bool) -> void:
	_key_down = down_now


func _split(area: Rect2) -> Array:
	var h := 104.0
	return [Rect2(area.position, Vector2(area.size.x, area.size.y - h - 8.0)), Rect2(area.position.x, area.end.y - h, area.size.x, h)]


func hold_rect() -> Rect2:
	## The big round button (the whole game takes the hold; this is where it shows).
	var d := minf(96.0, ctrl_rect.size.y - 8.0)
	return Rect2(ctrl_rect.get_center() - Vector2(d, d) * 0.5, Vector2(d, d))


func tap_targets() -> Array:
	return [hold_rect()]


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.SKY)
	var on := (holding or _key_down) and playing()
	# The voice: a row of bars that grow with the level.
	var n := 32
	var wave_w := minf(r.size.x - 40.0, 520.0)
	var cx := r.get_center().x
	var wy := r.position.y + r.size.y * 0.34
	var amp := minf(r.size.y * 0.2, 90.0)
	var bw := wave_w / n
	for i in n:
		var k := float(i) / (n - 1)
		var shape := 0.35 + 0.65 * sin(k * PI)
		var jit := 0.6 + 0.4 * absf(sin(i * 1.7 + (0.0 if reduced else pt * 9.0)))
		var h := maxf(2.0, amp * level * shape * jit)
		var x := cx - wave_w * 0.5 + i * bw
		cv.draw_rect(Rect2(x + 1.0, wy - h, bw - 3.0, h * 2.0), Color(UI.TEXT, 0.25 + 0.5 * level))
	# The meter: segments lit to the level; the green zone; the amber peak.
	var segs := 24
	var mw := minf(r.size.x - 40.0, 560.0)
	var mh := 44.0
	var my := minf(r.position.y + r.size.y * 0.66, r.end.y - mh - 24.0)
	var mx := cx - mw * 0.5
	var sw := mw / segs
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
		cv.draw_rect(Rect2(mx + i * sw + 1.0, my, sw - 3.0, mh), col)
	# Brackets over and under the green part (a shape, not just colour),
	# and an outline round it.
	var zx0 := mx + lo * mw
	var zx1 := mx + hi * mw
	cv.draw_rect(Rect2(zx0 - 2.0, my - 3.0, zx1 - zx0 + 2.0, mh + 6.0), UI.UP, false, 2.0)
	for yy in [my - 8.0, my + mh + 8.0]:
		cv.draw_line(Vector2(zx0, yy), Vector2(zx1, yy), UI.UP, 2.0)
		var d := 5.0 if yy < my else -5.0
		cv.draw_line(Vector2(zx0, yy), Vector2(zx0, yy + d), UI.UP, 2.0)
		cv.draw_line(Vector2(zx1, yy), Vector2(zx1, yy + d), UI.UP, 2.0)
	# Peaking: the meter's frame flashes amber.
	if peaking and playing():
		rrect_line(cv, Rect2(mx - 6.0, my - 6.0, mw + 12.0, mh + 12.0), 6.0, UI.WARN, 2.0)
	# The needle.
	var nx := mx + level * mw
	cv.draw_line(Vector2(nx, my - 14.0), Vector2(nx, my + mh + 14.0), UI.TEXT if on or level > 0.0 else UI.SUB, 3.0)


func _draw_ctrl(cv: Control, _r: Rect2) -> void:
	var b := hold_rect()
	b.position -= ctrl_rect.position
	var on := (holding or _key_down) and playing()
	var c := b.get_center()
	var rad := b.size.x * 0.5
	if on:
		cv.draw_circle(c, rad, UI.TEXT)
	else:
		cv.draw_circle(c, rad, UI.PANEL)
		cv.draw_arc(c, rad - 1.0, 0.0, TAU, 48, Color(UI.TEXT, 0.6), 2.0, true)
	var ic := Icon.texture("speaker-high", on)
	if ic:
		var s := rad * 0.8
		cv.draw_texture_rect(ic, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, UI.INK if on else UI.TEXT)
