extends SceneTree
## Landfall's screen (1.11) on a phone and on a computer, through real taps
## (a finger's few pixels of wobble on a phone):
##   godot --headless --path game -s res://tests/landfall_ui_test.gd              (phone; check_all runs it with touch, lane c)
##   godot --headless --path game -s res://tests/landfall_ui_test.gd -- --desktop (computer)
## Every button fits (48 units on a phone, 28 on a computer) and sits inside
## the window, on Home and in a match, at 390 and 320 wide on a phone. Play
## opens one match on a double tap (Game counts one play), a tap near a
## neighbouring cell sends troops, a far one doesn't, the send buttons
## change the share, pause and a hidden window stop the clock, the first
## Easy match shows its tips once, the end calls Game.lf_finish once and
## shows the card, leaving mid-match closes the match with no pay, the map
## repaints only changed cells, and opening and closing 20 times leaves no
## orphan nodes. Only the contract's names are used (LfSim, Game.lf_*).
## With --shots=<dir> (and a display: xvfb-run) it saves Home, a tip, a
## match and the end card.
## Scripts are loaded by path: a class name here would compile before the
## autoloads exist.

const MIN_TAP := 48.0
const MIN_CLICK := 28.0

var fails := 0
var main
var g
var kit
var desk := false
var page
var shell
var shots := ""
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--shots="):
			shots = String(a).get_slice("=", 1)
	create_timer(500.0).timeout.connect(func():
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


func _mouse(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _tap_at(p: Vector2) -> void:
	## A press and release, with a few pixels of wobble on a phone.
	_mouse(p, true)
	await process_frame
	if not desk:
		for d in [Vector2(2, -1), Vector2(-2, 3)]:
			_move(p + d, d)
			await process_frame
		p += Vector2(-2, 3)
	_mouse(p, false)
	await _settle(0.08)


func _click(c: Control) -> void:
	await _tap_at(c.get_global_rect().get_center())


func _top():
	return main._stack[-1] if not main._stack.is_empty() else null


func _open():
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a thumb
	shell.open_app("landfall")
	await _settle(0.6)
	if desk:
		var w = shell.window_of("landfall")
		return w.app if w != null else null
	var t = _top()
	return t.app if t != null and t.get("app") != null else null


func _area(app) -> Rect2:
	if desk:
		return shell.window_of("landfall").get_global_rect()
	return _top().get_global_rect()


func _close(app) -> void:
	if desk:
		var w = shell.window_of("landfall")
		if w != null:
			shell.close_window(w)
	else:
		main.pop()
	await _settle(0.6)
	main.set("_last_push_ms", -100000)


func _buttons_ok(where: String, n: Node, area: Rect2) -> void:
	var small: Array = []
	var out: Array = []
	var seen := 0
	for c in n.find_children("*", "BaseButton", true, false):
		var b := c as BaseButton
		if not b.is_visible_in_tree() or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := b.get_global_rect()
		var sc := b.get_parent()
		var hidden := false
		while sc != null:
			if sc is ScrollContainer:
				hidden = not (sc as Control).get_global_rect().intersects(r)
				break
			sc = sc.get_parent()
		if hidden:
			continue
		seen += 1
		if minf(r.size.x, r.size.y) < (MIN_CLICK if desk else MIN_TAP) - 0.5:
			small.append("%s %dx%d" % [b.name, int(r.size.x), int(r.size.y)])
		if not area.grow(1.0).encloses(r):
			out.append("%s at %s" % [b.name, r])
	_ok(seen > 0 and small.is_empty(), "%s: every button is at least %d units (%d checked) %s" % [where, int(MIN_CLICK if desk else MIN_TAP), seen, ", ".join(small)])
	_ok(out.is_empty(), "%s: no button outside the window %s" % [where, ", ".join(out)])


func _fit(where: String, app) -> void:
	var sc: ScrollContainer = app.home_scroll
	if app.phase == "home" and sc != null:
		sc.scroll_vertical = 0
		await _settle(0.1)
		_buttons_ok(where, app, _area(app))
		sc.scroll_vertical = 100000
		await _settle(0.1)
		_buttons_ok(where + " (scrolled down)", app, _area(app))
		sc.scroll_vertical = 0
		await _settle(0.05)
	else:
		_buttons_ok(where, app, _area(app))
	var map: Control = app.view
	if map.is_visible_in_tree():
		_ok(_area(app).grow(1.0).encloses(map.get_global_rect()) and map.size.x >= 200.0 and map.size.y >= 160.0, "%s: the map fills its place inside the window (%s)" % [where, map.get_global_rect()])


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _played() -> int:
	return int((g.lf_stats() as Dictionary).get("played", 0))


func _shot(name: String) -> void:
	if shots == "":
		return
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png("%s/landfall_%s_%s.png" % [shots, "pc" if desk else "phone", name])
	print("saved %s" % name)


# ---- run ----------------------------------------------------------------------------------

func _run() -> void:
	Engine.max_fps = 0
	rng.seed = 11
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = bool(kit.desktop)
	root.size = Vector2i(1440, 900) if desk else Vector2i(390, 844)
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.counters["rivals"] = float(Data.RIVALS.size())
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.6)
	g.cash = 1.0e6
	g._pc_grant(["landfall"])
	while kit.close_top():
		await _settle(0.2)
	print("NOTE  %s" % ("computer" if desk else "phone"))
	load("res://scripts/pc/pc_boot.gd").shown = true
	page = load("res://scripts/pc/pc_desktop_page.gd").new()
	page.set_meta("desk_full", true)
	main.set("_last_push_ms", -100000)
	main.push(page)
	await _settle(0.6)
	shell = page.shell
	_ok(shell.icon("landfall") != null, "the desktop shows Landfall")
	var app = await _open()
	_ok(app != null and app.get_script().resource_path.ends_with("pc_landfall.gd"), "Landfall opens its own window")
	if app == null:
		print("Failures: ", fails)
		quit(1)
		return
	await _home(app)
	await _shot("home")
	await _start(app)
	await _tips(app)
	await _shot("match")
	await _repaint(app)
	await _attack(app)
	await _words(app)
	await _pause(app)
	await _finish(app)
	await _leave()
	await _stale()
	await _narrow()
	await _leaks()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _home(app) -> void:
	_ok(app.phase == "home" and app.play_b.is_visible_in_tree(), "it opens on Home with Play in view")
	for i in app.DIFFS.size():
		var d := String(app.DIFFS[i])
		_ok(app.pay_ls[i].text.contains(g.money_short(g.lf_quote(d, 1))), "%s shows its 1st-place pay from Game (%s)" % [d, app.pay_ls[i].text])
	var left: int = g.lf_full_left()
	_ok(app.full_l.get_node("Value").text.begins_with(str(left)) or (left <= 0 and app.full_l.get_node("Value").text == "Used up today"), "full-pay matches left are Game's (%s)" % app.full_l.get_node("Value").text)
	_ok(app.boost_b.visible == (g.lf_boost_have() and not g.lf_boost_active()), "Start x2 shows only with a boost to start")
	_ok(app.boost_b.text.contains("%d min" % int(round(float(Data.LF_BOOST_S) / 60.0))), "the boost's minutes are Data's (%s)" % app.boost_b.text)
	await _fit("Home", app)
	# The difficulty picker.
	var seg = app.diff_seg
	await _click(seg._buttons[1])
	_ok(app.diff == "normal" and seg.index == 1, "a tap picks Normal")
	_ok(app.pay_l.get_node("Value").text == g.money_short(g.lf_quote("normal", 1)), "the card shows Normal's pay")
	await _click(seg._buttons[0])
	_ok(app.diff == "easy", "back to Easy")


func _start(app) -> void:
	var p0 := _played()
	var c: Vector2 = app.play_b.get_global_rect().get_center()
	# A fast double tap: two presses a frame apart.
	_mouse(c, true)
	await process_frame
	_mouse(c, false)
	await process_frame
	_mouse(c, true)
	await process_frame
	_mouse(c, false)
	await _settle(0.3)
	_ok(app.phase == "play" and app.sim != null, "Play starts a match")
	_ok(_played() == p0 + 1, "a double tap on Play opens one match (played %d to %d)" % [p0, _played()])
	_ok(app.send_i == 1, "its second tap presses nothing that slid under it (send stays 50%%, %d)" % app.send_i)
	_ok(not (g.lf_open() as Dictionary).is_empty() and String(g.lf_open().get("diff", "")) == "easy", "Game has the open Easy match")
	_ok(app.view.img != null and app.view.full_paints == 1, "the map is painted once (%d)" % app.view.full_paints)
	await _fit("Match", app)


func _tips(app) -> void:
	_ok(app.tip_i == 0 and app.tip_panel.is_visible_in_tree(), "the first Easy match shows a tip over the map")
	var t0: int = app.sim.tick
	await _settle(0.3)
	_ok(app.sim.tick == t0, "the clock waits while a tip shows")
	await _shot("tip")
	for i in app.TIPS.size():
		await _click(app.tip_panel)
	_ok(app.tip_i == -1 and not app.tip_panel.visible, "four taps go through the tips")
	_ok(g.lf_tutorial_seen(), "the tips are marked seen")
	await _settle(0.3)
	_ok(app.sim.tick > t0, "the clock runs after the tips (tick %d)" % app.sim.tick)


func _repaint(app) -> void:
	var v = app.view
	var sim = app.sim
	v.pull()
	var p0: int = v.painted
	var f0: int = v.full_paints
	_ok(v.pull() == 0 and v.painted == p0, "nothing changed: nothing repaints")
	var n := 0
	for i in 400:
		sim.step()
		n = v.pull()
		if n > 0:
			break
	var d: int = v.painted - p0
	_ok(n > 0 and d >= 1 and d <= n * 7 and v.full_paints == f0, "a change repaints only those cells and their neighbours (%d changed, %d painted, %d land)" % [n, d, sim.land_cells()])


func _neighbour_target(sim) -> int:
	## A land cell not ours, beside ours, whose owner we border.
	for i in sim.w * sim.h:
		if sim.terrain[i] == 0 or int(sim.owner[i]) == 1:
			continue
		for j in sim.neighbours(i):
			if int(sim.owner[j]) == 1 and sim.borders(1, int(sim.owner[i])):
				return i
	return -1


func _attack(app) -> void:
	var sim = app.sim
	var v = app.view
	for i in 30:
		sim.advance(1.0)   # troops grow a while (the clock runs on its own too)
	v.pull()
	# The send share.
	await _click(app.send_seg._buttons[0])
	_ok(app.send_i == 0 and is_equal_approx(app.send_frac(), float(sim.SENDS[0])), "25%% is picked (%s)" % app.send_frac())
	await _click(app.send_seg._buttons[2])
	_ok(app.send_i == 2 and is_equal_approx(app.send_frac(), float(sim.SENDS[2])), "75% is picked")
	await _click(app.send_seg._buttons[1])
	_ok(app.send_i == 1, "back to 50%")
	# A far target: no attack, and it says why.
	var far := -1
	for i in sim.w * sim.h:
		var o := int(sim.owner[i])
		if sim.terrain[i] != 0 and o >= 2 and not sim.borders(1, o):
			var ok := true
			for c in v.cells_near(v.cell_pos(i), 1.3):
				var oc := int(sim.owner[int(c)])
				if oc != 1 and sim.terrain[int(c)] != 0 and sim.borders(1, oc):
					ok = false
			if ok:
				far = i
				break
	if far >= 0:
		var a0: int = sim.attacks_of(1).size()
		var tr0: float = sim.troops(1)
		await _tap_at(v.get_global_transform() * v.cell_pos(far))
		_ok(sim.attacks_of(1).size() == a0 and sim.troops(1) >= tr0 - 0.001, "a tap on a rival with no border sends nothing")
	else:
		print("NOTE  no far rival on this map; skipped the far tap")
	var t := _neighbour_target(sim)
	_ok(t >= 0, "a neighbouring cell to tap")
	if t < 0:
		return
	var tr1: float = sim.troops(1)
	var at: Vector2 = v.get_global_transform() * v.cell_pos(t)
	await _tap_at(at)
	var sent: bool = not sim.attacks_of(1).is_empty() or sim.troops(1) < tr1 * 0.9
	_ok(sent, "a tap (with wobble) on a neighbouring cell sends troops (%s)" % app.status_l.text)
	_ok(app.status_l.text.begins_with("Sending 50%"), "the status line says so (%s)" % app.status_l.text)


func _toasted(t: String) -> bool:
	if kit._toast != null and is_instance_valid(kit._toast) and String(kit._toast.get_meta("text", "")) == t:
		return true
	for q in kit._toast_q:
		if String(q[0]) == t:
			return true
	return false


func _words(app) -> void:
	## Play-test fixes: a slow start reads its real growth, the tips name
	## land by what it is (a rival can be grey too), and a fourth attack says
	## why it can't go.
	var sim = app.sim
	_ok(app.rate(0.87) == "0.9" and app.rate(0.0) == "0.0" and app.rate(42.0) == "42", "growth under 10 a second shows a decimal (%s, %s)" % [app.rate(0.87), app.rate(42.0)])
	app._refresh_hud()
	_ok(sim.growth(1) <= 0.05 or app.growth_l.text != "+0 a second", "a growing store never reads +0 a second (%s)" % app.growth_l.text)
	var all := ""
	for i in app.TIPS.size():
		all += app.tip_text(i) + " "
	_ok(not all.to_lower().contains("grey") and all.contains("open land"), "the tips call empty land open land, as the status line does")
	_ok(all.contains("half full"), "the tips say troops grow fastest about half full")
	var t := _neighbour_target(sim)
	if t < 0:
		return
	var own := int(sim.owner[t])
	var Atk = load("res://scripts/pc/landfall/lf_sim.gd").Atk
	var fake: Array = []
	for k in sim.ATTACK_CAP:
		var a = Atk.new()
		a.from = 1
		a.to = 99 if own != 99 else 98   # nobody: dropped at the next step
		fake.append(a)
	var keep: Array = sim._atk.duplicate()
	sim._atk = fake
	sim._tr[1] = maxf(sim._tr[1], 50.0)
	app._on_map(t, app.view.cell_pos(t))   # no frame between: the fakes are still there
	_ok(_toasted("%d attacks at once at most" % sim.ATTACK_CAP), "a fourth attack says why (not 'too few troops')")
	sim._atk = keep
	await _settle(0.1)
	# Truce right after one was refused (or ended): it says when, instead of
	# a tap on a rival reading "refused" when nobody was asked.
	sim._truce_cd[1] = sim.tick + 100
	await _click(app.truce_b)
	_ok(not app.truce_mode and _toasted("Ask for a truce again in %ds" % int(ceil(sim.truce_cooldown(1)))) or _toasted("Ask for a truce again in %ds" % (int(ceil(sim.truce_cooldown(1))) + 1)), "Truce in its wait says when you can ask again")
	sim._truce_cd[1] = 0
	await _settle(0.1)


func _stale() -> void:
	## A match left open by an app that closed mid-match (no window to
	## abandon it): opening Landfall closes it, so Home quotes today's real pay.
	var today: int = g._today()
	g.lf["day"] = today
	g.lf["plays"] = Data.LF_FULL_PER_DAY
	g.lf["open"] = {"diff": "easy", "seed": 7, "at": g.now(), "full": true}
	var app = await _open()
	_ok((g.lf_open() as Dictionary).is_empty(), "opening Landfall closes a match left open")
	_ok(app.pay_ls[0].text == "1st " + g.money_short(g.lf_income() * float(Data.LF_PAY_MIN["easy"][0]) / 60.0 * Data.LF_LATE_SHARE), "Home then shows the late pay a new match pays (%s)" % app.pay_ls[0].text)
	await _close(app)


func _pause(app) -> void:
	var sim = app.sim
	await _click(app.pause_b)
	_ok(sim.paused and app.paused_l.visible, "Pause stops the match")
	var t0: int = sim.tick
	await _settle(0.4)
	_ok(sim.tick == t0, "no time passes while paused")
	await _click(app.pause_b)
	await _settle(0.4)
	_ok(not sim.paused and sim.tick > t0, "Pause again goes on")
	# A hidden window is paused too.
	var t1: int
	if desk:
		var w = shell.window_of("landfall")
		shell.minimise(w)
		await process_frame
		t1 = sim.tick
		await _settle(0.4)
		_ok(sim.tick == t1, "a minimised window stops the clock")
		shell.restore(w)
	else:
		app.visible = false
		await process_frame
		t1 = sim.tick
		await _settle(0.4)
		_ok(sim.tick == t1, "a hidden page stops the clock")
		app.visible = true
	await _settle(0.3)
	_ok(sim.tick > t1, "showing again goes on")
	# The game losing focus (another window in front, the phone's shade) pauses the match.
	root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await process_frame
	var t2: int = sim.tick
	await _settle(0.3)
	_ok(sim.paused and app.paused_l.visible and sim.tick == t2, "losing focus pauses the match")
	root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _settle(0.3)
	_ok(sim.paused, "and it stays paused until Play is tapped")
	await _settle(0.3)
	await _click(app.pause_b)
	await _settle(0.3)
	_ok(not sim.paused and sim.tick > t2, "Play goes on")
	if desk:
		g.desk_away_changed.emit(true)   # the PC went away (its veil)
		await process_frame
		_ok(sim.paused, "the PC going away pauses the match")
		g.desk_away_changed.emit(false)
		await _settle(0.3)
		await _click(app.pause_b)
		await _settle(0.2)


func _finish(app) -> void:
	var sim = app.sim
	var cash0: float = g.cash
	g.lf["open"]["at"] = float(g.lf["open"]["at"]) - Data.LF_MIN_S - 1.0   # the steps below take no real time; a real match takes minutes (moving the clock would wake a PC's away veil)
	for i in 5000:
		if sim.over():
			break
		sim.step()
	_ok(sim.over(), "the match ends within its time")
	await _settle(0.3)
	_ok(app.phase == "end" and app.card.is_visible_in_tree(), "the end card shows")
	_ok(app.finished and (g.lf_open() as Dictionary).is_empty(), "lf_finish closed the match")
	var pay := float(app.paid.get("pay", 0.0))
	_ok(g.cash >= cash0 + pay * 0.999, "the pay reached cash (%s)" % g.money_short(pay))
	_ok(app.won_l.text == ("+" + g.money_short(pay) if pay > 0.0 else "No pay"), "the card shows what was paid (%s)" % app.won_l.text)
	var cash1: float = g.cash
	app.finish()
	await _settle(0.2)
	_ok(g.cash <= cash1 + absf(pay) * 0.01 + 1.0, "finishing again pays nothing more")
	await _fit("End card", app)
	await _shot("end")
	# Play again, then Home.
	var p0 := _played()
	await _settle(0.4)   # the end card's buttons wait a moment (held())
	await _click(app.again_b)
	_ok(app.phase == "play" and _played() == p0 + 1, "Play again opens a new match")
	_ok(app.tip_i == -1, "no tips the second time")
	app.finish()   # end it at once (place from the sim as it stands)
	await _settle(0.5)
	await _click(app.home_b)
	_ok(app.phase == "home" and app.play_b.is_visible_in_tree(), "Home goes back")
	await _close(app)


func _leave() -> void:
	var app = await _open()
	var p0 := _played()
	var cash0: float = g.cash
	await _click(app.play_b)
	_ok(app.phase == "play" and _played() == p0 + 1, "a new match")
	if desk:
		await _close(app)
	else:
		# 1.11.1: Back mid-match pauses and asks first, over the map.
		var top0 = _top()
		main._on_back()
		await _settle(0.3)
		_ok(_top() == top0 and app.leave_box.visible and app.sim.paused and not app.paused_l.visible, "Back mid-match pauses and asks \"Leave match?\" (the match stays)")
		_ok((g.lf_open() as Dictionary).size() > 0, "asking doesn't end the match")
		await _shot("leave_ask")
		await _click(app.leave_box.find_child("Stay", true, false))
		_ok(not app.leave_box.visible and not app.sim.paused, "Keep playing goes on")
		main._on_back()
		await _settle(0.3)
		_ok(app.leave_box.visible, "Back asks again")
		await _click(app.leave_box.find_child("Leave", true, false))
		await _settle(0.6)
		_ok(_top() != top0, "Leave closes the match")
		main.set("_last_push_ms", -100000)
	_ok((g.lf_open() as Dictionary).is_empty(), "leaving mid-match closes it (lf_abandon)")
	_ok(_played() == p0 + 1, "it still counts as played")
	_ok(g.cash < cash0 + maxf(1.0, g.lf_quote("easy", 1) * 0.5), "and pays nothing")


func _narrow() -> void:
	if desk:
		return
	root.size = Vector2i(320, 600)
	await _settle(0.6)
	var app = await _open()
	await _fit("Home at 320", app)
	await _click(app.play_b)
	await _settle(0.2)
	await _fit("Match at 320", app)
	await _shot("match_320")
	await _close(app)
	root.size = Vector2i(390, 844)
	await _settle(0.6)


func _leaks() -> void:
	var o0 := 0
	var n0 := 0
	for i in 20:
		var app = await _open()
		if app != null and i % 2 == 0:
			await _click(app.play_b)
			app.sim.advance(1.0)
			await _settle(0.1)
		await _close(app)
		if i == 1:
			o0 = _orphans()
			n0 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	await _settle(0.5)
	_ok(_orphans() <= o0, "20 opens and closes leave no orphan nodes (%d to %d)" % [o0, _orphans()])
	_ok(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) <= n0 + 2, "nor more nodes (%d to %d)" % [n0, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	_ok((g.lf_open() as Dictionary).is_empty(), "no match left open")
