extends "res://tests/round12_test.gd"
## Round 13: coming back to things. Nothing plays, pays, charges or goes by
## itself when you leave and come back. Each check failed before its fix.
##   godot --headless --path game -s res://tests/round13_test.gd               (phone)
##   godot --headless --path game -s res://tests/round13_test.gd -- --desktop  (PC)


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	await _guide_follows_game()
	await _sun_stays_home()
	_auto_rests_per_game()
	_alerts_and_offers_stay_home()
	_away_card_waits()
	await _videos_said_once()
	await _match_stands_still()
	if kit.desktop:
		await _match_asks_first()
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _wipe_slots() -> void:
	if g.slot != 1:
		g.switch_slot(1)
	for n in [2, 3]:
		g.delete_slot(n)


func _guide_card() -> Node:
	for c in main.get_children():
		if c is Guide and not c.is_queued_for_deletion():
			return c
	return null


func _grown() -> void:
	## A game well past its guide.
	g.cash = 1.0e9
	for b in ["shop", "food", "taxi"]:
		g.open_business(b, "Rich " + b)
	g.taps = 500
	g.level = 6
	g.ui["guide_done"] = true
	g.unlock_all()
	g.recalc()


func _guide_follows_game() -> void:
	## The guide belongs to the game that is open.
	_wipe_slots()
	g.reset_game()
	_grown()
	await create_timer(0.3).timeout
	g.save_game()
	var code: String = g.backup_code()
	_ok(_guide_card() == null, "guide: none in a grown game")
	_ok(g.switch_slot(2) == "", "guide: a new game opens in slot 2")
	await create_timer(0.5).timeout
	_ok(_guide_card() != null, "guide: a new game in another slot gets its guide")
	g.ui["guide_step"] = 2
	g.taps = 6
	g.switch_slot(1)
	await create_timer(1.0).timeout
	_ok(_guide_card() == null and g.ui.get("guide_done", false), "guide: it doesn't follow you into a grown game")
	g.switch_slot(2)
	await create_timer(0.3).timeout
	var c := _guide_card()
	_ok(c != null and c._step >= 2, "guide: back in the new game it carries on where it was (%s)" % (str(c._step) if c != null else "none"))
	g.switch_slot(1)
	g.delete_slot(2)
	# A new device: the guide shows, and a code brings a grown game.
	g.reset_game()
	await create_timer(0.5).timeout
	_ok(_guide_card() != null, "guide: a fresh start shows it")
	_ok(g.restore_code(code), "guide: the grown game's code loads (%s)" % g.restore_error)
	await create_timer(1.0).timeout
	_ok(_guide_card() == null, "guide: and the card goes, never runs through its steps in a grown game")


func _suns() -> int:
	return main._pages[0].find_children("*", "", true, false).filter(func(n): return n is GoldenSun and not n.is_queued_for_deletion()).size()


func _sun_stays_home() -> void:
	## A sun due in one game never floats in another.
	_wipe_slots()
	g.switch_slot(2)
	_grown()
	g.save_game()
	g.switch_slot(1)
	_grown()
	main.show_page(4)
	await create_timer(0.5).timeout
	g.golden_sun.emit()
	_ok(main._sun_pending, "sun: one waits while you are on Profile")
	g.switch_slot(2)
	main.show_page(0)
	await create_timer(1.6).timeout
	_ok(_suns() == 0, "sun: the other game doesn't get it (%d)" % _suns())
	g.golden_sun.emit()
	await create_timer(0.3).timeout
	_ok(_suns() == 1, "sun: its own still comes")
	g.switch_slot(1)
	await create_timer(0.2).timeout
	_ok(_suns() == 0, "sun: and one already in the sky stays behind too (%d)" % _suns())


func _auto_rests_per_game() -> void:
	## The auto clicker's tiredness is each game's own.
	_wipe_slots()
	g._auto_heat = 1500.0
	g._auto_heat_at = g.now()
	g.counters["auto_heat"] = 1500.0
	g.counters["auto_heat_at"] = g.now()
	g.switch_slot(2)
	g.auto_level = 4
	_ok(g._auto_heat < 10.0, "auto clicker: rested in a new game (%.0f)" % g._auto_heat)
	g.switch_slot(1)
	_ok(g._saved_heat("auto_heat", Data.AUTO_COOL) > 1000.0 and g._auto_heat_at < 0.0, "auto clicker: still tired back in the first (%.0f)" % g._saved_heat("auto_heat", Data.AUTO_COOL))


func _alerts_and_offers_stay_home() -> void:
	## Prices are the world's; alerts and Quick deals are each game's own.
	_wipe_slots()
	g.reset_game()
	_grown()
	g._pc_grant(["wallet"])
	g.add_alert("BTC", g.price("BTC") * 1.5)
	var long: String = g.backup_code()
	var short_c: String = g.short_code()
	g.reset_game()
	_ok(g.market["alerts"].is_empty(), "alerts: a fresh start has none of the old game's (%d)" % g.market["alerts"].size())
	for code in [long, short_c]:
		g.test_clock_s += 100.0
		g.reset_game()
		_grown()
		g._pc_grant(["wallet"])
		g.add_alert("ETH", g.price("ETH") * 1.3)
		g.deal = {"kind": "order", "id": "shipping", "title": "Big shipping", "text": "", "yes": "Take", "pay": 1.0, "get": 2.0, "ends": g.now() + 9999.0}
		var btc: float = g.price("BTC")
		_ok(g.restore_code(code), "alerts: another game's code loads (%s)" % g.restore_error)
		var syms: Array = g.market["alerts"].map(func(a): return String(a["sym"]))
		_ok(syms == (["BTC"] if code == long else []), "alerts: it has its own alerts, not the last game's %s" % str(syms))
		_ok(g.deal.is_empty(), "offers: the last game's Quick deal stays behind")
		_ok(absf(g.price("BTC") - btc) < 0.01, "alerts: prices are still today's")
	# The same game's own code keeps today's.
	g.add_alert("ETH", g.price("ETH") * 1.3)
	var same: String = g.backup_code()
	g.market["alerts"] = [g.market["alerts"].back()]
	g.restore_code(same)
	_ok(g.market["alerts"].size() == 1, "alerts: this game's own code keeps today's alerts (%d)" % g.market["alerts"].size())
	g.test_clock_s = 0.0


func _reopen() -> void:
	g.load_game()
	g.note_input()   # someone is at the PC: the clock jump isn't an idle one


func _away_card_waits() -> void:
	## The away card not read yet is saved with its own game. News only: the
	## money was paid when the time away was, and never again.
	_wipe_slots()
	g.test_clock_s = 0.0
	g.reset_game()
	_ok(not g.away_unseen and g.to_dict().get("away_card", {1: 1}).is_empty(), "away card: a new game has none")
	_grown()
	g.save_game()
	g.test_clock_s = 7200.0
	_reopen()
	var got: float = g.away_earned
	var cash: float = g.cash
	_ok(g.away_unseen and got > 1.0 and absf(g.away_seconds - 7200.0) < 5.0, "away card: 2 hours away shows one (%.0f)" % got)
	g.save_game()
	_reopen()   # closed before Claim, opened at once
	_ok(g.away_unseen and absf(g.away_earned - got) < got * 0.01, "away card: closing Sol first keeps it (%.0f)" % g.away_earned)
	_ok(absf(g.cash - cash) < got * 0.01, "away card: and pays nothing twice (%.0f to %.0f)" % [cash, g.cash])
	_ok(float(g.away_parts["income"]) > 1.0 and g.away_summary()["seconds"] >= 7190.0, "away card: its parts are kept")
	# A second time away before Claim: one card, both added up.
	g.save_game()
	cash = g.cash
	g.test_clock_s = 7200.0 + 3600.0
	_reopen()
	var more: float = g.cash - cash
	_ok(more > 1.0 and absf(g.away_earned - got - more) < got * 0.01 and absf(g.away_seconds - 10800.0) < 10.0, "away card: a second time away adds to it (%.0f + %.0f, card %.0f, %.0f s)" % [got, more, g.away_earned, g.away_seconds])
	# Another saved game and back: it stays with its own.
	var card: float = g.away_earned
	_ok(g.switch_slot(2) == "" and not g.away_unseen and g.away_seconds == 0.0, "away card: another game doesn't show it")
	cash = g.cash
	g.switch_slot(1)
	_ok(g.away_unseen and absf(g.away_earned - card) < card * 0.01, "away card: back in its game it still waits (%.0f)" % g.away_earned)
	# Read: gone for good.
	g.away_unseen = false
	g.save_game()
	_reopen()
	_ok(not g.away_unseen, "away card: once read it never comes back")
	# A code brings none, a reset and a rebirth clear it.
	g.test_clock_s += 7200.0
	_reopen()
	_ok(g.away_unseen, "away card: a new one waits")
	var code: String = g.backup_code()
	_ok(g.restore_code(code) and not g.away_unseen, "away card: a restored code brings no old news (%s)" % g.restore_error)
	g.save_game()
	g.test_clock_s += 7200.0
	_reopen()
	_ok(g.away_unseen, "away card: and one waits again")
	g.reset_game()
	g.save_game()
	_reopen()
	_ok(not g.away_unseen, "away card: a reset clears it")
	_grown()
	g.away_unseen = true
	g.away_seconds = 7200.0
	g.total_earned = 1.0e13
	g.counters["run_earned"] = 1.0e13
	g.cash = 1.0e13
	_ok(g.can_rebirth() and g.do_rebirth() > 0 and not g.away_unseen and g.to_dict().get("away_card", {1: 1}).is_empty(), "away card: a rebirth clears it")
	# An older save has none, and a damaged one reads as none.
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict()))
	d["version"] = 58
	d.erase("away_card")
	var m: Dictionary = g._migrate(d)
	_ok(int(m["version"]) == g.SAVE_VERSION and g.SAVE_VERSION >= 59 and m.get("away_card") == {}, "away card: a v58 save loads with none")
	for bad in [5, {"s": "x"}, {"s": 7200.0, "earned": 5.0, "parts": []}, {"s": 7200.0, "earned": 5.0, "parts": {"income": "x"}}, {"s": -1.0, "earned": 5.0, "parts": {}}]:
		g.away_unseen = false
		g._away_load(bad)
		_ok(not g.away_unseen, "away card: a damaged one is dropped (%s)" % str(bad))
	g.test_clock_s = 0.0


func _news_said() -> String:
	var out: Array = []
	for x in kit._toast_q:
		out.append(String(x[0]))
	return " | ".join(out) + " | " + _toasts()


func _videos_said_once() -> void:
	## Opening a game says what finished in it, never its whole history.
	_wipe_slots()
	g.test_clock_s = 0.0
	g.reset_game()
	_grown()
	g.pc["parts"]["storage"] = 5
	g._pc_grant(["tube", "studio", "camera", "editor", "mail"])
	g.channel["uploaded"] = 12
	g.channel["viral_n"] = 2
	g.record_video("tech", 1, 90)
	var a := int(g.recordings[-1].id)
	g.edit_video(a)
	g._tick_videos(g.edit_left_s(a) + 1.0)
	g.upload_video(a, 0, 0)
	g.switch_slot(2)
	await create_timer(0.3).timeout
	g.test_clock_s = 7200.0
	kit._toast_q.clear()
	kit.drop_stale_toasts()
	g.switch_slot(1)
	var said := _news_said()
	_ok(int(g.channel["uploaded"]) == 13, "videos: the upload finished while another game was open (%d)" % int(g.channel["uploaded"]))
	_ok(not said.contains("videos uploaded") and not said.contains("Going viral"), "videos: opening its game doesn't say the old ones again (%s)" % said)
	var pn = load("res://scripts/pc/pc_news.gd")
	_ok(pn.away_notes() == ["Video uploaded"], "videos: the away card says the one that did %s" % str(pn.away_notes()))
	g.away_unseen = false
	g.test_clock_s = 0.0


func _landfall() -> Node:
	## Opens Landfall and starts a paid Normal match, past its pick.
	load("res://scripts/pc/pc_boot.gd").set("shown", true)
	main.set("_last_push_ms", -100000)
	var shell
	if kit.desktop:
		main.show_page(main.SEC_PC)
		await create_timer(0.8).timeout
		shell = main._pages[main.SEC_PC].shell
	else:
		main.push(load("res://scripts/pc/pc_desktop_page.gd").new())
		await create_timer(0.8).timeout
		shell = main._stack[-1].shell
	main.set("_last_push_ms", -100000)
	shell.open_app("landfall")
	await create_timer(0.8).timeout
	var app = shell.window_of("landfall").app if kit.desktop else main._stack[-1].get("app")
	g.lf["plays"] = 0
	g.lf["rp"] = 40
	app.start_match("normal", app.play_b)
	await create_timer(0.8).timeout
	if app._picking():
		app.sim.begin()
		app._after_pick()
	app.tip_i = -1
	app.tip_panel.visible = false
	await create_timer(0.3).timeout
	return app


func _match_stands_still() -> void:
	## Landfall: a paused match doesn't age, so leaving one you played for a
	## second is still free; one you did play for a minute still costs.
	_wipe_slots()
	g.reset_game()
	_grown()
	g._pc_grant(["landfall"])
	var app = await _landfall()
	_ok(app.running(), "landfall: the match runs")
	app.auto_pause()   # the app went to the background, or Pause
	g.test_clock_s += 60.0
	await create_timer(0.3).timeout
	_ok(app.leave_cost() == 0, "landfall: a minute paused costs nothing (%d)" % app.leave_cost())
	_ok(not g.lf_long_enough(), "landfall: nor does it make a match long enough to pay")
	app.sim.paused = false
	await create_timer(0.3).timeout
	(g.lf["open"] as Dictionary)["at"] = float(g.lf["open"]["at"]) - 60.0   # a minute played
	_ok(app.leave_cost() > 0, "landfall: a minute played still does (%d)" % app.leave_cost())
	app.finished = true
	g.lf["open"] = {}
	if not kit.desktop:
		while not main._stack.is_empty():
			main.pop()
			await create_timer(0.5).timeout
	g.test_clock_s = 0.0


func _match_asks_first() -> void:
	## PC: opening another saved game with a match in play asks first, and the
	## window that closes behind it never touches the other game's match.
	_wipe_slots()
	g.switch_slot(2)
	_grown()
	g._pc_grant(["landfall"])
	g.save_game()
	g.switch_slot(1)
	_grown()
	g._pc_grant(["landfall"])
	await create_timer(0.5).timeout
	var app = await _landfall()
	main.set("_last_push_ms", -100000)
	var pg = load("res://scripts/saves_page.gd").new()
	main.push(pg)
	await create_timer(0.6).timeout
	pg._open(2)
	await create_timer(0.4).timeout
	_ok(g.slot == 1 and app.leave_box.visible, "landfall: opening another game asks \"Leave match?\" first (game %d)" % g.slot)
	app.keep_playing()
	(g.lf["open"] as Dictionary)["at"] = g.now() - 60.0
	# Some other way there (a restore): the old window closes after the new game is in.
	g.switch_slot(2)
	g.lf["rp"] = 40
	g.lf["open"] = {"diff": "normal", "seed": 5, "at": g.now() - 60.0, "full": true, "late": false}
	await create_timer(0.8).timeout
	_ok(not g.lf_open().is_empty() and int(g.lf["rp"]) == 40, "landfall: the last game's window leaves this game's match alone (%d points)" % int(g.lf["rp"]))
	g.lf["open"] = {}
