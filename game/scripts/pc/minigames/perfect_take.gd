extends MiniGame
## Perfect take: five takes. A line runs along the bar; tap anywhere (or
## Space) while it is in the green zone. The middle of the zone is a perfect
## take, its edges a fair one; a take with no tap after a pass and a half is lost.
## Each take is a little faster. Tapping early (just after a take starts)
## does nothing, so tapping all the time wins nothing.

const TAKES := 5
const SPEED := 0.36         # bar widths a second (calm: 60%), +12% a take
const ZONE := 0.05          # half the zone's width (calm: 40% wider)
const GUARD := 0.25         # taps this soon after a take starts are ignored
const PAUSE := 0.9          # between takes

var k := 0                  # this take
var x := 0.0                # the line, 0..1 along the bar
var dir := 1.0
var z := 0.6                # the zone's middle
var results: Array = []     # 0..1 for each take done
var take_t := 0.0           # time in this take
var pause_t := -1.0         # >= 0 while showing a take's result
var _clap := 0.0            # the clapper's arm (1 open, 0 shut)


func _init() -> void:
	super()
	id = "take"
	hint = "Click or Space in the green" if Kit.desktop else "Tap in the green"
	hint_icon = "camera" if Kit.desktop else "hand-tap"
	how = "A line sweeps the bar. %s while it is in the green zone. Five takes." % MiniGame.tap_word()
	uses_key = true
	play_len = 60.0   # ends after five takes (calm, with no taps: about 33 s)


func _reset() -> void:
	k = 0
	results = []
	pause_t = -1.0
	_clap = 1.0
	_new_take()


func _new_take() -> void:
	x = 0.0
	dir = 1.0
	take_t = 0.0
	z = rng.randf_range(0.55, 0.94)


func speed() -> float:
	return SPEED * spd * (1.0 + 0.12 * k)


func half_zone() -> float:
	return ZONE * wide


func _step(dt: float) -> void:
	if not reduced:
		_clap = minf(1.0, _clap + dt * 6.0)
	if pause_t >= 0.0:
		pause_t += dt
		if pause_t >= PAUSE:
			pause_t = -1.0
			k += 1
			_clap = 1.0
			if k < TAKES:
				_new_take()
		return
	take_t += dt
	x += dir * speed() * dt
	if x >= 1.0:
		x = 2.0 - x
		dir = -1.0
	elif x <= 0.0:
		x = -x
		dir = 1.0
	if take_t >= 1.5 / speed():
		_judge(0.0)   # a pass and a half and no tap: the take is lost


func _over_now() -> bool:
	return k >= TAKES


func _progress() -> float:
	return float(k) / float(TAKES)


func _quality() -> float:
	var s := 0.0
	for r in results:
		s += float(r)
	return s / float(TAKES)


func take_score(at: float) -> float:
	## 1 in the middle half of the zone, 0.55 at its edge, nothing past 1.8x.
	var d := absf(at - z) / half_zone()
	if d <= 0.5:
		return 1.0
	if d <= 1.0:
		return 1.0 - 0.45 * (d - 0.5) / 0.5
	return maxf(0.0, 0.55 * (1.0 - (d - 1.0) / 0.8))


func _judge(s: float) -> void:
	results.append(s)
	pause_t = 0.0
	_clap = 0.0
	if s > 0.0:
		_sfx("tap")


func _tap() -> void:
	if pause_t >= 0.0 or k >= TAKES or take_t < GUARD:
		return
	_judge(take_score(x))


func _press(_p: Vector2) -> void:
	_tap()


func _key(down_now: bool) -> void:
	if down_now:
		_tap()


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.SKY)
	var u := minf(r.size.x, r.size.y)
	var c := r.get_center()
	# The clapperboard, which shuts on each tap.
	var bw := clampf(u * 0.42, 90.0, 200.0)
	var arm_top := bw * 0.14 + 12.0
	var block := arm_top + bw * 0.55 + 30.0 + 44.0 + 64.0
	var top := r.position.y + maxf(arm_top, (r.size.y - block) * 0.5 + arm_top)
	var body := Rect2(c.x - bw * 0.5, top, bw, bw * 0.55)
	rrect(cv, body, 6.0, UI.RAISED)
	for i in 3:
		cv.draw_line(body.position + Vector2(12, 14 + i * bw * 0.14), body.position + Vector2(bw - 12, 14 + i * bw * 0.14), Color(UI.SUB, 0.5), 2.0)
	var arm_h := bw * 0.14
	var ang := -0.38 * _clap
	var hinge := body.position
	cv.draw_set_transform(hinge, ang)
	var arm := Rect2(0, -arm_h - 2.0, bw, arm_h)
	rrect(cv, arm, 3.0, UI.TEXT)
	var stripe := bw / 6.0
	for i in 6:
		if i % 2 == 0:
			var sx := i * stripe
			cv.draw_colored_polygon(PackedVector2Array([Vector2(sx + 4, arm.position.y), Vector2(sx + stripe * 0.6 + 4, arm.position.y),
				Vector2(sx + 4 + stripe * 0.25, arm.end.y), Vector2(sx + 4 - stripe * 0.35, arm.end.y)]), UI.INK)
	cv.draw_set_transform(Vector2.ZERO)
	# Five takes: a ring each, filled by how good it was.
	var dots_y := body.end.y + 30.0
	var gap := 30.0
	for i in TAKES:
		var p := Vector2(c.x + (i - (TAKES - 1) * 0.5) * gap, dots_y)
		if i < results.size():
			var s: float = results[i]
			if s > 0.0:
				cv.draw_circle(p, 9.0, Color(UI.TEXT, 0.35 + 0.65 * s))
			else:
				cv.draw_arc(p, 8.0, 0.0, TAU, 24, UI.DIM, 2.0, true)
				cv.draw_line(p + Vector2(-4, 0), p + Vector2(4, 0), UI.DIM, 2.0)
		else:
			cv.draw_arc(p, 8.0, 0.0, TAU, 24, UI.TEXT if i == k and playing() else UI.TRACK, 2.0, true)
	# The bar, the green zone and the line.
	var bar_h := 64.0
	var bar := Rect2(r.position.x + 20.0, maxf(dots_y + 20.0, minf(dots_y + 44.0, r.end.y - bar_h - 16.0)), r.size.x - 40.0, bar_h)
	rrect(cv, bar, 12.0, UI.TRACK)
	var zx := bar.position.x + (z - half_zone()) * bar.size.x
	var zw := half_zone() * 2.0 * bar.size.x
	var zone := Rect2(zx, bar.position.y, zw, bar.size.y)
	var hit := pause_t >= 0.0 and results.size() > 0 and float(results.back()) >= 0.55
	# The zone: a strong fill and a solid outline, easy to see on a small phone.
	cv.draw_rect(zone, Color(UI.UP, 0.7 if hit else 0.45))
	cv.draw_rect(zone.grow(-1.0), UI.UP, false, 2.0)
	cv.draw_line(Vector2(zx, bar.position.y - 8.0), Vector2(zx, bar.end.y + 8.0), UI.UP, 3.0)
	cv.draw_line(Vector2(zx + zw, bar.position.y - 8.0), Vector2(zx + zw, bar.end.y + 8.0), UI.UP, 3.0)
	var lx := bar.position.x + x * bar.size.x
	cv.draw_line(Vector2(lx, bar.position.y - 12.0), Vector2(lx, bar.end.y + 12.0), UI.TEXT, 4.0)
	cv.draw_circle(Vector2(lx, bar.position.y - 12.0), 5.0, UI.TEXT)
