extends MiniGame
## Cut on the beat: an editor's timeline. Cuts slide along the video track
## to the playhead on a steady beat (a click you hear, spikes on the audio
## track and a pulse you see); tap anywhere (or Space) as each one reaches
## it, and the monitor cuts to the next shot. Half way the music speeds up
## (the twist). Playable with the sound off: the marks and the pulse carry
## the beat. On time is full marks, a little off less (the pop says early
## or late); a tap with no beat near it costs half a beat, so tapping all
## the time wins nothing. A tap is timed from its press (press_pt).

const BEATS := 24
const GAP := 0.62           # seconds between beats (calm: 1/0.6 longer)
const FAST := 0.8           # after the twist the gap is this much of itself
const FAST_FROM := 12       # the beat the music speeds up at
const LEAD := 1.2           # before the first beat
const WIN := 0.14           # a tap counts this close to a beat (calm: 40% wider)
const SPOT := 0.025         # this close: full marks (calm: wider)
const EDGE := 0.2           # the window's edge scores this
const AHEAD := 3.0          # beats shown coming up

var beats: Array = []       # each beat's time
var marks: Array = []       # -1 not judged yet, else 0..1
var extra := 0              # taps with no beat
var shot := 0               # the monitor's shot (a hit cuts to the next)
var _next_click := 0
var _last_beat := -10.0
var _told := false


func _init() -> void:
	super()
	id = "beat"
	hint = "Click or Space on the beat" if Kit.desktop else "Tap on the beat"
	hint_icon = "film-strip" if Kit.desktop else "hand-tap"
	how = "%s as each cut reaches the playhead. Speeds up half way." % MiniGame.tap_word()
	uses_key = true
	key_hint = "Space:or click"


func gap() -> float:
	return GAP / spd


func gap_at(i: int) -> float:
	## The gap before beat i+1 (after the twist, shorter).
	return gap() * (FAST if i >= FAST_FROM else 1.0)


func _reset() -> void:
	beats = []
	marks = []
	var at := LEAD
	for i in BEATS:
		beats.append(at)
		marks.append(-1.0)
		at += gap_at(i)
	extra = 0
	shot = 0
	_told = false
	_next_click = 0
	_last_beat = -10.0
	play_len = float(beats[BEATS - 1]) + 0.8


func window() -> float:
	return WIN * wide


func _step(_dt: float) -> void:
	while _next_click < BEATS and pt >= float(beats[_next_click]):
		_last_beat = float(beats[_next_click])
		_next_click += 1
		_sfx("tap")
	if not _told and pt >= float(beats[FAST_FROM - 2]):
		_told = true
		announce("The music speeds up")
	# A beat whose window has passed with no tap is a miss.
	for i in BEATS:
		if float(marks[i]) < 0.0 and pt > float(beats[i]) + window():
			marks[i] = 0.0
			streak = 0
			pop("Miss", cut_point(), UI.SUB)


func _quality() -> float:
	var s := 0.0
	for m in marks:
		s += maxf(0.0, float(m))
	return (s - 0.5 * extra) / float(BEATS)


func _note() -> String:
	var n := 0
	for m in marks:
		if float(m) >= 0.97:
			n += 1
	return "%d of %d cuts spot on" % [n, BEATS]


func beat_score(d: float) -> float:
	## d: seconds off the beat. 1 within SPOT, EDGE at the window's edge.
	var spot := SPOT * wide
	if d <= spot:
		return 1.0
	return 1.0 - (1.0 - EDGE) * (d - spot) / (window() - spot)


func _tap() -> void:
	var now := press_pt()
	var best := -1
	var bd := INF
	for i in BEATS:
		if float(marks[i]) >= 0.0:
			continue
		var d := absf(now - float(beats[i]))
		if d <= window() and d < bd:
			best = i
			bd = d
	if best < 0:
		extra += 1
		streak = 0
		pop("Off beat", cut_point(), UI.SUB)
		return
	var q := beat_score(bd)
	marks[best] = q
	shot += 1
	hit(q, cut_point(), "early" if now < float(beats[best]) else "late")


func _press(_p: Vector2) -> void:
	_tap()


func _key(down_now: bool) -> void:
	if down_now:
		_tap()


# ---- the look ---------------------------------------------------------------

func _parts(r: Rect2) -> Array:
	## [monitor, timeline] in stage coords: the timeline low (near the
	## thumb), the monitor centred in the room above it.
	if _low(r):
		# A split screen or a phone sideways: the shot beside the timeline.
		var h := r.size.y - 12.0
		var w := minf(h * 16.0 / 9.0, r.size.x * 0.4)
		var th := minf(132.0, r.size.y)
		var m := Rect2(r.position.x + 6.0, r.get_center().y - w * 4.5 / 16.0, w, w * 9.0 / 16.0)
		return [m, Rect2(m.end.x + 14.0, r.get_center().y - th * 0.5, r.end.x - m.end.x - 14.0, th)]
	var tl_h := 132.0
	var tl := Rect2(r.position.x, r.end.y - tl_h - minf(40.0, r.size.y * 0.06), r.size.x, tl_h)
	var room := tl.position.y - r.position.y - 40.0
	var mw := minf(minf(r.size.x - 32.0, room * 16.0 / 9.0), 560.0)
	var mh := mw * 9.0 / 16.0
	var mon := Rect2(r.get_center().x - mw * 0.5, maxf(r.position.y + 10.0, tl.position.y - 40.0 - mh - minf(60.0, (room - mh) * 0.3)), mw, mh)
	return [mon, tl]


static func _low(r: Rect2) -> bool:
	return r.size.y < 260.0 and r.size.x > r.size.y * 1.6


func cut_point() -> Vector2:
	## Where the playhead meets the video track, in game coords (hits pop there).
	var tl: Rect2 = _parts(Rect2(Vector2.ZERO, stage_rect.size))[1]
	return stage_rect.position + Vector2(tl.position.x + tl.size.x * 0.28, tl.position.y + (40.0 if tl.size.y >= 132.0 else tl.size.y * 0.5))


func word_at(at: Vector2) -> Vector2:
	## A word for a cut sits just above the timeline (cut_point is 40 into
	## it; a word is drawn 28 over its spot), clear of the ruler and playhead.
	return at - Vector2(0.0, 18.0)


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.BG)
	var parts := _parts(r)
	var since := pt - _last_beat if playing() else 10.0
	var pulse := clampf(1.0 - since / 0.3, 0.0, 1.0)
	_monitor(cv, parts[0], pulse)
	_timeline(cv, parts[1], pulse)


func _monitor(cv: Control, m: Rect2, pulse: float) -> void:
	## The program monitor: the current shot, which cuts on each hit; a thin
	## frame that brightens on the beat and four dots for the bar.
	cv.draw_rect(m, UI.SKY)
	var kind := shot % 3
	var u := m.size.y
	if kind == 0:
		# Wide: the city and the presenter small.
		skyline(cv, Rect2(m.position.x, m.position.y, m.size.x, m.size.y * 0.95), 30.0 + shot * 40.0, 23)
		cv.draw_rect(Rect2(m.position.x, m.end.y - u * 0.08, m.size.x, u * 0.08), UI.WINDOW)
		person(cv, Vector2(m.position.x + m.size.x * 0.62, m.position.y + u * 0.5), u * 0.08)
	elif kind == 1:
		# Close-up.
		cv.draw_rect(m, UI.WINDOW)
		person(cv, Vector2(m.get_center().x, m.position.y + u * 0.36), u * 0.2)
	else:
		# Cutaway: a desk with a laptop and a mug.
		skyline(cv, Rect2(m.position.x, m.position.y, m.size.x, m.size.y * 0.6), 200.0 + shot * 20.0, 41)
		cv.draw_rect(Rect2(m.position.x, m.position.y + u * 0.6, m.size.x, u * 0.4), UI.RAISED)
		var lap := Rect2(m.get_center().x - u * 0.3, m.position.y + u * 0.32, u * 0.5, u * 0.3)
		rrect(cv, lap, 3.0, UI.DIM)
		cv.draw_rect(lap.grow(-4.0), Color(UI.TEXT, 0.25))
		cv.draw_rect(Rect2(lap.position.x - u * 0.05, lap.end.y, lap.size.x + u * 0.1, u * 0.03), UI.SUB)
		var mug := Vector2(lap.end.x + u * 0.18, lap.end.y - u * 0.08)
		cv.draw_rect(Rect2(mug, Vector2(u * 0.08, u * 0.1)), UI.TEXT)
		cv.draw_arc(mug + Vector2(u * 0.09, u * 0.05), u * 0.03, -PI * 0.5, PI * 0.5, 10, UI.TEXT, 2.0)
	# What spilt past the monitor's edge is masked off (the stage is flat BG).
	var r := Rect2(Vector2.ZERO, _stage.size)
	cv.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, m.position.y - r.position.y), UI.BG)
	cv.draw_rect(Rect2(r.position.x, m.end.y, r.size.x, r.end.y - m.end.y), UI.BG)
	cv.draw_rect(Rect2(r.position.x, m.position.y, m.position.x - r.position.x, m.size.y), UI.BG)
	cv.draw_rect(Rect2(m.end.x, m.position.y, r.end.x - m.end.x, m.size.y), UI.BG)
	MiniGame.rrect_line(cv, m.grow(5.0), 8.0, UI.RAISED, 6.0)
	cv.draw_rect(m, Color(UI.TEXT, 0.15 + 0.6 * pulse), false, 2.0)
	# A white flash on a fresh cut (fades, even with Reduce motion).
	if shot > 0 and pulse > 0.6:
		cv.draw_rect(m, Color(UI.TEXT, 0.12 * (pulse - 0.6) / 0.4))
	var nb := _next_click - 1
	for i in (0 if _low(r) else 4):   # no room under a small picture; its frame still flashes
		var on := playing() and nb >= 0 and nb % 4 == i
		var dp := Vector2(m.get_center().x + (i - 1.5) * 18.0, m.end.y + 20.0)
		cv.draw_circle(dp, 4.0 + (0.0 if reduced or not on else 1.5 * pulse), UI.TEXT if on else UI.TRACK)


func _timeline(cv: Control, tl: Rect2, pulse: float) -> void:
	## A ruler, the video track (clips between the cuts), the audio track
	## (the beat's spikes), and the playhead with its cut line.
	cv.draw_rect(tl, UI.PANEL)
	var cut_x := tl.position.x + tl.size.x * 0.28
	var px := (tl.end.x - 16.0 - cut_x) / AHEAD     # pixels per beat
	var ruler := Rect2(tl.position.x, tl.position.y, tl.size.x, 18.0)
	var v1 := Rect2(tl.position.x, tl.position.y + 22.0, tl.size.x, 44.0)
	var a1 := Rect2(tl.position.x, v1.end.y + 6.0, tl.size.x, 40.0)
	var short := tl.size.y < 132.0   # the cuts matter most: only the video track
	if short:
		v1 = Rect2(tl.position.x, tl.get_center().y - 22.0, tl.size.x, 44.0)
	var tg := gap()
	# The ruler: a tick every half beat, scrolling.
	var shift := fposmod(-pt / tg * px, px * 0.5)
	var hx := ruler.position.x + shift - px
	var n := 0
	while hx < ruler.end.x and not short:
		if hx >= tl.position.x:
			cv.draw_line(Vector2(hx, ruler.end.y - 6.0), Vector2(hx, ruler.end.y), Color(UI.TEXT, 0.25), 1.0)
		hx += px * 0.25
		n += 1
	if not short:
		cv.draw_line(Vector2(tl.position.x, ruler.end.y), Vector2(tl.end.x, ruler.end.y), Color(UI.TEXT, 0.12), 1.0)
	cv.draw_rect(v1, UI.WINDOW)
	if not short:
		cv.draw_rect(a1, UI.WINDOW)
	var fs := Kit.fs_caption()
	cv.draw_string(UI.SEMI, Vector2(v1.position.x + 6.0, v1.position.y + UI.SEMI.get_ascent(fs) + 2.0), "V1", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.DIM)
	if not short:
		cv.draw_string(UI.SEMI, Vector2(a1.position.x + 6.0, a1.position.y + UI.SEMI.get_ascent(fs) + 2.0), "A1", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.DIM)
	# Where a beat sits on screen: by time, at the playhead now.
	var x_of := func(at: float) -> float: return cut_x + (at - pt) / tg * px
	# Clips: one between each pair of cuts, shaded in turn.
	for i in range(-1, BEATS):
		var x0: float = x_of.call(float(beats[i]) if i >= 0 else 0.0)
		var x1: float = x_of.call(float(beats[i + 1]) if i + 1 < BEATS else play_len + 2.0)
		if x1 < tl.position.x or x0 > tl.end.x:
			continue
		var clip := Rect2(x0 + 1.5, v1.position.y + 4.0, maxf(0.0, x1 - x0 - 3.0), v1.size.y - 8.0)
		clip = clip.intersection(v1)
		if clip.size.x <= 1.0:
			continue
		rrect(cv, clip, 4.0, UI.HAZE if (i + 1) % 2 == 0 else UI.RAISED)
		if clip.size.x > 30.0:
			cv.draw_rect(Rect2(clip.position.x + 5.0, clip.position.y + 6.0, minf(22.0, clip.size.x - 10.0), clip.size.y - 12.0), Color(UI.TEXT, 0.12))
	# Audio: a soft wave with a spike on each beat.
	var mid_y := a1.get_center().y
	var x := a1.position.x
	while x < a1.end.x and not short:
		var at: float = pt + (x - cut_x) / px * tg
		var b := 0.0
		for i in BEATS:
			var d := absf(at - float(beats[i]))
			if d < 0.12:
				b = maxf(b, 1.0 - d / 0.12)
		var h := 3.0 + 4.0 * absf(sin(at * 23.0)) + 14.0 * b
		cv.draw_line(Vector2(x, mid_y - h), Vector2(x, mid_y + h), Color(UI.SUB, 0.45 + 0.4 * b), 2.0)
		x += 4.0
	# The cuts: a line on the video track at each beat, judged ones marked.
	for i in BEATS:
		var bx: float = x_of.call(float(beats[i]))
		if bx < tl.position.x - (0.0 if _low(Rect2(Vector2.ZERO, stage_rect.size)) else 10.0) or bx > tl.end.x + 4.0:
			continue
		var m := float(marks[i])
		var col := Color(UI.TEXT, 0.9)
		if m >= 0.97:
			col = UI.UP
		elif m > 0.0:
			col = Color(UI.TEXT, 0.35 + 0.65 * m)
		elif m == 0.0:
			col = UI.DIM
		cv.draw_line(Vector2(bx, v1.position.y - 2.0), Vector2(bx, v1.end.y + 2.0), col, 4.0 if i % 4 == 0 else 3.0)
		cv.draw_colored_polygon(PackedVector2Array([Vector2(bx - 6, v1.position.y - 4), Vector2(bx + 6, v1.position.y - 4), Vector2(bx, v1.position.y + 4)]), col)
		if m > 0.0:
			cv.draw_circle(Vector2(bx, v1.end.y - 8.0), 4.0, col)
	# The playhead, bright on the beat.
	if pulse > 0.0:
		cv.draw_line(Vector2(cut_x, tl.position.y), Vector2(cut_x, tl.end.y), Color(UI.TEXT, 0.12 * pulse), 10.0)
	cv.draw_line(Vector2(cut_x, tl.position.y + 2.0), Vector2(cut_x, tl.end.y - 2.0), Color(UI.TEXT, 0.6 + 0.4 * pulse), 2.0)
	var tri := 7.0
	cv.draw_colored_polygon(PackedVector2Array([Vector2(cut_x - tri, tl.position.y), Vector2(cut_x + tri, tl.position.y), Vector2(cut_x, tl.position.y + 10.0)]), UI.TEXT)
