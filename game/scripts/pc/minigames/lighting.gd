extends MiniGame
## Lighting: a small studio. Three lamps on stands light the presenter (a
## warm key from the left, a cool fill from the right, a rim behind). Slide
## each to match the look the director wants, shown small in the corner and
## as a notch beside each slider. The look changes three times in the round; a
## moment after each change is not scored. In the last look the key lamp's
## bulb starts to fade (the twist), so keep nudging it up. The score is how
## close the lights were, over the round. A computer: left and right pick a
## lamp, up and down move it.

const FLAT := 0.024         # mean gap this small: full marks
const FALL := 0.12
const GRACE := 0.4          # seconds after a change that are not scored (calm: longer)
const CHANGES := 4          # looks in the round
const COL_W := 64.0         # a slider's column (its tap target)
const FADE := 0.07          # the fading bulb: its light a second (calm: 60%)
const KEYS := 0.7           # up and down keys: slider a second
const MATCH := 0.04         # a light let go this close to its notch: "Matched"

var v: Array = [0.0, 0.0, 0.0]      # the lights, 0..1
var tg: Array = [0.5, 0.5, 0.5]     # the target
var q_now := 0.0
var drag_i := -1
var sel := 0                # the lamp the keys move
var fading := false
var _sum := 0.0
var _n := 0.0
var _set := -1


func _init() -> void:
	super()
	id = "light"
	hint = "Slide to match the look"
	how = "Slide each lamp to match the small picture. A bulb fades in the last look."
	hint_icon = "sparkle"
	uses_arrows = true
	chip_left = true   # the look wanted sits top right
	key_hint = "<|>|^|v"   # left and right pick a lamp, up and down move it (the words would crowd the look)


static func colors() -> Array:
	return [UI.LAMP_WARM, UI.TEXT, UI.NEON_TEAL]


func _reset() -> void:
	v = [0.0, 0.0, 0.0]
	_set = -1
	_sum = 0.0
	_n = 0.0
	q_now = 0.0
	drag_i = -1
	sel = 0
	fading = false
	_new_target(0)


func _new_target(n: int) -> void:
	## Each light far up or far down, never all alike, so lights left alone
	## (or parked half way) never match.
	_set = n
	var hi := rng.randi_range(0, 2)
	var lo := (hi + rng.randi_range(1, 2)) % 3
	for i in 3:
		var up := i == hi or (i != lo and rng.randf() < 0.5)
		tg[i] = rng.randf_range(0.7, 0.95) if up else rng.randf_range(0.1, 0.3)
	if n == CHANGES - 1:
		tg[0] = rng.randf_range(0.6, 0.85)   # the key lamp is on, so its fade shows
		fading = true
		announce("New look. The key bulb is fading")
	elif n > 0:
		pop("New look", stage_pt(Vector2(stage_rect.size.x * 0.5, 40.0)), UI.TEXT, true)
		_sfx("tap")


func _step(dt: float) -> void:
	var n := mini(CHANGES - 1, int(pt / (play_len / CHANGES)))
	if n != _set:
		_new_target(n)
	if fading and drag_i != 0:
		v[0] = maxf(0.0, float(v[0]) - FADE * spd * dt)
	if arrows.y != 0.0:
		v[sel] = clampf(float(v[sel]) - arrows.y * KEYS * dt, 0.0, 1.0)
	var gap := 0.0
	for i in 3:
		gap += absf(float(v[i]) - float(tg[i]))
	q_now = q_band(gap / 3.0, FLAT * wide, FALL * wide)
	var since := pt - _set * (play_len / CHANGES)
	if since >= GRACE / spd:
		_sum += q_now * dt
		_n += dt
		zone(q_now >= 0.999, dt, stage_pt(Vector2(stage_rect.size.x * 0.5, stage_rect.size.y * 0.3)))


func _quality() -> float:
	return _sum / maxf(0.001, _n)


func _split(area: Rect2) -> Array:
	## Sliders under the picture; beside it when the game is short or wide
	## and the picture still has room beside them (the Camera on the smallest
	## phone is short and narrow: under, with shorter sliders).
	var w := COL_W * 3.0 + 24.0
	var side := (area.size.y < 420.0 or area.size.x > area.size.y * 1.2) and area.size.x - w - 12.0 >= (120.0 if area.size.y >= 190.0 else 72.0)   # (split screen: under it there is no height left for the picture)
	if side:
		return [Rect2(area.position, Vector2(area.size.x - w - 12.0, area.size.y)), Rect2(area.end.x - w, area.position.y, w, area.size.y)]
	var h := clampf(area.size.y * 0.36, 150.0, 220.0)
	h = minf(h, maxf(96.0, area.size.y - 92.0))   # a short game keeps 80 for the picture
	return [Rect2(area.position, Vector2(area.size.x, area.size.y - h - 12.0)), Rect2(area.position.x, area.end.y - h, area.size.x, h)]


func column(i: int) -> Rect2:
	## Slider i's tap target, in game coords.
	var gap := (ctrl_rect.size.x - COL_W * 3.0) / 4.0
	return Rect2(ctrl_rect.position.x + gap + i * (COL_W + gap), ctrl_rect.position.y, COL_W, ctrl_rect.size.y)


func track(i: int) -> Rect2:
	## The part of the column the value runs along (under the lamp glyph).
	var c := column(i)
	return Rect2(c.position.x, c.position.y + 40.0, c.size.x, maxf(20.0, c.size.y - 54.0))


func y_of(i: int, val: float) -> float:
	var t := track(i)
	return t.end.y - clampf(val, 0.0, 1.0) * t.size.y


func tap_targets() -> Array:
	return [column(0), column(1), column(2)]


func _set_from(p: Vector2) -> void:
	if drag_i < 0:
		return
	var t := track(drag_i)
	v[drag_i] = clampf((t.end.y - p.y) / t.size.y, 0.0, 1.0)


func _press(p: Vector2) -> void:
	drag_i = -1
	for i in 3:
		if column(i).grow_individual(6, 0, 6, 0).has_point(p):
			drag_i = i
	if drag_i >= 0:
		sel = drag_i
	_set_from(p)


func _drag(p: Vector2, _rel: Vector2) -> void:
	_set_from(p)


func _release(_p: Vector2) -> void:
	if drag_i >= 0:
		_matched(drag_i)
	drag_i = -1


func _arrow(d: Vector2i) -> void:
	if d.x != 0:
		_matched(sel)
		sel = posmod(sel + d.x, 3)
		_sfx("tap")


func _matched(i: int) -> void:
	## Letting a lamp go on its notch says so (a word and a ring at its thumb).
	if absf(float(v[i]) - float(tg[i])) <= MATCH * wide:
		var at := Vector2(column(i).get_center().x, y_of(i, float(v[i])))
		pop("Matched", at, UI.UP)
		ring(at, 16.0, UI.UP)
		_sfx("tap")


func _lit(cv: CanvasItem, p: Vector2, hr: float, vals: Array, glow: bool) -> void:
	## The presenter in the dark, lit from the left, the right and behind.
	var cols := colors()
	if glow:
		cv.draw_circle(p + Vector2(0, hr * 0.6), hr * 2.8, Color(cols[2], 0.18 * float(vals[2])))
	var torso := Rect2(p.x - hr * 1.9, p.y + hr * 1.45, hr * 3.8, hr * 3.0)
	var body := UI.rounded_rect_poly(torso, hr * 1.2)
	# Unlit: a dark silhouette that still reads against the backdrop.
	cv.draw_colored_polygon(body, UI.RAISED)
	cv.draw_rect(Rect2(p.x - hr * 0.32, p.y + hr * 0.7, hr * 0.64, hr * 0.85), UI.RAISED)
	cv.draw_circle(p, hr, UI.RAISED)
	for side in 2:
		# Each light washes its own half: the head and the shoulders.
		var a := float(vals[side])
		if a <= 0.01:
			continue
		var col: Color = cols[side]
		var half := PackedVector2Array()
		var from := PI * 0.5 if side == 0 else -PI * 0.5
		for j in 17:
			half.append(p + Vector2.from_angle(from + PI * j / 16.0) * hr)
		cv.draw_colored_polygon(half, Color(col, 0.9 * a))
		var cut := Rect2(torso.position.x - 2.0 + (0.0 if side == 0 else torso.size.x * 0.5 + 2.0), torso.position.y - 2.0, torso.size.x * 0.5, torso.size.y + 4.0)
		for piece in Geometry2D.intersect_polygons(body, UI.rect_poly(cut)):
			Art.tri(cv, piece, Color(col, 0.6 * a))   # a clipped piece can be a sliver (1.8 report fix)
	var rim := float(vals[2])
	cv.draw_arc(p, hr + 1.5, PI * 0.95, PI * 2.05, 24, Color(cols[2], rim), maxf(2.0, hr * 0.12), true)
	cv.draw_circle(p + Vector2(-hr * 0.36, hr * 0.05), hr * 0.11, UI.INK)
	cv.draw_circle(p + Vector2(hr * 0.36, hr * 0.05), hr * 0.11, UI.INK)


func _lamp(cv: CanvasItem, foot: Vector2, head: Vector2, aim: Vector2, col: Color, a: float, s: float) -> void:
	## A lamp on a stand: legs, the pole, the head pointed at `aim` and its
	## beam, as bright as `a`.
	cv.draw_line(foot, head, UI.DIM, 2.0)
	cv.draw_line(foot, foot + Vector2(-s * 0.5, s * 0.25), UI.DIM, 2.0)
	cv.draw_line(foot, foot + Vector2(s * 0.5, s * 0.25), UI.DIM, 2.0)
	var d := (aim - head).normalized()
	var side := d.orthogonal()
	if a > 0.02:
		var len := head.distance_to(aim) * 1.05
		cv.draw_colored_polygon(PackedVector2Array([head + side * s * 0.2, head + d * len + side * s * 1.6, head + d * len - side * s * 1.6, head - side * s * 0.2]), Color(col, 0.13 * a))
	var hd := PackedVector2Array([head - d * s * 0.3 + side * s * 0.18, head + d * s * 0.2 + side * s * 0.32, head + d * s * 0.2 - side * s * 0.32, head - d * s * 0.3 - side * s * 0.18])
	cv.draw_colored_polygon(hd, UI.RAISED)
	cv.draw_line(head + d * s * 0.2 + side * s * 0.3, head + d * s * 0.2 - side * s * 0.3, Color(col, 0.25 + 0.75 * a), 3.0)


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.BG)
	var u := minf(r.size.x, r.size.y)
	var hr := minf(u * 0.12, (r.size.y - 40.0) / 5.8)
	var p := Vector2(r.get_center().x, r.position.y + (r.size.y - hr * 5.6) * 0.5 + hr * 1.3)
	# The set: a paper backdrop curving into the floor.
	var floor_y := p.y + hr * 4.4
	cv.draw_rect(Rect2(r.position.x + r.size.x * 0.12, r.position.y + 8.0, r.size.x * 0.76, floor_y - r.position.y - 8.0), Color(UI.WINDOW, 0.9))
	cv.draw_rect(Rect2(r.position.x, floor_y, r.size.x, r.end.y - floor_y), UI.SIDE)
	cv.draw_line(Vector2(r.position.x, floor_y), Vector2(r.end.x, floor_y), Color(UI.TEXT, 0.08), 1.0)
	# The lamps: key at the left, fill at the right, rim at the back.
	var cols := colors()
	var s := clampf(u * 0.09, 14.0, 34.0)
	var ly := minf(floor_y + s * 0.2, r.end.y - s * 0.3)
	_lamp(cv, Vector2(r.position.x + r.size.x * 0.12, ly), Vector2(r.position.x + r.size.x * 0.14, p.y - hr * 1.4), p, cols[0], float(v[0]), s)
	_lamp(cv, Vector2(r.end.x - r.size.x * 0.12, ly), Vector2(r.end.x - r.size.x * 0.14, p.y - hr * 1.2), p, cols[1], float(v[1]), s)
	_lamp(cv, Vector2(p.x + hr * 2.6, floor_y - 2.0), Vector2(p.x + hr * 2.2, p.y - hr * 2.3), p + Vector2(-hr, 0), cols[2], float(v[2]), s * 0.8)
	_lit(cv, p, hr, v, true)
	# The look wanted, small, top right in its own frame.
	var tw := clampf(u * 0.28, 70.0, 130.0)
	var box := Rect2(r.end.x - tw - 10.0, r.position.y + 10.0, tw, tw * 1.05)
	rrect(cv, box, 8.0, UI.WINDOW)
	rrect_line(cv, box, 8.0, Color(UI.TEXT, 0.5), 1.5)
	_lit(cv, Vector2(box.get_center().x, box.position.y + box.size.y * 0.36), tw * 0.13, tg, true)
	var ic := Icon.texture("flag-checkered")
	if ic:
		cv.draw_texture_rect(ic, Rect2(box.position + Vector2(6, 6), Vector2(16, 16)), false, UI.SUB)
	# How close right now.
	var bw := r.size.x * 0.5
	var bar := Rect2(r.get_center().x - bw * 0.5, r.end.y - 12.0, bw, 3.0)
	cv.draw_rect(bar, UI.TRACK)
	cv.draw_rect(Rect2(bar.position, Vector2(bw * q_now, 3.0)), UI.UP if q_now >= 0.999 else UI.TEXT)


func _draw_ctrl(cv: Control, _r: Rect2) -> void:
	var cols := colors()
	var o := ctrl_rect.position
	var keys := Kit.desktop
	for i in 3:
		var c := column(i)
		c.position -= o
		var t := track(i)
		t.position -= o
		var cx := c.get_center().x
		if keys and i == sel and playing():
			rrect(cv, c, 8.0, Color(UI.TEXT, 0.06))   # the lamp the keys move
		# The lamp glyph on top, in its light's colour (dim while it fades).
		var lp := Vector2(cx, c.position.y + 16.0)
		var fade_k := 0.45 if fading and i == 0 and playing() and fmod(pt, 0.8) < 0.4 and not reduced else 1.0
		cv.draw_circle(lp, 6.0, Color(cols[i], fade_k))
		for j in 8:
			var d := Vector2.from_angle(TAU * j / 8.0)
			cv.draw_line(lp + d * 9.0, lp + d * 13.0, Color(cols[i], 0.8 * fade_k), 2.0)
		# The track, filled to the value.
		var tr := Rect2(cx - 4.0, t.position.y, 8.0, t.size.y)
		rrect(cv, tr, 4.0, UI.TRACK)
		var fy := t.end.y - float(v[i]) * t.size.y
		rrect(cv, Rect2(tr.position.x, fy, 8.0, t.end.y - fy), 4.0, Color(cols[i], 0.85))
		# The target's notch, beside the track (bright when matched).
		var ny := t.end.y - float(tg[i]) * t.size.y
		var on := absf(float(v[i]) - float(tg[i])) <= MATCH * wide
		var nc := UI.UP if on else UI.SUB
		cv.draw_colored_polygon(PackedVector2Array([Vector2(cx + 14.0, ny), Vector2(cx + 24.0, ny - 7.0), Vector2(cx + 24.0, ny + 7.0)]), nc)
		cv.draw_colored_polygon(PackedVector2Array([Vector2(cx - 14.0, ny), Vector2(cx - 24.0, ny - 7.0), Vector2(cx - 24.0, ny + 7.0)]), nc)
		# The thumb.
		var th := Rect2(cx - 20.0, fy - 10.0, 40.0, 20.0)
		rrect(cv, th, 10.0, UI.TEXT if drag_i == i else UI.SUB)
		cv.draw_line(Vector2(cx - 8.0, fy), Vector2(cx + 8.0, fy), UI.INK, 2.0)
