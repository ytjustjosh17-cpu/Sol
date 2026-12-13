extends MiniGame
## Steady shot: a camera viewfinder. The presenter wanders and the hand
## shakes; drag the picture (or hold the arrow keys) to keep them in the
## ring at the centre. Half way they break into a jog for a few seconds (the
## twist). The score is how much of the round they spent there (full marks
## inside the ring, less as they drift out); every two seconds held in it
## builds the streak.
##
## Positions are in "frame units": 1 is half the stage's short side.

const SPEED := 0.5          # frame units a second (calm: 60%)
const FLAT := 0.14          # inside this, full marks (the ring; 1.9.2: was 0.13)
const FALL := 0.3           # marks fall to nothing over this past the ring
const WOBBLE := 0.03        # the hand-held shake on top of the walk
const JOG_AT := 0.5         # the jog starts this far through the round
const JOG_S := 4.0          # and lasts this long (calm: longer)
const JOG := 1.5            # how much faster they go
const PAN := 1.1            # arrow keys: frame units a second

var subj := Vector2.ZERO    # where the subject is in the world
var vel := Vector2.ZERO
var cam := Vector2.ZERO     # where the camera points
var wob := Vector2.ZERO
var jog := 0.0              # the jog now, 0..1
var _way := Vector2.ZERO
var _way_a := 0.0
var _turn := 1.0           # the way round they walk
var _phase := Vector2.ZERO
var _sum := 0.0
var _told := false
var q_now := 0.0


func _init() -> void:
	super()
	id = "steady"
	hint = "Drag to keep them in the ring"
	how = "Drag the picture to keep the presenter in the ring. They jog half way."
	hint_icon = "corners-out"
	uses_arrows = true
	key_hint = "<|^|v|>:or drag"


func _reset() -> void:
	cam = Vector2.ZERO
	_way_a = rng.randf_range(0.0, TAU)
	_turn = 1.0 if rng.randf() < 0.5 else -1.0
	subj = Vector2.ZERO   # 1.9.2: they start in the ring (it began out of it: a lost second every round)
	_pick_way()
	vel = Vector2.ZERO
	jog = 0.0
	_told = false
	_phase = Vector2(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
	_sum = 0.0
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


func jog_now() -> float:
	var k := (pt - play_len * JOG_AT) / (JOG_S / spd)
	if k <= 0.0 or k >= 1.0:
		return 0.0
	return clampf(minf(k, 1.0 - k) * 6.0, 0.0, 1.0)


func _step(dt: float) -> void:
	if not _told and pt >= play_len * JOG_AT - 0.6:
		_told = true
		announce("They start to jog")
	jog = jog_now()
	var tau := pt * spd
	var sp := SPEED * spd * (1.0 + 0.3 * sin(tau * 0.8 + _phase.x)) * (1.0 + (JOG - 1.0) * jog)
	var to := _way - subj
	if to.length() < 0.15:
		_pick_way()
		to = _way - subj
	vel = vel.lerp(to.normalized() * sp, 1.0 - exp(-2.5 * dt * spd))
	subj += vel * dt
	var bob := 1.0 + jog   # jogging shakes more
	wob = WOBBLE * bob * Vector2(sin(tau * 9.0 + _phase.x) + 0.5 * sin(tau * 14.0), cos(tau * 11.0 + _phase.y))
	if arrows != Vector2.ZERO:
		cam = (cam + arrows * PAN * dt).limit_length(2.0)
	q_now = q_band((seen() - cam).length(), FLAT * wide, FALL)
	_sum += q_now * dt
	zone(q_now >= 0.999, dt, stage_pt(stage_rect.size * 0.5))


func _quality() -> float:
	return _sum / maxf(0.001, play_len)


func _drag(_p: Vector2, rel: Vector2) -> void:
	## The picture follows the finger.
	cam = (cam - rel / u_px()).limit_length(2.0)


func _note() -> String:
	return "In the ring %d%% of the time" % roundi(100.0 * _sum / maxf(0.001, pt)) if pt > 0.0 else ""


func _draw_stage(cv: Control, r: Rect2) -> void:
	var u := u_px()
	var c := r.get_center()
	cv.draw_rect(r, UI.SKY)
	# The city pans with the camera, a little slower (depth); a row of
	# lamp posts nearer still, a little faster.
	skyline(cv, Rect2(r.position.x, r.position.y, r.size.x, r.size.y * 0.9), -cam.x * u * 0.6, 11)
	var ground := r.end.y - r.size.y * 0.1 - cam.y * u * 0.15
	cv.draw_rect(Rect2(r.position.x, ground, r.size.x, r.end.y - ground), UI.WINDOW)
	var lamp_gap := 180.0
	var lx := r.position.x + fposmod(-cam.x * u * 1.3, lamp_gap) - lamp_gap
	while lx < r.end.x + lamp_gap:
		var top := ground - r.size.y * 0.42
		cv.draw_line(Vector2(lx, ground), Vector2(lx, top), UI.DIM, 4.0)
		cv.draw_line(Vector2(lx, top), Vector2(lx + 16.0, top), UI.DIM, 4.0)
		cv.draw_circle(Vector2(lx + 16.0, top + 5.0), 9.0, Color(UI.LAMP_WARM, 0.12))
		cv.draw_circle(Vector2(lx + 16.0, top + 4.0), 3.5, Color(UI.LAMP_WARM, 0.8))
		lx += lamp_gap
	# The subject: head and shoulders, with a soft shadow.
	var p := c + (seen() - cam) * u
	var hr := u * 0.12
	cv.draw_circle(p + Vector2(0, hr * 1.4), hr * 2.6, Color(UI.HAZE, 0.45))
	person(cv, p, hr)
	# The viewfinder: thirds, a frame guide and the ring at the centre.
	var thirds := Color(UI.TEXT, 0.1)
	for i in [1, 2]:
		cv.draw_line(Vector2(r.position.x + r.size.x * i / 3.0, r.position.y), Vector2(r.position.x + r.size.x * i / 3.0, r.end.y), thirds, 1.0)
		cv.draw_line(Vector2(r.position.x, r.position.y + r.size.y * i / 3.0), Vector2(r.end.x, r.position.y + r.size.y * i / 3.0), thirds, 1.0)
	var safe := r.grow(-minf(r.size.x, r.size.y) * 0.08)
	var arm := 16.0
	for k in 4:
		var corner := Vector2(safe.position.x if k % 2 == 0 else safe.end.x, safe.position.y if k < 2 else safe.end.y)
		var sx := 1.0 if k % 2 == 0 else -1.0
		var sy := 1.0 if k < 2 else -1.0
		cv.draw_line(corner, corner + Vector2(arm * sx, 0), Color(UI.TEXT, 0.35), 1.5)
		cv.draw_line(corner, corner + Vector2(0, arm * sy), Color(UI.TEXT, 0.35), 1.5)
	var rr := FLAT * wide * u
	var inside := q_now >= 0.999 and playing()
	if inside:
		cv.draw_circle(c, rr, Color(UI.UP, 0.1))
	cv.draw_arc(c, rr, 0.0, TAU, 64, Color(UI.UP if inside else UI.TEXT, 0.95 if inside else 0.5), 3.0 if inside else 1.5, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		cv.draw_line(c + d * (rr + 6.0), c + d * (rr + 18.0), Color(UI.TEXT, 0.6), 2.0)
	# Out of the picture: an arrow at the edge points to them.
	var inner := r.grow(-18.0)
	if not inner.has_point(p):
		var dir := (p - c).normalized()
		var tip := c + dir * _ray_to_edge(inner, c, dir)
		var side := dir.orthogonal() * 9.0
		cv.draw_colored_polygon(PackedVector2Array([tip + dir * 8.0, tip - dir * 8.0 + side, tip - dir * 8.0 - side]), UI.TEXT)
	# The camera's readout along the foot, and how steady right now.
	var fs := Kit.fs_caption()
	var y := r.end.y - 10.0
	cv.draw_string_outline(UI.SEMI, Vector2(r.position.x + 12.0, y), "ISO 400  1/50  f2.8", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(UI.BG, 0.6))
	cv.draw_string(UI.SEMI, Vector2(r.position.x + 12.0, y), "ISO 400  1/50  f2.8", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)
	var bw := minf(r.size.x * 0.3, 140.0)
	var bar := Rect2(r.end.x - bw - 12.0, y - 5.0, bw, 3.0)
	cv.draw_rect(bar, UI.TRACK)
	cv.draw_rect(Rect2(bar.position, Vector2(bw * q_now, 3.0)), UI.UP if inside else UI.TEXT)


static func _ray_to_edge(r: Rect2, c: Vector2, d: Vector2) -> float:
	var tx := INF if is_zero_approx(d.x) else ((r.end.x if d.x > 0 else r.position.x) - c.x) / d.x
	var ty := INF if is_zero_approx(d.y) else ((r.end.y if d.y > 0 else r.position.y) - c.y) / d.y
	return minf(tx, ty)
