extends "res://tests/round15_test.gd"
## Round 17: what runs on the calendar, played on real days with the clock
## moved and Sol closed and opened. Banner titles, builds done while Sol was shut
## at either end of a city event, and a badge's toast failed before their fix;
## New Year's Eve and a season's end are "as before".
##   godot --headless --path game -s res://tests/round17_test.gd               (phone)
##   godot --headless --path game -s res://tests/round17_test.gd -- --desktop  (PC)


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g._tz_ms = 1 << 60
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	_banners()
	g.set_process(false)   # the clock jumps: only opening Sol moves the game on
	_last_evening()
	_first_night()
	_todays_goal_is_todays()
	await _badge_toast()
	_new_year()
	_season_end()
	g.test_clock_s = 0.0
	g.set_process(true)
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _clock(y: int, mo: int, d: int, h: int, mi := 0) -> void:
	## Local date and time.
	var t := float(Time.get_unix_time_from_datetime_dict({"year": y, "month": mo, "day": d, "hour": h, "minute": mi, "second": 0}))
	g.test_clock_s = t - float(g._tz_bias_min) * 60.0 - Time.get_unix_time_from_system()


func _new_game(y: int, mo: int, d: int, h: int) -> void:
	_clock(y, mo, d, h)
	g.reset_game()
	_grown()
	g.cash = 1.0e13
	for b in g.businesses():
		g.open_business(b["id"], "Co " + String(b["id"]))   # enough of them for 18 expansions in a week
	g.recalc()
	g.daily_tasks()
	g.advance(0.2)


func _shut_until(y: int, mo: int, d: int, h: int) -> void:
	g.save_game()
	_clock(y, mo, d, h)
	g.load_game()
	g.advance(0.2)


func _build_for(id: String, hours: float) -> void:
	g.biz[id]["exp_until"] = g.now() + hours * 3600.0
	g.biz[id]["exp_len"] = hours * 3600.0


func _banners() -> void:
	## Each kind of finished goal says what it was.
	for it in [["daily", "Goal done"], ["weekly", "Week goal done"], ["monthly", "Month goal done"], ["week", "Event done"], ["plan", "Plan step done"]]:
		kit._cele_open = true   # hold them in the queue
		kit._cele_queue.clear()
		g.goal_done.emit(it[0], "Take 10 deals", 1000.0)
		var said: String = String(kit._cele_queue[0][0]) if kit._cele_queue.size() == 1 else "nothing"
		_ok(said == it[1], "banner: a %s goal says '%s' (%s)" % [it[0], it[1], said])
	# The real thing: a month goal, finished.
	kit._cele_queue.clear()
	_fresh_month()
	var m: Dictionary = g.monthly["tasks"][0]
	g._advance(g.monthly, String(m["id"]), float(m["goal"]), "monthly")
	_ok(kit._cele_queue.size() == 1 and String(kit._cele_queue[0][0]) == "Month goal done", "banner: a month goal done in play")
	kit._cele_queue.clear()
	kit._cele_open = false


func _fresh_month() -> void:
	g.reset_game()
	_grown()
	g.monthly_goals()


func _city_short(by: int) -> int:
	## April's event (Harbour Festival) with all met but `by` expansions.
	for i in 3:
		g.counters["ev_s%d" % i] = 0.0   # as begun on the 1st: nothing swapped
	var ev: Dictionary = g.city_event()
	for i in 3:
		var id := String(ev["goals"][i][0])
		g.counters["ev_b%d" % i] = g.metric(id) - float(ev["goals"][i][1]) + (float(by) if id == "expansions" else 0.0)
	return int(ev["key"])


func _last_evening() -> void:
	## A build done at 22:00 on the event's last day with Sol shut wins the
	## badge; one done after midnight doesn't.
	for it in [[2.0, -1.0, 1, true], [6.0, -1.0, 1, false], [2.0, 6.0, 2, false], [6.0, 2.0, 1, true]]:
		_new_game(2027, 4, 7, 20)
		var key := _city_short(it[2])
		_ok(String(g.city_event()["goals"][0][0]) == "expansions", "last evening: April asks for expansions")
		_build_for("taxi", it[0])
		if it[1] > 0.0:
			_build_for("shop", it[1])
		g.advance(0.2)
		_ok(not g.city_won(key), "last evening: not won at 20:00")
		_shut_until(2027, 4, 8, 9)
		_ok(g.city_won(key) == it[3], "last evening: builds of %s h and %s h, %d short: badge %s" % [it[0], it[1], it[2], "won" if it[3] else "not won"])
	# Not opened again until the next event: still won, and that one starts at 0.
	_new_game(2027, 4, 7, 20)
	var k := _city_short(1)
	_build_for("taxi", 2.0)
	_shut_until(2027, 5, 2, 9)
	_ok(g.city_won(k) and int(g.counters["ev_key"]) == k + 1, "last evening: opened in the next event's week")
	# Another goal still short: no badge.
	_new_game(2027, 4, 7, 20)
	k = _city_short(1)
	g.counters["ev_b1"] = float(g.counters["ev_b1"]) + 1.0
	_build_for("taxi", 2.0)
	_shut_until(2027, 4, 8, 9)
	_ok(not g.city_won(k), "last evening: a sun short, no badge")


func _first_night() -> void:
	## Builds done on the 1st before Sol is first opened count; the 31st's don't.
	_new_game(2027, 3, 31, 20)
	_build_for("taxi", 6.0)
	_build_for("shop", 7.0)
	_build_for("food", 2.0)
	_shut_until(2027, 4, 1, 9)
	_ok(g.city_have(0) == 2.0, "first night: two builds done on the 1st count, the 31st's doesn't (%s)" % g.city_have(0))
	g.advance(0.2)
	_ok(g.city_have(0) == 2.0, "first night: and once only")


func _badge_toast() -> void:
	## A badge won says so once, also when it was won while Sol was shut.
	_new_game(2027, 4, 7, 20)
	_city_short(1)
	_build_for("taxi", 2.0)
	_shut_until(2027, 4, 8, 9)
	var said := []
	for i in 25:
		await create_timer(0.1).timeout
		var all: Array = kit._toast_q.map(func(q): return String(q[0]))
		if kit._toast != null and is_instance_valid(kit._toast):
			all.append(String(kit._toast.get_meta("text", "")))
		for t in all:
			if String(t).begins_with("Badge won") and not said.has(t):
				said.append(t)
	_ok(said == ["Badge won: Harbour Festival"], "badge: a toast names it (%s)" % str(said))
	_ok(String(g.badge_new) == "", "badge: said once")


func _new_year() -> void:
	## As before: 31 December to 1 January. What was done waits, at its price.
	_new_game(2026, 12, 31, 22)
	var m: Dictionary = g.monthly["tasks"][0]
	g._advance(g.monthly, String(m["id"]), float(m["goal"]), "monthly")
	var key := String(m["key"])
	var amt := float(m["amt"])
	var days: int = g.days_played()
	var nx: Dictionary = g.city_next()
	_ok(nx["name"] == Data.CITY_EVENTS[0][0] and nx["month"] == "Jan", "new year: December's next event is January's")
	_ok(is_equal_approx(roundf(g.month_left() / 60.0), 120.0), "new year: the month has two hours left")
	_shut_until(2027, 1, 1, 0)
	_ok(g.days_played() == days + 1 and g.streak == 2, "new year: a new day, the run goes on")
	_ok(int(g.city_event()["key"]) == 2027 * 12 and g.month_left() > 30.9 * 86400.0, "new year: January's event and month have begun")
	_ok(g.monthly["month"] == 2027 * 12 and g.monthly_goals().all(func(t): return not t["done"]), "new year: a new month's goals")
	var c0: float = g.cash
	_ok(is_equal_approx(g.claim(key), amt) and absf(g.cash - c0 - amt) < 0.01, "new year: December's goal pays what it said")
	_ok(g.claim(key) == 0.0, "new year: once")


func _season_end() -> void:
	## As before: Sunday night to Monday. The season's and week's rewards wait
	## at their price, the points start again, the free spin is back.
	_new_game(2027, 1, 3, 22)
	g.season_add(250.0)
	var w: Dictionary = g.weekly["tasks"][0]
	g._advance(g.weekly, String(w["id"]), float(w["goal"]), "weekly")
	g.grant_node("u_casino")
	_ok(g.wheel_ready() and not g.spin_wheel().is_empty() and not g.wheel_ready(), "season end: Sunday's spin used")
	_ok(is_equal_approx(roundf(g.wheel_next_s() / 60.0), 120.0), "season end: the next one in two hours")
	var due := {}
	for r in g.rewards:
		var k := String(r["key"])
		if k.begins_with("season:") or k == String(w["key"]):
			due[k] = float(r["amount"])
	_ok(due.size() == Data.SEASON.size() + 1, "season end: all five prizes and the week goal wait")
	_shut_until(2027, 1, 4, 0)
	_ok(g.wheel_ready(), "season end: Monday's spin is ready")
	_ok(g.season_pts() == 0.0 and g.season_milestones().all(func(m): return not m["reached"]), "season end: the bar starts again")
	_ok(not g.weekly_tasks().any(func(t): return t["done"]) and g.week_left() > 6.9 * 86400.0, "season end: a new week's goals")
	for k in due.keys():
		_ok(is_equal_approx(g.claim(k), due[k]) and g.reward_for(k).is_empty() and g.claim(k) == 0.0, "season end: %s pays what it said, once" % k)


func _todays_goal_is_todays() -> void:
	## A goal of today's that an overnight build finishes isn't yesterday's.
	_new_game(2027, 9, 7, 20)   # Harvest Fair: expansions and goals
	var key := _city_short(1)
	g.counters["ev_b1"] = float(g.counters["ev_b1"]) + 1.0
	var before: float = g.metric("goals")
	_build_for("taxi", 2.0)
	g.daily = {"day": g._today() + 1, "tasks": [{"id": "expand", "text": "Finish 1 expansion", "goal": 1, "progress": 0, "done": false, "money": false}]}
	_shut_until(2027, 9, 8, 9)
	_ok(g.metric("goals") == before + 1.0 and not g.city_won(key), "city event: today's goal doesn't win it")
