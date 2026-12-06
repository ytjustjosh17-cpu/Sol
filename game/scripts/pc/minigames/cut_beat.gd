extends MiniGame
## Cut on the beat: a steady beat (a click you hear and a pulse you see);
## cut marks slide along the film strip to the cut line. Tap anywhere (or
## Space) as each one reaches it. Playable with the sound off: the marks and
## the pulse carry the beat. On time is full marks, a little off less; a tap
## with no beat near it costs half a beat, so tapping all the time wins
## nothing.

const BEATS := 32
const GAP := 0.62           # seconds between beats (calm: 1/0.6 longer)
const LEAD := 1.2           # before the first beat
const WIN := 0.16           # a tap counts this close to a beat (calm: 40% wider)
const SPOT := 0.06          # this close: full marks (calm: wider)
const AHEAD := 3.0          # beats shown coming up

var beats: Array = []       # each beat's time
var marks: Array = []       # -1 not judged yet, else 0..1
var extra := 0              # taps with no beat
var _next_click := 0
var _last_beat := -10.0


func _init() -> void:
	super()
	id = "beat"
	hint = "Click or Space on the beat" if Kit.desktop else "Tap on the beat"
	hint_icon = "film-strip" if Kit.desktop else "hand-tap"
	how = "Cut marks slide to the line. %s as each one reaches it." % MiniGame.tap_word()
	uses_key = true


func gap() -> float:
	return GAP / spd


func _reset() -> void:
	beats = []
	marks = []
	for i in BEATS:
		beats.append(LEAD + i * gap())
		marks.append(-1.0)
	extra = 0
	_next_click = 0
	_last_beat = -10.0
	play_len = LEAD + (BEATS - 1) * gap() + 0.8


func window() -> float:
	return WIN * wide


func _step(_dt: float) -> void:
	while _next_click < BEATS and pt >= float(beats[_next_click]):
		_last_beat = float(beats[_next_click])
		_next_click += 1
		_sfx("tap")
	# A beat whose window has passed with no tap is a miss.
	for i in BEATS:
		if float(marks[i]) < 0.0 and pt > float(beats[i]) + window():
			marks[i] = 0.0


func _quality() -> float:
	var s := 0.0
	for m in marks:
		s += maxf(0.0, float(m))
	return (s - 0.5 * extra) / float(BEATS)


func _tap() -> void:
	var best := -1
	var bd := INF
	for i in BEATS:
		if float(marks[i]) >= 0.0:
			continue
		var d := absf(pt - float(beats[i]))
		if d <= window() and d < bd:
			best = i
			bd = d
	if best < 0:
		extra += 1
		return
	var spot := SPOT * wide
	marks[best] = 1.0 if bd <= spot else 1.0 - 0.7 * (bd - spot) / (window() - spot)


func _press(_p: Vector2) -> void:
	_tap()


func _key(down_now: bool) -> void:
	if down_now:
		_tap()


func _draw_stage(cv: Control, r: Rect2) -> void:
	cv.draw_rect(r, UI.SKY)
	var since := pt - _last_beat if playing() else 10.0
	var pulse := clampf(1.0 - since / 0.3, 0.0, 1.0)
	# The pulse: a disc that flashes (and swells, unless motion is reduced) on each beat.
	var u := minf(r.size.x, r.size.y)
	var pr := clampf(u * 0.16, 30.0, 70.0)
	var block := pr * 2.5 + 40.0 + 96.0
	var y0 := r.position.y + maxf(16.0, (r.size.y - block) * 0.5)
	var pc := Vector2(r.get_center().x, y0 + pr * 1.25)
	var grow := 1.0 if reduced else 1.0 + 0.18 * pulse
	cv.draw_circle(pc, pr * grow, Color(UI.TEXT, 0.12 + 0.75 * pulse))
	cv.draw_arc(pc, pr * 1.25, 0.0, TAU, 64, Color(UI.TEXT, 0.25 + 0.5 * pulse), 2.0, true)
	# Four dots for the bar: which beat of four this is.
	var nb := _next_click - 1
	for i in 4:
		var on := playing() and nb >= 0 and nb % 4 == i
		cv.draw_circle(pc + Vector2((i - 1.5) * 18.0, pr * 1.25 + 22.0), 4.0, UI.TEXT if on else UI.TRACK)
	# The film strip: sprocket holes, cut marks coming in, the cut line.
	var sh := 96.0
	var strip := Rect2(r.position.x, minf(pc.y + pr * 1.25 + 40.0, r.end.y - sh - 4.0), r.size.x, sh)
	cv.draw_rect(strip, UI.WINDOW)
	var cut_x := strip.position.x + strip.size.x * 0.28
	var px := (strip.end.x - 16.0 - cut_x) / AHEAD     # pixels per beat
	var hole_gap := px / 2.0
	var shift := fposmod(-pt / gap() * px, hole_gap)
	var hx := strip.position.x + shift - hole_gap
	while hx < strip.end.x:
		cv.draw_rect(Rect2(hx, strip.position.y + 6.0, 10.0, 8.0), UI.BG)
		cv.draw_rect(Rect2(hx, strip.end.y - 14.0, 10.0, 8.0), UI.BG)
		hx += hole_gap
	for i in BEATS:
		var bx := cut_x + (float(beats[i]) - pt) / gap() * px
		if bx < strip.position.x - 20.0 or bx > strip.end.x + 4.0:
			continue
		var m := float(marks[i])
		var top := strip.position.y + 20.0
		var bot := strip.end.y - 20.0
		var col := Color(UI.TEXT, 0.85)
		if m > 0.0:
			col = Color(UI.TEXT, 0.35 + 0.65 * m)
		elif m == 0.0:
			col = UI.DIM
		var w := 4.0 if i % 4 == 0 else 3.0
		cv.draw_line(Vector2(bx, top), Vector2(bx, bot), col, w)
		if i % 4 == 0:
			cv.draw_colored_polygon(PackedVector2Array([Vector2(bx - 6, top - 2), Vector2(bx + 6, top - 2), Vector2(bx, top + 6)]), col)
		if m > 0.0:
			cv.draw_circle(Vector2(bx, (top + bot) * 0.5), 6.0, col)
	# The cut line, bright on the beat.
	cv.draw_line(Vector2(cut_x, strip.position.y - 8.0), Vector2(cut_x, strip.end.y + 8.0), Color(UI.TEXT, 0.5 + 0.5 * pulse), 2.0)
	var tri := 7.0
	cv.draw_colored_polygon(PackedVector2Array([Vector2(cut_x - tri, strip.position.y - 14.0), Vector2(cut_x + tri, strip.position.y - 14.0), Vector2(cut_x, strip.position.y - 4.0)]), UI.TEXT)
