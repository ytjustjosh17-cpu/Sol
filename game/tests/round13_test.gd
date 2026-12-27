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
	await _casino_left()
	await _hand_in_hidden_tab()
	if kit.desktop:
		await _autospin_away()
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


class FixedCrash extends CrashMath:
	var next := 50.0
	func roll() -> float:
		return next


func _lobby():
	main.set("_last_push_ms", -100000)
	if kit.desktop:
		main.show_page(main.SEC_CASINO)
		await create_timer(0.8).timeout
		return main._pages[main.SEC_CASINO]
	while not main._stack.is_empty():
		main.pop()
		await create_timer(0.6).timeout
	main.set("_last_push_ms", -100000)
	main.push(load("res://scripts/casino_page.gd").new())
	await create_timer(0.8).timeout
	return main._stack.back()


func _table(lob, gid: String):
	main.set("_last_push_ms", -100000)
	lob._on_game(gid)
	await create_timer(0.8).timeout
	var pg = lob.hosted_game() if kit.desktop else main._stack.back()
	pg._hold_until = 0
	return pg


func _leave(lob) -> void:
	if kit.desktop:
		lob.close_game()
	else:
		main.pop()


func _casino_left() -> void:
	## A casino round left half done is settled at once, for its own game, and said.
	_wipe_slots()
	g.reset_game()
	_grown()
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.recalc()
	g.buy_chips(1.0e6)
	g.casino["chips"] = 1.0e6
	var lob = await _lobby()
	# Crash: Back just before it crashes.
	var pg = await _table(lob, "crash")
	pg._target_i = 0
	pg._cm = FixedCrash.new()
	pg._bet.value = 8.0e5
	pg._bet._chose()
	pg._on_go()
	await create_timer(0.3).timeout
	_ok(is_equal_approx(pg._bet.value, 8.0e5), "bet bar: keeps a bet over half your chips mid-round (%s)" % pg._bet._l.text)
	var chips: float = g.chips()
	pg._round["crash"] = CrashMath.at(pg._t + 0.15)   # crashes while the page slides away
	kit._toast_q.clear()
	kit.drop_stale_toasts()
	_leave(lob)
	await create_timer(0.8).timeout
	_ok(g.chips() > chips + 8.0e5, "crash: Back pays what it said, however soon it would have crashed (+%d)" % int(g.chips() - chips))
	_ok(_news_said().contains("You left, so Crash cashed out"), "crash: and says so")
	_ok(is_equal_approx(CasinoGame.saved_bet("crash"), 8.0e5), "bet bar: and it is still your bet next time")
	_ok((g.ui.get("casino_last", {}) as Dictionary).get("crash_x", []).size() == 1, "crash: the round is on the Last strip, once (%s)" % str(g.ui.get("casino_last")))
	# Crash: the app closed mid-climb.
	g.ui["crash_round"] = {"crash": 9.0, "stake": 1.0e5, "target": 0.0, "paid": false}
	_ok(g.settle_crash_round() == 0.0 and g.get("crash_lost") == 1.0e5, "crash: a climb the app closed on is known as lost")
	g.settle_crash_round()
	_ok(g.get("crash_lost") == 0.0, "crash: and said once")
	# Poker left, another game open before it settles.
	g.casino["chips"] = 1.0e6
	g.counters["cg"] = {}
	pg = await _table(lob, "poker")
	pg._bet.value = 1000.0
	pg._on_go()
	pg._pm.hand = [{"rank": "K", "suit": "hearts"}, {"rank": "K", "suit": "clubs"}, {"rank": "2", "suit": "clubs"}, {"rank": "2", "suit": "hearts"}, {"rank": "5", "suit": "clubs"}]
	await create_timer(0.8).timeout
	_leave(lob)
	g.casino_game = "plinko"   # as opening it in the same moment does
	await create_timer(0.8).timeout
	var cg: Dictionary = g.counters["cg"]
	_ok(not cg.has("plinko") and float((cg.get("poker", {}) as Dictionary).get("won", 0.0)) > 0.0, "stats: a hand you left counts for its own game (%s)" % str(cg))
	# Plinko: balls in the air.
	pg = await _table(lob, "plinko")
	pg._bet.value = 1000.0
	for i in 3:
		pg._on_drop()
	_leave(lob)
	await create_timer(0.8).timeout
	_ok((g.ui.get("casino_last", {}) as Dictionary).get("plinko", []).size() == 3, "plinko: balls left falling are on the Last strip")
	# Tower: a climb waiting keeps its own bet on the bar, and a rebirth names it.
	g.casino["chips"] = 1.0e6
	pg = await _table(lob, "tower")
	pg._bet.value = 8.0e5
	pg._bet._chose()
	pg._on_go()
	_leave(lob)
	await create_timer(0.8).timeout
	var rp = load("res://scripts/rebirth_page.gd")
	_ok(rp.lost_text().contains("Tower climb"), "rebirth: says a waiting climb is lost")
	pg = await _table(lob, "tower")
	_ok(is_equal_approx(pg._bet.value, 8.0e5), "bet bar: back at the Tower it shows the climb's bet (%s)" % pg._bet._l.text)
	_leave(lob)
	await create_timer(0.8).timeout
	g.ui.erase("tower_round")
	# Free spins: only ones still to play count.
	var mv = load("res://scripts/move_device.gd")
	g.ui["slots_free"] = {"id": "classic", "left": 0}
	_ok(mv._stays() == "", "move: finished free spins don't hold you back")
	g.ui["slots_free"] = {"id": "classic", "left": 4}
	_ok(mv._stays() != "" and rp.lost_text().contains("4 free spins"), "move and rebirth: waiting ones are named")
	g.ui.erase("slots_free")
	# This visit's rounds belong to the game they were played in.
	CasinoGame._recent["crash"] = [[1.0, 1.0]]
	var at: float = g.started_at
	g.started_at = at + 50.0
	pg = await _table(lob, "crash")
	pg._note(5.0, -5.0, "")
	_ok((CasinoGame._recent.get("crash", []) as Array).size() == 1, "this visit: another game starts its own list")
	g.started_at = at
	_leave(lob)
	await create_timer(0.8).timeout
	# The wheel's sheet, open as the day turns.
	g.casino["wheel_day"] = g._today()
	var ws = load("res://scripts/wheel_sheet.gd").new()
	root.add_child(ws)
	await create_timer(0.2).timeout
	_ok(bool(ws._btn.get_meta("blocked", false)), "wheel: spun today")
	g.casino["wheel_day"] = g._today() - 1
	await create_timer(1.5).timeout
	_ok(not bool(ws._btn.get_meta("blocked", true)) and ws._btn.text == "Spin" and not ws._prize.visible and ws._view._win_seg < 0, "wheel: a new day opens it while you look (%s)" % ws._btn.text)
	ws.queue_free()
	if kit.desktop:
		# A computer: the wheel on the left, its words and button beside it, in
		# the wide pop-up; the lobby's button says nothing about income.
		load("res://scripts/wheel_sheet.gd").open()
		await create_timer(0.9).timeout
		var panel: Control = kit._stack.back()["panel"]
		var found: Array = panel.find_children("*", "", true, false).filter(func(n): return n is WheelSheet)
		ws = found[0]
		var vr: Rect2 = ws._view.get_global_rect()
		var br: Rect2 = ws._btn.get_global_rect()
		_ok(vr.size.x >= 299.0 and vr.end.x + 20.0 <= br.position.x and br.position.y > vr.position.y and br.end.y < vr.end.y and panel.get_global_rect().encloses(vr) and panel.get_global_rect().encloses(br),
			"wheel: two columns on a computer (wheel %s, button %s)" % [vr, br])
		var gold: int = WheelSheet.WheelView.top_cash()
		var a: float = TAU * (WheelSheet.start_of(gold) + WheelSheet.share(gold) * 0.5) + ws._view.angle - PI / 2.0
		var tip: String = ws._view._get_tooltip(ws._view.size * 0.5 + Vector2.from_angle(a) * vr.size.x * 0.3)
		_ok(tip == "%s in cash. %d in 100." % [g.money_short(WheelSheet.prize(gold)), int(Data.WHEEL[gold][2])], "wheel: resting on a slice says its money and chance (%s)" % tip)
		kit.close_top()
		await create_timer(0.6).timeout
	# A Casino night the app closed on.
	if kit.desktop:
		main.show_page(0)
	else:
		while not main._stack.is_empty():
			main.pop()
			await create_timer(0.6).timeout
	await create_timer(0.8).timeout
	g.casino["night"] = 2
	g.casino["night_given"] = 1.0e4
	g.casino["chips"] = 8000.0
	g.ui["slots_free"] = {"id": "classic", "left": 10}
	kit._toast_q.clear()
	kit.drop_stale_toasts()
	for n in get_nodes_in_group("casino_screen"):   # Sol just opened: no casino built yet (a computer keeps its page)
		n.remove_from_group("casino_screen")
	for i in 4:
		g.night_tick()
	var said := _news_said()
	_ok(not g.night_active() and said.contains("Casino night ended") and said.contains("10 free spins"), "casino night: closed on, it says what came back (%s)" % said)
	await create_timer(0.5).timeout


func _disk() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(g.SAVE_PATH))


func _hand_in_hidden_tab() -> void:
	## Web: a tab hidden mid-hand (it may be closed there) saves what leaving
	## would pay; back again, the hand plays on and the file is the live game.
	_wipe_slots()
	g.reset_game()
	_grown()
	g.cash = 1.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.recalc()
	g.buy_chips(1.0e6)
	g.casino["chips"] = 1.0e6
	var lob = await _lobby()
	var pg = await _table(lob, "blackjack")
	pg._bet = 1.0e5
	for i in 20:   # a dealt blackjack is over at once: deal again
		g.casino["chips"] = 1.0e6
		pg._hold_until = 0
		pg._on_deal()
		if pg._bj.phase == "player":
			break
		await create_timer(4.0).timeout
	pg._bj.hands[0]["cards"] = [{"rank": "K", "suit": "hearts"}, {"rank": "K", "suit": "clubs"}]
	pg._bj.dealer = [{"rank": "10", "suit": "hearts"}, {"rank": "8", "suit": "clubs"}]
	var chips: float = g.chips()
	var won: float = float(g.counters.get("casino_won", 0.0))
	main._web_hide_save()
	_ok(is_equal_approx(float(_disk()["casino"]["chips"]), chips + 2.0e5), "hidden tab: the file holds what leaving pays (%d)" % int(_disk()["casino"]["chips"]))
	_ok(g.chips() == chips and float(g.counters.get("casino_won", 0.0)) == won and pg._bj.phase == "player", "hidden tab: the open hand isn't touched")
	if not main.has_method("_web_shown"):
		return
	main._web_shown()
	_ok(is_equal_approx(float(_disk()["casino"]["chips"]), chips), "tab back: the file is the live game again")
	main._web_hide_save()
	_ok(is_equal_approx(float(_disk()["casino"]["chips"]), chips + 2.0e5), "hidden again at once: saved as left again")
	main._web_shown()
	_leave(lob)
	await create_timer(0.8).timeout
	_ok(is_equal_approx(g.chips(), chips + 2.0e5) and is_equal_approx(float(_disk()["casino"]["chips"]), chips + 2.0e5), "then the hand pays once (%d)" % int(g.chips()))


func _autospin_away() -> void:
	## PC, Keep running when idle off: nobody there, no bets.
	g.casino["chips"] = 1.0e6
	var lob = await _lobby()
	var pg = await _table(lob, "classic")
	pg._start_auto(25)
	await create_timer(0.8).timeout
	_ok(pg.auto_on, "autospin: runs")
	g.desk_go_away()
	_ok(g.desk_away() and not pg.auto_on, "autospin: stops as the PC goes away")
	await create_timer(4.0).timeout
	var rounds := int(g.counters.get("casino_rounds", 0))
	await create_timer(4.0).timeout
	_ok(int(g.counters.get("casino_rounds", 0)) == rounds, "autospin: no more bets while away")
	kit._toast_q.clear()
	kit.drop_stale_toasts()
	g.note_input()
	await create_timer(0.3).timeout
	var said := _news_said()
	_ok(not pg.auto_on and said.contains("Autospin stopped while you were away"), "autospin: says so on coming back, and doesn't start by itself (%s)" % said)
	_leave(lob)
	await create_timer(0.8).timeout
