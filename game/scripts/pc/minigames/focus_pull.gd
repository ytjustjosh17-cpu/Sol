extends MiniGame
## Focus pull: the presenter walks nearer and further, so the sharp point
## drifts along the focus strip (the lens ring, seen side on). Drag the strip
## sideways to keep its mark under the pointer; the picture goes soft (ghosted copies, no shader) the
## further off you are. The score is how sharp the take was over the round.

const FLAT := 0.03          # this close: sharp, full marks
const FALL := 0.08          # soft to nothing over this
const RING_H := 64.0

var f := 0.0                # where the ring is (0 near, 1 far)
var ft := 0.5               # where it should be
var q_now := 0.0
var _a := Vector2.ZERO
var _sum := 0.0


func _init() -> void:
	super()
	id = "focus"
	hint = "Drag the strip. Keep it sharp"
	how = "The sharp point drifts. Drag the focus strip so the diamond stays under the line."
	hint_icon = "magnifying-glass-plus"
	play_len = 24.0


func _target(at: float) -> float:
	var tau := at * spd
	return clampf(0.5 + 0.42 * sin(tau * 0.6 + _a.x) + 0.05 * sin(tau * 1.7 + _a.y), 0.04, 0.96)


func _reset() -> void:
	_a = Vector2(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
	ft = _target(0.0)
	f = -0.2 if ft > 0.5 else 1.2   # it starts well out of focus (the ring turns past both ends)
	_sum = 0.0
	q_now = 0.0


func k_px() -> float:
	## Ring pixels for the whole 0..1 range.
	return maxf(120.0, ctrl_rect.size.x * 0.8)


func _step(dt: float) -> void:
	ft = _target(pt)
	q_now = q_band(absf(f - ft), FLAT * wide, FALL)
	_sum += q_now * dt


func _quality() -> float:
	return _sum / maxf(0.001, play_len)


func _drag(_p: Vector2, rel: Vector2) -> void:
	## The ring turns with the finger (the mark moves the way you drag).
	f = clampf(f - rel.x / k_px(), -0.2, 1.2)


func _split(area: Rect2) -> Array:
	var h := RING_H + 16.0
	return [Rect2(area.position, Vector2(area.size.x, area.size.y - h)), Rect2(area.position.x, area.end.y - RING_H, area.size.x, RING_H)]


func tap_targets() -> Array:
	return [ctrl_rect]


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.SKY)
	var err := absf(f - ft)
	var blur := clampf((err - FLAT * wide) / (FALL * 1.4), 0.0, 1.0) if playing() else 0.6
	var off := blur * minf(r.size.x, r.size.y) * 0.05
	if off < 0.5:
		_scene(cv, r, 1.0, Vector2.ZERO)
	else:
		# Out of focus: the picture smeared into faint copies around itself.
		_scene(cv, r, 0.4, Vector2.ZERO)
		for k in 6:
			var d := Vector2.from_angle(TAU * k / 6.0 + 0.3) * off
			_scene(cv, r, 0.24, d)
		cv.draw_rect(r, Color(UI.SKY, 0.35 * blur))
	cv.draw_set_transform(Vector2.ZERO)
	# How sharp right now.
	var bw := r.size.x * 0.5
	var bar := Rect2(r.get_center().x - bw * 0.5, r.end.y - 12.0, bw, 3.0)
	cv.draw_rect(bar, UI.TRACK)
	cv.draw_rect(Rect2(bar.position, Vector2(bw * q_now, 3.0)), UI.TEXT)


func _scene(cv: Control, r: Rect2, a: float, d: Vector2) -> void:
	## The shot: the city and the presenter, who steps nearer when the focus
	## point is near.
	cv.draw_set_transform(d)
	skyline(cv, Rect2(r.position.x, r.position.y, r.size.x, r.size.y * 0.9), 40.0, 23, a)
	cv.draw_rect(Rect2(r.position.x, r.end.y - r.size.y * 0.1, r.size.x, r.size.y * 0.1), Color(UI.WINDOW, a))
	var u := minf(r.size.x, r.size.y)
	var near := 1.0 - ft
	var hr := u * (0.07 + 0.06 * near)
	var p := Vector2(r.get_center().x + u * 0.08 * sin(pt * 0.4), r.position.y + r.size.y * (0.38 + 0.08 * near))
	person(cv, p, hr, a)


func _draw_ctrl(cv: Control, r: Rect2) -> void:
	## The lens ring: ridges that turn with it, distance marks, the pointer in
	## the middle and the sharp mark that has to sit under it.
	rrect(cv, r, Kit.radius(), UI.PANEL)
	var k := k_px()
	var cx := r.get_center().x
	var step := 9.0
	var x := r.position.x + 12.0 + fposmod(-f * k, step)
	while x < r.end.x - 12.0:
		cv.draw_line(Vector2(x, r.position.y + 10.0), Vector2(x, r.end.y - 10.0), UI.TRACK, 2.0)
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
		cv.draw_colored_polygon(PackedVector2Array([Vector2(mx2, my - 9.0), Vector2(mx2 + 9.0, my), Vector2(mx2, my + 9.0), Vector2(mx2 - 9.0, my)]), UI.TEXT)
	# The pointer: solid while sharp.
	var sharp := q_now >= 0.999 and playing()
	cv.draw_line(Vector2(cx, r.position.y + 6.0), Vector2(cx, r.end.y - 6.0), Color(UI.TEXT, 1.0 if sharp else 0.55), 3.0 if sharp else 2.0)
	rrect_line(cv, r, Kit.radius(), Color(UI.TEXT, 0.5 if sharp else 0.12), 1.5)
