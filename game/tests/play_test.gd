extends "res://tests/screens_test.gd"
## Round 8: Earn, Business, Goals, Profile and the guide, each with the steps
## that showed the fault:
##   godot --headless --path game -s res://tests/play_test.gd
##   godot --headless --path game -s res://tests/play_test.gd -- --desktop


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = bool(kit.desktop)
	root.size = Vector2i(1440, 900) if desk else Vector2i(390, 844)
	g.demand_hold = true
	await _guide_steps()
	await _firms()
	_builds()
	_demand_kept()
	_old_save()
	_event_goals()
	await _pages()
	await _rich_settings()
	await _relayouts()
	await _deal_sheet()
	await _r12_buy_sheets()
	await _r12_last_month()
	await _r12_editor_took_it()
	await _r12_look_is_saved()
	_wrong_clock()
	if not desk:
		await _turned_elsewhere()
		await _turned_apps()
		await _rebirth_turned()
	else:
		await _pc_windows()
	await _sharp_text()
	await _small_words()
	await _rush_shown()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _fresh() -> void:
	## A new game with its guide on, in a new scene.
	if main != null and is_instance_valid(main):
		main.queue_free()
		await _settle(0.2)
	g.test_clock_s = 0.0
	g.note_input()   # someone is at the PC: a check that moved the clock on left it away (as if it had slept), and the next click only woke it
	g.reset_game(true)
	g.sim_time = -1.0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.8)


func _guide():
	for c in main.get_children():
		if c is Guide and not c.is_queued_for_deletion():
			return c
	return null


func _guide_steps() -> void:
	await _fresh()
	var gd = _guide()
	_ok(gd != null, "a new game has its guide")
	if gd == null:
		return
	g.taps = 30
	g.cash = 10.0
	await _settle(0.3)
	_ok(gd._step == 1 and gd._text.text.contains(" to "), "step 2 says how much to tap for (%s)" % gd._text.text)
	_ok(gd._step_target_raw() == "tower", "and rings the tower, not Level up (%s)" % gd._step_target_raw())
	# The Next line, with no income and the first company's price in cash.
	g.level = 2
	g.cash = 10.0
	g._ns_cache = {}
	var first: Dictionary = g.next_step()
	g.cash = maxf(3000.0, float(first["cost"]) + 100.0)
	g._ns_at = g.now() + 2.9   # just worked out
	await create_timer(1.3).timeout
	_ok(String(g.next_step()["text"]) != String(first["text"]), "the Next line moves on once you can pay (%s, then %s)" % [first["text"], g.next_step()["text"]])
	g.open_business("shop", "Sam's")
	await _settle(0.3)
	# The away card and Skip.
	if not desk:
		for sz in [Vector2i(360, 640), Vector2i(320, 568)]:
			root.size = sz
			g.away_unseen = true
			g.away_earned = 1234.0
			g.away_seconds = 7200.0
			main._pages[0].refresh()
			await _settle(0.4)
			var aw: Control = main._pages[0]._away
			_ok(aw.is_visible_in_tree() and not (gd._card.visible and gd._card.get_global_rect().intersects(aw.get_global_rect())), "at %d the guide is never over the away card" % sz.x)
			g.away_unseen = false
			main._pages[0].refresh()
			await _settle(0.4)
			_ok(gd._card.visible, "and it is back once that is gone")
		root.size = Vector2i(390, 844)
	else:
		for s in [["invest", 0], ["pc", main.SEC_PC]]:
			for i in Guide.STEPS.size():
				if String(Guide.STEPS[i][0]) == String(s[0]):
					gd._step = i
					g.ui["guide_step"] = i
			g.cash = 5000.0 if String(s[0]) == "pc" else 10.0
			main.show_page(int(s[1]))
			await _settle(0.5)
			var r: Rect2 = gd._ring
			if String(s[0]) == "invest":
				_ok(r.has_area() and r.intersects(main.nav_button(8).get_global_rect()), "with Property shut the invest step rings My PC (%s)" % r)
			else:
				var b: Control = null
				for x in main._pages[main._current].find_children("*", "BaseButton", true, false):
					if String(x.get("text")).begins_with("Buy"):
						b = x
				_ok(b != null and r.has_area() and r.intersects(b.get_global_rect()), "on My PC the PC step rings its Buy button (%s)" % r)
	# A reset at a late step.
	gd._step = 8
	g.ui["guide_step"] = 8
	await _settle(0.1)
	g.reset_game(true)
	await _settle(0.4)
	var g2 = _guide()
	_ok(g2 != null and g2._step == 0, "a reset starts the guide again (step %d)" % (g2._step + 1 if g2 != null else 0))


func _firms() -> void:
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g.unlock_all()
	g.cash = 1.0e12
	for id in ["shop", "shipping", "taxi", "food", "construction", "factory"]:
		g.open_business(id, "Sam's " + id)
		g.biz[id]["units"] = g.capacity(id)
	# A synergy stops with the company it comes from.
	g.biz["shipping"]["stage"] = 3
	_ok(g.buy_synergy("own_fleet"), "the lorry fleet is bought")
	var with_it: float = g.synergy_mult("shop")
	var bd = _page("business_detail").new("shipping")
	main._last_push_ms = -100000
	main.push(bd)
	await _settle(0.5)
	bd._on_sell()
	await _settle(0.4)
	var said := ""
	for l in main.find_children("*", "Label", true, false) + root.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text.contains("stops boosting"):
			said = l.text
	_ok(said.contains("Sam's shop"), "the Sell sheet says which company loses its boost (%s)" % said.replace("\n", " / "))
	while kit.close_top():
		await _settle(0.3)
	main._clear_stack()
	await _settle(0.3)
	g.sell_business("shipping")
	_ok(is_equal_approx(with_it, 1.3) and is_equal_approx(g.synergy_mult("shop"), 1.0), "and it stops when that company is sold")
	g.open_business("shipping", "Again")
	_ok(is_equal_approx(g.synergy_mult("shop"), 1.3), "and pays again once you own one again")
	# What a sale pays, all of it.
	var before: float = g.cash
	_ok(g.start_job("construction", 2) if g.job("construction").is_empty() else true, "a project runs")
	before = g.cash
	g.biz["construction"]["job"]["start"] = float(g.biz["construction"]["job"]["start"]) - 7200.0
	var got: float = g.sell_business("construction")
	_ok(got > 0.0 and absf((g.cash - before) - got) < 0.01 * got, "a sale returns all it paid, the job too (%s of %s)" % [g.money(got), g.money(g.cash - before)])
	# An open Compare card.
	var o: Array = []
	g.biz["taxi"]["units"] = 1
	for x in g.smart_biz_opts("taxi", 1.0e15):
		if String(x[1]) == "unit":
			o = x.duplicate()
	g.biz["taxi"]["units"] = 4   # dearer than when the card opened
	before = g.cash
	_ok(not o.is_empty() and not g.compare_buy(o) and g.cash == before, "an open Compare card never charges more than it shows")
	# Free managers and the head office medal.
	for u in Data.UPGRADES:
		if String(u[0]) != "mgr":
			g.upgrades[String(u[0])] = true
	g.upgrades.erase("mgr")
	var n0: float = g.metric("upgrades")
	g.grant_node("emp_b6")
	g.recalc()
	_ok(g.rb("mgr0") > 0.0 and g.metric("upgrades") == n0 + 1.0, "free managers count as Better managers (%d of %d)" % [int(g.metric("upgrades")), Data.UPGRADES.size()])
	g.rebirth["nodes"].erase("emp_b6")
	g.recalc()


func _builds() -> void:
	g.sim_time = -1.0
	var t: float = g.now()
	g.counters["clock_seen"] = t
	g.counters["jobs_seen"] = t
	g.cash = 1.0e12
	g.biz["taxi"]["units"] = g.capacity("taxi")
	g.biz["taxi"]["tw_at"] = 0.0
	# An offer made for this build, still open when it starts.
	g.deal = {"kind": "supplier", "id": "taxi", "value": 1.0, "title": "", "text": ""}
	_ok(g.start_expansion("taxi"), "an expansion starts")
	var len_s: float = g.expansion_left("taxi")
	g.accept_deal()
	_ok(float(g.biz["taxi"].get("discount", 1.0)) == 1.0, "an offer for this build can't be saved for the next")
	_ok(g.twist_lock_left("taxi") >= len_s - 1.0, "its trading spot can't change until it is built")
	# The clock goes back an hour, then on as usual.
	g._tick_jobs()
	g.test_clock_s -= 3600.0
	g._tick_jobs()
	_ok(g.expansion_left("taxi") <= len_s + 0.5, "clock back an hour: it still takes %d s (%d)" % [int(len_s), int(g.expansion_left("taxi"))])
	var waited := 0.0
	while g.expanding("taxi") and waited < 20000.0:
		g.test_clock_s += 30.0
		g._jobs_ms -= 30000   # thirty seconds with the game open
		waited += 30.0
		g._tick_jobs()
		g._finish_expansions()
	_ok(waited <= len_s + 31.0, "and is built in that time (%d s)" % int(waited))
	# Winding the clock on and back with the game shut still gives nothing.
	g.biz["taxi"]["units"] = g.capacity("taxi")
	g.biz["taxi"]["stage"] = 8
	g.biz["taxi"]["units"] = g.capacity("taxi")
	g.start_expansion("taxi")
	g._tick_jobs()
	g.test_clock_s += 3600.0
	g._tick_jobs()
	var left: float = g.expansion_left("taxi")
	for i in 5:
		g.test_clock_s -= 3600.0
		g._tick_jobs()
		g.test_clock_s += 3600.0
		g._tick_jobs()
	_ok(g.expansion_left("taxi") >= left - 5.0, "the clock back and on five times speeds nothing up (%d, %d s)" % [int(left), int(g.expansion_left("taxi"))])
	g.biz["taxi"]["exp_until"] = 0.0
	g.test_clock_s = 0.0
	g.counters["clock_seen"] = g.now()
	g.counters["jobs_seen"] = g.now()


func _demand_kept() -> void:
	g.demand_hold = false
	g.cash = 1.0e13
	for b in Data.BUSINESSES.slice(0, 9):
		if not g.biz.has(String(b["id"])):
			g.open_business(String(b["id"]), "Sam's")
	for id in g.biz.keys():
		g.biz[id].erase("dm_w")
	g._demand_w = -1
	var was: Dictionary = g.demand().duplicate()
	_ok(was.size() >= 2, "some companies are in demand or quiet (%d)" % was.size())
	# The quiet one fills up, then the game is closed and opened (its file read back).
	for id in was.keys():
		if float(was[id]) < 1.0:
			g.biz[id]["units"] = g.capacity(id)
			g.biz[id]["stage"] = 6
	g.biz = JSON.parse_string(JSON.stringify(g.biz))
	g._demand_w = -1
	g._demand = {}
	_ok(g.demand() == was, "a restart keeps them (%s, %s)" % [was, g.demand()])
	var hot := ""
	for id in was.keys():
		if float(was[id]) > 1.0:
			hot = id
	g.sell_business(hot)
	was.erase(hot)
	_ok(g.demand() == was, "and selling one passes its demand to nobody")
	# The Open market plan swings further (x2 and half): kept as it is too.
	var plan0 = g.counters.get("run_twist", 0.0)
	for i in Data.RUN_TWISTS.size():
		if String(Data.RUN_TWISTS[i]["id"]) == "market":
			g.counters["run_twist"] = float(i)
	for id in g.biz.keys():
		g.biz[id].erase("dm_w")
	g._demand_w = -1
	g._demand = {}
	was = g.demand().duplicate()
	g._demand_w = -1
	g._demand = {}
	_ok(was.values().has(float(Data.RUN_TWISTS[g.run_twist_i()]["hot"])) and g.demand() == was, "the Open market plan's demand is kept in full (%s, %s)" % [was, g.demand()])
	# A game put back inside the same window shows its own demand.
	var d: Dictionary = JSON.parse_string(JSON.stringify(g._code_dict()))
	var other: String = was.keys()[0]
	for id in d["biz"].keys():
		d["biz"][id]["dm"] = 2.0 if id == other else 1.0
	var raw := JSON.stringify(d).to_utf8_buffer()
	_ok(g.restore_code(g.BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))) and g.demand() == {other: 2.0}, "a game put back has its own demand (%s)" % g.demand())
	g.counters["run_twist"] = plan0
	g._demand_w = -1
	g._demand = {}
	# Selling a company takes its offer with it (one still here: which was sold above goes by the hour).
	var gone := "factory" if g.biz.has("factory") else "food"
	g.deal = {"kind": "supplier", "id": gone, "value": 1.0, "title": "", "text": ""}
	g.sell_business(gone)
	_ok(not g.biz.has(gone) and g.deal.is_empty(), "a sold company's offer goes with it")
	g.demand_hold = true


func _event_goals() -> void:
	var keep: Dictionary = g.biz.duplicate(true)
	for id in g.biz.keys():
		g.biz[id]["stage"] = Data.MAX_STAGE
		g.biz[id]["exp_until"] = 0.0
	var bad: Array = []
	for i in 12:
		g.sim_time = float(Time.get_unix_time_from_datetime_dict({"year": 2031, "month": i + 1, "day": 1, "hour": 12, "minute": 0, "second": 0}))
		g.counters["ev_key"] = -1.0
		g.city_tick()
		var ms := {}
		for go in g.city_event()["goals"]:
			ms[String(go[0])] = true
		if ms.has("expansions") or ms.size() != 3:
			bad.append(g.city_event()["name"])
	_ok(bad.is_empty(), "with nothing left to expand no city event asks for it (%s)" % str(bad))
	var rc = g.rebirth.get("count", 0)
	g.rebirth["count"] = 2
	bad = []
	for dp in range(5, 32):
		g.counters["days_played"] = float(dp)
		g.counters["w1_day"] = -1.0
		if g.week_event().is_empty():
			continue
		g.week_tick()
		var ms := {}
		for go in g.week_event()["goals"]:
			ms[String(go[0])] = true
		if ms.has("expansions") or ms.has("rivals") or ms.size() != 3:
			bad.append(g.week_event()["name"])
	_ok(g.days_played() == 31 and bad.is_empty(), "nor an event day, nor for a new rival after a rebirth (%s)" % str(bad))
	g.rebirth["count"] = rc
	var asked := false
	for i in g.biz.keys():
		g.biz[i]["stage"] = Data.MAX_STAGE - 1   # 48 hours each
	for t in g._daily_pool():
		asked = asked or String(t["id"]) == "expand"
	_ok(not asked, "a day's list never asks for a build that takes two")
	# A month's list made on its last day.
	g.sim_time = float(Time.get_unix_time_from_datetime_dict({"year": 2031, "month": 8, "day": 31, "hour": 10, "minute": 0, "second": 0}))
	bad = []
	for i in 40:
		g.monthly = {}
		g._ensure_monthly()
		for t in g.monthly["tasks"]:
			if float(t["goal"]) > float({"sun": 4, "deal": 6, "taps": 3000, "expand": 3, "units": 60, "invest": 20}.get(String(t["id"]), 1.0e9)):
				bad.append(t["text"])
	_ok(bad.is_empty(), "a list made on the 31st asks for nothing that can't be done (%s)" % str(bad.slice(0, 3)))
	g.biz = keep
	g.monthly = {}
	g.sim_time = -1.0
	g.recalc()


func _pages() -> void:
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g.unlock_all()
	g.cash = 1.0e9
	g.open_business("shop", "Sam's")
	g.sun_day = g._today()
	g.sun_count = 4
	_ok(_page("achievements_page").suns_today() == 0, "suns that came and went aren't caught (%d)" % _page("achievements_page").suns_today())
	if not desk:
		var rp = _page("records_page").new()
		main._last_push_ms = -100000
		main.push(rp)
		await _settle(0.5)
		var seen := false
		for l in rp.find_children("*", "Label", true, false):
			seen = seen or (l.text == "Past runs" and l.is_visible_in_tree())
		_ok(not seen, "no Past runs heading before a rebirth")
		# 1.13: records still to set fold into one row; a tap lists them.
		var unset: int = g.records().slice(1).filter(func(r): return float(r[1]) <= 0.0).size()
		var on := func() -> int: return rp._rows.filter(func(r): return r.visible).size()
		_ok(unset > 0 and rp._unset.visible and rp._unset.title_l.text == RecordsPage.more_text(unset) and on.call() == rp._rows.size() - unset, "Records: %s, %d set" % [rp._unset.title_l.text, on.call()])
		rp._unset.pressed.emit()
		_ok(on.call() == rp._rows.size(), "a tap lists the ones to set")
		rp._unset.pressed.emit()
		_ok(on.call() == rp._rows.size() - unset, "and folds them again")
		main._clear_stack()
	else:
		var rd = _page("records_page").new()
		main._last_push_ms = -100000
		main.push(rd)
		await _settle(0.5)
		var ub: Button = rd._dt.row_button("unset")
		_ok(ub != null and rd._dt.row_count() == g.records().slice(1).filter(func(r): return float(r[1]) > 0.0).size() + 2 and ub.tooltip_text != "", "Records on a PC: the ones to set are one row, named in its tooltip (%s)" % (ub.tooltip_text if ub != null else ""))
		main._clear_stack()
		await _settle(0.3)
	# 1.13: To claim lists three, then "Show N more".
	var rw_keep: Array = g.rewards.duplicate(true)
	g.rewards = []
	for i in 5:
		g.rewards.append({"key": "t:%d" % i, "kind": "goal", "title": "Goal %d" % i, "amount": 5.0})
	var cl := ClaimList.new()
	root.add_child(cl)
	await _settle(0.2)
	var says: Array = cl._card.find_children("*", "Row", true, false).filter(func(r): return not r.is_queued_for_deletion()).map(func(r): return r.title_l.text)
	_ok(says.size() == 4 and says[3] == "Show 2 more", "To claim lists three, then the rest (%s)" % str(says))
	cl.queue_free()
	g.rewards = rw_keep
	# Best income counts what videos pay, as the income shown does.
	g.recalc()
	g.videos.append({"state": "live", "pot": 1.0e9, "age": 0.0, "rpm": 5.0, "views": 0.0, "earned": 0.0, "likes": 0.0, "likes_pot": 0.0, "subs": 0.0, "subs_pot": 0.0, "id": -1, "topic": "", "title": "", "len": 3, "q": 50})
	var shown: float = g.income_shown_h()
	g.counters["best_income"] = 0.0
	g._check_timer = 1.0
	g._process(0.01)
	g.videos.pop_back()
	_ok(shown > g.income_per_hour * 1.05 and float(g.counters.get("best_income", 0.0)) > g.income_per_hour * 1.02, "the best income record counts videos (%s, shown %s, companies %s)" % [g.money_short(float(g.counters.get("best_income", 0.0))), g.money_short(shown), g.money_short(g.income_per_hour)])
	# Goals open with day 1's gift just filled: it still says so.
	g.unlocks["open"].erase("goals")
	g.unlocks["seen"].erase("goals")
	for u in g.unlocks["open"].keys():
		g.unlocks["seen"][u] = true
	g.calendar = {"box": 1, "day": g._today(), "week": 0}
	g._unlock_set("goals")
	_ok(g.unlock_new() == "goals", "Goals opening is said even with the first gift just filled")
	# The megaproject's line while a company is missing.
	g.mega[String(Data.MEGAPROJECTS[0]["id"])] = {"stage": 0, "until": g.now() + 43200.0, "perk": ""}
	var line: String = _page("mega_page").status_line(false)
	_ok(not line.contains("Own every company"), "a stage being built shows its time without every company (%s)" % line)
	g.mega = {}
	# The event card: the computer says click; a won day shows the city event.
	g.sim_time = float(Time.get_unix_time_from_datetime_dict({"year": 2031, "month": 1, "day": 3, "hour": 12, "minute": 0, "second": 0}))
	g.counters["days_played"] = 12.0
	g.counters["w1_day"] = -1.0
	g.week_tick()
	g.city_tick()
	var card = _page("city_event_card").new()
	root.add_child(card)
	await _settle(0.2)
	card.refresh()
	var words := ""
	for r in card._rows:
		words += String(r[0].text) + ". "
	_ok(not desk or not words.contains("Tap "), "the event card speaks the computer's words (%s)" % words)
	g.counters["evd_won"] = 12.0
	card.refresh()
	_ok(card._title.text == String(g.city_event()["name"]), "a won event day gives the card back to the city event (%s)" % card._title.text)
	card.queue_free()
	g.sim_time = -1.0
	await _settle(0.2)


func _rich_settings() -> void:
	## Settings for a rich player: the Smart spend preview is worked out now
	## and then, never on every refresh.
	for b in Data.BUSINESSES:
		g.cash = 1.0e17
		if not g.biz.has(String(b["id"])):
			g.open_business(String(b["id"]), "Sam's")
		g.biz[String(b["id"])]["stage"] = 6
	g.cash = 4.5e15
	g.recalc()
	var st = null
	if desk:
		await _section(main.SEC_SETTINGS)
		st = main._pages[main._current]
		st.show_tab(3)
	else:
		st = _page("settings_page").new()
		main._last_push_ms = -100000
		main.push(st)
	await _settle(0.8)
	_ok(st._smart != null and st._smart.preview.text.begins_with("Next press: £"), "Settings shows the next press (%s)" % st._smart.preview.text)
	var t0 := Time.get_ticks_usec()
	for i in 40:
		st.refresh()
	var each := float(Time.get_ticks_usec() - t0) / 40000.0
	var t1 := Time.get_ticks_usec()
	g.smart_preview_text(0.5, st._smart.value)
	var one := float(Time.get_ticks_usec() - t1) / 1000.0
	_ok(each < one * 0.25, "40 refreshes don't work it out 40 times (%.1f ms each, the sum alone takes %.1f)" % [each, one])
	var k0: int = st._smart._preview_key()
	g.set_model("shop", 2 if g.model_of("shop") != 2 else 0)
	var k1: int = st._smart._preview_key()
	g.biz["shop"]["discount"] = 0.75
	_ok(k0 != k1 and k1 != st._smart._preview_key(), "a new unit model or a supplier's discount asks for a new one")
	g.biz["shop"]["discount"] = 1.0
	# It still follows a real change.
	st._smart._pv_next = 0.0
	var was: String = st._smart.preview.text
	g.cash = 5.0e8
	st.refresh()
	_ok(st._smart.preview.text != was, "and it follows your cash (%s)" % st._smart.preview.text)


func _relayouts() -> void:
	## Kit.layout_soon: a layout that always asks for another can't freeze a frame.
	var n := [0, 0]
	var again: Callable
	var box := {}
	again = func():
		n[0] += 1
		if n[0] < 5000:
			kit.layout_soon(box["fn"])
	box["fn"] = again
	var stops: int = kit.relayout_stops
	kit.layout_soon(again)
	kit.layout_soon(again)   # asked twice before it ran: once
	await process_frame
	await process_frame
	_ok(n[0] >= 1 and n[0] <= kit.RELAYOUT_MAX * 2 and kit.relayout_stops > stops, "a layout that never settles is stopped (%d passes)" % n[0])
	var once := func(): n[1] += 1
	kit.layout_soon(once)
	kit.layout_soon(once)
	await process_frame
	await process_frame
	_ok(n[1] == 1, "one that settles runs once for two asks (%d)" % n[1])
	box.clear()


func _press(text: String) -> bool:
	for b in kit.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree() and not b.is_queued_for_deletion():
			(b as Button).pressed.emit()
			return true
	return false


func _hears(words: String) -> bool:
	## A toast with these words, shown or next in line, within 0.8 s.
	for i in 16:
		if kit._toast != null and is_instance_valid(kit._toast) and String(kit._toast.get_meta("text", "")).contains(words):
			return true
		if kit._toast_q.any(func(q): return String(q[0]).contains(words)):
			return true
		await create_timer(0.05).timeout
	return false


func _deal_sheet() -> void:
	## r11: a sheet left open past its offer's 30 minutes took the next offer.
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g.unlock_all()
	for id in ["taxi", "shipping"]:
		_open_firm(id)
		g.biz[id]["units"] = 7
	g.cash = 1.0e12
	g.recalc()
	var buyer := {"kind": "buyer", "id": "shipping", "value": 1.73e6, "model": 1, "title": "A buyer for one Van", "text": "They pay", "yes": "Sell for £1.73M"}
	var order := {"kind": "order", "id": "taxi", "value": 1.0e11, "title": "Quick deal", "text": "Pay now", "yes": "Pay £100B"}
	var other := {"kind": "buyer", "id": "taxi", "value": 2.0e6, "model": 1, "title": "A buyer for one Taxi", "text": "They pay", "yes": "Sell for £2M"}
	for how in ["Sell for £1.73M", "No thanks", "swiped away"]:
		for next in [order, other, {}]:
			while kit.close_top():
				await create_timer(0.3).timeout
			await _settle(0.8)
			kit._toast_q.clear()
			if kit._toast != null and is_instance_valid(kit._toast):
				kit._toast.set_meta("text", "")   # an earlier round's words don't count
			g.deal = buyer.duplicate()
			g.deal["age"] = 1500.0   # it has waited 25 minutes
			main.open_waiting_deal()
			await _settle(0.8)
			var up: bool = kit.has_open()
			g.deal_wait = 1.0e9
			g.tick_deals(400.0)
			var ran_out: bool = g.deal.is_empty()
			g.deal = next.duplicate()   # the next one comes
			var cash0: float = g.cash
			var units := [int(g.biz["taxi"]["units"]), int(g.biz["shipping"]["units"])]
			var owed: int = g.payouts.size()
			if how == "swiped away":
				kit.close_top()
			else:
				_ok(_press(how), "deal sheet: (setup) %s pressed" % how)
			var told := await _hears("That offer has gone")
			await _settle(0.8)
			var what := "deal sheet, its offer gone, %s next, %s" % [next.get("title", "nothing"), how]
			_ok(up and ran_out and g.cash < cash0 + 1.0e5 and g.cash >= cash0 and g.payouts.size() == owed and units == [int(g.biz["taxi"]["units"]), int(g.biz["shipping"]["units"])],
				"%s: nothing bought or sold (£%.0f)" % [what, g.cash - cash0])
			var left: Dictionary = g.deal.duplicate()
			left.erase("age")   # (it ages as it waits)
			_ok(left == next, "%s: the next offer still waits" % what)
			if how.begins_with("Sell"):
				_ok(told, "%s: and it says so" % what)
	# The one shown is still taken, older by a few minutes or not.
	g.deal = order.duplicate()
	g.deal["age"] = 0.0
	main.open_waiting_deal()
	await _settle(0.8)
	g.tick_deals(300.0)
	var had: float = g.cash
	_press("Pay · £100B")
	await _settle(0.5)
	_ok(g.deal.is_empty() and g.payouts.size() > 0 and absf(had - g.cash - 1.0e11) < 1.0e6, "deal sheet: the offer it shows is taken")
	await _job_sheet()
	while kit.close_top():
		await create_timer(0.3).timeout
	g.test_clock_s = 0.0
	g.payouts = []


func _btn(starts: String) -> Button:
	for b in kit.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(starts) and (b as Button).is_visible_in_tree() and not b.is_queued_for_deletion():
			return b
	return null


func _r12_buy_sheets() -> void:
	## r12: a buy sheet's "Need £X more" stayed off once the cash came in, and
	## with the cash gone again Buy closed the sheet without a word.
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g.unlock_all()
	_open_firm("shop")
	g._pc_grant(["stocks", "pip"])
	var inv: int = main.SEC_PROPERTY if desk else 2
	if desk:
		main._gate_sidebar()
	main.show_page(inv)   # (made when first shown)
	await _settle(0.5)
	g.biz.clear()   # no income: the cash is what the check says
	g.recalc()
	# The company page's links and Compare: companies of their own, that earn nothing.
	var link := String(Data.SYNERGIES[1][0])
	for id in [String(Data.SYNERGIES[1][2]), String(Data.SYNERGIES[1][4])]:
		_open_firm(id)
		g.biz[id]["stage"] = int(Data.SYNERGIES[1][3])
	var firm = load("res://scripts/business_detail.gd").new(String(Data.SYNERGIES[1][4]))
	var cmp = load("res://scripts/compare_page.gd").new()
	for p in [firm, cmp]:
		main.add_child(p)
		p.visible = false
	var opens := {
		"Pip": func(): load("res://scripts/bot_trader.gd").on_bot(1),
		"Auto clicker": func(): main._pages[0]._on_auto(),
		"Head office": func(): load("res://scripts/head_office_page.gd")._on_tap(String(Data.UPGRADES[Data.UPGRADES.size() - 1][0])),
		"Away time": func(): load("res://scripts/head_office_page.gd")._on_away(),
		"Property": func(): main._pages[inv]._property(0),
		"Company link": func(): firm._on_synergy(link, Row.new("", "", false)),
		"Compare": func():
			cmp.refresh()
			cmp._tap(0),
	}
	for what in opens.keys():
		while kit.close_top():
			await create_timer(0.3).timeout
		await _settle(0.6)
		g.cash = 1.0
		(opens[what] as Callable).call()
		await _settle(0.7)
		var b := _btn("Need ")
		_ok(b != null and b.disabled, "buy sheet, %s: (setup) short of cash" % what)
		if b == null:
			continue
		var look = b.get_theme_stylebox("normal").bg_color
		g.cash = 1.0e15
		await _settle(0.8)
		_ok(not b.disabled and b.text.contains(" · £") and b.get_theme_stylebox("normal").bg_color != look, "buy sheet, %s: cash arrives, it can be bought (%s)" % [what, b.text])
		g.cash = 1.0
		b.pressed.emit()   # before it catches up
		_ok(await _hears("Need £") and g.cash <= 2.0, "buy sheet, %s: the cash gone again, it says so" % what)
	# Opened short of cash ("Need £X more"), it is a price button all the same:
	# the second tap of a slow double tap, on the same spot, doesn't pay.
	for same in [true, false]:
		while kit.close_top():
			await create_timer(0.3).timeout
		await _settle(0.6)
		g.cash = 1.0
		var bought := [0]
		kit._press_pos = Vector2(100, 100)
		kit.sheet("Buy it?", "", [kit.buy_action(500.0, func(): bought[0] += 1)])
		g.cash = 1.0e6
		await _settle(0.8)
		kit._stack.back()["root"].set_meta("opened_ms", Time.get_ticks_msec() - 500)   # half a second after it opened
		kit._press_ms = Time.get_ticks_msec()
		if not same:
			kit._press_pos = Vector2(100, 400)
		_btn("Buy · ").pressed.emit()
		await _settle(0.5)
		_ok(bought[0] == (0 if same else 1), "buy sheet: a tap half a second on, %s, %s" % (["on the same spot", "doesn't pay"] if same else ["on the button", "pays"]))


func _r12_last_month() -> void:
	## r12: a monthly goal finished but not claimed had no Claim once the
	## month turned (its row is gone, and "To claim" hid it).
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g.unlock_all()
	_open_firm("shop")
	g._ensure_monthly()
	var t: Dictionary = g.monthly["tasks"][1]
	g._task_progress(String(t["id"]), int(t["goal"]))
	var key := String(t.get("key", ""))
	var amt := float(g.reward_for(key).get("amount", 0.0))
	if desk:
		main._gate_sidebar()
		main.show_page(main.SEC_GOALS)
	else:
		main.push(load("res://scripts/goals_page.gd").new())
	await _settle(0.8)
	var lists: Array = main.find_children("*", "", true, false).filter(func(n): return n is GoalsPage.GoalsClaims)
	var shows := func() -> int: return lists[0]._mine().filter(func(r): return String(r["key"]) == key).size()
	_ok(amt > 0.0 and lists.size() == 1 and shows.call() == 0, "last month: this month's done goal has its own Claim only (£%.0f, %d)" % [amt, lists.size()])
	g.monthly["month"] = int(g.monthly["month"]) - 1   # the month turns
	g._ensure_monthly()
	g.changed.emit()
	await _settle(0.8)
	_ok(shows.call() == 1 and lists[0].is_visible_in_tree(), "last month: once it turns, To claim has it")
	if not desk:
		main.pop()
	await _settle(0.5)


func _r12_look_is_saved() -> void:
	## r12: a new taskbar colour or wallpaper was lost if the app was closed hard.
	await _fresh()
	var st = load("res://scripts/pc/pc_style.gd")
	var id := String(Data.PC_ACCENTS[Data.PC_ACCENTS.size() - 1]["id"])
	st.set_accent(id)
	var on_disk = JSON.parse_string(FileAccess.get_file_as_string(g.SAVE_PATH))
	_ok(on_disk is Dictionary and String((on_disk["ui"] as Dictionary).get("pc_accent", "")) == id, "PC look: a new colour is saved at once")
	var wall := ""
	for w in Data.PC_WALLPAPERS:
		if st.owned(String(w["id"])) and st.current() != String(w["id"]):
			wall = String(w["id"])
	_ok(wall != "" and st.use(wall), "PC look: (setup) another wallpaper you own (%s)" % wall)
	on_disk = JSON.parse_string(FileAccess.get_file_as_string(g.SAVE_PATH))
	_ok(on_disk is Dictionary and String((on_disk["ui"] as Dictionary).get("pc_wall", "")) == wall, "PC look: a new wallpaper is saved at once")


func _r12_editor_took_it() -> void:
	## r12: Delete on a recording the hired editor took meanwhile said nothing.
	await _fresh()
	var ed = load("res://scripts/pc/apps/pc_editor.gd").new()
	main.add_child(ed)
	await _settle(0.3)
	g.recordings.append({"id": 987, "topic": "cooking", "len": 1, "q": 50})
	ed._ask_delete(987)
	await _settle(0.7)
	g.recordings.clear()
	_ok(_press("Delete"), "editor: (setup) Delete pressed once the editor has it")
	_ok(await _hears("Nothing was deleted"), "editor: it says why nothing was deleted")
	ed.queue_free()
	await _settle(0.4)


func _job_sheet() -> void:
	## r11: the same cargo at another pay is another job.
	var was: Array = g.job_offers("shipping")
	var idx := -1
	for w in 4000:
		g.test_clock_s += Data.OFFERS_EVERY_S
		var then: Array = g.job_offers("shipping")
		for i in then.size():
			if then[i]["name"] == was[i]["name"] and then[i]["pay_h"] != was[i]["pay_h"]:
				idx = i
		if idx >= 0:
			break
	var later: float = g.test_clock_s
	g.test_clock_s = 0.0
	g.counters["clock_seen"] = g.now()
	var pg = load("res://scripts/business_detail.gd").new("shipping")
	main.push(pg)
	await _settle(0.8)
	pg._on_job(idx)
	await _settle(0.8)
	g.test_clock_s = later
	_ok(idx >= 0 and _press("Start"), "job sheet: (setup) Start pressed once the same cargo is back at another pay")
	g.test_clock_s = 0.0   # back before a frame passes: a jump on is a PC that slept
	var told := await _hears("Those jobs have changed")
	_ok(g.job("shipping").is_empty() and told, "job sheet: a job it didn't show isn't started, and it says so")
	g.test_clock_s = 0.0
	g.counters["clock_seen"] = g.now()
	await _settle(0.8)
	pg._on_job(0)
	await _settle(0.8)
	_press("Start")
	_ok(not g.job("shipping").is_empty(), "job sheet: the job it shows is")
	main.pop()
	await _settle(0.5)


func _open_firm(id: String) -> void:
	g.cash = maxf(g.cash, 1.0e13)
	g.open_business(id, "Sam's " + id)


func _old_save() -> void:
	## v58: a save from before it (no exp_len, dm or dm_w), a build under way.
	# _demand_kept sells whichever company is in demand, and that goes by the date.
	if not g.biz.has("taxi"):
		_open_firm("taxi")
	g.biz["taxi"]["units"] = g.capacity("taxi")
	g.biz["taxi"]["stage"] = 3
	g.biz["taxi"]["units"] = g.capacity("taxi")
	_ok(g.start_expansion("taxi"), "a build runs as the old save is made")
	var left: float = g.expansion_left("taxi")
	var cash0: float = g.cash
	var stages := {}
	var d: Dictionary = JSON.parse_string(JSON.stringify(g._code_dict()))
	d["version"] = 57
	for id in d["biz"].keys():
		stages[id] = [int(d["biz"][id]["stage"]), int(d["biz"][id]["units"])]
		for k in ["exp_len", "dm", "dm_w"]:
			d["biz"][id].erase(k)
	var m: Dictionary = g._migrate(d.duplicate(true))
	_ok(int(m["version"]) == g.SAVE_VERSION and g.SAVE_VERSION >= 58, "a v57 save moves up to v%d" % int(m["version"]))
	var raw := JSON.stringify(d).to_utf8_buffer()
	var code: String = g.BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
	_ok(g.restore_code(code), "and loads (%s)" % g.restore_error)
	var same: bool = g.biz.size() == stages.size()
	for id in stages.keys():
		same = same and g.biz.has(id) and int(g.biz[id]["stage"]) == int(stages[id][0]) and int(g.biz[id]["units"]) == int(stages[id][1])
	_ok(same and absf(g.cash - cash0) <= maxf(1.0, cash0 * 0.001), "with every company and the cash as they were")
	_ok(absf(g.expansion_left("taxi") - left) < 5.0 and g.expansion_total("taxi") >= g.expansion_left("taxi"), "its build goes on as before (%d s, was %d)" % [int(g.expansion_left("taxi")), int(left)])
	g.biz["taxi"]["exp_until"] = 0.0


func _turned_elsewhere() -> void:
	## The phone turned sideways on another tab: Earn still has its tower.
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g.cash = 100.0
	for t in [1, 4]:
		for sz in [[Vector2i(390, 844), Vector2i(844, 390)], [Vector2i(320, 568), Vector2i(568, 320)]]:
			root.size = sz[0]
			main.show_page(0)
			await _settle(0.7)
			main.show_page(t)
			await _settle(0.7)
			root.size = sz[1]
			await _settle(0.8)
			main.show_page(0)
			await _settle(0.7)
			var e = main._pages[0]
			_ok(e._card.is_visible_in_tree() and e._card.size.y > 60.0, "turned to %s on tab %d: Earn has its tower (Next row %s, tower %s %s)" % [sz[1], t, e._next.visible, e._card.visible, e._card.size])
	root.size = Vector2i(390, 844)
	main.show_page(0)
	await _settle(0.5)


func _wrong_clock() -> void:
	## r10: money put away while the clock was ahead, and a clock wrong twice.
	g.reset_game(true)
	g.unlock_all()
	g._pc_grant(["stocks", "wallet"])
	g.cash = 1.0e12
	g.coins["BTC"] = {"qty": 2.0, "cost": 100.0}
	var day := 86400.0
	g.test_clock_s = 30.0 * day
	g._see_clock(g.now())
	g.stake("BTC", 1.0)
	g.open_term(1, 1000.0)
	g.payouts.append({"amount": 5.0, "at": g.now() + g.ORDER_PAY_S, "id": "shop"})
	g.test_clock_s = 0.0
	g._see_clock(g.now())
	var term_h: float = (float(g.bank["terms"][0]["ends"]) - g.now()) / 3600.0
	_ok(absf(g.stake_left("BTC") / 3600.0 - Data.STAKE_LOCK_H) < 0.1 and absf(term_h - 24.0) < 0.1 and float(g.next_payout()["left"]) <= g.ORDER_PAY_S,
		"clock put right: an order, a coin lock and a 1-day term wait their own length (%.0f h, %.0f h, %.1f h)" % [float(g.next_payout()["left"]) / 3600.0, g.stake_left("BTC") / 3600.0, term_h])
	# A day back (no pull): the lock is as long as it was, or going back and forward would free it.
	var until: float = g.coins["BTC"]["stake_until"]
	g.test_clock_s = -day
	g._see_clock(g.now())
	g.test_clock_s = 0.0
	_ok(g.coins["BTC"]["stake_until"] == until, "clock back a day and forward: the lock is not shorter")
	# Wrong a second time, days ahead: put right, it mends itself after 30 dates.
	g.test_clock_s = 400.0 * day
	g._see_clock(g.now())
	g.streak_day = g._today()
	g.test_clock_s = 5.0 * day
	for i in 50:
		g._see_clock(g.now())
		g.test_clock_s += day if i % 2 == 0 else -day   # the same two dates, over and over
	_ok(g.clock_behind_s() > 300.0 * day, "clock wrong twice: moving it back and forth doesn't end the wait")
	var n := 0
	while g.clock_behind_s() > 8.0 * day and n < 60:
		n += 1
		g.test_clock_s = (5.0 + n) * day
		g._see_clock(g.now())
	_ok(n >= 25 and n <= 31 and g.streak_day <= g._today(), "clock wrong twice: it is put right after about 30 days (%d)" % n)
	# The same for a game that came from a device with a fast clock.
	g.reset_game(true)
	g._use_pull()
	g.test_clock_s = 0.0
	g.streak_day = g._today() + 400
	n = 0
	while g.streak_day > g._today() and n < 60:
		n += 1
		g.test_clock_s = n * day
		g._days_from_elsewhere()
	_ok(n >= 25 and n <= 32, "a second game from a fast device: put right after about 30 days (%d)" % n)
	g.test_clock_s = 0.0
	g.reset_game(true)


func _mouse_at(p: Vector2, how: String) -> void:
	## A real mouse event: "down", "up", or "to" (moved with the button held).
	var e: InputEventMouse
	if how == "to":
		e = InputEventMouseMotion.new()
		(e as InputEventMouseMotion).relative = Vector2.ONE
	else:
		e = InputEventMouseButton.new()
		(e as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
		(e as InputEventMouseButton).pressed = how == "down"
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if how != "up" else 0
	e.position = p
	e.global_position = p
	root.push_input(e, true)
	await process_frame


func _pc_windows() -> void:
	## r10: My PC's windows when the desktop changes size, and the taskbar.
	await _fresh()
	if _guide() != null:
		_guide().finish()
	load("res://scripts/pc/pc_boot.gd").shown = true
	g._pc_grant(["notes", "speed", "stocks", "studio"])
	root.size = Vector2i(1440, 900)
	main.open_pc()
	await _settle(0.8)
	var sh = main._pages[8].shell
	sh.open_app("notes")
	await _settle(0.5)
	var a = sh.window_of("notes")
	a.position = Vector2(sh.layer.size.x - a.size.x - 10.0, 200.0)
	var p0: Vector2 = a.position
	for v in [Vector2i(2560, 1440), Vector2i(1440, 900), Vector2i(3440, 1440), Vector2i(1440, 900)]:
		root.size = v
		await _settle(0.6)
		_ok(a.position.distance_to(p0) < 2.0, "My PC: a window stays put when the game's window goes to %s (%s, was %s)" % [v, a.position, p0])
	root.size = Vector2i(1024, 640)
	await _settle(0.6)
	_ok(Rect2(Vector2.ZERO, sh.layer.size).encloses(Rect2(a.position, a.size)) and a.position != p0, "My PC: a smaller desktop still brings it in")
	root.size = Vector2i(1440, 900)
	await _settle(0.6)
	_ok(a.position.distance_to(p0) < 2.0, "My PC: and it goes back when there is room again (%s)" % a.position)
	main.push(load("res://scripts/profile_page.gd").new())
	await _settle(0.8)
	var pushed: Vector2 = a.position
	main.pop()
	await _settle(0.8)
	_ok(pushed != p0 and a.position.distance_to(p0) < 2.0, "My PC: the side panel closes and the window is back where it was (%s)" % a.position)
	# Moved on a small desktop: that is its place now.
	root.size = Vector2i(1024, 640)
	await _settle(0.6)
	a.position = Vector2(30, 20)
	root.size = Vector2i(1440, 900)
	await _settle(0.6)
	_ok(a.position == Vector2(30, 20), "My PC: moved by the player since, it stays there (%s)" % a.position)
	# Maximised, then the game's window changes, then back.
	sh.open_app("stocks")
	await _settle(0.5)
	var s = sh.window_of("stocks")
	var big: Vector2 = s.size
	s.set_max(true)
	root.size = Vector2i(1024, 640)
	await _settle(0.6)
	s.set_max(false)
	await _settle(0.3)
	_ok(s.size.x < sh.layer.size.x - 8.0, "My PC: back from maximised on a smaller desktop it is smaller than the desktop (%s of %s)" % [s.size, sh.layer.size])
	s.set_max(true)
	root.size = Vector2i(1920, 1080)
	await _settle(0.6)
	s.set_max(false)
	await _settle(0.3)
	_ok(s.size.x >= big.x and s.size.y >= big.y, "My PC: and its usual size on a bigger one (%s, was %s)" % [s.size, big])
	sh.close_window(s)
	# A window hanging under the taskbar: a click on a button there is for the button.
	root.size = Vector2i(1440, 900)
	await _settle(0.6)
	sh.open_app("speed")
	await _settle(0.5)
	var b = sh.window_of("speed")
	var tb: Control = sh.taskbar.window_button(a)
	var at: Vector2 = a.global_position + Vector2(120, 16)
	var to := Vector2(tb.global_position.x + 80.0, sh.layer.get_global_rect().end.y - 74.0)
	await _mouse_at(at, "down")
	await _mouse_at(at.lerp(to, 0.5), "to")
	await _mouse_at(to, "to")
	await _mouse_at(to, "up")
	await _settle(0.7)
	sh.focus_window(b)
	await _settle(0.7)
	var btn := tb.get_global_rect().get_center()
	_ok(a.get_global_rect().has_point(btn) and sh.focused == b, "My PC: (setup) Notepad hangs over its own taskbar button, behind")
	await _mouse_at(btn, "down")
	await _mouse_at(btn, "up")
	await _settle(0.7)
	_ok(a.visible and sh.focused == a, "My PC: its taskbar button brings it to the front")
	sh.focus_window(b)
	await _settle(0.7)
	btn = sh.taskbar.window_button(b).get_global_rect().get_center()
	await _mouse_at(btn, "down")
	await _mouse_at(btn, "up")
	await _settle(0.7)
	_ok(not b.visible, "My PC: the front window's button minimises it")
	sh.open_app("studio")
	await _settle(0.5)
	_ok(sh.window_of("studio").min_size().x >= 410.0, "My PC: Studio can't be made narrower than its page")
	# The Start menu, open while the screen shrinks: Turn off stays in reach.
	root.size = Vector2i(1920, 1080)
	await _settle(0.6)
	sh.toggle_menu()
	await _settle(0.4)
	_ok(is_instance_valid(sh.menu) and sh.menu.panel != null, "My PC: (setup) the Start menu is open")
	root.size = Vector2i(1024, 640)
	await _settle(0.6)
	_ok(not is_instance_valid(sh.menu), "My PC: a smaller desktop closes the Start menu")
	sh.toggle_menu()
	await _settle(0.4)
	_ok(is_instance_valid(sh.menu) and sh.menu.panel.get_global_rect().end.y <= sh.taskbar.global_position.y + 1.0 and sh.menu.panel.get_global_rect().position.y >= 0.0, "My PC: opened again, all of it fits")
	sh.toggle_menu()
	for id in ["stocks", "pip", "wallet", "miner", "camera", "editor", "tube", "mail", "landfall", "installer", "computer", "bin", "personalise"]:
		g._pc_grant([id])
		sh.open_app(id)
		await _settle(0.15)
	var last: Rect2 = sh.taskbar.window_button(sh.windows().back()).get_global_rect()
	_ok(sh.windows().size() >= 16 and last.end.x <= sh.taskbar._tray.global_position.x, "My PC: every open window's button is clear of the clock (%d windows)" % sh.windows().size())
	sh._close_all()
	root.size = Vector2i(1440, 900)
	main.show_page(0)
	await _settle(0.5)


func _turned_apps() -> void:
	## A phone turned with Studio open, or during a Camera take: as if opened
	## that way up.
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g._pc_grant(["camera", "studio", "tube"])
	var app_page = load("res://scripts/pc/pc_app_page.gd")
	for sz in [[Vector2i(844, 390), Vector2i(390, 844)], [Vector2i(568, 320), Vector2i(320, 568)]]:
		root.size = sz[0]
		await _settle(0.6)
		var p = app_page.new("studio")
		main._last_push_ms = -100000
		main.push(p)
		await _settle(0.7)
		p.app.show_tab(3)
		root.size = sz[1]
		await _settle(0.8)
		var right := 0.0
		for b in p.app.tabs.find_children("*", "Button", true, false):
			right = maxf(right, (b as Control).get_global_rect().end.x)
		var edge: float = p.app.get_global_rect().end.x
		_ok(right <= edge + 0.5 and p.app.content.get_global_rect().end.x <= edge + 0.5 and p.app.tabs.index == 3, "Studio turned to %s fits, on the same tab (tabs end at %d, page at %d, window at %d)" % [sz[1], int(right), int(p.app.content.get_global_rect().end.x), int(edge)])
		main._clear_stack()
		await _settle(0.5)
		var tall := []
		for turned in [true, false]:
			root.size = sz[1] if turned else sz[0]
			await _settle(0.6)
			p = app_page.new("camera")
			main._last_push_ms = -100000
			main.push(p)
			await _settle(0.7)
			p.app._start_take()
			await _settle(0.3)
			root.size = sz[0]
			await _settle(0.8)
			tall.append(p.app.stage.size.y if p.app.stage != null else -1.0)
			if turned:
				root.size = sz[1]
				await _settle(0.8)
				_ok(p.app.stage != null and not p.app.stage.top_level and absf(p.app.stage.size.y - p.app.size.y) < 1.0, "Camera take turned back to %s sits in its window again" % sz[1])
			main._clear_stack()
			await _settle(0.5)
		_ok(tall[0] > 0.0 and absf(tall[0] - tall[1]) < 2.0, "Camera take turned to %s is as tall as one started so (%d, %d)" % [sz[0], int(tall[0]), int(tall[1])])
	root.size = Vector2i(390, 844)
	await _settle(0.6)


func _small_words() -> void:
	## Local times, stacked Rushes after a reload, and the cloud's notes.
	var bias: int = g._tz_bias_min
	g._tz_bias_min = 13 * 60
	var t := Time.get_unix_time_from_system()
	var d := Time.get_datetime_dict_from_unix_time(int(t) + 13 * 3600)
	_ok(SavesPage.when_words(t) == "today %02d:%02d" % [int(d["hour"]), int(d["minute"])], "Saves tells local time (%s)" % SavesPage.when_words(t))
	var noon := 1767261600.0   # 1 Jan 2026 10:00 UTC, 23:00 there
	_ok(load("res://scripts/records_page.gd").when_text(noon + 7200.0, "-").begins_with("Set 2 Jan"), "Records tells the local day (%s)" % load("res://scripts/records_page.gd").when_text(noon + 7200.0, "-"))
	g._tz_bias_min = bias
	var sim: float = g.sim_time
	g.sim_time = -1.0
	g.rush_until = g.now() + Data.RUSH_S * 6.0
	g.frenzy_until = g.now() + Data.FRENZY_S * 6.0
	g.save_game()
	g.load_game()
	_ok(absf(g.rush_until - g.now() - Data.RUSH_S * 6.0) < 5.0 and absf(g.frenzy_until - g.now() - Data.FRENZY_S * 6.0) < 5.0, "six Rushes and Frenzies in a row are all there after a reload (%d s, %d s)" % [int(g.rush_until - g.now()), int(g.frenzy_until - g.now())])
	g.rush_until = 0.0
	g.frenzy_until = 0.0
	g.sim_time = sim
	# Day 7 of the daily gift: tomorrow's is what it will pay, not last week's.
	var cal: Dictionary = g.calendar
	g.calendar = {"box": 0, "day": g._today(), "week": 1, "paid": {"cal:0:0": 3.96e11}}
	var st: Dictionary = g.calendar_state()
	_ok(int(st["box"]) == 6 and int(st["next_box"]) == 0 and String(st["next"]) == g.money_short(g.calendar_money(0)) and String(st["rewards"][0]["label"]) == g.money_short(3.96e11), "on day 7 the next gift is next week's first (%s, this week's was %s)" % [st["next"], st["rewards"][0]["label"]])
	var gp = load("res://scripts/goals_page.gd").new()
	root.add_child(gp)
	await _settle(0.4)
	_ok(gp._cal_next.is_visible_in_tree() and gp._cal_next.text == "Tomorrow, day 1: " + String(st["next"]), "and Goals says so (%s)" % gp._cal_next.text)
	# 1.13: seven boxes with the amount paid, ticked only once claimed.
	var bs: Array = gp._cal_strip.boxes
	var amounts := true
	for i in bs.size():
		amounts = amounts and bs[i]._amt.text == String(st["rewards"][i]["label"])
	_ok(bs.size() == 7 and amounts, "every gift box shows what it pays")
	var kept: Array = g.rewards.duplicate(true)
	g.rewards = [{"key": "cal:%d:6" % (int(st["week"]) - 1), "title": "Day 7", "amount": 5.0, "kind": "days"}]
	gp._cal_sig = ""
	gp.refresh()
	_ok(not bs[6]._ic.visible and is_equal_approx(bs[6]._amt.modulate.a, 1.0) and bs[5]._ic.visible, "a gift still to claim has no tick, a claimed one has")
	g.rewards = []
	gp._cal_sig = ""
	gp.refresh()
	_ok(bs[6]._ic.visible, "claimed: the tick comes")
	g.rewards = kept
	gp.queue_free()
	g.calendar = cal
	# The cloud's question says time away isn't paid.
	CloudSync.set_link("ABCDEFGHJK", true, 1)
	CloudSync._set_conflict({"n": 2, "play": 60.0, "worth": 5.0, "rb": 0, "at": 0})
	SavesPage.choose_sheet()
	await _settle(0.5)
	_ok(not kit._stack.is_empty() and _says(kit._stack.back()["root"], SavesPage.NO_AWAY), "cloud: the question says time away isn't paid")
	while kit.close_top():
		await _settle(0.4)
	SavesPage._no_cloud_sheet("sun")
	await _settle(0.5)
	_ok(not kit._stack.is_empty() and _says(kit._stack.back()["root"], "Played there since?"), "cloud: refused for a sun, it says what to do")
	while kit.close_top():
		await _settle(0.4)
	CloudSync.forget()


func _says(n: Node, t: String) -> bool:
	for l in n.find_children("*", "Label", true, false):
		if (l as Label).text.contains(t):
			return true
	return false


func _rebirth_turned() -> void:
	## Rebirth's card, turned sideways with the page open, is as tall as one
	## opened sideways.
	for c in [[Vector2i(320, 568), Vector2i(568, 320), 1.0], [Vector2i(390, 844), Vector2i(844, 390), 1.3]]:
		var tall := []
		g.ui["text_size"] = c[2]
		for turned in [true, false]:
			root.size = c[0] if turned else c[1]
			kit.relayout()
			await _settle(0.6)
			var rp = _page("rebirth_page").new()
			main._last_push_ms = -100000
			main.push(rp)
			await _settle(0.7)
			root.size = c[1]
			await _settle(1.0)
			rp.refresh()
			await _settle(0.3)
			tall.append(rp._top_panel.size.y)
			main._clear_stack()
			await _settle(0.4)
		_ok(absf(tall[0] - tall[1]) < 2.0, "Rebirth turned to %s: its card is as tall as when opened so (%d, %d)" % [c[1], int(tall[0]), int(tall[1])])
	g.ui.erase("text_size")
	root.size = Vector2i(390, 844)
	kit.relayout()
	await _settle(0.5)


func _rush_shown() -> void:
	## The income shown is the income paid, a Rush (and the ×2 with it) too.
	await _fresh()
	if _guide() != null:
		_guide().finish()
	g.unlock_all()
	g.cash = 1.0e12
	for id in ["shop", "factory"]:
		g.open_business(id, "Sam's " + id)
		g.biz[id]["units"] = g.capacity(id)
	g.buy_property(0)
	g.recalc()
	main.show_page(1)
	await _settle(0.4)
	for both in [false, true]:
		g.rush_until = g.now() + 600.0
		g.ibost_until = g.now() + 600.0 if both else 0.0
		g.recalc()
		var plain: float = g.income_per_hour
		var shown: float = g.income_shown_h()
		var c0: float = g.cash
		g._slow_dt = 1.0
		g._slow_tick()
		var paid: float = (g.cash - c0) * 3600.0
		_ok(shown > plain * 1.2 and absf(paid / shown - 1.0) < 0.02, "with a Rush%s the income shown is what is paid (%s, paid %s)" % [" and the ×2" if both else "", g.money_short(shown), g.money_short(paid)])
		_ok(absf(g.business_shown_h() + g.rent_shown_h() - shown) <= shown * 0.001, "and companies and rent add up to it")
		if desk:
			var tip: String = load("res://scripts/desktop_top_bar.gd").income_tip()
			_ok(tip.contains("Rush, for now " + UI.per_h(g.rush_per_hour())), "the status bar's tip names the Rush (%s)" % tip.replace("\n", " / "))
			await create_timer(1.2).timeout
			var bp = main._pages[1]
			_ok(String(bp._d_income_parts()).contains("All income " + UI.per_h(g.income_shown_h())), "Business and the status bar say the same income")
	g.rush_until = 0.0
	g.ibost_until = 0.0
	g.recalc()
	_ok(absf(g.income_shown_h() - g.income_per_hour) < 1.0, "and it is back to normal after")
	g.videos.append({"state": "live", "pot": 1.0e9, "age": 0.0, "rpm": 5.0, "views": 0.0, "earned": 0.0, "likes": 0.0, "likes_pot": 0.0, "subs": 0.0, "subs_pot": 0.0, "id": -1, "topic": "", "title": "", "len": 3, "q": 50})
	var ch := HistoryChart.new()
	ch.field = 2
	var end: float = ch._series()[-1][1]
	_ok(g.income_shown_h() > g.income_per_hour * 1.02 and absf(end - g.income_shown_h()) < end * 0.001, "the income chart ends at the income shown, videos too (%s)" % g.money_short(end))
	ch.free()
	g.videos.pop_back()


func _sharp_text() -> void:
	## Text is drawn for the size it is shown at, after a turn or a resize too.
	var ts := TextServerManager.get_primary_interface()
	var bad: Array = []
	var home := root.size
	var list := [Vector2i(1440, 900), Vector2i(1024, 640), Vector2i(2560, 1440), Vector2i(1440, 900)] if desk else [Vector2i(1080, 2340), Vector2i(2340, 1080), Vector2i(1080, 2340), Vector2i(320, 568), Vector2i(390, 844)]
	for v in list:
		root.size = v
		await _settle(0.4)
		var got: float = ts.font_get_global_oversampling()
		if absf(got - kit.px_per_unit) > 0.01:
			bad.append("%s: %.2f, needs %.2f" % [v, got, kit.px_per_unit])
	_ok(bad.is_empty(), "text stays sharp after the window changes (%s)" % str(bad))
	root.size = home
	await _settle(0.4)
