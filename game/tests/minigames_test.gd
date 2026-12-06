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
var seed_base := 3            # --seed=N plays every round from another seed          # --only=steady,focus: just those games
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
	_picker()
	for id in only:
		await _game(String(id))
	await _sizes()
	await _bonus()
	await _keys()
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
	while g.state != K.DONE and g.t < 70.0:
		if g.state == K.PLAY:
			_bot(id, kind, g, f, st, brng)
		g.advance(DT)
		steps += 1
		if steps % 30 == 0:
			await process_frame
	f.release()
	var t_end: float = g.t
	for i in 120:   # more frames after the end: `finished` must not fire again
		g.advance(DT)
	await process_frame
	var out := {"score": g.score, "count": got.size(), "t": t_end, "sig": got[0] if got.size() > 0 else -1, "fc": g.finished_count}
	g.queue_free()
	await process_frame
	return out


func _game(id: String) -> void:
	var name := String(MG.names[id])
	var res := {}
	for calm in [false, true]:
		for kind in ["perfect", "idle", "mid", "hold", "spam", "park"]:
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
		for k in ["perfect", "idle", "mid"]:
			var r: Dictionary = res[k + c]
			_ok(int(r["count"]) == 1 and int(r["fc"]) == 1 and int(r["sig"]) == int(r["score"]), "%s%s: `finished` fires once with the score (%s)" % [name, w, k])
			_ok(float(r["t"]) <= K.MAX_S, "%s%s: %s ends within %d s (%.1f)" % [name, w, k, int(K.MAX_S), r["t"]])
	var m0 := int(res["mid"]["score"])
	var m1 := int(res["mid_calm"]["score"])
	_ok(m0 >= 25 and m0 <= 85, "%s: a so-so player scores in the middle (%d)" % [name, m0])
	var rr: Dictionary = await _play(id, false, "perfect", seed_base, true)
	_ok(int(rr["score"]) >= PERFECT_MIN, "%s: still playable with Reduce motion (%d)" % [name, rr["score"]])
	_ok(m1 >= m0 + 5, "%s: calm is easier for a so-so player (%d to %d)" % [name, m0, m1])
	await _good(id)


const GOOD_MIN := 70
const GOOD_MAX := 95
const SMALL_RECT := Rect2(4, 4, 320, 396)   # a 320x568 phone's Camera window under its title, over the bar


func _good(id: String) -> void:
	## B4 (1.7 play-test): a player who plays well, with human limits (about
	## 0.2 s late, a slightly unsteady hand, taps a few hundredths off),
	## scores 70 to 95 on average: the games are not too hard to do well in,
	## and good play is not perfect. Several rounds, calm off, on the test's
	## phone and on a small phone's window.
	var name := String(MG.names[id])
	for rect in [host_rect, SMALL_RECT]:
		var sum := 0
		var got: Array = []
		for sd in [seed_base, seed_base + 1, seed_base + 2, seed_base + 3]:
			var r: Dictionary = await _play(id, false, "good", sd, false, rect)
			sum += int(r["score"])
			got.append(int(r["score"]))
		var avg := roundi(sum / 4.0)
		_ok(avg >= GOOD_MIN and avg <= GOOD_MAX, "%s: a good player scores %d to %d at %dx%d (%d: %s)" % [name, GOOD_MIN, GOOD_MAX, int(rect.size.x), int(rect.size.y), avg, str(got)])


# ---- the bots ---------------------------------------------------------------

func _bot(id: String, kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	## kind: perfect, mid (a so-so player: late and a little off), idle,
	## hold (a finger held still all round), spam (taps every other frame),
	## park (a finger dragged once to the middle of things and left).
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


func _lagged(st: Dictionary, key: String, v: Variant, lag_s: float) -> Variant:
	## What a player sees `lag_s` late.
	var h: Array = st.get(key, [])
	h.append(v)
	var n := int(round(lag_s / DT))
	while h.size() > n + 1:
		h.pop_front()
	st[key] = h
	return h[0]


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
	if kind == "mid" or kind == "good":
		# Late by 0.3 s, a hand that drifts a little, and an arm that eases
		# there (a good player: 0.2 s late, a steadier hand).
		var good := kind == "good"
		var aim: Vector2 = st.get("aim", Vector2.ZERO)
		aim = (aim + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.02).limit_length(0.05 if good else 0.08)
		st["aim"] = aim
		want = Vector2(_lagged(st, "seen", g.seen(), 0.2 if good else 0.3)) + aim
		want = g.cam + (want - g.cam) * (0.2 if good else 0.12)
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
	if kind == "mid" or kind == "good":
		var good := kind == "good"
		var lim := 0.025 if good else 0.05
		var aim: float = clampf(float(st.get("aim", 0.0)) + rng.randf_range(-1, 1) * 0.01, -lim, lim)
		st["aim"] = aim
		want = float(_lagged(st, "ft", g.ft, 0.2 if good else 0.35)) + aim
		want = g.f + (want - g.f) * (0.2 if good else 0.1)
	f.move_by(Vector2((g.f - want) * k, 0))


func _bot_take(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	if kind == "park" or g.pause_t >= 0.0 or g.take_t < g.GUARD:
		return
	var v: float = g.speed() * g.dir
	if kind == "perfect":
		if absf(g.x - g.z) <= absf(v) * DT * 0.6:
			f.tap(g.stage_rect.get_center())
		return
	# So-so: sees the line coming, taps when it thinks it is there, a
	# little early or late (up to about 0.2 s either way; a good player 0.1).
	var key := "plan%d" % g.k
	if not st.has(key):
		var eta: float = (g.z - g.x) / v
		if eta > 0.3:
			var j := 0.1 if kind == "good" else 0.22
			st[key] = g.pt + eta + rng.randf_range(-j, j)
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
	# So-so: notices a change after 0.5 s, then slides each light in turn at
	# a hand's pace and lets go a little off.
	var good := kind == "good"
	var seen: Array = _lagged(st, "tg", (g.tg as Array).duplicate(), 0.4 if good else 0.5)
	var i := int(st.get("i", 0))
	var goal_key := "goal%d" % i
	if not st.has(goal_key) or absf(float(st[goal_key + "_tg"]) - float(seen[i])) > 0.001:
		var j := 0.1 if good else 0.15
		st[goal_key] = clampf(float(seen[i]) + rng.randf_range(-j, j), 0.0, 1.0)
		st[goal_key + "_tg"] = float(seen[i])
	var goal: float = st[goal_key]
	var cur: float = g.v[i]
	var col: Rect2 = g.column(i)
	if absf(goal - cur) < 0.02:
		f.release()
		st["i"] = (i + 1) % 3
		return
	var sp := 1.6 if good else 0.8   # a hand's pace: the slider's whole length in this many seconds^-1
	var nxt := cur + clampf(goal - cur, -sp * DT, sp * DT)
	if not f.down:
		f.press(Vector2(col.get_center().x, g.y_of(i, cur)))
	f.move_to(Vector2(col.get_center().x, g.y_of(i, nxt)))


func _bot_sound(kind: String, g: Control, f: Finger, st: Dictionary, rng: RandomNumberGenerator) -> void:
	if kind == "park":
		return
	var lvl: float = g.level
	var aim: float = g.MID
	if kind == "mid" or kind == "good":
		var good := kind == "good"
		lvl = float(_lagged(st, "lvl", g.level, 0.18 if good else 0.3))
		aim += float(st.get("aim", 0.0))
		if rng.randf() < 0.02:
			var j := 0.025 if good else 0.05
			st["aim"] = rng.randf_range(-j, j)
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
	if i >= g.BEATS:
		return
	var b: float = g.beats[i]
	if kind == "perfect":
		if g.pt >= b - DT * 0.5:
			f.tap(g.stage_rect.get_center())
			st["i"] = i + 1
		return
	# So-so: off by up to about 0.18 s (a good player 0.1).
	if not st.has("at"):
		var j := 0.1 if kind == "good" else 0.18
		st["at"] = b + rng.randf_range(-j, j)
	if g.pt >= float(st["at"]):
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
	_ok(g.final_score(0.5) == 60, "bonus: +20%% lifts 50 to 60 (%d)" % g.final_score(0.5))
	_ok(g.final_score(0.0) == 0, "bonus: a blank take stays 0")
	_ok(g.final_score(0.95) == 100, "bonus: never over 100")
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
					_bot(String(id), "mid" if when != "result" else "perfect", g, f, st, brng)
				g.advance(DT)
			f.release()
			for i in 4:
				await process_frame
			root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [shots, tag, id, when])
			print("saved %s_%s_%s" % [tag, id, when])
			g.queue_free()
			await process_frame
	bg.queue_free()
