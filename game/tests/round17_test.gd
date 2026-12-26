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
	_event_day_evening()
	_event_day_night()
	_todays_goal_is_todays()
	_over_is_over()
	_goals_paid_before_the_copy()
	_spend_says_it()
	await _badge_toast()
	_new_year()
	_season_end()
	await _rivals_once()
	_records_kept()
	_achievements_once()
	await _two_weeks()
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


func _event_day(dp: int, short: int, y := 2027, mo := 4, d := 14, h := 20) -> Dictionary:
	## Day `dp` played, begun, with all of its event met but `short` expansions.
	_new_game(y, mo, d, h)
	g.counters["days_played"] = float(dp)
	g.counters["w1_day"] = -1.0
	g.advance(0.2)
	var ev: Dictionary = g.week_event()
	for i in 3:
		g.counters["w1_s%d" % i] = 0.0
	ev = g.week_event()
	for i in 3:
		var id := String(ev["goals"][i][0])
		g.counters["w1_b%d" % i] = g.metric(id) - float(ev["goals"][i][1]) + (float(short) if id == "expansions" else 0.0)
	return ev


func _event_day_evening() -> void:
	## An expansion done at 22:00 on a one-day event's day with Sol shut pays its
	## reward, once; one done after midnight doesn't.
	for dp in [5, 10, 17]:
		for it in [[2.0, true], [6.0, false]]:
			var ev := _event_day(dp, 1)
			var key := String(ev["key"])
			_ok(ev["goals"].any(func(x): return x[0] == "expansions"), "event day %d: asks for expansions" % dp)
			_build_for("taxi", it[0])
			g.advance(0.2)
			_ok(g.reward_for(key).is_empty(), "event day %d: not won at 20:00" % dp)
			var paid := []
			var hear := func(sc, _t, v): if sc == "week": paid.append([v, g.reward_income() * float(ev["hours"])])
			g.goal_done.connect(hear)
			_shut_until(2027, 4, 15, 9)
			g.goal_done.disconnect(hear)
			var r: Dictionary = g.reward_for(key)
			_ok(r.is_empty() != it[1], "event day %d: a build of %s h: %s" % [dp, it[0], "paid" if it[1] else "not paid"])
			if not it[1]:
				continue
			var pay := float(r.get("amount", 0.0))
			_ok(paid.size() == 1 and is_equal_approx(pay, float(paid[0][0])) and is_equal_approx(pay, float(paid[0][1])), "event day %d: its own hours of income then, told once" % dp)
			_ok(is_equal_approx(g.claim(key), pay), "event day %d: claimed" % dp)
			_build_for("shop", 1.0)
			_shut_until(2027, 4, 15, 12)
			_ok(g.reward_for(key).is_empty() and g.claim(key) == 0.0, "event day %d: once only" % dp)
	# Won in play, then opened the next day with another build done: once only.
	var ev2 := _event_day(5, 0)
	g.advance(0.2)
	_ok(g.claim(String(ev2["key"])) > 0.0, "event day: won in play")
	_build_for("taxi", 2.0)
	_shut_until(2027, 4, 15, 9)
	_ok(g.reward_for(String(ev2["key"])).is_empty(), "event day: a build after the win pays nothing more")
	# Several days later it is still that day's.
	var ev3 := _event_day(5, 1)
	_build_for("taxi", 2.0)
	_shut_until(2027, 4, 20, 9)
	_ok(not g.reward_for(String(ev3["key"])).is_empty(), "event day: opened five days later, still paid")


func _event_day_night() -> void:
	## Done after midnight, before Sol is opened: for today's event, once.
	_new_game(2027, 4, 14, 20)
	g.counters["days_played"] = 4.0
	_build_for("taxi", 6.0)
	_build_for("shop", 7.0)
	_build_for("food", 2.0)
	_shut_until(2027, 4, 15, 9)
	_ok(g.days_played() == 5 and g.week_have(0) == 2.0, "event day: two builds done since midnight count, yesterday's doesn't (%s)" % g.week_have(0))
	g.advance(0.2)
	_ok(g.week_have(0) == 2.0, "event day: and once only")


func _todays_goal_is_todays() -> void:
	## A goal of today's that an overnight build finishes isn't yesterday's.
	for city in [true, false]:
		var key := ""
		if city:
			_new_game(2027, 9, 7, 20)   # Harvest Fair: expansions and goals
			key = str(_city_short(1))
			g.counters["ev_b1"] = float(g.counters["ev_b1"]) + 1.0
		else:
			key = String(_event_day(17, 1)["key"])   # Builders' day: expansions and a goal
			g.counters["w1_b2"] = float(g.counters["w1_b2"]) + 1.0
		var before: float = g.metric("goals")
		_build_for("taxi", 2.0)
		g.daily = {"day": g._today() + 1, "tasks": [{"id": "expand", "text": "Finish 1 expansion", "goal": 1, "progress": 0, "done": false, "money": false}]}
		if city:
			_shut_until(2027, 9, 8, 9)
			_ok(g.metric("goals") == before + 1.0 and not g.city_won(int(key)), "city event: today's goal doesn't win it")
		else:
			_shut_until(2027, 4, 15, 9)
			_ok(g.metric("goals") == before + 1.0 and g.reward_for(key).is_empty(), "event day: today's goal doesn't win it")


func _over_is_over() -> void:
	## r18: an event missed and over stays so when the clock goes back to its
	## last evening for one small build. A clock an hour fast, put right on the
	## evening itself, loses nothing.
	for city in [true, false]:
		for back in [true, false]:
			var key := ""
			if city:
				_new_game(2027, 4, 7, 21)
				key = str(_city_short(1))
			else:
				key = String(_event_day(10, 1, 2027, 4, 7, 21)["key"])
			if back:
				_shut_until(2027, 4, 8, 9)   # over, one build short
			_shut_until(2027, 4, 7, 20)
			_build_for("taxi", 2.0)
			g._jobs_ms = g.NO_TICK
			_shut_until(2027, 4, 8, 13)
			var won: bool = g.city_won(int(key)) if city else not g.reward_for(key).is_empty()
			_ok(g.biz["taxi"]["exp_until"] == 0.0 and won != back, "%s: a build at 20:00 with the clock %s" % ["city event" if city else "event day", "set back after it was over: not won" if back else "an hour fast, put right: won"])


func _goals_paid_before_the_copy() -> void:
	## r18: a rebirth swaps a video goal (the PC goes), so undoing it met another
	## list and opened every goal again: those paid before the copy paid twice.
	_wipe_slots()   # no copies of the games before this one
	_new_game(2027, 4, 14, 10)
	_began_earlier()   # (a run before this one in the same folder had a game of this second)
	g.pc["owned"] = true
	g.pc["apps"] = {"camera": true, "editor": true, "tube": true}
	for it in [["daily", "day"], ["weekly", "week"]]:
		var tasks := []
		for id in ["taps", "upload", "boost"]:
			tasks.append(g._goal_task({"id": id, "text": id + " %d", "goal": 40}))
		g.get(it[0])["tasks"] = tasks
	var paid := 0.0
	for scope in ["daily", "weekly"]:
		g._advance(g.get(scope), "taps", 40.0, scope)
		g._advance(g.get(scope), "boost", 15.0, scope)
	for scope in ["daily", "weekly"]:
		paid += g.claim(String(g.get(scope)["tasks"][0].get("key", "")))
	_ok(paid > 0.0, "goals: (setup) a daily and a weekly one paid")
	g._gc_up = -1.0e12
	g._dict_at = 0.0
	g.save_game()
	var n: int = g.rebirths()
	_ok(g.rebirth_pending() > 0 and g.do_rebirth() > 0, "goals: (setup) a rebirth")
	g.daily_tasks()
	g.weekly_tasks()
	_ok(not g.daily["tasks"].any(func(t): return t["id"] == "upload"), "goals: (setup) the video goal is swapped")
	for scope in ["daily", "weekly"]:
		g._advance(g.get(scope), "boost", 25.0, scope)   # finished since: the copy hasn't had it
	var row: Array = (g.older_copies() as Array).filter(func(c): return int(c["runs"]) == n and FileAccess.get_file_as_string(String(c["path"])).contains("upload 40"))
	_ok(not row.is_empty() and g.restore_copy(String(row[0]["path"])) and g.rebirths() == n, "goals: (setup) the rebirth undone (%s)" % g.restore_error)
	for scope in ["daily", "weekly"]:
		var by := {}
		for t in g.get(scope)["tasks"]:
			by[String(t["id"])] = t
		_ok(by["taps"]["done"] and not by["boost"]["done"] and float(by["boost"]["progress"]) == 15.0, "goals: %s, the paid one stays paid and the other is as far as it was" % scope)
		var c: float = g.cash
		g._advance(g.get(scope), "taps", 40.0, scope)
		_ok(g.claim(String(by["taps"].get("key", ""))) == 0.0 and g.cash == c, "goals: %s, it doesn't pay a second time" % scope)
		g._advance(g.get(scope), "boost", 25.0, scope)
		_ok(g.claim(String(by["boost"].get("key", ""))) > 0.0, "goals: %s, the other still pays, once" % scope)


func _spend_says_it() -> void:
	## r18: Spend smart's Next press is what the press takes, with only crypto on
	## (each coin counted the shared lock cap as its own: ten times too much) and
	## only the bank with a loan (savings and terms after the loan: about half).
	for how in ["crypto", "bank"]:
		for frac in [0.25, 1.0]:
			_new_game(2027, 4, 14, 10)
			g.pc["owned"] = true
			g.pc["apps"] = {"wallet": true, "stocks": true, "miner": true}
			g.cash = 1.0e15
			if how == "bank":
				_ok(g.take_loan(g.loan_limit()), "spend smart: (setup) a loan")
			var allow := {"biz": false, "shares": false, "crypto": false, "bank": false, "prop": false}
			allow[how] = true
			var before := var_to_str([g.bank, g.coins, g.biz])
			var says: float = float(g.smart_preview(frac, allow)["spend"])
			_ok(var_to_str([g.bank, g.coins, g.biz]) == before, "spend smart: %s, looking changes nothing" % how)
			var c: float = g.cash
			g.spend_smart(frac, allow)
			var took: float = c - g.cash
			_ok(took > 1.0 and absf(says - took) <= maxf(1.0, took * 0.001), "spend smart: %s only at %d%% takes what it says (%.0f said, %.0f taken)" % [how, int(frac * 100.0), says, took])


func _toasts_in(sec: float) -> Array:
	## Every toast in the next moments, each once.
	var out: Array = []
	for i in int(sec * 10.0):
		await create_timer(0.1).timeout
		var all: Array = kit._toast_q.map(func(q): return String(q[0]))
		if kit._toast != null and is_instance_valid(kit._toast):
			all.push_front(String(kit._toast.get_meta("text", "")))
		for t in all:
			if not out.has(t):
				out.append(t)
	return out


func _rivals_once() -> void:
	## As before: a rival is passed once, with the place the Rivals page shows.
	_new_game(2027, 1, 6, 12)
	g.counters["rivals"] = 0.0
	var got: Array = []
	var f := func(i): got.append(i)
	g.rival_beaten.connect(f)
	g.biz = {}
	g.cash = float(Data.RIVALS[1][2]) + 1.0
	g.recalc()
	g._check_rivals()
	_ok(got == [0, 1], "rivals: both passed are told (%s)" % str(got))
	var page: RivalsPage = load("res://scripts/rivals_page.gd").new()
	var rows: Array = page._sorted(g.net_worth())
	page.free()
	var me := 0
	for i in rows.size():
		if rows[i]["me"]:
			me = i + 1
	var said: Array = await _toasts_in(1.0)
	_ok(said.any(func(t): return String(t) == "Passed %s · now #%d" % [Data.RIVALS[1][0], me]), "rivals: the toast's place is the page's #%d (%s)" % [me, str(said)])
	g.cash = 10.0
	g._check_rivals()
	_ok(g.rivals_beaten() == 2, "rivals: stay passed when you spend")
	g.cash = float(Data.RIVALS[1][2]) + 1.0
	g._check_rivals()
	_shut_until(2027, 1, 7, 12)
	g._check_rivals()
	_ok(got.size() == int(g.counters["rivals"]) and g.rivals_beaten() >= 2, "rivals: none told twice, over a night too")
	g.rival_beaten.disconnect(f)


func _records_kept() -> void:
	## As before: a day's money starts again at midnight, a record keeps its day.
	_new_game(2026, 12, 31, 12)
	g.counters["day_earned"] = 0.0
	g.counters["best_day"] = 0.0
	g._day_add(5.0e15)
	var at := float(g.counters["best_day_at"])
	g._record("best_tap", 7.0e12)
	_shut_until(2027, 1, 1, 9)
	_ok(float(g.counters["day_earned"]) < 5.0e15, "records: a new day starts from nothing")
	var by := {}
	for r in g.records():
		by[r[0]] = r
	_ok(by["Best day"][1] == 5.0e15 and absf(by["Best day"][2] - at) < 1.0, "records: the best day stays 31 December's (%s at %s, was %s)" % [by["Best day"][1], by["Best day"][2], at])
	_ok(int(g.local_date(at)["day"]) == 31 and int(g.local_date(at)["year"]) == 2026, "records: with its own date")
	_ok(by["Biggest tap"][1] == 7.0e12, "records: the biggest tap is kept")
	_ok(int(by["Longest streak"][1]) == 2 and int(g.local_date(float(by["Longest streak"][2]))["day"]) == 1, "records: the streak grew on the 1st")


func _achievements_once() -> void:
	## As before: each is given once, waits at its price and is never given again.
	_new_game(2027, 1, 6, 12)
	g._check_achievements()
	var due := {}
	for r in g.rewards:
		if String(r["key"]).begins_with("ach:"):
			due[r["key"]] = float(r["amount"])
	_ok(due.size() >= 10, "achievements: a grown game has some (%d)" % due.size())
	_shut_until(2027, 1, 7, 12)
	g._check_achievements()
	var same := true
	for k in due.keys():
		same = same and is_equal_approx(float(g.reward_for(k).get("amount", -1.0)), due[k]) and is_equal_approx(g.claim(k), due[k])
	_ok(same, "achievements: all wait overnight and pay what they said")
	_shut_until(2027, 1, 8, 12)
	g._check_achievements()
	_ok(due.keys().all(func(k): return g.reward_for(k).is_empty()), "achievements: none comes back")


func _labels(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if (c is Label or c is Button) and String(c.text).strip_edges() != "":
			out.append(String(c.text))
		_labels(c, out)
	return out


func _two_weeks() -> void:
	## Days 1 to 14 over New Year, Sol shut every night: the Goals page says
	## the right event, what waits outlives a reopen, and claiming pays its total.
	_new_game(2026, 12, 26, 10)
	g.claim_all()
	var bad: Array = []
	for i in 14:
		if i > 0:
			g.save_game()
			_clock(2026, 12, 26, 10)
			g.test_clock_s += float(i) * 86400.0
			g.load_game()
			g.advance(0.2)
		if g.days_played() != i + 1:
			bad.append("day %d counted as %d" % [i + 1, g.days_played()])
		for k in 310:
			g._tap_tokens = 5.0
			g.tap()
		for k in 2:
			g.catch_sun()
		for id in ["taxi", "shop", "food", "gym"]:
			if g.can_expand(id):
				_build_for(id, -0.001)
		for k in 2:
			g._bump("deals")
			g._task_progress("deal", 1)
			g.boosts_used += 1
			g._task_progress("boost", 1)
		g.advance(0.2)
		var was := {}
		for r in g.rewards:
			was[r["key"]] = float(r["amount"])
		g.save_game()
		g.load_game()
		if g.load_notice != "":
			bad.append("day %d: %s" % [i + 1, g.load_notice])
		for k in was.keys():
			if not is_equal_approx(float(g.reward_for(k).get("amount", -1.0)), was[k]):
				bad.append("day %d: %s lost on reopening" % [i + 1, k])
		var page = load("res://scripts/goals_page.gd").new()
		main.add_child(page)
		await create_timer(0.3).timeout
		page.refresh()
		var said := " | ".join(_labels(page, []))
		page.queue_free()
		if OS.get_environment("R17_SAY") != "":
			print("day %d: %s" % [i + 1, said])
		var ev: Dictionary = g.week_event()
		var city: Dictionary = g.city_event()
		if not ev.is_empty() and city.is_empty() and not said.contains(String(ev["name"])):
			bad.append("day %d: %s isn't on Goals" % [i + 1, ev["name"]])
		if (ev.is_empty() or bool(ev["won"])) and not said.contains(String(city.get("name", "Next: New Year Lights" if i < 7 else "Next: Lantern Week"))) and city.size() > 0:
			bad.append("day %d: the city event isn't on Goals" % (i + 1))
		var total := 0.0
		for r in g.rewards:
			total += float(r["amount"])
		var c0: float = g.cash
		var got: float = g.claim_all()
		if not is_equal_approx(got, total) or absf(g.cash - c0 - total) > total * 1.0e-6 + 0.01 or not g.rewards.is_empty():
			bad.append("day %d: %s waited, %s paid" % [i + 1, total, got])
	_ok(bad.is_empty(), "two weeks: every day right (%s)" % str(bad))
