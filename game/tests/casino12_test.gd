extends SceneTree
## 1.2 casino games: payback and limits for video poker, crash, plinko and
## races, plus a wobbly tap on each new page and the daily wheel. Also the
## shared layout: every game has the i, the status row, and one 56 px primary
## ending at the same height above the nav bar.
##   $G --headless --path . -s res://tests/casino12_test.gd
## (The touch part needs pointing/emulate_touch_from_mouse=true in override.cfg;
## tools/check_all.sh runs it that way.)

var fails := 0
const DeskT := preload("res://tests/casino_desk_test.gd")   # return_shown(): no return figure on screen


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	# Casino rounds deal the same on every run, so a random pick can't fail
	# the suite now and then. --seed=N (after --) tries another deal.
	var sd := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			sd = int(a.get_slice("=", 1))
	CasinoGame.test_seed = sd
	seed(sd)
	print("INFO  casino seed %d" % sd)
	create_timer(600.0).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	if "--r7" in OS.get_cmdline_user_args():   # just the round 7 checks
		await _round7()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	if "--same" in OS.get_cmdline_user_args():
		await _same()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	if "--r8" in OS.get_cmdline_user_args():   # a run of its own in check_all: all in one took over ten minutes
		await _round8()
		await _round8_screens()
		await _round8_books()
		await _lobby_paused()
		await _same()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	if "--wheel2" in OS.get_cmdline_user_args():   # just the wheel and follow-up checks
		await _wheel2()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	if "--short" in OS.get_cmdline_user_args():   # just the 320 x 568 check (quick to rerun)
		await _short_phone()
		await _forge_still()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	_poker()
	_crash()
	_plinko()
	_races()
	_slivers()
	await _pages()
	await _fixes_b()
	await _round3()
	await _round7()
	await _short_phone()
	await _forge_still()
	await _wheel2()
	await _locked_lobby()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) * 0.5


func _slivers() -> void:
	## r20: CI once logged "Invalid polygon data, triangulation failed" three
	## times here (not seen again in 21 runs). A rounded rect with a side under
	## a pixel, far from the screen's corner, rounded its corner points into a
	## crossed shape the engine can't fill (before the fix, the third of these
	## and 10 of the 20,000 below failed).
	for c in [[Vector2(268.2676, 251.2397), Vector2(0.103906, 0.014337), 0.0063135],
			[Vector2(1179.796, 364.8036), Vector2(62.75778, 0.000448), 21.35126],
			[Vector2(1043.474, 1127.712), Vector2(1.413272, 0.013742), 1.08978],
			[Vector2(1431.47, 792.8168), Vector2(0.149892, 0.447132), 0.0748831],
			[Vector2(449.911, -488.9215), Vector2(-0.189324, -0.020588), 0.0]]:
		var p := UI.rounded_rect_poly(Rect2(c[0], c[1]), c[2])
		_ok(not Geometry2D.triangulate_polygon(p).is_empty(), "sliver at %s, %s: can be filled" % [c[0], c[1]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	var bad := 0
	for n in 20000:
		var sz := Vector2(rng.randf_range(-0.5, 3.0), rng.randf_range(-0.5, 120.0))
		if n % 2 == 1:
			sz = Vector2(sz.y * 3.0, sz.x)
		var p := UI.rounded_rect_poly(Rect2(Vector2(rng.randf_range(-500, 1500), rng.randf_range(-500, 1500)), sz), rng.randf_range(0.0, 30.0))
		if Geometry2D.triangulate_polygon(p).is_empty():
			bad += 1
	_ok(bad == 0, "20,000 random slivers and thin bars can all be filled (%d can't)" % bad)
	# Nothing thin gets thicker: zero and under a pixel draw nothing, a thin bar keeps its size.
	_ok(_area(UI.rounded_rect_poly(Rect2(Vector2(900, 700), Vector2(0, 10)), 4.0)) == 0.0, "a zero-wide rect still draws nothing")
	_ok(_area(UI.rounded_rect_poly(Rect2(Vector2(900, 700), Vector2(100, 0.4)), 4.0)) == 0.0, "a bar under a pixel tall draws nothing (it is never made thicker)")
	var thin := _area(UI.rounded_rect_poly(Rect2(Vector2(900, 700), Vector2(100, 1.5)), 4.0))
	_ok(thin > 140.0 and thin <= 150.0, "a 1.5 px bar keeps its size (%.1f of 150)" % thin)
	_ok(UI.rounded_rect_poly(Rect2(Vector2(5, 5), Vector2(0.2, 0.2)), 3.0).size() == 28, "a sliver keeps its 28 points (brass rims pair them up)")


func _jp_show(kit: Node) -> Node:
	for c in kit.get_children():
		if c is JackpotShow and not c.is_queued_for_deletion():
			return c
	return null


# ---- maths -------------------------------------------------------------------

func _poker() -> void:
	var pm := PokerMath.new(1234)
	# Hand ranks.
	var h := func(s: String) -> Array:
		var out: Array = []
		for t in s.split(" "):
			var suit: String = {"h": "hearts", "d": "diamonds", "c": "clubs", "s": "spades"}[t.right(1)]
			out.append({"rank": t.left(t.length() - 1), "suit": suit})
		return out
	_ok(PokerMath.evaluate(h.call("10h Jh Qh Kh Ah")) == "royal", "poker: royal flush")
	_ok(PokerMath.evaluate(h.call("Ah 2d 3c 4s 5h")) == "straight", "poker: ace-low straight")
	_ok(PokerMath.evaluate(h.call("Jh Jd 3c 4s 9h")) == "jacks", "poker: jacks or better")
	_ok(PokerMath.evaluate(h.call("10h 10d 3c 4s 9h")) == "", "poker: a low pair pays nothing")
	_ok(PokerMath.evaluate(h.call("Kh Kd Kc 4s 4h")) == "full", "poker: full house")
	_ok(PokerMath.auto_hold(h.call("Ah Kh Qh Jh 2h")) == [true, true, true, true, false], "poker: suggests four to a royal over a flush")
	_ok(PokerMath.auto_hold(h.call("10h Jh Qh Kh 9s")) == [true, true, true, true, false], "poker: suggests four to a royal over a straight")
	_ok(PokerMath.auto_hold(h.call("9h 10h Jh Qh Kh")) == [true, true, true, true, true], "poker: keeps a straight flush")
	var n := 200000
	var ret := 0.0
	for i in n:
		var cards := pm.deal()
		var hold := PokerMath.auto_hold(cards)
		pm.draw(hold)
		ret += PokerMath.pays(PokerMath.evaluate(pm.hand))
	var r := ret / float(n)
	print("  video poker (simple strategy, %d hands): %.2f%%" % [n, r * 100.0])
	_ok(r > 0.96 and r < 1.0, "poker: payback with the simple strategy is just under 100%% (%.2f%%)" % (r * 100.0))
	pm.deal()
	_ok(pm.deck.size() == 47, "poker: a fresh 52-card deck every hand")


func _crash() -> void:
	var cm := CrashMath.new(99)
	var n := 400000
	var maxx := 0.0
	var res := {}
	for t in [1.5, 2.0, 10.0, 100.0]:
		res[t] = 0.0
	var instant := 0
	for i in n:
		var x := cm.roll()
		maxx = maxf(maxx, x)
		if x < 1.01:
			instant += 1
		for t in res.keys():
			if x >= float(t):
				res[t] = float(res[t]) + float(t)
	for t in res.keys():
		var r := float(res[t]) / float(n)
		print("  crash, cash out at %sx: %.2f%%" % [str(t), r * 100.0])
		var tol := 0.02 if float(t) <= 10.0 else 0.15
		_ok(r < 1.0 + tol and absf(r - CrashMath.EDGE) < tol, "crash: target %sx pays back about 97%% (%.2f%%)" % [str(t), r * 100.0])
	_ok(maxx <= CrashMath.MAX_X, "crash: never above %dx" % int(CrashMath.MAX_X))
	_ok(instant > 0, "crash: sometimes crashes at once (the house edge)")


func _plinko() -> void:
	for risk in ["low", "medium", "high"]:
		var exact := PlinkoMath.rtp(risk)
		var pm := PlinkoMath.new(7)
		var n := 200000
		var t := 0.0
		for i in n:
			var d := pm.drop()
			t += PlinkoMath.mult(risk, int(d["slot"]))
		var sim := t / float(n)
		print("  plinko %s: exact %.2f%%, played %.2f%%" % [risk, exact * 100.0, sim * 100.0])
		_ok(exact > 0.96 and exact < 0.99, "plinko %s pays back 96 to 99%% (%.2f%%)" % [risk, exact * 100.0])
		_ok(absf(sim - exact) < 0.03, "plinko %s: the played rate matches the table" % risk)
	var pm2 := PlinkoMath.new(3)
	var d2 := pm2.drop()
	var s := 0
	for v in d2["path"]:
		s += int(v)
	_ok(d2["path"].size() == PlinkoMath.ROWS and s == int(d2["slot"]), "plinko: the path leads to the slot")


func _races() -> void:
	var rm := RaceMath.new(5)
	for i in rm.chances.size():
		_ok(rm.rtp(i) <= RaceMath.EDGE + 0.001, "races: runner %d pays back at most 95%%" % i)
	var n := 200000
	var bet := 0
	var won := 0.0
	for i in n:
		if i % 50 == 0:
			rm.new_form()
		var order := rm.run()
		bet = i % 6
		if order[0] == bet:
			won += float(rm.odds[bet])
	var r := won / float(n)
	print("  races (backing each car in turn): %.2f%%" % (r * 100.0))
	_ok(r > 0.9 and r < 0.99, "races: played payback about 95%% (%.2f%%)" % (r * 100.0))
	var order2 := rm.run()
	var seen := {}
	for v in order2:
		seen[v] = true
	_ok(order2.size() == 6 and seen.size() == 6, "races: every car finishes once")


# ---- pages (touch) -------------------------------------------------------------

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


func _tap(c: Control) -> void:
	var p := c.get_global_rect().get_center()
	_ev_button(p, true)
	await process_frame
	for d in [Vector2(2, 1), Vector2(4, 3), Vector2(3, 5)]:
		_ev_move(p + d, Vector2(1, 1))
		await process_frame
	_ev_button(p + Vector2(3, 5), false)
	await create_timer(0.3).timeout


func _tap_at(p: Vector2) -> void:
	## A plain tap (no wobble) on a point, for drawn boards.
	_ev_button(p, true)
	await process_frame
	_ev_button(p + Vector2(1, 1), false)
	await process_frame
	await process_frame


func _double_tap(c: Control) -> int:
	## Two quick taps on the same spot (about 50 ms apart), as a thumb does.
	## Returns how far apart they landed in real ms: the game's double-tap
	## guard is real time, so on a loaded machine a gap past it is a second
	## tap, not a double tap (see _report).
	var p := c.get_global_rect().get_center()
	_ev_button(p, true)
	await process_frame
	var t1 := Time.get_ticks_msec()   # before the first release: the guard starts no earlier
	_ev_button(p, false)
	await process_frame
	await process_frame
	_ev_button(p + Vector2(2, 1), true)
	await process_frame
	_ev_button(p + Vector2(2, 1), false)
	var gap := Time.get_ticks_msec() - t1
	await process_frame
	return gap


func _bets(g) -> float:
	return float(g.counters.get("casino_bet", 0.0))


func _dt_done(res: Dictionary) -> bool:
	## Every double tap in this try landed inside the guard: the try counts.
	return int(res["gap"]) < CasinoGame.TAP_HOLD_MS


func _report(res: Dictionary) -> void:
	for c in res["checks"]:
		_ok(bool(c[0]) and _dt_done(res), "%s (taps %d ms apart at most)" % [c[1], int(res["gap"])])


func _double_taps(main, g) -> void:
	## One-shot buttons: a fast double tap does one thing and charges once.
	## Each game tries up to 3 times, until its taps land as a double tap.
	g.reduce_motion = false
	var res := {}
	for attempt in 3:
		res = await _dt_poker(main, g)
		if _dt_done(res):
			break
	_report(res)
	for attempt in 3:
		res = await _dt_crash(main, g)
		if _dt_done(res):
			break
	_report(res)
	for attempt in 3:
		res = await _dt_tower(main, g)
		if _dt_done(res):
			break
	_report(res)
	g.reduce_motion = true
	for attempt in 3:
		res = await _dt_races(main, g)
		if _dt_done(res):
			break
	_report(res)
	g.reduce_motion = false
	await _dt_plinko(main, g)


func _dt_poker(main, g) -> Dictionary:
	# Video poker: Deal twice deals (no instant draw); Draw twice draws (no new hand).
	var checks: Array = []
	var vp = load("res://scripts/video_poker_page.gd").new()
	main.push(vp)
	await create_timer(0.8).timeout
	var b0 := _bets(g)
	var gap: int = await _double_tap(vp._go)
	checks.append([vp._phase == "hold" and absf(_bets(g) - b0 - vp._bet_now) < 0.01, "poker: Deal tapped twice deals one hand and waits for holds (%s)" % vp._phase])
	await create_timer(0.6).timeout
	if vp._phase == "hold":
		gap = maxi(gap, await _double_tap(vp._go))
		await create_timer(1.2).timeout
	checks.append([vp._phase == "idle" and absf(_bets(g) - b0 - vp._bet_now) < 0.01, "poker: Draw tapped twice draws once, no new hand is bet (%s)" % vp._phase])
	main.pop()
	await create_timer(0.6).timeout
	return {"checks": checks, "gap": gap}


func _dt_crash(main, g) -> Dictionary:
	# Crash: Bet twice bets (no instant cash out); Cash out twice doesn't skip;
	# a tap just after the crash is not a new bet.
	var checks: Array = []
	var cp = load("res://scripts/crash_page.gd").new()
	main.push(cp)
	await create_timer(0.8).timeout
	cp._target_i = 0   # auto cash out off
	cp.refresh()
	# (test only) a round that climbs long, known before the tap: a low roll
	# crashed within the double tap on a slow machine and failed all three checks.
	var long_s := 1
	while CrashMath.new(long_s).roll() < 100.0:
		long_s += 1
	cp._cm = CrashMath.new(long_s)
	var b0 := _bets(g)
	var gap: int = await _double_tap(cp._go)
	var stake: float = float(cp._round.get("stake", 0.0))
	checks.append([cp._running and not bool(cp._round.get("paid", false)) and absf(_bets(g) - b0 - stake) < 0.01, "crash: Bet tapped twice bets once and keeps climbing (crash at %.2fx)" % float(cp._round.get("crash", 0.0))])
	if cp._running:
		cp._round["crash"] = 1000.0   # (test only) a long climb, so Cash out comes before the crash
		await create_timer(0.6).timeout
		gap = maxi(gap, await _double_tap(cp._go))
	checks.append([bool(cp._round.get("paid", false)) and cp._running, "crash: Cash out tapped twice cashes out and doesn't skip the rest"])
	cp._skip()
	await _tap(cp._go)
	checks.append([not cp._running and absf(_bets(g) - b0 - stake) < 0.01, "crash: a tap just after the round ends is not a new bet"])
	if cp._running:
		cp._skip()
	main.pop()
	await create_timer(0.6).timeout
	return {"checks": checks, "gap": gap}


func _dt_tower(main, g) -> Dictionary:
	# Tower: Start twice starts one climb; Cash out twice cashes out, it
	# doesn't start a new climb.
	var checks: Array = []
	g.ui.erase("tower_round")
	var tp = load("res://scripts/tower_page.gd").new()
	main.push(tp)
	await create_timer(0.8).timeout
	var b0 := _bets(g)
	var gap: int = await _double_tap(tp._go)
	checks.append([tp._live() and absf(_bets(g) - b0 - tp._bet.value) < 0.01, "tower: Start tapped twice starts one climb"])
	if tp._live():
		var r: Dictionary = g.ui["tower_round"]
		var bad: Array = r["layout"][0]
		# A safe box, picked with a real tap on the board (the board is drawn,
		# so this proves its taps reach the page).
		await create_timer(0.4).timeout   # past the start's double-tap hold
		for bx in int(TowerMath.mode(String(r["mode"]))["boxes"]):
			if not bad.has(bx):
				var cell: Rect2 = tp._board._cell(0, bx)
				await _tap_at(tp._board.get_global_transform() * cell.get_center())
				break
	checks.append([int(g.ui.get("tower_round", {}).get("step", 0)) == 1, "tower: a real tap on a safe box climbs a row"])
	await create_timer(0.5).timeout
	gap = maxi(gap, await _double_tap(tp._go))
	await create_timer(0.3).timeout
	checks.append([not tp._live() and absf(_bets(g) - b0 - tp._bet.value) < 0.01, "tower: Cash out tapped twice doesn't start a new climb"])
	main.pop()
	await create_timer(0.6).timeout
	g.ui.erase("tower_round")
	return {"checks": checks, "gap": gap}


func _dt_races(main, g) -> Dictionary:
	# Races with Less motion (the race ends at once): Race twice is one race.
	var ra = load("res://scripts/race_page.gd").new()
	main.push(ra)
	await create_timer(0.8).timeout
	var b0 := _bets(g)
	var gap: int = await _double_tap(ra._go)
	await create_timer(0.3).timeout
	var checks: Array = [[absf(_bets(g) - b0 - ra._bet.value) < 0.01, "races: Race tapped twice runs one race, even with Less motion"]]
	main.pop()
	await create_timer(0.6).timeout
	return {"checks": checks, "gap": gap}


func _dt_plinko(main, g) -> void:
	# Plinko: Drop is meant to repeat: two fast taps drop two balls.
	var pp = load("res://scripts/plinko_page.gd").new()
	main.push(pp)
	await create_timer(0.8).timeout
	var b0 := _bets(g)
	await _double_tap(pp._go)
	_ok(absf(_bets(g) - b0 - 2.0 * pp._bet.value) < 0.01, "plinko: two fast taps drop two balls (drops repeat)")
	var risk0: int = pp._seg.index
	pp._seg.select((risk0 + 1) % 3, true)
	_ok(pp._seg.index == risk0 and pp._board.risk == ["low", "medium", "high"][risk0], "plinko: the risk can't change under balls still falling")
	# Spam (1.11.x, the owner: an auto clicker drops hundreds): 500 drops in a
	# few frames, every one bet and paid exactly once, a full board landing
	# the rest at once; then every ball lands and the chips are exact.
	var keep_rm: bool = g.reduce_motion
	g.reduce_motion = false
	await create_timer(4.0).timeout   # the two balls above land
	g.cash = maxf(g.cash, pp._bet.value * 700.0)
	g.buy_chips(pp._bet.value * 600.0)   # room for every drop
	pp.refresh()
	var c0: float = g.chips()
	var bet0 := _bets(g)
	var won0 := float(g.counters.get("casino_won", 0.0))
	var t0 := Time.get_ticks_msec()
	for f in 5:
		for k in 100:
			pp._go.pressed.emit()
		await process_frame
	var flying: int = pp._board.balls.size()
	var bets := _bets(g) - bet0
	var spam_ms := Time.get_ticks_msec() - t0
	for i in 200:
		if pp._board.balls.is_empty():
			break
		await create_timer(0.1).timeout
	var won := float(g.counters.get("casino_won", 0.0)) - won0
	_ok(absf(bets - 500.0 * pp._bet.value) < 0.01, "plinko: 500 spammed drops each bet once (%s in %d ms)" % [g.money_short(bets), spam_ms])
	_ok(flying == PlinkoPage.MAX_BALLS, "plinko: up to %d balls in the air, the rest land at once (%d flying)" % [PlinkoPage.MAX_BALLS, flying])
	_ok(pp._board.balls.is_empty() and absf(g.chips() - (c0 - bets + won)) < 0.01 and absf(pp._hidden_win) < 0.01, "plinko: after 500 drops the chips are exact (start - bets + wins)")
	g.reduce_motion = keep_rm
	main.pop()
	await create_timer(0.6).timeout


func _small(page: Control) -> Array:
	var out: Array = []
	for b in page.find_children("*", "BaseButton", true, false):
		var bb := b as BaseButton
		if not bb.is_visible_in_tree() or bb.disabled or bb.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := bb.get_global_rect()
		if r.size.x < 47.5 or r.size.y < 47.5:
			out.append("%s %dx%d" % [bb.name, int(r.size.x), int(r.size.y)])
	return out


func _open_text() -> String:
	## The words on the top sheet.
	var st: Array = root.get_node("Kit").get("_stack")
	if st.is_empty():
		return ""
	return "\n".join((st.back()["root"] as Node).find_children("*", "Label", true, false).map(func(l): return (l as Label).text))


func _money_panel(main, g) -> void:
	## The owner's "text shoved in a small box": on every game, at a usual
	## phone, the smallest one (320 wide at Extra text) and on its side, with
	## the longest amounts, a win showing and the round cap's note, each money
	## word is one line inside its box, nothing is squeezed closer than its own
	## height, the two links are whole buttons and the main button is on screen.
	var kit = root.get_node("Kit")
	var chips0: float = g.casino["chips"]
	var keep = g.ui.get("casino_bets", {}).duplicate()
	g.casino["chips"] = 7.36e11
	g.ui["casino_bets"] = {"classic": 7.0e9, "neon": 7.0e9, "forge": 7.0e9, "roulette": 7.0e10, "sicbo": 7.0e10, "blackjack": 7.0e10, "poker": 7.0e10, "crash": 7.0e10, "plinko": 7.0e10, "races": 7.0e10, "tower": 7.0e10}
	g.flush_changes()
	for size in [Vector2i(390, 844), Vector2i(320, 568), Vector2i(844, 390)]:
		g.ui["text_size"] = 1.3 if size.x == 320 else 1.0   # Settings > Text size
		root.size = size
		kit.relayout()
		await create_timer(0.5).timeout
		for pa in [["slots_page", "classic"], ["slots_page", "neon"], ["forge_page", ""], ["roulette_page", ""], ["sicbo_page", ""], ["blackjack_page", ""],
				["video_poker_page", ""], ["crash_page", ""], ["plinko_page", ""], ["race_page", ""], ["tower_page", ""]]:
			var path := "res://scripts/%s.gd" % pa[0]
			var p = load(path).new(pa[1]) if pa[1] != "" else load(path).new()
			main.set("_last_push_ms", -100000)
			main.push(p)
			await create_timer(0.8).timeout
			var tag := "%s at %dx%d" % [pa[1] if pa[1] != "" else pa[0].trim_suffix("_page"), size.x, size.y]
			var mt := DeskT.money_text(p)
			_ok(mt.is_empty(), "money: %s, each word on one line inside its box %s" % [tag, mt])
			p.status.set_win(8.88e10, true)
			p.status.win_c.text = "Free spins total"   # the longest caption
			p.status._fit_row()
			await create_timer(0.7).timeout
			mt = DeskT.money_text(p)
			_ok(mt.is_empty(), "money: %s, and with a long win %s" % [tag, mt])
			var sq := DeskT.squashed(p)
			_ok(sq.is_empty(), "money: %s, no rows squeezed together %s" % [tag, sq])
			for l in [p.status.jp_l, p.status.rk_l]:
				if l == p.status.jp_l and not p.in_jackpot():
					_ok(not l.is_visible_in_tree(), "money: %s says nothing of a jackpot" % tag)
					continue
				if p.status.links_off:   # blackjack on the very shortest phones: the lobby has Rakeback
					_ok(p.very_short() and p.game_id() == "blackjack" and not l.is_visible_in_tree(), "money: %s leaves Rakeback to the lobby" % tag)
					continue
				_ok(l.is_visible_in_tree() and l.size.y >= 47.5 and l.size.x >= 47.5 and l.get_theme_font_size("font_size") >= 13, "money: %s, '%s' is a whole button (%s)" % [tag, l.text, l.size])
			var go: Rect2 = p.go_button().get_global_rect()
			var floor_y: float = root.get_visible_rect().size.y - (0.0 if kit.rail else 76.0)
			_ok(go.end.y <= floor_y + 1.0, "money: %s, the main button is on screen (%d of %d)" % [tag, int(go.end.y), int(floor_y)])
			if pa[1] == "classic":
				await _tap(p.status.rk_l)
				await create_timer(0.4).timeout
				_ok(kit.has_open() and _open_text().begins_with("Rakeback"), "money: %s, one tap opens Rakeback" % tag)
				while kit.close_top():
					await create_timer(0.3).timeout
				_ok(p.quick_action().size() == (1 if p.bar_tight else 0) and p._quick_b2.visible != p.bar_tight, "money: %s, Quick is on the bar or in the Auto card" % tag)
			main.pop()
			await create_timer(0.45).timeout
	g.ui["text_size"] = 1.0
	root.size = Vector2i(390, 844)
	kit.relayout()
	g.casino["chips"] = chips0
	g.ui["casino_bets"] = keep
	g.flush_changes()
	await create_timer(0.5).timeout


func _pages() -> void:
	var g = root.get_node("Game")
	g.reset_game(true)
	root.size = Vector2i(390, 844)   # the phone's screen in game units (as fit_test)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.reduce_motion = true   # results show at once, so the test stays quick
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(5.0e5)
	g.recalc()
	main.show_page(3)
	await create_timer(0.5).timeout
	# One layout on every game (design pass): the "i", the status row, and one
	# primary button whose bottom sits at the same height, just above the nav bar.
	# Also with the phone's status bar and gesture bar taking room (main.gd's safe area).
	for inset in [[0.0, 0.0], [44.0, 24.0]]:
		main._content.offset_top = inset[0]
		main._content.offset_bottom = -inset[1]
		await create_timer(0.3).timeout
		var screen_h := int(844.0 - inset[0] - inset[1])
		var bottom: float = root.get_visible_rect().size.y - inset[1] - 104.0
		for pa in [["res://scripts/slots_page.gd", "classic"], ["res://scripts/forge_page.gd", ""], ["res://scripts/roulette_page.gd", ""],
				["res://scripts/blackjack_page.gd", ""], ["res://scripts/video_poker_page.gd", ""], ["res://scripts/crash_page.gd", ""],
				["res://scripts/plinko_page.gd", ""], ["res://scripts/race_page.gd", ""], ["res://scripts/tower_page.gd", ""],
				["res://scripts/sicbo_page.gd", ""]]:
			var lp = load(pa[0]).new(pa[1]) if pa[1] != "" else load(pa[0]).new()
			main.push(lp)
			await create_timer(0.8).timeout
			var name: String = pa[0].get_file().get_basename()
			var last: Control = lp.dock.get_child(lp.dock.get_child_count() - 1)
			var end_y: float = last.get_global_rect().end.y
			_ok(absf(end_y - bottom) <= 1.0 and last.size.y >= 55.5, "%s at %d: the primary is 56 px and ends at y %.0f (%.0f)" % [name, screen_h, bottom, end_y])
			_ok(lp.info_b != null and lp.info_b.is_visible_in_tree() and lp.status.is_visible_in_tree(), "%s: has the i button and the status row" % name)
			var wide: float = root.get_visible_rect().size.x
			_ok(lp.body.get_global_rect().end.x <= wide - 15.5, "%s: nothing pushes the page wider than the screen (%.0f)" % [name, lp.body.get_global_rect().end.x])
			var small := _small(lp)
			_ok(small.is_empty(), "%s: every button is at least 48 px %s" % [name, str(small)])
			lp.show_info()
			await create_timer(0.3).timeout
			_ok(root.get_node("Kit").has_open(), "%s: i opens the rules" % name)
			var trims := DeskT.count_shown(lp, CasinoGame.trim_text())
			_ok(trims == 0, "%s: no small print on the table (the jackpot's share shows %d time(s))" % [name, trims])
			var said := _open_text().contains("%d%%" % int(round(Data.JP_TRIM * 100.0)))
			# (a slot's paytable is after it: the Jackpot card says it, slots_ui_test)
			_ok(said == (lp.in_jackpot() and not lp.status_in_dock), "%s: the i sheet says the jackpot's share, in the games whose table shows pays before it (%s)" % [name, said])
			var shown := DeskT.return_shown(root)
			_ok(shown == "", "%s: the game and its rules show no return figure (%s)" % [name, shown])
			while root.get_node("Kit").close_top():
				await create_timer(0.3).timeout
			main.pop()
			await create_timer(0.5).timeout
	main._content.offset_top = 0.0
	main._content.offset_bottom = 0.0
	await create_timer(0.3).timeout
	await _money_panel(main, g)
	# The phone lobby shows no return figure either (the owner's call).
	main.show_page(main.SEC_CASINO)
	await create_timer(0.6).timeout
	var lobby_ret := DeskT.return_shown(root)
	_ok(lobby_ret == "", "the casino lobby shows no return figure (%s)" % lobby_ret)
	main.show_page(3)
	await create_timer(0.4).timeout
	# No chips: a tap on SPIN still answers (it offers chips), it is not swallowed.
	var chips_keep: float = g.casino["chips"]
	g.casino["chips"] = 0.0
	var zp = load("res://scripts/slots_page.gd").new("classic")
	main.push(zp)
	await create_timer(0.8).timeout
	await _tap(zp._spin_b)
	await create_timer(0.4).timeout
	_ok(root.get_node("Kit").has_open(), "slots: SPIN with no chips offers chips")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.5).timeout
	g.casino["chips"] = chips_keep
	for path in ["res://scripts/video_poker_page.gd", "res://scripts/crash_page.gd", "res://scripts/plinko_page.gd", "res://scripts/race_page.gd", "res://scripts/tower_page.gd"]:
		var pg = load(path).new()
		main.push(pg)
		await create_timer(1.0).timeout
		var small := _small(pg)
		_ok(small.is_empty(), "%s: every button is at least 48 px %s" % [path.get_file(), str(small)])
		var c0: float = g.chips()
		var b0: float = float(g.counters.get("casino_bet", 0.0))
		var w0: float = float(g.counters.get("casino_won", 0.0))
		await _tap(pg.play_button())
		if pg.has_method("finish_for_test"):
			await pg.finish_for_test()
		await create_timer(0.8).timeout
		var bet: float = float(g.counters.get("casino_bet", 0.0)) - b0
		var won: float = float(g.counters.get("casino_won", 0.0)) - w0
		_ok(bet > 0.0, "%s: a wobbly tap on the play button bets" % path.get_file())
		_ok(absf(g.chips() - (c0 - bet + won)) < 0.01, "%s: chips are exact (bet %s, won %s)" % [path.get_file(), g.money_short(bet), g.money_short(won)])
		var sv = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
		for wait_i in 15:   # a busy machine can write the save a moment later (the check was flaky)
			if typeof(sv) == TYPE_DICTIONARY and absf(float(sv["casino"]["chips"]) - g.chips()) < 0.01:
				break
			await create_timer(0.2).timeout
			sv = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
		_ok(typeof(sv) == TYPE_DICTIONARY and absf(float(sv["casino"]["chips"]) - g.chips()) < 0.01, "%s: the result is saved" % path.get_file())
		main.pop()
		await create_timer(0.6).timeout
	# Crash: an unfinished round with no auto target is lost on restart.
	g.ui["crash_round"] = {"crash": 3.0, "stake": 100.0, "target": 0.0, "paid": false}
	var cp = load("res://scripts/crash_page.gd").new()
	var cc0: float = g.chips()
	main.push(cp)
	await create_timer(0.8).timeout
	_ok(not g.ui.has("crash_round") and absf(g.chips() - cc0) < 0.01, "crash: a round left open by closing the app is lost, never refunded")
	main.pop()
	await create_timer(0.6).timeout
	# Tower: a climb left open waits for you, with the same tower (no re-roll).
	var tp = load("res://scripts/tower_page.gd").new()
	main.push(tp)
	await create_timer(0.8).timeout
	var tc0: float = g.chips()
	tp._on_go()   # start a climb
	await create_timer(0.2).timeout
	var tr0: Dictionary = g.ui.get("tower_round", {}).duplicate(true)
	_ok(not tr0.is_empty() and g.chips() < tc0, "tower: the bet is taken and the climb is saved")
	main.pop()
	await create_timer(0.6).timeout
	var tp2 = load("res://scripts/tower_page.gd").new()
	main.push(tp2)
	await create_timer(0.8).timeout
	_ok(g.ui.has("tower_round") and g.ui["tower_round"]["layout"] == tr0["layout"] and int(g.ui["tower_round"]["step"]) == int(tr0["step"]), "tower: coming back finds the same climb, never re-rolled")
	# The row that takes taps is at least 48 px high, on every mode's tallest tower.
	var row_h: float = tp2._board._row_span(int(g.ui["tower_round"]["step"])).y
	var hard_h := 999.0
	var keep_round = tp2._board.rnd
	tp2._board.rnd = {"mode": "hard", "step": 0, "layout": [], "picks": []}
	for m in TowerMath.ORDER:
		tp2._board.mode = m
		hard_h = minf(hard_h, tp2._board._row_span(0).y)
	tp2._board.rnd = keep_round
	tp2._board.mode = String(g.ui["tower_round"]["mode"])
	_ok(row_h >= 48.0 and hard_h >= 48.0, "tower: the row to pick is at least 48 px high (%d, smallest %d)" % [int(row_h), int(hard_h)])
	await tp2.finish_for_test()
	_ok(not g.ui.has("tower_round"), "tower: cashing out ends the climb")
	main.pop()
	await create_timer(0.6).timeout
	# Bet shortcuts: ½ halves and ×2 doubles, inside the table limits.
	var bp = load("res://scripts/plinko_page.gd").new()
	main.push(bp)
	await create_timer(0.8).timeout
	var bb = bp._bet
	# A known pile (1.11.2): the ladder's lowest step is chips / 500, so the
	# chips left by the rounds above (about 495K, but it moved with timing)
	# could make it 1,000 and ½ had nowhere to go.
	g.casino["chips"] = 2.0e5
	bb.value = 1000.0
	bb.half.pressed.emit()
	var v_half: float = bb.value
	bb.dbl.pressed.emit()
	bb.dbl.pressed.emit()
	_ok(is_equal_approx(v_half, 500.0) and is_equal_approx(bb.value, minf(2000.0, g.casino_max_bet())), "bet bar: ½ halves and ×2 doubles (%s, %s)" % [v_half, bb.value])
	for k in 40:
		bb.dbl.pressed.emit()
	_ok(bb.value <= g.casino_max_bet() + 0.01, "bet bar: ×2 stops at the table limit")
	main.pop()
	await create_timer(0.6).timeout
	# Jackpot on a real game: forced, it pays the pot into chips once and celebrates.
	var kit = root.get_node("Kit")
	var jpp = load("res://scripts/plinko_page.gd").new()
	g.settle_jackpot()
	g.casino["chips"] = maxf(g.chips(), g.casino_ref_bet() * 3.0)   # earlier suites may have spent them
	main.push(jpp)
	await create_timer(0.8).timeout
	jpp._bet.value = g.casino_ref_bet()
	var jc0: float = g.chips()
	var jwin: float = g.jackpot_win_for(g.casino_ref_bet())
	var jb0 := float(g.counters.get("casino_bet", 0.0))
	var jw0 := float(g.counters.get("casino_won", 0.0))
	g.jp_force = 1
	var keep_rm: bool = g.reduce_motion
	g.reduce_motion = true   # the ball lands at once
	jpp._on_drop()
	## Wait for the ball to land (slow when the lanes run side by side).
	for _w in range(50):
		await create_timer(0.2).timeout
		if g.jackpot_pending() == 0.0 and _jp_show(kit) != null:
			break
	g.reduce_motion = keep_rm
	_ok(g.jackpot_pending() == 0.0 and g.chips() >= jc0 - g.casino_ref_bet() + jwin - 1.0, "jackpot: the plinko round pays the pot into chips, even in a losing bucket (%s)" % g.money_short(jwin))
	_ok(_jp_show(kit) != null, "jackpot: the full-screen jackpot show plays")
	# The "Last" strip shows the real net of that round: the win and the jackpot, less the bet.
	var jlast: Array = g.ui.get("casino_last", {}).get("plinko", [])
	var jnet := (float(g.counters.get("casino_won", 0.0)) - jw0) - (float(g.counters.get("casino_bet", 0.0)) - jb0)
	_ok(not jlast.is_empty() and absf(float(jlast[0]) - jnet) < 0.02 and jnet > 0.0, "jackpot: the Last strip shows the real net with the jackpot (%s, paid net %s)" % [str(jlast[0]) if not jlast.is_empty() else "-", g.money_short(jnet)])
	var jr0 := int(g.counters.get("casino_rounds", 0))
	await _tap(jpp._go)
	await create_timer(0.4).timeout
	_ok(int(g.counters.get("casino_rounds", 0)) == jr0 and _jp_show(kit) == null, "jackpot: a tap skips the show and goes no further (no round played under it)")
	await _tap(jpp._go)
	_ok(int(g.counters.get("casino_rounds", 0)) == jr0 + 1, "jackpot: the next tap on Drop plays")
	var jshow := JackpotShow.debug_show(self)
	await create_timer(JackpotShow.LIFE + 0.6).timeout
	_ok(not is_instance_valid(jshow), "jackpot: the show frees itself after %.1f s, blocking nothing longer" % JackpotShow.LIFE)
	while kit.close_top():
		await create_timer(0.2).timeout
	main.pop()
	await create_timer(0.6).timeout
	# Tower: a jackpot on a climb counts in its Last strip too.
	var jtp = load("res://scripts/tower_page.gd").new()
	main.push(jtp)
	await create_timer(0.6).timeout
	g.ui.erase("tower_round")
	var tb0 := float(g.counters.get("casino_bet", 0.0))
	var tw0 := float(g.counters.get("casino_won", 0.0))
	g.jp_force = 1
	jtp._on_go()
	await jtp.finish_for_test()
	while kit.close_top():
		await create_timer(0.2).timeout
	var tlast: Array = g.ui.get("casino_last", {}).get("tower", [])
	var tnet := (float(g.counters.get("casino_won", 0.0)) - tw0) - (float(g.counters.get("casino_bet", 0.0)) - tb0)
	_ok(g.jackpot_pending() == 0.0 and not tlast.is_empty() and absf(float(tlast[0]) - tnet) < 0.02 and tnet > 0.0, "jackpot: the tower's Last strip shows the real net with the jackpot (%s)" % g.money_short(tnet))
	main.pop()
	await create_timer(0.5).timeout
	# Roulette: a jackpot shows in the result line and the Win, and the chips catch up.
	var jrp = load("res://scripts/roulette_page.gd").new()
	main.push(jrp)
	await create_timer(0.6).timeout
	jrp._place("red", "red", null)
	var rw0 := float(g.counters.get("casino_won", 0.0))
	g.jp_force = 1
	jrp._on_spin()
	for _w in range(30):
		await create_timer(0.2).timeout
		if not jrp._spinning:
			break
	await create_timer(0.8).timeout
	while kit.close_top():
		await create_timer(0.2).timeout
	# A winning bet's chips are paid across first (a short animation), so poll
	# with a generous deadline: the figures must all settle on the paid sums.
	var rwon := 0.0
	var r_ok := false
	for _w in range(40):
		rwon = float(g.counters.get("casino_won", 0.0)) - rw0
		r_ok = g.jackpot_pending() == 0.0 and jrp._win_l.text.ends_with("jackpot") and jrp.status.win_l.text == g.money_short(rwon) and jrp.status.chips_l.text == g.money(g.chips())
		if r_ok:
			break
		await create_timer(0.25).timeout
		while kit.close_top():
			await create_timer(0.2).timeout
	_ok(r_ok, "jackpot: roulette says so, Win shows %s and the chips are current (line '%s', win '%s', chips '%s' of %s)" % [g.money_short(rwon), jrp._win_l.text, jrp.status.win_l.text, jrp.status.chips_l.text, g.money(g.chips())])
	main.pop()
	await create_timer(0.5).timeout
	# The jackpot shows from the rounds above have had their 3.6 s (they take taps while up).
	for _w in range(30):
		if _jp_show(root.get_node("Kit")) == null:
			break
		await create_timer(0.2).timeout
	# Bets: a game opens at about 2% of the table limit, then at the last bet you chose.
	var mb: float = g.casino_max_bet()
	g.ui.erase("casino_bets")
	var dp = load("res://scripts/race_page.gd").new()
	main.push(dp)
	await create_timer(0.6).timeout
	_ok(is_equal_approx(dp._bet.value, CasinoGame.default_bet(mb)) and dp._bet.value <= mb * 0.02 + 0.01 and dp._bet.value >= mb * 0.005, "bets: a new game starts near 2%% of the max bet (%s of %s)" % [g.money_short(dp._bet.value), g.money_short(mb)])
	# 1.11.x: tap the amount to type a bet; shorthand works; Bet sets it.
	var kit_t = root.get_node("Kit")
	await _tap(dp._bet._mid)
	await create_timer(0.5).timeout
	var fields: Array = kit_t.find_children("*", "LineEdit", true, false)
	_ok(kit_t.has_open() and fields.size() >= 1, "bets: a tap on the amount opens Your bet with a box to type in")
	var want_t: float = minf(2500.0, g.chips())
	if fields.size() >= 1:
		var fld: LineEdit = fields[fields.size() - 1]
		fld.text = "2.5K" if want_t >= 2500.0 else str(want_t)
		fld.text_changed.emit(fld.text)
		fld.text_submitted.emit(fld.text)
		await create_timer(0.5).timeout
	_ok(absf(dp._bet.value - want_t) < 0.01 and not kit_t.has_open(), "bets: typing 2.5K sets the bet to %s (%s)" % [g.money_short(want_t), g.money_short(dp._bet.value)])
	while kit_t.close_top():
		await create_timer(0.3).timeout
	dp._bet.value = CasinoGame.default_bet(mb)
	dp._bet.plus.pressed.emit()
	var chose: float = dp._bet.value
	main.pop()
	await create_timer(0.5).timeout
	var dp2 = load("res://scripts/race_page.gd").new()
	main.push(dp2)
	await create_timer(0.6).timeout
	# (a saved bet past the win cap comes back as the full-pay bet: round 3)
	var back_want := minf(chose, maxf(float(dp2._bet._ladder[0]), floorf(CasinoGame.full_pay_bet(dp2._bet.pay_x) * 100.0) / 100.0))
	_ok(chose > CasinoGame.default_bet(mb) and is_equal_approx(dp2._bet.value, back_want), "bets: coming back keeps the last bet you chose, within the win cap (%s)" % g.money_short(dp2._bet.value))
	main.pop()
	await create_timer(0.5).timeout
	g.ui["casino_bets"]["races"] = mb * 10.0   # a limit that fell (after a rebirth)
	var dp3 = load("res://scripts/race_page.gd").new()
	main.push(dp3)
	await create_timer(0.6).timeout
	_ok(dp3._bet.value <= mb + 0.01, "bets: a remembered bet over today's limit starts at the default instead")
	main.pop()
	await create_timer(0.5).timeout
	# Quick spins: a switch on the slots and Sun Forge bet bars, kept in Game.ui.
	g.ui["casino_quick"] = false
	var qp = load("res://scripts/slots_page.gd").new("classic")
	main.push(qp)
	await create_timer(0.6).timeout
	var qb: Button = qp.find_meta_button("quick")   # 1.11.x: in the slot bar's Spin row
	_ok(qb != null and qb.is_visible_in_tree() and qp._machine.speed == 1.0, "quick spins: the slots show a Quick switch, off at first")
	if qb != null:
		qb.pressed.emit()
	_ok(bool(g.ui.get("casino_quick", false)) and qp._machine.speed > 1.0 and CasinoGame.quick_t(1.0) < 1.0, "quick spins: Quick shortens the reels and waits")
	main.pop()
	await create_timer(0.5).timeout
	var qf = load("res://scripts/forge_page.gd").new()
	main.push(qf)
	await create_timer(0.6).timeout
	_ok(qf._grid.speed > 1.0, "quick spins: Sun Forge keeps the switch")
	main.pop()
	await create_timer(0.5).timeout
	g.ui["casino_quick"] = false
	# Figures the player reads come from Data: the jackpot's share under the
	# boards. Details and the status row show no return figure.
	var trim := int(round(Data.JP_TRIM * 100.0))
	_ok(CasinoGame.trim_text() == "%d%% of wins feeds the jackpot" % trim, "plinko and roulette: the jackpot share line reads its figure from Data")
	for pa in [["res://scripts/plinko_page.gd", "plinko"], ["res://scripts/roulette_page.gd", "roulette"], ["res://scripts/blackjack_page.gd", "blackjack"], ["res://scripts/video_poker_page.gd", "poker"]]:
		var ip = load(pa[0]).new()
		main.push(ip)
		await create_timer(0.6).timeout
		_ok(DeskT._return_in(ip.details_text()) == "", "%s: Details shows no return figure" % pa[1])
		if not ip.in_jackpot():
			# Outside the jackpot nothing is said of it: Rakeback stands alone.
			ip.status.set_win(1.23e6, true)
			await create_timer(0.8).timeout
			var mt := DeskT.money_text(ip)
			_ok(not ip.status.jp_l.is_visible_in_tree() and ip.status.rk_l.is_visible_in_tree() and mt.is_empty(), "%s: Rakeback alone, and with a big win beside the chips every figure fits %s" % [pa[1], mt])
		main.pop()
		await create_timer(0.5).timeout
	# The daily wheel: once a day.
	g.casino["wheel_day"] = -1
	_ok(g.wheel_ready(), "wheel: a free spin is ready")
	var cash0: float = g.cash + g.chips()
	var got: Dictionary = g.spin_wheel()
	_ok(not got.is_empty() and absf(g.cash + g.chips() - cash0 - float(got["amount"])) < 0.01, "wheel: the prize is paid")
	_ok(not got.is_empty() and absf(float(got["amount"]) - WheelSheet.prize(int(got["index"]))) < 0.01, "wheel: the sheet's figure (%s) is what it paid" % g.money_short(float(got.get("amount", 0.0))))
	_ok(not g.wheel_ready() and g.spin_wheel().is_empty(), "wheel: only once a day")
	await _wheel_clear(main, g)
	g.reduce_motion = false
	g.reset_game(true)

	# Landscape (1.2): the phone on its side. Every game: the main button fully
	# on screen and right of the tab rail, the table at least 300 px wide.
	g.grant_node("u_casino")   # earlier parts of this test start new games
	g.grant_node("u_tables")
	g.casino["chips"] = 5.0e5
	root.size = Vector2i(844, 390)
	await create_timer(0.6).timeout
	var lkit = root.get_node("Kit")
	_ok(lkit.landscape, "landscape: the frame switches when the screen is wider than tall")
	var lrail: float = main._nav.get_global_rect().end.x
	var lvr: Rect2 = root.get_visible_rect()
	for pa in [["res://scripts/slots_page.gd", "classic"], ["res://scripts/forge_page.gd", ""], ["res://scripts/roulette_page.gd", ""],
			["res://scripts/blackjack_page.gd", ""], ["res://scripts/video_poker_page.gd", ""], ["res://scripts/crash_page.gd", ""],
			["res://scripts/plinko_page.gd", ""], ["res://scripts/race_page.gd", ""], ["res://scripts/tower_page.gd", ""],
			["res://scripts/sicbo_page.gd", ""]]:
		var llp = load(pa[0]).new(pa[1]) if pa[1] != "" else load(pa[0]).new()
		main.push(llp)
		await create_timer(0.8).timeout
		var lname: String = pa[0].get_file().get_basename()
		var llast: Control = llp.dock.get_child(llp.dock.get_child_count() - 1)
		var lr: Rect2 = llast.get_global_rect()
		_ok(lr.end.y <= lvr.size.y + 0.5 and lr.position.y >= 0.0 and lr.end.x <= lvr.size.x + 0.5 and lr.position.x >= lrail, "landscape %s: the main button is on screen, right of the rail (%s)" % [lname, str(lr)])
		_ok(llast.size.y >= 55.5, "landscape %s: the main button is 56 px" % lname)
		_ok(llp.area.size.x >= 300.0, "landscape %s: the table is at least 300 px wide (%.0f)" % [lname, llp.area.size.x])
		_ok(llp.info_b.is_visible_in_tree() and llp.info_b.get_global_rect().end.y <= lvr.size.y, "landscape %s: the i button shows" % lname)
		var lsmall := _small(llp)
		_ok(lsmall.is_empty(), "landscape %s: every button is at least 48 px %s" % [lname, str(lsmall)])
		if lname == "roulette_page":
			# Both tabs fit sideways too, with zero as the tall cell on the left.
			var rfits := true
			for key in ["straight:17", "red"]:
				llp.show_bet(key)
				await process_frame
				await process_frame
				var rsc: ScrollContainer = llp._mat_scroll
				rfits = rfits and llp._mat.size.y <= rsc.size.y + 1.0 and not rsc.get_v_scroll_bar().visible
			var z: Button = llp._cells["straight:0"]
			_ok(rfits and z.size.y > z.size.x * 2.0, "landscape roulette: both tabs fit with no scrolling, zero is tall (%s)" % str(z.size))
		if not llp.in_jackpot():
			# Sideways the column is narrower: a wide win still fits.
			llp.status.set_win(8.88e7, true)
			await create_timer(0.8).timeout
			var lmt := DeskT.money_text(llp)
			_ok(not llp.status.jp_l.is_visible_in_tree() and llp.status.rk_l.is_visible_in_tree() and lmt.is_empty(), "landscape %s: Rakeback alone, every figure fits %s" % [lname, lmt])
		if lname == "tower_page":
			_ok(llp._board._row_span(0).y >= 48.0, "landscape tower: the row to pick is at least 48 px (%d)" % int(llp._board._row_span(0).y))
		main.pop()
		await create_timer(0.5).timeout
	# Turning the phone mid-round never touches the stake or the pay.
	var lcp = load("res://scripts/crash_page.gd").new()
	main.push(lcp)
	await create_timer(0.8).timeout
	var lc0: float = g.chips()
	var lb0: float = float(g.counters.get("casino_bet", 0.0))
	var lw0: float = float(g.counters.get("casino_won", 0.0))
	lcp.play_button().pressed.emit()   # start a round (the tap itself is tested above)
	await create_timer(0.2).timeout
	root.size = Vector2i(390, 844)
	await create_timer(0.3).timeout
	root.size = Vector2i(844, 390)
	await create_timer(0.3).timeout
	if lcp.has_method("finish_for_test"):
		await lcp.finish_for_test()
	await create_timer(0.8).timeout
	var lbet: float = float(g.counters.get("casino_bet", 0.0)) - lb0
	var lwon: float = float(g.counters.get("casino_won", 0.0)) - lw0
	_ok(lbet > 0.0 and absf(g.chips() - (lc0 - lbet + lwon)) < 0.01, "rotating mid-round: one bet, chips exact (bet %s, won %s)" % [g.money_short(lbet), g.money_short(lwon)])
	_ok(lcp.dock.get_parent() == lcp.side, "after turning back to landscape the dock is in the side column again")
	main.pop()
	await create_timer(0.5).timeout
	root.size = Vector2i(390, 844)
	await create_timer(0.5).timeout
	_ok(not lkit.landscape, "portrait again after turning back")
	await _double_taps(main, g)


func _find_sheet(n: Node) -> Node:
	if n is WheelSheet:
		return n
	for c in n.get_children():
		var r := _find_sheet(c)
		if r != null:
			return r
	return null


func _wheel_clear(main, g) -> void:
	## 1.10.1: a free spin shows plainly (a dot on Items, the lobby's card),
	## the result says what was won and where it went, and the spin never
	## stalls a frame (the pointer once redrew in a loop for 140 ms a peg).
	var kit = root.get_node("Kit")
	main.tab_request(0)
	await create_timer(0.2).timeout
	main._update_badges()   # (the 1 s timer's job) the day's spin is used: no dot
	g.casino["wheel_day"] = -1
	main._update_badges()
	_ok(main._nav._badges[3].visible, "wheel: a free spin puts a dot on Items")
	var ip = ItemsPage.new()
	main.push(ip)
	await create_timer(0.4).timeout
	_ok(ip._casino_row.sub_l.text == "Free spin ready", "wheel: the Items casino row says Free spin ready (%s)" % ip._casino_row.sub_l.text)
	main.pop()
	await create_timer(0.4).timeout
	_ok(WheelSheet.where_words({"kind": "chips", "amount": 50.0}) == "Chips"
		and WheelSheet.where_words({"kind": "cash", "amount": 50.0, "banked": 0.0}) == "Cash"
		and WheelSheet.where_words({"kind": "cash", "amount": 50.0, "banked": 50.0}) == "Savings"
		and WheelSheet.where_words({"kind": "cash", "amount": 50.0, "banked": 20.0}) == "Cash, £20 into savings",
		"wheel: the result says where the prize went (cash, chips, savings or both)")
	g.reduce_motion = false
	WheelSheet.open()
	await create_timer(0.6).timeout
	var ws = _find_sheet(root)
	_ok(ws != null and not ws._prize.visible and ws._btn.text == "Spin" and not bool(ws._btn.get_meta("blocked", true)), "wheel: the sheet offers Spin, and no result yet")
	if ws == null:
		return
	_wheel_plain(ws, "before a spin")
	# Every slice shows the money it pays now, and follows the income until the spin.
	_ok(_wheel_live(ws, g) == "", "wheel: each slice shows the money it pays now (%s)" % _wheel_live(ws, g))
	var old_first: String = ws._view.words[0]
	g.cash += 1.0e12
	for i in 4:
		g.open_business("shop", "Shop")
	g.biz["shop"]["units"] = int(g.biz["shop"]["units"]) + 40
	g.recalc()
	await create_timer(1.3).timeout
	var moved: bool = ws._view.words[0] != old_first   # by itself, within its one second tick
	ws._tick()   # income moves between two ticks: compare at the same moment
	_ok(moved and _wheel_live(ws, g) == "", "wheel: and follows your income while it waits (%s, was %s) %s" % [ws._view.words[0], old_first, _wheel_live(ws, g)])
	var chips0: float = g.chips()
	var te0: float = g.total_earned
	ws._spin()
	# What it paid, read at once: income goes on arriving while the wheel turns.
	var paid: float = maxf(g.chips() - chips0, g.total_earned - te0)
	# More income mid-spin moves nothing on the wheel: the slices are the spin's.
	var hour0: float = WheelSheet.hour_value()
	var words0: PackedStringArray = ws._view.words.duplicate()
	g.biz["shop"]["units"] = int(g.biz["shop"]["units"]) + 60
	g.recalc()
	_ok(WheelSheet.hour_value() > hour0 * 1.05, "wheel: (setup) an hour of income grew mid-spin (%s to %s)" % [g.money_short(hour0), g.money_short(WheelSheet.hour_value())])
	var worst := 0.0
	var t0 := Time.get_ticks_msec()
	var last := t0
	while Time.get_ticks_msec() - t0 < 3800:
		await process_frame
		var now := Time.get_ticks_msec()
		worst = maxf(worst, float(now - last))
		last = now
	await create_timer(0.3).timeout
	var won: Dictionary = ws._won
	_ok(not won.is_empty() and absf(paid - float(won["amount"])) < 0.01 and ws._prize.visible and ws._prize.text == "+" + g.money_short(paid),
		"wheel: the big line is the prize paid (%s, paid %s)" % [ws._prize.text, g.money_short(paid)])
	_ok(ws._view.words == words0 and _slice_under(ws._view.angle) == int(won["index"]) and ws._view.words[int(won["index"])] == g.money_short(paid),
		"wheel: the slice it stopped on says the money paid (%s, paid %s)" % [ws._view.words[int(won["index"])], g.money_short(paid)])
	_wheel_plain(ws, "after a spin")
	_ok(ws._where.is_visible_in_tree() and ws._where.text == WheelSheet.where_words(won), "wheel: and where it went (%s)" % ws._where.text)
	_ok(ws._btn.text.begins_with("Next spin in ") and not g.wheel_ready() and g.wheel_next_s() > 0.0 and g.wheel_next_s() <= 86400.0,
		"wheel: the button says when the next free spin comes (%s)" % ws._btn.text)
	_ok(worst < 100.0, "wheel: no frame stalls while it spins (longest %d ms)" % int(worst))
	kit.close_top()
	await create_timer(0.4).timeout
	main._update_badges()
	_ok(not main._nav._badges[3].visible, "wheel: the Items dot goes once the spin is used")
	await _wheel_unspoilt(main, g)


func _wheel_live(ws, g) -> String:
	## The slices whose words are not the money they would pay now.
	var bad := ""
	for i in Data.WHEEL.size():
		var pays: float = g.wheel_hour() * float(Data.WHEEL[i][1]) / 60.0
		if ws._view.words[i] != g.money_short(pays):
			bad += "slice %d says %s, pays %s; " % [i, ws._view.words[i], g.money_short(pays)]
	return bad


func _wheel_plain(ws, when: String) -> void:
	## The owner landed on "20 min" and got £17.2M: the sheet and its slices
	## speak of money only, never of minutes, hours or income.
	var words := _sheet_words(ws) + "\n".join(ws._view.words)
	var re := RegEx.create_from_string("(?i)\\b(min|mins|minutes|h|hour|hours|income|slice|slices|free)\\b")
	var hit := re.search(words)
	_ok(hit == null and ws._view.words.size() == Data.WHEEL.size(), "wheel, %s: no time or income to work out ('%s')" % [when, hit.get_string() if hit != null else ""])


func _wheel_unspoilt(main, g) -> void:
	## The prize is paid as the spin starts, but the figures behind the sheet
	## only move when the wheel stops (or the sheet closes).
	var kit = root.get_node("Kit")
	g.reduce_motion = false
	var page = CasinoPage.new()
	main.push(page)
	await create_timer(0.5).timeout
	g.casino["wheel_day"] = -1
	page.refresh()
	_ok(page._wheel_card.visible and page._wheel_row.title_l.text == "Daily wheel" and page._wheel_row.value_l.text == "Spin" and not page._wheel_row.sub_l.visible,
		"wheel: the lobby's row says Daily wheel and Spin, once each (%s, %s)" % [page._wheel_row.title_l.text, page._wheel_row.value_l.text])
	for mode in ["stops", "closed", "cash"]:
		g.casino["wheel_day"] = -1
		WheelSheet.open()
		await create_timer(0.6).timeout
		var ws = _find_sheet(root)
		var before: String = page._chips.text
		var chips0: float = g.chips()
		# A seed that lands on a chips slice (cash for the last run).
		var want := "cash" if mode == "cash" else "chips"
		var s := 1
		while true:
			seed(s)
			var roll := randi() % 100
			var i := 0
			while roll >= int(Data.WHEEL[i][2]):
				roll -= int(Data.WHEEL[i][2])
				i += 1
			if String(Data.WHEEL[i][0]) == want:
				break
			s += 1
		seed(s)
		ws._spin()
		await create_timer(0.8).timeout   # changes have been announced by now
		if want == "chips":
			_ok(g.chips() > chips0 and page._chips.text == before and is_equal_approx(g.shown_chips(), chips0),
				"wheel (%s): the lobby's chips don't move while it spins (%s, was %s)" % [mode, page._chips.text, before])
		else:
			_ok(g.shown_cash() < g.cash - 1.0, "wheel: a cash prize is kept off the shown cash while it spins")
		if mode == "closed":
			kit.close_top()
			await create_timer(0.6).timeout
		else:
			await create_timer(3.4).timeout
		_ok(is_equal_approx(g.shown_chips(), g.chips()) and is_equal_approx(g.shown_cash(), g.cash)
			and (want == "cash" or page._chips.text != before), "wheel (%s): then the prize shows (%s)" % [mode, page._chips.text])
		if mode != "closed":
			kit.close_top()
			await create_timer(0.5).timeout
	main.pop()
	await create_timer(0.4).timeout


func _find_btn(n: Node, text: String) -> Button:
	if n is Button and (n as Button).text == text and (n as Button).is_visible_in_tree():
		return n
	for c in n.get_children():
		var r := _find_btn(c, text)
		if r != null:
			return r
	return null


func _find_class(n: Node, cls: Script) -> Node:
	if n.get_script() == cls:
		return n
	for c in n.get_children():
		var r := _find_class(c, cls)
		if r != null:
			return r
	return null


func _fixes_b() -> void:
	## The casino hunt fixes (B1 to B9): typed-bet buttons keep the exact amount,
	## the ladder's floor can win, capped rounds say so, chips sheets in the
	## minus, autoplay waits and never opens a sheet, a made poker hand stays.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	g.reset_game(true)
	root.size = Vector2i(390, 844)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.reduce_motion = true
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(5.0e5)
	g.recalc()
	# B1: All in puts the exact chips behind the rounded text; Bet takes them.
	g.casino["chips"] = 7777777.0   # money_short rounds this UP (7.78M)
	var got := [-1.0]
	CasinoGame.bet_entry(1234567.0, 1.0, 2.0, func(v: float): got[0] = v)
	await create_timer(0.4).timeout
	_find_btn(kit, "Bet").pressed.emit()
	await create_timer(0.2).timeout
	_ok(absf(got[0] - 1234567.0) < 0.01, "B1: an unedited box keeps the bet exactly (%s)" % str(got[0]))
	got[0] = -1.0
	CasinoGame.bet_entry(1000.0, 1.0, 2.0, func(v: float): got[0] = v)
	await create_timer(0.4).timeout
	_find_btn(kit, "All in").pressed.emit()
	_find_btn(kit, "Bet").pressed.emit()
	await create_timer(0.2).timeout
	_ok(absf(got[0] - 7777777.0) < 0.01, "B1: All in bets every chip, never over them (%s)" % str(got[0]))
	while kit.close_top():
		await create_timer(0.2).timeout
	# B2: the smallest rung is never above the full-pay bet; Max is a full-pay rung.
	g.casino["chips"] = 5.0e14   # huge against income
	var pp = load("res://scripts/plinko_page.gd").new()
	main.push(pp)
	await create_timer(0.8).timeout
	var bb = pp._bet
	bb.refresh()
	var fp: float = maxf(1.0, CasinoGame.full_pay_bet(bb.pay_x))
	_ok(float(bb._ladder[0]) <= fp + 0.01, "B2: the ladder's floor (%s) is not above the full-pay bet (%s)" % [str(bb._ladder[0]), str(fp)])
	bb.mx.pressed.emit()
	_ok(bb.value <= fp + 0.01, "B2: Max is a full-pay rung (%s)" % str(bb.value))
	main.pop()
	await create_timer(0.5).timeout
	# B3/B9: the stale "table limit" toast is gone; a capped win says so.
	_ok(not FileAccess.get_file_as_string("res://scripts/plinko_page.gd").contains("Over the table limit"), "B9: no stale table-limit toast")
	# B4: Buy chips with cash in the minus: nothing to spend, never a negative amount.
	g.cash = -250.0
	TradeSheet.open("chips", "", "chips_in")
	await create_timer(0.5).timeout
	var ts = _find_class(kit, load("res://scripts/trade_sheet.gd"))
	_ok(ts != null and ts._max_value() == 0.0 and ts._amount >= 0.0, "B4: Buy chips in the minus has nothing to spend (max %s)" % str(ts._max_value() if ts != null else "none"))
	_ok(ts != null and ts._sub.text.contains("minus"), "B4: and says cash is in the minus (%s)" % (ts._sub.text if ts != null else ""))
	while kit.close_top():
		await create_timer(0.2).timeout
	g.cash = 1.0e9
	# B5: Reduce motion keeps a wait between autoplay rounds.
	_ok(CasinoGame.auto_gap(Motion.d(0.3)) >= CasinoGame.AUTO_MIN_GAP - 0.001, "B5: autoplay waits at least %s s under Reduce motion" % str(CasinoGame.AUTO_MIN_GAP))
	# B6: autospin out of chips stops and toasts; it never opens the Trade sheet.
	g.casino["chips"] = 0.0
	var sp = load("res://scripts/slots_page.gd").new("classic")
	main.push(sp)
	await create_timer(0.8).timeout
	sp.auto_on = true
	sp.auto_left = 5
	sp.spin()
	await create_timer(0.4).timeout
	_ok(not sp.auto_on and not kit.has_open(), "B6: autospin out of chips stops and opens no sheet")
	sp.spin()   # a manual tap does offer chips
	await create_timer(0.4).timeout
	_ok(kit.has_open(), "B6: a manual spin out of chips opens the Trade sheet")
	while kit.close_top():
		await create_timer(0.2).timeout
	main.pop()
	await create_timer(0.5).timeout
	# B7: leaving mid-hand with nothing held keeps the dealt hand.
	g.casino["chips"] = 5.0e5
	var vp = load("res://scripts/video_poker_page.gd").new()
	main.push(vp)
	await create_timer(0.8).timeout
	vp._on_go()
	var dealt: Array = vp._pm.hand.duplicate(true)
	vp._settle_on_leave()
	_ok(vp._pm.hand == dealt, "B7: leaving with nothing held settles the hand as dealt")
	main.pop()
	await create_timer(0.5).timeout
	await _cards_round7(main)
	await _cards_paused(main)
	# B9: wording.
	_ok(CasinoGame.auto_sheet_text(1000.0).contains("%d×" % int(Data.AUTO_STOP_HUGE_X)) and CasinoGame.auto_sheet_text(1000.0).contains("%d×" % int(Data.AUTO_STOP_BIG_X)), "B9: the auto sheet names both stop wins")
	_ok(RakebackSheet.info_text().contains("chips"), "B9: the rakeback sheet says it pays in chips")


func _cards_round7(main: Node) -> void:
	## Video poker and blackjack say what was really paid and what to do.
	var g: Node = root.get_node("Game")
	var kit: Node = root.get_node("Kit")
	var card := func(r: String, s := "hearts") -> Dictionary: return {"rank": r, "suit": s}
	var heard := func() -> String:
		var t = kit._toast
		return (String(t.get_meta("text", "")) if t != null and is_instance_valid(t) else "") + " " + str(kit._toast_q)
	var hush := func() -> void:
		kit._toast_q.clear()
		if kit._toast != null and is_instance_valid(kit._toast):
			kit._toast.free()
		kit._toast = null
	# Poker: a bet past the round cap on a pair of jacks is not "bet back".
	var cap: float = g.casino_max_win()
	g.casino["chips"] = cap * 10.0
	var vp = load("res://scripts/video_poker_page.gd").new()
	main.push(vp)
	await create_timer(0.8).timeout
	vp._bet.value = cap * 3.0
	vp._hold_until = 0
	vp._on_go()
	vp._pm.hand = [card.call("J"), card.call("J", "clubs"), card.call("2"), card.call("5", "clubs"), card.call("9", "spades")]
	vp._holds = [true, true, true, true, true]
	await create_timer(0.8).timeout
	vp._hold_until = 0
	vp._on_go()
	await create_timer(1.2).timeout
	_ok(String(vp._result.text).ends_with(", bet back") and absf(g.chips() - cap * 10.0) < 0.01, "poker: a tie past the round cap still gives the whole bet back (%s)" % vp._result.text)
	# Leaving mid-hand says what was paid.
	vp._bet.value = 100.0
	vp._hold_until = 0
	vp._on_go()
	hush.call()
	vp._settle_on_leave()
	_ok(String(heard.call()).contains("You left mid-hand"), "poker: leaving mid-hand says what was paid")
	main.pop()
	await create_timer(0.6).timeout
	# Blackjack: 21 after splitting aces is not called Blackjack (it pays 1 to 1),
	# and the hint never asks for a stake you haven't got.
	var bp = load("res://scripts/blackjack_page.gd").new()
	main.push(bp)
	await create_timer(0.8).timeout
	var tries := 0
	while bp._bj.phase != "player" and tries < 20:
		while bp._revealing:
			await process_frame
		tries += 1
		g.casino["chips"] = 1000.0
		bp._bet = 100.0
		bp._hold_until = 0
		bp._on_deal()
	bp._bj.hands[0]["cards"] = [card.call("8"), card.call("8", "clubs")]
	bp._bj.dealer = [card.call("10"), card.call("7", "clubs")]
	g.casino["chips"] = 0.0
	hush.call()
	bp._on_hint()
	_ok(String(heard.call()).contains("Best play: Hit"), "blackjack: short of chips, the hint doesn't say Split (%s)" % heard.call())
	bp._bj.hands[0]["cards"] = [card.call("A"), card.call("K")]
	bp._bj.hands[0]["from_split"] = true
	bp._sync()
	_ok(String(bp._table.hand_labels[0]["text"]) == "21", "blackjack: 21 after a split reads 21 (%s)" % bp._table.hand_labels[0]["text"])
	main.pop()
	await create_timer(0.8).timeout
	hush.call()


func _cards_paused(main: Node) -> void:
	## A phone can kill a paused app: the save then holds a hand as if left,
	## the hand in memory plays on, and it is paid once.
	var g: Node = root.get_node("Game")
	var kit: Node = root.get_node("Kit")
	var card := func(r: String, s := "hearts") -> Dictionary: return {"rank": r, "suit": s}
	var file := func() -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(g.SAVE_PATH))
	var chips_on_disk := func() -> float: return float(file.call()["casino"]["chips"])
	var won_on_disk := func() -> float: return float(file.call()["counters"].get("casino_won", 0.0))
	var bj_hand := func() -> Node:
		var bp = load("res://scripts/blackjack_page.gd").new()
		main.push(bp)
		await create_timer(0.8).timeout
		var tries := 0
		while bp._bj.phase != "player" and tries < 20:
			while bp._revealing:
				await process_frame
			tries += 1
			g.casino["chips"] = 1000.0
			bp._bet = 100.0
			bp._hold_until = 0
			bp._on_deal()
		bp._bj.hands[0]["cards"] = [card.call("K"), card.call("9")]
		bp._bj.dealer = [card.call("10"), card.call("2", "clubs")]   # the dealer has cards to draw
		return bp
	# Paused then killed: the file is what standing pays.
	var bp = await bj_hand.call()
	bp._bj.shoe = [card.call("K"), card.call("K", "clubs"), card.call("K", "spades")]   # the dealer busts: a hand that pays, every run
	var live: float = g.chips()
	var won: float = float(g.counters.get("casino_won", 0.0))
	var asked: int = kit.toasts_asked
	g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)   # a later save while paused keeps the result
	var text := FileAccess.get_file_as_string(g.SAVE_PATH)
	var disk: float = chips_on_disk.call()
	var disk_won: float = won_on_disk.call()
	_ok(bp._bj.phase == "player" and g.chips() == live and float(g.counters.get("casino_won", 0.0)) == won and kit.toasts_asked == asked, "paused blackjack: the hand in memory is untouched, nothing is said")
	var mark := float(g._guard.get(str(int(g.started_at)) + "!", 0.0))
	_ok(mark >= float(file.call()["saved_at"]), "paused blackjack: a copy of that file can't be restored later")
	g.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_ok(absf(chips_on_disk.call() - live) < 0.01, "resumed blackjack: the file is the live game again")
	main.pop()   # leaving for real: the same result as the paused file
	await create_timer(0.8).timeout
	var paid: float = g.chips() - live
	_ok(absf(disk - live - paid) < 0.01 and absf(disk_won - won - paid) < 0.01, "paused blackjack: the file held what leaving pays (%.0f, %.0f)" % [disk - live, paid])
	var f := FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)   # the app was killed: that file is what loads
	f.store_string(text)
	f.close()
	g.load_game()
	_ok(absf(g.chips() - live - paid) < 0.01, "paused blackjack: after a kill the stand is paid (%.0f)" % g.chips())
	await create_timer(0.8).timeout
	# Paused, resumed and played on: paid once.
	g.reduce_motion = true
	bp = await bj_hand.call()
	bp._bj.dealer = [card.call("10"), card.call("8", "clubs")]   # 19 beats 18
	live = g.chips()
	g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	g.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	bp._hold_until = 0
	bp._on_stand()
	_ok(bp._settled and absf(g.chips() - live - bp._paid) < 0.01 and absf(chips_on_disk.call() - g.chips()) < 0.01, "resumed blackjack: finishing pays once (%.0f)" % bp._paid)
	main.pop()
	await create_timer(0.8).timeout
	# Video poker: the draw with what is held.
	g.casino["chips"] = 1000.0
	var vp = load("res://scripts/video_poker_page.gd").new()
	main.push(vp)
	await create_timer(0.8).timeout
	vp._bet.value = 100.0
	vp._hold_until = 0
	vp._on_go()
	vp._pm.hand = [card.call("K"), card.call("K", "clubs"), card.call("2"), card.call("5", "clubs"), card.call("9", "spades")]
	vp._holds = [true, true, false, false, false]
	vp._pm.deck = [card.call("3", "spades"), card.call("7"), card.call("8"), card.call("K", "spades")]   # draws K, 8, 7: three kings
	live = g.chips()
	g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_ok(absf(chips_on_disk.call() - live - 300.0) < 0.01 and vp._phase == "hold" and g.chips() == live and vp._pm.deck.size() == 4, "paused video poker: the file holds the draw, the hand waits (%.0f)" % (chips_on_disk.call() - live))
	g.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	vp._hold_until = 0
	vp._on_go()
	_ok(absf(g.chips() - live - 300.0) < 0.01 and absf(chips_on_disk.call() - g.chips()) < 0.01, "resumed video poker: drawing pays once")
	await create_timer(0.8).timeout
	main.pop()
	await create_timer(0.8).timeout
	g.reduce_motion = false


func _texts(n: Node) -> String:
	## Every label's words under a node.
	var t: String = (n as Label).text + "\n" if n is Label else ""
	for c in n.get_children():
		t += _texts(c)
	return t


func _sheet_fits(kit: Node, what: String) -> void:
	## Every label, button and line in the top sheet stays inside its card.
	var top: Control = kit._stack.back()["root"] if not kit._stack.is_empty() else null
	if top == null:
		_ok(false, what + ": a sheet opens")
		return
	var panel: Control = null
	for c in top.get_children():
		if c is Control and c.has_meta("wide_sheet"):
			panel = c
	if panel == null:
		_ok(false, what + ": the card is found")
		return
	var card := panel.get_global_rect()
	var worst := 0.0
	var where := ""
	for n in panel.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.size.x < 2.0 or not (c is Label or c is BaseButton):
			continue
		var over := maxf(card.position.x - c.get_global_rect().position.x, c.get_global_rect().end.x - card.end.x)
		if over > worst:
			worst = over
			where = c.get_class() + (" '%s'" % (c as Label).text.left(24) if c is Label else "")
	_ok(worst <= 1.0, "%s: nothing runs past the card at Extra text on 320 units (%.0f px %s)" % [what, worst, where])


func _round7() -> void:
	## Round 7: a waiting climb isn't a loss yet, a double tap on the tower
	## climbs one row, leaving Crash says so, a full Plinko board keeps the
	## chips of balls in the air back, Casino night labels say what is paid.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	g.reset_game(true)
	g.ui["guide_done"] = true
	root.size = Vector2i(390, 844)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.reduce_motion = true
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.buy_chips(5.0e5)
	g.recalc()
	var signed := func(x: float) -> String: return load("res://scripts/plain.gd").signed(x)
	# A climb still waiting is not a loss in any result figure.
	var tp = load("res://scripts/tower_page.gd").new()
	main.push(tp)
	await create_timer(0.8).timeout
	g.casino_game = "tower"
	var net0 := float(g.counters.get("casino_won", 0.0)) - float(g.counters.get("casino_bet", 0.0))
	var day0: Array = g.casino_days(1)[0].duplicate()
	tp._on_go()
	var stake := float(g.ui["tower_round"]["stake"])
	var tst: Dictionary = g.casino_game_stats("tower")
	var tnet: float = float(tst.get("won", 0.0)) - float(tst.get("bet", 0.0)) + g.casino_waiting_stake("tower")
	_ok(stake > 0.0 and absf(tnet) < 0.01, "tower: a climb in play counts as no loss in the game's own numbers (%s)" % tnet)
	var day1: Array = g.casino_days(1)[0]
	_ok(absf((float(day1[2]) - float(day1[1])) - (float(day0[2]) - float(day0[1]))) < 0.01, "tower: a climb in play shows no loss on today's bar")
	var sp = load("res://scripts/casino_stats_page.gd").new()
	main.add_child(sp)
	await create_timer(0.4).timeout
	sp.refresh()
	_ok(sp._net.text.replace(" ", "") == String(signed.call(net0)).replace(" ", ""), "casino stats: a climb in play is not in the result (%s, wants %s)" % [sp._net.text, signed.call(net0)])
	sp.queue_free()
	# A double tap on a box climbs one row, also when the rows move under the finger.
	tp._board.size_flags_vertical = Control.SIZE_FILL
	tp._board.custom_minimum_size.y = 264.0   # a short phone: the row to pick is taller than the rest
	await create_timer(0.4).timeout
	var r: Dictionary = g.ui["tower_round"]
	r["layout"] = [[0], [0], [0], [0], [0], [0], [0], [0]]   # (test only) box 2 is safe on every row
	var at: Vector2 = tp._board.get_global_rect().position + tp._board._cell(0, 1).get_center()
	at.y = tp._board.get_global_rect().position.y + tp._board._row_span(0).x + 10.0
	await _tap_at(at)
	await _tap_at(at + Vector2(2, 1))
	_ok(tp._live() and int(r["step"]) == 1, "tower: a double tap on a box climbs one row (%d)" % int(r.get("step", -1)))
	await create_timer(0.6).timeout
	await _tap_at(at)
	_ok(int(r["step"]) == 2, "tower: a later tap climbs again (%d)" % int(r["step"]))
	tp._cash_out()
	main.pop()
	await create_timer(0.6).timeout
	# Leaving Crash mid-climb cashes out and says so.
	var cp = load("res://scripts/crash_page.gd").new()
	main.push(cp)
	await create_timer(0.8).timeout
	cp._target_i = 0
	cp._on_go()
	cp._round["crash"] = 1000.0
	var c0: float = g.chips()
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.free()
	main.pop()
	await create_timer(0.6).timeout
	var said_out := false
	if kit._toast != null and is_instance_valid(kit._toast):
		said_out = String(kit._toast.get_meta("text", "")).begins_with("You left")
	for q in kit._toast_q:
		said_out = said_out or String(q[0]).begins_with("You left")
	_ok(g.chips() > c0 and said_out, "crash: leaving mid-climb cashes out and says so")
	# r12: already cashed out, then left while it climbs: no word of a second payment.
	cp = load("res://scripts/crash_page.gd").new()
	main.push(cp)
	await create_timer(0.8).timeout
	cp._target_i = 0
	cp._on_go()
	cp._round["crash"] = 1000.0
	await create_timer(0.3).timeout
	cp._cash_out()
	var c1: float = g.chips()
	var was_on: bool = cp._running and bool(cp._round.get("paid", false))
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.free()
	main.pop()
	await create_timer(0.6).timeout
	var again := ""
	if kit._toast != null and is_instance_valid(kit._toast):
		again = String(kit._toast.get_meta("text", ""))
	_ok(was_on and g.chips() == c1 and not again.begins_with("You left"), "crash: leaving after you cashed out says nothing more (%s)" % again)
	# A drop past a full board lands at once, without showing the chips of balls still falling.
	var pp = load("res://scripts/plinko_page.gd").new()
	main.push(pp)
	await create_timer(0.8).timeout
	g.reduce_motion = false
	for i in pp.MAX_BALLS:
		pp._board.balls.append({"path": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "slot": 0, "paid": 1.0, "bet": 1.0, "t": 0.0, "gold": false, "at": 0.0, "dir": 0.0})
	pp._hidden_win = 300.0
	pp._on_drop()
	_ok(absf(pp._hidden_win - 300.0) < 0.001, "plinko: a full board's extra drop keeps the falling balls' pay hidden (%.2f)" % pp._hidden_win)
	pp._board.balls.clear()
	g.reduce_motion = true
	main.pop()
	await create_timer(0.6).timeout
	# Casino night: no jackpot trim on the pay, so none on the label.
	g.casino["night"] = 2
	var said: float = g.casino_net(1000.0)
	var got: float = g.casino_pay(1000.0)
	_ok(absf(said - got) < 0.01, "casino night: the label says what is paid (%.2f, %.2f)" % [said, got])
	g.casino["night"] = 0
	main.queue_free()
	await create_timer(0.3).timeout


func _round3() -> void:
	## Round 3: Extra text on a 320 view (sheets, tables), blackjack on leaving,
	## Casino night's status row, bets that open inside the win cap, typed bets.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.ui["text_size"] = 1.3   # Settings > Text size, Extra
	root.size = Vector2i(320, 568)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.reduce_motion = true
	g.unlock_all()
	g.cash = 4.56e12
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(1.0e9)
	g.casino["rk_ready"] = 123456.78
	g.casino["rk"] = 9876543.21
	kit.relayout()
	await create_timer(0.4).timeout
	# 1: the sheets wrap inside the card.
	var sp = load("res://scripts/slots_page.gd").new("classic")
	main.set("_last_push_ms", -100000)
	main.push(sp)
	await create_timer(0.8).timeout
	sp.show_jackpot()
	await create_timer(0.7).timeout
	_sheet_fits(kit, "R3 Jackpot sheet")
	while kit.close_top():
		await create_timer(0.2).timeout
	sp._show_paytable()
	await create_timer(0.7).timeout
	_sheet_fits(kit, "R3 Paytable")
	var pay_words := _texts(kit._stack.back()["root"])
	_ok(pay_words.contains("3 FREE stars (scatters)") and pay_words.contains("except the FREE star"), "the pay sheet says what a scatter is")
	while kit.close_top():
		await create_timer(0.2).timeout
	sp._on_bonus()
	await create_timer(0.7).timeout
	_sheet_fits(kit, "R3 Bonus buy")
	while kit.close_top():
		await create_timer(0.2).timeout
	RakebackSheet.open()
	await create_timer(0.7).timeout
	_sheet_fits(kit, "R3 Rakeback")
	while kit.close_top():
		await create_timer(0.2).timeout
	main.pop()
	await create_timer(0.5).timeout
	# 2: the tables are no wider than the screen; poker cards are touch sized.
	for gid in ["roulette", "sicbo", "poker", "blackjack"]:
		var gm: Array = CasinoPage._game(gid)
		var pg = load(String(gm[3])).new(String(gm[4])) if String(gm[4]) != "" else load(String(gm[3])).new()
		main.set("_last_push_ms", -100000)
		main.push(pg)
		await create_timer(0.9).timeout
		var view: Vector2 = root.get_visible_rect().size
		var worst := 0.0
		for n in pg.find_children("*", "BaseButton", true, false):
			var c := n as Control
			if c.is_visible_in_tree() and c.size.x > 1.0:
				var r := c.get_global_rect()
				var inside := true
				var q = c.get_parent()
				while q != null and q != pg:
					if q is ScrollContainer:
						inside = false
					q = q.get_parent()
				if inside:
					worst = maxf(worst, r.end.x - view.x)
		_ok(worst <= 1.0 and pg.size.x <= view.x + 1.0, "R3 %s: the table fits the %d unit view at Extra text (%.0f px over, page %d)" % [gid, int(view.x), worst, int(pg.size.x)])
		if gid == "poker":
			var cw: float = pg._cards[0].size.x
			_ok(cw >= 48.0, "R3 poker: the card buttons are at least 48 wide (%d)" % int(cw))
		main.pop()
		await create_timer(0.5).timeout
	# 3: a hand left mid-way stands and says so.
	g.casino["chips"] = 10000.0
	var bj = load("res://scripts/blackjack_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(bj)
	await create_timer(0.8).timeout
	bj._on_deal()
	await create_timer(1.2).timeout
	var live_hand: bool = bj._bj.phase == "player"
	var asked0: int = kit.toasts_asked
	main.pop()
	await create_timer(0.8).timeout
	_ok(not live_hand or (not g.casino_round_live() and kit.toasts_asked > asked0), "R3 blackjack: leaving mid-hand settles it and says what the stand paid")
	# 4: a Casino night has no Buy, no jackpot line, and ending it closes the table.
	g.casino["night"] = 2
	g.casino["night_given"] = 1000.0
	g.casino["chips"] = 1000.0
	g.recalc()
	var pl = load("res://scripts/plinko_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(pl)
	await create_timer(0.8).timeout
	_ok(g.night_active() and not pl.status.buy_b.visible and not pl.status.jp_l.visible, "R3 night: the game's status row has no Buy and no jackpot line")
	var jn: Label = CasinoGame.jackpot_note()
	_ok(jn.text == "No jackpot on the house's chips.", "R3 night: the pay sheets offer no jackpot on the house's chips")
	jn.free()
	# A beginner's words, in the rules themselves.
	var vp = load("res://scripts/video_poker_page.gd").new()
	var vi: Control = vp.info_content()
	_ok(_texts(vi).contains("Jacks or better: a pair of Jacks, Queens, Kings or Aces."), "video poker's rules say what Jacks or better is")
	vi.free()
	vp.free()
	var bjp = load("res://scripts/blackjack_page.gd").new()
	var bi: Control = bjp.info_content()
	var bt := _texts(bi)
	_ok(bt.contains("Hit: take a card.") and bt.contains("Stand: stop there.") and bt.contains("Double: twice the bet") and bt.contains("Split: a pair"), "blackjack's rules say what Hit, Stand, Double and Split do")
	bi.free()
	bjp.free()
	g.casino["chips"] = 0.0
	pl.offer_chips()
	await create_timer(0.8).timeout
	_ok(not g.night_active() and not kit.has_open() and not is_instance_valid(pl), "R3 night: the chips running out ends the night and closes the table (no dead Buy sheet)")
	# The last chips can win free spins: the night waits for them to be played.
	g.casino["night"] = 2
	g.casino["chips"] = 0.0
	g.ui["slots_free"] = {"theme": "classic", "left": 5, "line": 1.0, "run": g.rebirths()}
	_ok(g.night_check() == "" and g.night_active() and g.ui.has("slots_free"), "night: free spins waiting on the last chips are kept, the night goes on")
	g.ui.erase("slots_free")
	_ok(g.night_check() != "" and not g.night_active(), "night: with none waiting, no chips ends it")
	g.casino["night"] = 0
	# r6: turning a tablet moves open pages to the side pane; that is not
	# leaving: a Casino night goes on and a blackjack hand stays live.
	var sz0: Vector2i = root.size
	root.size = Vector2i(768, 1024)
	await create_timer(0.6).timeout
	g.casino["night"] = 2
	g.casino["night_given"] = 1000.0
	g.casino["chips"] = 1000.0
	g.recalc()
	var cpg = load("res://scripts/casino_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(cpg)
	await create_timer(0.8).timeout
	var night_was: bool = g.night_active()
	root.size = Vector2i(1024, 768)
	await create_timer(0.8).timeout
	_ok(night_was and g.night_active() and is_instance_valid(cpg) and g.chips() == 1000.0, "r6: turning a tablet in the Casino night lobby doesn't end the night (chips %s)" % g.money_short(g.chips()))
	root.size = Vector2i(768, 1024)
	await create_timer(0.8).timeout
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.8).timeout
	g.casino["night"] = 0
	g.casino["chips"] = 5.0e9
	var bj2 = load("res://scripts/blackjack_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(bj2)
	await create_timer(0.8).timeout
	bj2._on_deal()
	await create_timer(1.2).timeout
	var live2: bool = bj2._bj.phase == "player"
	root.size = Vector2i(1024, 768)
	await create_timer(0.8).timeout
	_ok(not live2 or (bj2._bj.phase == "player" and not bj2._settled), "r6: turning a tablet mid-hand keeps the blackjack hand live (phase %s)" % bj2._bj.phase)
	root.size = sz0
	await create_timer(0.6).timeout
	main.pop()
	await create_timer(0.8).timeout
	# 5: bets open inside the win cap, saved or default.
	g.casino["chips"] = 5.0e14
	var fp2: float = CasinoGame.full_pay_bet(2.0)
	CasinoGame.save_bet("plinko", 4.0e14)
	_ok(CasinoGame.start_bet("plinko", 5.0e14, 0.0, 1.0, 2.0) <= maxf(1.0, fp2) + 0.01, "R3 bets: a saved bet past the cap opens at the full-pay bet")
	_ok(CasinoGame.start_bet("nothing", 5.0e14, 0.0, 1.0, 2.0) <= maxf(1.0, fp2) + 0.01, "R3 bets: the default bet is inside the cap")
	var pk = load("res://scripts/video_poker_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(pk)
	await create_timer(0.8).timeout
	_ok(CasinoGame.cap_note(pk._bet.value, pk._bet.pay_x) == "", "R3 poker opens on a bet that is not already capped (%s)" % g.money_short(pk._bet.value))
	main.pop()
	await create_timer(0.5).timeout
	# 6: typed bets are whole pennies and a bare exponent is refused.
	g.casino["chips"] = 7.777
	_ok(CasinoGame.parse_bet("1e", 5.0) == -1.0 and CasinoGame.parse_bet("2.5e+", 5.0) == -1.0 and CasinoGame.parse_bet("1e2", 5.0) == 100.0, "R3 typed bets: '1e' is not 1; 1e2 still reads")
	_ok(CasinoGame.parse_bet("1.239", 5.0) == 1.24 and is_equal_approx(CasinoGame.parse_bet("half", 5.0), 3.88) and is_equal_approx(CasinoGame.parse_bet("all", 5.0), 7.77), "R3 typed bets: Half, All in and typed amounts are whole pennies")
	# Races: the bet bar follows the picked car, so a long shot says when the
	# round cap cuts it, and its odds are never rounded up.
	var cap: float = g.casino_max_win()
	g.casino["chips"] = cap * 4.0
	var rc = load("res://scripts/race_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(rc)
	await create_timer(0.8).timeout
	var far := 0
	for i in 6:
		if float(rc._rm.odds[i]) > float(rc._rm.odds[far]):
			far = i
	rc._bet.value = cap / 3.0   # a win of three bets is the cap; the long shot pays 13 times
	rc._rows[far].pressed.emit()
	_ok(rc._bet._sub.visible and rc._bet._warn and rc._go.text.begins_with("Back car %d " % (far + 1)), "races: picking a long shot says its win is capped, at once ('%s', '%s')" % [rc._bet._sub.text, rc._go.text])
	_ok(rc.full_pay_x() == g.casino_net(float(rc._rm.odds[far])), "races: Max and the typed 'max' go by the picked car's odds")
	_ok(rc.odds_text(2.8712) == "2.87×" and rc.odds_text(13.1629) == "13.16×" and rc.odds_text(2.999) == "2.99×", "races: odds are never rounded up (%s)" % rc.odds_text(2.999))
	main.pop()
	await create_timer(0.5).timeout
	# A Casino night's wins aren't trimmed, so the labels aren't either.
	g.casino["night"] = 2
	g.casino["night_given"] = 1000.0
	g.casino["chips"] = 1000.0
	var said: float = g.casino_net(100.0)
	_ok(said == g.casino_pay(100.0), "night: a win label says what is paid (%s)" % str(said))
	_ok(not CasinoGame.bonus_fine_print().contains("jackpot"), "night: the bonus card names no jackpot")
	g.casino["night"] = 0
	g.casino["chips"] = 0.0
	_ok(CasinoGame.bonus_fine_print().contains("jackpot"), "the bonus card names the jackpot's share outside a night")

func _locked_lobby() -> void:
	## Round 3: a shut casino says why in one wording (with the points you have),
	## and a tap on its dimmed games gives that reason instead of nothing.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	g.reset_game(true)
	root.size = Vector2i(390, 844)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.rebirth["count"] = 1
	g.rebirth["earned"] = 2
	g.recalc()
	while kit.close_top():
		await create_timer(0.3).timeout
	var pg := CasinoPage.new()
	main.push(pg)
	await create_timer(0.8).timeout
	pg.refresh()
	var need: int = g.path_cost("u_casino")
	var words: String = pg._lock_l.text
	_ok(pg._locked.visible and words.contains("Opens in the Rebirth tree") and words.contains("You have %d of %d points" % [g.rbp_free(), need]), "locked casino: the lobby says what you have of what it costs (%s)" % words)
	_ok(not pg._unlock.text.contains("points"), "locked casino: the button no longer reads like a price (%s)" % pg._unlock.text)
	_ok(CasinoPage.lock_words(true).begins_with("Opens in the Rebirth tree") and CasinoPage.lock_words() == g.casino_lock_words(), "locked casino: Items and the lobby share one wording (%s)" % CasinoPage.lock_words())
	var box: Control = pg._locked.get_child(pg._locked.get_child_count() - 1)
	kit._toast_q.clear()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.global_position = Vector2(100, 400)
	box.gui_input.emit(press)
	var rel := press.duplicate()
	rel.pressed = false
	box.gui_input.emit(rel)
	await create_timer(0.3).timeout
	var t = kit._toast
	var said: String = (String(t.get_meta("text", "")) if t != null and is_instance_valid(t) else "") + " " + str(kit._toast_q)
	_ok(said.contains("Rebirth tree") and said.contains("2 of"), "locked casino: a tap on a dimmed game says why (%s)" % said)
	main.pop()
	await create_timer(0.5).timeout


func _short_phone() -> void:
	## The short 320 x 568 phone, at Normal and at Extra text: every game opens
	## with its main button (Spin, Bet, Start, Deal, Drop, Roll) whole and above
	## the tab bar, no scrolling needed to reach it.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	for text_size in [1.0, 1.3]:
		g.reset_game(true)
		g.ui["guide_done"] = true
		g.ui["text_size"] = text_size   # Settings > Text size
		root.size = Vector2i(320, 568)
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await create_timer(1.0).timeout
		g.reduce_motion = true
		g.unlock_all()
		g.cash = 1.0e9
		g.grant_node("u_casino")
		g.grant_node("u_tables")
		g.buy_chips(5.0e5)
		g.recalc()
		kit.relayout()
		main.show_page(3)
		await create_timer(0.5).timeout
		for pa in [["res://scripts/slots_page.gd", "classic"], ["res://scripts/slots_page.gd", "neon"], ["res://scripts/slots_page.gd", "vault"],
				["res://scripts/forge_page.gd", ""], ["res://scripts/roulette_page.gd", ""],
				["res://scripts/blackjack_page.gd", ""], ["res://scripts/video_poker_page.gd", ""], ["res://scripts/crash_page.gd", ""],
				["res://scripts/plinko_page.gd", ""], ["res://scripts/race_page.gd", ""], ["res://scripts/tower_page.gd", ""],
				["res://scripts/sicbo_page.gd", ""]]:
			var lp = load(pa[0]).new(pa[1]) if pa[1] != "" else load(pa[0]).new()
			main.set("_last_push_ms", -100000)
			main.push(lp)
			await create_timer(0.8).timeout
			var name: String = pa[0].get_file().get_basename() + (" " + pa[1] if pa[1] != "" else "")
			var last: Control = lp.dock.get_child(lp.dock.get_child_count() - 1)
			var r: Rect2 = last.get_global_rect()
			var nav_top: float = main._nav.get_global_rect().position.y
			var room: float = lp.size.y - lp.scroll.offset_top
			var need: float = (lp.scroll.get_child(0) as Control).get_combined_minimum_size().y
			print("INFO  short %s x%.1f: main button y %.0f..%.0f, tab bar %.0f, page needs %.0f of %.0f" % [name, text_size, r.position.y, r.end.y, nav_top, need, room])
			_ok(last.is_visible_in_tree() and r.end.y <= nav_top + 0.5 and r.position.y >= 0.0, "%s at 320x568, text x%.1f: the main button is whole above the tab bar" % [name, text_size])
			_ok(lp.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "%s at 320x568, text x%.1f: nothing needs a scroll to reach the button" % [name, text_size])
			main.pop()
			await create_timer(0.5).timeout
		main.queue_free()
		await create_timer(0.3).timeout


func _forge_still() -> void:
	## 1.13: Sun Forge's grid never moves when a win or free spins line comes
	## up, and Spin stays whole: upright, on its side, and on a casino night
	## (no links row there to swap with). With --web-text the last size is a
	## browser on a phone held sideways.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	for it in [[Vector2i(360, 640), 1.0, false], [Vector2i(360, 640), 1.0, true], [Vector2i(320, 568), 1.3, false], [Vector2i(844, 330), 1.3, false], [Vector2i(844, 330), 1.3, true]]:
		g.reset_game(true)
		g.ui["guide_done"] = true
		g.ui["text_size"] = it[1]
		g.reduce_motion = true
		root.size = it[0]
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await create_timer(1.0).timeout
		g.unlock_all()
		g.cash = 1.0e9
		g.grant_node("u_casino")
		g.buy_chips(5.0e5)
		g.recalc()
		if it[2]:
			g.casino["night"] = 2
			g.casino["night_given"] = 1000.0
		kit.relayout()
		main.show_page(3)
		await create_timer(0.5).timeout
		var fp = load("res://scripts/forge_page.gd").new()
		main.set("_last_push_ms", -100000)
		main.push(fp)
		await create_timer(0.8).timeout
		var where := "%dx%d x%.1f%s" % [it[0].x, it[0].y, it[1], " night" if it[2] else ""]
		var rest: Rect2 = fp._grid.get_global_rect()
		fp._say_head("TUMBLE WIN £1.2K")
		await create_timer(0.4).timeout
		var won: Rect2 = fp._grid.get_global_rect()
		_ok(rest.position.distance_to(won.position) < 1.0 and (rest.size - won.size).length() < 1.0, "Sun Forge %s: a win never moves the grid (%s, then %s)" % [where, rest, won])
		var sr: Rect2 = fp._spin_b.get_global_rect()
		_ok(sr.end.y <= float(main._nav.get_global_rect().position.y) + 0.5 or bool(kit.rail) and sr.end.y <= fp.get_global_rect().end.y + 0.5, "Sun Forge %s: Spin is whole on screen (to %d)" % [where, int(sr.end.y)])
		g.casino["night"] = 0
		main.queue_free()
		await create_timer(0.3).timeout


func _round7_leaving() -> void:
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	while kit.close_top():
		await create_timer(0.3).timeout
	for c in root.get_children():
		if c.name == "Main" or c.has_method("show_page"):
			c.queue_free()
	await create_timer(0.3).timeout
	g.reset_game(true)
	g.reduce_motion = false
	root.size = Vector2i(390, 844)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.recalc()
	g.buy_chips(1.0e6)
	main.show_page(3)
	await create_timer(0.5).timeout
	# Typing a bet stops autospin: a spin must never run under the sheet.
	var sp = load("res://scripts/slots_page.gd").new("classic")
	main.push(sp)
	await create_timer(0.8).timeout
	sp._start_auto(25)
	var i := 0
	while sp._busy and i < 1200:
		await process_frame
		i += 1
	var gap: bool = sp.auto_on and not sp._busy
	sp._bet._open_entry()
	await create_timer(1.5).timeout
	_ok(gap and kit.has_open() and not sp.auto_on and not sp._busy, "r7: typing a bet between autospins stops autospin (no spin under the sheet)")
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.8).timeout
	# A Casino night left by a tab mid-climb: the climb cashes out into the night's payout.
	g.reset_game(true)
	g.casino["night"] = 2
	g.casino["night_given"] = 1000.0
	g.casino["chips"] = 1000.0
	g.cash = 0.0
	g.recalc()
	var lob = load("res://scripts/casino_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(lob)
	await create_timer(0.8).timeout
	var cr = load("res://scripts/crash_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(cr)
	await create_timer(0.8).timeout
	cr._target_i = 0   # no auto cash out
	cr._bet.value = 500.0
	for sd in 200:   # a round that climbs long enough
		cr._cm.rng.seed = sd
		var state: int = cr._cm.rng.state
		if cr._cm.roll() > 3.0:
			cr._cm.rng.state = state
			break
	cr._on_go()
	await create_timer(1.5).timeout
	var climbing: bool = cr._running
	main.show_page(1)
	await create_timer(1.0).timeout
	_ok(climbing and not g.night_active() and g.chips() == 0.0 and g.cash > 1000.0, "r7 night: leaving mid-climb pays the cash out back with the night (cash %s, chips stranded %s)" % [g.money(g.cash), g.money(g.chips())])
	main.queue_free()
	await create_timer(0.3).timeout


class FixedCrash extends CrashMath:
	var next := 1.0
	func roll() -> float:
		return next


func _round8() -> void:
	## Round 8: Crash's Auto stop never tells you early whether it will win,
	## a climb the app closed on still pays its target, and a bet a hair over
	## all your chips never leaves them below zero.
	var g = root.get_node("Game")
	g.reset_game(true)
	g.ui["guide_done"] = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.buy_chips(5.0e6)
	g.recalc()
	var cp = load("res://scripts/crash_page.gd").new()
	main.push(cp)
	await create_timer(0.8).timeout
	cp.set_process(false)   # the test turns the clock
	var fc := FixedCrash.new()
	cp._cm = fc
	g.sim_time = g.now()   # no save for each of the rounds
	for ti in [3, 6]:   # 2x and 10x
		cp._target_i = ti
		var back := 0.0
		var n := 400
		for i in n:
			fc.next = clampf(floor(CrashMath.EDGE / (1.0 - (i + 0.5) / n) * 100.0) / 100.0, 1.0, CrashMath.MAX_X)
			cp._bet.value = 100.0
			cp._on_go()
			cp._process(0.37)
			if cp._running and not bool(cp._round["paid"]):   # "Cash out" shows: the cheat takes it
				cp._on_go()
			back += float(cp._round.get("got", 0.0)) / 100.0
			if cp._running:
				cp._skip()
			if i % 100 == 0:
				await process_frame
		_ok(back / n < 1.0, "crash: Auto stop at %s, cashing out when the button lets you, pays back under 100%% (%.1f%%)" % [cp._fmt(cp.TARGETS[ti]), back / n * 100.0])
	# The same words whether the climb will reach the target or not.
	cp._target_i = 6
	var said := []
	for x in [3.0, 50.0]:
		fc.next = x
		cp._bet.value = 100.0
		cp._on_go()
		var c1: float = g.chips()
		cp._process(1.0)
		said.append([cp._go.text, g.chips() - c1])
		cp._process(CrashMath.time_to(10.0) - 0.9)
		if x > 10.0:
			_ok(cp._running and bool(cp._round["paid"]) and absf(float(cp._round["got"]) - g.casino_net(1000.0, 100.0)) < 0.01 and cp._go.text == "Skip", "crash: the target pays as the climb passes it (%.2f)" % float(cp._round.get("got", 0.0)))
			cp._skip()
		else:
			_ok(not cp._running and not bool(cp._round["paid"]), "crash: a climb that ends below the target pays nothing")
	_ok(said[0] == said[1] and String(said[0][0]).begins_with("Cash out"), "crash: nothing says early whether the target will be reached %s" % str(said))
	fc.next = 10.2   # one slow frame past the target and the crash
	cp._on_go()
	cp._process(60.0)
	_ok(not cp._running and bool(cp._round["paid"]), "crash: a slow frame past both still pays the target")
	g.sim_time = -1.0
	main.pop()
	await create_timer(0.6).timeout
	# Closed mid-climb: the target pays once if it was reached.
	for r in [[12.0, 10.0, false], [9.0, 10.0, false], [12.0, 0.0, false], [12.0, 10.0, true]]:
		g.ui["crash_round"] = {"crash": r[0], "stake": 100.0, "target": r[1], "paid": r[2]}
		var c2: float = g.chips()
		var got: float = g.settle_crash_round()
		var due: float = g.casino_net(1000.0, 100.0) if r[0] >= r[1] and r[1] > 0.0 and not r[2] else 0.0
		_ok(absf(got - due) < 0.01 and absf(g.chips() - c2 - got) < 0.01 and g.settle_crash_round() == 0.0, "crash: closed on a climb to %s with Auto stop %s%s pays %.0f, once" % [r[0], r[1], ", already paid," if r[2] else "", got])
	var big: float = g.casino_max_win() * 3.0
	g.ui["crash_round"] = {"crash": 12.0, "stake": big, "target": 2.0, "paid": false}
	var back2: float = g.settle_crash_round()
	_ok(absf(back2 - big - minf(big * (2.0 * (1.0 - Data.JP_TRIM) - 1.0), g.casino_max_win())) < big * 1e-6, "crash: closed on a win over the limit, the stake comes back on top of it (%.2f of the bet)" % (back2 / big))
	# A bet a hair over all your chips is all of them.
	g.casino["chips"] = 100.0095
	_ok(g.casino_stake(100.01) and g.chips() == 0.0, "casino: a bet a hair over your chips takes them all, never below zero (%s)" % str(g.chips()))
	main.queue_free()
	await create_timer(0.3).timeout


func _lobby_paused() -> void:
	## A hand opened from the real lobby, which stays under the table: a phone
	## that closes the paused app keeps what leaving the table pays, one that
	## comes back plays on, and the lobby alone still saves.
	var g = root.get_node("Game")
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.sim_time = -1.0
	root.size = Vector2i(390, 844)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.recalc()
	var lobby = load("res://scripts/casino_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(lobby)
	await create_timer(0.8).timeout
	var card := func(r: String, s := "hearts") -> Dictionary: return {"rank": r, "suit": s}
	var file := func() -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(g.SAVE_PATH))
	# What a hand changes: chips, all-time figures, this game's own.
	var figures := func(casino: Dictionary, counters: Dictionary, id: String) -> Array:
		var cg: Dictionary = (counters.get("cg", {}) as Dictionary).get(id, {})
		var out: Array = [casino["chips"], counters.get("casino_won", 0.0), counters.get("casino_best", 0.0), cg.get("won", 0.0), cg.get("wins", 0.0), cg.get("best", 0.0)]
		return out.map(func(v): return snappedf(float(v), 0.01))
	# The lobby on its own.
	g.casino["chips"] = 1234.0
	DirAccess.remove_absolute(g.SAVE_PATH)
	g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_ok(FileAccess.file_exists(g.SAVE_PATH) and absf(float(file.call()["casino"]["chips"]) - 1234.0) < 0.01, "paused in the lobby: the save is written, chips as they are")
	g.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_ok(absf(g.chips() - 1234.0) < 0.01, "and coming back changes nothing")
	# [game, what the hand comes to, times the bet]
	for hand in [["blackjack", "a win", 2.0], ["blackjack", "a push", 1.0], ["blackjack", "a loss", 0.0], ["poker", "a win", 3.0], ["poker", "a push", 1.0], ["poker", "a loss", 0.0]]:
		var id: String = hand[0]
		var tag := "%s, %s" % [id, hand[1]]
		var gm: Array = []
		for x in load("res://scripts/casino_page.gd").GAMES:
			if String(x[0]) == id:
				gm = x
		main.set("_last_push_ms", -100000)
		lobby._open_game(id, String(gm[3]), String(gm[4]))
		await create_timer(0.8).timeout
		var pg = main._stack.back()
		if id == "blackjack":
			var tries := 0
			while pg._bj.phase != "player" and tries < 20:   # (a natural ends at once)
				while pg._revealing:
					await process_frame
				tries += 1
				g.casino["chips"] = 1000.0
				pg._bet = 100.0
				pg._hold_until = 0
				pg._on_deal()
			pg._bj.hands[0]["cards"] = [card.call("K"), card.call("9")]
			pg._bj.dealer = [card.call("10"), card.call({"a win": "8", "a push": "9", "a loss": "K"}[hand[1]], "clubs")]
		else:
			g.casino["chips"] = 1000.0
			pg._bet.value = 100.0
			pg._hold_until = 0
			pg._on_go()
			var pair := {"a win": "K", "a push": "K", "a loss": "2"}
			pg._pm.hand = [card.call(pair[hand[1]]), card.call(pair[hand[1]], "clubs"), card.call("3"), card.call("5", "clubs"), card.call("9", "spades")]
			pg._holds = [true, true, false, false, false]
			pg._pm.deck = [card.call("4", "spades"), card.call("7"), card.call("8"), card.call("K" if hand[1] == "a win" else "J", "spades")]
		_ok(lobby.is_inside_tree() and pg.is_in_group("casino_screen") and lobby.is_in_group("casino_screen"), "%s: the lobby is under the table" % tag)
		var live: Array = figures.call(g.casino, g.counters, id)
		g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		var text := FileAccess.get_file_as_string(g.SAVE_PATH)
		var d: Dictionary = file.call()
		var shut: Array = figures.call(d["casino"], d["counters"], id)
		_ok(figures.call(g.casino, g.counters, id) == live and pg.left_payout() == 100.0 * float(hand[2]), "%s: paused, the hand in play is untouched" % tag)
		g.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		d = file.call()
		_ok(figures.call(g.casino, g.counters, id) == live and figures.call(d["casino"], d["counters"], id) == live, "%s: coming back pays nothing, and the save is the live game again" % tag)
		main.pop()
		await create_timer(0.8).timeout
		var left: Array = figures.call(g.casino, g.counters, id)
		_ok(absf(left[0] - live[0] - 100.0 * float(hand[2])) < 0.01, "%s: leaving the table pays it once (%.0f)" % [tag, left[0] - live[0]])
		_ok(shut == left, "%s: the paused save held just that, the stats too (%s, %s)" % [tag, shut, left])
		var f := FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)   # the phone closed the app: that file is what loads
		f.store_string(text)
		f.close()
		g.load_game()
		_ok(figures.call(g.casino, g.counters, id) == left, "%s: opened again after the phone closed it, the same (%.0f chips)" % [tag, g.chips()])
		await create_timer(0.3).timeout
	main.queue_free()
	await create_timer(0.3).timeout


func _round8_books() -> void:
	## Round 8, the casino's own figures: the open Rakeback card follows its
	## bets, the dealer's total stays in sight, and stats count what happened.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.ui["text_size"] = 1.0
	root.size = Vector2i(390, 844)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(5.0e6)
	g.recalc()
	# The Rakeback card, open while bets go on and as Monday comes.
	g.casino_game = "crash"
	g.casino_stake(1.0e5)
	RakebackSheet.open()
	await create_timer(0.8).timeout
	g.casino_stake(2.0e5)
	await create_timer(0.2).timeout
	var words := _sheet_words(kit)
	_ok(words.contains(g.money(g.rake_waiting())) and _sheet_btn(kit, "Claim all now") != null and _sheet_btn(kit, "Claim all now").text == RakebackSheet.now_text(), "rakeback: the open card follows new bets (%s)" % RakebackSheet.now_text())
	g.casino["rk_ready"] = 1000.0   # what Monday does
	await create_timer(1.0).timeout
	var ready_b := _sheet_btn(kit, "Claim £")
	_ok(ready_b != null and ready_b.text == RakebackSheet.claim_text(), "rakeback: a week that ends with the card open gets its Claim button")
	while kit.close_top():
		await create_timer(0.4).timeout
	# Stats: a push is no win, a day keeps one row, a climb comes off its own day.
	g.counters["casino_best"] = 0.0
	g.counters["cg"] = {}
	g.casino_game = "blackjack"
	g.casino_stake(1.0e5, 1.0, false)
	g.casino_pay(1.0e5, false, 1.0e5)
	var st: Dictionary = g.casino_game_stats("blackjack")
	_ok(float(g.counters["casino_best"]) == 0.0 and float(st.get("best", 0.0)) == 0.0 and float(st.get("wins", 0.0)) == 0.0 and absf(float(st["won"]) - 1.0e5) < 0.01, "stats: a push gives the bet back and is no win")
	g.casino_stake(1.0e5, 1.0, false)
	g.casino_pay(2.0e5, false, 1.0e5)
	_ok(float(g.counters["casino_best"]) == 2.0e5 and float(st.get("wins", 0.0)) == 1.0, "stats: a real win still is")
	var t0: float = g.now()
	g.counters["cas_day"] = []
	g.sim_time = t0
	g._cas_day(1000.0, 0.0)
	g.sim_time = t0 - 86400.0
	g._cas_day(10.0, 0.0)
	g.sim_time = t0
	g._cas_day(5.0, 0.0)
	var days: Array = g.casino_days(2)
	_ok(absf(float(days[1][1]) - 1005.0) < 0.01 and absf(float(days[0][1]) - 10.0) < 0.01 and (g.counters["cas_day"] as Array).size() == 2, "stats: a date that went back and on again keeps the day's play (%s)" % str(days))
	g.counters["cas_day"] = []
	g.counters["cg"] = {}
	g.casino_game = "tower"
	g.sim_time = t0 - 86400.0
	g.casino_stake(1000.0)
	g.ui["tower_round"] = {"stake": 1000.0, "over": false}
	g.sim_time = t0
	g.casino_game = "crash"
	g.casino_stake(5000.0)
	days = g.casino_days(2)
	_ok(absf(float(days[0][1])) < 0.01 and absf(float(days[1][1]) - 5000.0) < 0.01, "stats: an open climb comes off the day it was bet (%s)" % str(days))
	g.ui.erase("tower_round")
	# A jackpot paid after a restart counts for the game that won it.
	g.counters["cg"] = {}
	g.casino_game = "plinko"
	g.sim_time = t0 + 10.0
	g.casino_stake(100.0)
	g.casino["jp_due"] = 1.0e5
	g.casino_game = ""   # a fresh start: no game open
	g.settle_jackpot()
	st = g.casino_game_stats("plinko")
	_ok(float(st.get("jackpots", 0.0)) == 1.0 and absf(float(st.get("won", 0.0)) - 1.0e5) < 0.01 and g.casino_game == "", "stats: a jackpot paid after a restart counts for its game")
	g.sim_time = -1.0
	# Casino night: leaving names the free spins it takes.
	g.ui["slots_free"] = {"left": 5}
	_ok(g.night_leave_words().contains("free spins (5)"), "night: Leave says the free spins go too (%s)" % g.night_leave_words())
	g.ui.erase("slots_free")
	_ok(not g.night_leave_words().contains("free spins"), "night: and nothing about them with none")
	main.queue_free()
	await create_timer(0.3).timeout
	# Blackjack: the dealer's total is never under your cards.
	for sz in [[390, 844, 1.0], [640, 360, 1.0], [667, 375, 1.0], [320, 568, 1.3], [360, 640, 1.3]]:
		g.ui["text_size"] = sz[2]
		root.size = Vector2i(sz[0], sz[1])
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await create_timer(1.0).timeout
		var pg = load("res://scripts/blackjack_page.gd").new()
		main.set("_last_push_ms", -100000)
		main.push(pg)
		await create_timer(0.8).timeout
		pg._bet = 100.0
		pg._on_deal()
		await create_timer(1.5).timeout
		var t = pg._table
		var foot: float = 34.0 + pg.CARD.y + 31.0
		var hid := false
		for c in t._cards:
			if c.position.y > t.size.y * 0.3 and c.position.y < foot:
				hid = true
		_ok(t.dealer_label != "" and (t.total_in_plaque() or not hid), "blackjack at %dx%d, text x%.1f: the dealer's total is in sight (%s)" % [sz[0], sz[1], sz[2], "by DEALER" if t.total_in_plaque() else "under the cards"])
		if sz[0] == 360:
			t.hand_labels = [{"pos": Vector2(t.size.x * 0.28, 200.0)}, {"pos": Vector2(t.size.x * 0.72, 200.0)}]
			var a: String = t.fit_tag("Bust · You lose · x2", 14)
			_ok(a.contains("x2") and UI.SEMI.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 20.0 <= t.size.x * 0.44, "blackjack: a split's results fit beside each other (%s)" % a)
			t.hand_labels = []
		main.queue_free()
		await create_timer(0.3).timeout
	g.ui["text_size"] = 1.0
	root.size = Vector2i(390, 844)


func _sheet_btn(kit: Node, begins: String) -> Button:
	for b in kit.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(begins) and (b as Button).is_visible_in_tree() and not b.is_queued_for_deletion():
			return b
	return null


func _plinko_clear() -> void:
	## 1.13: 320 x 568 at Extra text: nothing of the last results lies over a
	## pin, before a round and after one; a normal phone still shows "Last".
	var g = root.get_node("Game")
	for sz in [[320, 568, 1.3], [390, 844, 1.0]]:
		g.ui["text_size"] = sz[2]
		g.ui["casino_last"] = {}
		root.size = Vector2i(sz[0], sz[1])
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await create_timer(1.0).timeout
		var pg = load("res://scripts/plinko_page.gd").new()
		main.set("_last_push_ms", -100000)
		main.push(pg)
		await create_timer(0.8).timeout
		for played in [false, true]:
			if played:
				for n in 3:
					pg.results.add(12000.0)
				await create_timer(0.3).timeout
			var geo: Dictionary = pg._board._geo()
			var over := 0
			var shown := 0
			for c in pg.results.get_children():
				if not (c as Control).is_visible_in_tree():
					continue
				shown += 1
				var r: Rect2 = (c as Control).get_global_rect()
				for row in PlinkoMath.ROWS:
					for k in row + 3:
						over += int(r.has_point(pg._board.global_position + pg._board._peg(row, k, geo)))
			var tag := "%dx%d, text x%.1f, %s" % [sz[0], sz[1], sz[2], "after three rounds" if played else "no rounds"]
			_ok(over == 0, "plinko at %s: the last results lie over no pin (%d)" % [tag, over])
			_ok(shown > 0 and (sz[0] < 390 or pg.results.get_child(0).visible), "plinko at %s: they are still there (%d)" % [tag, shown])
		main.queue_free()
		await create_timer(0.3).timeout


func _round8_screens() -> void:
	## Round 8: on a small phone sideways and in half a split screen every
	## table has a playable height, blackjack's two rows of cards never touch,
	## a turn mid-hand moves the cards, and − goes to the next step down.
	var g = root.get_node("Game")
	for sz in [[640, 360, 1.0], [667, 375, 1.0], [360, 400, 1.0], [320, 568, 1.3], [360, 640, 1.3]]:
		g.reset_game(true)
		g.ui["guide_done"] = true
		g.ui["text_size"] = sz[2]
		root.size = Vector2i(sz[0], sz[1])
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await create_timer(1.0).timeout
		g.cash = 1.0e9
		g.grant_node("u_casino")
		g.grant_node("u_tables")
		g.buy_chips(5.0e5)
		g.recalc()
		var tag := "%dx%d, text x%.1f" % sz
		for t in [["roulette", "_board", 100.0], ["sicbo", "_board", 100.0], ["race", "_track", 55.0], ["blackjack", "_table", 200.0]]:
			var pg = load("res://scripts/%s_page.gd" % t[0]).new()
			main.set("_last_push_ms", -100000)
			main.push(pg)
			await create_timer(0.8).timeout
			if t[0] == "race" and pg.very_short():
				# 1.13: idle, no sliver of track or blank gap above the odds.
				var gap: float = pg._result.get_global_rect().position.y - pg.area.get_global_rect().position.y
				_ok(not pg._track.visible and gap < 12.0 and pg._tote.get_global_rect().end.y > pg.area.get_global_rect().end.y - 2.0 or pg._track.size.y >= pg.TRACK_MIN,
					"race at %s: the odds fill the room until a race runs (track %s, gap %.0f)" % [tag, pg._track.visible, gap])
			if t[0] == "race" and pg.very_short():   # there the track takes the odds' place while the race runs
				g.reduce_motion = false   # an earlier suite may leave Less motion on, and then a race ends at once
				pg._on_go()
				await create_timer(0.3).timeout
				_ok(pg._racing and not pg._tote.visible, "race at %s: the odds step aside for the track" % tag)
			var h: float = pg.get(t[1]).size.y
			_ok(h >= t[2], "%s at %s: the table is there to play on (%.0f high)" % [t[0], tag, h])
			if t[0] == "blackjack":
				pg._bet = 100.0
				pg._on_deal()
				await create_timer(1.5).timeout
				_ok(_bj_apart(pg), "blackjack at %s: your cards and the dealer's don't touch, and fit the table" % tag)
				if sz[1] < 420 and not pg._bj.is_over():
					root.size = Vector2i(sz[1], sz[0]) if sz[0] > sz[1] else Vector2i(844, 390)
					await create_timer(1.5).timeout
					_ok(_bj_apart(pg), "blackjack turned mid-hand from %s: the cards move to the new table" % tag)
					root.size = Vector2i(sz[0], sz[1])
					await create_timer(0.5).timeout
			main.pop()
			await create_timer(0.5).timeout
		main.queue_free()
		await create_timer(0.3).timeout
	await _plinko_clear()
	g.ui["text_size"] = 1.0
	root.size = Vector2i(390, 844)
	g.grant_node("u_casino")
	g.cash = 1.0e9
	g.buy_chips(1.0e6)
	var bp = load("res://scripts/blackjack_page.gd").new()
	var soft := [{"rank": "A", "suit": 0}, {"rank": "8", "suit": 1}]
	bp._bj.phase = "player"
	_ok(bp._total_text(soft) == "9/19", "blackjack: a soft hand in play shows both totals (%s)" % bp._total_text(soft))
	bp._bj.phase = "done"
	_ok(bp._total_text(soft) == "19", "blackjack: a finished soft hand shows its one total (%s)" % bp._total_text(soft))
	bp.free()
	var bar = load("res://scripts/casino_game.gd").BetBar.new()
	bar.key = "r8"
	root.add_child(bar)
	await process_frame
	bar.refresh()
	var mid: int = bar._ladder.size() / 2
	var lo: float = bar._ladder[mid]
	bar.value = (lo + bar._ladder[mid + 1]) * 0.5
	bar._step(-1)
	_ok(absf(bar.value - lo) < 0.01, "bets: − from between two steps goes to the one just below (%s, wanted %s)" % [bar.value, lo])
	bar._step(-1)
	_ok(absf(bar.value - bar._ladder[mid - 1]) < 0.01, "bets: − from a step goes one down")
	bar.queue_free()


func _bj_apart(pg) -> bool:
	var t = pg._table
	var mid: float = t.size.y * 0.5
	var dealer := 0.0
	var mine := INF
	var foot := 0.0
	for c in t._cards:
		var y: float = c.position.y
		if y + pg.CARD.y * 0.5 < mid:
			dealer = maxf(dealer, y + pg.CARD.y)
		else:
			mine = minf(mine, y)
			foot = maxf(foot, y + pg.CARD.y)
	print("INFO  dealer to %.0f, yours %.0f to %.0f, table %.0f" % [dealer, mine, foot, t.size.y])
	return dealer > 0.0 and mine >= dealer and foot <= t.size.y - 24.0


func _sheet_words(n: Node) -> String:
	var out := ""
	for l in n.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	return out


func panel_buttons(kit, text: String) -> Array:
	## The top pop-up's buttons saying this, those that show.
	return (kit._stack.back()["panel"] as Node).find_children("*", "Button", true, false).filter(func(b): return b.text == text and b.is_visible_in_tree())


func _wedges(texts: PackedStringArray, dims: Array) -> String:
	## The slices whose money does not fit, worked out from the drawing's own
	## place and size for each label, at each wheel size.
	var V = WheelSheet.WheelView
	var total := 0.0
	for w in Data.WHEEL:
		total += float(w[2])
	var bad := ""
	for dim in dims:
		var rad: float = V.rad_for(dim)
		var fs: int = V.label_fs(texts, rad)
		for i in texts.size():
			var half: float = V.label_len(i, texts[i], fs, rad) * 0.5
			var at: float = V.label_at(i, texts[i], fs, rad)
			var wide := 2.0 * (at - half) * tan(PI * float(Data.WHEEL[i][2]) / total)
			var tw: float = UI.SEMI.get_string_size(texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if tw + 1.0 > half * 2.0 and String(Data.WHEEL[i][0]) == "chips":
				bad += "%d at %d has no room for its chip; " % [i, dim]
			if at + half > rad - WheelSheet.Pointer.reach(rad) - 3.0:
				bad += "%d at %d under the pointer; " % [i, dim]
			if at - half < rad * 0.2:
				bad += "%d at %d on the hub; " % [i, dim]
			if wide < fs * 0.72 + 1.99:
				bad += "%d at %d too tall for its slice (%.1f, %d); " % [i, dim, wide, fs]
	return bad


func _slice_under(angle: float) -> int:
	## Worked out from Data alone: slices as wide as their chances, clockwise
	## from the pointer on an unturned wheel.
	var total := 0.0
	for w in Data.WHEEL:
		total += float(w[2])
	var f := fposmod(-angle / TAU, 1.0) * total
	for i in Data.WHEEL.size():
		f -= float(Data.WHEEL[i][2])
		if f < 0.0:
			return i
	return Data.WHEEL.size() - 1


func _wheel2() -> void:
	## The wheel shows its real chances; slot swings are explained; a bought
	## bonus behind its price gets no big-win show; Back stops autospin at
	## once; a cut win says so; a jackpot stays in the pot's figure and waits
	## for its own Plinko ball; the roulette wheel fits its room.
	var g = root.get_node("Game")
	var kit = root.get_node("Kit")
	while kit.close_top():
		await create_timer(0.3).timeout
	for c in root.get_children():
		if c.name == "Main" or c.has_method("show_page"):
			c.queue_free()
	await create_timer(0.3).timeout
	g.reset_game(true)
	g.ui["guide_done"] = true
	root.size = Vector2i(390, 844)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.reduce_motion = true
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.recalc()
	g.buy_chips(5.0e6)
	main.show_page(3)
	await create_timer(0.5).timeout

	# The wheel: the slice under the pointer, by real chance, is the one paid.
	seed(11)
	WheelSheet.open()
	await create_timer(0.6).timeout
	var ws = _find_sheet(root)
	var seen := {}
	var wrong := 0
	var spins := 0
	while spins < 300 and seen.size() < Data.WHEEL.size():
		g.casino["wheel_day"] = -1
		ws._won = {}
		ws._spin()
		while ws._won.is_empty():
			await process_frame
		var idx := int(ws._won["index"])
		seen[idx] = true
		if _slice_under(ws._view.angle) != idx:
			wrong += 1
		spins += 1
	_ok(seen.size() == Data.WHEEL.size(), "wheel: every slice came up (%d of %d in %d spins)" % [seen.size(), Data.WHEEL.size(), spins])
	_ok(wrong == 0, "wheel: the pointer lands in the slice paid, drawn at its real chance (%d of %d wrong)" % [wrong, spins])
	# The key says what the colours mean, in the slices' own colours.
	var V = WheelSheet.WheelView
	var key: Array = []
	for k in ws._cap.get_children():
		if k is Label:
			key.append((k as Label).text)
		elif k is WheelSheet.Swatch:
			key.append((k as WheelSheet.Swatch).chips)
	var cols := ""
	var top := 0.0
	for w in Data.WHEEL:
		top = maxf(top, float(w[1]) if String(w[0]) == "cash" else 0.0)
	for i in Data.WHEEL.size():
		var w: Array = Data.WHEEL[i]
		var want: Color = UI.FELT if String(w[0]) == "chips" else (UI.BRASS_HI if float(w[1]) == top else UI.IVORY)
		if V.slice_col(i)[0] != want:
			cols += "slice %d; " % i
	_ok(key == [true, "Chips", false, "Cash"] and cols == "", "wheel: the key names both kinds and each slice has its kind's colour (%s %s)" % [str(key), cols])
	kit.close_top()
	await create_timer(0.4).timeout
	# Every slice's money fits its wedge: clear of the pointer's tip, clear of
	# the hub, and no taller than the slice is wide at its narrow end.
	for hour in [1000.0, 51.5e6, 333.0e15, 999.0e15, 1.23e40]:
		var texts := PackedStringArray()
		for w in Data.WHEEL:
			texts.append(g.money_short(hour * float(w[1]) / 60.0))
		_ok(_wedges(texts, [252.0, 260.0, 320.0, 360.0]) == "", "wheel: %s to %s fit their slices (%s)" % [texts[0], texts[7], _wedges(texts, [252.0, 260.0, 320.0, 360.0])])
	var widest := PackedStringArray()
	for w in Data.WHEEL:
		widest.append("£999Qa")
	_ok(_wedges(widest, [252.0, 260.0, 320.0, 360.0]) == "", "wheel: £999Qa fits every slice (%s)" % _wedges(widest, [252.0, 260.0, 320.0, 360.0]))
	_ok(V.label_fs(widest, V.rad_for(320.0)) == UI.FS_BODY and V.label_fs(widest, V.rad_for(252.0)) == UI.FS_CAPTION, "wheel: the text is as big as fits (%d at 320, %d at 252)" % [V.label_fs(widest, V.rad_for(320.0)), V.label_fs(widest, V.rad_for(252.0))])
	# Short windows: Spin is in view, whole, with nothing scrolled.
	for sz in [Vector2i(360, 400), Vector2i(640, 360)]:
		root.size = sz
		kit.relayout()
		await create_timer(0.4).timeout
		g.casino["wheel_day"] = -1
		WheelSheet.open()
		await create_timer(0.6).timeout
		ws = _find_sheet(root)
		var box: Rect2 = ws._btn.get_viewport().get_visible_rect()
		var up: Node = ws._btn.get_parent()
		while up is Control:
			if up is ScrollContainer:
				box = box.intersection((up as Control).get_global_rect())
			up = up.get_parent()
		_ok(box.grow(0.5).encloses(ws._btn.get_global_rect()) and ws._btn.text == "Spin", "wheel: Spin is in view at %s (%s in %s)" % [sz, ws._btn.get_global_rect(), box])
		ws._spin()
		while ws._won.is_empty():
			await process_frame
		_ok(ws._btn.get_global_rect().size.y > 40.0 and box.grow(0.5).encloses(ws._btn.get_global_rect()), "wheel: and stays there after a spin (%s)" % sz)
		kit.close_top()
		await create_timer(0.4).timeout
	# On its side the whole wheel shows, with Spin and Close beside it, before
	# and after a spin; upright the wheel is never under its smallest size.
	for sz in [Vector2i(844, 390), Vector2i(640, 360), Vector2i(320, 568), Vector2i(360, 640), Vector2i(390, 844)]:
		root.size = sz
		kit.relayout()
		await create_timer(0.4).timeout
		g.casino["wheel_day"] = -1
		WheelSheet.open()
		await create_timer(0.6).timeout
		ws = _find_sheet(root)
		for when in ["before", "after"]:
			var face := minf(ws._view.size.x, ws._view.size.y)
			var cut := ""
			if sz.x > sz.y:
				var panel: Rect2 = (kit._stack.back()["panel"] as Control).get_global_rect()
				if not panel.grow(0.5).encloses(ws._view.get_global_rect()) or not root.get_visible_rect().grow(0.5).encloses(panel):
					cut += "the wheel; "
				var closes: Array = panel_buttons(kit, "Close")
				if closes.size() != 1 or not panel.grow(0.5).encloses(closes[0].get_global_rect()):
					cut += "%d Close; " % closes.size()
			if when == "after":
				# The prize and its word show whole, with nothing scrolled.
				var seen_box: Rect2 = root.get_visible_rect()
				var par: Node = ws.get_parent()
				while par is Control:
					if par is ScrollContainer:
						seen_box = seen_box.intersection((par as Control).get_global_rect())
					par = par.get_parent()
				for l in [ws._prize, ws._where]:
					if not seen_box.grow(0.5).encloses((l as Control).get_global_rect()):
						cut += "'%s'; " % l.text
			_ok(face >= 251.5 and cut == "", "wheel at %s, %s a spin: big enough and in view (%d, %s)" % [sz, when, int(face), cut])
			if when == "before":
				ws._spin()
				while ws._won.is_empty():
					await process_frame
				await create_timer(0.4).timeout
		var shut: Array = panel_buttons(kit, "Close")
		await create_timer(0.5).timeout
		shut[0].pressed.emit()
		await create_timer(0.6).timeout
		_ok(_find_sheet(root) == null, "wheel at %s: Close closes it" % sz)
	root.size = Vector2i(390, 844)
	kit.relayout()
	await create_timer(0.4).timeout
	seed(CasinoGame.test_seed)

	# Each slot's rules say what its swings mean.
	var math_script = load("res://scripts/casino/slot_math.gd")
	for id in ["classic", "neon", "vault"]:
		var sp = load("res://scripts/slots_page.gd").new(id)
		main.set("_last_push_ms", -100000)
		main.push(sp)
		await create_timer(0.8).timeout
		sp._show_paytable()
		await create_timer(0.5).timeout
		var word := String(math_script.THEMES[id]["volatility"])
		_ok(_sheet_words(kit._stack.back()["root"]).contains(word + " swings: "), "%s: the rules say what %s swings means" % [id, word.to_lower()])
		kit.close_top()
		await create_timer(0.4).timeout
		main.pop()
		await create_timer(0.5).timeout

	# A bought feature still behind its price: no banner, confetti or tier.
	g.reduce_motion = false
	var bp = load("res://scripts/slots_page.gd").new("classic")
	main.set("_last_push_ms", -100000)
	main.push(bp)
	await create_timer(0.8).timeout
	var tb: float = bp.total_bet()
	var confetti := func() -> int:
		var n := 0
		for c in kit.get_children():
			if c is Confetti and not c.is_queued_for_deletion():
				n += 1
		return n
	for c in kit.get_children():
		if c is Confetti:
			c.free()
	bp._free_cost = tb * 1000.0
	bp._free_n = 1000
	bp._free_line = bp.line_bet()
	bp._free_won = tb * 100.0
	bp._free_left = 0
	bp._busy = true
	bp._machine._banner = ""
	bp._last = {"free": true, "paid": tb * 100.0, "total_bet": tb, "free_spins_awarded": 0}
	bp._on_stopped()
	_ok(bp._machine._banner == "" and confetti.call() == 0, "bought bonus behind its price: a 100x spin gets no banner or confetti (%s, %d)" % [bp._machine._banner, confetti.call()])
	_ok(bp._bonus_sum != null and bp._bonus_sum.tier == "", "slots: a bought bonus that paid under its price has no win tag (%s)" % (bp._bonus_sum.tier if bp._bonus_sum else "none"))
	await create_timer(3.0).timeout

	# A win the machine's own limit cut says so.
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.free()
	kit._toast = null
	g.casino_capped = false
	bp._busy = true
	bp._last = {"free": false, "paid": tb * 500.0, "total_bet": tb, "free_spins_awarded": 0, "capped": true}
	bp._on_stopped()
	var said: String = String(kit._toast.get_meta("text", "")) if kit._toast != null else ""
	_ok((said + str(kit._toast_q)).contains("Max win reached: 500"), "slots: a cut win says so (%s)" % said)
	await create_timer(2.5).timeout

	# The pot's figure doesn't drop before the win is shown.
	g.casino["pot_h"] = 5.0
	g.jp_force = 1
	g.casino_stake(g.casino_ref_bet())
	bp.status.set_chips(g.chips())
	_ok(g.jackpot_pending() > 0.0 and bp.status.jp_l.text != "Jackpot %s ›" % g.money_short(g.jackpot_pot()), "status row: a jackpot not yet shown stays in the pot's figure (%s)" % bp.status.jp_l.text)
	g.settle_jackpot()
	main.pop()
	await create_timer(0.6).timeout

	# Back during autospin's gap: nothing more is charged while it slides away.
	g.ui["casino_quick"] = true   # Quick spins: the gap is well inside the slide
	for path in ["res://scripts/slots_page.gd", "res://scripts/forge_page.gd"]:
		g.buy_chips(1.0e6)
		var ap = load(path).new("classic") if path.ends_with("slots_page.gd") else load(path).new()
		main.set("_last_push_ms", -100000)
		main.push(ap)
		await create_timer(0.8).timeout
		for go in 8:   # (a big win or free spins stop autospin by themselves: go again)
			ap._start_auto(10)
			while ap._busy:
				await process_frame
			if ap.auto_on:
				break
			if ap.get("_free_left") != null:
				ap._free_left = 0
		var live: bool = ap.auto_on
		var chips0: float = g.chips()
		main.pop()
		await create_timer(1.2).timeout
		_ok(live and g.chips() >= chips0 - 0.001, "%s: Back in autospin's gap charges no more (%s to %s)" % [path.get_file(), g.money(chips0), g.money(g.chips())])

	g.ui["casino_quick"] = false

	# Sun Forge: a bought feature under its price has no tag either.
	g.reduce_motion = true
	g.buy_chips(5.0e6)
	var fp = load("res://scripts/forge_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(fp)
	await create_timer(0.8).timeout
	var found := false
	for i in 60:
		var bet: float = fp.bet()
		var c0: float = g.chips()
		if not fp.buy_now(bet):
			break
		var paid := float(fp._last.get("paid", 0.0))
		var cost: float = fp.math.buy_cost(bet)
		while fp._busy:
			await process_frame
		if paid <= cost and paid >= bet * 5.0:
			found = true
			_ok(fp._bonus_sum != null and fp._bonus_sum.tier == "", "forge: a buy that paid %.0fx for a %.0fx price has no win tag (%s)" % [paid / bet, cost / bet, fp._bonus_sum.tier if fp._bonus_sum else "none"])
			break
	_ok(found, "forge: a losing buy of 5x or more came up")
	main.pop()
	await create_timer(0.6).timeout

	# Plinko: the jackpot waits for the ball that won it.
	g.reduce_motion = false
	var pp = load("res://scripts/plinko_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(pp)
	await create_timer(0.8).timeout
	pp._on_drop()
	g.jp_force = 1
	pp._on_drop()
	pp._on_drop()
	var balls: Array = pp._board.balls
	_ok(balls.size() == 3 and not balls[0]["gold"] and balls[1]["gold"] and not balls[2]["gold"], "plinko: only the ball that won the jackpot is gold")
	pp._board.set_process(false)
	var first: Dictionary = balls[0]
	balls.erase(first)
	pp._on_landed(int(first["slot"]), float(first["paid"]), float(first["bet"]))
	_ok(g.jackpot_pending() > 0.0, "plinko: an earlier ball landing doesn't show the jackpot")
	pp._board.set_process(true)
	while not pp._board.balls.is_empty():
		await process_frame
	_ok(g.jackpot_pending() <= 0.0, "plinko: its own ball pays it")
	kit.close_top()
	await create_timer(4.0).timeout
	main.pop()
	await create_timer(0.6).timeout

	# Roulette at 320 x 568, Extra text: the spinning wheel stays in its room.
	g.ui["text_size"] = 1.3
	root.size = Vector2i(320, 568)
	kit.relayout()
	await create_timer(0.5).timeout
	var rp = load("res://scripts/roulette_page.gd").new()
	main.set("_last_push_ms", -100000)
	main.push(rp)
	await create_timer(0.8).timeout
	rp._show_wheel(true)
	await create_timer(0.5).timeout
	var room: Rect2 = rp._over.get_global_rect().grow(0.5)
	var wr: Rect2 = rp._wheel.get_global_rect()
	_ok(room.encloses(wr) and wr.size.x > 60.0, "roulette: the spinning wheel fits its room (%d in %d x %d)" % [int(wr.size.x), int(room.size.x), int(room.size.y)])
	g.ui["text_size"] = 1.0
	main.queue_free()
	await create_timer(0.3).timeout


func _same() -> void:
	## No choice in a round gives away how it will go (tests/casino_same.gd).
	var g = root.get_node("Game")
	g.reset_game(true)
	g.ui["guide_done"] = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.counters["rivals"] = float(Data.RIVALS.size())   # nobody to pass: no toast from outside the round
	g.cash = 1.0e6
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(1.0e4)
	g.recalc()
	await create_timer(3.0).timeout
	await load("res://tests/casino_same.gd").run(self, main, _ok)
	main.queue_free()
	await create_timer(0.3).timeout
