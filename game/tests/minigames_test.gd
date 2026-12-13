extends SceneTree
## The Camera's six recording mini-games (1.7), played by bots through real
## taps and drags (with a few pixels of wobble), on the game's own clock:
## for each game a perfect bot scores 95+, doing nothing (and the lazy
## tricks: holding, spamming, parking) scores 20 or less, calm is easier (a
## so-so bot scores more, a perfect one still 95+), `finished` fires once,
## no round runs past 45 s, every control is at least 48 units and inside
## the game on phone and computer sizes. Also the picker and the bonus.
##   $G --headless --path . -s res://tests/minigames_test.gd
## Run with touch emulation like the other touch suites (check_all lane d).
## With --shots=<dir> (and a display, e.g. xvfb-run --resolution 390x844),
## it also renders each game mid-play, the 3-2-1 and a result card.

var fails := 0
var MG: GDScript
var shots := ""
var only: Array = []
var seed_base := 3            # --seed=N plays every round from another seed
var dist := 0                 # --dist=N: print each game's score spread over N rounds, no checks
var host_rect := Rect2(8, 8, 390, 720)
var K := {}                  # MiniGame's constants (read at run time: naming the
							 # class here would compile it before the autoloads exist)
const DT := 1.0 / 60.0
const IDLE_MAX := 20
const PERFECT_MIN := 95


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--shots="):
			shots = String(a).get_slice("=", 1)
		if String(a).begins_with("--seed="):
			seed_base = int(String(a).get_slice("=", 1))
		if String(a).begins_with("--dist="):
			dist = int(String(a).get_slice("=", 1))
		if String(a).begins_with("--only="):
			only = Array(String(a).get_slice("=", 1).split(","))
	create_timer(600.0).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	MG = load("res://scripts/pc/minigames/mini_games.gd")
	K = (load("res://scripts/pc/minigames/mini_game.gd") as GDScript).get_script_constant_map()
	Engine.max_fps = 0   # the rounds run on their own clock; frames only to draw
	if only.is_empty():
		only = MG.IDS.duplicate()
	if shots != "":
		await _shots()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	if dist > 0:
		await _dist(dist)
		print("Failures: ", fails)
		quit(0)
		return
	_picker()
	for id in only:
		await _game(String(id))
	await _sizes()
	await _bonus()
	await _keys()
	await _controls()
	await _clock()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# ---- the picker -------------------------------------------------------------

func _picker() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var last := ""
	var seen := {}
	var repeat := false
	for i in 600:
		var p: String = MG.pick(rng, last)
		repeat = repeat or p == last
		seen[p] = true
		last = p
	_ok(not repeat, "picker: never the same game twice in a row")
	_ok(seen.size() == 6, "picker: all six come up (%d)" % seen.size())
	_ok(MG.names.size() == 6 and String(MG.names["beat"]) != "", "picker: six names")
	for id in only:
		var g = MG.make(String(id))
		_ok(g != null and g.id == String(id), "make(%s) gives that game" % id)
		if g != null:
			g.free()
	_ok(MG.make("nope") == null, "make(): an unknown id gives null")


# ---- input ------------------------------------------------------------------

func _ev_button(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _ev_move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


class Finger:
	## One finger on the game, in game coords, with a few pixels of wobble
	## on every event (a real thumb never lands or holds still).
	var g: Control
	var rng: RandomNumberGenerator
	var t: SceneTree
	var down := false
	var at := Vector2.ZERO      # where the finger is (game coords, with wobble)
	var wob := 3.0

	func _init(game: Control, r: RandomNumberGenerator, tree: SceneTree) -> void:
		g = game
		rng = r
		t = tree

	func _w() -> Vector2:
		return Vector2(rng.randf_range(-wob, wob), rng.randf_range(-wob, wob))

	func press(p: Vector2) -> void:
		at = p + _w()
		down = true
		t.call("_ev_button", g.position + at, true)

	func move_to(p: Vector2) -> void:
		var to := p + _w()
		t.call("_ev_move", g.position + to, to - at)
		at = to

	func move_by(d: Vector2) -> void:
		## Moves the finger by d, give or take the wobble.
		var to := at + d + _w() * 0.5
		t.call("_ev_move", g.position + to, to - at)
		at = to

	func release() -> void:
		if down:
			down = false
			t.call("_ev_button", g.position + at + _w(), false)

	func tap(p: Vector2) -> void:
		press(p)
		move_to(p + Vector2(2, 1))
		release()


# ---- playing a round --------------------------------------------------------

func _new_game(id: String, calm: bool, seed_n: int, rect := host_rect) -> Control:
	var g: Control = MG.make(id)
	g.manual = true
	g.seed_n = seed_n
	g.position = rect.position
	g.size = rect.size
	g.sound_hook = func(_n: String) -> void: pass
	root.add_child(g)
	g.setup(calm, 0.0)
	g.reduced = false
	g.start()
	return g


func _play(id: String, calm: bool, kind: String, seed_n := 3, reduced := false, rect := host_rect) -> Dictionary:
	var g := _new_game(id, calm, seed_n, rect)
	g.reduced = reduced
	var got: Array = []
	g.finished.connect(func(s: int) -> void: got.append(s))
	var brng := RandomNumberGenerator.new()
	brng.seed = 1000 + seed_n
	var f := Finger.new(g, brng, self)
	var st := {}
	var steps := 0
	var banner_seen := false
	var banner_clear := true
	while g.state != K.DONE and g.t < 70.0:
		if g.state == K.PLAY:
			_bot(id, kind, g, f, st, brng)
		g.advance(DT)
		if g.state == K.PLAY and g.banner_on():
			banner_seen = true
			# pt2 6: on a wide or short stage the banner sits over the
			# instruction line, never over the play.
			if g.banner_low() and g.banner_rect().end.y > g.stage_rect.position.y + 4.0:
				banner_clear = false
		steps += 1
		if steps % 30 == 0:
			await process_frame
	f.release()
	var t_end: float = g.t
	for i in 120:   # more frames after the end: `finished` must not fire again
		g.advance(DT)
	await process_frame
	var out := {"score": g.score, "count": got.size(), "t": t_end, "sig": got[0] if got.size() > 0 else -1, "fc": g.finished_count,
		"twist": String(g._banner), "best": int(g.best_streak), "note": String(g.result_note()), "pops": g.hits.size(),
		"banner_seen": banner_seen, "banner_clear": banner_clear, "banner_low": g.banner_low()}
	g.queue_free()
	await process_frame
	return out


func _game(id: String) -> void:
	var name := String(MG.names[id])
	var res := {}
	for calm in [false, true]:
		for kind in ["perfect", "idle", "hold", "spam", "park"]:
			var r: Dictionary = await _play(id, calm, kind, seed_base)
			res[kind + ("_calm" if calm else "")] = r
	var line := ""
	for k in res:
		line += "%s %d (%.0f s)  " % [k, int(res[k]["score"]), float(res[k]["t"])]
	print("INFO  %s: %s" % [name, line])
	for calm in [false, true]:
		var c := "_calm" if calm else ""
		var w := " (calm)" if calm else ""
		_ok(int(res["perfect" + c]["score"]) >= PERFECT_MIN, "%s%s: a perfect run scores %d+ (%d)" % [name, w, PERFECT_MIN, res["perfect" + c]["score"]])
		for lazy in ["idle", "hold", "spam", "park"]:
			_ok(int(res[lazy + c]["score"]) <= IDLE_MAX, "%s%s: %s scores %d or less (%d)" % [name, w, lazy, IDLE_MAX, res[lazy + c]["score"]])
		for k in ["perfect", "idle"]:
			var r: Dictionary = res[k + c]
			_ok(int(r["count"]) == 1 and int(r["fc"]) == 1 and int(r["sig"]) == int(r["score"]), "%s%s: `finished` fires once with the score (%s)" % [name, w, k])
			_ok(float(r["t"]) <= K.MAX_S, "%s%s: %s ends within %d s (%.1f)" % [name, w, k, int(K.MAX_S), r["t"]])
		var cap := ROUND_MAX_S * (1.3 if calm else 1.0)   # calm plays slower
		_ok(float(res["perfect" + c]["t"]) <= cap, "%s%s: a round is short, %d s or less from Record to the card (%.1f)" % [name, w, int(cap), res["perfect" + c]["t"]])
	var rr: Dictionary = await _play(id, false, "perfect", seed_base, true)
	_ok(int(rr["score"]) >= PERFECT_MIN, "%s: still playable with Reduce motion (%d)" % [name, rr["score"]])
	var pf: Dictionary = res["perfect"]
	_ok(String(pf["twist"]) != "", "%s: a twist turns up part way (%s)" % [name, pf["twist"]])
	_ok(int(pf["best"]) >= 3, "%s: good play builds a streak (best %d)" % [name, pf["best"]])
	_ok(String(pf["note"]) != "", "%s: the result card has a line (%s)" % [name, pf["note"]])
	for rect in [LAND_RECT, WIDE_RECT]:
		var lr: Dictionary = await _play(id, false, "perfect", seed_base, false, rect)
		_ok(bool(lr["banner_seen"]) and bool(lr["banner_low"]) and bool(lr["banner_clear"]), "%s: held sideways (%dx%d) the twist's banner sits over the instruction line, clear of the play" % [name, int(rect.size.x), int(rect.size.y)])
	await _fair(id)


# ---- fair: simulated players with human limits --------------------------------
# A human (PLAN_1.8 part 3): sees things about 250 ms late (give or take 50),
# a hand that is a few pixels off and eases towards where it aims, taps a
# few hundredths of a second either side of the moment they aim for, and
# some prediction of where a moving thing is going. A careless player is
# later, shakier, slower and now and then not looking. The two are the same
# for all six games; only the games' own numbers are tuned to them.

const PERSONA := {
	"human": {"lag": 0.25, "lag_sd": 0.05, "aim_px": 4.0, "time_sd": 0.045, "bias": 0.0, "gain": 7.0, "hand": 1.6, "predict": 0.6, "lapse": 0.0, "tol_px": 5.0},
	"careless": {"lag": 0.4, "lag_sd": 0.1, "aim_px": 10.0, "time_sd": 0.1, "bias": 0.03, "gain": 3.5, "hand": 0.9, "predict": 0.2, "lapse": 0.12, "tol_px": 16.0},
}
const HUMAN_LO := 78           # a human's average, every game, both sizes: near the robot's 85
const HUMAN_HI := 94           # 1.9.2: a near-perfect take reads as 100 (MiniGame.TOP), so a little higher
const CARELESS_GAP := 10       # a careless player at least this far under a human
const CARELESS_MIN := 25       # and still not hopeless
const ROUND_MAX_S := 26.0      # Record's 3-2-1, play and the card
const FAIR_SEEDS := 6
const SMALL_RECT := Rect2(4, 4, 320, 396)   # a 320x568 phone's Camera window under its title, over the bar
const LAND_RECT := Rect2(4, 4, 600, 260)    # a phone held sideways: the take covers the window
const WIDE_RECT := Rect2(4, 4, 836, 382)    # a big phone held sideways (844x390, pt2 6)
const HUMAN_FLOOR := 58                     # a human's worst round, over the rounds _fair plays


func _avg(id: String, kind: String, calm: bool, rect: Rect2, n: int, from: int) -> Array:
	## [average, scores] over n rounds from seed `from`.
	var got: Array = []
	var sum := 0
	for i in n:
		var r: Dictionary = await _play(id, calm, kind, from + i, false, rect)
		sum += int(r["score"])
		got.append(int(r["score"]))
	return [roundi(float(sum) / float(n)), got]


func _fair(id: String) -> void:
	## A human scores well (78 to 92 on average, on the test's phone and a
	## small phone's window); a careless player clearly less but not
	## hopeless; calm helps both; a perfect run is 95+ (above).
	var name := String(MG.names[id])
	var h: Array = await _avg(id, "human", false, host_rect, FAIR_SEEDS, seed_base)
	_ok(int(h[0]) >= HUMAN_LO and int(h[0]) <= HUMAN_HI, "%s: a human scores %d to %d (%d: %s)" % [name, HUMAN_LO, HUMAN_HI, h[0], str(h[1])])
	var hs: Array = await _avg(id, "human", false, SMALL_RECT, 3, seed_base + 20)
	_ok(int(hs[0]) >= HUMAN_LO - 3 and int(hs[0]) <= HUMAN_HI, "%s: and on a small phone (%d: %s)" % [name, hs[0], str(hs[1])])
	var hl: Array = await _avg(id, "human", false, LAND_RECT, 3, seed_base + 40)
	_ok(int(hl[0]) >= HUMAN_LO - 3 and int(hl[0]) <= HUMAN_HI, "%s: and on a phone held sideways (%d: %s)" % [name, hl[0], str(hl[1])])
	var worst := 100
	for v in h[1] + hs[1] + hl[1]:
		worst = mini(worst, int(v))
	_ok(worst >= HUMAN_FLOOR, "%s: a human's worst round is still fair, %d+ (%d)" % [name, HUMAN_FLOOR, worst])
	var c: Array = await _avg(id, "careless", false, host_rect, 4, seed_base)
	_ok(int(c[0]) <= int(h[0]) - CARELESS_GAP and int(c[0]) >= CARELESS_MIN, "%s: a careless player scores less, not nothing (%d: %s)" % [name, c[0], str(c[1])])
	var hc: Array = await _avg(id, "human", true, host_rect, 3, seed_base)
	var cc: Array = await _avg(id, "careless", true, host_rect, 4, seed_base)
	_ok(int(cc[0]) >= int(c[0]) + 5 and int(hc[0]) >= mini(97, int(h[0]) + 2), "%s: calm is easier (human %d to %d, careless %d to %d)" % [name, h[0], hc[0], c[0], cc[0]])
	# 1.8 (pt2 1): a Calm round counts Data.VID_CALM_SHARE of its score, so
	# a careful player gains nothing from Calm (it is there for who needs it).
	var share := float((load("res://scripts/data.gd") as GDScript).get_script_constant_map()["VID_CALM_SHARE"])
	var hcc := int(floor(float(hc[0]) * share + 0.0001))
	_ok(hcc <= int(h[0]), "%s: a careful player's Calm take counts no more than without Calm (%d counts %d, against %d)" % [name, hc[0], hcc, h[0]])


func _dist(n: int) -> void:
	## --dist=N: every game's scores over N rounds for each player, no checks
	## (the tables in the 1.8 report).
	for id in only:
		for row in [["human", false, host_rect], ["human", false, SMALL_RECT], ["human", false, LAND_RECT], ["careless", false, host_rect], ["human", true, host_rect], ["careless", true, host_rect]]:
			var a: Array = await _avg(String(id), String(row[0]), bool(row[1]), row[2], n, 100)
			var sc: Array = a[1]
			sc.sort()
			var sd := 0.0
			for v in sc:
				sd += pow(float(v) - float(a[0]), 2.0)
			print("DIST  %-16s %-8s %-5s %3dx%-3d avg %3d  sd %4.1f  min %3d  med %3d  max %3d" % [MG.names[id], row[0], "calm" if row[1] else "", int((row[2] as Rect2).size.x), int((row[2] as Rect2).size.y), a[0], sqrt(sd / sc.size()), sc[0], sc[sc.size() / 2], sc[-1]])


# ---- the bots ---------------------------------------------------------------

func _bot(id: String, kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	## kind: perfect, human, careless (PERSONA), idle, hold (a finger held
	## still all round), spam (taps every other frame), park (a finger
	## dragged once to the middle of things and left).
	if kind == "idle":
		return
	var mid: Vector2 = g.stage_rect.get_center()
	if kind == "hold":
		if not f.down:
			f.press(mid)
		elif g.uses_key == false:
			f.move_by(Vector2.ZERO)
		return
	if kind == "spam":
		st["n"] = int(st.get("n", 0)) + 1
		if int(st["n"]) % 2 == 0:
			f.tap(mid)
		return
	if PERSONA.has(kind) and not st.has("p"):
		var p: Dictionary = (PERSONA[kind] as Dictionary).duplicate()
		p["L"] = maxf(0.12, rng.randfn(float(p["lag"]), float(p["lag_sd"])))   # this player's lag today
		st["p"] = p
	match id:
		"steady":
			_bot_steady(kind, g, f, st, rng)
		"focus":
			_bot_focus(kind, g, f, st, rng)
		"take":
			_bot_take(kind, g, f, st, rng)
		"light":
			_bot_light(kind, g, f, st, rng)
		"sound":
			_bot_sound(kind, g, f, st, rng)
		"beat":
			_bot_beat(kind, g, f, st, rng)


func _seen(st: Dictionary, key: String, v: Variant, lag_s: float) -> Variant:
	## What a player sees `lag_s` late (the history kept for 1.5 s).
	var h: Array = st.get(key, [])
	h.append(v)
	while h.size() > 90:
		h.pop_front()
	st[key] = h
	return h[maxi(0, h.size() - 1 - int(round(lag_s / DT)))]


func _wander(st: Dictionary, key: String, rng: RandomNumberGenerator, px: float) -> Vector2:
	## A hand's aim error: a slow random walk, at most `px` pixels.
	var a: Vector2 = st.get(key, Vector2.ZERO)
	a = (a + Vector2(rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0)) * px * 0.15).limit_length(px)
	st[key] = a
	return a


func _track2(g: Control, st: Dictionary, rng: RandomNumberGenerator, now: Vector2, cur: Vector2, u: float) -> Vector2:
	## Where a human's hand moves the aim this frame (in the game's units,
	## `u` pixels each): late by their lag, predicting a little of the
	## motion, a few pixels off, easing there.
	var p: Dictionary = st["p"]
	var L: float = p["L"]
	var s0: Vector2 = _seen(st, "s0", now, L)
	var s1: Vector2 = _seen(st, "s1", now, L + 0.1)
	var want := s0 + (s0 - s1) / 0.1 * L * float(p["predict"]) + _wander(st, "aim", rng, float(p["aim_px"])) / u
	if rng.randf() < float(p["lapse"]) * DT:
		st["away"] = g.pt + 0.5   # looks away for half a second
	if g.pt < float(st.get("away", -1.0)):
		return cur
	return cur + (want - cur) * (1.0 - exp(-float(p["gain"]) * DT))


func _bot_steady(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	var u: float = g.u_px()
	if kind == "park":
		# One drag to where they were at the start, then hold still.
		if not st.has("parked"):
			st["parked"] = true
			f.press(g.stage_rect.get_center())
			f.move_by(-(g.seen() - g.cam) * u)
			f.release()
		return
	if not f.down:
		f.press(g.stage_rect.get_center())
	var want: Vector2 = g.seen()
	if PERSONA.has(kind):
		want = _track2(g, st, rng, g.seen(), g.cam, u)
	f.move_by(-(want - g.cam) * u)


func _bot_focus(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	var k: float = g.k_px()
	var ring: Rect2 = g.ctrl_rect
	if kind == "park":
		# One turn of the ring to the middle, then hands off.
		if not st.has("parked"):
			st["parked"] = true
			f.press(ring.get_center())
			f.move_by(Vector2((g.f - 0.5) * k, 0))
			f.release()
		return
	if not f.down:
		f.press(ring.get_center())
	var want: float = g.ft
	if PERSONA.has(kind):
		want = _track2(g, st, rng, Vector2(g.ft, 0.0), Vector2(g.f, 0.0), k).x
	f.move_by(Vector2((g.f - want) * k, 0))


func _bot_take(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	if kind == "park" or g.pause_t >= 0.0:
		return
	var v: float = g.speed() * g.dir
	if kind == "perfect":
		if g.take_t >= g.GUARD and absf(g.x - g.z) <= absf(v) * DT * 0.6:
			f.tap(g.stage_rect.get_center())
		return
	# A human sees the take start (their lag late), then times the tap for
	# the next time the line meets the zone that they can still react to.
	var p: Dictionary = st["p"]
	var key := "plan%d" % g.k
	if not st.has(key):
		if g.take_t < float(p["L"]):
			return
		var eta := INF
		for e in g.pass_times(g.z):
			if float(e) >= 0.3 and float(e) < eta:
				eta = float(e)
		if eta == INF:
			return
		var err := rng.randfn(float(p["bias"]), float(p["time_sd"]))
		if rng.randf() < float(p["lapse"]):
			err += 0.15 * (1.0 if rng.randf() < 0.5 else -1.0)
		st[key] = g.pt + eta + err
	elif float(st[key]) > 0.0 and g.pt >= float(st[key]):
		st[key] = -1.0
		f.tap(g.stage_rect.get_center())


func _bot_light(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	if kind == "park":
		if not st.has("parked"):
			st["parked"] = true
			for i in 3:
				var c: Rect2 = g.column(i)
				f.tap(Vector2(c.get_center().x, g.y_of(i, 0.5)))
		return
	if kind == "perfect":
		for i in 3:
			if absf(float(g.v[i]) - float(g.tg[i])) > 0.02:
				f.tap(Vector2(g.column(i).get_center().x, g.y_of(i, float(g.tg[i]))))
				return
		return
	# A human notices a change their lag late, then slides each light in
	# turn at a hand's pace, lets go a few pixels off, and checks again.
	var p: Dictionary = st["p"]
	var seen: Array = _seen(st, "tg", (g.tg as Array).duplicate(), float(p["L"]))
	if g.pt < float(st.get("away", -1.0)):
		return
	if not f.down and rng.randf() < float(p["lapse"]) * DT:
		st["away"] = g.pt + 0.6
		return
	var i := int(st.get("i", 0))
	var th: float = (g.track(i) as Rect2).size.y
	var cur: float = g.v[i]
	var col: Rect2 = g.column(i)
	if not st.has("goal"):
		if absf(cur - float(seen[i])) * th <= float(p["tol_px"]):
			st["i"] = (i + 1) % 3   # close enough by eye: the next light
			return
		st["goal"] = clampf(float(seen[i]) + rng.randfn(0.0, float(p["aim_px"])) / th, 0.0, 1.0)
	var goal: float = st["goal"]
	if absf(goal - cur) < 0.004:
		f.release()
		st.erase("goal")
		st["i"] = (i + 1) % 3
		return
	var sp: float = float(p["hand"]) * DT
	var nxt := cur + clampf(goal - cur, -sp, sp)
	if not f.down:
		f.press(Vector2(col.get_center().x, g.y_of(i, cur)))
	f.move_to(Vector2(col.get_center().x, g.y_of(i, nxt)))


func _bot_sound(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	if kind == "park":
		return
	var lvl: float = g.level
	var aim: float = g.MID
	if PERSONA.has(kind):
		# Watches the needle their lag late, and lets go a little before it
		# gets there (their guess of where it is going).
		var p: Dictionary = st["p"]
		var L: float = p["L"]
		var l0: float = _seen(st, "l0", g.level, L)
		var l1: float = _seen(st, "l1", g.level, L + 0.1)
		lvl = l0 + (l0 - l1) / 0.1 * L * float(p["predict"])
		aim += _wander(st, "aim", rng, float(p["aim_px"])).x / maxf(1.0, g.meter_px())
		if g.pt < float(st.get("away", -1.0)):
			return
		if rng.randf() < float(p["lapse"]) * DT:
			st["away"] = g.pt + 0.4
	var want_down := lvl < aim
	if want_down and not f.down:
		f.press(g.hold_rect().get_center())
	elif not want_down and f.down:
		f.release()
	elif f.down:
		f.move_by(Vector2.ZERO)


func _bot_beat(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	if kind == "park":
		return
	var i := int(st.get("i", 0))
	if i >= g.beats.size():
		return
	var b: float = g.beats[i]
	if kind == "perfect":
		if g.pt >= b - DT * 0.5:
			f.tap(g.stage_rect.get_center())
			st["i"] = i + 1
		return
	# A human taps with the beat they hear and see coming: a few hundredths
	# either side; a careless one is looser and misses one now and then.
	var p: Dictionary = st["p"]
	if not st.has("at"):
		var at := b + rng.randfn(float(p["bias"]), float(p["time_sd"]))
		if rng.randf() < float(p["lapse"]):
			at = INF   # missed it
		st["at"] = at
	if g.pt >= float(st["at"]) or (float(st["at"]) == INF and g.pt > b + 0.3):
		if float(st["at"]) != INF:
			f.tap(g.stage_rect.get_center())
		st["i"] = i + 1
		st.erase("at")


# ---- sizes ------------------------------------------------------------------

func _sizes() -> void:
	## Every game laid out on a small phone, a phone held sideways, a tablet
	## and a computer window: the stage and every control inside the game,
	## each control at least 48 units each way.
	# 280 x 330: the Camera window's game on the smallest phone (360 x 640 dp,
	# 320 x 568 units, under the window's title bar and round line); 640 x 260:
	# a phone held sideways (844 x 390), where the take covers the window.
	var sizes := [Vector2(280, 330), Vector2(600, 260), Vector2(320, 520), Vector2(390, 720), Vector2(720, 300), Vector2(844, 360), Vector2(800, 1100), Vector2(760, 560)]
	for id in only:
		for s in sizes:
			var g := _new_game(String(id), false, 1, Rect2(Vector2.ZERO, s))
			for i in 200:
				g.advance(DT)
			await process_frame
			var box := Rect2(Vector2.ZERO, s)
			var ok: bool = box.encloses(g.stage_rect) and g.stage_rect.size.x >= 120 and g.stage_rect.size.y >= 80
			var targets: Array = g.tap_targets()
			for r in targets:
				ok = ok and box.encloses(r) and (r as Rect2).size.x >= K.MIN_TAP and (r as Rect2).size.y >= K.MIN_TAP
			_ok(ok, "%s at %dx%d: the stage and %d controls fit, 48+ each" % [MG.names[id], s.x, s.y, targets.size()])
			g.queue_free()
	await process_frame


func _bonus() -> void:
	var g := _new_game("steady", false, 2)
	g.setup(false, 0.2)
	_ok(g.final_score(0.5) == roundi(0.5 / K["TOP"] * 120.0), "bonus: +20%% lifts 50 to %d (%d)" % [roundi(0.5 / K["TOP"] * 120.0), g.final_score(0.5)])
	_ok(g.final_score(0.0) == 0, "bonus: a blank take stays 0")
	_ok(g.final_score(0.95) == 100, "bonus: never over 100")
	g.bonus = 0.0
	_ok(g.final_score(K["TOP"]) == 100 and g.final_score(0.9) == 92, "a take %d%% good or better is a 100; 90%% is a 92 (%d)" % [roundi(K["TOP"] * 100.0), g.final_score(0.9)])
	g.queue_free()
	await process_frame


func _clock() -> void:
	## Hosted for real (no manual clock): the game runs on _process by itself.
	var g: Control = MG.make("beat")
	g.sound_hook = func(_n: String) -> void: pass
	g.size = host_rect.size
	root.add_child(g)
	g.setup(false, 0.0)
	g.start()
	Engine.max_fps = 60
	for i in 20:
		await process_frame
	Engine.max_fps = 0
	_ok(float(g.t) > 0.0, "a hosted game runs on its own (%.2f s)" % g.t)
	g.queue_free()
	await process_frame


func _key_ev(down: bool, echo := false) -> void:
	var k := InputEventKey.new()
	k.keycode = KEY_SPACE
	k.physical_keycode = KEY_SPACE
	k.pressed = down
	k.echo = echo
	root.push_input(k)


func _keys() -> void:
	## A computer: Space taps in Perfect take and Cut on the beat and holds in
	## Sound check; a held key's repeats do nothing.
	var g := _new_game("take", false, 2)
	while g.state != K.PLAY or g.take_t < 0.4:
		g.advance(DT)
	_key_ev(true)
	_key_ev(true, true)
	_key_ev(false)
	_ok(g.results.size() == 1, "keys: Space takes the shot in Perfect take, once (%d)" % g.results.size())
	g.queue_free()
	g = _new_game("sound", false, 2)
	while g.state != K.PLAY:
		g.advance(DT)
	_key_ev(true)
	for i in 30:
		g.advance(DT)
	var up: float = g.level
	_key_ev(false)
	for i in 30:
		g.advance(DT)
	_ok(up > 0.1 and g.level < up, "keys: holding Space fills the sound meter, letting go lets it fall")
	g.queue_free()
	g = _new_game("beat", false, 2)
	while g.state != K.PLAY or g.pt < float(g.beats[0]):
		g.advance(DT)
	_key_ev(true)
	_key_ev(false)
	_ok(float(g.marks[0]) > 0.9, "keys: Space cuts on the beat")
	g.queue_free()
	await process_frame


func _controls() -> void:
	## 1.8 controls: a tap is timed from its press (not the next frame); the
	## arrow keys and the wheel steer on a computer, never while a text box
	## has the keys; a click, right click or wheel never falls through to
	## what is behind the game; every tap answers with a word.
	# Press timing: a press landing 40 ms after the frame before a beat is
	# judged at the beat.
	var g := _new_game("beat", false, 2)
	while g.state != K.PLAY or g.pt < float(g.beats[0]) - 0.04:
		g.advance(DT)
	g.test_lag = float(g.beats[0]) - float(g.pt)
	_key_ev(true)
	_key_ev(false)
	_ok(float(g.marks[0]) >= 0.97, "press timing: a tap is judged at its press, not the frame before (%.2f, %.0f ms after the frame)" % [g.marks[0], g.test_lag * 1000.0])
	_ok(g._pops.size() > 0 and String(g._pops[-1][0]).begins_with("Perfect"), "feedback: the tap pops a word (%s)" % (g._pops[-1][0] if g._pops.size() > 0 else "none"))
	g.queue_free()
	g = _new_game("take", false, 2)
	while g.state != K.PLAY or g.take_t < 0.4:
		g.advance(DT)
	var x0: float = g.x
	g.test_lag = 0.05
	var want: float = g.x_after(0.05)
	g._tap()
	_ok(absf(float(g.hit_x) - want) < 0.001 and absf(want - x0) > 0.01, "press timing: Perfect take judges where the line was at the press (%.3f, frame %.3f)" % [g.hit_x, x0])
	g.queue_free()
	# Arrow keys.
	g = _new_game("steady", false, 2)
	while g.state != K.PLAY:
		g.advance(DT)
	var c0: Vector2 = g.cam
	_arrow_ev(KEY_RIGHT, true)
	for i in 30:
		g.advance(DT)
	_arrow_ev(KEY_RIGHT, false)
	var c1: Vector2 = g.cam
	for i in 10:
		g.advance(DT)
	_ok(c1.x - c0.x > 0.3 and absf(float(g.cam.x) - c1.x) < 0.001, "keys: the right arrow pans Steady shot while held, and stops (%.2f)" % (c1.x - c0.x))
	g.queue_free()
	g = _new_game("focus", false, 2)
	while g.state != K.PLAY:
		g.advance(DT)
	var f0: float = g.f
	_arrow_ev(KEY_LEFT, true)
	for i in 30:
		g.advance(DT)
	_arrow_ev(KEY_LEFT, false)
	var f1: float = g.f
	_wheel_ev(g, MOUSE_BUTTON_WHEEL_UP)
	_ok(f1 < f0 - 0.1 and float(g.f) > f1, "keys: the left arrow and the wheel turn the focus ring (%.2f, %.2f, %.2f)" % [f0, f1, g.f])
	# A text box with the keys: the arrows are its own.
	var le := LineEdit.new()
	root.add_child(le)
	le.grab_focus()
	var f2: float = g.f
	_arrow_ev(KEY_RIGHT, true)
	for i in 20:
		g.advance(DT)
	_arrow_ev(KEY_RIGHT, false)
	_ok(absf(float(g.f) - f2) < 0.001, "keys: never while a text box has the keys")
	le.queue_free()
	g.queue_free()
	await process_frame
	g = _new_game("light", false, 2)
	while g.state != K.PLAY:
		g.advance(DT)
	_arrow_ev(KEY_RIGHT, true)
	_arrow_ev(KEY_RIGHT, false)
	var s1: int = g.sel
	var v0: float = g.v[s1]
	_arrow_ev(KEY_UP, true)
	for i in 30:
		g.advance(DT)
	_arrow_ev(KEY_UP, false)
	_ok(s1 == 1 and float(g.v[s1]) > v0 + 0.2, "keys: Lighting picks a lamp with left and right and raises it with up (lamp %d, %.2f)" % [s1, g.v[s1]])
	g.queue_free()
	# Nothing falls through: a button under the game never hears a click.
	var behind := Button.new()
	behind.position = host_rect.position
	behind.size = host_rect.size
	var heard := [0]
	behind.button_down.connect(func() -> void: heard[0] += 1)
	root.add_child(behind)
	g = _new_game("take", false, 2)
	while g.state != K.PLAY:
		g.advance(DT)
	var mid: Vector2 = host_rect.position + g.stage_rect.get_center()
	for b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_DOWN]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.position = mid
		e.global_position = mid
		e.pressed = true
		root.push_input(e, true)
		var u := e.duplicate()
		u.pressed = false
		root.push_input(u, true)
	await process_frame
	_ok(heard[0] == 0, "clicks: no click, right click or wheel falls through the game (%d)" % heard[0])
	g.queue_free()
	behind.queue_free()
	await process_frame


func _arrow_ev(kc: Key, down: bool) -> void:
	var k := InputEventKey.new()
	k.keycode = kc
	k.physical_keycode = kc
	k.pressed = down
	root.push_input(k)


func _wheel_ev(g: Control, b: MouseButton) -> void:
	var p: Vector2 = g.position + g.ctrl_rect.get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.position = p
		e.global_position = p
		e.pressed = down
		e.factor = 1.0
		root.push_input(e, true)


# ---- pictures ---------------------------------------------------------------

func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(shots)
	var vs: Vector2 = root.get_visible_rect().size
	var desk: bool = bool(root.get_node("Kit").get("desktop"))
	var rect := Rect2(Vector2.ZERO, vs)
	if desk:
		var w := minf(760.0, vs.x - 80.0)
		var h := minf(560.0, vs.y - 80.0)
		rect = Rect2((vs - Vector2(w, h)) * 0.5, Vector2(w, h))
	var bg := ColorRect.new()
	var ui_k := (load("res://scripts/ui.gd") as GDScript).get_script_constant_map()
	bg.color = ui_k.DESK_SIDE if desk else ui_k.BG
	bg.size = vs
	root.add_child(bg)
	var tag := "desk" if desk else ("land" if vs.x > vs.y else "phone")
	for id in only:
		for when in ["mid"] + (["count", "result"] if id == "steady" else []):
			var g := _new_game(String(id), false, 4, rect)
			g.reduced = true
			var brng := RandomNumberGenerator.new()
			brng.seed = 9
			var f := Finger.new(g, brng, self)
			var st := {}
			var stop: float = 1.4 if when == "count" else (K.COUNT_S + 9.0 if when == "mid" else 999.0)
			while g.t < stop and g.state != K.DONE and not (when == "result" and g.state == K.RESULT and g.t - g._result_at > 0.4):
				if g.state == K.PLAY:
					_bot(String(id), "human" if when != "result" else "perfect", g, f, st, brng)
				g.advance(DT)
			f.release()
			for i in 4:
				await process_frame
			root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [shots, tag, id, when])
			print("saved %s_%s_%s" % [tag, id, when])
			g.queue_free()
			await process_frame
	bg.queue_free()
