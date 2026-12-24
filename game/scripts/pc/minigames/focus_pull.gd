extends MiniGame
## Focus pull: a lens and its depth of field. The presenter walks nearer and
## further, so the sharp point drifts along the focus ring (seen side on, at
## the foot). Drag the ring sideways (or the mouse wheel, or the left and
## right keys) to keep its mark under the pointer. Everything in the shot
## blurs by how far it is from the focus, so the city's lights bloom and the
## mug in front goes soft. Half way the director calls for the mug (the
## twist): pull focus to it, hold it, then back to the presenter. A moment
## after each pull is not scored. The score is how sharp the take was.

const FLAT := 0.03          # this close: sharp, full marks (calm: wider)
const FALL := 0.09          # soft to nothing over this
const RING_H := 64.0
const MUG := 0.06           # the mug's distance on the ring (near)
const RACK_AT := 0.45       # the mug, this far through the round
const RACK_S := 3.5         # held this long (calm: longer)
const GRACE := 0.5          # after a pull, not scored (calm: longer)
const WHEEL := 0.025        # one wheel step
const KEYS := 0.6           # left and right keys: ring a second

var f := 0.0                # where the ring is (0 near, 1 far)
var ft := 0.5               # where it should be
var who := 0.5              # where the presenter is
var q_now := 0.0
var rack := false           # the mug's turn
var _a := Vector2.ZERO
var _sum := 0.0
var _n := 0.0
var _jump_t := -10.0
var _lights: Array = []     # the city's lights: [x 0..1, y 0..1, size]


func _init() -> void:
	super()
	id = "focus"
	hint = "Drag the ring. Keep it sharp"
	how = "Drag the focus ring to keep the diamond under the line. Pull to the mug when called."
	hint_icon = "magnifying-glass-plus"
	uses_arrows = true
	key_hint = "<|>:or wheel"


func _presenter(at: float) -> float:
	var tau := at * spd
	return clampf(0.55 + 0.36 * sin(tau * 0.6 + _a.x) + 0.05 * sin(tau * 1.7 + _a.y), 0.2, 0.96)


func rack_span() -> Vector2:
	var s := play_len * RACK_AT
	return Vector2(s, s + RACK_S / spd)


func _reset() -> void:
	_a = Vector2(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
	who = _presenter(0.0)
	ft = who
	rack = false
	f = -0.2 if ft > 0.5 else 1.2   # it starts well out of focus (the ring turns past both ends)
	_sum = 0.0
	_n = 0.0
	_jump_t = -10.0
	q_now = 0.0
	_lights = []
	for i in 16:
		_lights.append([rng.randf(), rng.randf_range(0.15, 0.6), rng.randf_range(0.6, 1.4)])


func k_px() -> float:
	## Ring pixels for the whole 0..1 range.
	return maxf(120.0, ctrl_rect.size.x * 0.8)


func _step(dt: float) -> void:
	who = _presenter(pt)
	var span := rack_span()
	var now_rack := pt >= span.x and pt < span.y
	if now_rack != rack:
		rack = now_rack
		_jump_t = pt
		if rack:
			announce("Focus on the mug")
		else:
			pop("Back to them", stage_pt(stage_rect.size * 0.5), UI.TEXT)
	ft = MUG if rack else who
	if arrows.x != 0.0:
		f = clampf(f + arrows.x * KEYS * dt, -0.2, 1.2)
	q_now = q_band(absf(f - ft), FLAT * wide, FALL)
	if pt - _jump_t >= GRACE / spd:
		_sum += q_now * dt
		_n += dt
		zone(q_now >= 0.999, dt, Vector2(ctrl_rect.get_center().x, ctrl_rect.position.y))


func _quality() -> float:
	return _sum / maxf(0.001, _n)


func _drag(_p: Vector2, rel: Vector2) -> void:
	## The ring turns with the finger (the mark moves the way you drag).
	f = clampf(f - rel.x / k_px(), -0.2, 1.2)


func _wheel(steps: float) -> void:
	f = clampf(f + steps * WHEEL, -0.2, 1.2)


func _split(area: Rect2) -> Array:
	## The ring under the shot (a little lower on a short game; still 48+).
	if area.size.y < 170.0 and area.size.x > 300.0:
		# A split screen: the ring beside the shot, or the shot is a sliver.
		var sw := floorf(area.size.x * 0.55)
		var ch := minf(RING_H, area.size.y)
		return [Rect2(area.position, Vector2(sw, area.size.y)), Rect2(area.position.x + sw + 10.0, area.end.y - ch, area.size.x - sw - 10.0, ch)]
	var rh := RING_H if area.size.y >= 260.0 else 52.0
	var h := rh + (16.0 if area.size.y >= 260.0 else 8.0)
	return [Rect2(area.position, Vector2(area.size.x, area.size.y - h)), Rect2(area.position.x, area.end.y - rh, area.size.x, rh)]


func tap_targets() -> Array:
	return [ctrl_rect]


func blur_of(depth: float) -> float:
	## How soft a thing at `depth` looks, 0 sharp to 1.
	return clampf((absf(f - depth) - FLAT * wide * 0.5) / 0.45, 0.0, 1.0)


func _soft(cv: Control, amt: float, rad: float, draw: Callable) -> void:
	## Draws `draw(offset, alpha)` sharp, or as soft copies round itself.
	var off := amt * rad
	if off < 0.6:
		draw.call(Vector2.ZERO, 1.0)
		return
	draw.call(Vector2.ZERO, 0.35)
	for k in 6:
		draw.call(Vector2.from_angle(TAU * k / 6.0 + 0.3) * off, 0.2)


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.SKY)
	var u := minf(r.size.x, r.size.y)
	var rad := u * 0.05
	# The city at the back (far), its lights blooming as it goes soft.
	var bb := blur_of(1.1)
	_soft(cv, bb, rad, func(d: Vector2, a: float) -> void:
		cv.draw_set_transform(d)
		skyline(cv, Rect2(r.position.x, r.position.y, r.size.x, r.size.y * 0.82), 40.0, 23, a)
		cv.draw_set_transform(Vector2.ZERO))
	for l in _lights:
		var lp := Vector2(r.position.x + float(l[0]) * r.size.x, r.position.y + float(l[1]) * r.size.y)
		var lr: float = (2.0 + bb * rad * 0.9) * float(l[2])
		cv.draw_circle(lp, lr, Color(UI.LAMP_WARM, clampf(0.75 - bb * 0.55, 0.15, 0.75)))
		if bb > 0.3:
			cv.draw_arc(lp, lr, 0.0, TAU, 20, Color(UI.LAMP_WARM, 0.25 * bb), 1.0, true)
	cv.draw_rect(Rect2(r.position.x, r.end.y - r.size.y * 0.18, r.size.x, r.size.y * 0.18), UI.WINDOW)
	# The presenter, who steps nearer when the sharp point is near.
	var near := 1.0 - who
	var hr := u * (0.07 + 0.06 * near)
	var p := Vector2(r.get_center().x + u * 0.12 + u * 0.06 * sin(pt * 0.4), r.position.y + r.size.y * (0.34 + 0.08 * near))
	var pb := blur_of(who)
	_soft(cv, pb, rad, func(d: Vector2, a: float) -> void: person(cv, p + d, hr, a))
	if pb <= 0.0 and playing() and not rack:
		# Focus peaking: a pale edge round what is sharp.
		cv.draw_arc(p, hr + 2.0, 0.0, TAU, 32, Color(UI.UP, 0.8), 2.0, true)
	# The mug, close to the lens at the bottom left, on the desk's edge.
	var mb := blur_of(MUG)
	var mug := Rect2(r.position.x + u * 0.08, r.end.y - u * 0.36, u * 0.2, u * 0.24)
	_soft(cv, mb, rad * 1.4, func(d: Vector2, a: float) -> void:
		var m := Rect2(mug.position + d, mug.size)
		rrect(cv, m, u * 0.03, Color(UI.TEXT, 0.92 * a))
		cv.draw_arc(Vector2(m.end.x, m.get_center().y), m.size.y * 0.22, -PI * 0.5, PI * 0.5, 16, Color(UI.TEXT, 0.92 * a), u * 0.025)
		cv.draw_rect(Rect2(m.position.x + m.size.x * 0.2, m.position.y + m.size.y * 0.35, m.size.x * 0.6, m.size.y * 0.12), Color(UI.HAZE, a)))
	if mb <= 0.0 and playing() and rack:
		rrect_line(cv, mug.grow(3.0), u * 0.04, Color(UI.UP, 0.85), 2.0)
	# The lens's read-out: distance in focus and the f-stop.
	var fs := Kit.fs_caption()
	var dist: String = ["0.5 m", "1 m", "2 m", "5 m", "far"][clampi(roundi(clampf(f, 0.0, 1.0) * 4.0), 0, 4)]
	var txt := "f1.8   %s" % dist
	cv.draw_string_outline(UI.SEMI, Vector2(r.end.x - 12.0 - UI.SEMI.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, r.end.y - 10.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(UI.BG, 0.6))
	cv.draw_string(UI.SEMI, Vector2(r.end.x - 12.0 - UI.SEMI.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, r.end.y - 10.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)


func _draw_ctrl(cv: Control, r: Rect2) -> void:
	## The lens ring: ridges that turn with it, distance marks, the pointer in
	## the middle and the sharp mark that has to sit under it.
	rrect(cv, r, Kit.radius(), UI.PANEL)
	var k := k_px()
	var cx := r.get_center().x
	var step := 9.0
	var x := r.position.x + 12.0 + fposmod(-f * k, step)
	while x < r.end.x - 12.0:
		# The ridges catch the light near the middle (a round barrel).
		var lit := 1.0 - absf(x - cx) / (r.size.x * 0.5)
		cv.draw_line(Vector2(x, r.position.y + 10.0), Vector2(x, r.end.y - 10.0), Color(UI.TRACK.lerp(UI.DIM, lit), 1.0), 2.0)
		x += step
	var fs := Kit.fs_caption()
	var marks := ["0.5", "1", "2", "5", "inf"]
	for i in marks.size():
		var mx := cx + (i / 4.0 - f) * k
		if mx < r.position.x + 18.0 or mx > r.end.x - 18.0:
			continue
		var txt: String = "∞" if marks[i] == "inf" else marks[i]
		var tw := UI.SEMI.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		cv.draw_rect(Rect2(mx - tw * 0.5 - 4.0, r.position.y + 4.0, tw + 8.0, fs + 4.0), UI.PANEL)
		cv.draw_string(UI.SEMI, Vector2(mx - tw * 0.5, r.position.y + 4.0 + fs), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)
	# The sharp mark (where the ring should be), pinned to an edge with an
	# arrow when it is off the ring.
	var mx2 := cx + (ft - f) * k
	var lo := r.position.x + 16.0
	var hi := r.end.x - 16.0
	var my := r.end.y - 16.0
	if mx2 < lo or mx2 > hi:
		var sx := 1.0 if mx2 > hi else -1.0
		var tip := Vector2(hi if sx > 0 else lo, my)
		cv.draw_colored_polygon(PackedVector2Array([tip + Vector2(6.0 * sx, 0), tip + Vector2(-6.0 * sx, -8.0), tip + Vector2(-6.0 * sx, 8.0)]), UI.TEXT)
	else:
		cv.draw_colored_polygon(PackedVector2Array([Vector2(mx2, my - 9.0), Vector2(mx2 + 9.0, my), Vector2(mx2, my + 9.0), Vector2(mx2 - 9.0, my)]), UI.UP if rack else UI.TEXT)
	# The pointer: solid while sharp.
	var sharp := q_now >= 0.999 and playing()
	cv.draw_line(Vector2(cx, r.position.y + 6.0), Vector2(cx, r.end.y - 6.0), Color(UI.UP if sharp else UI.TEXT, 1.0 if sharp else 0.55), 3.0 if sharp else 2.0)
	rrect_line(cv, r, Kit.radius(), Color(UI.UP if sharp else UI.TEXT, 0.6 if sharp else 0.12), 1.5)
