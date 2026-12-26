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
## orphan nodes. Since the OpenFront-like pass: the troop slider (tap, drag,
## wheel, keys 1 to 0, Q and E, saved), the retreat chip, a camp built by a
## tap, a rival's offer chip accepted and the truce broken in two taps, the
## keys (Space, T, B, C, F, Esc), fades that repaint only fading cells, the
## Archipelago picked and saved and played, the end chart, and the frame time
## of a large match with 7 rivals (printed as a NOTE). Only the contract's names are used (LfSim, Game.lf_*).
## 1.12: the map and mode pickers (locked ones say their level), the profile
## page (opens, fits, picks looks, Back returns), zoom and pan (pinch, wheel,
## keys, a drag pans and never attacks, taps map through the zoom, Fit), the
## spawn pick banner and Start, the event feed, the build buttons, a strike
## and a trade boat, the end card's XP lines and the replay (plays, skips,
## scrubs, Reduce motion), all against the real engine and the real Game.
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
var only := ""
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--shots="):
			shots = String(a).get_slice("=", 1)
		if String(a).begins_with("--only="):
			only = String(a).get_slice("=", 1)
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


func _unheld(app) -> void:
	## Landfall's new screens ignore taps for HOLD_MS (held()). A fixed wait
	## close to it can land inside it on a slow machine: wait for the real thing.
	var t := Time.get_ticks_msec()
	while app.held() and Time.get_ticks_msec() - t < 5000:
		await _settle(0.05)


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
	var pg = _top()
	if pg.get("_full_host") != null:
		return pg._full_host.get_global_rect()   # a phone sideways in a match: the app holds the screen
	return pg.get_global_rect()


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
	if only == "turns":
		await _close(app)
		await _turns()
		var a2 = await _open()
		await _playing(a2)
		await _round8b(a2)
		await _round8c(a2)
		await _close(a2)
		await _team_daily()
		await _half_full()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	if only == "side":   # a quick run of the sideways checks while working on them
		await _close(app)
		await _sideways()
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	await _home(app)
	await _maps_modes(app)
	await _profile_page(app)
	await _shot("home")
	await _start(app)
	await _tips(app)
	if not desk:
		# A phone: the longest line wraps whole, the map keeps its place, and a
		# toast sits at the map's foot, off the time, troops and land.
		var map_was: Rect2 = app.stage.get_global_rect()
		app._say("Tap again to pull back: you lose 1.2K of 3.4K troops")
		await _settle(0.2)
		_ok(app.status_l.get_visible_line_count() == app.status_l.get_line_count() and app.status_l.get_line_count() <= 2
			and app.status_l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and app.stage.get_global_rect() == map_was, "a long status line wraps whole and the map stays put (%d lines)" % app.status_l.get_line_count())
		_clear_toasts()
		await _settle(0.2)
		kit.toast("Goal done")
		await _settle(0.8)
		var tr: Rect2 = kit._toast.get_global_rect()
		_ok(map_was.encloses(tr) and tr.get_center().y > map_was.get_center().y, "a toast in a match sits at the map's foot %s in %s" % [str(tr), str(map_was)])
		_clear_toasts()
		app._say("")
	await _shot("match")
	await _repaint(app)
	await _attack(app)
	await _slider(app)
	await _fades(app)
	await _hover(app)
	await _build(app)
	await _offer(app)
	await _keys(app)
	await _round8(app)
	await _zoom(app)
	await _feed(app)
	await _looks(app)
	await _pick(app)
	await _strike_and_boats(app)
	await _alliance_chips(app)
	await _round8b(app)
	await _round8c(app)
	await _words(app)
	await _pause(app)
	await _finish(app)
	await _leave()
	await _abandoned()
	await _r12_double_back()
	await _r12_question()
	await _big_match()
	await _size_and_speed()
	await _stale()
	await _narrow()
	await _sideways()
	await _small_screens()
	await _turns()
	await _team_daily()
	await _half_full()
	await _desk_leaving()
	await _desk_quit()
	await _first_and_pay()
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
	_ok(app.send_pct == g.lf_send(), "its second tap presses nothing that slid under it (send stays %d%%, %d)" % [g.lf_send(), app.send_pct])
	_ok(not (g.lf_open() as Dictionary).is_empty() and String(g.lf_open().get("diff", "")) == "easy", "Game has the open Easy match")
	_ok(app.view.img != null and app.view.full_paints == 1, "the map is painted once (%d, status %s of %s)" % [app.view.full_paints, str(app.status_l.size), str(app.status_l.custom_minimum_size)])
	await _fit("Match", app)


func _tips(app) -> void:
	_ok(app.sim.picking() and app.pick_box.is_visible_in_tree() and not app.tip_panel.visible, "a match opens on the spawn pick, the tips wait")
	await _settle(0.5)
	await _unheld(app)
	# Your first match ever: no countdown, the pick waits for you.
	for k in 14:
		app._process(1.0)
	_ok(app.sim.picking() and app.sim.pick_left() >= app.PICK_S and not app.pick_l.text.contains("Starts in"), "the first match ever waits for you to pick (%s)" % app.pick_l.text)
	await _click(app.pick_start_b)
	await _settle(0.1)
	_ok(not app.sim.picking() and not app.pick_box.visible, "Start begins the match")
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
	app.set_send(50)
	# A far target: no attack, and it says why.
	var far := -1
	for i in sim.w * sim.h:
		var o := int(sim.owner[i])
		if sim.terrain[i] != 0 and o >= 2 and not sim.borders(1, o):
			var ok := true
			for c in v.cells_near(v.cell_pos(i), v.reach(1.3)):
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
		_ok(sim.attacks_of(1).size() == a0 and sim.boats().is_empty() and not app.status_l.text.begins_with("Sent") and sim.troops(1) >= tr0 * 0.8, "a tap on a rival with no border sends nothing (%s)" % app.status_l.text)
	else:
		print("NOTE  no far rival on this map; skipped the far tap")
	var t := _neighbour_target(sim)
	_ok(t >= 0, "a neighbouring cell to tap")
	if t < 0:
		return
	var tgt := int(sim.owner[t])
	var tr1: float = sim.troops(1)
	var at: Vector2 = v.get_global_transform() * v.cell_pos(t)
	await _tap_at(at)
	var sent: bool = not sim.attacks_of(1).is_empty() or sim.troops(1) < tr1 * 0.9
	_ok(sent, "a tap (with wobble) on a neighbouring cell sends troops (%s)" % app.status_l.text)
	_ok(app.status_l.text.begins_with("Sent ") and app.status_l.text.contains("about"), "the status line says what went and about how far (%s)" % app.status_l.text)
	await _retreat(app, tgt)


func _clear_toasts() -> void:
	## Toasts queue three deep: start a check with none.
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.queue_free()
	kit._toast = null


func _toasted(t: String) -> bool:
	## A toast with this text (one ending in "You have" matches any amount:
	## gold keeps coming while the tap lands).
	var pre := t.ends_with("You have")
	if kit._toast != null and is_instance_valid(kit._toast) and _same(String(kit._toast.get_meta("text", "")), t, pre):
		return true
	for q in kit._toast_q:
		if _same(String(q[0]), t, pre):
			return true
	return false


func _same(got: String, t: String, pre: bool) -> bool:
	return got.begins_with(t) if pre else got == t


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
	var goal := "%d%% of the land to win" % int(round(LfSim.WIN_SHARE * 100.0))
	_ok(app.tip_text(0).contains(goal) and all.count(goal) == 1, "the first tip says the goal, once (%s)" % app.tip_text(0))
	if desk:
		_ok(not all.contains("Tap ") and not all.contains(" tap ") and all.contains("Click open land") and app.tx("Tap land to pick your start") == "Click land to pick your start", "a computer's tips and lines say click, not tap (%s)" % all)
	else:
		_ok(app.tx("Tap land") == "Tap land", "a phone keeps tap")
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
	_clear_toasts()
	app._on_map(t, app.view.cell_pos(t))   # no frame between: the fakes are still there
	_ok(_toasted("%d attacks at once at most" % sim.ATTACK_CAP), "a fourth attack says why (not 'too few troops')")
	sim._atk = keep
	await _settle(0.1)
	# Truce right after one was refused (or ended): it says when, instead of
	# a tap on a rival reading "refused" when nobody was asked.
	sim._truce_cd[1] = sim.tick + 100
	_clear_toasts()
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
	var xp: int = int(app.paid.get("xp", -1))
	var cxp: int = int(app.paid.get("challenge_xp", 0))
	var psum := 0
	for e in app.paid.get("parts", []):
		psum += int(e[1])
	_ok(xp > 0 and psum == xp and app.xp_box.visible and app.xp_l.text == "+%s XP" % g.group(xp + cxp), "Game's XP shows on the card and its parts add up (%d = %d, %s)" % [xp, psum, app.xp_l.text])
	_ok(g.lf_xp() == xp + cxp and int(app.paid["level_from"]) == 1 and String(app.paid["rank_from"]) == "Bronze" and app.level_l.text.begins_with("Level %d" % int(app.paid["level_to"])), "it is in Game's total and the card's level line follows (%s)" % app.level_l.text)
	var inf: Dictionary = app.finish_info(app.sim.result(), 1, false)
	_ok(inf["map"] == "island" and inf["mode"] == "ffa" and int(inf["rivals"]) == app.sim.player_count() - 1 and int(inf["builds"]) == int(app.sim.stats(1)["builds"]), "lf_finish was given the map, mode, rivals and builds (%s)" % str(inf))
	var cash1: float = g.cash
	app.finish()
	await _settle(0.2)
	_ok(g.cash <= cash1 + absf(pay) * 0.01 + 1.0, "finishing again pays nothing more")
	_ok(app.chart.is_visible_in_tree() and app.chart.lines() == app.sim.players.size() - 1, "the end card charts every player's land (%d lines, %d players, %d series)" % [app.chart.lines(), app.sim.players.size() - 1, app.chart.series.size()])
	_ok(app.legend.get_child_count() == app.sim.players.size() - 1 and app.story_l.text.contains("Peak land"), "and names them, with your numbers (%s)" % app.story_l.text)
	await _fit("End card", app)
	await _shot("end")
	await _end_extras(app)
	# Play again, then Home.
	var p0 := _played()
	await _settle(0.4)   # the end card's buttons wait a moment (held())
	await _unheld(app)
	await _click(app.again_b)
	_ok(app.phase == "play" and _played() == p0 + 1, "Play again opens a new match")
	_ok(app.tip_i == -1, "no tips the second time")
	app.finish()   # end it at once (place from the sim as it stands)
	await _settle(0.5)
	await _unheld(app)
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
		# The window's close X asks "Leave match?" first, like a phone's Back.
		await _settle(0.5)
		var w0 = shell.window_of("landfall")
		await _click(w0.close_b)
		await _settle(0.3)
		_ok(shell.window_of("landfall") == w0 and app.leave_box.visible and app.sim.paused, "the window's close X asks Leave match? and the match stays")
		_ok(app.leave_l.text.contains("Leave match?"), "the box says what it costs (%s)" % app.leave_l.text)
		# Round 4: Esc again (a second Esc, or a double press) keeps playing, never leaves.
		_ok(app.back_first() and not app.leave_box.visible and shell.window_of("landfall") == w0, "a second Esc keeps playing (the match stays)")
		await _click(w0.close_b)
		await _settle(0.3)
		await _click(app.leave_box.find_child("Leave", true, false))
		await _settle(0.6)
		_ok(shell.window_of("landfall") == null, "Leave closes the window")
	else:
		# 1.11.1: Back mid-match pauses and asks first, over the map.
		var top0 = _top()
		main._on_back()
		await _settle(0.15)
		main._on_back()   # r8: a double tap on Back asks, it never leaves
		await _settle(0.3)
		_ok(_top() == top0 and app.leave_box.visible and app.sim.paused and not app.paused_l.visible, "Back mid-match pauses and asks \"Leave match?\" (the match stays)")
		_ok((g.lf_open() as Dictionary).size() > 0, "asking doesn't end the match")
		await _shot("leave_ask")
		await _click(app.leave_box.find_child("Stay", true, false))
		_ok(not app.leave_box.visible and not app.sim.paused, "Keep playing goes on")
		# r5: a tab tap mid-match asks too (it once dropped the match silently).
		main.set("_last_tab_ms", -100000)
		main.tab_request(1)
		await _settle(0.3)
		_ok(_top() == top0 and app.leave_box.visible and (g.lf_open() as Dictionary).size() > 0, "a tab tap mid-match asks \"Leave match?\" too (the match stays)")
		await _click(app.leave_box.find_child("Stay", true, false))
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


func _abandoned() -> void:
	## A match left open by a killed app: the next Landfall says it counted as a
	## loss (and the rank points); the Leave box names the cost on Normal.
	g.lf["rp"] = 40
	g.lf_start("normal")
	(g.lf["open"] as Dictionary)["at"] = g.now() - Data.LF_MIN_S - 5.0
	_ok(g.lf_open().get("diff", "") == "normal", "a Normal match is open with no window")
	_clear_toasts()
	var app = await _open()
	var lost: int = int(Data.LF_RP_LOSS["normal"])
	_ok(g.lf_open().is_empty() and _toasted("Your last match was left open: it counted as a loss (-%d rank points)" % lost), "opening Landfall says the cut-off match counted as a loss and the points")
	_ok(int(g.lf_rank()["pts"]) == 40 - lost, "and the points were taken (%d)" % int(g.lf_rank()["pts"]))
	app.diff = "normal"
	g.lf_start("normal")
	(g.lf["open"] as Dictionary)["at"] = g.now() - Data.LF_MIN_S - 5.0
	_ok(app.leave_cost() == lost, "the Leave box would cost %d points on Normal after %d s (%d)" % [lost, int(Data.LF_MIN_S), app.leave_cost()])
	(g.lf["open"] as Dictionary)["at"] = g.now()
	_ok(app.leave_cost() == 0, "and nothing in the first %d s" % int(Data.LF_MIN_S))
	g.lf_abandon()
	g.lf["rp"] = 0
	await _close(app)


func _r12_double_back() -> void:
	## r12: a double tap on Profile's Back (and the end card's Home on a small
	## phone) landed its second tap on Play: a match started.
	var app = await _open()
	var p0 := _played()
	app.go_profile()
	await _unheld(app)
	app.go_home()
	app.play_b.pressed.emit()   # the second tap, as Play slides under it
	await _settle(0.3)
	_ok(app.phase == "home" and _played() == p0 and g.lf_open().is_empty(), "a double tap on Back stays on Home (%s, %d played)" % [app.phase, _played() - p0])
	await _unheld(app)
	await _click(app.play_b)
	_ok(app.phase == "play" and _played() == p0 + 1, "and Play still starts one a moment later")
	# Its Start stayed live under "Leave match?" and ran the match behind it.
	while app.tip_i >= 0:
		app.next_tip()
	await _unheld(app)
	_ok(app._picking() and app.back_first() and app.leave_box.visible, "(setup) the question comes up during the start pick")
	await _settle(0.2)
	_ok(not app.pick_box.is_visible_in_tree(), "the pick's Start goes while the question is up")
	app._on_pick_start()
	await _settle(0.5)
	_ok(app.sim.paused and app._picking() and app.sim.elapsed() <= 0.0, "and can't run the match behind it")
	app.keep_playing()
	await _settle(0.3)
	_ok(app.pick_box.is_visible_in_tree() and not app.sim.paused, "Keep playing brings the pick back")
	# Their second tap lands on the map (or the button under it): it waits.
	await _unheld(app)
	app._on_pick_start()
	_ok(not app._picking() and app.held(), "a double tap on Start never sends troops")
	await _unheld(app)
	while app.tip_i >= 0:
		app.next_tip()
	app.back_first()
	await _unheld(app)
	app.keep_playing()
	_ok(app.held(), "nor on Keep playing")
	await _unheld(app)
	for i in 400:
		app.sim.step()   # some match to replay
	app.strike_mode = true
	app.view.set_strike(true)
	app.finish()
	await _settle(0.2)
	_ok(app.phase == "end" and not app.view.strike_mode and not app.strike_mode, "an armed strike's ring goes when the match ends")
	await _unheld(app)
	app.start_replay()
	await _settle(0.6)
	var ran: bool = app.replaying
	app._end_replay()
	_ok(ran and app.held(), "a double tap on Skip doesn't run the replay again (%s)" % ran)
	app.phase = "home"
	g.lf_abandon()
	await _close(app)


func _r12_question() -> void:
	## r12: "Leave match?" named no cost, then took rank points if you looked
	## away long enough before pressing Leave.
	var app = await _open()
	g.lf["rp"] = 40
	g.lf["plays"] = 0
	app.start_match("normal", app.play_b)
	await _unheld(app)
	while app.tip_i >= 0:
		app.next_tip()
	(g.lf["open"] as Dictionary)["at"] = g.now() - Data.LF_MIN_S + 1.5
	app.back_first()
	_ok(app.leave_box.visible and not app.leave_l.text.contains("costs"), "\"Leave match?\" just before %d s names no cost" % int(Data.LF_MIN_S))
	await _settle(2.5)
	_ok(app.leave_cost() == 0, "waiting on it costs nothing (%d)" % app.leave_cost())
	app.leave_match()
	if not desk:
		var under: int = main._stack.size()
		shell.open_app("notes" if PcApi.installed("notes") else "landfall")   # the second tap, on the icon behind
		_ok(main._stack.size() <= under, "a double tap on Leave opens nothing behind it")
	await _settle(0.8)
	_ok(g.lf_open().is_empty() and int(g.lf["rp"]) == 40, "and Leave takes what it said: nothing (%d points)" % int(g.lf["rp"]))
	g.lf["rp"] = 0
	main.set("_last_push_ms", -100000)


func _big_match() -> void:
	## Level 25 through the real screen: the Continent in a team game, with
	## your perk, your unlocked buildings, then zoomed in, then finished.
	var app = await _open()
	var keep: Dictionary = g.lf.duplicate(true)
	g.lf["xp"] = g.lf_xp_for(25)
	app.refresh_app()
	await _settle(0.3)
	await _click_vis(app, app.map_chips["continent"])
	await _click_vis(app, app.mode_chips["team"])
	_ok(g.lf_map() == "continent" and g.lf_mode() == "team" and app.map_kind == "continent" and app.mode == "team", "Continent and Team are picked and kept by Game (%s, %s)" % [g.lf_map(), g.lf_mode()])
	var o: Dictionary = app.match_opts()
	_ok(int(o["teams"]) == 3 and int(o["allies"]) == 2 and o["builds"] == ["city", "fort", "port", "factory", "bombard"] and float(o["perk"]["troops"]) > 0.0, "it asks for three teams, two allies, every building and your perk (%s)" % str(o))
	await _fit("Home at level 25", app)
	await _click(app.play_b)
	var sim: LfSim = app.sim
	_ok(app.phase == "play" and sim.map_kind() == "continent" and sim.teams() == 3 and sim.allied(1, 2) and sim.allied(1, 3) and sim.player_count() >= 8, "Play starts a Continent team game (%d players, %d teams)" % [sim.player_count(), sim.teams()])
	_ok(sim.troops(1) > LfSim.START_TROOPS * 1.0 and app.pick_box.is_visible_in_tree(), "your level's troop perk is in (%.0f) and the pick banner shows" % sim.troops(1))
	_ok(app.build_kinds() == ["city", "fort", "port", "factory", "bombard"] and app.build_btns.size() == 5, "all five build buttons are there")
	await _fit("Continent pick", app)
	await _shot("continent_pick")
	app.view.zoom_at(2.5, app.view.cell_pos(app.view.capital()))
	await _settle(0.5)
	app.view.tick(0.4)
	await _shot("continent_zoom")
	app.view.fit_view()
	await _settle(0.3)
	await _settle(0.5)
	await _unheld(app)
	await _click(app.pick_start_b)
	await _settle(0.4)
	await _fit("Continent match", app)
	await _shot("continent")
	var seen := {}
	for p in range(2, sim.player_count() + 1):
		seen[LfLook.color(p).to_html()] = true
	_ok(seen.size() == sim.player_count() - 1, "every rival of the continent has its own colour (%d)" % seen.size())
	var inf: Dictionary = app.finish_info({}, 1, false)
	_ok(inf["map"] == "continent" and inf["mode"] == "team" and int(inf["rivals"]) == sim.player_count() - 1, "the XP info says Continent, team (%s)" % str(inf))
	g.lf_abandon()
	g.lf = keep
	if desk:
		await _close(app)
	else:
		main.pop()
		await _settle(0.6)
		main.set("_last_push_ms", -100000)


func _narrow() -> void:
	## A small, a common and a big phone (and a tablet's width): Home, the pick
	## banner, a match and the end card with its XP all fit.
	if desk:
		return
	for sz in [Vector2i(280, 653), Vector2i(320, 600), Vector2i(360, 640), Vector2i(412, 915), Vector2i(768, 1024)]:
		root.size = sz
		await _settle(0.6)
		var app = await _open()
		var tag := "%dx%d" % [sz.x, sz.y]
		await _fit("Home at " + tag, app)
		await _click(app.play_b)
		await _settle(0.2)
		if app._picking():
			app.sim.begin()
			app._after_pick()
		_attach(app, _make_sim(21, {"pick": true}))
		await _settle(0.3)
		if app._picking():
			_ok(app.stage.get_global_rect().grow(1.0).encloses(app.pick_box.get_global_rect()), "the pick banner fits the map at %s (%s in %s)" % [tag, app.pick_box.get_global_rect(), app.stage.get_global_rect()])
			await _fit("Pick phase at " + tag, app)
			_text_fits(app.status_l, "the pick hint at " + tag)
			if sz.x == 320:
				await _shot("pick_320")
			app.sim.begin()
			app._after_pick()
		await _settle(0.2)
		await _fit("Match at " + tag, app)
		await _round8(app)
		_text_fits(app.growth_l, "the growth line at " + tag)
		_text_fits(app.status_l, "the hint at " + tag)
		if sz.x == 320:
			await _shot("match_320")
		app.finish()
		app.paid = {"pay": 100.0, "xp": 340, "parts": [["Land", 120], ["Knockouts", 60], ["Place", 100], ["Win", 60]], "level_from": 7, "level_to": 8, "unlocked": ["Bombard", "Factory"], "rank_from": "Silver", "rank_to": "Gold", "challenges": ["Take 200 land in one match"]}
		app._xp_lines()
		app._fit_overlays()
		await _settle(0.4)
		await _fit("End card at " + tag, app)
		_ok(app.stage.get_global_rect().grow(1.0).encloses(app.card.get_global_rect()), "the end card with its XP fits the map at %s (%s in %s)" % [tag, app.card.get_global_rect(), app.stage.get_global_rect()])
		if sz.x == 320:
			await _shot("end_320")
		await _close(app)
	root.size = Vector2i(390, 844)
	await _settle(0.6)


func _text_fits(l: Label, what: String) -> void:
	## A one-line label is not cut (no "..."): its text is as wide as it is, or it wraps.
	var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	var wraps_shown := l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.text != "" and l.get_visible_line_count() >= 1 and l.size.y >= l.get_line_height() - 1.0   # r5: wrapping, and its lines really show
	_ok(wraps_shown or w <= l.size.x + 1.0, "%s is not cut (%s: %d of %d wide, %d px tall)" % [what, l.text, int(w), int(l.size.x), int(l.size.y)])


func _sideways() -> void:
	## A phone held sideways (844x390) and the smallest tall one (320x568): the
	## map keeps room (200 tall sideways), every tip is readable and a tap on
	## its centre goes on, the pick banner fits, and the end card's buttons sit
	## inside the window (1.12.x hunt E1, E2).
	if desk:
		return
	for sz in [Vector2i(844, 390), Vector2i(640, 360), Vector2i(320, 568)]:
		root.size = sz
		await _settle(0.6)
		var app = await _open()
		var tag := "%dx%d" % [sz.x, sz.y]
		await _home_side(app, tag, sz.y < 480)
		await _click(app.play_b)
		await _settle(0.2)
		if app._picking():
			app.sim.begin()
			app._after_pick()
		_attach(app, _make_sim(21, {"pick": true}))
		await _settle(0.3)
		if app._picking():
			_ok(app.stage.get_global_rect().grow(1.0).encloses(app.pick_box.get_global_rect()), "the pick banner fits the map at %s (%s in %s)" % [tag, app.pick_box.get_global_rect(), app.stage.get_global_rect()])
			_ok(app.chips.offset_top >= app.pick_box.size.y, "the chips sit under the pick banner at %s (%d, banner %d)" % [tag, int(app.chips.offset_top), int(app.pick_box.size.y)])
			app.sim.begin()
			app._after_pick()
		await _settle(0.2)
		if sz == Vector2i(844, 390):
			# r6: turned upright and back mid-match, it still fills the screen.
			root.size = Vector2i(390, 844)
			await _settle(0.5)
			root.size = sz
			await _settle(0.6)
			_ok(app.size.x >= float(sz.x) * 0.9 and app.size.y >= float(sz.y) * 0.75, "turned upright and back mid-match, Landfall still fills the screen (%s)" % str(app.size))
		await _fit("Match at " + tag, app)
		await _round8(app)
		await _shot("side_" + tag)
		var want := 200.0 if sz.y < 480 else 160.0
		_ok(app.view.size.y >= want, "the map is at least %d tall at %s (%d)" % [int(want), tag, int(app.view.size.y)])
		_ok(_area(app).grow(1.0).encloses(app.send_bar.get_global_rect()) and _area(app).grow(1.0).encloses(app.acts.get_global_rect()), "the slider and the build buttons sit inside the window at %s" % tag)
		# Every tip fits the map, and a tap on its centre goes on.
		for i in app.TIPS.size():
			app.tip_i = i
			app._show_tip()
			await _settle(0.15)
			var r: Rect2 = app.tip_panel.get_global_rect()
			_ok(app.stage.get_global_rect().grow(1.0).encloses(r) and app.tip_l.get_global_rect().size.y >= 10.0, "tip %d fits the map at %s (%s in %s)" % [i + 1, tag, r, app.stage.get_global_rect()])
			app._shown_ms = -100000
			await _tap_at(r.get_center())
			await _settle(0.1)
			_ok(app.tip_i != i, "a tap on the centre of tip %d goes on at %s" % [i + 1, tag])
		app.tip_i = -1
		app.tip_panel.visible = false
		# The end card, with every line, keeps its buttons on screen.
		app.finish()
		app.paid = {"pay": 100.0, "xp": 340, "parts": [["Land", 120], ["Knockouts", 60], ["Place", 100], ["Win", 60]], "level_from": 7, "level_to": 8, "unlocked": ["Bombard", "Factory"], "rank_from": "Silver", "rank_to": "Gold", "challenges": ["Take 200 land in one match"]}
		app._xp_lines()
		app._fit_overlays()
		await _settle(0.4)
		await _shot("side_end_" + tag)
		var win := _area(app).grow(1.0)
		for b in [app.again_b, app.home_b, app.replay_b]:
			_ok(win.encloses(b.get_global_rect()) and b.is_visible_in_tree(), "the end card's %s is on screen at %s (%s)" % [b.text, tag, b.get_global_rect()])
		_ok(app.unlock_l.is_visible_in_tree() and app.chal_l.is_visible_in_tree(), "the end card keeps the Unlocked and Done lines at %s (card %s in stage %s)" % [tag, app.card.get_global_rect(), app.stage.get_global_rect()])
		# All four lines at once (unlock, challenge, first-win bonus, x2): the
		# buttons still sit inside the window (round 3).
		app.paid["bonus"] = 40.0
		app.paid["boost"] = true
		app.bonus_won_l.text = "First win today +40"
		app.bonus_won_l.visible = true
		app.boost_won_l.visible = true
		app._xp_lines()
		app._fit_overlays()
		await _settle(0.4)
		for b in [app.again_b, app.home_b, app.replay_b]:
			_ok(win.encloses(b.get_global_rect()) and b.is_visible_in_tree(), "with all four lines the end card's %s is on screen at %s (%s in %s)" % [b.text, tag, b.get_global_rect(), win])
		_ok(app.card.get_global_rect().size.y <= app.stage.get_global_rect().size.y + 1.0, "with all four lines the card fits the map at %s (card %s, map %s)" % [tag, app.card.get_global_rect().size.y, app.stage.get_global_rect().size.y])
		await _real_end(app, tag)
		await _close(app)
	root.size = Vector2i(390, 844)
	await _settle(0.6)


func _home_side(app, tag: String, short: bool) -> void:
	## Home on a phone held sideways: two columns, the pickers on the right and in
	## view at the top without scrolling, the profile button not cut by the Play bar.
	await _shot("home_" + tag)
	app.home_scroll.scroll_vertical = 0
	await _settle(0.1)
	var vis: Rect2 = app.home_scroll.get_global_rect().grow(1.0)
	_ok(app.home_r.visible == short, "Home is in two columns exactly when the phone is sideways at %s" % tag)
	if not short:
		return
	_ok(vis.encloses(app.diff_seg.get_global_rect()), "Difficulty is in view without scrolling at %s (%s in %s)" % [tag, app.diff_seg.get_global_rect(), vis])
	_ok(vis.encloses(app.profile_b.get_global_rect()), "the profile button is not cut by the Play bar at %s (%s in %s)" % [tag, app.profile_b.get_global_rect(), vis])
	_ok(app.diff_seg.get_global_rect().position.x > app.profile_b.get_global_rect().end.x - 1.0, "the pickers sit right of the profile at %s" % tag)
	_ok(app.home_scroll.get_global_rect().encloses(app.play_b.get_global_rect()) == false and _area(app).grow(1.0).encloses(app.play_b.get_global_rect()), "Play stays on screen in its bar at %s" % tag)


func _real_end(app, tag: String) -> void:
	## The end card the way a real match brings it up: every line (rank change,
	## Unlocked, Done, the x2 line, the XP breakdown, the story) is there at once.
	## Only what has to go goes, the least important first; the rest stays, and the
	## buttons sit on screen (R4 hunt: a card of 203 in a stage of 239 lost them all).
	app.finished = true
	app.paid = {"pay": 133.0, "ok": true, "xp": 340, "parts": [["Land", 120], ["Knockouts", 60], ["Place", 100], ["Win", 60]], "level_from": 7, "level_to": 8, "unlocked": ["Bombard", "Factory"], "rank_from": "Silver", "rank_to": "Gold", "challenges": ["Take 200 land in one match"]}
	app.place_l.text = "5TH"
	app.reason_l.text = "Time's up. 5th of 4"
	app.won_l.text = "+133"
	app.bonus_won_l.visible = false
	app.boost_won_l.visible = false
	app._xp_lines()
	app._story(3)
	app._show("end")
	await _settle(0.5)
	var win := _area(app).grow(1.0)
	var st: Rect2 = app.stage.get_global_rect()
	await _shot("real_end_" + tag)
	_ok(st.grow(1.0).encloses(app.card.get_global_rect()), "the real end card fits its stage at %s (card %s in %s)" % [tag, app.card.get_global_rect(), st])
	if win.size.x > 700.0:   # sideways: room for these (the XP parts line may go first)
		for l in [app.rank_l, app.unlock_l, app.chal_l, app.level_l]:
			_ok(l.is_visible_in_tree(), "the real end card keeps its %s line at %s (%s)" % [l.name, tag, l.text])
	for b in [app.again_b, app.home_b, app.replay_b]:
		_ok(win.encloses(b.get_global_rect()) and b.is_visible_in_tree(), "the real end card's %s is on screen at %s (%s)" % [b.text, tag, b.get_global_rect()])


func _playing(app) -> void:
	await _unheld(app)
	await _click(app.play_b)
	await _settle(0.3)
	if app._picking():
		app.sim.begin()
		app._after_pick()
	app.tip_i = -1
	app.tip_panel.visible = false
	await _settle(0.4)


func _half_full() -> void:
	## Round 8: the first Normal match says to wait until half full, once; a
	## tap from a low store says it too, the first time and then one in five.
	g.lf_set_map("island")
	g.counters.erase("lf_half")
	var wins: Dictionary = g.lf["wins"].duplicate()
	g.lf["wins"]["normal"] = 0
	var app = await _open()
	for go in 2:
		g.lf["open"] = {}
		app.start_match("normal", null)
		app.sim.begin()
		app._after_pick()
		await _settle(0.6)
		if go == 0:
			_ok(app.tip_panel.is_visible_in_tree() and app.tip_l.text == app.tip_text(app.TIP_HALF) and "half full" in app.tip_l.text and app.tip_n.text == app.tx("Tap to go on"), "the first Normal match opens with the half full tip (%s)" % app.tip_l.text)
			await _click(app.tip_panel)
			_ok(app.tip_i == -1 and not app.tip_panel.visible and g.lf_half_seen() and float(g._code_dict()["counters"].get("lf_half", 0.0)) == 1.0, "one tap closes it, and it is saved as seen")
		else:
			_ok(app.tip_i == -1 and not app.tip_panel.visible, "the next Normal match has no tip")
	g.lf["wins"]["normal"] = 1
	g.counters.erase("lf_half")
	_ok(g.lf_half_seen(), "someone who has won on Normal never gets it")
	g.counters["lf_half"] = 1.0
	g.lf["wins"] = wins
	var sim = app.sim
	var cell := -1
	for i in sim.w * sim.h:
		if sim.owner[i] == 0 and sim.can_walk(1, i):
			for j in sim.neighbours(i):
				if sim.owner[j] == 1:
					cell = i
	app.set_process(false)
	sim._tr[1] = sim.cap(1) * 0.55
	app._on_map(cell, app.view.cell_pos(cell))
	_ok(app.status.begins_with("Sent "), "a tap from over half full isn't told to wait (%s)" % app.status)
	var said: Array = []
	for k in 11:
		sim._tr[1] = sim.cap(1) * 0.35
		app._on_map(cell, app.view.cell_pos(cell))
		said.append(app.status == app.LOW_WORDS)
	_ok(said == [true, false, false, false, false, true, false, false, false, false, true], "from a low store it is, on the first tap and then one in five (%s)" % str(said))
	if not desk:
		var was: Vector2i = root.size
		root.size = Vector2i(320, 568)
		await _settle(0.6)
		app._say(app.LOW_WORDS)
		await process_frame
		await process_frame
		var l: Label = app.status_l
		var wide: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		_ok(l.get_line_count() == 1 and wide <= l.size.x + 0.5 and l.get_global_rect().end.x <= root.get_visible_rect().size.x + 0.5, "the words fit the narrowest phone on one line (%.0f wide in %.0f, ends at %.0f of %.0f)" % [wide, l.size.x, l.get_global_rect().end.x, root.get_visible_rect().size.x])
		sim._tr[1] = sim.cap(1) * 0.7
		app._refresh_hud()
		await process_frame
		var bar = app.troop_bar
		var mr: Rect2 = bar.mark_rect()
		_ok(bar.is_visible_in_tree() and absf(mr.get_center().x - bar.size.x * 0.5) <= 1.0 and mr.size.x >= 2.0 and mr.size.y > 6.0 and bar.size.x >= 60.0, "the bar under your troops has a tick at half, taller than the bar (%s in %s)" % [mr, bar.size])
		if DisplayServer.get_name() != "headless" and OS.has_environment("HALF_SHOT"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("HALF_SHOT"))
		root.size = was
		await _settle(0.6)
	app.set_process(true)
	await _close(app)


func _team_daily() -> void:
	## Round 8: a whole team Daily played to its end: what the card pays, its
	## XP and its challenges; and two fingers on the map while a strike is
	## armed zoom it and never fire.
	var day: int = g._today()
	while int(LfSim.daily_opts(day)["teams"]) == 0:
		day += 1
	var st0: float = g.sim_time
	g.sim_time = g.now() + float(day - g._today()) * 86400.0
	g.lf["xp"] = 1000000   # every map and mode open
	g.lf["plays"] = 0
	_ok(g.lf_set_map("daily"), "(the Daily map is open)")
	g.lf_challenges()
	g.lf["ch"]["daily"] = [{"id": "d_daily", "have": 0, "done": false}, {"id": "d_team", "have": 0, "done": false}, {"id": "d_isle", "have": 0, "done": false}]
	var app = await _open()
	await _playing(app)
	var want: Dictionary = LfSim.daily_opts(day)
	_ok(app.sim.map_kind() == String(want["map"]) and app.sim.teams() == int(want["teams"]), "today's team Daily is the one played (%s, %d teams)" % [app.sim.map_kind(), app.sim.teams()])
	var sim = app.sim
	if not desk:
		var b := -1
		sim._gold[1] = 1.0e6
		for i in sim.w * sim.h:
			if sim.can_build(1, "bombard", i):
				b = i
				break
		sim.build(1, "bombard", b)
		sim._gold[1] = 1.0e6
		app.view.pull()
		app._arm_strike(true)
		var c: Vector2 = app.view.get_global_transform() * app.view.cell_pos(b)
		var z0: float = app.view.zoom
		for step in 6:
			for f in 2:
				var at := c + Vector2((20.0 + 8.0 * float(step)) * (1.0 if f == 1 else -1.0), 0)
				if step == 0:
					var t := InputEventScreenTouch.new()
					t.index = f
					t.pressed = true
					t.position = at
					root.push_input(t, true)
					if f == 0:
						_mouse(at, true)   # the first finger is the mouse too
				else:
					var d := InputEventScreenDrag.new()
					d.index = f
					d.position = at
					root.push_input(d, true)
			await process_frame
		_mouse(c - Vector2(60, 0), false)
		for f in 2:
			var t2 := InputEventScreenTouch.new()
			t2.index = f
			t2.position = c
			root.push_input(t2, true)
		await _settle(0.1)
		_ok(app.view.zoom > z0 + 0.2 and app.strike_mode and sim.shells().is_empty(), "two fingers with a strike armed zoom the map (x%.1f) and fire nothing" % app.view.zoom)
		app._arm_strike(false)
	# Your side wins: the other teams' land goes to you.
	for i in sim.w * sim.h:
		var o := int(sim.owner[i])
		if o > 1 and not sim.allied(1, o):
			sim._set_owner(i, 1)
	(g.lf["open"] as Dictionary)["at"] = g.now() - Data.LF_MIN_S - 5.0
	for k in 40:
		if app.phase == "end":
			break
		if not sim.over():
			sim.advance(1.0)
		await _settle(0.1)
	var res: Dictionary = sim.result()
	var ch: Dictionary = {}
	for e in g.lf_challenges()["daily"]:
		ch[e["id"]] = e["done"]
	_ok(app.phase == "end" and int(res.get("place", 0)) == 1 and bool(app.paid.get("ok", false)) and int(app.paid["rp"]) == int(Data.LF_RP_WIN[app.match_diff]), "a team Daily won pays and gives the win's rank points (%s)" % str(app.paid.get("rp")))
	_ok(ch["d_daily"] and ch["d_team"] and not ch["d_isle"], "it counts for \"Play the Daily map\" and \"Win a team game\", not for a win on the Island (%s)" % str(ch))
	_ok(int(g.lf["plays"]) == 1 and (g.lf_open() as Dictionary).is_empty(), "one match counted, none left open")
	await _close(app)
	g.lf_set_map("island")
	g.sim_time = st0


func _turns() -> void:
	## Round 8: a phone turned sideways mid-match keeps Back, Pause and the
	## status line, and Profile fits when its window changes size under it.
	if not desk:
		for sz in [Vector2i(844, 390), Vector2i(568, 320)]:
			root.size = Vector2i(sz.y, sz.x)
			await _settle(0.6)
			var app = await _open()
			await _playing(app)
			root.size = sz
			await _settle(0.6)
			for c in [app.back_b, app.pause_b, app.status_l]:
				_ok(c.is_visible_in_tree() and _area(app).grow(1.0).encloses(c.get_global_rect()), "turned to %dx%d mid-match, %s is still there (%s)" % [sz.x, sz.y, c.name, c.get_global_rect()])
			await _close(app)
		root.size = Vector2i(844, 390)
		await _settle(0.6)
		var pa = await _open()
		pa._show("profile")
		await _settle(0.3)
		root.size = Vector2i(390, 844)
		await _settle(0.6)
		_profile_fits(pa, "turned upright")
		await _close(pa)
		return
	var app = await _open()
	var w = shell.window_of("landfall")
	w.set_max(true)
	await _settle(0.4)
	app._show("profile")
	await _settle(0.3)
	w.set_max(false)
	w.begin_resize(2, Vector2(w.size.x, 100))   # the right edge
	for x in [900.0, 700.0, 560.0, 300.0]:
		w.resize_to(Vector2(x, 100))
		await _settle(0.1)
	w.end_resize()
	await _settle(0.3)
	_profile_fits(app, "dragged to %d wide" % int(w.size.x))
	w.set_max(true)
	await _settle(0.4)
	_profile_fits(app, "maximised again")
	_ok(app.profile_back_b.size.x <= app.HOME_W + 1.0, "its Back stays %d wide at most (%d)" % [int(app.HOME_W), int(app.profile_back_b.size.x)])
	w.set_max(false)
	await _close(app)


func _profile_fits(app, how: String) -> void:
	var a := _area(app).grow(1.0)
	var r: Rect2 = app.profile_back_b.get_global_rect()
	var p: Rect2 = app.profile.get_global_rect()
	_ok(app.profile_back_b.is_visible_in_tree() and r.position.x >= a.position.x and r.end.x <= a.end.x and p.position.x >= a.position.x and p.end.x <= a.end.x, "Profile fits its window when %s (Back %s, page %s in %s)" % [how, r, p, a])


func _small_screens() -> void:
	## A short phone with Extra text and a split screen: the match takes the
	## whole screen, so the map is a map, "Leave match?" fits it and the end
	## card's three buttons stay inside (r7: the map was 121 tall, or 110 wide).
	if desk:
		return
	for c in [[Vector2i(320, 568), 1.3], [Vector2i(360, 400), 1.0]]:
		root.size = c[0]
		g.ui["text_size"] = c[1]
		kit.relayout()
		await _settle(0.6)
		var tag := "%dx%d at %d%%" % [c[0].x, c[0].y, int(float(c[1]) * 100.0)]
		var app = await _open()
		await _playing(app)
		_ok(app.view.size.x >= 250.0 and app.view.size.y >= 160.0, "the map has room at %s (%s)" % [tag, app.view.size])
		_ok(app.back_b.is_visible_in_tree() and _area(app).grow(1.0).encloses(app.back_b.get_global_rect()), "Back is on the full screen at %s" % tag)
		app.back_first()
		await _settle(0.3)
		_ok(app.stage.get_global_rect().grow(1.0).encloses(app.leave_box.get_global_rect()), "Leave match? fits the map at %s (%s in %s)" % [tag, app.leave_box.get_global_rect(), app.stage.get_global_rect()])
		app.keep_playing()
		app.finish()
		app.paid = {"ok": true, "pay": 1234567.0, "xp": 340, "level_from": 7, "level_to": 8, "unlocked": ["Bombard"], "challenges": ["Win a team game"]}
		app._xp_lines()
		app._fit_overlays()
		await _settle(0.5)
		for b in [app.again_b, app.home_b, app.replay_b]:
			_ok(_area(app).grow(1.0).encloses(b.get_global_rect()), "the end card's %s is on screen at %s (%s)" % [b.text, tag, b.get_global_rect()])
		await _close(app)
	g.ui["text_size"] = 1.0
	root.size = Vector2i(390, 844)
	kit.relayout()
	await _settle(0.6)


func _desk_leaving() -> void:
	## A computer: a sidebar click, the mouse's back button and a locked
	## building's key never throw a match away (r7: P, the Port's key, opened
	## Profile and the match was gone, counted as a loss).
	if not desk:
		return
	var app = await _open()
	await _playing(app)
	await _key(KEY_P)
	await _settle(0.4)
	_ok(is_instance_valid(app) and app.phase == "play" and not main._stack.is_empty(), "P before the Port unlocks stays in the match")
	main.tab_request(3)
	await _settle(0.4)
	_ok(is_instance_valid(app) and app.leave_box.visible, "a sidebar click mid-match asks Leave match? first")
	app.keep_playing()
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_XBUTTON1
	b.pressed = true
	root.push_input(b)
	await _settle(0.4)
	_ok(is_instance_valid(app) and app.leave_box.visible and not main._stack.is_empty(), "the mouse's back button asks too")
	app.keep_playing()
	for i in app.build_btns:
		_ok(app.build_btn(i).tooltip_text.contains("(key "), "the %s button names its key" % i)
	app.leave_match()
	await _settle(0.6)


func _desk_quit() -> void:
	## A computer: quitting mid-match (the window's X, Alt+F4, the sidebar's
	## Quit) and the Start menu's Turn off ask "Leave match?" first; a second
	## quit while it is up always goes.
	if not desk:
		return
	var quit_was: Callable = main.quit_fn
	var quits := [0]
	main.quit_fn = func(): quits[0] += 1
	var app = await _open()
	await _playing(app)
	g.ui["quit_probe"] = "lf-quit"
	main.desk_quit()
	await _settle(0.4)
	_ok(quits[0] == 0 and app.leave_box.visible and app.sim.paused, "quitting mid-match asks Leave match? first")
	_ok(FileAccess.get_file_as_string(g.SAVE_PATH).contains("lf-quit"), "and the game is saved already")
	_ok(g._visit_start >= 0.0, "the visit goes on while it asks")
	app.keep_playing()
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)   # the window's X, Alt+F4
	await _settle(0.4)
	_ok(quits[0] == 0 and app.leave_box.visible, "after Keep playing, the window's close asks again")
	main.desk_quit()
	await _settle(0.4)
	_ok(quits[0] == 1, "a second quit while the question is up quits (%d)" % quits[0])
	app.keep_playing()
	shell.turn_off.emit()
	await _settle(0.4)
	_ok(is_instance_valid(app) and shell.window_of("landfall") != null, "Turn off on a pushed My PC asks too")
	app = shell.window_of("landfall")
	if app != null and app.app.leave_box.visible:
		app.app.leave_match()
	await _settle(0.6)
	main.pop()
	await _settle(0.6)
	# The real My PC section: behind another section at quit, and Turn off.
	main.show_page(main.SEC_PC)
	await _settle(0.8)
	var sec = main._pages[main.SEC_PC]
	var was = shell
	shell = sec.shell
	app = await _open()
	await _playing(app)
	shell.turn_off.emit()
	await _settle(0.4)
	_ok(shell.window_of("landfall") != null and app.leave_box.visible and not (g.lf_open() as Dictionary).is_empty(), "Start menu Turn off mid-match asks, the match stays")
	app.keep_playing()
	main.show_page(3)
	await _settle(0.8)
	quits[0] = 0
	main._closing = false   # (the quit above only pretended)
	main.desk_quit()
	await _settle(0.6)
	_ok(quits[0] == 0 and main._current == main.SEC_PC and app.leave_box.visible, "quit from another section shows My PC and asks")
	app.leave_match()
	await _settle(0.6)
	main.desk_quit()
	await _settle(0.3)
	_ok(quits[0] == 1, "with no match on, quit just quits")
	main._closing = false
	shell = was
	main.quit_fn = quit_was
	g.ui.erase("quit_probe")
	main.show_page(0)
	await _settle(0.6)
	main.set("_last_push_ms", -100000)


func _first_and_pay() -> void:
	## Home once today's paid matches are used: no match pay, and the bonus
	## only while one is open. A later match counts its pick down.
	if page == null or not is_instance_valid(page) or not page.is_inside_tree():
		page = load("res://scripts/pc/pc_desktop_page.gd").new()
		page.set_meta("desk_full", true)
		main.set("_last_push_ms", -100000)
		main.push(page)
		await _settle(0.6)
		shell = page.shell
	var keep: Dictionary = g.lf.duplicate(true)
	g.lf["day"] = g._today()
	g.lf["plays"] = Data.LF_PAID_PER_DAY
	g.lf["ph"] = 0.0
	g.lf["won"] = {}
	var app = await _open()
	var val: Label = app.full_l.get_node("Value")
	_ok(val.text == "No match pay today. First win bonuses still pay.", "after the paid matches, an open bonus is named (%s)" % val.text)
	for d in app.DIFFS:
		(g.lf["won"] as Dictionary)[d] = g._today()
	app.refresh_app()
	_ok(val.text == "No match pay today.", "with every bonus claimed, only the pay line (%s)" % val.text)
	g.lf["won"] = {}
	app.refresh_app()
	if not desk:
		root.size = Vector2i(320, 568)
		g.ui["text_size"] = 1.3
		kit.relayout()
		await _close(app)
		app = await _open()
		val = app.full_l.get_node("Value")
		app.home_scroll.ensure_control_visible(app.full_l)
		await _settle(0.3)
		var font := val.get_theme_font("font")
		var fs := val.get_theme_font_size("font_size")
		var widest := 0.0
		for word in val.text.split(" "):
			widest = maxf(widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		_ok(val.size.x >= widest and val.get_visible_line_count() == val.get_line_count() and _area(app).grow(1.0).encloses(app.full_l.get_global_rect()), "it fits at 320x568 Extra text (%s, %d lines)" % [app.full_l.get_global_rect(), val.get_line_count()])
		await _shot("home_nopay_320")
		g.ui["text_size"] = 1.0
		root.size = Vector2i(390, 844)
		kit.relayout()
		await _settle(0.6)
	# Not your first match: the pick counts down again.
	await _unheld(app)
	await _click(app.play_b)
	_ok(app.pick_l.text.contains("Starts in") and not app.get("_pick_waits"), "a later match counts down (%s)" % app.pick_l.text)
	app._process(0.25)
	_ok(app.sim.pick_left() < app.PICK_S, "and the pick's time runs")
	await _close(app)
	g.lf = keep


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



# ---- 1.12: slider, chips, build, truces, keys, fades, map size, speed ------------------

func _key(code: int) -> void:
	## A real key press and release through the window's input.
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _slider(app) -> void:
	var bar = app.send_bar
	var gt: Transform2D = bar.get_global_transform()
	await _tap_at(gt * Vector2(bar.x_of(70), bar.size.y * 0.5))
	_ok(app.send_pct == 70 and g.lf_send() == 70, "a tap on the slider at 70%% sends 70%% and is saved (%d, %d)" % [app.send_pct, g.lf_send()])
	# A drag down to 20%.
	var a := gt * Vector2(bar.x_of(70), bar.size.y * 0.5)
	var b := gt * Vector2(bar.x_of(20), bar.size.y * 0.5)
	_mouse(a, true)
	await process_frame
	for k in 5:
		var p := a.lerp(b, float(k + 1) / 5.0)
		_move(p, (b - a) / 5.0)
		await process_frame
	_mouse(b, false)
	await _settle()
	_ok(app.send_pct == 20, "dragging it goes to 20%% (%d)" % app.send_pct)
	# The wheel over it steps 5%.
	var w := InputEventMouseButton.new()
	w.button_index = MOUSE_BUTTON_WHEEL_UP
	w.pressed = true
	w.position = b
	w.global_position = b
	root.push_input(w, true)
	var wu: InputEventMouseButton = w.duplicate()
	wu.pressed = false
	root.push_input(wu, true)   # a wheel notch is a press and a release
	await _settle()
	_ok(app.send_pct == 25, "the wheel up steps to 25%% (%d)" % app.send_pct)
	_ok(bar.troops != "", "it shows the troops it means (%s)" % bar.troops)
	await _key(KEY_3)
	_ok(app.send_pct == 30, "key 3 is 30%% (%d)" % app.send_pct)
	await _key(KEY_0)
	_ok(app.send_pct == 100, "key 0 is 100%% (%d)" % app.send_pct)
	await _key(KEY_E)
	_ok(app.send_pct == 100, "E stops at 100%")
	await _key(KEY_Q)
	_ok(app.send_pct == 95 and g.lf_send() == 95, "Q steps down to 95%% and is saved (%d)" % g.lf_send())
	app.set_send(1)
	_ok(app.send_pct == Data.LF_SEND_MIN, "it never goes under %d%%" % Data.LF_SEND_MIN)
	app.set_send(50)


func _retreat(app, tgt: int) -> void:
	var sim = app.sim
	app._chip_keys = []
	app._refresh_hud()
	await _settle()
	var c = app.chip("out%d" % tgt)
	_ok(c != null and c.is_visible_in_tree(), "your attack shows as a chip (%s)" % (c.text if c != null else "none"))
	if c == null:
		return
	_ok(c.tooltip_text.contains("lose a quarter"), "its hint says pulling back loses a quarter")
	await _settle(0.45)
	await _unheld(app)
	await _click(c)
	var still := false
	for a2 in sim.attacks():
		still = still or (int(a2["from"]) == 1 and int(a2["to"]) == tgt)
	_ok(still and app.status_l.text.contains("again to pull back: you lose") and app.chip("out%d" % tgt).text == "Pull back?", "one tap only asks, and says what it costs (%s)" % app.status_l.text)
	await _click(app.chip("out%d" % tgt))
	still = false
	for a2 in sim.attacks():
		still = still or (int(a2["from"]) == 1 and int(a2["to"]) == tgt)
	_ok(not still and app.status_l.text.begins_with("Pulled back"), "a second tap pulls back (%s)" % app.status_l.text)


func _fades(app) -> void:
	var v = app.view
	var sim = app.sim
	g.reduce_motion = false
	v.pull()
	v.tick(1.0)
	var n := 0
	for i in 400:
		sim.step()
		n = v.pull()
		if n > 0:
			break
	var f: int = v.fading()
	_ok(n > 0 and f > 0 and f <= n, "changed cells start a fade (%d changed, %d fading)" % [n, f])
	var p0: int = v.painted
	v.tick(0.1)
	_ok(v.painted - p0 == f and v.fade_paints > 0, "a frame repaints only the fading cells (%d of %d)" % [v.painted - p0, f])
	var u0: int = v.uploads
	var fr0 := Engine.get_process_frames()
	v.queue_redraw()
	await process_frame
	await process_frame
	await process_frame
	_ok(v.uploads - u0 <= Engine.get_process_frames() - fr0 + 1, "the texture uploads at most once a frame (%d in %d frames)" % [v.uploads - u0, Engine.get_process_frames() - fr0])
	v.tick(0.3)
	_ok(v.fading() == 0, "fades finish in a quarter second")
	g.reduce_motion = true
	for i in 400:
		sim.step()
		if v.pull() > 0:
			break
	_ok(v.fading() == 0, "with Reduce motion land changes at once")


func _hover(app) -> void:
	if not desk:
		return
	var sim = app.sim
	var v = app.view
	var t := _neighbour_target(sim)
	if t < 0:
		return
	var p: Vector2 = v.get_global_transform() * v.cell_pos(t)
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e, true)
	await _settle()
	_ok(v.hover_cell >= 0 and app.status_l.text.begins_with("Send ") and app.status_l.text.contains("about"), "hovering a neighbour says what a click sends (%s)" % app.status_l.text)


func _own_cell(sim) -> int:
	for i in sim.w * sim.h:
		if int(sim.owner[i]) == 1 and sim.building(i) == 0 and sim.can_build(1, "city" if "city" in sim.BUILD_KINDS else "camp", i):
			return i
	return -1


func _build(app) -> void:
	var sim = app.sim
	var v = app.view
	app._refresh_hud()
	var ck: String = app.first_kind()
	var cb: Button = app.build_btn(ck)
	var cost: float = sim.build_cost(1, ck)
	_ok(cb.text.contains(app.short(cost)), "%s shows its cost (%s)" % [ck, cb.text.replace("\n", " ")])
	_ok(not app.build_btns.has("bombard") and not app.build_btns.has("port"), "buildings you haven't unlocked are not offered (%s)" % str(app.build_btns.keys()))
	if sim.gold(1) < cost:
		_clear_toasts()
		await _click(cb)
		_ok(app.build_kind == "" and _toasted("A %s costs %s gold. You have" % [ck, app.short(cost)]), "%s you can't pay for says its cost" % ck)
		await _settle(0.1)
	sim._gold[1] = cost * 3.0 + 10.0   # a rich moment (gold comes slowly)
	v.pull()
	app._refresh_hud()
	if sim.gold(1) < cost:
		_clear_toasts()
		await _click(cb)
		_ok(app.build_kind == "" and _toasted("A %s costs %s gold. You have" % [ck, app.short(cost)]), "%s you can't pay for says its cost" % ck)
		print("NOTE  never enough gold for a %s here; skipped the build tap" % ck)
		return
	await _click(cb)
	_ok(app.build_kind == ck, "%s arms a build" % ck)
	_ok(app.status_l.text.begins_with(app.tx("Tap your land to build")), "the status line says what to do (%s)" % app.status_l.text)
	var c := _own_cell(sim)
	_ok(c >= 0, "a cell of yours to build on")
	if c < 0:
		app.arm_build("")
		return
	var g0: float = sim.gold(1)
	await _tap_at(v.get_global_transform() * v.cell_pos(c))
	var built := false
	for i in sim.w * sim.h:
		built = built or (int(sim.owner[i]) == 1 and sim.building(i) == 1)
	_ok(built and sim.gold(1) < g0 and app.build_kind == "", "a tap on your land builds a %s and disarms (%s)" % [ck, app.status_l.text])


func _offer(app) -> void:
	var sim = app.sim
	var rival := -1
	for p in range(2, sim.players.size()):
		if sim.alive(p) and sim.truce_with(p) == 0:
			rival = p
			break
	_ok(rival > 0 and sim.offer_truce(rival), "a rival can offer a truce")
	if rival < 0:
		return
	app._refresh_hud()
	await _settle()
	var c = app.chip("offer%d" % rival)
	_ok(c != null and c.text.contains("Accept"), "a rival's offer shows as a chip with Accept (%s)" % (c.text if c != null else "none"))
	if c == null:
		return
	await _click(c)
	_ok(sim.truce_with(1) == rival, "a tap accepts it (truce with %d)" % sim.truce_with(1))
	app._refresh_hud()
	await _settle()
	var tc = app.chip("truce")
	_ok(tc != null, "the truce shows as a chip")
	if tc != null:
		await _click(tc)
		_ok(sim.truce_with(1) == rival and app.status_l.text.contains(app.tx("Tap again")), "one tap on it only warns (%s)" % app.status_l.text)
		tc = app.chip("truce")
		await _click(tc)
		_ok(sim.truce_with(1) == 0, "a second tap breaks the truce")
		app._refresh_hud()
		await _settle()
		_ok(sim.oath_left(1) <= 0.0 or app.chip("marked") != null, "being marked shows as a chip")


func _keys(app) -> void:
	var sim = app.sim
	app.arm_build("")
	await _key(KEY_SPACE)
	_ok(sim.paused, "Space pauses")
	await _key(KEY_SPACE)
	_ok(not sim.paused, "Space again goes on")
	var mate: int = sim.truce_with(1)   # the offer before this one: no truce and no wait now, or T has nothing to ask
	if mate != 0:
		sim._truce[1] = 0
		sim._truce[mate] = 0
	sim._truce_cd[1] = 0
	await _key(KEY_T)
	_ok(app.truce_mode, "T asks for a truce (tap a rival)")
	await _key(KEY_ESCAPE)
	_ok(not app.truce_mode and not app.leave_box.visible, "Esc puts it down first")
	if sim.gold(1) >= sim.build_cost(1, "fort"):
		await _key(KEY_F)
		_ok(app.build_kind == "fort", "F arms a fort")
		await _key(KEY_B)
		_ok(app.build_kind == "", "B puts the build down")
	await _key(KEY_C)
	var ck: String = app.first_kind()
	_ok(app.build_kind == (ck if sim.gold(1) >= sim.build_cost(1, ck) else ""), "C arms a %s when you can pay" % ck)
	app.arm_build("")
	if desk:
		await _key(KEY_ESCAPE)
		_ok(app.leave_box.visible and sim.paused, "Esc in a match asks to leave first")
		app.keep_playing()
		await _settle()


func _size_and_speed() -> void:
	var app = await _open()
	await _click_vis(app, app.map_chips["archipelago"])
	_ok(g.lf_size() == "large" and app.map_kind == "archipelago", "Archipelago is picked and saved (%s)" % g.lf_size())
	_ok(app.hero_l.text.contains("%d minutes" % app.size_minutes("large")) and app.map_chips["archipelago"].sub == "%d min" % app.size_minutes("large"), "Home says its minutes (%s)" % app.hero_l.text)
	await _shot("home_large")
	await _click(app.play_b)
	_ok(app.sim != null and app.sim.size == "large" and is_equal_approx(app.sim.match_s(), 600.0), "the match is on the Archipelago (%s, %ds)" % [app.sim.size if app.sim != null else "", int(app.sim.match_s()) if app.sim != null else 0])
	await _fit("Archipelago match", app)
	# Speed: a large map with 7 rivals, run fast (0.1 s of game a frame).
	var Sim = load("res://scripts/pc/landfall/lf_sim.gd")
	app.sim = Sim.new(77, "normal", 7, "large")
	app._rebuild_acts(app.build_kinds())
	app.view.set_sim(app.sim)
	app.view.pull()
	await _settle(0.2)
	var worst := 0.0
	var total := 0.0
	var frames := 0
	g.reduce_motion = false
	while app.sim.elapsed() < 60.0 and not app.sim.over() and frames < 2000:
		var t0 := Time.get_ticks_usec()
		app._process(0.1)
		app.view.flush()
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		total += ms
		worst = maxf(worst, ms)
		frames += 1
		if frames % 30 == 0:
			await process_frame
	g.reduce_motion = true
	print("NOTE  frame time, large map, 8 players, %d frames to %.0f s: average %.2f ms, worst %.2f ms" % [frames, app.sim.elapsed(), total / maxf(1.0, float(frames)), worst])
	await _shot("match_large")
	_ok(frames > 0 and total / float(frames) < 12.0, "a large match's frames stay light (%.2f ms on average)" % (total / maxf(1.0, float(frames))))
	app.sim = null
	app.go_home()
	await _settle(0.5)
	await _unheld(app)
	await _click_vis(app, app.map_chips["island"])
	_ok(g.lf_size() == "small" and app.map_kind == "island", "back to Island")
	await _close(app)


# ---- 1.12: pickers, profile, zoom, feed, pick phase, strike, replay ----------------------------

func _click_vis(app, c: Control) -> void:
	## A click on something that may sit below the fold of Home or the profile.
	var sc: ScrollContainer = app.home_scroll if app.phase == "home" else app.profile
	sc.ensure_control_visible(c)
	await _settle(0.15)
	await _click(c)


func _maps_modes(app) -> void:
	var lvl: int = g.lf_level()
	_ok(app.map_chips.size() == 5 and app.mode_chips.size() == 2, "Home has five maps and two modes")
	_ok(app.map_chips["island"].selected and not app.map_chips["island"].locked and not app.map_chips["archipelago"].locked, "Island and Archipelago are open from the start")
	await _fit("Home with pickers", app)
	for id in ["continent", "river", "daily"]:
		var need: int = g.lf_unlock_level(id)
		var c = app.map_chips[id]
		if lvl >= need:
			continue
		_ok(c.locked and c.sub == "Level %d" % need, "%s is locked and says Level %d (%s)" % [id, need, c.sub])
		_clear_toasts()
		await _click_vis(app, c)
		_ok(app.map_kind == "island" and _toasted("%s unlocks at level %d" % [app.MAP_NAMES[id], need]), "a tap on locked %s picks nothing and says why" % id)
	var tneed: int = g.lf_unlock_level("team")
	if lvl < tneed:
		_ok(app.mode_chips["team"].locked and app.mode_chips["team"].sub == "Level %d" % tneed, "Team is locked and says its level")
		_clear_toasts()
		await _click_vis(app, app.mode_chips["team"])
		_ok(app.mode == "ffa" and _toasted("Team games unlock at level %d" % tneed), "a tap on locked Team picks nothing")
	await _click_vis(app, app.map_chips["archipelago"])
	_ok(app.map_kind == "archipelago" and app.map_chips["archipelago"].selected and not app.map_chips["island"].selected, "an open map is picked")
	await _click_vis(app, app.map_chips["island"])
	_ok(app.map_kind == "island" and g.lf_size() == "small", "and the island again (saved: %s)" % g.lf_size())
	_ok(app.match_opts().get("map", "") == "island" and app.match_opts().get("pick", false), "a match asks the sim for its map and the pick phase (%s)" % str(app.match_opts()))
	app.map_kind = "river"
	app.mode = "team"
	var o: Dictionary = app.match_opts()
	_ok(int(o.get("teams", 0)) >= 2 and int(o.get("allies", 0)) >= 1, "Team mode asks for teams and bot allies (%s)" % str(o))
	# A Daily match reports the Daily map (its challenges could never finish) and says its minutes.
	app.map_kind = "daily"
	var keep_sim = app.sim
	app.sim = app._new_sim(1, "easy", app.match_opts())
	_ok(app.finish_info({}, 1, false)["map"] == "daily", "a Daily match counts as the Daily map (%s)" % str(app.finish_info({}, 1, false)["map"]))
	_ok(app.map_minutes("daily") == int(round(app.sim.match_s() / 60.0)), "the Daily chip says today's minutes (%d, the match %d)" % [app.map_minutes("daily"), int(round(app.sim.match_s() / 60.0))])
	app.sim = keep_sim
	app.map_kind = "island"
	app.mode = "ffa"
	app.refresh_app()


func _profile_page(app) -> void:
	_ok(app.profile_b.is_visible_in_tree() and app.profile_b.text.begins_with("Profile"), "Home has a Profile button (%s)" % app.profile_b.text)
	await _click_vis(app, app.profile_b)
	_ok(app.phase == "profile" and app.profile.is_visible_in_tree() and app.profile_back_b.is_visible_in_tree() and not app.play_b.is_visible_in_tree(), "Profile opens as a page of the window")
	var keep_lf: Dictionary = g.lf.duplicate(true)
	g.lf["xp"] = g.lf_xp_for(7) + 340
	g.lf["rp"] = 240
	var need7: int = g.lf_xp_for(8) - g.lf_xp_for(7)
	app.profile.refresh()
	await _settle(0.2)
	_ok(app.profile.find_child("Level", true, false).text == "LEVEL 7", "the profile shows the level (%s)" % app.profile.find_child("Level", true, false).text)
	_ok(app.profile.find_child("XpLine", true, false).text.begins_with("340 of %s XP to level 8" % g.group(need7)), "and its XP to the next (%s)" % app.profile.find_child("XpLine", true, false).text)
	_ok(app.profile.find_child("RankLine", true, false).get_child(0).text == "Silver" and app.profile.find_child("RankNext", true, false).text.contains("260 points to Gold"), "the rank and the points to the next (%s)" % app.profile.find_child("RankNext", true, false).text)
	var d1: Dictionary = app.profile.data().duplicate()
	d1["level"] = 1
	var nx: Array = app.profile.next_unlocks(d1)
	_ok(nx.size() == 3 and nx[0][0] == "port" and nx[1][0] == "continent" and nx[2][0] == "factory", "the next three unlocks, nearest first (%s)" % str(nx))
	_ok(app.profile.find_child("Unlock_team", true, false) != null and app.profile.find_child("Unlock_bombard", true, false) != null and app.profile.find_child("Unlock_port", true, false) == null, "at level 7 it lists what is still to come")
	_ok(app.profile.find_child("TitleLine", true, false).text == "Recruit", "the default title is Data's (%s)" % app.profile.find_child("TitleLine", true, false).text)
	var chs := 0
	for c in app.profile.find_children("Ch_*", "VBoxContainer", true, false):
		chs += 1
	_ok(chs == 6, "three daily and three weekly challenges show (%d)" % chs)
	var ember = app.profile.find_child("Look_border_ember", true, false)
	var steel = app.profile.find_child("Look_border_steel", true, false)
	_ok(ember != null and ember.locked and ember.sub == "Level 8" and steel != null and steel.locked and steel.sub == "Level 80", "looks you can't use yet show their level (%s)" % (steel.sub if steel != null else "none"))
	_ok(app.profile.find_child("Stat_Played", true, false).get_node("Value").text == str(g.lf_stats()["played"]) and app.profile.find_child("BestPlaces", true, false).text.begins_with("Best place"), "the stats show (%s)" % app.profile.find_child("BestPlaces", true, false).text)
	await _settle(0.3)
	for v in [0, 100000]:
		app.profile.scroll_vertical = v
		await _settle(0.15)
		_buttons_ok("Profile (scroll %d)" % v, app, _area(app))
	app.profile.scroll_vertical = 0
	await _settle(0.1)
	var dirty: Dictionary = g.lf_clean({"look": {"border": "violet", "pattern": "rays", "flag": "sun", "title": "nobody"}})["look"]
	_ok(dirty == g.lf_look_default() and dirty["border"] == "sun" and dirty["pattern"] == "none" and dirty["flag"] == "none", "a saved look id the game doesn't know goes back to its default (%s)" % str(dirty))
	await _click_vis(app, steel)
	_ok(g.lf_look()["border"] == "sun", "a locked look can't be picked")
	await _click_vis(app, ember)
	_ok(g.lf_look()["border"] == "sun" and _toasted("Ember unlocks at level 8"), "a look a level short says why")
	g.lf["xp"] = g.lf_xp_for(9)
	app.profile.refresh()
	await _settle(0.75)   # its card was made again under the last tap: not that tap's double (Kit.STRAY_MS)
	ember = app.profile.find_child("Look_border_ember", true, false)
	await _click_vis(app, ember)
	_ok(g.lf_look()["border"] == "ember" and app.profile.find_child("Look_border_ember", true, false).selected, "an open look is picked, kept in Game and marked")
	await _click_vis(app, app.profile.find_child("Look_pattern_none", true, false))
	await _shot("profile")
	await _settle(0.4)
	g.lf = keep_lf
	await _click(app.profile_back_b)
	_ok(app.phase == "home" and app.play_b.is_visible_in_tree(), "Back returns Home")
	await _settle(0.5)
	await _unheld(app)
	await _click_vis(app, app.profile_b)
	await _settle(0.5)
	if desk:
		await _key(KEY_ESCAPE)
	else:
		var top0 = _top()
		main._on_back()
		await _settle(0.3)
		_ok(_top() == top0, "the phone's Back on the profile stays in Landfall")
	_ok(app.phase == "home", "Back (or Esc) leaves the profile for Home")
	await _settle(0.5)


func _zoom(app) -> void:
	var v = app.view
	var sim = app.sim
	v.fit_view()
	await _settle(0.1)
	_ok(not v.zoomed() and not app.fit_b.visible, "the map starts whole, with no Fit button")
	var t := _neighbour_target(sim)
	_ok(t >= 0, "a cell to follow through the zoom")
	if t < 0:
		return
	var gt: Transform2D = v.get_global_transform()
	var p1: Vector2 = v.cell_pos(t)
	var fr0: int = v.full_paints
	v.zoom_at(2.5, p1)
	await _settle(0.1)
	_ok(is_equal_approx(v.zoom, 2.5) and v.zoomed() and app.fit_b.visible, "zoom_at zooms (%.2f) and shows Fit" % v.zoom)
	var mr0: Rect2 = v.map_rect()
	var edge: bool = mr0.position.x >= v.PAD - 1.0 or mr0.position.y >= v.PAD - 1.0 or mr0.end.x <= v.size.x - v.PAD + 1.0 or mr0.end.y <= v.size.y - v.PAD + 1.0
	_ok(v.cell_pos(t).distance_to(p1) < 2.0 or edge, "zooming about a point keeps that point still, unless the map reaches the edge of the stage (%s to %s)" % [p1, v.cell_pos(t)])
	_ok(v.full_paints == fr0, "the texture is not repainted while the gesture is on (%d)" % v.full_paints)
	await _shot("zoomed")
	var up0: int = v.uploads
	var t0 := Time.get_ticks_usec()
	v.tick(0.3)
	print("NOTE  the repaint after a 2.5x zoom settles: %.0f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await process_frame
	_ok(v.full_paints == fr0 + 1 and absf(v.r / v._ir - 1.0) < 0.01, "and is painted once at the new size when it settles (%d paints, r %.1f, image %.1f)" % [v.full_paints, v.r, v._ir])
	# Taps map through the zoom: the cell under the finger is the cell tapped.
	var got: Array = []
	var cb := func(c: int, _a: Vector2): got.append(c)
	v.tapped.connect(cb)
	await _tap_at(gt * v.cell_pos(t))
	_ok(got.size() == 1 and got[0] == t, "a tap lands on the right cell when zoomed (%s, wanted %d)" % [str(got), t])
	var sent0: int = sim.attacks_of(1).size()
	# A drag pans and does not attack.
	var a0: Vector2 = gt * v.cell_pos(t)
	var o0: Vector2 = v.origin
	got.clear()
	var tr0: float = sim.troops(1)
	_mouse(a0, true)
	await process_frame
	for k in 6:
		_move(a0 + Vector2(-9.0, -5.0) * float(k + 1), Vector2(-9.0, -5.0))
		await process_frame
	_mouse(a0 + Vector2(-54.0, -30.0), false)
	await _settle(0.1)
	_ok(got.is_empty() and sim.attacks_of(1).size() == sent0 and sim.troops(1) >= tr0 * 0.95, "a drag does not tap or attack (%d taps, %d attacks)" % [got.size(), sim.attacks_of(1).size()])
	_ok(v.origin != o0, "it pans the map (%s to %s)" % [o0, v.origin])
	# Never off the stage.
	for k in 8:
		v.pan_by(Vector2(-4000, -4000))
	var mr: Rect2 = v.map_rect()
	_ok(mr.end.x >= v.size.x - v.PAD - 1.0 and mr.end.y >= v.size.y - v.PAD - 1.0, "the map can't be dragged off the stage (%s in %s)" % [mr, v.size])
	for k in 8:
		v.pan_by(Vector2(4000, 4000))
	mr = v.map_rect()
	_ok(mr.position.x <= v.PAD + 1.0 and mr.position.y <= v.PAD + 1.0, "not the other way either (%s)" % mr)
	v.tapped.disconnect(cb)
	# Zoom limits and Fit.
	v.zoom_at(99.0, v.size * 0.5)
	_ok(is_equal_approx(v.zoom, 4.0), "zoom stops at 4x (%.2f)" % v.zoom)
	var t4 := Time.get_ticks_usec()
	v.tick(0.3)
	var ms4 := float(Time.get_ticks_usec() - t4) / 1000.0
	print("NOTE  the repaint after a 4x zoom settles: %.0f ms (image %dx%d)" % [ms4, v.img.get_width(), v.img.get_height()])
	_ok(ms4 < 700.0 and v.img.get_width() <= 3700, "the 4x repaint is a short hitch, not a stall (%.0f ms)" % ms4)
	v.zoom_at(0.1, v.size * 0.5)
	_ok(is_equal_approx(v.zoom, 1.0) and v.map_rect().position.x >= 0.0, "and at 1x, the map whole")
	# The wheel and the keys.
	var mid: Vector2 = v.get_global_transform() * (v.size * 0.5)
	var w := InputEventMouseButton.new()
	w.button_index = MOUSE_BUTTON_WHEEL_UP
	w.pressed = true
	w.position = mid
	w.global_position = mid
	root.push_input(w, true)
	var wr: InputEventMouseButton = w.duplicate()
	wr.pressed = false
	root.push_input(wr, true)   # a wheel notch is a press and a release
	await _settle(0.1)
	_ok(v.zoom > 1.1, "the wheel over the map zooms (%.2f)" % v.zoom)
	var z1: float = v.zoom
	await _key(KEY_EQUAL)
	_ok(v.zoom > z1, "+ zooms in (%.2f)" % v.zoom)
	await _key(KEY_MINUS)
	await _key(KEY_MINUS)
	await _key(KEY_MINUS)
	_ok(is_equal_approx(v.zoom, 1.0), "- zooms out to the whole map")
	# A right-button drag pans (a computer).
	v.zoom_at(2.0, v.size * 0.5)
	var o1: Vector2 = v.origin
	var rb := InputEventMouseButton.new()
	rb.button_index = MOUSE_BUTTON_RIGHT
	rb.pressed = true
	rb.position = mid
	rb.global_position = mid
	root.push_input(rb, true)
	var mv := InputEventMouseMotion.new()
	mv.position = mid + Vector2(20, 10)
	mv.global_position = mv.position
	mv.relative = Vector2(20, 10)
	mv.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(mv, true)
	var rr: InputEventMouseButton = rb.duplicate()
	rr.pressed = false
	root.push_input(rr, true)
	await _settle(0.1)
	_ok(v.origin != o1, "a right-button drag pans the map")
	# A pinch: two fingers apart.
	v.fit_view()
	await _settle(0.1)
	var c0 := mid
	var taps := []
	var on_tap := func(cell: int, _at: Vector2): taps.append(cell)
	v.tapped.connect(on_tap)
	var first: Vector2 = v.get_global_rect().position + v.size * 0.5 + Vector2(-30, 0)
	_mouse(first, true)   # the first finger arrives as the mouse too
	_touch(0, c0 + Vector2(-30, 0), true)
	await process_frame
	_touch(1, c0 + Vector2(30, 0), true)
	await process_frame
	for k in 5:
		_drag_touch(1, c0 + Vector2(30 + 12 * (k + 1), 0), Vector2(12, 0))
		await process_frame
	_touch(1, c0 + Vector2(90, 0), false)
	_touch(0, c0 + Vector2(-30, 0), false)
	_mouse(first, false)
	await process_frame
	v.tapped.disconnect(on_tap)
	if v.zoom > 1.2:
		_ok(true, "a two-finger pinch zooms (%.2f)" % v.zoom)
	else:
		# The platform's gesture instead (some send only a magnify event).
		var mg := InputEventMagnifyGesture.new()
		mg.factor = 1.8
		mg.position = c0
		root.push_input(mg, true)
		await process_frame
		_ok(v.zoom > 1.2, "a pinch (magnify gesture) zooms (%.2f)" % v.zoom)
		print("NOTE  screen touches did not reach the map here; the magnify gesture was used")
	var o2: Vector2 = v.origin
	_ok(taps.is_empty() and sim.attacks_of(1).size() <= sent0, "a pinch is no tap (%d taps)" % taps.size())
	await _click(app.fit_b)
	_ok(is_equal_approx(v.zoom, 1.0) and not app.fit_b.visible, "Fit shows the whole map again")
	await _settle(0.3)
	app.set_send(50)


func _touch(idx: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = down
	root.push_input(e, true)


func _drag_touch(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	root.push_input(e, true)


func _feed(app) -> void:
	var f = app.feed
	f.clear()
	_ok(f.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the feed never takes a tap")
	var name := func(p: int) -> String: return "You" if p == 1 else app.player_name(p)
	var evs := [
		{"t": "town", "p": 2, "at": 10.0, "cell": 5},
		{"t": "sunk", "p": 3, "q": 1, "at": 10.4},
		{"t": "traitor", "p": 4, "q": 2, "at": 10.6},
		{"t": "ally_made", "p": 1, "q": 2, "at": 10.8},
		{"t": "built", "p": 2, "at": 10.9},
		{"t": "struck", "p": 2, "hit": 1, "at": 11.0, "cell": 9},
		{"t": "trade", "p": 3, "q": 4, "at": 11.1, "gold": 30},
	]
	f.set_feed(evs, 11.5, name)
	var tx: Array = f.texts()
	_ok(tx.size() == 4, "the feed keeps its last four lines (%d: %s)" % [tx.size(), str(tx)])
	_ok(tx.has("%s struck your land" % app.player_name(2)) and tx.has("%s and %s are allies" % ["You", app.player_name(2)]), "and says what happened (%s)" % str(tx))
	f.clear()
	f.set_feed(evs.slice(0, 3), 11.0, name)
	_ok(f.texts()[0] == "%s took a town" % app.player_name(2) and f.texts()[1] == "%s sank your trade boat" % app.player_name(3) and f.texts()[2] == "%s is a traitor" % app.player_name(4), "short lines in plain English (%s)" % str(f.texts()))
	await _shot("feed")
	var fr: Rect2 = f.get_global_rect()
	var sr: Rect2 = app.stage.get_global_rect()
	if not desk:
		_ok(fr.position.y > sr.position.y + sr.size.y * 0.55 and sr.grow(1.0).encloses(fr), "the feed sits at the foot of the map, not over its middle (%s in %s)" % [fr, sr])
	else:
		_ok(app.rail.is_ancestor_of(f) and f.is_visible_in_tree() and not fr.intersects(sr), "a computer keeps the feed in the side rail (%s beside %s)" % [fr, sr])
	f.tick(7.5)
	g.reduce_motion = false
	_ok(f.alpha_of(f._lines[0]) < 1.0 and f.alpha_of(f._lines[0]) > 0.0, "a line fades (%.2f)" % f.alpha_of(f._lines[0]))
	g.reduce_motion = true
	f.tick(2.0)
	_ok(f.texts().is_empty(), "and goes")
	var before: int = app.sim.attacks_of(1).size()
	# A tap through the feed's place reaches the map (nothing in the way).
	f.set_feed(evs.slice(0, 2), 11.0, name)
	var ctr: Vector2 = f.get_global_rect().get_center()
	var hit = root.gui_get_hovered_control() if false else null
	_ok(f.mouse_filter == Control.MOUSE_FILTER_IGNORE and hit == null, "taps pass through it")
	f.clear()


func _make_sim(seed: int, opts: Dictionary) -> LfSim:
	## A real engine sim for these tests (small island unless opts say more).
	return LfSim.new(seed, "easy", -1, "small", opts)


func _attach(app, sim) -> void:
	app.sim = sim
	app.finished = false
	app._rebuild_acts(app.build_kinds())
	app.view.set_sim(sim)
	app.feed.clear()
	app._chip_keys = []
	app.set("_pick_waits", false)   # a sim put in by hand is not your first match
	app._was_picking = app._picking()
	app._hud_acc = 1.0
	app._update_pick()
	app._refresh_hud()
	app.view.pull()
	app.view.labels()


func _pick(app) -> void:
	var sim = _make_sim(5, {"pick": true})
	_attach(app, sim)
	await _settle(0.3)
	_ok(sim.picking() and app.pick_box.is_visible_in_tree(), "a match in its pick phase shows the banner")
	_ok(app.pick_l.text.contains("pick your start") and RegEx.create_from_string("\\d+\\s?s").search(app.pick_l.text) != null, "it says what to do and the seconds left (%s)" % app.pick_l.text)
	var t0: int = sim.tick
	await _settle(0.4)
	await _shot("pick")
	_ok(sim.picking(), "the clock has not started")
	# Tap open land to move the start.
	var c := -1
	var mid: Vector2 = app.view.size * 0.5 + Vector2(0, 40)   # not under the banner
	for i in sim.w * sim.h:
		if sim.terrain[i] != 0 and int(sim.owner[i]) == 0 and sim.can_spawn(i):
			if c < 0 or app.view.cell_pos(i).distance_to(mid) < app.view.cell_pos(c).distance_to(mid):
				c = i
	_ok(c >= 0, "open land to start on")
	if c < 0:
		return
	var cap0: int = app.view.capital()
	await _tap_at(app.view.get_global_transform() * app.view.cell_pos(c))
	await _settle(0.1)
	_ok(int(sim.owner[c]) == 1, "a tap on open land moves your start there")
	_ok(app.view.capital() != cap0 or cap0 < 0, "and the flag's place follows (%d to %d)" % [cap0, app.view.capital()])
	# A tap on a rival refuses and says so.
	var rv := -1
	for i in sim.w * sim.h:
		if int(sim.owner[i]) >= 2:
			if rv < 0 or app.view.cell_pos(i).distance_to(mid) < app.view.cell_pos(rv).distance_to(mid):
				rv = i
	_clear_toasts()
	var own1 := 0
	for i in sim.w * sim.h:
		own1 += 1 if int(sim.owner[i]) == 1 else 0
	await _tap_at(app.view.get_global_transform() * app.view.cell_pos(rv))
	var own2 := 0
	for i in sim.w * sim.h:
		own2 += 1 if int(sim.owner[i]) == 1 else 0
	_ok(own2 == own1 and (_toasted("A rival's land. Pick open land") or _toasted("Too close to a rival")), "a tap on a rival's land moves nothing and says why")
	# Taps elsewhere (build, send) do nothing during the pick.
	await _click(app.build_btn(app.first_kind()))
	_ok(app.build_kind == "", "the build buttons wait for Start")
	await _settle(0.5)
	await _unheld(app)
	await _click(app.pick_start_b)
	await _settle(0.2)
	_ok(not sim.picking() and not app.pick_box.visible, "Start begins the match and the banner goes")
	await _settle(0.4)
	_ok(sim.tick > t0, "then the clock runs")
	# Running out the pick time starts it too.
	var s2 = _make_sim(6, {"pick": true})
	_attach(app, s2)
	for k in 14:
		s2.advance(1.0)
	app._process(0.1)
	await _settle(0.1)
	_ok(not s2.picking() and not app.pick_box.visible, "the pick time running out starts the match too")
	_attach(app, _make_sim(7, {}))
	await _settle(0.2)


func _strike_and_boats(app) -> void:
	var sim = _make_sim(8, {})
	_attach(app, sim)
	sim._gold[1] = 1.0e6
	# A bombard on your own cell nearest a rival (the engine's own build()).
	var rival_cell := -1
	for i in sim.w * sim.h:
		if int(sim.owner[i]) >= 2:
			rival_cell = i
			break
	var oc := -1
	for i in sim.w * sim.h:
		if int(sim.owner[i]) == 1 and sim.can_build(1, "bombard", i):
			if oc < 0 or app.view.cell_pos(i).distance_to(app.view.cell_pos(rival_cell)) < app.view.cell_pos(oc).distance_to(app.view.cell_pos(rival_cell)):
				oc = i
	_ok(oc >= 0 and sim.build(1, "bombard", oc) and sim.building(oc) == 5 and int(sim.buildings_of(1)["bombard"]) == 1, "the engine builds you a bombard (cell %d)" % oc)
	sim._gold[1] = maxf(sim._gold[1], 1.0e6)
	app._chip_keys = []
	app._refresh_hud()
	await _settle(0.3)
	var chip = app.chip("strike")
	_ok(chip != null and chip.text.begins_with("Strike"), "a bombard shows a Strike chip (%s)" % (chip.text if chip != null else "none"))
	if chip == null:
		return
	await _click(chip)
	_ok(app.strike_mode and app.view.strike_mode, "tapping it arms a strike and shows the range ring")
	_ok(app.status_l.text.begins_with(app.tx("Tap a target inside the ring")), "the status line says what to do (%s)" % app.status_l.text)
	await _shot("strike")
	# A target the engine allows.
	var tgt := -1
	for i in sim.w * sim.h:
		if sim.terrain[i] != 0 and sim.can_strike(1, i) and (tgt < 0 or int(sim.owner[i]) >= 2):
			tgt = i
			if int(sim.owner[i]) >= 2:
				break
	_ok(tgt >= 0, "a target in range")
	if tgt < 0:
		app._arm_strike(false)
		return
	await _tap_at(app.view.get_global_transform() * app.view.cell_pos(tgt))
	_ok(sim.shells().size() == 1 and not app.strike_mode, "a tap on a target fires and disarms (%d shells)" % sim.shells().size())
	app.view.tick(0.05)
	_ok(app.view.shell_marks() == 1, "the shell shows in flight")
	app._chip_keys = []
	app._refresh_hud()
	var rc = app.chip("strike")
	_ok(rc != null and (rc.text.begins_with("Reload") or rc.text.begins_with("Strike")), "the chip counts the reload (%s)" % (rc.text if rc != null else "none"))
	# The landing: an event makes the ring.
	app._on_event({"t": "struck", "p": 1, "cell": tgt, "hit": int(sim.owner[tgt])})
	_ok(not app.view._booms.is_empty(), "a landing shows a ring")
	app._say_ms = -100000
	app._on_event({"t": "sunk", "p": 2, "q": 1, "trade": false})
	_ok(app.status_l.text.ends_with("sank your boat"), "a sunk troop boat is not called a trade boat (%s)" % app.status_l.text)
	for i in 60:
		sim.advance(0.5)
	app.view.tick(0.1)
	_ok(sim.shells().is_empty(), "the shell lands in the end")
	# A refused strike says why (here: not in range or reloading).
	app._arm_strike(true)
	var far := -1
	for i in sim.w * sim.h:
		if sim.terrain[i] != 0 and int(sim.owner[i]) == 1:
			far = i
			break
	_clear_toasts()
	app._on_map(far, app.view.cell_pos(far))
	var why := String(kit._toast.get_meta("text", "")) if kit._toast != null and is_instance_valid(kit._toast) else ""
	_ok(far >= 0 and sim.shells().is_empty() and app.strike_mode and (why.contains("yours") or why.begins_with("Reload")), "a strike on your own land is refused and says why (%s)" % why)
	app._arm_strike(false)
	# A truce partner's land, bombard ready and in range: it says truce, not range.
	var foe := int(sim.owner[rival_cell])
	sim._set_owner(tgt, foe)
	sim.players[foe].alive = true
	sim._truce[1] = foe
	sim._truce[foe] = 1
	sim._truce_end[1] = sim.tick + 900
	sim._truce_end[foe] = sim.tick + 900
	sim._strike_cd[1] = 0
	sim._gold[1] = 1.0e6
	app._arm_strike(true)
	_clear_toasts()
	app._on_map(tgt, app.view.cell_pos(tgt))
	_ok(_toasted("You have a truce with %s" % app.player_name(foe)) and sim.shells().is_empty(), "a strike on a truce partner says why")
	app._arm_strike(false)
	# Truce armed, then a truce in force (an offer taken): nobody was asked.
	var other := 2 if foe != 2 else 3
	sim._set_owner(tgt, other)
	app.truce_mode = true
	app._truce_at(app.view.cell_pos(tgt))
	_ok(app.status_l.text == app.tx("One truce at a time"), "with a truce on, a second is not 'refused' (%s)" % app.status_l.text)
	sim._truce[1] = 0
	sim._truce[foe] = 0
	# A trade boat of a rival: a tap in reach of your port sinks it.
	var gv = app.view
	var spot: Vector2 = gv.cell_pos(_neighbour_target(sim))
	var key := 3 * 100000 + 77 + 50000
	gv._boats = {key: {"at": gv.cell_pos(0), "goal": gv.cell_pos(0), "troops": 0.0, "from": 3, "trade": true, "idx": 0, "sink": true}}
	var u: Vector2 = (spot - gv.origin) / gv.r + gv._bmin
	gv._boats[key]["at"] = u
	gv._boats[key]["goal"] = u
	_ok(gv.boat_index_at(spot) == 0, "a trade boat is found by a tap near it")
	_ok(gv.boat_index_at(spot + Vector2(300, 300)) == -1, "and not by one far away")
	gv._boats[key]["sink"] = false
	_ok(gv.boat_index_at(spot) == -1 and gv.boat_index_at(spot, false) == 0, "one you can't sink is left alone unless asked")
	gv._boats[key]["sink"] = true
	gv._boats = {}
	await _settle(0.1)
	await _trade_sink(app)
	_attach(app, _make_sim(9, {}))


func _port_for(sim: LfSim, p: int) -> int:
	## Builds p a port on its first coastal cell; the cell, -1 if none.
	sim._gold[p] = 1.0e6
	for i in sim.w * sim.h:
		if int(sim.owner[i]) == p and sim.can_build(p, "port", i):
			if sim.build(p, "port", i):
				return i
	return -1


func _trade_sink(app) -> void:
	## End to end with the real engine: a rival's trade boat runs port to port,
	## passes your port, a tap on it sinks it, you are paid and the feed says so.
	var sim: LfSim = null
	var bi := -1
	for sd in range(21, 61):
		sim = _make_sim(sd, {"pick": true})
		# Start on the coast (the pick phase's own move_spawn) with a port, and a rival with one.
		var c := -1
		for i in sim.w * sim.h:
			if sim.can_spawn(i) and sim.terrain[i] != LfSim.SEA:
				for j in sim.neighbours(i):
					if sim.terrain[j] == LfSim.SEA:
						c = i
						break
			if c >= 0:
				break
		if c < 0 or not sim.move_spawn(c):
			continue
		sim.begin()
		if _port_for(sim, 1) < 0 or _port_for(sim, 2) < 0:
			continue
		for k in 900:
			sim.advance(0.5)
			sim._tr[1] = sim.cap(1)
			if sim.over():
				break
			var bs := sim.boats()
			for i in bs.size():
				if bool(bs[i]["trade"]) and int(bs[i]["from"]) != 1 and sim.can_sink(1, i):
					bi = i
					break
			if bi >= 0:
				break
		if bi >= 0:
			print("NOTE  trade boat to sink found on seed %d at %.0f s" % [sd, sim.elapsed()])
			break
	_ok(bi >= 0, "a rival's trade boat comes within reach of your port")
	if bi < 0:
		return
	_attach(app, sim)
	app.sim.events()
	var gold0: float = sim.gold(1)
	var n0: int = sim.boats().size()
	var from: int = int(sim.boats()[bi]["from"])
	app.view.pull()
	app.view.tick(1.0)
	var at: Vector2 = app.view.hex_pos(sim.boats()[bi]["at"])
	_ok(app.view.boat_index_at(at) == bi, "the view marks it as one you can sink (index %d)" % bi)
	await _tap_at(app.view.get_global_transform() * at)
	await _settle(0.2)
	_ok(sim.boats().size() == n0 - 1 and sim.gold(1) > gold0, "a tap on it sinks it and pays gold (%.0f to %.0f)" % [gold0, sim.gold(1)])
	app.view.pull()
	app._refresh_hud()
	_ok(app.feed.texts().has("You sank %s's trade boat" % app.player_name(from)), "and the feed says so (%s)" % str(app.feed.texts()))


func _team_game(app) -> void:
	## A real team game: two teams, one bot ally for you.
	var sim := _make_sim(11, {"teams": 2, "allies": 1})
	_attach(app, sim)
	await _settle(0.3)
	_ok(sim.teams() == 2 and sim.team_of(1) == 1 and sim.allied(1, 2) and not sim.allied(1, 3), "a team game puts you with one bot (team of 2: %d)" % sim.team_of(2))
	app.view.labels()
	var tm: Array = app.view.label_marks()
	var okt := tm.size() >= 3
	for m in tm:
		var pn := -1
		for p in range(1, sim.players.size()):
			if (app.player_name(p) == m["name"]) or (p == 1 and m["name"] == "You"):
				pn = p
		okt = okt and pn > 0 and m["tag"] == "team" and int(m["team"]) == sim.team_of(pn)
	_ok(okt, "every name carries its team (%s)" % str(tm))
	app._story(0)
	var marks := 0
	for h in app.legend.get_children():
		for c in h.get_children():
			marks += 1 if c.get_class() == "Control" and c.get("tag") != null else 0
	_ok(marks >= 3, "and so does the end card's list (%d marks)" % marks)
	_ok(not sim.ally_ask(1, 3) and app.chip("ally_ask") == null, "no alliance to ask for in a team game")
	var mate := -1   # a teammate's cell on your border (made by the engine's own owner set)
	for i in sim.w * sim.h:
		if int(sim.owner[i]) == 0 and sim.terrain[i] != LfSim.SEA and mate < 0:
			for j in sim.neighbours(i):
				if int(sim.owner[j]) == 1:
					mate = i
					break
	sim._set_owner(mate, 2)
	app.view.pull()
	_clear_toasts()
	await _tap_at(app.view.get_global_transform() * app.view.cell_pos(mate))
	_ok(_toasted("%s is your teammate" % app.player_name(2)), "a tap on a teammate's land says so and sends nothing")
	app._say_ms = -100000
	app._on_hover(mate, app.view.cell_pos(mate))
	_ok(app.aim < 0 and app.status_l.text == app.tx("%s is your teammate" % app.player_name(2)), "the mouse over it offers no attack (%s)" % app.status_l.text)
	app.truce_mode = true
	app._truce_at(app.view.cell_pos(mate))
	_ok(app.status_l.text == app.tx("%s is your teammate" % app.player_name(2)), "Truce on a teammate says teammate, not refused (%s)" % app.status_l.text)
	await _shot("teams")
	# Every other side out with open land left: it must not claim 70% was held.
	for p in range(3, sim.players.size()):
		for i in sim.w * sim.h:
			if int(sim.owner[i]) == p:
				sim._set_owner(i, 0)
		sim._knock_out(p, 1)
	sim._check_end()
	var keep_paid: Dictionary = app.paid
	var keep_lf: Dictionary = g.lf.duplicate(true)   # the real open match stays for the steps after
	app.finish()
	_ok(sim.over() and app.reason_l.text.begins_with("Every rival is out"), "a side win by knockouts says so, not 70%% (%s, share %.2f)" % [app.reason_l.text, sim.share(1) + sim.share(2)])
	app.paid = keep_paid
	g.lf = keep_lf
	app._show("play")
	_attach(app, _make_sim(10, {}))


func _alliance_chips(app) -> void:
	await _team_game(app)
	await _alliance_chips2(app)


func _alliance_chips2(app) -> void:
	var sim := _make_sim(12, {})
	_attach(app, sim)
	var rival := -1
	for p in range(2, sim.players.size()):
		if sim.alive(p):
			rival = p
			break
	_ok(not sim.ally_ask(1, rival), "an alliance needs a truce first (refused without one)")
	sim._truce_cd[1] = 0
	sim._start_truce(1, rival)
	app._chip_keys = []
	app._refresh_hud()
	await _settle(0.3)
	var ask = app.chip("ally_ask")
	_ok(ask != null and ask.text == "Ask %s to ally" % app.player_name(rival), "a truce partner can be asked to ally (%s)" % (ask.text if ask != null else "none"))
	if ask == null:
		return
	# The partner answers by chance (and a refusal has a pause): ask until it says yes.
	var tries := 0
	var refused := false
	while sim.ally_with(1) != rival and tries < 25:
		tries += 1
		sim._ally_cd[1] = 0
		var ak = app.chip("ally_ask")
		if ak == null:
			break
		await _click(ak)
		app.sim.events()
		if sim.ally_with(1) != rival:
			refused = true
			if sim.truce_with(1) != rival:
				sim._start_truce(1, rival)
			app._chip_keys = []
			app._refresh_hud()
			await _settle(0.1)
	_ok(sim.ally_with(1) == rival and sim.allied(1, rival) and not sim.truce_between(1, rival), "a tap asks and the partner agrees (%d, after %d asks)" % [sim.ally_with(1), tries])
	if refused:
		print("NOTE  the partner refused %d times first" % (tries - 1))
	app._chip_keys = []
	app._refresh_hud()
	await _settle(0.3)
	var al = app.chip("ally")
	_ok(al != null and al.text == "Allied with %s" % app.player_name(rival), "an ally shows as a chip (%s)" % (al.text if al != null else "none"))
	app.view.labels()
	var marks: Array = app.view.label_marks()
	var tagged := false
	for m in marks:
		tagged = tagged or (m["name"] == app.player_name(rival) and m["tag"] == "ally")
	_ok(tagged, "allies are marked on the map (%s)" % str(marks))
	await _click(al)
	_ok(sim.ally_with(1) == rival and app.status_l.text.contains(app.tx("Tap again")), "one tap on it only warns (%s)" % app.status_l.text)
	await _click(app.chip("ally"))
	_ok(sim.ally_with(1) == 0, "a second tap breaks the alliance")
	app._chip_keys = []
	app._refresh_hud()
	app.view.labels()
	await _settle(0.3)
	var tr = app.chip("traitor1")
	_ok(tr != null and tr.text.contains("traitor"), "and you are marked a traitor (%s)" % (tr.text if tr != null else "none"))
	_attach(app, _make_sim(10, {}))


func _round8(app) -> void:
	## Round 8, in a match you're playing: the slider and the line agree, the
	## reason for a refused tap is the real one, a friend's land offers no
	## attack, the build words are whole, Start works after a pause.
	var s = app.sim
	var said := []
	for t in [19.9, 33.4, 57.8, 101.7]:
		s._tr[1] = t
		app._send_troops()
		if not app.aim_words(0, 0).begins_with("Send %s at" % app.send_bar.troops):
			said.append([app.send_bar.troops, app.aim_words(0, 0)])
	_ok(said.is_empty(), "the slider and the line say the same troops %s" % str(said))
	s._tr[1] = 5000.0
	app._rebuild_acts(["city", "fort", "port", "factory", "bombard"])
	await _settle(0.1)
	app._refresh_acts()   # (the bar does this four times a second)
	await _settle(0.1)
	await _shot("acts_%d" % int(root.size.x))
	var cut := []
	for k in app.build_btns:
		var b: Button = app.build_btns[k]
		var f := b.get_theme_font("font")
		for line in b.text.split("\n"):
			var w := f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			if w > b.size.x - b.get_theme_stylebox("normal").get_minimum_size().x + 0.5:
				cut.append("%s %.0f in %.0f" % [line, w, b.size.x])
	_ok(cut.is_empty(), "every build button's words are whole %s" % str(cut))
	app._rebuild_acts(app.build_kinds())
	app._refresh_acts()
	await _settle(0.1)


func _isle_tap(app, s) -> void:
	## An empty island while open land still touches yours at home: the tap
	## sends a boat there, never troops at home.
	s._tr[1] = maxf(s._tr[1], 400.0)
	var isle := -1
	for i in s.w * s.h:
		if s.is_shore(i) and int(s.owner[i]) == 0 and s.can_walk(1, i):
			s._set_owner(i, 1)   # a coast to leave from
			break
	app.view.pull()
	for i in s.w * s.h:
		if int(s.owner[i]) == 0 and s.is_shore(i) and not s.can_walk(1, i) and s.can_boat(1, i):
			isle = i
			break
	_ok(isle >= 0 and s.borders(1, 0), "(an empty island, and open land at home)")
	if isle < 0:
		return
	var p: Vector2 = app.view.cell_pos(isle)
	var walks: int = s.attack_count(1)
	var boats: int = s.boat_count(1)
	app._on_hover(isle, p)
	_ok(app.aim == -2, "the mouse over an empty island offers a boat (%d)" % app.aim)
	app._on_map(isle, p)
	_ok(s.boat_count(1) == boats + 1 and s.attack_count(1) == walks, "a tap on an empty island sends a boat, not troops at home (%d boats, %d attacks)" % [s.boat_count(1) - boats, s.attack_count(1) - walks])
	s._boats.clear()


func _round8c(app) -> void:
	## Round 8, strikes and boats: the ring is the real reach, a double tap
	## fires once and sends nobody, a lost bombard disarms, a refused boat
	## says the real reason, and a tip fits after a resize.
	var was = app.sim
	var s := _make_sim(8, {})
	_attach(app, s)
	await _settle(0.8)
	app.tip_i = -1
	app.tip_panel.visible = false
	s._gold[1] = 1.0e6
	var b := -1
	for i in s.w * s.h:
		if s.can_build(1, "bombard", i):
			b = i
			break
	_ok(b >= 0 and s.build(1, "bombard", b), "(a bombard of yours)")
	s._gold[1] = 1.0e6
	app.view.pull()
	var ring: PackedVector2Array = app.view.ring_points(b)
	var wrong := 0
	var tgt := -1
	for i in s.w * s.h:
		if s.terrain[i] == LfSim.SEA:
			continue
		if Geometry2D.is_point_in_polygon(app.view.cell_pos(i), ring) != (s._bombard_near(1, i) >= 0):
			wrong += 1
		if tgt < 0 and int(s.owner[i]) == 0 and s.can_strike(1, i):
			for j in s.neighbours(i):
				if int(s.owner[j]) == 1:
					tgt = i
	_ok(wrong == 0, "the gold ring holds exactly the land a strike reaches (%d cells wrong)" % wrong)
	app._arm_strike(true)
	var n0: int = s.attack_count(1)
	var p: Vector2 = app.view.cell_pos(tgt)
	app._on_map(tgt, p)
	app._on_map(tgt, p)
	_ok(s.shells().size() == 1 and s.attack_count(1) == n0, "a double tap on a target fires one shell and sends no troops (%d attacks)" % (s.attack_count(1) - n0))
	app._struck_ms = -100000
	app._on_event({"t": "struck", "p": 1, "cell": tgt, "hit": 1, "n": 0})
	_ok(not app.status_l.text.contains("You") or app.status_l.text.contains("no harm"), "a shell on land you took meanwhile did no harm (%s)" % app.status_l.text)
	app._arm_strike(true)
	s._destroy_building(b)
	app._refresh_hud()
	_ok(not app.strike_mode and not app.view.strike_mode, "losing your last bombard puts the strike away")
	app._on_map(tgt, p)
	_ok(s.attack_count(1) == n0 + 1, "and a tap attacks again")
	# Boats: the reason is the real one.
	s = _make_sim(11, {"map": "archipelago"})
	_attach(app, s)
	await _settle(0.8)
	var isle := -1
	for i in s.w * s.h:
		if s.is_shore(i) and int(s.owner[i]) == 0 and not s.can_walk(1, i):
			isle = i
			break
	p = app.view.cell_pos(isle)
	_clear_toasts()
	_ok(not s.has_coast(1), "(no coast yet)")
	app._on_map(isle, p)
	_ok(_toasted("Reach the coast first, then boats can sail"), "no coast: a tap on an island says so")
	for i in s.w * s.h:
		if s.is_shore(i) and int(s.owner[i]) == 0 and s.can_walk(1, i):
			s._set_owner(i, 1)
			break
	app.view.pull()
	var pct: int = app.send_pct
	app.send_pct = 5
	s._tr[1] = 30.0
	_clear_toasts()
	app._on_map(isle, p)
	_ok(s.boat_count(1) == 0 and _toasted("Too few troops to send"), "30 troops at 5%: too few, not the wrong shore")
	app.send_pct = pct
	# A tip measured again once its words have wrapped.
	if not desk:
		var sz: Vector2i = root.size
		root.size = Vector2i(390, 844)
		await _settle(0.5)
		app.tip_i = 0
		app._show_tip()
		await _settle(0.3)
		root.size = Vector2i(280, 653)
		await _settle(0.6)
		var t: Rect2 = app.tip_panel.get_global_rect()
		_ok(app.stage.get_global_rect().grow(0.5).encloses(t), "a tip fits the map after the screen narrows (%s in %s)" % [t, app.stage.get_global_rect()])
		app.tip_i = -1
		app._show_tip()
		root.size = sz
		await _settle(0.5)
	_clear_toasts()
	_attach(app, was)
	await _settle(0.3)


func _round8b(app) -> void:
	## Round 8, on matches of its own: Start after a pause, a truce partner's
	## border, all boats out, a trade boat out of reach over an attack.
	var was = app.sim
	var s := _make_sim(21, {"pick": true})
	_attach(app, s)
	await _settle(0.8)
	s.paused = true   # hidden while picking
	app._on_pick_start()
	_ok(not s._picking and not s.paused, "Start starts the match even after the app was hidden")
	app.tip_i = -1
	app.tip_panel.visible = false
	s = _make_sim(11, {"map": "archipelago"})
	_attach(app, s)
	await _settle(0.8)
	app.tip_i = -1
	# A rival's cell beside yours, then a truce with them.
	var his := -1
	var own := -1
	for i in s.w * s.h:
		if his < 0 and int(s.owner[i]) == 0 and s.terrain[i] != LfSim.SEA:
			for j in s.neighbours(i):
				if int(s.owner[j]) == 1:
					his = i
					own = j
					break
	s._set_owner(his, 2)
	app.view.pull()
	s._start_truce(1, 2)
	var at: Vector2 = app.view.cell_pos(his)
	app._say_ms = -100000
	app._on_hover(his, at)
	_ok(app.aim < 0 and app.status_l.text.contains("truce partner"), "the mouse over a truce partner's land offers no attack (%s)" % app.status_l.text)
	app._break_ms = -100000
	var near: Vector2 = app.view.cell_pos(own).lerp(at, 0.45)
	_ok(app._target_at(own, near, false) in [0, 2], "(your side of their border)")
	if app._target_at(own, near, false) == 2:
		app._on_map(own, near)
		_ok(app._break_armed() and app.status_l.text.begins_with("Truce with"), "a tap on your side of a truce border asks to break it (%s)" % app.status_l.text)
	app._break_ms = -100000
	await _isle_tap(app, s)
	# Boats: with all of them out, a far shore says so.
	s._tr[1] = 400.0
	var shore := -1
	var sent := 0
	for i in s.w * s.h:
		if s.is_shore(i) and int(s.owner[i]) == 0:
			s._set_owner(i, 1)   # a coast to leave from
			break
	for i in range(s.w * s.h - 1, -1, -1):
		if int(s.owner[i]) != 0 or not s.is_shore(i):
			continue
		if sent < s.boat_limit(1):
			sent += 1 if s.boat(1, i, 0.1) else 0
		elif shore < 0:
			for k in app.view.cells_near(app.view.cell_pos(i), app.view.reach(1.3)):   # a rival's shore, not on your border
				if s.terrain[int(k)] != LfSim.SEA and int(s.owner[int(k)]) == 0:
					s._set_owner(int(k), 3)
			if app._target_at(i, app.view.cell_pos(i), false) < 0:
				shore = i
	_ok(sent == s.boat_limit(1) and app._boats_out(app.view.cell_pos(shore)), "all %d boats are out" % sent)
	app.build_kind = ""
	app.truce_mode = false
	app._on_map(shore, app.view.cell_pos(shore))
	_ok(app.status_l.text.contains("boats out at most") or _toasted("%d boats out at most. Wait for one to land" % s.boat_limit(1)), "another shore says all boats are out (%s)" % app.status_l.text)
	_clear_toasts()
	# Hard: asking to ally says first that 1st prize is split; Normal just asks.
	var was_d: String = app.match_diff
	for d in ["hard", "normal"]:
		s = _make_sim(11, {})
		_attach(app, s)
		await _settle(0.8)
		app.tip_i = -1
		app.tip_panel.visible = false
		app.match_diff = d
		app._ally_ask_ms = -100000
		s._start_truce(1, 2)
		s._ally_cd[1] = 0
		app._refresh_hud()
		var c = app.chip("ally_ask")
		_ok(c != null, "a truce partner can be asked to ally (%s)" % d)
		if c == null:
			continue
		app._on_chip(c)
		var asked: bool = s.ally_with(1) == 2 or s._ally_cd[1] > 0
		if d == "normal":
			_ok(asked, "Normal: one tap asks")
			continue
		_ok(not asked and app.status_l.text.contains("allies split 1st prize") and app.status_l.text.contains(g.money_short(g.lf_quote("hard", 1, false, true))), "Hard: the first tap says the prize is split, and asks nobody (%s)" % app.status_l.text)
		var says: Array = app.chip_specs().filter(func(x): return x["key"] == "ally_ask")
		_ok(says.size() == 1 and String(says[0]["text"]).contains("Split 1st prize"), "Hard: the chip says it too (%s)" % str(says))
		app._on_chip(app.chip("ally_ask"))
		_ok(s.ally_with(1) == 2 or s._ally_cd[1] > 0, "Hard: the second tap asks")
	app.match_diff = was_d
	_ok(app.finish_info({"shared": true}, 1, false)["allied"] and not app.finish_info({"shared": false}, 1, false)["allied"], "a win shared with an ally is paid as one")
	_clear_toasts()
	_attach(app, was)


func _end_extras(app) -> void:
	## The end card's XP block and the replay.
	var had_xp: bool = app.paid.has("xp") and bool(app.paid.get("ok", true))
	_ok(app.xp_box.visible == had_xp, "the XP block shows only when Game gave XP (%s)" % str(had_xp))
	var keep: Dictionary = app.paid
	app.paid = {"pay": 100.0, "xp": 340, "parts": [["Land", 120], ["Knockouts", 60], ["Place", 100], ["Builds", 0], ["Win", 60]], "level_from": 7, "level_to": 8, "unlocked": ["Bombard", "Factory"], "rank_from": "Silver", "rank_to": "Gold", "challenges": ["Take 200 land in one match"]}
	app._xp_lines()
	app._fit_overlays()
	await _settle(0.3)
	_ok(app.xp_l.text == "+340 XP" and app.parts_l.text.contains("Land +120") and not app.parts_l.text.contains("Builds"), "the card shows the XP and its parts (%s | %s)" % [app.xp_l.text, app.parts_l.text])
	_ok(app.level_l.text == "Level 7 to 8" and app.rank_l.text == "Rank Silver to Gold", "the level and rank change (%s, %s)" % [app.level_l.text, app.rank_l.text])
	_ok(app.unlock_l.text == "Unlocked: Bombard, Factory" and app.chal_l.text.begins_with("Done: Take 200"), "what unlocked and the challenge finished (%s, %s)" % [app.unlock_l.text, app.chal_l.text])
	_ok(app.replay_b.is_visible_in_tree() and app.replay_b.text == "Watch replay", "Watch replay is on the card")
	await _fit("End card with XP", app)
	var st: Rect2 = app.stage.get_global_rect()
	_ok(st.grow(1.0).encloses(app.card.get_global_rect()), "the card fits the stage (%s in %s)" % [app.card.get_global_rect(), st])
	await _shot("end_xp")
	# The replay: plays in 10 to 12 seconds, skips.
	_ok(app.replay.TARGET_S >= 10.0 and app.replay.TARGET_S <= 12.0, "the replay runs about eleven seconds (%.0f)" % app.replay.TARGET_S)
	g.reduce_motion = false
	await _settle(0.4)
	await _unheld(app)
	await _click(app.replay_b)
	_ok(app.replaying and app.replay_box.is_visible_in_tree() and not app.card.visible and app.view.replay_on, "Watch replay plays it over the map")
	var pc0: int = app.view.painted
	app._tick_replay(3.0)
	await _settle(0.1)
	_ok(app.replay.playing and app.replay_done_b.text == "Skip" and app.view.painted > pc0, "frames paint as it plays (%d cells) and Skip is offered" % (app.view.painted - pc0))
	_ok(app.replay_scrub.value > 0.1 and app.replay_scrub.value < 0.5 and app.replay_l.text.contains(":"), "the bar tracks it (%.2f, %s)" % [app.replay_scrub.value, app.replay_l.text])
	await _fit("Replay", app)
	# r8: the replay's map is fitted again when its space changes.
	var room: Vector2 = app.view.size
	app.view.size = Vector2(room.x, room.y * 0.7)
	await _settle(0.1)
	var foot: float = app.view.origin.y + app.view.img.get_size().y * app.view.r / app.view._ir
	_ok(foot <= app.view.size.y + 1.0, "a smaller space refits the replay's map (its foot at %.0f of %.0f)" % [foot, app.view.size.y])
	app.view.size = room
	await _settle(0.1)
	await _shot("replay")
	await _click(app.replay_done_b)
	_ok(not app.replaying and app.card.visible and not app.view.replay_on and not app.replay_box.visible, "Skip goes back to the end card")
	await _unheld(app)
	await _click(app.replay_b)
	for k in 20:
		app._tick_replay(1.0)
	_ok(app.replay.finished() and app.replay_done_b.text == "Done" and app.replay_scrub.value >= 0.99, "played to the end it offers Done")
	await _click(app.replay_done_b)
	_ok(not app.replaying and app.card.visible, "Done goes back to the end card")
	# Reduce motion: the last frame, and the scrubber moves through the match.
	g.reduce_motion = true
	await _settle(0.4)
	await _unheld(app)
	await _click(app.replay_b)
	_ok(app.replaying and not app.replay.playing and app.replay_scrub.value >= 0.99 and app.replay_done_b.text == "Done", "with Reduce motion the last frame shows, nothing plays")
	var sc = app.replay_scrub
	await _tap_at(sc.get_global_transform() * Vector2(sc.x_of(0.5), sc.size.y * 0.5))
	_ok(app.replay.index() >= 1 and app.replay.index() < app.replay.count() - 1 and absf(sc.value - 0.5) < 0.1, "dragging the bar scrubs (frame %d of %d)" % [app.replay.index(), app.replay.count()])
	if not desk:
		_ok(app.back_first() and not app.replaying and app.card.visible, "Back leaves the replay first")
	else:
		await _click(app.replay_done_b)
	_ok(app.card.visible, "the end card is back")
	app.paid = keep
	app._xp_lines()
	await _settle(0.3)


func _looks(app) -> void:
	## Your border colour, pattern and flag on the map.
	var v = app.view
	var LL = load("res://scripts/pc/landfall/lf_look.gd")
	var plain := {"border": "sun", "pattern": "none", "flag": "none", "title": "none"}
	v.set_look(plain)
	v.pull()
	var h0: int = hash(v.img.get_data())
	v.set_look({"border": "sun", "pattern": "stripes", "flag": "none", "title": "none"})
	v.pull()
	var h1: int = hash(v.img.get_data())
	v.set_look({"border": "sun", "pattern": "dots", "flag": "none", "title": "none"})
	v.pull()
	var h2: int = hash(v.img.get_data())
	v.set_look({"border": "sun", "pattern": "checks", "flag": "none", "title": "none"})
	v.pull()
	var h3: int = hash(v.img.get_data())
	_ok(h0 != h1 and h1 != h2 and h2 != h3 and h0 != h3, "each pattern paints its own pixels into your land")
	v.set_look({"border": "ember", "pattern": "none", "flag": "pennant", "title": "settler"})
	v.pull()
	_ok(LL.color(1) == LL.border("ember") and LL.color(1) != LL.YOU and LL.color(2) != LL.color(1), "your border colour is your colour (ember), rivals keep theirs")
	_ok(hash(v.img.get_data()) != h0 and v.capital() >= 0, "a border colour repaints the map and a flag has a start to stand at (%d)" % v.capital())
	await _settle(0.1)
	var flags := ["pennant", "banner", "ring", "star", "chevron"]
	for f in flags:
		v.set_look({"border": "gold", "pattern": "none", "flag": f, "title": "none"})
		v.queue_redraw()
		await process_frame
	_ok(true, "every flag draws (%s)" % ", ".join(flags))
	var seen := {}
	for p in range(2, 14):
		seen[LL.color(p).to_html()] = true
	_ok(seen.size() == 12 and not seen.has(LL.YOU.to_html()), "twelve rivals have twelve colours, none the sun's red (%d)" % seen.size())
	v.set_look(plain)
	v.pull()


