extends MiniGame
## Steady shot: a subject wanders and wobbles; drag the picture to keep them
## in the ring at the centre. The score is how much of the round they spent
## there (full marks inside the ring, less as they drift out).
##
## Positions are in "frame units": 1 is half the stage's short side.

const SPEED := 0.5          # frame units a second (calm: 60%)
const FLAT := 0.13          # inside this, full marks (the ring)
const FALL := 0.25          # marks fall to nothing over this past the ring
const WOBBLE := 0.03        # the hand-held shake on top of the walk

var subj := Vector2.ZERO    # where the subject is in the world
var vel := Vector2.ZERO
var cam := Vector2.ZERO     # where the camera points
var wob := Vector2.ZERO
var _way := Vector2.ZERO
var _way_a := 0.0
var _turn := 1.0           # the way round they walk
var _phase := Vector2.ZERO
var _sum := 0.0
var _n := 0.0
var q_now := 0.0


func _init() -> void:
	super()
	id = "steady"
	hint = "Drag to keep them in the ring"
	how = "The presenter wanders off. Drag the picture to keep them inside the ring."
	hint_icon = "corners-out"
	play_len = 24.0


func _reset() -> void:
	cam = Vector2.ZERO
	_way_a = rng.randf_range(0.0, TAU)
	_turn = 1.0 if rng.randf() < 0.5 else -1.0
	subj = Vector2.from_angle(_way_a) * 0.75
	_pick_way()
	vel = Vector2.ZERO
	_phase = Vector2(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
	_sum = 0.0
	_n = 0.0
	q_now = 0.0


func _pick_way() -> void:
	## The next place to walk to: out on a ring around the world's middle and
	## never across it, always the same way round, so a camera left alone
	## sees them only now and then.
	_way_a += rng.randf_range(0.6, 1.3) * _turn
	_way = Vector2.from_angle(_way_a) * rng.randf_range(0.85, 1.15)


func u_px() -> float:
	return maxf(1.0, minf(stage_rect.size.x, stage_rect.size.y) * 0.5)


func seen() -> Vector2:
	## Where the subject is, wobble included.
	return subj + wob


func _step(dt: float) -> void:
	var tau := pt * spd
	var sp := SPEED * spd * (1.0 + 0.3 * sin(tau * 0.8 + _phase.x))
	var to := _way - subj
	if to.length() < 0.15:
		_pick_way()
		to = _way - subj
	vel = vel.lerp(to.normalized() * sp, 1.0 - exp(-2.5 * dt * spd))
	subj += vel * dt
	wob = WOBBLE * Vector2(sin(tau * 9.0 + _phase.x) + 0.5 * sin(tau * 14.0), cos(tau * 11.0 + _phase.y))
	q_now = q_band((seen() - cam).length(), FLAT * wide, FALL)
	_sum += q_now * dt
	_n += dt


func _quality() -> float:
	return _sum / maxf(0.001, play_len)


func _drag(_p: Vector2, rel: Vector2) -> void:
	## The picture follows the finger.
	cam = (cam - rel / u_px()).limit_length(2.0)


func _draw_stage(cv: Control, r: Rect2) -> void:
	var u := u_px()
	var c := r.get_center()
	cv.draw_rect(r, UI.SKY)
	# The city pans with the camera, a little slower (depth).
	skyline(cv, Rect2(r.position.x, r.position.y, r.size.x, r.size.y * 0.92), -cam.x * u * 0.6, 11)
	cv.draw_rect(Rect2(r.position.x, r.end.y - r.size.y * 0.08, r.size.x, r.size.y * 0.08), UI.WINDOW)
	# The subject: head and shoulders.
	var p := c + (seen() - cam) * u
	var hr := u * 0.11
	cv.draw_circle(p + Vector2(0, hr * 1.4), hr * 2.6, Color(UI.HAZE, 0.45))
	person(cv, p, hr)
	# The ring: where they should be. Solid while they are in it.
	var rr := FLAT * wide * u
	var inside := q_now >= 0.999 and playing()
	if inside:
		cv.draw_circle(c, rr, Color(UI.TEXT, 0.08))
	cv.draw_arc(c, rr, 0.0, TAU, 64, Color(UI.TEXT, 0.95 if inside else 0.5), 3.0 if inside else 1.5, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		cv.draw_line(c + d * (rr + 6.0), c + d * (rr + 18.0), Color(UI.TEXT, 0.6), 2.0)
	# Out of the picture: an arrow at the edge points to them.
	var inner := r.grow(-18.0)
	if not inner.has_point(p):
		var dir := (p - c).normalized()
		var tip := c + dir * _ray_to_edge(inner, c, dir)
		var side := dir.orthogonal() * 9.0
		cv.draw_colored_polygon(PackedVector2Array([tip + dir * 8.0, tip - dir * 8.0 + side, tip - dir * 8.0 - side]), UI.TEXT)
	# How steady right now: a thin bar along the bottom.
	var bw := r.size.x * 0.5
	var bar := Rect2(c.x - bw * 0.5, r.end.y - 12.0, bw, 3.0)
	cv.draw_rect(bar, UI.TRACK)
	cv.draw_rect(Rect2(bar.position, Vector2(bw * q_now, 3.0)), UI.TEXT)


static func _ray_to_edge(r: Rect2, c: Vector2, d: Vector2) -> float:
	var tx := INF if is_zero_approx(d.x) else ((r.end.x if d.x > 0 else r.position.x) - c.x) / d.x
	var ty := INF if is_zero_approx(d.y) else ((r.end.y if d.y > 0 else r.position.y) - c.y) / d.y
	return minf(tx, ty)
