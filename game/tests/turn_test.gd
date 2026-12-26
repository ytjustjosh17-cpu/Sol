extends SceneTree
## Turning the device (round 6 found bugs here): a turn moves pushed pages
## between the full screen and the side pane (main._place_stack), and nothing
## may be settled, cashed out, stopped or ended by it. Run with touch
## emulation, like scroll_test.gd, and its own user folder:
##   printf '[input_devices]\n\npointing/emulate_touch_from_mouse=true\n' > override.cfg
##   $G --headless --path . -s res://tests/turn_test.gd ; rm override.cfg
## A tablet (768x1024 <-> 1024x768, where the pages move) and a phone
## (390x844 <-> 844x390). Covered: every casino game in CasinoPage.GAMES with
## a round or autoplay under way, a Casino night, a Landfall match, every
## camera mini game mid-take, each kind of open pop-up, and the two-column
## pages (Bank, Settings, Head office). After each turn the thing is still
## going, the money is the same, the layout fits, and a real tap still works.
## -- --small: every casino game played by touch at 640x360, 360x400 and 600x400.

const TABLET := Vector2i(768, 1024)
const TABLET_SIDE := Vector2i(1024, 768)
const PHONE := Vector2i(390, 844)
const PHONE_SIDE := Vector2i(844, 390)
const NARROW := Vector2i(360, 760)
## Every turn a live round goes through, starting from TABLET.
const TURNS := [TABLET_SIDE, TABLET, PHONE_SIDE, PHONE]

var fails := 0
var main
var g
var kit
var page_moves := 0   # turns that really moved the open page to or from the pane


func _initialize() -> void:
	var sd := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			sd = int(a.get_slice("=", 1))
	CasinoGame.test_seed = sd
	seed(sd)
	print("INFO  casino seed %d" % sd)
	create_timer(420.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _settle(t := 0.05) -> void:
	await create_timer(t).timeout
	await process_frame


func _wait_until(cond: Callable, most := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > int(most * 1000.0):
			return false
		await _settle(0.05)
	return true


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
	## A wobbly finger on the control's middle, scrolled into view first.
	var n := c.get_parent()
	while n != null and not (n is ScrollContainer):
		n = n.get_parent()
	if n != null:
		(n as ScrollContainer).ensure_control_visible(c)
		await _settle(0.05)
	var p := c.get_global_rect().get_center()
	_ev_button(p, true)
	await process_frame
	for d in [Vector2(2, 1), Vector2(3, 3)]:
		_ev_move(p + d, Vector2(1, 1))
		await process_frame
	_ev_button(p + Vector2(3, 3), false)
	await _settle(0.15)


func _turn(sz: Vector2i, t := 0.35) -> void:
	var p: Control = main._stack.back() if not main._stack.is_empty() else null
	var was: Node = p.get_parent() if p != null else null
	root.size = sz
	await _settle(t)
	if p != null and is_instance_valid(p) and p.get_parent() != was:
		page_moves += 1


func _view() -> Rect2:
	return Rect2(Vector2.ZERO, root.get_visible_rect().size)


func _scroll_of(c: Node) -> ScrollContainer:
	var n := c.get_parent()
	while n != null:
		if n is ScrollContainer:
			return n
		n = n.get_parent()
	return null


func _off_screen(n: Control) -> Array:
	## Buttons showing under n that are outside the window (sideways always;
	## top and bottom too unless a list scrolls them there).
	var bad: Array = []
	var view := _view().grow(1.5)
	for b in n.find_children("*", "BaseButton", true, false):
		var bb := b as BaseButton
		if not bb.is_visible_in_tree() or bb.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := bb.get_global_rect()
		var sc := _scroll_of(bb)
		var out := false
		if sc == null:
			out = not view.encloses(r)
		elif sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
			out = r.position.x < view.position.x or r.end.x > view.end.x or not view.encloses(sc.get_global_rect())
		if out:
			bad.append("%s %s" % [String(bb.get("text")) if bb.get("text") != null else str(bb.name), r])
	return bad


func _fits(page: Control, where: String) -> void:
	var r := page.get_global_rect()
	var bad := _off_screen(page)
	_ok(page.is_visible_in_tree() and _view().grow(1.5).encloses(r) and bad.is_empty(), "%s: the page fits the screen %s %s" % [where, r, "" if bad.is_empty() else str(bad.slice(0, 4))])


func _push(p: Control, t := 0.8) -> void:
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a thumb
	main.push(p)
	await _settle(t)


func _close_all() -> void:
	while kit.close_top():
		await _settle(0.3)
	while not main._stack.is_empty():
		main.pop()
		await _settle(0.45)
	main.set("_last_push_ms", -100000)


func _run() -> void:
	Engine.max_fps = 0
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = PHONE
	g.reset_game(true)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.8)
	g.reset_game(true)
	g.sim_time = -1.0
	g.reduce_motion = false   # rounds must take their time, so a turn lands mid-round
	g.ui["guide_done"] = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.away_unseen = false
	g.counters["rivals"] = float(Data.RIVALS.size())
	while kit.close_top():
		await _settle(0.3)
	g.cash = 5.0e8
	g.open_business("shop", "Turn Test")
	g.biz["shop"]["units"] = 20
	g.recalc()

	if "--small" in OS.get_cmdline_user_args():
		g.grant_node("u_casino")
		g.grant_node("u_tables")
		g.buy_chips(2.0e6)
		await _small()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	await _night()
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(2.0e6)
	await _casino()
	await _landfall()
	await _camera()
	await _sheets()
	await _two_cols()

	_ok(page_moves >= 20, "the turns really moved open pages to and from the pane (%d moves)" % page_moves)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# ---- a Casino night ------------------------------------------------------------

func _night() -> void:
	await _turn(TABLET)
	g.casino["night"] = 1
	_ok(g.night_start(), "a Casino night starts")
	await _push(load("res://scripts/casino_page.gd").new())
	var lobby = main._stack.back()
	var chips: float = g.chips()
	for sz in TURNS:
		await _turn(sz, 1.4 if sz == TABLET_SIDE else 0.4)   # once long enough for night_tick
		_ok(g.night_active() and absf(g.chips() - chips) < 0.01, "Casino night in the lobby lasts through a turn to %s (%s, chips %.0f of %.0f)" % [sz, g.night_active(), g.chips(), chips])
		_fits(lobby, "Casino night lobby at %s" % sz)
	_ok(main._stack.size() == 1 and main._stack.back() == lobby, "the lobby is still the open page")
	await _close_all()   # leaving ends it
	_ok(not g.night_active(), "leaving the lobby still ends the night")
	g.casino["chips"] = 0.0


# ---- the casino games ----------------------------------------------------------

func _state(pg, id: String) -> String:
	## What must not change with a turn while the player is to move.
	match id:
		"blackjack":
			return "%s %s" % [pg._bj.phase, pg._settled]
		"poker":
			return "%s %s %s" % [pg._phase, pg._pm.hand, pg._holds]
		"tower":
			return "%s %s" % [pg._live(), int((g.ui.get("tower_round", {}) as Dictionary).get("step", -1))]
		"crash":
			return str(pg._running)
		"classic", "neon", "vault", "forge":
			return str(pg.auto_on)
	return ""


func _busy(pg, id: String) -> bool:
	match id:
		"crash":
			return pg._running
		"races":
			return pg._racing
		"sicbo":
			return pg._rolling
	return pg.is_busy()


func _own_stop(pg) -> bool:
	## Autoplay stopped for its own reason (free spins, a big win, a jackpot), not the turn.
	var r: Dictionary = pg._last
	var feature: bool = not (r.get("feature", {}) as Dictionary).is_empty() or int(r.get("free_spins", 0)) > 0 or int(r.get("awarded", 0)) > 0
	var big: bool = float(r.get("total", 0.0)) >= Data.AUTO_STOP_BIG_X * maxf(1.0, float(r.get("bet", 1.0e300)))
	return not pg.auto_on and (feature or big or float(pg.last_jp) > 0.0)


func _start_round(pg, id: String) -> bool:
	match id:
		"classic", "neon", "vault":
			pg._bet_i = maxi(0, pg._ladder.size() - 4)
			pg._refresh_bet()
			pg._start_auto(50)
			return pg.auto_on
		"forge":
			pg._start_auto(50)
			return pg.auto_on
		"crash":
			pg._target_i = 0
			await _tap(pg.play_button())
			if not pg._running:
				return false
			pg._round["crash"] = 1.0e6   # a climb that outlasts the turns
			return true
		"plinko":
			await _tap(pg.play_button())
			return pg.is_busy()
		"races":
			await _tap(pg.play_button())
			return pg._racing
		"tower":
			await _tap(pg.play_button())
			if not pg._live():
				return false
			await _settle(0.6)
			var r: Dictionary = g.ui["tower_round"]
			for b in 4:
				if not (r["layout"][0] as Array).has(b):
					pg._on_pick(b)
					break
			await _settle(0.3)
			return pg._live() and int(r["step"]) == 1
		"poker":
			await _tap(pg.play_button())
			await _settle(0.8)
			pg._holds = [true, false, true, false, false]
			for i in 5:
				pg._cards[i].held = pg._holds[i]
			return pg._phase == "hold"
		"blackjack":
			# A hand the player must play (a dealt blackjack ends at once).
			for i in 6:
				pg._bet = 100.0
				pg._on_deal()
				await _wait_until(func(): return not pg._revealing, 8.0)
				if pg._bj.phase == "player":
					return true
				await _settle(1.0)
			return false
		"roulette":
			pg._place("red", "red", null)
			await _tap(pg._spin_b)
			return pg.is_busy()
		"sicbo":
			pg.show_bet("big")
			await _settle(0.2)
			await _tap(pg._cells["big"])
			await _tap(pg._roll_b)
			return pg._rolling
	return false


func _after_round(pg, id: String) -> void:
	## The page still answers a finger after all the turns.
	match id:
		"crash":
			var before: float = g.chips()
			await _tap(pg.play_button())
			_ok(bool(pg._round.get("paid", false)) and g.chips() > before, "crash: Cash out still works after the turns")
		"tower":
			var before: float = g.chips()
			await _tap(pg.play_button())
			_ok(not pg._live() and g.chips() > before, "tower: Cash out still works after the turns")
		"blackjack":
			await _tap(pg._stand_b)
			_ok(pg._bj.phase != "player", "blackjack: Stand still works after the turns")
		"poker":
			await _tap(pg.play_button())
			_ok(pg._phase != "hold", "poker: Draw still works after the turns")
		"classic", "neon", "vault", "forge":
			await _tap(pg._auto_b)
			_ok(not pg.auto_on, "%s: the Auto button still stops it after the turns" % id)
		"roulette", "sicbo":
			_ok(await _wait_until(func(): return not _busy(pg, id) and not pg.taps_held()), "%s: the round ends" % id)
			await _settle(0.6)
			var key := "red" if id == "roulette" else "big"
			pg.show_bet(key)
			await _settle(0.2)
			var had: int = pg._bets.size()
			await _tap(pg._cells[key])
			_ok(pg._bets.has(key), "%s: a tap still puts a chip down after the turns (%d, was %d)" % [id, pg._bets.size(), had])
		"plinko", "races":
			_ok(await _wait_until(func(): return not _busy(pg, id) and not pg.taps_held()), "%s: the round ends" % id)
			await _settle(0.6)
			var before: float = g.chips()
			await _tap(pg.play_button())
			_ok(_busy(pg, id) or g.chips() != before, "%s: the button still plays after the turns" % id)


func _casino() -> void:
	var games: Array = load("res://scripts/casino_page.gd").GAMES
	_ok(games.size() >= 12, "%d casino games listed" % games.size())
	for gm in games:
		var id := String(gm[0])
		await _turn(TABLET, 0.2)
		var script: GDScript = load(String(gm[3]))
		await _push(script.new(String(gm[4])) if String(gm[4]) != "" else script.new())
		var pg = main._stack.back()
		if pg.get_script() != script:
			_ok(false, "%s opens" % id)
			continue
		var started: bool = await _start_round(pg, id)
		_ok(started, "%s: a round is under way" % id)
		if not started:
			await _close_all()
			continue
		var chips: float = g.chips()
		var state := _state(pg, id)
		var auto := id in ["classic", "neon", "vault", "forge"]
		var waits: bool = id in ["blackjack", "poker", "tower", "crash"]
		var first := true
		for sz in TURNS:
			await _turn(sz, 0.25)
			var live: bool = main._stack.size() == 1 and main._stack.back() == pg
			# Autoplay goes on spending; every other stake and win is already fixed.
			var money_ok: bool = auto or absf(g.chips() - chips) < 0.01
			var going := _state(pg, id) == state or (auto and _own_stop(pg))
			if not waits and not auto:
				going = not first or _busy(pg, id)   # a short animation may end by itself later
			_ok(live and going and money_ok, "%s: the turn to %s leaves the round alone (%s, chips %.0f of %.0f)" % [id, sz, _state(pg, id) if _state(pg, id) != "" else str(_busy(pg, id)), g.chips(), chips])
			first = false
			_fits(pg, "%s at %s" % [id, sz])
		if auto:
			var was: float = g.chips()
			var left: int = pg.auto_left
			_ok(await _wait_until(func(): return pg.auto_left != left or g.chips() != was or (pg.get("_free_left") != null and pg._free_left > 0) or pg.get("_free_wait") == true, 25.0), "%s: autoplay is still playing after the turns" % id)
		if auto and not pg.auto_on:
			print("NOTE  %s: autoplay stopped by itself (a feature or a big win)" % id)
		else:
			await _after_round(pg, id)
		if pg.auto_on:
			pg.stop_auto()
		if pg.has_method("finish_for_test"):
			await pg.finish_for_test()
		await _wait_until(func(): return not _busy(pg, id), 20.0)
		await _close_all()
		g.ui.erase("slots_free")


# ---- the casino on a split screen and a small phone held sideways (r8) ---------

## The table of each game and the least of it that must show at once.
const TABLES := {"roulette": ["_board", 140.0], "sicbo": ["_board", 140.0], "blackjack": ["_table", 140.0],
	"races": ["_track", 90.0], "plinko": ["_board", 130.0], "crash": ["_cab", 120.0], "tower": ["_board", 120.0],
	"poker": ["area", 100.0], "classic": ["_machine", 130.0], "neon": ["_machine", 130.0], "vault": ["_machine", 130.0], "forge": ["_grid", 130.0]}
const SMALLS := [Vector2i(640, 360), Vector2i(360, 400), Vector2i(600, 400)]


func _clear(pg) -> Rect2:
	## Where the page can be seen and tapped: under the cash pill, above the
	## tab bar (at the side on a phone held sideways).
	var r: Rect2 = pg.get_global_rect()
	var bar: Rect2 = main._nav.get_global_rect()
	if bar.size.x > bar.size.y and bar.position.y > r.position.y:
		r.size.y = minf(r.end.y, bar.position.y) - r.position.y
	return r


func _bring(pg, c: Control) -> float:
	## Scroll the page as a finger would until most of c shows; how much does.
	var sc: ScrollContainer = pg.scroll
	var best := 0.0
	var at := sc.scroll_vertical
	var top := int(sc.get_v_scroll_bar().max_value) if sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED else 0
	for y in range(0, top + 24, 24):
		sc.scroll_vertical = y
		await process_frame
		var seen := c.get_global_rect().intersection(_clear(pg)).size.y
		if seen > best + 0.5:
			best = seen
			at = sc.scroll_vertical
	sc.scroll_vertical = at
	await _settle(0.05)
	return best


func _tap_here(c: Control) -> void:
	## A tap where c is now: no help from the test in scrolling to it.
	var p := c.get_global_rect().get_center()
	_ev_button(p, true)
	await process_frame
	_ev_button(p, false)
	await _settle(0.15)


class SlowCrash extends CrashMath:
	func roll() -> float:
		return 50.0


func _small() -> void:
	kit.set_dp_scale(1.0)
	g.reduce_motion = true   # only the layout and the taps are checked here
	for sz in SMALLS:
		await _turn(sz, 0.3)
		for gm in load("res://scripts/casino_page.gd").GAMES:
			var id := String(gm[0])
			var where := "%s at %d x %d" % [id, sz.x, sz.y]
			var script: GDScript = load(String(gm[3]))
			await _push(script.new(String(gm[4])) if String(gm[4]) != "" else script.new())
			var pg = main._stack.back()
			if pg.get_script() != script:
				_ok(false, "%s opens" % where)
				continue
			if id == "crash":
				pg._cm = SlowCrash.new()   # a climb that busts at once would skip the check of Cash out
			var want: Array = TABLES[id]
			var table: Control = pg.get(want[0])
			var shows := await _bring(pg, table)
			_ok(shows >= float(want[1]), "%s: the table shows (%d of %d high, %d wanted)" % [where, int(shows), int(table.size.y), int(want[1])])
			# The bet, by touch.
			var chips: float = g.chips()
			if id in ["roulette", "sicbo"]:
				var key := "red" if id == "roulette" else "big"
				pg.show_bet(key)
				await _settle(0.3)
				var cell: Control = pg._cells[key]
				var cell_in := cell.get_global_rect().intersection(_clear(pg)).size.y
				_ok(cell_in >= 24.0, "%s: the %s bet can be reached (%d high in view)" % [where, key, int(cell_in)])
				await _tap_here(cell)
				_ok(pg._bets.has(key), "%s: a tap puts a chip down" % where)
			# The main button, by touch.
			var go: Control = pg._spin_b if id == "roulette" else (pg._roll_b if id == "sicbo" else pg.go_button())
			var seen := (await _bring(pg, go)) if go != null else 0.0
			_ok(go != null and seen >= go.size.y - 1.0, "%s: the main button comes wholly into view (%d)" % [where, int(seen)])
			if go != null:
				await _tap_here(go)
			var began: bool = await _wait_until(func(): return _busy(pg, id) or absf(g.chips() - chips) > 0.01, 3.0)
			_ok(began, "%s: the main button starts a round" % where)
			if id == "crash":
				var cash: Control = pg.go_button()
				_ok(pg._running and cash.get_global_rect().intersection(_clear(pg)).size.y >= cash.size.y - 1.0, "%s: Cash out is in view once it climbs" % where)
			if id == "races":
				await _settle(0.4)
				_ok(table.get_global_rect().intersection(_clear(pg)).size.y >= 90.0, "%s: the race is in view when it starts" % where)
			if id == "tower" and pg._live():
				await _bring(pg, table)
				await _wait_until(func(): return not pg.taps_held() and not table.revealing(), 3.0)
				var b := 0
				while (g.ui["tower_round"]["layout"][0] as Array).has(b):
					b += 1
				var box: Rect2 = table._cell(0, b)
				box.position += table.global_position
				_ok(box.size.y >= 28.0 and _clear(pg).grow(1.0).encloses(box), "%s: this floor's boxes are big enough and in view (%s)" % [where, box])
				_ev_button(box.get_center(), true)
				await process_frame
				_ev_button(box.get_center(), false)
				await _settle(0.3)
				_ok(int(g.ui["tower_round"].get("step", 0)) == 1, "%s: a tap opens a box" % where)
			await _finish(pg, id)
			await _close_all()
			g.ui.erase("slots_free")
	g.reduce_motion = false
	kit.set_dp_scale(0.0)
	await _turn(PHONE, 0.3)


func _finish(pg, id: String) -> void:
	match id:
		"crash":
			if pg._running:
				pg._on_go()
		"tower":
			if pg._live():
				await _wait_until(func(): return not pg.taps_held(), 3.0)
				pg._on_go()
		"poker":
			await _settle(1.0)
			if pg._phase == "hold":
				pg._on_go()
		"blackjack":
			await _wait_until(func(): return not pg._revealing, 8.0)
			if pg._bj.phase == "player":
				pg._stand_b.pressed.emit()
	if pg.has_method("finish_for_test"):
		await pg.finish_for_test()
	await _wait_until(func(): return not _busy(pg, id), 20.0)


# ---- Landfall ------------------------------------------------------------------

func _desktop_page():
	load("res://scripts/pc/pc_boot.gd").shown = true
	var page = load("res://scripts/pc/pc_desktop_page.gd").new()
	await _push(page)
	return page


func _app(shell, id: String):
	main.set("_last_push_ms", -100000)
	shell.open_app(id)
	await _settle(0.8)
	var t = main._stack.back()
	return t.app if t.get("app") != null else null


func _landfall() -> void:
	await _turn(TABLET)
	g._pc_grant(["landfall", "camera"])
	while kit.close_top():
		await _settle(0.3)
	var page = await _desktop_page()
	var app = await _app(page.shell, "landfall")
	_ok(app != null, "Landfall opens")
	if app == null:
		return
	await _wait_until(func(): return not app.held(), 5.0)
	await _tap(app.play_b)
	await _settle(0.3)
	_ok(app.phase == "play" and app.sim != null, "a Landfall match starts")
	app.sim.begin()
	app._after_pick()
	app.tip_i = -1
	app._show_tip()
	await _settle(0.3)
	var sim = app.sim
	var host: Control = main._stack.back()
	for sz in TURNS:
		await _turn(sz, 0.6)
		var tick: int = app.sim.tick
		await _settle(0.4)
		_ok(app.phase == "play" and app.sim == sim and not g.lf_open().is_empty() and sim.tick > tick, "Landfall: the match runs on after a turn to %s (tick %d to %d)" % [sz, tick, sim.tick])
		var r: Rect2 = app.get_global_rect()
		var area: Rect2 = host.get_global_rect() if host._full_host == null else host._full_host.get_global_rect()
		_ok(_view().grow(1.5).encloses(r) and r.size.x >= area.size.x * 0.85 and r.size.y >= area.size.y * 0.65, "Landfall fills the screen at %s (%s in %s)" % [sz, r, area])
		_ok(app.view.is_visible_in_tree() and _view().grow(1.5).encloses(app.view.get_global_rect()) and app.view.size.y >= 160.0, "Landfall: the map is on screen at %s (%s)" % [sz, app.view.get_global_rect()])
		var bad := _off_screen(app)
		_ok(bad.is_empty(), "Landfall: every button on screen at %s %s" % [sz, str(bad.slice(0, 4))])
	await _tap(app.pause_b) if app.get("pause_b") != null else await _settle()
	await _close_all()


# ---- the camera's mini games ---------------------------------------------------

func _camera() -> void:
	await _turn(TABLET)
	var page = await _desktop_page()
	var ids: Array = load("res://scripts/pc/minigames/mini_games.gd").IDS
	_ok(ids.size() >= 6, "%d mini games listed" % ids.size())
	for id in ids:
		await _turn(TABLET, 0.2)
		var cam = await _app(page.shell, "camera")
		if cam == null:
			_ok(false, "the Camera opens for %s" % id)
			continue
		cam.keep_first = id
		cam.held_first = ""
		cam._start_take()
		await _settle(0.4)
		var game = cam.game
		_ok(cam.taking and game != null and game.id == id, "%s: a take is under way" % id)
		if not cam.taking:
			main.pop()
			await _settle(0.5)
			continue
		for sz in TURNS:
			await _turn(sz, 0.3)
			var same: bool = cam.taking and is_instance_valid(game) and cam.game == game and cam.scores.is_empty()
			_ok(same, "%s: the take goes on after a turn to %s" % [id, sz])
			if not same:
				break
			var r: Rect2 = game.get_global_rect()
			_ok(game.is_visible_in_tree() and _view().grow(1.5).encloses(r) and r.size.x > 200.0 and r.size.y > 150.0, "%s: the game is on screen at %s (%s)" % [id, sz, r])
		if cam.taking:
			# It still plays: its own clock ends the round.
			for i in 4000:
				if cam.game != game or not is_instance_valid(game):
					break
				game.advance(0.05)
				if i % 40 == 0:
					await process_frame
			_ok(not is_instance_valid(game) or cam.game != game or game.state >= 2, "%s: the round still plays out after the turns" % id)
		main.pop()   # the camera only (the PC desktop stays)
		await _settle(0.5)
		main.set("_last_push_ms", -100000)
		g.clear_pending_take()
		g.recordings.clear()   # storage is small: each take starts with room
	await _close_all()


# ---- pop-ups -------------------------------------------------------------------

func _sheet_fits(what: String, sz: Vector2i) -> void:
	var st: Array = kit._stack
	if st.is_empty():
		_ok(false, "%s: still open after a turn to %s" % [what, sz])
		return
	var it: Dictionary = st.back()
	var panel: Control = it.get("panel", it.get("card"))
	var r := panel.get_global_rect()
	var bad: Array = []
	for b in (it["root"] as Control).find_children("*", "BaseButton", true, false):
		var bb := b as BaseButton
		if not bb.is_visible_in_tree() or bb.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var sc := _scroll_of(bb)
		if sc != null:
			sc.ensure_control_visible(bb)
			await process_frame
		if not _view().grow(1.5).encloses(bb.get_global_rect()):
			bad.append("%s %s" % [str(bb.get("text")), bb.get_global_rect()])
	_ok(_view().grow(1.5).encloses(r) and bad.is_empty(), "%s: inside the screen with its buttons at %s (%s) %s" % [what, sz, r, str(bad.slice(0, 3))])


func _sheet(what: String, open: Callable) -> void:
	await _turn(TABLET, 0.2)
	open.call()
	await _settle(0.8)
	if not kit.has_open():
		_ok(false, "%s opens" % what)
		return
	var top: Control = kit._stack.back()["root"]
	var chips: float = g.chips()
	var cash: float = g.cash
	for sz in TURNS:
		await _turn(sz, 0.45)
		_ok(kit.has_open() and kit._stack.back()["root"] == top and g.chips() == chips, "%s: still open after a turn to %s" % [what, sz])
		await _sheet_fits(what, sz)
	_ok(g.cash >= cash - 0.01, "%s: the turns spent nothing" % what)
	# A real tap on its last button (Close, Cancel, No) still closes it.
	var btns: Array = top.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and str(b.get("text")) in ["Close", "Cancel", "No"])
	if btns.is_empty():
		_ok(false, "%s has a Close button" % what)
	else:
		await _tap(btns.back())
		await _settle(0.5)
		_ok(not is_instance_valid(top) or not kit._stack.any(func(q): return q["root"] == top), "%s: Close still works after the turns" % what)
	while kit.close_top():
		await _settle(0.35)


func _sheets() -> void:
	g.cash = 5.0e8
	var trade: GDScript = load("res://scripts/trade_sheet.gd")
	await _sheet("a sheet", func():
		kit.sheet("A long sheet", "Words that wrap over a few lines. ".repeat(12), [{"text": "Do it", "style": "primary"}, {"text": "Or this", "style": "secondary"}, {"text": "Close", "style": "plain"}]))
	await _sheet("an alert", func():
		kit.alert("Are you sure?", "Words that wrap over a few lines. ".repeat(4), [{"text": "Yes", "style": "primary"}, {"text": "No", "style": "plain"}]))
	await _sheet("a pick list", func():
		var opts: Array = []
		for i in 14:
			opts.append([i, "Choice %d" % i])
		kit.pick("Pick one", opts, 3, func(_v): pass))
	var sym := String(g.shares.keys()[0]) if not g.shares.is_empty() else ""
	if sym == "":
		sym = String(load("res://scripts/data.gd").STOCKS[0][0])
	await _sheet("a trade sheet", func(): trade.open("share", sym, "buy"))
	await _sheet("the deposit sheet", func(): trade.open("bank", "", "bank_in"))
	await _sheet("the chips sheet", func(): trade.open("chips", "", "chips_in"))
	await _sheet("the daily wheel", func(): load("res://scripts/wheel_sheet.gd").open())


# ---- two-column pages ----------------------------------------------------------

func _two_cols() -> void:
	for nm in ["bank", "settings", "head_office"]:
		await _turn(TABLET, 0.2)
		await _push(load("res://scripts/%s_page.gd" % nm).new())
		var pg = main._stack.back()
		var cols = pg._cols
		var both := {false: false, true: false}
		var n := 0
		for sz in [TABLET_SIDE, TABLET, TABLET_SIDE, PHONE, PHONE_SIDE, TABLET, NARROW]:
			await _turn(sz, 0.5)
			n += 1
			var want: bool = kit.wide if cols.min_content <= 0.0 else kit.two_cols_for(cols.min_content)
			both[want] = true
			_ok(cols._split.visible == want, "%s: %s column(s) after turn %d, to %s" % [nm, "two" if want else "one", n, sz])
			_fits(pg, "%s at %s" % [nm, sz])
		_ok(both[true] and both[false], "%s was seen in one column and in two" % nm)
		var b: Control = pg.scroll
		_ok(b.get_global_rect().end.x <= float(NARROW.x) + 1.0, "%s: nothing wider than a narrow phone" % nm)
		await _close_all()
