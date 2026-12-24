extends MiniGame
## Perfect take: five takes. A line runs along the slate's bar; tap anywhere
## (or Space) while it is in the green zone. The middle of the zone is a
## perfect take, its edges a fair one; a take with no tap after a pass and a
## half is lost. Each take is a little faster (8%), and from take four the shot
## is a close-up: the zone is narrower (the twist). Tapping early (just after
## a take starts) does nothing, so tapping all the time wins nothing.
##
## The tap is judged where the line was at the press (press_pt), not a frame
## later. Looks like a film set's slate: a clapperboard with the scene and
## take chalked on it, which claps shut on every take.

const TAKES := 5
const SPEED := 0.36         # bar widths a second (calm: 60%), +8% a take
const ZONE := 0.045         # half the zone's width (calm: 40% wider)
const CLOSE_UP := 0.85      # from take CLOSE_FROM the zone is this much of itself
const CLOSE_FROM := 3       # (0-based) take four
const SPOT := 0.27          # within this share of the half zone: a perfect take
const EDGE := 0.5           # the zone's edge scores this
const GUARD := 0.25         # taps this soon after a take starts are ignored
const PAUSE := 0.9          # between takes

var k := 0                  # this take
var x := 0.0                # the line, 0..1 along the bar
var dir := 1.0
var z := 0.6                # the zone's middle
var results: Array = []     # 0..1 for each take done
var take_t := 0.0           # time in this take
var pause_t := -1.0         # >= 0 while showing a take's result
var hit_x := -1.0           # where the last tap landed (for the mark)
var scene_n := 1            # chalked on the slate
var _clap := 0.0            # the clapper's arm (1 open, 0 shut)


func _init() -> void:
	super()
	id = "take"
	hint = "Click or Space in the green" if Kit.desktop else "Tap in the green"
	hint_icon = "camera" if Kit.desktop else "hand-tap"
	how = "%s while the line is in the green. Five takes." % MiniGame.tap_word()
	uses_key = true
	key_hint = "Space:or click"
	play_len = 60.0   # ends after five takes (calm, with no taps: about 33 s)


func _reset() -> void:
	k = 0
	results = []
	pause_t = -1.0
	hit_x = -1.0
	_clap = 1.0
	scene_n = rng.randi_range(2, 48)
	_new_take()


func _new_take() -> void:
	x = 0.0
	dir = 1.0
	take_t = 0.0
	hit_x = -1.0
	z = rng.randf_range(0.55, 0.92)
	if k == CLOSE_FROM:
		announce("Close-up: a smaller mark")


func speed() -> float:
	return SPEED * spd * (1.0 + 0.08 * k)


func half_zone() -> float:
	return ZONE * wide * (CLOSE_UP if k >= CLOSE_FROM else 1.0)


func pass_times(at: float) -> Array:
	## Seconds from now until the line next meets `at`, for the next three
	## times it does (it bounces at each end). The simulated players use it.
	var out: Array = []
	var v := speed()
	var pos := x
	var d := dir
	var acc := 0.0
	for i in 6:
		var end := 1.0 if d > 0.0 else 0.0
		if (at - pos) * d >= 0.0 and (end - at) * d >= 0.0:
			out.append(acc + absf(at - pos) / v)
		acc += absf(end - pos) / v
		pos = end
		d = -d
		if out.size() >= 3:
			break
	return out


func x_after(dt: float) -> float:
	## Where the line is dt seconds from now (bouncing at the ends).
	var p := fposmod(x * dir + speed() * dt + (0.0 if dir > 0.0 else 2.0), 2.0)
	return p if p <= 1.0 else 2.0 - p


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
		_judge(0.0, x)   # a pass and a half and no tap: the take is lost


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
	## 1 in the middle of the zone (SPOT of it), EDGE at its edge, nothing
	## past 1.8x.
	var d := absf(at - z) / half_zone()
	if d <= SPOT:
		return 1.0
	if d <= 1.0:
		return 1.0 - (1.0 - EDGE) * (d - SPOT) / (1.0 - SPOT)
	return maxf(0.0, EDGE * (1.0 - (d - 1.0) / 0.8))


func _judge(s: float, at: float) -> void:
	results.append(s)
	pause_t = 0.0
	_clap = 0.0
	hit_x = at
	var b := bar_rect()
	hit(s, Vector2(b.position.x + at * b.size.x, b.position.y))


func _note() -> String:
	var n := 0
	for r in results:
		if float(r) >= 0.97:
			n += 1
	return "%d of %d takes perfect" % [n, TAKES]


func _tap() -> void:
	if pause_t >= 0.0 or k >= TAKES or take_t < GUARD:
		return
	var at := x_after(press_pt() - pt)
	_judge(take_score(at), at)


func _press(_p: Vector2) -> void:
	_tap()


func _key(down_now: bool) -> void:
	if down_now:
		_tap()


func _layout_parts(r: Rect2) -> Array:
	## [slate body, the bar], in stage coords.
	var u := minf(r.size.x, r.size.y)
	var bw := clampf(u * 0.5, 120.0, 240.0)
	var bh := bw * 0.62
	var arm_h := bw * 0.15
	var bar_h := 64.0
	var block := arm_h + bh + 34.0 + bar_h
	if block + 30.0 > r.size.y:
		# Too short for the slate (a phone held sideways): the bar alone,
		# with the takes in a row over it.
		bar_h = clampf(r.size.y - 34.0, 36.0, bar_h)   # a split screen: the takes stay whole above it
		var y := r.position.y + maxf(28.0, (r.size.y - bar_h) * 0.5 + 12.0)
		return [Rect2(), Rect2(r.position.x + 20.0, minf(y, r.end.y - bar_h - 6.0), r.size.x - 40.0, bar_h)]
	var top := r.position.y + maxf(arm_h + 10.0, (r.size.y - block) * 0.5 + arm_h)
	var body := Rect2(r.get_center().x - bw * 0.5, top, bw, bh)
	var bar := Rect2(r.position.x + 20.0, minf(body.end.y + 34.0, r.end.y - bar_h - 14.0), r.size.x - 40.0, bar_h)
	return [body, bar]


func bar_rect() -> Rect2:
	## The bar in game coords.
	var b: Rect2 = _layout_parts(Rect2(Vector2.ZERO, stage_rect.size))[1]
	b.position += stage_rect.position
	return b


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.SKY)
	# The set: a soft floor and a backdrop line.
	cv.draw_rect(Rect2(r.position.x, r.position.y + r.size.y * 0.72, r.size.x, r.size.y * 0.28), Color(UI.WINDOW, 0.9))
	cv.draw_line(Vector2(r.position.x, r.position.y + r.size.y * 0.72), Vector2(r.end.x, r.position.y + r.size.y * 0.72), Color(UI.TEXT, 0.08), 1.0)
	var parts := _layout_parts(r)
	var body: Rect2 = parts[0]
	var bar: Rect2 = parts[1]
	if body.size.x > 0.0:
		_slate(cv, body)
	else:
		_dots(cv, Vector2(bar.get_center().x, bar.position.y - 16.0), 22.0)
	_bar(cv, bar)


func _slate(cv: Control, body: Rect2) -> void:
	## The clapperboard: a dark slate, chalk lines, SCENE and TAKE chalked
	## on, five rings for the takes, and the striped arm on its hinge.
	var bw := body.size.x
	rrect(cv, Rect2(body.position + Vector2(4, 6), body.size), 8.0, Color(UI.BG, 0.6))
	rrect(cv, body, 8.0, UI.RAISED)
	rrect_line(cv, body, 8.0, Color(UI.TEXT, 0.18), 1.5)
	var fs := Kit.fs_caption()
	var big := Kit.fs_figure()
	var colw := bw / 2.0
	var row1 := body.position.y + bw * 0.08
	cv.draw_line(Vector2(body.position.x + colw, row1), Vector2(body.position.x + colw, body.end.y - bw * 0.2), Color(UI.SUB, 0.35), 1.5)
	cv.draw_line(Vector2(body.position.x + 10.0, body.end.y - bw * 0.2), Vector2(body.end.x - 10.0, body.end.y - bw * 0.2), Color(UI.SUB, 0.35), 1.5)
	for i in 2:
		var cx := body.position.x + colw * (i + 0.5)
		var word := "SCENE" if i == 0 else "TAKE"
		cv.draw_string(UI.SEMI, Vector2(cx - colw * 0.5, row1 + UI.SEMI.get_ascent(fs)), word, HORIZONTAL_ALIGNMENT_CENTER, colw, fs, UI.SUB)
		var val := str(scene_n) if i == 0 else str(mini(k + 1, TAKES))
		cv.draw_string(UI.DISPLAY, Vector2(cx - colw * 0.5, row1 + fs + 6.0 + UI.DISPLAY.get_ascent(big)), val, HORIZONTAL_ALIGNMENT_CENTER, colw, big, UI.TEXT)
	# Five takes: a ring each along the slate's foot, filled by how good.
	# (A small slate: under it, clear of the chalked figures.)
	var dy := body.end.y - bw * 0.1 if bw >= 160.0 else body.end.y + 14.0
	_dots(cv, Vector2(body.get_center().x, dy), minf(26.0, (bw - 24.0) / TAKES) if bw >= 160.0 else 22.0)
	# The arm, which claps shut on each take.
	var arm_h := bw * 0.15
	cv.draw_set_transform(body.position, -0.38 * _clap)
	var arm := Rect2(0, -arm_h - 2.0, bw, arm_h)
	rrect(cv, arm, 3.0, UI.TEXT)
	var stripe := bw / 6.0
	for i in 6:
		if i % 2 == 0:
			var sx := i * stripe
			cv.draw_colored_polygon(PackedVector2Array([Vector2(sx + 4, arm.position.y), Vector2(sx + stripe * 0.6 + 4, arm.position.y),
				Vector2(sx + 4 + stripe * 0.25, arm.end.y), Vector2(sx + 4 - stripe * 0.35, arm.end.y)]), UI.INK)
	cv.draw_set_transform(Vector2.ZERO)
	cv.draw_circle(body.position + Vector2(0, -2), 4.0, UI.SUB)


func _dots(cv: Control, c: Vector2, gap: float) -> void:
	## A ring a take, filled by how good it was (green: perfect).
	var rr := minf(7.0, gap * 0.36)   # a narrow slate: smaller rings, never touching
	for i in TAKES:
		var p := Vector2(c.x + (i - (TAKES - 1) * 0.5) * gap, c.y)
		if i < results.size():
			var s: float = results[i]
			if s >= 0.97:
				cv.draw_circle(p, rr, UI.UP)
			elif s > 0.0:
				cv.draw_circle(p, rr, Color(UI.TEXT, 0.35 + 0.65 * s))
			else:
				cv.draw_arc(p, rr - 0.5, 0.0, TAU, 24, UI.DIM, 2.0, true)
				cv.draw_line(p + Vector2(-rr * 0.5, 0), p + Vector2(rr * 0.5, 0), UI.DIM, 2.0)
		else:
			cv.draw_arc(p, rr - 0.5, 0.0, TAU, 24, UI.TEXT if i == k and playing() else UI.TRACK, 2.0, true)


func _bar(cv: Control, bar: Rect2) -> void:
	## The bar: ticks, the green zone with its perfect middle, the line, and
	## where the last tap landed.
	rrect(cv, bar, 12.0, UI.TRACK)
	for i in 21:
		var tx := bar.position.x + bar.size.x * i / 20.0
		var tall := 10.0 if i % 5 == 0 else 5.0
		cv.draw_line(Vector2(tx, bar.end.y - tall), Vector2(tx, bar.end.y), Color(UI.TEXT, 0.18), 1.0)
	var hz := half_zone()
	var zx := bar.position.x + (z - hz) * bar.size.x
	var zw := hz * 2.0 * bar.size.x
	var zone_r := Rect2(zx, bar.position.y, zw, bar.size.y)
	var last := float(results.back()) if pause_t >= 0.0 and results.size() > 0 else -1.0
	# The zone: a strong fill and a solid outline, easy to see on a small phone.
	cv.draw_rect(zone_r, Color(UI.UP, 0.75 if last >= 0.45 else 0.45))
	cv.draw_rect(zone_r.grow(-1.0), UI.UP, false, 2.0)
	var spot := Rect2(bar.position.x + (z - hz * SPOT) * bar.size.x, bar.position.y + 8.0, hz * SPOT * 2.0 * bar.size.x, bar.size.y - 16.0)
	cv.draw_rect(spot, Color(UI.TEXT, 0.35))
	cv.draw_line(Vector2(zx, bar.position.y - 8.0), Vector2(zx, bar.end.y + 8.0), UI.UP, 3.0)
	cv.draw_line(Vector2(zx + zw, bar.position.y - 8.0), Vector2(zx + zw, bar.end.y + 8.0), UI.UP, 3.0)
	if pause_t >= 0.0 and hit_x >= 0.0:
		# The take's mark stays where the tap landed while the result shows.
		var hx := bar.position.x + hit_x * bar.size.x
		var col := UI.UP if last >= 0.75 else (UI.TEXT if last >= 0.45 else UI.SUB)
		cv.draw_line(Vector2(hx, bar.position.y - 14.0), Vector2(hx, bar.end.y + 14.0), col, 4.0)
		cv.draw_circle(Vector2(hx, bar.position.y - 14.0), 6.0, col)
		return
	var lx := bar.position.x + x * bar.size.x
	var glow := absf(x - z) <= hz
	if glow:
		cv.draw_line(Vector2(lx, bar.position.y - 4.0), Vector2(lx, bar.end.y + 4.0), Color(UI.TEXT, 0.25), 12.0)
	cv.draw_line(Vector2(lx, bar.position.y - 12.0), Vector2(lx, bar.end.y + 12.0), UI.TEXT, 4.0)
	cv.draw_circle(Vector2(lx, bar.position.y - 12.0), 5.0, UI.TEXT)
