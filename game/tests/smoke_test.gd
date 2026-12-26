extends SceneTree
## Headless smoke test: run with
##   godot --headless --path game -s res://tests/smoke_test.gd

var _fails := 0


func _check(cond: bool, what: String) -> void:
	if cond:
		print("PASS  ", what)
	else:
		_fails += 1
		printerr("FAIL  ", what)


static func _new_game(game, fresh := false) -> void:
	## A new game with the PC and its step-1 money apps already installed
	## (1.7), so checks on shares, coins and mining test those, not the PC,
	## and every system open (C1).
	## The PC's own checks call game.reset_game() directly.
	game.reset_game(fresh)
	game.counters["run_earned"] = Data.MID_TO   # 1.8.1: the pace curve flat (its own checks set it)
	game.recalc()
	game._pc_grant(["stocks", "wallet", "miner"])
	game.unlock_all()   # C1 (1.9): the Bank, Property and Goals open, so checks test them, not the gates (_c1 checks those)
	game.demand_hold = false   # 1.12.x: demand on (checks that span hours pin it off)


func _market_page(main, app: String):
	## 1.7: Shares and Crypto live in the Stocks and Coin Wallet apps. Opens
	## the app (installing it free if needed) and returns its hosted page.
	main.get_node("/root/Game")._pc_grant([app])
	main.set("_last_push_ms", -100000)
	main.open_pc(app)
	await create_timer(0.6).timeout
	var top = main._stack.back() if not main._stack.is_empty() else null
	if top == null or top.get("app") == null:
		return null
	return top.app.hosted_page()


func _initialize() -> void:
	# Never hang CI: give up after 400 seconds (a loaded machine is slow; tools/check_all.sh stops a suite at 900).
	create_timer(400.0).timeout.connect(func():
		printerr("FAIL  timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var game = root.get_node("Game")
	game.tap_cap = false  # tests tap hundreds of times in one frame
	# 1.11.4: the Night owl secret pays when a tap comes between 3 and 4 am
	# local, so a run at that hour failed cash checks. Checked once here at
	# a set hour, then off for the rest.
	_new_game(game, true)
	game.sim_time = 1.8e9
	game._tz_bias_min = 0
	var h3: int = int(Time.get_datetime_dict_from_unix_time(int(game.sim_time))["hour"])
	game.sim_time += float((int(Data.EGG_NIGHT[0]) - h3 + 24) % 24) * 3600.0 + 60.0   # 3:01 am local
	game.last_tap_at = game.now()
	game._secret_checks()
	_check(game.secrets_found().has("night"), "the Night owl secret is found by a tap between %d and %d am" % [int(Data.EGG_NIGHT[0]), int(Data.EGG_NIGHT[1])])
	game.sim_time = -1.0
	game._tz_bias_min = int(Time.get_time_zone_from_system().get("bias", 0))
	game.night_owl = false
	_new_game(game)
	# 1.8.1 the pace curve: a head start, a dip in the middle, then x1; never rising past EARLY_TO.
	var pace: Array = []
	var pace_ok := true
	for e in [0.0, 1.0e4, 1.0e5, Data.EARLY_TO, Data.EARLY_TO * 10.0, 1.0e10, Data.MID_TO, 1.0e15]:
		game.counters["run_earned"] = e
		pace.append(snappedf(game.early_mult(), 0.001))
	for k in range(4, pace.size()):
		pace_ok = pace_ok and float(pace[k]) >= float(pace[k - 1])
	for k in range(1, 4):
		pace_ok = pace_ok and float(pace[k]) < float(pace[k - 1])
	_check(pace_ok and float(pace[0]) == 1.0 + Data.EARLY_X and absf(float(pace[3]) - (1.0 - Data.MID_DIP)) < 0.001 and float(pace[6]) == 1.0 and float(pace[7]) == 1.0, "pace curve: head start, a dip, then x1 %s" % str(pace))
	game.cash = 1.0e6
	game.open_business("shop", "Sam's Shop")
	game.counters["run_earned"] = 0.0
	game.recalc()
	var inc_hs: float = game.income_per_hour
	var tap_hs: float = game.tap_value()
	game.counters["run_earned"] = Data.MID_TO
	game.recalc()
	_check(game.income_per_hour <= 0.0 or absf(inc_hs - game.income_per_hour * (1.0 + Data.EARLY_X)) < 0.01 * inc_hs, "pace curve: the head start is in the income shown (%s against %s)" % [game.money_short(inc_hs), game.money_short(game.income_per_hour)])
	_check(tap_hs > game.tap_value() * (1.0 + Data.EARLY_X) * 0.99, "pace curve: and in a tap (%s against %s)" % [game.money(tap_hs), game.money(game.tap_value())])
	_new_game(game)
	var v37 := {"version": 36, "rebirth": {"count": 2, "earned": 61, "nodes": {}}}
	game._migrate(v37)
	var v50_want := int(ceilf(61.0 * float(Data.RBP_SCALE) * Data.RBP_TREE_X / float(Data.RBP_SCALE) - 1e-9))   # v37 x10, then v50's rescale
	_check(int(v37["rebirth"]["earned"]) == v50_want and int(v37["rbp_x"]) == Data.RBP_SCALE and game.rbp_for(Data.RBP_REF) == 100, "v37 and v50: rebirth points x10, then rescaled (61 -> %d), and £10B now gives %d" % [int(v37["rebirth"]["earned"]), game.rbp_for(Data.RBP_REF)])
	var v37b := {"version": 37, "rbp_x": 10, "rebirth": {"count": 2, "earned": 610, "nodes": {}}}
	game._migrate(v37b)
	_check(int(v37b["rebirth"]["earned"]) == int(ceilf(610.0 * Data.RBP_TREE_X / float(Data.RBP_SCALE) - 1e-9)), "v37: a save already at x10 is not scaled again (only v50's rescale)")
	# v50 (1.11.x): every node and Mastery rank stays owned, spare points rescale rounded up.
	var n50: Dictionary = RebirthTree.node("start_g")
	var v50 := {"version": 49, "rbp_x": 10, "rebirth": {"count": 3, "earned": int(n50["base_cost"]) * Data.RBP_SCALE + int(Data.MASTERY_BASE_V49) + 1001, "nodes": {"start_g": true}, "mastery": {String(Data.MASTERY[0][0]): 1}}}
	game._migrate(v50)
	var e50: int = int(v50["rebirth"]["earned"])
	_check(e50 == int(n50["cost"]) + game.mastery_cost(0) + int(ceilf(1001.0 * Data.RBP_TREE_X / float(Data.RBP_SCALE))) and int(v50["version"]) == game.SAVE_VERSION,
		"v50: the node and the Mastery rank stay paid for, 1,001 spare become %d (%d in all)" % [int(ceilf(1001.0 * Data.RBP_TREE_X / float(Data.RBP_SCALE))), e50])
	var v36 := {"version": 35, "counters": {"taps_x": 1.0}, "channel": {"uploaded": 7, "boost_n": 3}}
	game._migrate(v36)
	_check(float(v36["counters"]["run_earned"]) == Data.MID_TO and int(v36["channel"]["boost_n"]) == 7 and int(v36["version"]) == game.SAVE_VERSION, "v36: a run under way is past the head start; a channel with 7 uploads gets the boost from its 8th")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	if not main.has_method("show_page"):
		printerr("FAIL  main scene script did not load")
		quit(1)
		return
	await process_frame
	await process_frame

	# Formatting.
	_check(game.money(2.5) == "£2.50", "money small")
	_check(game.money(19284.4) == "£19,284", "money grouped")
	_check(game.money(62480190) == "£62,480,190", "money millions")
	_check(game.money(1.25e9) == "£1.25B", "money billions")
	_check(game.money(3.4e12) == "£3.4T" and game.money_short(32000.0) == "£32K" and game.money_short(1.2e6) == "£1.2M" and game.money_short(382800.0) == "£383K", "money short drops trailing zeros")
	_check(game.money_short(4658503.47) == "£4.66M", "money short")
	_check(game.cash_text(1385.62) == "£1,385.62" and game.cash_text(177930027.72) == "£177.9M", "cash to the penny, short when big (%s)" % game.cash_text(177930027.72))
	game.sci = true
	_check(game.money_short(1.234e9) == "£1.23e9" and game.money_short(5000.0) == "£5K", "scientific format (%s)" % game.money_short(1.234e9))
	game.sci = false
	_check(game.clock(119) == "1:59", "clock")

	# Tapping through the tower card.
	var card = main.find_child("TowerCard", true, false)
	_check(card != null, "tower card exists")
	for i in 400:
		card._do_tap(Vector2(250, 100))
	_check(game.taps == 400, "tap count")
	_check(game.cash >= 1000.0, "400 taps earn at least $1,000 (got %s)" % game.cash)
	var before: float = game.cash
	_check(game.level_up(), "level up")
	_check(game.level == 2 and is_equal_approx(game.cash, before - 1000.0), "level 2, cost paid")

	# Combo pay: nothing below 10 in a row, then up to x3 at 300 (x2 at 155), never more.
	_check(game.combo_mult(9) == 1.0 and is_equal_approx(game.combo_mult(Data.COMBO_FULL), Data.COMBO_MAX_MULT) and is_equal_approx(game.combo_mult(100000), Data.COMBO_MAX_MULT), "combo pays from 10 in a row and stops at its top")
	_check(Data.COMBO_MAX_MULT == 3.0 and Data.COMBO_FULL == 300 and absf(game.combo_mult(155) - 2.0) < 0.01 and game.combo_mult(100) < 1.7, "1.11.x combo: x3 at 300, x2 only at 155 (slower than x2 at 100)")
	# tap() pays what combo_now() shows.
	_check(is_equal_approx(game.combo_now(400), Data.COMBO_MAX_MULT) and game.combo_now(5) == 1.0, "a tap at 400 in a row gets the x3 combo")
	var cb_e0: float = game.total_earned
	game.tap(game.combo_mult(400))
	var cb_x: float = game.tap_boost_x(Data.COMBO_MAX_MULT) * (game.crit_mult() if game.last_tap_crit else 1.0)
	_check(is_equal_approx(game.total_earned - cb_e0, game.tap_value() * cb_x), "a tap with the x3 combo is paid in full")
	# Boost.
	_check(game.start_boost(), "boost starts")
	var c0: float = game.cash
	card._do_tap(Vector2(250, 100))
	var cmb: float = game.combo_now(card._combo)   # earlier taps may have built a combo
	var want_x: float = (3.0 + (cmb if cmb > 1.0 else 0.0)) * (Data.CRIT_MULT if game.last_tap_crit else 1.0)   # boosts add up; 1 in 25 taps crits
	_check(is_equal_approx(game.cash - c0, game.tap_value() * want_x), "boosted tap is x3 plus the combo (x%.2f)" % want_x)
	_check(not game.start_boost(), "boost on cooldown")

	# Businesses, using the simulator clock.
	game.sim_time = game.now()
	game.cash = 50000.0
	_check(game.open_business("shop", "Kettle & Co."), "open a shop")
	_check(not game.open_business("shop", "Again"), "can't open the same type twice")
	_check(game.income_per_hour > 0.0, "shop earns per hour")
	var units_before: int = game.biz["shop"]["units"]
	_check(game.buy_unit("shop"), "buy an outlet")
	_check(game.biz["shop"]["units"] == units_before + 1, "outlet added")
	for i in 10:
		game.buy_unit("shop")
	_check(game.biz["shop"]["units"] == game.capacity("shop"), "units stop at capacity")
	game.cash += 100000.0
	_check(game.start_expansion("shop"), "start expansion")
	_check(game.expanding("shop"), "expansion running")
	game.sim_time += game.expansion_seconds("shop") + 1.0
	game.advance(1.0)
	_check(game.biz["shop"]["stage"] == 2, "expansion finishes on time")
	_check(game.capacity("shop") == 10, "capacity grows with stage")

	# Shares, coins, property, collections.
	game.cash = 1.0e6
	_check(game.buy_asset("share", "NRV", 1000.0), "buy shares")
	_check(game.dividends_per_hour() > 0.0, "shares pay dividends")
	_check(game.sell_asset("share", "NRV", 1.0) > 0.0, "sell shares")
	_check(game.buy_asset("coin", "SOL", 500.0), "buy coins")
	_check(game.buy_property(0), "buy a property")
	_check(game.rent_per_hour() > 0.0, "property pays rent")
	_check(game.improve_property(0, 0), "improve a property")
	_check(is_equal_approx(game.sell_property_value(0), game.prop_value(0) * 0.88), "12% sales tax")
	_check(game.buy_item("watches", 0), "buy a watch")
	_check(game.collection_count("watches") == 1, "collection counts")
	game.advance(600.0)
	_check(game.price_hist["SOL"].size() > 60, "markets tick")
	# Week and day charts, news and market mood.
	_check(game.hist_h["NRV"].size() >= 160 and game.hist_q["NRV"].size() >= 90, "day and week charts filled")
	_check(game.series("SOL", "1W").size() > 100, "week series for coins")
	var mood: float = game.market_mood()
	_check(mood >= 0.0 and mood <= 100.0, "market mood in range")
	var n0 := int(game.counters.get("news_total", 0))
	for i in 40:
		game._news_event()
	_check(game.news.size() <= game.NEWS_MAX and int(game.counters.get("news_total", 0)) == n0 + 40, "news list capped, counter keeps rising")
	var bad := false
	for k in game.prices.keys():
		if not (game.prices[k] > 0.0) or is_nan(game.prices[k]) or is_inf(game.prices[k]):
			bad = true
	_check(not bad, "no broken prices after news")
	# Staking: lock, cannot unlock early, earns coins, unlocks after 24 h.
	game.cash += 1000.0
	game.buy_asset("coin", "XRP", 1000.0)
	var q0: float = game.holding(game.coins, "XRP")
	_check(game.stake("XRP", 1.0) and game.holding(game.coins, "XRP") == 0.0, "stake locks coins")
	_check(not game.unstake("XRP"), "cannot unlock early")
	_check(game.sell_asset("coin", "XRP", 1.0) == 0.0, "locked coins cannot be sold")
	game.sim_time += 25 * 3600.0
	game.advance(3600.0)
	_check(game.staked("XRP") > q0, "staking earns coins")
	_check(game.unstake("XRP") and game.holding(game.coins, "XRP") > q0, "unlock after 24 h")
	_check(float(game.counters.get("dividends_earned", 0.0)) >= 0.0, "dividends counter exists")
	# Selling part keeps the average price the same.
	game.cash += 2000.0
	game.buy_asset("share", "QSF", 2000.0)
	var avg0: float = game.avg_price(game.shares, "QSF")
	game.sell_asset("share", "QSF", 0.5)
	_check(absf(game.avg_price(game.shares, "QSF") - avg0) < avg0 * 1e-6, "average price stays after part sale")
	game.stake("XRP", 0.5)
	# Homes and the next goal.
	var h0: int = game.home
	var m0: float = game.global_mult()
	game.cash += game.next_home_cost()
	_check(game.move_home() and game.home == h0 + 1, "move up a home")
	_check(game.global_mult() > m0, "a new home raises income")
	game.cash = 0.0
	_check(not game.move_home(), "can't move without the money")
	var goal: Dictionary = game.next_goal()
	_check(not goal.is_empty() and float(goal["cost"]) > 0.0, "next goal: %s" % goal.get("text", "none"))
	# Weekly goals, deals, managers and rivals.
	_check(game.weekly_tasks().size() == 3, "three weekly goals")
	var gd := [0]
	game.goal_done.connect(func(_s, _t, _r): gd[0] += 1)
	for t in game.daily_tasks():
		if t["id"] == "taps" and not t["done"]:
			for i in int(t["goal"]):
				game.tap()
	_check(gd[0] >= 0, "goal_done fires without errors")
	game.cash += 1.0e7
	game.deal_wait = 0.0
	game.tick_deals(1.0)
	_check(not game.deal.is_empty(), "a deal arrives after its wait")
	var kind: String = game.deal["kind"]
	_check(game.accept_deal() and game.deal.is_empty(), "accept a %s deal" % kind)
	_check(float(game.counters.get("deals", 0)) >= 1.0, "deals are counted")
	game.deal_wait = 0.0
	game.tick_deals(1.0)
	game.decline_deal()
	_check(game.deal.is_empty(), "decline a deal")
	var bid: String = game.biz.keys()[0]
	var inc0: float = game.biz_income(bid)
	_check(game.hire_manager(bid) and game.has_manager(bid), "hire a manager")
	_check(game.biz_income(bid) < inc0 + 0.001, "manager takes a cut")
	game.cash = 1.0e9
	while game.buy_unit(bid):
		pass
	game.advance(1.0)
	_check(game.expanding(bid) or int(game.biz[bid]["stage"]) >= Data.MAX_STAGE, "manager starts the expansion")
	_check(game.rivals_beaten() >= 1, "beat at least one rival with $1B")
	# Quality of life: waiting time, streak, tab dots, remembered choices.
	game.cash = 0.0
	game.last_tap_at = 0.0   # not tapping now: the wait is income time
	game.recalc()
	var e: String = game.eta(game.income_per_hour * 0.5)
	_check(e.substr(0, 1).is_valid_int() and e.ends_with("min"), "waiting time reads like 30 min (%s)" % e)
	_check(game.eta(-1.0) == "", "no waiting time when you can afford it")
	var tday: int = game._today()
	# a3 M6: a brand-new game holds the day's calendar gift while the guide runs.
	var ui_keep: Dictionary = game.ui.duplicate()
	var taps_keep: int = game.taps
	var biz_keep: Dictionary = game.biz.duplicate(true)
	var cal_keep: Dictionary = game.calendar.duplicate(true)
	var cdays: float = float(game.counters.get("days_played", 0.0))
	game.ui.erase("guide_done")
	game.ui["guide_step"] = 0
	game.counters["days_played"] = 0.0   # a new game's first day
	game.streak_day = tday - 1
	game.calendar["day"] = tday - 1
	var rw_n: int = game.rewards.size()
	game._check_streak()
	_check(game.rewards.size() == rw_n, "a3 M6: the day's gift waits while the first-time guide runs")
	game.ui["guide_done"] = true
	game._check_streak()
	_check(game.rewards.size() == rw_n + 1 and int(game.calendar.get("day", -1)) == tday, "a3 M6: the gift comes the moment the guide ends, the same day")
	game._check_streak()
	_check(game.rewards.size() == rw_n + 1, "a3 M6: and only once")
	game.ui = {}
	game.taps = 0
	game.biz = {}
	game.counters["days_played"] = 0.0
	game.streak_day = tday - 1
	game.calendar["day"] = tday - 1
	_check(game._guide_holds_gifts(), "a3 M6: a brand-new game (no taps, no company) holds it before the guide shows")
	game.taps = 5
	_check(not game._guide_holds_gifts(), "a3 M6: a game with taps and no guide (the robot, tests) is never held")
	game.ui["guide_step"] = 2
	game.counters["days_played"] = 5.0
	_check(not game._guide_holds_gifts(), "a3 M6: a guide replayed on a later day holds nothing")
	game.ui = ui_keep
	game.ui["guide_done"] = true
	game.taps = taps_keep
	game.biz = biz_keep
	game.calendar = cal_keep
	game.counters["days_played"] = cdays
	game.recalc()
	game.streak_day = tday - 1
	game.streak = 2
	game.calendar["day"] = tday - 1   # (today's calendar box already filled when the game loaded)
	game._check_streak()
	_check(game.streak == 3 and not game.streak_unseen.is_empty(), "coming back the next day grows the streak")
	game.streak_day = tday - 3
	game._check_streak()
	_check(game.streak == 1, "missing days resets the streak")
	game.ui["invest_tab"] = 2
	var dd: Dictionary = game.to_dict()
	_check(int(dd["ui"]["invest_tab"]) == 2 and dd.has("streak"), "screen choices and streak are saved")
	# Quality of life 2: bulk actions, next achievement, sorting, quiet deals.
	game.cash = 1.0e9
	for b in Data.BUSINESSES:
		if not game.owns(b["id"]):
			game.open_business(b["id"], "Fill Test")
			break
	var nb: int = game.fill_all()
	var full := true
	for id in game.biz.keys():
		if int(game.biz[id]["units"]) < game.capacity(id):
			full = false
	_check(nb > 0 and full, "Fill all fills every company (%d bought)" % nb)
	var ready: int = game.expandable().size()
	_check(game.expand_all() == ready, "Expand all starts every ready expansion")
	var na: Dictionary = game.next_achievement()
	_check(not na.is_empty() and float(na["progress"]) < 1.0, "next achievement found (%s)" % na.get("title", ""))
	# One buzz when a caller and Motion.shake both ask for "error" (W3 leftover).
	var hk = root.get_node("Kit")
	hk.haptic("error")
	var hk_at: int = hk._haptic_at
	hk._haptic_at = hk_at - 50
	hk.haptic("error")
	var hk_same: bool = hk._haptic_at == hk_at - 50
	hk.haptic("light")
	_check(hk_same and hk._haptic_kind == "light", "Kit.haptic skips the same kind again within %d ms, not another kind" % hk.HAPTIC_GAP_MS)
	game.ui["deals_quiet"] = true
	game.away_unseen = false   # a leftover welcome-back card would count as a pop-up
	game.streak_unseen = []
	while root.get_node("Kit").close_top():   # a gift sheet may already be open
		await create_timer(0.3).timeout
	await create_timer(0.4).timeout
	game.deal = {"kind": "order", "id": game.biz.keys()[0], "value": 1.0, "title": "T", "text": "x", "yes": "Y"}
	main._show_deal()
	await create_timer(0.3).timeout
	if root.get_node("Kit").has_open():
		for it in root.get_node("Kit")._stack:
			print("OPEN POP-UP: ", it["root"].find_children("*", "Label", true, false).map(func(l): return l.text))
	_check(not root.get_node("Kit").has_open(), "quiet deals don't pop up")
	main.open_waiting_deal()
	await create_timer(0.3).timeout
	_check(root.get_node("Kit").has_open(), "a quiet deal opens from the Business tab")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	game.ui["deals_quiet"] = false
	game.deal = {}
	var inv2 = await _market_page(main, "stocks")
	_check(inv2 != null and inv2.only == 0 and not inv2._seg.visible, "Stocks hosts the Shares page with no tabs")
	game.ui["sort"] = "up"
	inv2.refresh()
	var first_row: Control = null
	var col: Node = inv2._share_rows["NRV"].get_parent()
	for ch in col.get_children():
		if ch is Row:
			first_row = ch
			break
	var best_sym := ""
	var best_ch := -1e9
	var nrv_owned: bool = game.holding(game.shares, "NRV") > 0.0
	for st in Data.STOCKS:
		if (game.holding(game.shares, st[0]) > 0.0) != nrv_owned:
			continue   # only compare within the same list (Yours or Market)
		if game.change_pct(st[0], 1440) > best_ch:
			best_ch = game.change_pct(st[0], 1440)
			best_sym = st[0]
	_check(first_row == inv2._share_rows[best_sym], "Rising sort puts the biggest riser first")
	_check(inv2._my_shares.get_parent().visible == (game.shares.size() > 0), "owned shares get their own section")
	game.ui["sort"] = ""
	main._clear_stack()
	main.show_page(0)
	await create_timer(0.4).timeout
	# Round 2 guards: tap cap, clock going back, penny investments, staking cap.
	var keep_sim: float = game.sim_time
	game.sim_time = -1.0  # the cap only applies to real play, not the simulator
	game.tap_cap = true
	game._tap_tokens = 7.0
	game._tap_ms = Time.get_ticks_msec()
	var t_before: int = game.taps
	for k in 40:
		game.tap()
	_check(game.taps - t_before <= 8, "taps are capped at about 7 a second (%d paid)" % (game.taps - t_before))
	game.tap_cap = false
	game.sim_time = keep_sim
	var day_tasks: Array = game.daily_tasks().duplicate(true)
	var real_t: float = game.sim_time
	game.sim_time = game.now() - 3 * 86400.0
	game._ensure_daily()
	_check(str(game.daily_tasks()) == str(day_tasks), "setting the clock back doesn't re-roll goals")
	game.sim_time = real_t
	var inv_before := 0.0
	for t in game.daily_tasks():
		if t["id"] == "invest":
			inv_before = float(t["progress"])
	game.cash += 1.0
	game.buy_asset("share", "NRV", 0.01)
	var inv_after := 0.0
	for t in game.daily_tasks():
		if t["id"] == "invest":
			inv_after = float(t["progress"])
	_check(inv_after == inv_before, "a 1p investment doesn't count for goals")
	_check(game._stake_scale() <= 1.0, "staking cap is shared across coins")
	# A version 2 save upgrades cleanly.
	var old: Dictionary = game._migrate({"version": 2, "cash": 5.0, "price_hist": {"SOL": [1.0]}})
	_check(int(old["version"]) == game.SAVE_VERSION and old["price_hist"].is_empty() and int(old["home"]) == 0, "v2 save upgrades")
	_check(game.completion() > 0.0 and game.completion() < 0.2, "completion is a small share")
	var st: Array = game.need_status(["biz", "shop", 5])
	_check(not st[0], "merger need not met yet")
	game.sim_time = -1.0

	# Every tab opens.
	for i in 5:
		main.show_page(i)
		await create_timer(0.4).timeout
	main.show_page(0)
	await process_frame

	# The chart look (ChartKit): every value range is finite and never zero
	# wide (a flat line sits in the middle, never on an edge), and the value
	# lines are round figures inside it.
	var spans_ok := true
	for c in [[0.0, 0.0], [5.0, 5.0], [0.0000081, 0.0000083], [1.0, 1.0e9], [-200.0, 300.0], [2.0, 1.0]]:
		var sp: Vector2 = ChartKit.span(float(c[0]), float(c[1]))
		var tk: Array = ChartKit.ticks(sp.x, sp.y, 3)
		var inside := tk.all(func(v): return float(v) >= sp.x - 1e-12 and float(v) <= sp.y + 1e-12)
		if not (is_finite(sp.x) and is_finite(sp.y) and sp.y > sp.x and sp.x <= minf(c[0], c[1]) and sp.y >= maxf(c[0], c[1]) and inside and tk.size() >= 1):
			spans_ok = false
	_check(spans_ok, "chart ranges are finite, never zero wide, and hold every point")
	_check(ChartKit.span(5.0, 5.0).x < 5.0 and ChartKit.span(5.0, 5.0).y > 5.0, "a flat chart line sits inside its range, not on an edge")

	# New invest screens build and their sheets open without errors.
	for spec in [["share", "NRV"], ["share", "QSF"], ["coin", "XRP"], ["coin", "PEPE"]]:
		var pg = load("res://scripts/asset_detail.gd").new(spec[0], spec[1])
		main.push(pg)
		await create_timer(0.5).timeout
		for r in ["1H", "1D", "1W"]:
			pg._chart.set_range(r)
			await process_frame
		pg._on_buy()
		await create_timer(0.5).timeout   # past the one-tap guard (BusinessPage.once)
		root.get_node("Kit").close_top()
		pg._on_sell()
		await create_timer(0.3).timeout
		root.get_node("Kit").close_top()
		if spec[0] == "coin":
			pg._on_stake()
			await create_timer(0.3).timeout
			root.get_node("Kit").close_top()
		pg._on_scrub(1.0, 3, 10)
		pg._on_scrub(-1.0, -1, 0)
		_check(pg._price.text.begins_with("£"), "%s page shows a price" % spec[1])
		main.pop()
		await create_timer(0.5).timeout
	for path in ["res://scripts/goals_page.gd", "res://scripts/rivals_page.gd", "res://scripts/settings_page.gd", "res://scripts/achievements_page.gd", "res://scripts/records_page.gd"]:
		var gp = load(path).new()
		main.push(gp)
		await create_timer(0.5).timeout
		_check(gp.body.get_child_count() > 2, "%s builds" % path.get_file())
		main.pop()
		await create_timer(0.5).timeout
	# Turning the phone keeps what's open: the page stack and a pop-up.
	var kit_r = root.get_node("Kit")
	main.push(load("res://scripts/settings_page.gd").new())
	await create_timer(0.5).timeout
	kit_r.sheet("Rotate test", "Stays open", [{"text": "Close", "style": "plain"}])
	await create_timer(0.3).timeout
	var stack_n: int = main._stack.size()
	root.size = Vector2i(844, 390)
	await create_timer(0.4).timeout
	_check(kit_r.landscape and root.get_visible_rect().size.y < 400.0, "turning the phone switches to the landscape layout")
	_check(main._stack.size() == stack_n and kit_r.has_open(), "turning the phone keeps the open page and pop-up")
	_check(main._nav.vertical and main.back_btn.visible, "landscape: tab rail on the left with back under it")
	var sp: Control = kit_r._stack.back()["panel"]
	var vw: float = root.get_visible_rect().size.x
	_check(absf(sp.position.x + sp.size.x * 0.5 - vw * 0.5) < 2.0 and sp.size.x <= 421.0, "an open pop-up re-centres when the phone turns")
	root.size = Vector2i(390, 844)
	await create_timer(0.4).timeout
	_check(not kit_r.landscape and not main._nav.vertical, "turning back restores portrait")
	while kit_r.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.5).timeout
	# Buying a home from the Property list moves it to "Yours" at once.
	main.show_page(2)
	await create_timer(0.4).timeout
	var ivp = main.page(2)
	ivp._seg.select(1, true)
	await create_timer(0.5).timeout
	var free_i := -1
	for pi in range(Data.PROPERTIES.size()):
		if not game.prop_owned(pi):
			free_i = pi
			break
	# Property has two tabs: Buy (what is for sale) and My properties (what you own).
	_check(InvestPage.default_tab() == (1 if game.props_owned() > 0 else 0), "Property opens on My properties when you own one, else Buy")
	ivp._psub.select(0, true)
	await create_timer(0.3).timeout
	_check(ivp._buy_box.visible and not ivp._mine_box.visible and ivp._prop_rows[free_i].get_parent() == ivp._all_props, "Buy lists a property you do not own")
	game.cash += game.prop_price(free_i) + 10.0
	game.buy_property(free_i)
	await create_timer(0.6).timeout
	_check(ivp._prop_rows[free_i].get_parent() == ivp._my_props, "a bought home shows under Yours without leaving the page")
	_check(ivp._prop_rows[free_i].get_parent() != ivp._all_props, "a bought home leaves the Buy list")
	ivp._psub.select(1, true)
	await create_timer(0.3).timeout
	_check(ivp._mine_box.visible and not ivp._buy_box.visible and not ivp._mine_empty.visible, "My properties shows what you own")
	var saved_props: Dictionary = game.props.duplicate(true)
	game.props = {}
	game.recalc()
	ivp.refresh()
	_check(ivp._mine_empty.visible and ivp._mine_empty.text.contains("None yet"), "My properties with none says None yet")
	_check(InvestPage.default_tab() == 0, "no property: Property opens on Buy")
	game.props = saved_props
	game.props.erase(str(free_i))   # leave the rest of the test as it was
	game.recalc()
	ivp._seg.select(0, true)
	# Opening a page and backing out very fast must not leave a blank tab.
	main.show_page(2)
	await create_timer(0.5).timeout
	main.page(2)._open("share", "OSB")
	await create_timer(0.1).timeout
	main._on_back()
	await create_timer(1.0).timeout
	_check(main.page(2).visible and main.page(2).modulate.a > 0.95, "fast back leaves the tab visible")
	main.page(2)._open("share", "OSB")
	await create_timer(0.15).timeout
	main.show_page(2)
	await create_timer(1.0).timeout
	_check(main.page(2).modulate.a > 0.95 and absf(main.page(2).position.x) < 1.0, "tapping the same tab mid-slide leaves it clean")
	# Spam: fast tab switching, repeated pushes, back hammering.
	for k in 30:
		main.show_page(k % 3)
		await process_frame
	main.show_page(1)
	await create_timer(0.2).timeout
	main.show_page(0)
	await create_timer(0.8).timeout
	_check(main._pages[0].visible and main._pages[0].modulate.a > 0.95, "fast tab switching never leaves a blank screen")
	for k in 10:
		main.push(load("res://scripts/goals_page.gd").new())
		await process_frame
	await create_timer(0.6).timeout
	_check(main._stack.size() == 1, "hammering a button opens one page, not %d" % main._stack.size())
	await create_timer(0.5).timeout
	main.push(load("res://scripts/rivals_page.gd").new())
	await create_timer(0.6).timeout
	var top = main._stack.back()
	for k in 3:
		top.pop_page.emit()
	await create_timer(0.8).timeout
	_check(main._stack.size() == 1, "three quick back taps close only the top page")
	main.show_page(0)
	await create_timer(0.4).timeout
	var np = load("res://scripts/news_page.gd").new()
	main.push(np)
	await create_timer(0.5).timeout
	_check(np._list.get_child_count() >= 30, "news page lists headlines")
	main.pop()
	await create_timer(0.5).timeout
	main.show_page(2)
	await create_timer(0.4).timeout
	for i in 3:
		main.page(2)._seg.select(i, true)
		await process_frame
	main.page(2)._seg.select(0, true)
	var inv = await _market_page(main, "stocks")
	inv._sector = "Tech"
	inv.refresh()
	var shown := 0
	var tech_owned := 0
	for sst in Data.STOCKS:
		var rr: Control = inv._share_rows[sst[0]]
		if rr.is_inside_tree() and rr.get_parent() == inv._all_shares:
			shown += 1
		if sst[4] == "Tech" and game.holding(game.shares, sst[0]) > 0.0:
			tech_owned += 1
	_check(shown == 3 - tech_owned, "sector filter shows Tech only in the market list (%d)" % shown)
	var lines := 0
	for ch in inv._all_shares.get_children():
		if not (ch is Row):
			lines += 1
	_check(lines == maxi(0, shown - 1), "a divider only between rows")
	main._clear_stack()
	main.show_page(0)
	await process_frame

	# Save and load round trip.
	game.save_game()
	var saved_cash: float = game.cash
	game.cash = 0.0
	game.level = 1
	game.load_game()
	_check(game.cash >= saved_cash - 0.01, "save/load keeps cash")
	_check(game.level == 2, "save/load keeps level")
	_check(game.owns("shop") and game.biz["shop"]["stage"] == 2, "save/load keeps businesses")
	_check(game.props_owned() == 1, "save/load keeps property")
	_check(game.staked("XRP") > 0.0 and game.stake_left("XRP") > 0.0, "save/load keeps staking")
	_check(game.news.size() >= 30 and game.hist_h["NRV"].size() >= 160, "save/load keeps news and charts")
	# Backup code: round trip, small, and bad codes are refused safely.
	var code: String = game.backup_code()
	_check(code.begins_with("SOL1:") and code.length() < 60000, "backup code is small (%d chars)" % code.length())
	var keep_cash: float = game.cash
	var keep_props: int = game.props_owned()
	var keep_staked: float = game.staked("XRP")
	game.cash = 1.0
	_check(not game.restore_code("hello"), "junk code refused")
	_check(not game.restore_code(code.substr(0, code.length() - 40)), "cut-off code refused")
	_check(not game.restore_code("SOL1:999999999:AAAA"), "fake size refused")
	_check(game.cash == 1.0, "failed restore changes nothing")
	# Codes with a damaged record are refused before anything is written.
	var good: Dictionary = game.to_dict()
	var bad_cases := []
	var bd1: Dictionary = good.duplicate(true)
	if not bd1["biz"].is_empty():
		bd1["biz"][bd1["biz"].keys()[0]]["stage"] = 1.0e9
		bad_cases.append(bd1)
	var bd2: Dictionary = good.duplicate(true)
	bd2["version"] = 1.0e30
	bad_cases.append(bd2)
	var bd3: Dictionary = good.duplicate(true)
	bd3["cash"] = 1.0e300
	bad_cases.append(bd3)
	var bd4: Dictionary = good.duplicate(true)
	bd4["shares"]["NRV"] = {}
	bad_cases.append(bd4)
	var bd5: Dictionary = good.duplicate(true)
	bd5["rebirth"]["nodes"] = []
	bad_cases.append(bd5)
	var bad_refused := 0
	for bc in bad_cases:
		if game.save_problem(bc) != "":
			bad_refused += 1
	_check(bad_refused == bad_cases.size() and game.save_problem(good) == "", "damaged records in a code are refused, a good one passes (%d/%d)" % [bad_refused, bad_cases.size()])
	game.restore_guard = false   # these tests restore into the same game on purpose
	_check(game.restore_code(code), "backup restores")
	_check(absf(game.cash - keep_cash) <= maxf(1.0, keep_cash * 1e-6) and game.props_owned() == keep_props and absf(game.staked("XRP") - keep_staked) <= keep_staked * 1e-6, "restore brings back cash, property and staking (%.2f/%.2f %d/%d %.6f/%.6f)" % [game.cash, keep_cash, game.props_owned(), keep_props, game.staked("XRP"), keep_staked])
	_check(game.hist_h["NRV"].size() >= 160, "charts rebuilt after restore")
	_check(int(game.casino.get("jp_salt", 0.0)) != 0 or game.restore_code(code) and int(game.casino.get("jp_salt", 0.0)) != 0, "a restore gives fresh jackpot luck")
	_short_codes(game, code)

	# 1.3 security: a damaged backup code never replaces the save; the game
	# before a restore is kept apart; saves never hold inf or NaN.
	_check(FileAccess.file_exists("user://save.pre_restore.json"), "a restore keeps the game it replaced (save.pre_restore.json)")
	var good_d: Dictionary = game.to_dict()
	var cash_before_bad: float = game.cash
	var bad_codes: Array = []
	for dmg in [["biz", "text"], ["casino", [1, 2]], ["cash", "lots"], ["level", 1.0e300], ["rebirth", "x"], ["rewards", [1, 2]], ["history", {"a": 1}]]:
		var bd: Dictionary = good_d.duplicate(true)
		bd[dmg[0]] = dmg[1]
		bad_codes.append(_code_of(JSON.stringify(bd)))
	var inf_txt: String = JSON.stringify(good_d).replace('"cash":', '"cash":1e999,"x_old_cash":')
	bad_codes.append(_code_of(inf_txt))
	var refused := 0
	for bc in bad_codes:
		if not game.restore_code(bc):
			refused += 1
	_check(refused == bad_codes.size() and absf(game.cash - cash_before_bad) < 0.01, "damaged backup codes are refused and change nothing (%d of %d)" % [refused, bad_codes.size()])
	_check(game._field({"a": "x"}, "a", 1.0) == 1.0 and game._field({"a": 3}, "a", 1.0) == 3 and game._field({}, "a", [1]) == [1], "a damaged field loads its default")
	var sj = JSON.parse_string(game.save_json())
	var tj = JSON.parse_string(JSON.stringify(game.to_dict()))
	sj.erase("saved_at")
	tj.erase("saved_at")
	_check(JSON.stringify(sj, "", true) == JSON.stringify(tj, "", true), "the fast save writes exactly the full save")
	var keep_c: float = game.cash
	game.cash = INF
	var inf_save = JSON.parse_string(game.save_json())
	game.cash = keep_c
	_check(typeof(inf_save) == TYPE_DICTIONARY and is_finite(float(inf_save["cash"])), "a save never holds inf (it stays readable)")
	var Up = load("res://scripts/updater.gd")
	_check(Up.is_newer("v1.3.2", "1.2.97") and Up.is_newer("1.3.104", "1.3.99") and not Up.is_newer("1.2.97", "1.3.2") and not Up.is_newer("1.3.5", "1.3.5"), "updates compare whole versions (1.3.2 is newer than 1.2.97)")

	# Offline earnings are capped at 8 hours (goals off, so a goal reward
	# landing at the same moment isn't counted).
	game.weekly = {"week": game._week(), "tasks": []}
	game.daily = {"day": game._today(), "tasks": []}
	var inc: float = game.income_per_hour
	var c1: float = game.cash
	game.apply_offline(24 * 3600)
	_check(game.away_earned <= inc * 8.0 * 1.2 + 1.0, "offline capped near 8 h (%.1f h, boost %s, managers %s)" % [game.away_earned / maxf(inc, 1.0), game.ibost_active(), game.metric("managers")])  # rewards may also land
	_new_game(game)

	# Storage stays bounded: logs rotate and the save file stays small.
	var gl = root.get_node("GameLog")
	for i in 6000:
		gl.info("test", "Filler line %d to check that log files rotate and never grow without limit." % i)
	_check(gl.logs_size() < 3 * 200000 + 300000, "logs stay capped (%s)" % gl.bytes(gl.logs_size()))
	var rep: String = gl.report()
	_check(rep.begins_with("=== Sol problem report") and rep.length() < 120000, "problem report builds and stays small")
	game.sim_time = game.now()
	game.cash = 1.0e13
	for b in Data.BUSINESSES:
		game.open_business(b["id"], b["names"][0])
	for i in range(Data.PROPERTIES.size()):
		game.buy_property(i)
	for i in 2200:
		game._record_history()
	game.advance(30.0 * 86400.0)
	game.sim_time = -1.0
	game.save_game()
	var save_size: int = gl.file_size("user://save.json")
	_check(save_size < 400000, "save stays small after a month of data (%s)" % gl.bytes(save_size))
	_new_game(game)

	# Update card on Profile, and old update files are cleaned up.
	var up = root.get_node("Updater")
	up.latest_version = "9.9.999"   # newer than this build: older ones are never offered
	up._set_state(up.State.AVAILABLE)
	_check(up.has_update(), "a newer version is an update")
	up.latest_version = "1.0.7"
	_check(not up.has_update(), "an older version is never offered as an update")
	up.latest_version = "9.9.999"
	main.show_page(0)
	await create_timer(0.4).timeout
	main._update_badges()
	_check(main._nav._badges[4].visible, "Profile tab shows a dot for a new update")
	main.show_page(4)
	await create_timer(0.4).timeout
	main._update_badges()
	var prof = main.page(4)
	_check(prof._upd_card.visible and prof._upd_btn.text == "Update", "update card shows on Profile")
	_check(not main._nav._badges[4].visible, "no dot on the tab you're on")
	main.show_page(0)
	await create_timer(0.2).timeout
	main._update_badges()
	_check(not main._nav._badges[4].visible, "seen once, the update dot stays cleared")
	main.show_page(4)
	await create_timer(0.2).timeout
	up.progress = 0.42
	up._set_state(up.State.DOWNLOADING)
	_check(prof._upd_btn.text == "Downloading 42%", "download progress shows")
	up._set_state(up.State.IDLE)
	_check(not prof._upd_card.visible, "card hides when up to date")
	var f := FileAccess.open("user://update.apk", FileAccess.WRITE)
	f.store_string("x")
	f.close()
	f = FileAccess.open("user://update.txt", FileAccess.WRITE)
	f.store_string("1.0.0")
	f.close()
	up._cleanup_old_download()
	_check(not FileAccess.file_exists("user://update.apk"), "old update file is deleted")
	main.show_page(0)

	# Exploit fixes from play-testing.
	_new_game(game)
	game.sim_time = 1.8e9
	game.cash = 1.0e6
	game.open_business("shop", "Test Shop")
	game.open_business("taxi", "Test Taxi")
	game.weekly = {"week": game._week(), "tasks": []}
	game.daily = {"day": game._today(), "tasks": []}
	game.recalc()
	var plain: float = game.income_per_hour
	if game.ibost_ready():
		game.start_ibost()
	game.recalc()
	var cash_ib: float = game.cash
	game.sim_time += 12 * 3600.0
	game.apply_offline(12 * 3600.0)
	var paid: float = game.away_earned  # achievements may also pay out here
	_check(paid <= plain * 12.0 * 1.02 + 10.0, "x2 boost isn't paid twice while away (%.1f h of income)" % (paid / maxf(plain, 1.0)))
	var bid2: String = game.biz.keys()[0]
	game.cash = 1.0e12
	while game.buy_unit(bid2):
		pass
	game.deal = {"kind": "buyer", "id": bid2, "value": game.unit_price(bid2) / Data.UNIT_PRICE_GROWTH * 1.15}
	var cash_b: float = game.cash
	game.accept_deal()
	game.buy_unit(bid2)
	_check(game.cash - cash_b < game.unit_price(bid2) * 0.2, "selling an outlet to a buyer and rebuying isn't a money loop")
	var code2: String = game.backup_code()
	var p1: float = game.price("PEPE")
	game.sim_time += 8 * 3600.0
	game.restore_code(code2)
	_check(absf(game.price("PEPE") - p1) < p1 * 0.001, "restoring a backup doesn't re-roll prices")
	game.sim_time = -1.0
	_new_game(game)
	# Bulk buy: the cost shown is exactly what is spent; Max never overspends.
	game.cash = 1.0e6
	game.open_business("shop", "Bulk Test")
	var bn: int = game.bulk_count("shop", 10)
	var bc: float = game.bulk_cost("shop", bn)
	var bcash: float = game.cash
	var bgot: int = game.buy_units("shop", bn)
	_check(bn == 4 and bgot == bn and absf((bcash - game.cash) - bc) < 0.01, "x10 buys up to the room left and costs what it shows (%d, %.2f vs %.2f)" % [bgot, bcash - game.cash, bc])
	_new_game(game)
	game.cash = 1.0e4
	game.open_business("shop", "Max Test")
	game.cash = 3000.0
	var mx: int = game.bulk_count("shop", 0)
	var mc: float = game.bulk_cost("shop", mx)
	_check(mx >= 2 and mc <= 3000.0 and game.bulk_cost("shop", mx + 1) > 3000.0, "Max buys as many as the cash covers (%d for %.2f)" % [mx, mc])
	_check(game.buy_units("shop", mx + 1) == 0 or mx + 1 > game.capacity("shop"), "a bulk buy you can't afford buys nothing")
	_new_game(game)
	# Milestones, synergies and the achievement bonus.
	game.cash = 1.0e9
	game.open_business("food", "Mile Test")
	_check(is_equal_approx(game.milestone_mult("food"), 1.0), "no milestone with one unit")
	game.biz["food"]["stage"] = 2
	game.biz["food"]["units"] = 5
	game.recalc()
	_check(is_equal_approx(game.milestone_mult("food"), 1.1), "5 units gives the first milestone")
	_check(not game.synergy_ready("delivery") and not game.buy_synergy("delivery"), "a synergy needs its other company first")
	game.open_business("taxi", "Syn Test")
	game.biz["taxi"]["stage"] = 3
	var inc1: float = game.biz_income("food")
	var cs: float = game.cash
	_check(game.buy_synergy("delivery") and absf(cs - game.cash - 6.0e4) < 0.01, "a ready synergy can be bought for its price")
	_check(absf(game.biz_income("food") / inc1 - 1.3) < 0.001, "the synergy lifts its target by 30%")
	_check(not game.buy_synergy("delivery"), "a synergy can only be bought once")
	var ab: float = game.ach_bonus()
	for k in 200:
		game.achieved["fake_%d" % k] = true
	_check(is_equal_approx(game.ach_bonus(), Data.ACH_BONUS_CAP) and ab < Data.ACH_BONUS_CAP, "achievement bonus is capped")
	_new_game(game)
	# Crits and golden sun buffs.
	game.cash = 1.0e6
	game.open_business("shop", "Crit Test")
	game.tap_cap = false
	var cr0: int = int(game.counters.get("crits", 0))
	for k in 4000:
		game.tap()
	var crits: int = int(game.counters.get("crits", 0)) - cr0
	_check(crits > 100 and crits < 260, "about 4%% of taps are critical (%d of 4000)" % crits)
	game.frenzy_until = game.now() + 20.0
	game.boost_until = game.now() + 60.0
	var tv: float = game.tap_value()
	var ftop := 0.0
	for k in 300:
		var got: float = game.tap()
		if not game.last_tap_crit:
			ftop = maxf(ftop, got)
	_check(absf(ftop / tv - (Data.FRENZY_MULT + game.BOOST_MULT)) < 0.01, "Frenzy and the x3 boost add up to x8 (x%.2f)" % (ftop / tv))
	game.frenzy_until = 0.0
	game.boost_until = 0.0
	var kinds := {}
	for k in 400:
		game.catch_sun()
		kinds[game.last_sun] = int(kinds.get(game.last_sun, 0)) + 1
	_check(kinds.has("cash") and kinds.has("frenzy") and kinds.has("rush"), "suns give cash, Frenzy or Rush (%s)" % str(kinds))
	game.rush_until = game.now() + 600.0
	game.recalc()
	var plain_h: float = game.income_per_hour
	game.sim_time = game.now()
	game.apply_offline(3600.0)
	_check(game.away_earned <= plain_h * 1.02 + 10.0, "Rush never pays while away (%.2f h)" % (game.away_earned / maxf(1.0, plain_h)))
	game.sim_time = -1.0
	_new_game(game)
	# Crypto mining: rig prices climb across all coins, mining pays coins,
	# is capped, counts only 8 h while away, and a restore pays nothing.
	game.cash = 1.0e9
	for mbid in ["shop", "taxi", "shipping"]:
		game.open_business(mbid, "Mine Test")
		while game.buy_unit(mbid):
			pass
	var rp0: float = game.rig_price()
	_check(game.buy_rig("SOL") and game.buy_rig("AVAX") and absf(game.rig_price() - rp0 * Data.RIG_GROWTH * Data.RIG_GROWTH) < 1.0, "rig prices climb across all coins")
	game.recalc()
	var mph: float = game.mine_per_hour("SOL")
	var kq0: float = game.holding(game.coins, "SOL")
	game.advance(3600.0)
	_check(mph > 0.0 and absf(game.holding(game.coins, "SOL") - kq0 - mph) < mph * 0.05 + 1e-9, "a rig mines its coin each hour (%.4f)" % mph)
	for k in 30:
		game.cash = 1.0e15
		game.buy_rig("LTC")
	game.recalc()
	var hash_now: float = float(game.miners.get("hash", 0.0))
	var raw_mine := hash_now * Data.MINE_YIELD * float(game.mine_eff.get(game.mine_target, 1.0))
	var mine_cap_v := maxf(Data.MINE_CAP_FLOOR, Data.MINE_CAP * game.business_per_hour())
	_check(absf(game.mining_value_per_hour() - minf(raw_mine, mine_cap_v)) < 1.0, "each miner earns 4% of its price an hour, up to a quarter of company income")
	_check(raw_mine > mine_cap_v, "30 miners on a small empire hit the mining cap")
	# Miner upgrades: cooling lifts the cap, chips speed mining up; both stop at their max.
	game.cash = 1.0e30
	var capped_before: float = game.mining_value_per_hour()
	_check(game.buy_miner_up("cool") and game.miner_up_level("cool") == 1 and is_equal_approx(game.mine_cap(), Data.MINE_CAP + 0.05), "cooling raises the mining cap")
	_check(game._mine_cap_value() >= mine_cap_v and game.mining_value_per_hour() >= capped_before, "a higher cap never pays less (the £2K floor may still rule on a tiny empire)")
	for k in 10:
		game.buy_miner_up("cool")
		game.buy_miner_up("speed")
		for j in 10:
			game.buy_miner()   # a3 M7: past the cap only up to the next cooling level
	_check(game.miner_up_level("cool") == Data.MINER_UPS["cool"]["max"] and game.miner_up_level("speed") == Data.MINER_UPS["speed"]["max"] and game.miner_up_cost("speed") == 0.0, "miner upgrades stop at their max")
	var mk_raw: float = game._mine_raw_value()
	_check(absf(mk_raw - float(game.miners["hash"]) * Data.MINE_YIELD * float(game.mine_eff.get(game.mine_target, 1.0)) * 1.75) < 1.0, "five chip levels mine 75% faster")
	var mup_old: Dictionary = game.to_dict()
	mup_old["miners"] = {"n": 3, "hash": 100.0}
	_check(int(mup_old["miners"].get("speed", 0)) == 0, "old saves have no miner upgrades")
	# a3 M7: at the cap with cooling maxed, one more miner adds nothing: not sold.
	game.cash = 1.0e30
	var m_keep: int = game.rigs_total()
	var c_keep: float = game.cash
	_check(game.mining_capped() and game.miner_gain() <= 0.0 and game.miner_block_reason() != "" and not game.buy_miner() and game.rigs_total() == m_keep and game.cash == c_keep, "a3 M7: a capped miner can't be bought (%s)" % game.miner_block_reason())
	game.miners["n"] = Data.RIG_MAX
	_check(game.rigs_total() == Data.RIG_MAX and not game.buy_miner() and game.rigs_total() == Data.RIG_MAX, "never more than %d miners" % Data.RIG_MAX)
	var mv0: float = float(game.counters.get("mined_value", 0.0))
	game.sim_time = game.now()
	game.apply_offline(48.0 * 3600.0)
	var mined_away: float = float(game.counters.get("mined_value", 0.0)) - mv0
	_check(mined_away <= game.mining_value_per_hour() * 8.0 * 1.3 + 1.0, "mining away counts at most 8 h (%.1f h)" % (mined_away / maxf(1.0, game.mining_value_per_hour())))
	var mcode: String = game.backup_code()
	var mq: float = game.holding(game.coins, "SOL")
	game.sim_time += 24.0 * 3600.0
	game.restore_code(mcode)
	_check(absf(game.holding(game.coins, "SOL") - mq) <= mq * 0.001 + 1e-9, "restoring a backup mines nothing")
	# An old (v9) backup code converts its coins at today's price, so waiting
	# for a coin to rise and then restoring gains nothing.
	var oldd := {"version": 9, "cash": 1.0, "coins": {"EMB": {"qty": 1000.0, "cost": 4.2}}, "prices": {"EMB": 0.0042}}
	game.prices["SHIB"] = 0.000015 * 10.0
	var conv: Dictionary = game._migrate(oldd.duplicate(true), game.prices)
	var conv_val: float = float(conv["coins"]["SHIB"]["qty"]) * game.price("SHIB")
	_check(absf(conv_val - 4.2) < 0.01, "old backup coins keep their value at today's price (%.3f)" % conv_val)
	# Switching the coin keeps the earnings the same, and moves new coins to it.
	game.mine_eff = {}   # no mining news, so every coin earns the same
	var mv1: float = game.mining_value_per_hour()
	_check(game.set_mine_target("ETH") and absf(game.mining_value_per_hour() - mv1) <= mv1 * 0.001 + 1e-9 and game.mine_per_hour("SOL") == 0.0 and game.mine_per_hour("ETH") > 0.0, "switching miners to another coin keeps the same earnings")
	# Reset then restore can't re-roll the market.
	var pr0: float = game.price("PEPE")
	var rcode: String = game.backup_code()
	_new_game(game)
	_check(absf(game.price("PEPE") - pr0) < pr0 * 0.001, "a reset keeps the live market")
	game.restore_code(rcode)
	_check(absf(game.price("PEPE") - pr0) < pr0 * 0.001 and game.rigs_total() > 0, "reset then restore brings back rigs and keeps prices")
	for c in Data.COINS:
		if game.price(c[0]) <= 0.0:
			_check(false, "coin %s has a price" % c[0])
	game.sim_time = -1.0
	_new_game(game)
	# Restore guard: a backup can't rewind the game it came from, even after a reset.
	game.restore_guard = true
	game.sim_time = -1.0
	_new_game(game)
	game.cash = 5000.0
	game.save_game()
	var gcode: String = game.backup_code()
	var gk := str(int(game.started_at))
	game._guard[gk] = game.now() + 3600.0   # the game has moved on an hour
	_check(not game.restore_code(gcode) and game.restore_error != "", "an older backup can't rewind the same game")
	_new_game(game)
	_check(not game.restore_code(gcode), "nor after a reset")
	game._guard.erase(gk)
	_check(game.restore_code(gcode), "it works on a new phone (no record of that game)")
	game.restore_guard = false
	_new_game(game)
	# Rebirth: every saved key is either kept or cleared, nothing forgotten.
	var rb_keys: Array = game.to_dict().keys()
	var rb_unlisted: Array = []
	for k in rb_keys:
		if k in ["version", "saved_at"]:
			continue
		var rb_n_in := int(k in game.REBIRTH_RESET) + int(k in game.REBIRTH_KEEP)
		if rb_n_in != 1:
			rb_unlisted.append(k)
	_check(rb_unlisted.is_empty(), "every saved field is either kept or cleared by a rebirth %s" % str(rb_unlisted))
	_new_game(game, true)
	game.cash = Data.REBIRTH_MIN * 0.9
	_check(game.rebirth_pending() == 0 and game.do_rebirth() == 0, "no rebirth below %s" % game.money_short(Data.REBIRTH_MIN))
	game.cash = 1.0e13
	game.ui["sci"] = true
	game.sci = true
	game.achieved["test_ach"] = true
	game.open_business("shop", "Reborn Test")
	game.add_reward("rb_test", "goal", "Hoarded", 5.0e12)
	game.restore_guard = true
	game.save_game()
	var rb_code: String = game.backup_code()
	var rb_pend: int = game.rebirth_pending()
	var rb_expect: int = game.with_bonus(game.rbp_for(game.run_gain() + game.claims_waiting()))
	game.ui["slots_free"] = {"theme": "neon", "left": 3, "line": 1.0, "run": 0, "held": {"vault": {"theme": "vault", "left": 4, "line": 1.0, "run": 0}}}
	game._day_add(5.0e9)
	var rb_got_rb: int = game.do_rebirth()
	_check(not game.ui.has("slots_free"), "r7: a rebirth drops every machine's waiting free spins")
	_check(float(game.counters.get("run_day_earned", -1.0)) == 0.0 and float(game.counters["run_best_day"]) == 0.0, "r7: a rebirth starts the run's best day again (%.0f)" % float(game.counters.get("run_day_earned", -1.0)))
	_check(rb_pend == rb_expect and rb_got_rb == rb_expect and rb_expect > game.rbp_for(1.0e13 - 1.0e9) and game.rbp_for(1.0e13) == 1258, "£10T gives 1,258 RBP (past the soft cap); a waiting £5T reward is claimed first and shown (%d)" % rb_got_rb)
	var gift_ok: bool = game.biz.size() == Data.REBIRTH_GIFT
	for gi in Data.REBIRTH_GIFT:
		var gb: Dictionary = game.biz.get(String(Data.BUSINESSES[gi]["id"]), {})
		gift_ok = gift_ok and int(gb.get("units", 0)) == 1 and int(gb.get("stage", 0)) == 1
	_check(game.cash == 0.0 and gift_ok and game.level == 1, "rebirth clears money and companies; C2: the first %d companies come open (one unit each, nothing paid)" % Data.REBIRTH_GIFT)
	_check(game.rebirth_pending() == 0 and game.run_gain() == 0.0 and is_equal_approx(game.run_start_worth(), game.business_value()), "C2: the gift is the run's start, so it gives no points (start worth %s)" % game.money_short(game.run_start_worth()))
	_check(game.rewards.is_empty(), "rebirth leaves no unclaimed rewards (claimed into the old run, never carried into the new one)")
	_check(game.achieved.has("test_ach") and game.sci, "rebirth keeps achievements and settings")
	_check(game.rebirths() == 1 and game.rbp_free() == rb_got_rb, "RBP banked")
	var cash_keep: float = game.cash
	game.cash = 6.7e21   # months of waiting: the old formula gave 87,000 RBP
	var huge: int = game.rebirth_pending()
	_check(huge > 1000 and huge < RebirthTree.total_cost() / 3, "a huge fortune can't buy the whole tree in one rebirth (%d RBP)" % huge)
	game.cash = cash_keep
	game._guard[str(int(game.started_at))] = game.now() + 3600.0
	_check(not game.restore_code(rb_code), "a backup from before a rebirth can't undo it")
	game.restore_guard = false
	# The tree: only nodes next to something owned, paid in RBP, effects add up.
	_check(not game.buy_node("emp_t1"), "can't buy a node that isn't linked to yours")
	var rb_inc0: float = game.rb("income")
	_check(game.buy_node("emp_g") and game.rb("income") > rb_inc0, "buying the Empire gate adds company income")
	_check(game.node_open("emp_t1") and game.node_open("hand_g"), "its neighbours open up (trunk and ring)")
	var rb_all_cost := 0
	for nd in RebirthTree.nodes():
		rb_all_cost += int(nd["cost"])
	_check(RebirthTree.nodes().size() >= 150 and rb_all_cost > 5000, "the tree is big (%d nodes, %d RBP)" % [RebirthTree.nodes().size(), rb_all_cost])
	var rb_ids := {}
	for nd in RebirthTree.nodes():
		rb_ids[nd["id"]] = true
	_check(rb_ids.size() == RebirthTree.nodes().size(), "node rb_ids are unique")
	var rb_min := 1.0e9
	var rb_ns: Array = RebirthTree.nodes()
	for i in rb_ns.size():
		for j in range(i + 1, rb_ns.size()):
			rb_min = minf(rb_min, Vector2(rb_ns[i]["x"], rb_ns[i]["y"]).distance_to(Vector2(rb_ns[j]["x"], rb_ns[j]["y"])))
	_check(rb_min * 0.62 >= 48.0, "tree nodes sit at least 48 px apart at the starting zoom (%.0f px)" % (rb_min * 0.62))
	_check(int(RebirthTree.node("u_casino")["cost"]) + int(RebirthTree.node("emp_g")["cost"]) <= 10 * Data.RBP_SCALE, "a rebirth at £10B (%d RBP) can reach the casino" % game.rbp_for(Data.RBP_REF))
	game.cash = 1.0e6
	game.open_business("shop", "Tree Test")
	game.recalc()
	var rb_with_node: float = game.income_per_hour
	game.rebirth["nodes"].erase("emp_g")
	game._rb_cache = {}
	game.recalc()
	_check(rb_with_node > game.income_per_hour * 1.05, "tree income really raises income")
	game.rebirth["nodes"]["emp_g"] = true
	game._rb_cache = {}
	game.save_game()
	game.load_game()
	_check(game.node_owned("emp_g") and game.rebirths() == 1, "tree and rebirth count survive save and load")
	var rb_old12: Dictionary = game.to_dict()
	rb_old12["version"] = 12
	rb_old12.erase("rebirth")
	var rb_mig: Dictionary = game._migrate(rb_old12)
	_check(int(rb_mig["version"]) == game.SAVE_VERSION and rb_mig.has("rebirth") and (rb_mig["rebirth"]["nodes"] as Dictionary).is_empty(), "v12 saves load with an empty tree")
	_new_game(game, true)
	# Casino: locked until bought, bets and wins capped by income, every
	# round saved at once, chips go on rebirth but the unlock stays.
	_new_game(game, true)
	game.cash = 1.0e6
	_check(not game.casino_open() and not game.buy_chips(100.0), "casino starts locked")
	game.rebirth["earned"] = 10 * Data.RBP_SCALE
	_check(game.path_cost("u_casino") <= 10 * Data.RBP_SCALE and game.buy_node("hand_g") and game.buy_node("u_casino") and game.casino_open(), "the Sol Casino node opens it (%d RBP from the centre)" % (9 * Data.RBP_SCALE))
	_check(not game.tables_open(), "roulette and blackjack need High tables too")
	game.grant_node("u_tables")
	_check(game.tables_open(), "High tables opens them")
	game.cash = 5.0e5
	var cs_nw: float = game.net_worth()
	_check(game.buy_chips(2.0e5) and absf(game.chips() - 2.0e5) < 0.01 and absf(game.net_worth() - cs_nw) < 1.0, "chips count in net worth")
	var cs_max: float = game.casino_max_bet()
	_check(not game.casino_stake(cs_max * 1.5), "a bet over your chips is refused")
	_check(game.casino_stake(cs_max), "a bet of all your chips is taken")
	var cs_after: float = game.chips()
	game.load_game()
	_check(absf(game.chips() - cs_after) < 0.01, "a bet is saved at once (closing the app can't undo it)")
	var cs_paid: float = game.casino_pay(game.casino_max_win() * 10.0)
	_check(absf(cs_paid - game.casino_max_win()) < 0.01, "one payout is capped at %s" % game.money_short(game.casino_max_win()))
	# The limit cuts only the winnings: the stake always comes back on top.
	var wl_cap: float = game.casino_max_win()
	var wl_bet: float = wl_cap * 5.0
	_check(absf(game.casino_pay(wl_bet, false, wl_bet) - wl_bet) < 0.01 and not game.casino_capped, "win limit: a tie on a huge bet gives the whole bet back")
	_check(absf(game.casino_pay(wl_bet * 2.0, false, wl_bet) - wl_bet - wl_cap) < 0.01 and game.casino_capped, "win limit: a huge win pays the bet and the limit on top")
	_check(absf(game.casino_pay(wl_bet * 0.5, false, wl_bet) - wl_bet * 0.5) < 0.01 and not game.casino_capped, "win limit: part of a bet back is never cut")
	_check(absf(game.casino_net(wl_bet * 2.0, wl_bet) - game.casino_pay(wl_bet * 2.0, true, wl_bet)) < 0.01, "win limit: the label says what is paid")
	# Casino stats per game: rounds, bet, won, rounds that paid, best win;
	# a blackjack double is part of the same hand.
	game.casino_game = "blackjack"
	var cg_n: float = float(game.casino_game_stats("blackjack").get("rounds", 0.0))
	game.casino_stake(100.0, 1.0, false)
	game.casino_stake(100.0, 2.0, false, true)
	game.casino_pay(400.0, false)
	game.casino_pay(10.0, false)
	var cg: Dictionary = game.casino_game_stats("blackjack")
	_check(float(cg["rounds"]) == cg_n + 1.0 and float(cg["bet"]) >= 200.0 and float(cg["wins"]) >= 1.0 and float(cg["best"]) >= 400.0, "casino stats: a hand with a double is one round, its wins and best are kept (%s)" % str(cg))
	game.casino_game = ""
	# The per-game stats and the day-by-day result survive a reload (the save
	# check once took "cg" out of counters on every load), and today's bar is
	# what was really bet and paid.
	var cd_today: Array = game.casino_days(14)[-1]
	_check(game.casino_days(14).size() == 14 and float(cd_today[1]) >= 300.0 and float(cd_today[2]) >= 410.0, "casino stats: today's bet and won are kept day by day (%s)" % str(cd_today))
	game.save_game()
	game.load_game()
	var cg2: Dictionary = game.casino_game_stats("blackjack")
	var cd2: Array = game.casino_days(14)[-1]
	_check(float(cg2.get("rounds", 0.0)) == float(cg["rounds"]) and absf(float(cd2[2]) - float(cd_today[2])) < 0.01, "casino stats: per game and per day survive a reload (%s)" % str(cg2))
	var old46 = JSON.parse_string(JSON.stringify(game.to_dict()))
	old46["version"] = 46
	(old46["counters"] as Dictionary).erase("cas_day")
	var mig46: Dictionary = game._migrate(old46)
	_check(typeof(mig46["counters"].get("cas_day")) == TYPE_ARRAY and (mig46["counters"]["cas_day"] as Array).is_empty() and mig46["counters"].has("casino_bet"), "v46 save: the day-by-day result starts empty, the totals stay")
	# Jackpot: a shared pot in hours of income, won by a rare seeded roll.
	game.income_per_hour = 1.0e9   # a grown empire, so the pot is above its floor
	game.casino["chips"] = 1.0e12
	var jm: float = game.casino_ref_bet()
	var jp_seed: float = game.jackpot_seed()
	game.casino.erase("pot_h")   # an old save has no pot
	_check(absf(game.jackpot_hours() - Data.JP_SEED_H) < 0.001 and absf(jp_seed - game._jackpot_money(Data.JP_SEED_H)) < 0.01, "an old save shows the seed pot (%d h of income)" % int(Data.JP_SEED_H))
	var jp0: float = game.jackpot_hours()
	game.casino_stake(jm)
	_check(absf(game.jackpot_hours() - (jp0 + Data.CASINO_MAX_BET_H * Data.JP_SHARE)) < 0.0001, "every bet adds its share to the pot (%.3f h to %.3f h)" % [jp0, game.jackpot_hours()])
	var jp_win_small: float = game.jackpot_win_for(jm * 0.5)
	_check(absf(jp_win_small - game.jackpot_pot() * 0.5) < 0.01, "half the max bet wins half the pot")
	_check(absf(game.casino_pay(1000.0) - 1000.0 * (1.0 - Data.JP_TRIM)) < 0.01 and absf(game.casino_net(1000.0) - 1000.0 * (1.0 - Data.JP_TRIM)) < 0.01, "a win in a jackpot game pays what its label says, less the jackpot cut")
	var jpc_bj: float = game.chips()
	game.casino_stake(jm, 1.0, false)
	_check(absf(game.casino_pay(1000.0, false) - 1000.0) < 0.01 and absf(game.chips() - (jpc_bj - jm + 1000.0)) < 0.01, "blackjack and video poker stay outside: full pay, no cut")
	_check(absf(game.jackpot_pot() - maxf(Data.CASINO_MIN_WIN_CAP, game.base_income() * game.jackpot_hours())) < 0.01, "the pot is kept in hours of income, so it keeps pace with the empire")
	# Measured return: the expected jackpot share of every bet over a long run
	# of max bets (pot growing, hits emptying it), added to a game's own return.
	var jp_keep_pot: float = game.jackpot_hours()
	game.casino["pot_h"] = Data.JP_SEED_H
	var jp_ev := 0.0
	var jp_staked := 0.0
	var jp_ev_short := 0.0
	var jp_h_sum := 0.0
	for jb in 24000:
		jp_ev += Data.JP_CHANCE * game.jackpot_win_for(jm)
		jp_h_sum += game.jackpot_hours()
		jp_staked += jm
		game._jackpot_bet(jm)
		if jb == 2319:
			jp_ev_short = jp_ev / jp_staked
	game.casino["jp_due"] = 0.0
	var jp_ev_long: float = jp_ev / jp_staked
	for jbase in [0.955, 0.967, 0.983, 0.99]:
		var r_short: float = jbase * (1.0 - Data.JP_TRIM) + jp_ev_short
		var r_long: float = jbase * (1.0 - Data.JP_TRIM) + jp_ev_long
		print("  jackpot: a %.1f%% game returns %.2f%% (2,320 bets) to %.2f%% (24,000 bets)" % [jbase * 100.0, r_short * 100.0, r_long * 100.0])
		_check(absf(r_short - jbase) < 0.006 and r_long < jbase + 0.012 and r_long < 1.0, "jackpot: a %.1f%% game stays about the same (%.2f%% to %.2f%%)" % [jbase * 100.0, r_short * 100.0, r_long * 100.0])
	print("  jackpot: average pot %.1f h of income over 24,000 max bets" % (jp_h_sum / 24000.0))
	# High roller never makes a bet worse (r8: it halved the jackpot's share).
	var hr_keep: float = game.rb("casino")
	var hr_cap := 0.0
	var refs := []
	var ret := [[], []]
	for hr in 2:
		game._rb_cache["casino"] = float(hr)
		refs.append(game.casino_ref_bet())
		if hr == 0:
			hr_cap = game.casino_max_win()
		else:
			_check(absf(game.casino_max_win() - hr_cap * 2.0) < 0.01 and absf(float(refs[1]) - float(refs[0]) * 2.0) < 0.01, "High roller still doubles the win limit and the chip sizes")
		for k in [0.25, 0.5, 1.0, 2.0]:
			game.casino["pot_h"] = Data.JP_SEED_H
			var b: float = float(refs[0]) * k
			var ev := 0.0
			for jb in 4000:
				ev += Data.JP_CHANCE * game.jackpot_win_for(b)
				game._jackpot_bet(b)
			ret[hr].append(ev / (b * 4000.0) * 100.0)
	game._rb_cache["casino"] = hr_keep
	game.casino["jp_due"] = 0.0
	for i in 4:
		_check(float(ret[1][i]) >= float(ret[0][i]) - 0.4 and float(ret[0][i]) > 1.0, "jackpot: x%s of a full bet gets back %.2f%% without High roller, %.2f%% with it" % [[0.25, 0.5, 1.0, 2.0][i], ret[0][i], ret[1][i]])
	# A new empire (income below the bet floor) can't pump the pot with
	# small bets and keep it for later.
	var jp_inc_keep: float = game.income_per_hour
	game.income_per_hour = 0.0
	game.casino["pot_h"] = Data.JP_SEED_H
	for jb in 20:
		game._jackpot_bet(game.casino_ref_bet())
	game.casino["jp_due"] = 0.0
	_check(game.jackpot_hours() < Data.JP_SEED_H + 0.02, "20 floor bets on a new empire barely move the pot (%.3f h)" % game.jackpot_hours())
	game.income_per_hour = jp_inc_keep
	game.casino["pot_h"] = 40.0
	game.save_game()
	game.load_game()
	game.income_per_hour = jp_inc_keep
	_check(absf(game.jackpot_hours() - 40.0) < 0.0001, "the pot survives save and load")
	game.casino["pot_h"] = jp_keep_pot
	game.casino["pot_h"] = Data.JP_CAP_H * 50.0
	_check(absf(game.jackpot_pot() - game.jackpot_cap()) < 0.01, "the pot never shows more than %d h of income" % int(Data.JP_CAP_H))
	game.casino["pot_h"] = Data.JP_CAP_H * 0.9
	game.jp_force = 1
	var jpc0: float = game.chips()
	var jp_full: float = game.jackpot_win_for(jm)
	game.casino_stake(jm)
	_check(game.jackpot_pending() > game.casino_max_win() and absf(game.jackpot_pending() / jp_full - 1.0) < 0.001, "a jackpot may pay past the normal win cap (%s)" % game.money_short(game.jackpot_pending()))
	_check(absf(game.jackpot_hours() - Data.JP_SEED_H) < 0.001, "a max-bet jackpot empties the pot back to the seed")
	game.save_game()
	game.load_game()
	_check(game.jackpot_pending() > 0.0, "a won jackpot survives closing the app before it shows")
	var jp_paid: float = game.settle_jackpot()
	_check(jp_paid > 0.0 and absf(game.chips() - (jpc0 - jm + jp_paid)) < 1.0 and game.jackpot_pending() == 0.0, "the jackpot is paid into chips once")
	_check(game.settle_jackpot() == 0.0, "it can't be paid twice")
	game.jp_force = 1
	game.casino_stake(jm, 1.0, false)
	_check(game.jackpot_pending() == 0.0 and game.jp_force == 1, "a blackjack or video poker bet never rolls the jackpot")
	game.jp_force = 0
	_check(game._jackpot_roll(777) == game._jackpot_roll(777), "the same bet always rolls the same (no re-rolls by reloading)")
	var hits := 0
	for jn in 200000:
		if game._jackpot_roll(1000000 + jn):
			hits += 1
	var jp_want := 200000.0 * Data.JP_CHANCE
	_check(hits > jp_want * 0.25 and hits < jp_want * 2.4, "about 1 in %d bets wins (%d in 200,000)" % [int(1.0 / Data.JP_CHANCE), hits])
	_check(float(game.records()[6][1]) >= jp_paid - 0.01, "Records keep the biggest jackpot")
	game.cash = 2.0e10
	game.do_rebirth()
	_check(game.casino_open() and game.chips() == 0.0, "rebirth keeps the casino open (tree) and clears the chips")
	_check(absf(game.jackpot_hours() - Data.JP_SEED_H) < 0.0001, "rebirth puts the pot back to the seed")
	var cs_old: Dictionary = game.to_dict()
	cs_old["version"] = 13
	cs_old.erase("casino")
	var cs_mig: Dictionary = game._migrate(cs_old)
	_check(cs_mig.has("casino") and not bool(cs_mig["casino"]["open"]), "v13 saves load with the casino locked")
	_new_game(game, true)
	# Back up, gamble, restore if down: refused even a minute later.
	_new_game(game, true)
	game.grant_node("u_casino")
	game.cash = 1.0e6
	game.buy_chips(1000.0)
	game.restore_guard = true
	game.save_game()
	var gb_code: String = game.backup_code()
	game.casino_stake(game.casino_max_bet())
	_check(not game.restore_code(gb_code) and game.restore_error != "", "a backup can't undo a casino bet, even moments later")
	game._guard.erase(str(int(game.started_at)) + "!")
	game._guard.erase(str(int(game.started_at)))
	game.restore_guard = false
	_new_game(game, true)
	# Tree unlock content: locked until its node, never part of completion %.
	_new_game(game, true)
	game.cash = 1.0e15
	_check(not game.open_business("fusion", "Test Fusion"), "Frontier companies stay locked without the node")
	_check(not game.buy_property(Data.PROPERTIES.size()), "island estates stay locked without the node")
	_check(not game.buy_item("relics", 0), "relics stay locked without the node")
	var uc_before: float = game.completion()
	var uc_ach: int = game.achievements().size()
	game.grant_node("u_frontier")
	game.grant_node("u_isles")
	game.grant_node("u_relics")
	_check(game.open_business("fusion", "Test Fusion") and game.businesses().size() == Data.BUSINESSES.size() + 2, "the Frontier node opens two new companies")
	_check(game.buy_property(Data.PROPERTIES.size() + 2) and game.property_count() == Data.PROPERTIES.size() + 3, "the Island estates node opens three properties")
	_check(game.buy_item("relics", 0) and game.collections().size() == Data.COLLECTIONS.size() + 1, "the Relic hunters node opens a collection")
	_check(absf(game.completion() - uc_before) < 0.0001 and game.achievements().size() == uc_ach, "unlock content changes neither completion % nor the achievements")
	game.save_game()
	game.load_game()
	_check(game.prop_owned(Data.PROPERTIES.size() + 2) and game.owns("fusion") and game.item_owned("relics", 0), "unlock content survives save and load")
	game.recalc()
	_check(game.prop_rent(Data.PROPERTIES.size() + 2) > 0.0 and game.biz_income("fusion") > 0.0, "and earns")
	_new_game(game, true)
	# Dividends: a set rate per company, paid once an hour on the hour.
	_new_game(game, true)
	game.cash = 1.0e6
	game.sim_time = 1.7e9 + 600.0   # 10 minutes past an hour
	game.div_hour = -1
	game.buy_asset("share", "NRV", 5.0e5)
	game.advance(1.0)
	# Above its base price, so the rate is on the base (in a dip it is on the
	# lower live price, so a random start below base made this check flaky).
	game.prices["NRV"] = float(game._stock("NRV")[2]) * 1.5
	var dv_rate: float = game.dividend_rate("NRV")
	game.prices["NRV"] = game.price("NRV") * 3.0
	_check(absf(game.dividend_rate("NRV") - dv_rate) < 1e-9 and dv_rate > 0.0, "a share's dividend is a set rate (doesn't move with the price)")
	_check(game.dividend_rate("NRV") != game.dividend_rate("QSF"), "rates differ by company")
	var dv_cash: float = game.cash
	game.sim_time += 1500.0
	game.advance(1500.0, false)
	_check(absf(game.cash - dv_cash) < 0.001, "nothing paid before the hour")
	game.sim_time += 1500.0
	game.advance(1.0, false)
	var dv_paid: float = game.cash - dv_cash
	_check(absf(dv_paid - game.dividends_per_hour()) < 0.01 * maxf(1.0, dv_paid), "one hour's dividend paid on the hour (%s)" % game.money_short(dv_paid))
	dv_cash = game.cash
	game.sim_time += 30.0 * 3600.0
	game.apply_offline(30.0 * 3600.0)
	var dv_div: float = float(game.counters.get("dividends_earned", 0.0))
	_check(dv_div <= dv_paid * (1.0 + ceil(game.offline_cap_h())) * 1.01, "time away pays at most the away cap in hours")
	game.sim_time = -1.0
	_new_game(game, true)
	# Auto clicker: bought in levels, taps while you play, pauses when idle.
	_new_game(game, true)
	game.cash = 1.0e5
	_check(game.auto_tick(10.0) == 0, "no auto clicker, no auto taps")
	_check(game.buy_auto() and game.auto_level == 1 and absf(game.cash - (1.0e5 - float(Data.AUTO_LEVELS[0][0]))) < 0.01, "auto clicker level 1 costs %s" % game.money_short(Data.AUTO_LEVELS[0][0]))
	game.tap()
	var ac_cash: float = game.cash
	var ac_n := 0
	for k in 10:
		ac_n += game.auto_tick(1.0)
	var ac_tv: float = game.tap_value() * Data.AUTO_TAP_SHARE
	_check(ac_n == int(float(Data.AUTO_LEVELS[0][1]) * 10.0) and absf(game.cash - ac_cash - ac_tv * float(ac_n)) < 0.01, "level 1 taps %s a second while you play (%d taps in 10 s, paid %s each)" % [str(Data.AUTO_LEVELS[0][1]), ac_n, game.money_short(ac_tv)])
	# Every level taps as fast as its Data row says (Earn shows Game.auto_rate()).
	var ac_ok := true
	game.cash = 1.0e13
	while game.auto_cost() > 0.0:
		game.buy_auto()
		game.tap()
		game._auto_acc = 0.0
		var nn := 0
		for k in 10:
			nn += game.auto_tick(1.0)
		ac_ok = ac_ok and nn == int(round(game.auto_rate() * 10.0)) and is_equal_approx(game.auto_rate(), float(Data.AUTO_LEVELS[game.auto_level - 1][1]))
	_check(ac_ok and game.auto_level == Data.AUTO_LEVELS.size(), "every auto clicker level taps as fast as shown (%d levels, top %s a second)" % [game.auto_level, str(game.auto_rate())])
	# a1 M7: the auto clicker has its own heat (AUTO_HEAT a tap, cooling
	# AUTO_COOL a second). Past AUTO_HEAT_MAX it slows to AUTO_TIRED_RATE taps
	# a second at full pay. Your own taps never tire (owner 1.11.x).
	game.tap()
	game._auto_heat = 0.0
	game._auto_heat_at = game.now()
	game._auto_acc = 0.0
	var tc: float = game.cash
	var tn: int = game.auto_tick(1.0)
	var full_one: float = game.tap_value() * Data.AUTO_TAP_SHARE
	_check(tn == int(game.auto_rate()) and absf(game.cash - tc - full_one * float(tn)) < 0.01, "a1 M7: a fresh auto clicker taps at its full rate (%d taps at full pay)" % tn)
	_check(absf(game._auto_heat - Data.AUTO_HEAT * float(tn)) < 0.05 and not game.counters.has("tap_heat"), "each auto tap adds %s to its own heat, and taps keep no heat (%d taps, heat %.2f)" % [str(Data.AUTO_HEAT), tn, game._auto_heat])
	game._auto_heat = Data.AUTO_HEAT_MAX + 50.0
	game._auto_heat_at = game.now()
	game._auto_acc = 0.0
	tc = game.cash
	var tired_n := 0
	for k in 10:
		tired_n += game.auto_tick(1.0)
	_check(game.auto_rate() > Data.AUTO_TIRED_RATE and tired_n == int(Data.AUTO_TIRED_RATE * 10.0) and absf(game.cash - tc - full_one * float(tired_n)) < 0.01 * float(tired_n), "a1 M7: a tired auto clicker slows to %s taps a second at full pay (%d in 10 s)" % [str(Data.AUTO_TIRED_RATE), tired_n])
	# A higher level never pays less than a lower one, however long you play.
	var lv_paid: Array = []
	var lv_keep: int = game.auto_level
	for lv in [3, 4, 5, 6]:
		game.auto_level = lv
		game._auto_heat = 0.0
		game._auto_heat_at = game.now()
		game._auto_acc = 0.0
		var lc: float = game.cash
		for k in 3600:
			game.last_tap_at = game.now()
			game.note_input()
			game.auto_tick(1.0)
		lv_paid.append(game.cash - lc)
	game.auto_level = lv_keep
	var lv_ok := true
	for k in range(1, lv_paid.size()):
		lv_ok = lv_ok and float(lv_paid[k]) >= float(lv_paid[k - 1]) * 0.999   # all tired by then: the same 2 a second
	_check(lv_ok and float(lv_paid[1]) > float(lv_paid[0]), "a1 M7: an hour of play never pays less at a higher level (%s)" % str(lv_paid))
	# The robot calls the same code on the sim clock: the same taps, the same pay.
	var st_save: float = game.sim_time
	game._auto_heat = 0.0
	game._auto_heat_at = game.now()
	game._auto_acc = 0.0
	game.last_tap_at = game.now()
	tc = game.cash
	var rn: int = game.auto_tick(1.0)
	var real_paid: float = game.cash - tc
	game.sim_time = 1.7e9
	game.last_tap_at = game.now()
	game.note_input()   # with --desktop: here, on the sim clock (does nothing on a phone)
	game._auto_heat = 0.0
	game._auto_heat_at = game.now()
	game._auto_acc = 0.0
	tc = game.cash
	var sn: int = game.auto_tick(1.0)
	var sim_paid: float = game.cash - tc
	game.sim_time = st_save
	_check(sn > 0 and sn == rn and absf(sim_paid - real_paid) < 0.01, "the robot's auto taps pay what the game pays (%d, %d)" % [sn, rn])
	# a1 H2: the heat is saved (counters), cooled by the clock, never by a clock set back.
	game.counters["auto_heat"] = 900.0
	game.counters["auto_heat_at"] = game.now() - 100.0
	_check(absf(game._saved_heat("auto_heat", Data.AUTO_COOL) - (900.0 - 100.0 * Data.AUTO_COOL)) < 1.0, "a1 H2: saved heat cools by the clock since")
	game.counters["auto_heat_at"] = game.now() + 5000.0
	_check(absf(game._saved_heat("auto_heat", Data.AUTO_COOL) - 900.0) < 0.01, "a1 H2: a clock set back cools nothing")
	game.last_tap_at = game.now()
	game.last_tap_at = game.now() - Data.AUTO_IDLE_S - 1.0
	_check(game.auto_tick(5.0) == 0, "it pauses after 2 minutes without a touch")
	var ac_old: Dictionary = game.to_dict()
	ac_old["version"] = 15
	ac_old.erase("auto_level")
	_check(int(game._migrate(ac_old).get("auto_level", -1)) == 0, "v15 saves load with no auto clicker")
	_new_game(game, true)
	# Selling a company pays half its value; a manager can be switched off.
	_new_game(game, true)
	game.cash = 1.0e7
	game.open_business("shop", "Sell Test")
	game.biz["shop"]["units"] = game.capacity("shop")
	game.cash = 1.0e7
	game.hire_manager("shop")
	game.recalc()
	var mg_on: float = game.biz_income("shop")
	game.set_manager_on("shop", false)
	_check(not game.manager_on("shop") and game.biz_income("shop") > mg_on, "a switched-off manager takes no cut")
	game.advance(1.0)
	_check(not game.expanding("shop"), "and doesn't expand")
	var sl_cash: float = game.cash
	var sl_price: float = game.sell_price("shop")
	var sl_got: float = game.sell_business("shop")
	_check(absf(sl_got - game.biz_value("shop") * 0.5) < 0.01 or (absf(sl_got - sl_price) < 0.01 and not game.owns("shop") and absf(game.cash - sl_cash - sl_got) < 0.01), "selling pays half the company's value and removes it")
	# No tired taps (owner 1.11.x: "just remove it"): fast tapping pays in
	# full with the combo and every boost, however long it goes on. 12 taps a
	# second: the game pays TAP_CAP_S (7) of them, silently, each in full.
	_new_game(game, true)
	game.cash = 0.0
	game.boost_until = game.now() + 30.0
	game._tap_rng.seed = 1
	var nt_cap0: bool = game.tap_cap
	game.tap_cap = true   # tests tap in bulk; the cap is on in play
	game._tap_tokens = Data.TAP_CAP_S
	game._tap_ms = Time.get_ticks_msec()
	var nt_paid := 0
	var nt_ok := true
	for k in 12:
		var nt_v: float = game.tap(game.combo_mult(Data.COMBO_FULL))
		if nt_v > 0.0:
			nt_paid += 1
			var nt_want: float = game.tap_value() * game.tap_boost_x(Data.COMBO_MAX_MULT) * (game.crit_mult() if game.last_tap_crit else 1.0)
			nt_ok = nt_ok and absf(nt_v - nt_want) <= nt_want * 1e-9
	_check(nt_ok and nt_paid >= 7 and nt_paid <= 8, "12 taps in a second: %d paid, each in full with the combo and boost (the rest pay nothing, no message)" % nt_paid)
	# An hour of 12 taps a second (43,200 taps, counted as the cap allows):
	# the last tap pays what the first did, so nothing ever tires.
	game.tap_cap = false   # counted as the cap allows: 12 a second over an hour
	var nt_first := 0.0
	var nt_last := 0.0
	var nt_min := INF
	for k in 12 * 3600:
		var v12: float = game.tap(game.combo_mult(Data.COMBO_FULL))
		var base12: float = v12 / (game.crit_mult() if game.last_tap_crit else 1.0)
		if k == 0:
			nt_first = base12
		nt_last = base12
		nt_min = minf(nt_min, base12)
	game.tap_cap = nt_cap0
	_check(nt_first > 0.0 and absf(nt_last - nt_first) <= nt_first * 0.05 and nt_min >= nt_first * 0.95 and not game.counters.has("tap_heat"), "no tired penalty: after an hour at 12 taps a second a tap still pays in full (%s vs %s)" % [game.money(nt_last), game.money(nt_first)])
	game.boost_until = 0.0
	# v51: an old save's thumb heat is dropped on load, and the save still loads.
	var v51 := {"version": 50, "counters": {"tap_heat": 5000.0, "tap_heat_at": 1.7e9, "taps": 9}}
	game._migrate(v51)
	_check(int(v51["version"]) == game.SAVE_VERSION and not (v51["counters"] as Dictionary).has("tap_heat") and not (v51["counters"] as Dictionary).has("tap_heat_at") and int(v51["counters"]["taps"]) == 9, "v51: tired taps' saved heat is dropped, other counters kept")
	# Robot parity (1.3 lesson): a tap the pacing robot makes (sim clock on)
	# pays exactly what the same tap pays in play, boosted or not.
	for boosted in [false, true]:
		game._tap_tokens = 7.0
		game.sim_time = -1.0
		game.boost_until = game.now() + 30.0 if boosted else 0.0
		game._tap_rng.seed = 7
		var tp_real: float = game.tap(1.5)
		game.sim_time = Time.get_unix_time_from_system()
		game.boost_until = game.sim_time + 30.0 if boosted else 0.0
		game._tap_rng.seed = 7
		var tp_sim: float = game.tap(1.5)
		_check(absf(tp_real - tp_sim) <= tp_real * 1e-9, "robot tap pays what a real tap pays (boost %s: %.4f vs %.4f)" % [str(boosted), tp_sim, tp_real])
	game.sim_time = -1.0
	game.boost_until = 0.0
	_new_game(game, true)
	# Bank: savings earn capped interest; a loan is repaid in set payments and
	# can push cash into the minus.
	_new_game(game, true)
	game.sim_time = 1.7e9
	game.cash = 1.0e5
	_check(game.deposit(4.0e4) and absf(game.savings() - 4.0e4) < 0.01 and absf(game.cash - 6.0e4) < 0.01, "deposit moves cash into savings")
	var bk_nw: float = game.net_worth()
	game._bank_tick(3600.0)
	var bk_int: float = game.savings() - 4.0e4
	_check(bk_int > 0.0 and bk_int <= maxf(game.base_income(), Data.BANK_CAP_FLOOR) * Data.BANK_CAP + 0.01, "an hour of interest, capped (%s)" % game.money_short(bk_int))
	_check(game.withdraw(1.0e9) and game.savings() < 0.01, "withdraw takes it all back")
	game.cash = 0.0
	var bk_lim: float = game.loan_limit()
	_check(not game.take_loan(bk_lim * 2.0), "can't borrow over the limit")
	var bk_q: Dictionary = game.loan_quote(4000.0)   # R2: quoted before the loan, which makes the next one dearer
	_check(game.take_loan(4000.0) and absf(game.cash - 4000.0) < 0.01 and not game.take_loan(100.0), "a £4K loan, one at a time")
	_check(String(Light.worth_line()[0]) == "Net worth" and absf(float(Light.worth_line()[1]) - game.net_worth()) < 0.01 or game.net_worth() < 0.0, "worth line: net worth as it is")
	var wl_cash: float = game.cash
	game.cash = -1.0e6   # (as if spent on companies worth less than was paid)
	_check(game.net_worth() < 0.0 and String(Light.worth_line()[0]) == "Loan left" and absf(float(Light.worth_line()[1]) - game.loan_owed()) < 0.01, "worth line: a loan bigger than your worth shows what is left of it")
	game.cash = wl_cash
	var bk_tot: float = float(bk_q["total"])
	var bk_pay: float = float(bk_q["payment"])
	var bk_n: int = int(bk_q["count"])
	_check(absf(bk_tot - 4000.0 * 1.2) < 0.01 and absf(game.loan_left_total() - bk_tot) < 0.01 and absf(game.loan_owed() - 4000.0 * (1.0 + Data.LOAN_MIN_FEE)) < 0.01 and game.net_worth() < game.cash + game.savings() + 0.01 - 4000.0 * Data.LOAN_MIN_FEE + 1.0, "owing counts against net worth (the 2-day term held to the end is the old 20%)")
	_check(bk_tot > 4000.0, "repaying always costs more than borrowing gives")
	game.cash = 0.0
	game.sim_time += Data.LOAN_EVERY_H * 3600.0 + 1.0
	game._bank_tick(0.0)
	_check(absf(game.cash + bk_pay) < 0.01 and int(game.loan()["left"]) == bk_n - 1, "a payment falls due and puts cash in the minus (the first payment as quoted)")
	_check(not game.buy_chips(1.0) and not game.deposit(1.0), "in the minus, nothing can be bought")
	game.sim_time += Data.LOAN_EVERY_H * 3600.0 * float(bk_n - 1) + 1.0
	game._bank_tick(0.0)
	_check(game.loan().is_empty() and absf(game.cash + bk_tot) < 0.01, "all payments taken, loan done: the quoted total is what was paid")
	_loan_terms_check(game)
	_loan_advice_check(game)
	_number_safety(game)
	var bk_old: Dictionary = game.to_dict()
	bk_old["version"] = 16
	bk_old.erase("bank")
	_check(game._migrate(bk_old).has("bank"), "v16 saves load with an empty bank")
	# 1.2 season bar: points from goals, suns and the day's first tap; milestones
	# land in the claim list with the amount fixed; it resets each week.
	_new_game(game, true)
	game.sim_time = 1.9e9
	game.recalc()
	game.income_per_hour = 1000.0
	game.season_add(25.0)
	_check(game.season_pts() == 25.0 and game.unclaimed("season") == 0, "season: 25 points, no milestone yet")
	game.season_add(10.0)
	var sm: Array = game.season_milestones()
	_check(sm[0]["reached"] and not sm[0]["claimed"] and game.unclaimed("season") == 1, "season: 30 points reaches the first milestone")
	var fixed: float = float(sm[0]["amount"])
	game.income_per_hour = 1.0e9
	_check(is_equal_approx(float(game.season_milestones()[0]["amount"]), fixed), "season: a reached prize is fixed (waiting can't pay more)")
	game.season_add(40.0)
	game.rush_until = 0.0
	game.claim_all("season")
	_check(game.rush_active() and game.unclaimed("season") == 0 and game.season_milestones()[1]["claimed"], "season: claiming the Rush milestone starts Rush")
	game.rush_until = 0.0
	game.season_add(500.0)
	game.season_add(500.0)
	_check(game.unclaimed("season") == 3, "season: each milestone pays once")
	var sd: Dictionary = game.to_dict()
	game.sim_time += 8.0 * 86400.0
	_check(game.season_pts() == 0.0 and game.season_milestones()[0]["reached"] == false, "season: a new week starts an empty bar")
	game.sim_time -= 8.0 * 86400.0
	_check(game.season_week_left_s() > 0.0 and game.season_week_left_s() <= 7.0 * 86400.0, "season: time left this week")
	var s18: Dictionary = sd.duplicate(true)
	s18["version"] = 18
	s18.erase("season")
	_check(game._migrate(s18).has("season"), "v18 saves load with an empty season bar")
	var td0 := int(game.counters.get("tap_day", -1))
	var sp0: float = game.season_pts()
	game.tap()
	game.tap()
	_check(game.season_pts() <= sp0 + 5.0 and int(game.counters.get("tap_day", -1)) != td0 or game.season_pts() == sp0, "season: the day's first tap adds 5 once, more taps add nothing")
	game.sim_time = -1.0
	_new_game(game, true)
	# 1.2 company upgrade paths: five named steps, +25% each, gated by stage,
	# priced no faster than a unit's payback, counted in what you've invested.
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Up Test")
	_check(game.biz_up_level("shop") == 0 and not bool(game.biz_up_next("shop")["ready"]), "upgrade path: step 1 waits for stage 2")
	game.biz["shop"]["stage"] = 2
	game.biz["shop"]["units"] = 10
	game.recalc()
	var bu: Dictionary = game.biz_up_next("shop")
	var up_inc0: float = game.biz_income("shop")
	var up_inv0: float = float(game.biz["shop"]["invested"])
	_check(String(bu["name"]) != "" and float(bu["cost"]) / float(bu["gain_now"]) >= Data.BIZ_UP_MIN_H - 0.01, "upgrade path: a step pays back no faster than the minimum hours")
	_check(is_equal_approx(game.biz_income_after_up("shop"), up_inc0 * (1.0 + Data.BIZ_UP_STEP)), "upgrade path: before and after income")
	game.cash = 1.0e12
	_check(game.buy_biz_up("shop") and game.biz_up_level("shop") == 1 and is_equal_approx(game.biz_income("shop"), up_inc0 * (1.0 + Data.BIZ_UP_STEP)), "upgrade path: buying step 1 lifts income by one step")
	_check(float(game.biz["shop"]["invested"]) > up_inv0, "upgrade path: the spend counts as invested")
	_check(not game.buy_biz_up("shop"), "upgrade path: step 2 needs stage 4")
	game.biz["shop"]["stage"] = 10
	for k in 6:
		game.buy_biz_up("shop")
	_check(game.biz_up_level("shop") == 5 and game.biz_up_next("shop").is_empty(), "upgrade path: five steps, then done")
	game.biz["shop"].erase("ups")
	_check(game.biz_up_level("shop") == 0, "upgrade path: old saves (no steps saved) start at 0")
	_new_game(game, true)
	# 1.2 fixed-term savings: capped, fixed rate, pays into the claim list when
	# it ends; breaking early returns principal minus 5%; never beats a loan.
	_new_game(game, true)
	game.sim_time = 1.9e9
	game.cash = 1.0e9
	game.recalc()
	var cap: float = game.term_cap()
	_check(not game.open_term(5, 1000.0), "terms: only the offered lengths")
	_check(game.open_term(7, cap * 10.0) and is_equal_approx(game.terms_total(), cap) and game.term_cap_left() < 1.0, "terms: locking is capped")
	var nw_t: float = game.net_worth()
	_check(absf(nw_t - (game.cash + cap)) < 1.0 or nw_t > game.cash, "terms: locked cash still counts in net worth")
	game.sim_time += 3.0 * 86400.0
	game._bank_tick(0.0)
	_check(game.terms().size() == 1 and float(game.terms()[0]["progress"]) > 0.4, "terms: halfway through")
	game.sim_time -= 5.0 * 86400.0
	game._bank_tick(0.0)
	_check(game.terms().size() == 1 and game.unclaimed("term") == 0, "terms: a clock set back never pays early")
	game.sim_time += 9.0 * 86400.0
	game._bank_tick(0.0)
	_check(game.terms().is_empty() and game.unclaimed("term") == 1, "terms: an ended term waits in the claim list")
	var c_t: float = game.cash
	var paid_t: float = game.claim_all("term")
	var t7: float = 1.0 + float(Data.TERMS[2][1])
	_check(int(Data.TERMS[2][0]) == 7 and is_equal_approx(paid_t, cap * t7) and is_equal_approx(game.cash, c_t + cap * t7), "terms: 7 days pays its rate")
	game.open_term(1, 1000.0)
	game.restore_guard = false
	var code_t: String = game.backup_code()
	_check(game.restore_code(code_t) and game.terms().size() == 1 and is_equal_approx(float(game.terms()[0]["amount"]), 1000.0), "terms: a backup restore keeps an open term as it was")
	var c_b: float = game.cash
	_check(is_equal_approx(game.break_term(0), 950.0) and is_equal_approx(game.cash, c_b + 950.0) and game.terms().is_empty(), "terms: breaking early returns 95%, no interest")
	var one_day: float = 0.0
	for tr in game.term_rates():
		if int(tr["days"]) == 1:
			one_day = float(tr["rate"])
	_check(one_day / 24.0 > Data.div_yield_day(1.0) / 24.0 * 3.0, "terms: a day's lock beats the best dividend over the same day")
	game.take_loan(game.loan_limit())
	_check(not game.open_term(1, 1000.0), "terms: no lock while a loan runs (borrowing to lock can't pay)")
	game.repay_loan()
	var t17: Dictionary = game.to_dict()
	t17["bank"] = {"saved": 0.0, "loan": {}}
	_check(game._migrate(t17).has("bank"), "saves without terms still load")
	game.sim_time = -1.0
	_new_game(game, true)
	# 1.2 days played, rank title, showcase and medals.
	_new_game(game, true)
	game.sim_time = 1.9e9
	game.streak_day = -1
	for dpi in 7:
		game._check_streak()
		game.sim_time += 86400.0
	_check(game.days_played() == 7 and not game.reward_for("days:7").is_empty() and game.next_days_milestone() == 14, "days played: 7 days pays the first milestone")
	game.sim_time -= 3.0 * 86400.0
	game._check_streak()
	_check(game.days_played() == 7, "days played: a clock set back adds nothing")
	var keepd: float = float(game.counters["days_played"])
	game.cash = 2.0e10
	game.do_rebirth()
	_check(float(game.counters.get("days_played", 0.0)) == keepd, "days played survives a rebirth")
	game.sim_time = -1.0
	var rk: Dictionary = game.rank_title(5.0e6)
	_check(String(rk["title"]) == "Local name" and String(rk["next_title"]) == "Town grandee" and float(rk["progress"]) > 0.0 and float(rk["progress"]) < 1.0, "rank title and progress to the next")
	_check(String(game.rank_title(1.0e30)["next_title"]) == "", "the top rank has no next")
	game.items["watches:0"] = true
	game.items["watches:1"] = true
	game.set_showcase(["watches:0", "watches:1", "watches:0", "cars:5", "watches:9"])
	_check(game.showcase() == ["watches:0", "watches:1"], "showcase keeps owned items only, no repeats")
	game.items.erase("watches:1")
	_check(game.showcase() == ["watches:0"], "a sold item leaves the showcase")
	var mg: Array = game.medal_groups()
	var n_tiers := 0
	for g0 in mg:
		n_tiers += (g0["tiers"] as Array).size()
	_check(n_tiers == game.achievements().size() and mg.size() < game.achievements().size(), "medals group every achievement, fewer rows")
	_new_game(game, true)
	# 1.2 records and rivals.
	_check(Data.RIVALS.size() >= 30, "at least 30 rivals")
	var round_worths := 0
	for rv in Data.RIVALS:
		if fmod(float(rv[2]), 1000.0) == 0.0:
			round_worths += 1
	_check(round_worths == 0, "no rival has a round fortune")
	var rv_old: Dictionary = game.to_dict()
	rv_old["version"] = 17
	rv_old["counters"]["rivals"] = 5.0   # passed the old £500M rival
	var rv_mig: Dictionary = game._migrate(rv_old)
	_check(int(rv_mig["counters"]["rivals"]) == 11, "v17 rivals passed maps onto the new list (5 old -> 11 new)")
	_new_game(game, true)
	game.cash = 0.0
	game._earn(1234.0)
	game._earn(66.0)
	var recs: Array = game.records()
	_check(absf(float(recs[2][1]) - 1300.0) < 0.01, "best day counts today's earnings")
	game.tap()
	_check(float(game.counters.get("best_tap", 0.0)) > 0.0 and float(game.counters.get("best_tap_at", 0.0)) > 0.0, "biggest tap is kept with its time")
	_check(RecordsPage.value_text(3.0, "days") == "3 days" and RivalsPage.worth_text(1353325.0) == game.money_short(1353325.0), "records and rivals text (rivals short, like the podium)")
	game.sim_time = -1.0
	# Spend smart's summary counts units as "Name: N units", one unit as
	# "Name: 1 unit" (never "15 Food trucks units" or "1 Car dealer units").
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Shop")
	game.cash = game.unit_price("shop") * 1.5   # one unit: the singular
	var ss_reset := [false]
	game.game_reset.connect(func(): ss_reset[0] = true, CONNECT_ONE_SHOT)
	var ss: Array = game.spend_smart(1.0)
	var ss_units: Array = ss.filter(func(x): return String(x["text"]).contains(" unit"))
	var ss_ok := not ss_units.is_empty()
	for x in ss_units:
		var t := String(x["text"])
		var n := t.get_slice(": ", 1).to_int()
		ss_ok = ss_ok and t.begins_with(String(Data.business("shop")["name"]) + ": ") and t.ends_with(" unit" if n == 1 else " units")
	_check(ss_ok, "Spend smart says \"Name: 1 unit\" or \"Name: N units\" (%s)" % ", ".join(ss.map(func(x): return String(x["text"]))))
	_new_game(game, true)
	_check(ss_reset[0], "a reset tells the pages (game_reset), so Earn's Recent log can forget the old game")
	await _test_v13(game)
	await _desktop(game)
	_logo_checks()
	# Money stress test (1.2): a long frame pays at most 1 s; bad numbers do nothing.
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Shop")
	game.recalc()
	var lf_before: float = game.cash
	game._process(3600.0)
	_check(game.cash - lf_before < game.income_per_hour * 0.01, "a one-hour frame (freeze or resume) pays no more than a second")
	game.grant_node("u_casino")
	game.buy_chips(1000.0)
	game.casino_stake(NAN)
	game.casino_pay(NAN)
	game.take_loan(NAN)
	game.buy_asset("share", "NRV", NAN)
	_check(is_finite(game.cash) and is_finite(game.chips()) and game.loan().is_empty(), "NaN bets, pays, loans and buys do nothing")
	game.sim_time = -1.0

	# Home screen widget: every save leaves it income an hour as text.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.WIDGET_PATH))
	game.save_game()
	var wj = JSON.parse_string(FileAccess.get_file_as_string(game.WIDGET_PATH))
	_check(typeof(wj) == TYPE_DICTIONARY and String(wj.get("rate", "")) == game.money_short(game.base_income()) and String(wj.get("rate_short", "")).begins_with("£") and String(wj.get("rate_short", "")).length() <= String(wj["rate"]).length(), "save writes the widget's income an hour (%s)" % str(wj))

	# 1.3: flicking the clock back and forward can't pay the same hours twice.
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Clock Shop")
	game.recalc()
	var ct0 := 1.9e9
	game.sim_time = ct0
	game.counters["clock_seen"] = ct0
	var c_clock: float = game.cash
	for flick in 4:
		game._paused_at = game.sim_time
		game.sim_time = ct0 + 8.0 * 3600.0
		game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		game._tick_jobs()
		game._paused_at = game.sim_time
		game.sim_time = ct0
		game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		game._tick_jobs()
	var paid_h: float = (game.cash - c_clock) / maxf(1.0, game.income_per_hour)
	_check(paid_h < 9.5, "clock flicked 4 times pays at most one stretch away (%.1f h)" % paid_h)
	game.sim_time = -1.0

	# Exploit regressions (1.2 play-test).
	_check(not TowerMath.is_safe([[1.0, 2.0]], 0, 1) and TowerMath.is_safe([[1.0, 2.0]], 0, 0), "tower: a saved (float) layout still knows its bad boxes")
	_new_game(game, true)
	game.season = {"week": game._week(), "pts": 500.0, "got": [0.0, 1.0, 2.0, 3.0, 4.0]}   # as loaded from a save
	var rw_before: int = game.rewards.size()
	game.season_add(5.0)
	_check(game.rewards.size() == rw_before, "season: milestones already got don't pay again after a reload")
	game.cash = 1.0e12
	game.open_business("hotel", "Test Hotel")
	game.biz["hotel"]["stage"] = 10
	var one_unit_cost: float = float(game.biz_up_next("hotel").get("cost", 0.0))
	game.biz["hotel"]["units"] = game.capacity("hotel")
	game.recalc()
	var full_cost: float = float(game.biz_up_next("hotel").get("cost", 0.0))
	_check(one_unit_cost >= full_cost * 0.9, "upgrade steps cost the same with one unit as with every slot filled")
	_new_game(game, true)
	game.cash = 1.0e9
	game.recalc()
	var t0: float = game.now()
	game.sim_time = t0
	game.open_term(1, 500.0)
	game.open_term(3, 500.0)
	game.sim_time = t0 + 4.0 * 86400.0
	game._tick_terms()
	var term_keys := 0
	for r in game.rewards:
		if String(r["key"]).begins_with("term:"):
			term_keys += 1
	_check(term_keys == 2, "two terms opened in the same second both pay")
	game.sim_time = -1.0
	_new_game(game, true)
	# Toasts queue: a second message never cuts the first one short.
	var tk = root.get_node("Kit")
	tk._toast_q.clear()
	if tk._toast != null and is_instance_valid(tk._toast):
		tk._toast.queue_free()
	tk._toast = null
	tk.toast("First toast")
	tk.toast("Second toast")
	tk.toast("Second toast")
	_check(String(tk._toast.get_meta("text", "")) == "First toast" and tk._toast_q.size() == 1, "a new toast waits for the one showing (no flash), duplicates dropped")
	tk._toast_q.clear()
	# Rewards wait for a tap: achievements and goals add to the list, claiming
	# pays exactly once, and the amount doesn't grow while it waits.
	_new_game(game)
	game.cash = 0.0
	game.tap_cap = false
	for k in 120:
		game.tap()
	game._check_achievements()
	var waiting: int = game.unclaimed("ach")
	var c_before: float = game.cash
	_check(waiting >= 1 and game.reward_for("ach:taps_100").size() > 0, "a finished achievement waits to be claimed (%d waiting)" % waiting)
	var amt: float = float(game.reward_for("ach:taps_100")["amount"])
	game.income_per_hour = 1.0e9   # richer later: the reward must not grow
	var got: float = game.claim("ach:taps_100")
	_check(absf(got - amt) < 0.01 and absf(game.cash - c_before - amt) < 0.01, "claiming pays the amount fixed when it was earned")
	_check(game.claim("ach:taps_100") == 0.0, "a reward can only be claimed once")
	game.recalc()
	# Goals is the one place to claim: medals fold into one row there, and
	# only Earn (where Goals is) wears the dot for them.
	game.add_reward("ach:t1", "ach", "Test one", 5.0)
	game.add_reward("ach:t2", "ach", "Test two", 7.0)
	game.add_reward("term:t", "term", "1-day term", 3.0)
	var gc := GoalsPage.GoalsClaims.new()
	var rows: Array = gc._rows()
	var fold: Dictionary = rows[-1]
	var sum := 0.0
	for rw in game.rewards:
		if String(rw["kind"]) == "ach":
			sum += float(rw["amount"])
	_check(rows.filter(func(x): return String(x["kind"]) == "ach").size() == 1 and absf(float(fold["amount"]) - sum) < 0.01, "achievements stand as one row on Goals, last, at their full sum")
	var c_fold: float = game.cash
	var took: float = ClaimList._take(fold)
	_check(absf(took - sum) < 0.01 and absf(game.cash - c_fold - sum) < 0.01 and game.unclaimed("ach") == 0 and game.unclaimed("term") == 1, "the one row pays every achievement once, and nothing else")
	gc.free()
	game.claim_all()
	_check(game.unclaimed() == 0, "Claim all clears the list")
	_new_game(game)
	# Converting coins keeps the value, less the usual sell spread.
	_new_game(game)
	game.cash = 1.0e6
	game.buy_asset("coin", "XRP", 1.0e5)
	var xv: float = game.holding(game.coins, "XRP") * game.price("XRP")
	var got_btc: float = game.convert_coin("XRP", "BTC", 0.5)
	var btc_v: float = got_btc * game.price("BTC")
	_check(absf(btc_v - xv * 0.5 * (1.0 - Data.SELL_SPREAD)) < xv * 0.001 and absf(game.cash - 9.0e5) < 1.0, "converting half the XRP into BTC keeps the value less the spread")
	_check(game.convert_coin("XRP", "XRP", 1.0) == 0.0 and game.convert_coin("DOGE", "BTC", 1.0) == 0.0, "no converting into the same coin or from a coin you don't own")
	# Head office upgrades: each works once and changes its rule.
	_new_game(game)
	game.cash = 1.0e13
	game.open_business("shop", "Office Test")
	var tv0: float = game.tap_value()
	var cap0: float = game.offline_cap_h()
	var ex0: float = game.expansion_seconds("shop")
	_check(Data.UP_TAP_X == 1.5 and game.buy_upgrade("tap") and absf(game.tap_value() / tv0 - Data.UP_TAP_X) < 0.001, "Stronger taps: taps x1.5, as Head office says")
	_check(not game.buy_upgrade("tap"), "an upgrade can only be bought once")
	for i in 4:
		game.buy_away_step()
	_check(is_equal_approx(game.offline_cap_h(), cap0 + 4.0), "four Away time steps: away up to 12 h")
	game.buy_upgrade("fast1")
	_check(Data.UP_FAST == 0.15 and absf(game.expansion_seconds("shop") / ex0 - (1.0 - Data.UP_FAST)) < 0.001, "Fast builders: expansions 15% quicker, as Head office says")
	game.buy_upgrade("fast2")
	_check(absf(game.expansion_seconds("shop") / ex0 - pow(1.0 - Data.UP_FAST, 2.0)) < 0.001, "Express permits: another 15% quicker, as Head office says")
	game.buy_upgrade("mgr")
	_check(Data.UP_MGR_CUT == 0.0 and game.manager_cut() == 0.0 and Data.MANAGER_CUT == 0.10, "Better managers work for free (was 6%), as Head office says")
	var sun0: int = game.sun_per_day()
	game.buy_upgrade("sun")
	_check(game.sun_per_day() - sun0 == Data.UP_SUN, "Lucky skies: the suns Head office promises")
	var lk0: float = game.stake_rate("XRP")
	game.buy_upgrade("lock")
	_check(Data.UP_LOCK == 0.25 and lk0 > 0.0 and absf(game.stake_rate("XRP") / lk0 - (1.0 + Data.UP_LOCK)) < 0.001, "Better vault: locks earn 25% more, as Head office says")
	_check(Data.UP_DEALS == 0.25 and Data.UP_MINE == 0.25, "Dealmaker and Card coolers keep the values game_state pays")
	_new_game(game)
	_check(game.upgrades.is_empty(), "a reset clears upgrades")
	# A real save from version 1.0.31 (save v7) still loads, with nothing lost.
	var fx := FileAccess.get_file_as_string("res://tests/fixtures/save_v7.json")
	var fd: Dictionary = JSON.parse_string(fx)
	fd["saved_at"] = game.now()   # no time away, so values can be compared
	var ff := FileAccess.open(game.SAVE_PATH, FileAccess.WRITE)
	ff.store_string(JSON.stringify(fd))
	ff.close()
	game.load_game()
	_check(game.biz.size() == 4 and game.props_owned() == 2 and game.staked("SOL") > 0.0 and game.level == 2 and game.taps >= 300, "old v7 save loads with companies, property, staking and level")
	_check(game.cash >= 1234567.0 and game.shares.size() == 1, "old v7 save keeps cash and shares (%.2f)" % game.cash)
	var fx_val: float = float(fd["coins"]["KRV"]["qty"]) * float(fd["prices"]["KRV"]) + float(fd["coins"]["KRV"].get("staked", 0.0)) * float(fd["prices"]["KRV"])
	var now_val: float = (game.holding(game.coins, "SOL") + game.staked("SOL")) * game.price("SOL")
	_check(absf(now_val - fx_val) <= fx_val * 0.02, "old coins become real ones and keep their value (%.0f vs %.0f)" % [now_val, fx_val])
	_check(int(game.to_dict()["version"]) == game.SAVE_VERSION and game.synergies.is_empty() and game.rigs_total() == 0, "old save is upgraded to the current version")
	_check(game.price("AVAX") > 0.0 and game.price("LTC") > 0.0 and game.series("DOT", "1D").size() > 0, "old save gets prices and history for the new coins")
	for ti in 5:
		main.show_page(ti)
		await process_frame
	_check(true, "every tab opens with the old save")
	await _pc17(game, main)
	_fixed_prices(game)
	await _videos17(game)
	_channel18(game)
	_away_c6(game)
	_pc_old_saves(game)
	_savefiles(game)
	await _price_chips(game, main)
	_map_gone(game)
	await _pip19(game, main)
	await _c1(game, main)
	await _c5(game, main)
	_nights(game)
	_side_weight(game)
	_week_one(game)
	await _lean(game)
	await _service_all_tab(game)
	await _blueprints(game)
	_bughunt_a(game)
	await _r7(game)
	_r8(game)
	_new_game(game)
	print("Failures: ", _fails)
	quit(1 if _fails > 0 else 0)


func _test_v13(game) -> void:
	## 1.3: models, wear (a bonus, never a penalty), service, twists, jobs, old saves.
	game.restore_guard = false
	game.sim_time = 1.9e9
	game._tz_bias_min = 0
	game.cash = 1.0e9
	game.open_business("shop", "Shop")
	game.biz["shop"]["stage"] = 3   # room for 10 + 1 more
	game.buy_units("shop", 9)
	game.open_business("taxi", "Taxi")
	game.buy_units("taxi", 3)
	game.hire_manager("taxi")
	for k in 3:   # a claim can lift net worth past one more medal (1.8's medal floor): claim until none waits
		game._check_achievements()
		game.claim_all()
	game.recalc()
	# Old saves: a 1.2 (v19) backup code restores on 1.3.
	var d12 = JSON.parse_string(JSON.stringify(game.to_dict()))
	d12["version"] = 19
	for bid in d12["biz"].keys():
		for k in ["mb", "mp", "model", "cond", "tw", "night", "tw_at", "restock_at", "job", "job_n"]:
			d12["biz"][bid].erase(k)
	for bid in game.biz.keys():
		game.biz[bid]["cond"] = 0.0   # condition 0 = exactly 1.2's pay
	game.recalc()
	var pre_inc: float = game.income_per_hour
	var pre_cash: float = game.cash
	var pre_nw: float = game.net_worth()
	var pre_inv: float = float(game.biz["shop"]["invested"])
	var pre_sell: float = game.sell_price("taxi")
	var raw := JSON.stringify(d12).to_utf8_buffer()
	var code12: String = game.BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
	_check(game.restore_code(code12), "1.3: a 1.2 backup code restores")
	_check(game.model_counts("shop") == [0, 10, 0] and game.model_counts("taxi") == [0, 4, 0] and game.twist_mode("shop") == "auto" and not game.night_on("taxi") and game.job("shipping").is_empty(), "1.3: old units become Standard, twists Auto, no jobs")
	game.biz["shop"]["cond"] = 0.6
	_check(not bool(game.biz["shop"].get("svc", true)) and not game.needs_service().has("shop"), "1.3: an old save is never flagged for service until the player services (no nag)")
	game.biz["shop"]["cond"] = 1.0
	_check(absf(game.condition("shop") - 1.0) < 1e-9 and absf(game.income_per_hour / pre_inc - (1.0 + Data.WELL_KEPT)) < 1e-6, "1.3: old saves earn 1.2's pay x%.2f (well kept) (%s vs %s)" % [1.0 + Data.WELL_KEPT, game.income_per_hour, pre_inc])
	_check(absf(game.cash - pre_cash) < 0.01 and absf(game.net_worth() - pre_nw) < 1.0 and absf(float(game.biz["shop"]["invested"]) - pre_inv) < 0.01 and absf(game.sell_price("taxi") - pre_sell) < 0.01 and int(game.biz["taxi"]["stage"]) == 1 and int(game.biz["shop"]["stage"]) == 3 and game.has_manager("taxi"), "1.3: cash, worth, invested, sell value, stages and managers unchanged (cash %s/%s worth %s/%s inv %s/%s sell %s/%s)" % [game.cash, pre_cash, game.net_worth(), pre_nw, game.biz["shop"]["invested"], pre_inv, game.sell_price("taxi"), pre_sell])
	_check(absf(game.base_income() - pre_inc) < pre_inc * 1e-6, "1.3: base income (loans, caps, bets) ignores the new bonus (%s vs %s)" % [game.base_income(), pre_inc])
	# Model counts reloaded as floats still count as whole units.
	game.biz["shop"]["mb"] = 2.0
	game.biz["shop"]["mp"] = 1.0
	_check(game.model_counts("shop") == [2, 7, 1], "1.3: model counts saved as floats compare as ints (%s)" % str(game.model_counts("shop")))
	game.biz["shop"]["mb"] = 0
	game.biz["shop"]["mp"] = 0
	# Models: Budget costs half and earns 0.6; buying records the model.
	game.set_model("shop", 0)
	var base_p: float = Data.unit_price(Data.business("shop"), int(game.biz["shop"]["units"]) - 1)
	_check(absf(game.unit_price("shop") - base_p * 0.5) < 0.01, "1.3: a Budget unit costs half")
	game.buy_unit("shop")
	_check(game.model_counts("shop") == [1, 10, 0] and absf(game.units_eff("shop") - 10.6) < 1e-6, "1.3: buying records the model (Budget counts 0.6)")
	game.set_model("shop", 1)
	# Wear: Standard loses about 8% a day; away wear is capped like income.
	game.biz["shop"]["cond"] = 1.0
	game._wear(86400.0)
	var w1: float = 1.0 - game.condition("shop")
	_check(absf(w1 - (0.08 * 10.0 + 0.12) / 11.0) < 1e-6, "1.3: a day wears by the model mix (%.4f)" % w1)
	game.biz["shop"]["cond"] = 1.0
	game.apply_offline(3.0 * 86400.0)
	_check(1.0 - game.condition("shop") <= 0.13 * game.offline_cap_h() / 24.0 + 1e-6, "1.3: three days away wear only the capped hours")
	# Service: half an hour of plain income from 75%, back to 100%.
	game.biz["shop"]["cond"] = 0.75
	var sc: float = game.service_cost("shop")
	_check(absf(sc - game.biz_income("shop", false) * Data.SERVICE_H) < 0.01, "1.3: service from 75%% costs SERVICE_H of plain income (%s)" % game.money_short(sc))
	var c_sv: float = game.cash
	_check(game.service("shop") and absf(game.condition("shop") - 1.0) < 1e-9 and absf(c_sv - game.cash - sc) < 0.01, "1.3: service pays once and restores 100%")
	_check(not game.service("shop"), "1.3: a company at 100% needs no service")
	game.open_business("food", "Never Serviced")
	game.biz["food"]["cond"] = 0.1
	_check(not game.needs_service().has("food"), "1.3: a company never serviced is never flagged (no nag for ignorers)")
	game.biz["shop"]["cond"] = 0.8
	_check(game.needs_service().has("shop"), "1.3: a serviced company whose bonus fades is flagged")
	# 1.3 exploit regressions (release check).
	var keep_seen = game.counters.get("clock_seen", null)
	var keep_sim: float = game.sim_time
	game.cash = 1.0e9
	game.open_business("shipping", "Port Ellis Freight")
	var lift_a: float = game.sector_lift("Transport")
	game.biz["shipping"]["stage"] = 8
	var lift_b: float = game.sector_lift("Transport")
	game.sell_business("shipping")
	_check(lift_b > lift_a and absf(game.sector_lift("Transport") - lift_b) < 1e-9, "1.3: selling a company never lowers its share sector (no pump)")
	var rs_t0: float = game.now()
	game.sim_time = rs_t0
	game.cash = 1.0e9
	_check(not game.restock("food") and game.restock("shop"), "1.3: only the shop restocks")
	var rs_cash: float = game.cash
	_check(not game.restock("shop") and absf(game.cash - rs_cash) < 0.01, "1.3: a restock with over half a day left does nothing and costs nothing")
	game.sim_time = rs_t0 + 10.0 * 86400.0
	game.restock("shop")
	game.sim_time = rs_t0 + 60.0
	_check(game.restock_left("shop") <= Data.RESTOCK_S and game.restock_left("shop") == 0.0, "1.3: a clock set back can't stretch a restock past a day (%.0f s)" % game.restock_left("shop"))
	game.sim_time = -1.0
	game.open_business("shipping", "Port Ellis Freight")
	game.hire_manager("shipping")
	var jo: Dictionary = game.job_offers("shipping")[0]
	var jp_on: float = game.job_pay("shipping", jo)
	game.set_manager_on("shipping", false)
	_check(absf(game.job_pay("shipping", jo) - jp_on) < jp_on * 1e-6, "1.3: switching a manager off can't dodge its cut on a job's pay")
	game.set_manager_on("shipping", true)
	game.daily = {"day": game._today(), "tasks": [{"id": "invest", "goal": 3.0, "progress": 0.0, "done": false}]}
	game.buy_asset("share", "NRV", 1.0e6, false)
	_check(float(game.daily["tasks"][0]["progress"]) == 0.0, "1.3: reinvested dividends don't count towards the invest goal")
	game.open_business("construction", "Hatch & Co")
	game.sim_time = 2.0e9
	game.counters["jobs_seen"] = game.sim_time
	game.biz["construction"].erase("job")
	var jt_i := 2
	game.start_job("construction", jt_i)
	game.sim_time += 48.0 * 3600.0 + 60.0   # clock set forward two days
	game._tick_jobs()
	_check(not game.job("construction").is_empty(), "1.3: a clock set forward can't finish a 48 h project (counts at most the away cap)")
	game.sim_time -= 30.0 * 86400.0   # and set far back
	game._tick_jobs()
	var jj: Dictionary = game.job("construction")
	_check(float(jj["ends"]) - game.sim_time <= 48.0 * 3600.0 + 1.0, "1.3: a clock set back never makes a job wait longer than its length")
	game.biz["construction"].erase("job")
	game.sim_time = -1.0
	# Leave no state behind for the checks below.
	game.counters.erase("jobs_seen")
	if keep_seen == null:
		game.counters.erase("clock_seen")
	else:
		game.counters["clock_seen"] = keep_seen
	game.sim_time = keep_sim
	for ck in game.counters.keys():
		if String(ck).begins_with("lift_"):
			game.counters.erase(ck)
	game.biz["shop"].erase("restock_at")
	# Only a Service tap earns the bonus: managers don't, and a new company
	# starts at 75% (plain 1.2 pay) so ignoring never speeds anyone up.
	game.biz["taxi"]["cond"] = 0.70
	game._wear(1.0)
	_check(game.condition("taxi") < 0.71 and absf(game.cond_factor("taxi") - 1.0) < 1e-9, "1.3: managers don't service; under 75% is exactly 1.2's pay")
	game.open_business("dealer", "Cars")
	_check(absf(game.cond_factor("dealer") - 1.0) < 1e-9, "1.3: a new company earns exactly 1.2's pay until serviced")
	game.biz.erase("dealer")
	# Ignoring never pays less than 1.2.
	game.biz["shop"]["cond"] = 0.0
	_check(absf(game.cond_factor("shop") - 1.0) < 1e-9, "1.3: fully worn earns exactly 1.2's pay, never less")
	game.biz["shop"]["cond"] = 1.0
	# Twists: Auto is exactly 1.0; choices pay at their times; a 12 h lock.
	for tid in ["shop", "taxi"]:
		_check(absf(game.twist_mult(tid) - 1.0) < 1e-9, "1.3: %s on Auto pays exactly 1.0" % tid)
	var sat_noon := float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 11, "day": 28, "hour": 12, "minute": 0, "second": 0}))
	var mon_noon := sat_noon + 2.0 * 86400.0
	_check(game.set_twist("shop", "seasonal"), "1.3: pick a shop focus")
	game._tw_at = sat_noon
	var m_sat: float = game.twist_mult("shop")
	game._tw_at = mon_noon
	var m_mon: float = game.twist_mult("shop")
	game._tw_at = -1.0
	_check(absf(m_sat - (1.0 + 0.30 * Data.TWIST_BOOST)) < 1e-9 and absf(m_mon - 0.95) < 1e-9, "1.3: Seasonal pays more at weekends, -5%% weekdays (%.2f, %.2f)" % [m_sat, m_mon])
	_check(not game.set_twist("shop", "snacks") and game.twist_lock_left("shop") > 0.0, "1.3: a focus can't change again within 12 h")
	game.sim_time += Data.TWIST_LOCK_S + 1.0
	_check(game.set_twist("shop", "gadgets") and absf(game.twist_mult("shop") - 1.0) < 1e-9, "1.3: Gadgets pay nothing extra until restocked")
	game.restock("shop")
	_check(absf(game.twist_mult("shop") - (1.0 + 0.25 * Data.TWIST_BOOST)) < 1e-9, "1.3: a restock gives Gadgets their bonus")
	game.sim_time += Data.RESTOCK_S + 1.0
	_check(absf(game.twist_mult("shop") - 1.0) < 1e-9, "1.3: the restock bonus ends after a day")
	_check(game.set_night("taxi", true), "1.3: night shift on")
	game._tw_at = sat_noon - 15.0 * 3600.0   # 9 pm Friday
	var m_night: float = game.twist_mult("taxi")
	game._tw_at = sat_noon
	var m_day: float = game.twist_mult("taxi")
	game._tw_at = -1.0
	_check(absf(m_night - (1.0 + 0.20 * Data.TWIST_BOOST)) < 1e-9 and absf(m_day - 1.0) < 1e-9 and game.wear_per_day("taxi") > 0.08 * 1.4, "1.3: night shift +20%% at night only, wears faster (%.2f, %.2f)" % [m_night, m_day])
	# Jobs: shipping contracts pay once, into the claim list, never early.
	game.open_business("shipping", "Ships")
	game.open_business("construction", "Build")
	game.recalc()
	var offers: Array = game.job_offers("shipping")
	_check(offers.size() == 3 and JSON.stringify(offers) == JSON.stringify(game.job_offers("shipping")), "1.3: three shipping offers, the same on every look")
	var want_pay: float = game.job_pay("shipping", offers[0])
	_check(game.start_job("shipping", 0) and not game.start_job("shipping", 1), "1.3: one contract at a time")
	var jn: int = game.rewards.size()
	game.sim_time += 3600.0
	game._tick_jobs()
	_check(game.rewards.size() == jn, "1.3: a contract doesn't pay before it arrives")
	game.sim_time -= 6.0 * 3600.0
	game._tick_jobs()
	_check(game.rewards.size() == jn and game.job_left("shipping") > 0.0, "1.3: setting the clock back doesn't finish a contract")
	game.sim_time += 9.0 * 3600.0
	game._tick_jobs()
	game._tick_jobs()
	_check(game.rewards.size() == jn + 1 and game.job("shipping").is_empty(), "1.3: a finished contract pays once")
	var jkey := String(game.rewards[game.rewards.size() - 1]["key"])
	_check(absf(game.claim(jkey) - want_pay) < 0.01 and game.claim(jkey) == 0.0, "1.3: its pay is fixed when taken and claimed once")
	_check(game.start_job("construction", 2) and game.job_left("construction") > 47.0 * 3600.0, "1.3: a tower takes 48 h")
	# Spend smart: spends no more than its share, only on company buys.
	game.cash = 2.0e6
	var sp_props: int = game.props_owned()
	var sp_shares: int = game.shares.size()
	var sp_c0: float = game.cash
	var sp_got: Array = game.spend_smart(0.25)
	_check(not sp_got.is_empty() and game.cash >= sp_c0 * 0.75 - 0.01 and game.cash < sp_c0, "1.3: Spend smart 25%% spends at most a quarter (%s left of %s)" % [game.money_short(game.cash), game.money_short(sp_c0)])
	_check(game.props_owned() == sp_props and game.shares.size() == sp_shares, "Spend smart with only Companies on never buys property, shares or crypto")
	_check(game.spend_smart(NAN).is_empty() and game.spend_smart(-1.0).is_empty(), "1.3: Spend smart ignores bad amounts")
	var sp_c1: float = game.cash
	game.spend_smart(1.0)
	_check(game.cash >= 0.0 and game.cash <= sp_c1, "1.3: Spend smart all never goes below zero")
	var aw: Dictionary = game.away_summary()
	_check(aw.has("earned") and aw.has("jobs") and aw.has("service") and aw.has("rewards"), "1.3: the away card has what it needs")
	# Dividend reinvest: dividends buy more of the same share; off by default.
	_check(not game.div_reinvest, "1.3: dividend reinvest starts off")
	game._pc_grant(["stocks"])   # the 1.2 code restored above held no shares, so it has no PC
	game.cash = 1.0e6
	game.buy_asset("share", "NRV", 5.0e5)
	var dq0: float = game.holding(game.shares, "NRV")
	game.div_reinvest = true
	var dc0: float = game.cash
	game.div_hour = int(floor(game.now() / 3600.0)) - 2
	game._pay_dividends()
	_check(game.holding(game.shares, "NRV") > dq0 and game.cash <= dc0 + 0.01, "1.3: reinvested dividends buy more shares, not cash (%.4f to %.4f shares)" % [dq0, game.holding(game.shares, "NRV")])
	var rd: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	_check(bool(rd.get("div_reinvest", false)), "1.3: the reinvest switch is saved")
	var r20: Dictionary = game.to_dict()
	r20.erase("div_reinvest")
	r20["version"] = 20
	_check(not bool(game._migrate(r20).get("div_reinvest", true)), "1.3: older saves load with reinvest off")
	game.div_reinvest = false
	# Shares follow your companies a little, never enough to farm.
	var lift0: float = game.sector_lift("Transport")
	game.biz["taxi"]["stage"] = int(game.biz["taxi"]["stage"]) + 1
	var lift1: float = game.sector_lift("Transport")
	game.biz["taxi"]["stage"] = int(game.biz["taxi"]["stage"]) - 1
	_check(lift1 > lift0 and lift1 - lift0 < Data.SELL_SPREAD and game.sector_lift("Transport") <= 1.0 + Data.SECTOR_LIFT, "1.3: one expansion lifts its share sector less than the selling spread (%.4f)" % (lift1 - lift0))
	# Exploit fixes (1.3 tester): a buyer prices the unit that leaves by its
	# own model, so selling and rebuying that model always loses a little.
	game.cash = 1.0e9
	for sel in [0, 1, 2]:
		for lm in [0, 1, 2]:
			game.biz["shop"]["units"] = 12
			game.biz["shop"]["mb"] = 4 if lm == 0 else 0
			game.biz["shop"]["mp"] = 4 if lm == 2 else 0
			if lm == 0 or lm == 2:
				game.biz["shop"]["units"] = 4   # only that model left
			game.set_model("shop", sel)
			game.deal = {}
			var dl: Dictionary = {}
			for k in 40:
				var r: Dictionary = game.roll_deal()
				if String(r.get("kind", "")) == "buyer" and String(r["id"]) == "shop":
					dl = r
					break
				if game.biz.size() > 1:
					pass
			if dl.is_empty():
				dl = {"kind": "buyer", "id": "shop", "value": game._deal_price("shop", game._leaving_model("shop")), "model": game._leaving_model("shop")}
			var c_d: float = game.cash
			game.deal = dl
			game.accept_deal()
			game.set_model("shop", int(dl["model"]))
			game.buy_unit("shop")
			_check(game.cash < c_d, "1.3: buyer deal then rebuying the same model loses (picked %d, sold %d: %s)" % [sel, int(dl["model"]), game.money_short(game.cash - c_d)])
	game.set_model("shop", 1)
	# Job rewards can't collide after selling and reopening the company.
	game.sim_time = 2.0e9
	game.biz.erase("shipping")
	game.open_business("shipping", "Ships")
	game.recalc()
	game.start_job("shipping", 0)
	game.sim_time += 3.0 * 3600.0
	game._tick_jobs()
	var rn1: int = game.rewards.size()
	game.biz.erase("shipping")
	game.open_business("shipping", "Ships")
	game.recalc()
	game.start_job("shipping", 0)
	game.sim_time += 3.0 * 3600.0
	game._tick_jobs()
	_check(game.rewards.size() == rn1 + 1, "1.3: a job after reopening a company pays too (no key clash)")
	# Restocking Gadgets costs a little; NaN time never wears.
	var rc: float = game.restock_cost("shop")
	var c_r: float = game.cash
	_check(rc > 0.0 and game.restock("shop") and absf(c_r - game.cash - rc) < 0.01, "1.3: a restock costs about 10 minutes of the shop's income (%s)" % game.money_short(rc))
	var cond_n: float = game.condition("shop")
	game._wear(NAN)
	_check(is_finite(game.condition("shop")) and game.condition("shop") == cond_n and is_finite(game.twist_avg("shop", NAN, 1.0)), "1.3: NaN time never wears or breaks a twist")
	_comeback(game)
	_fixwave(game)
	_eco14(game)
	_autodep(game)
	_smartspend(game)
	_smart_income(game)
	_rbfix(game)
	_r2_econ(game)
	_r3_small(game)
	_r4_loan(game)
	_r5_boost_kept(game)
	_r5_count_zero(game)
	_c2(game)
	_c4(game)
	_c3(game)
	_choices(game)
	_lf111(game)
	_lf_prefs(game)
	_lf_cap_clock(game)
	_lf_allied_pay(game)
	_lf112(game)
	_p1114(game)
	_cloud(game)
	_secrets(game)
	_tapnums(game)
	_house(game)
	_w2fix(game)
	_v16(game)
	_p1114_rebirth(game)
	game.sim_time = -1.0
	game._tz_bias_min = int(Time.get_time_zone_from_system().get("bias", 0))
	_new_game(game, true)


func _p1114_rebirth(game) -> void:
	## Last on purpose: a real rebirth leaves its tree and records behind.
	_new_game(game, true)
	game.sim_time = 2.0e9
	# A real rebirth with a jackpot waiting: it is taken (counted as won) and
	# goes to cash before the reset, so it counts in the run's points.
	game.cash = 1.0e15
	game.recalc()
	game.casino["jp_due"] = 7.0e12
	var won0: float = float(game.counters.get("casino_won", 0.0))
	var got: int = game.do_rebirth()
	_check(got > 0 and float(game.casino.get("jp_due", 0.0)) == 0.0 and absf(float(game.counters.get("casino_won", 0.0)) - won0 - 7.0e12) < 1.0, "p1114: a rebirth takes a waiting jackpot to cash first (counted as won, %d points)" % got)


func _eco14_setup(game) -> void:
	## A fresh game with a few companies, so caps and paybacks have something to read.
	_new_game(game, true)
	game.sim_time = 2.0e9
	game.cash = 1.0e12
	for id in ["shop", "food", "taxi", "shipping", "factory"]:
		game.open_business(id, "Eco " + id)
		game.biz[id]["stage"] = 6
		game.biz[id]["units"] = 20
	game.recalc()


func _ss_first(game, frac: float, allow: Dictionary) -> String:
	## The kind Spend smart buys first with these switches ("" for nothing).
	var got: Array = game.spend_smart(frac, allow)
	return "" if got.is_empty() else String(got[0]["kind"])


func _ss_allow(kinds: Array) -> Dictionary:
	var d := {"set": true}
	for k in ["biz", "shares", "crypto", "bank", "prop"]:
		d[k] = kinds.has(k)
	return d


func _smart_income(game) -> void:
	## 1.11.x (owner: "you spend £1 billion and your income doesn't change"):
	## the sheet's "Next press" number is the press's own, the toast's is the
	## real change, parking waits for buys that raise income, and the text
	## holds at £0, £736B and £999Qa.
	var st0: float = game.sim_time   # the checks after this one save for real (sim_time < 0)
	for kinds in [["biz"], game.SMART_KINDS, ["biz", "prop", "shares"]]:
		for frac in [0.25, 1.0]:
			_eco14_setup(game)
			game.biz["taxi"]["units"] = 23   # two short of the 25-unit milestone
			game.biz["shop"]["units"] = game.capacity("shop")   # full: its expansion is on the list
			game.recalc()
			var allow := _ss_allow(kinds)
			var c0: float = game.cash
			var bz0: Dictionary = game.biz.duplicate(true)
			var sh0: Dictionary = game.shares.duplicate(true)
			var pr0: Dictionary = game.props.duplicate(true)
			var inc0: float = game.income_shown_h()
			var pv: Dictionary = game.smart_preview(frac, allow)
			_check(game.cash == c0 and game.biz == bz0 and game.shares == sh0 and game.props == pr0 and game.income_shown_h() == inc0,
				"smart income: a preview buys nothing (%s, %s)" % [",".join(kinds), frac])
			var got: Array = game.spend_smart(frac, allow)
			var spent := 0.0
			for g in got:
				spent += float(g["spent"])
			var real: float = game.income_shown_h() - inc0
			_check(absf(game.smart_gain_h - real) <= absf(real) * 1e-9 and real > 0.0,
				"smart income: the press reports the income it really added (%s/h)" % game.money_short(real))
			_check(absf(float(pv["gain_h"]) - real) <= real * 0.001 and absf(float(pv["later_h"]) - game.smart_later_h) <= game.smart_later_h * 0.001 + 1e-9 and absf(float(pv["spend"]) - spent) <= spent * 0.001,
				"smart income: the sheet's number is the press's (%s for +%s/h, then %s for +%s/h [%f %f]; later %s, then %s)" % [game.money_short(float(pv["spend"])), game.money_short(float(pv["gain_h"])), game.money_short(spent), game.money_short(real), float(pv["gain_h"]), real, game.money_short(float(pv["later_h"])), game.money_short(game.smart_later_h)])
			var line: String = game.smart_summary(got, 4, game.smart_gain_h, game.smart_later_h)
			_check(line.contains("+%s/h" % game.money_short(real)) and game.smart_summary(got, 2, game.smart_gain_h, game.smart_later_h).contains("+%s/h" % game.money_short(real)),
				"smart income: the toast shows the real change (%s)" % line)
	# The expansion's income comes when it is built: "when built" is what it adds then.
	_eco14_setup(game)
	game.cash = 1.0e15
	for b in game.businesses():
		game.open_business(String(b["id"]), "Eco")
	game.cash = 0.0
	for id in game.biz.keys():
		game.biz[id]["units"] = game.capacity(id)
		game.biz[id]["ups"] = 5   # every step bought: only expansions are left
	for sy in Data.SYNERGIES:
		game.synergies[String(sy[0])] = true
	game.recalc()
	var egs := {}
	for id in game.biz.keys():
		egs[id] = game.expand_gain(id)
	game.cash = game.expansion_cost("shop")
	var gx: Array = game.spend_smart(1.0, _ss_allow(["biz"]))
	var eg := 0.0
	for id in game.biz.keys():
		if game.expanding(id):
			eg += float(egs[id])
	_check(eg > 0.0 and absf(game.smart_later_h - eg) <= eg * 1e-9 and game.smart_summary(gx, 4, game.smart_gain_h, game.smart_later_h).ends_with("+%s/h when built" % game.money_short(eg)),
		"smart income: an expansion says what it adds once built (%s)" % game.smart_summary(gx, 4, game.smart_gain_h, game.smart_later_h))
	# Parking (bank, locks) waits while a buy that raises income pays back within a week.
	var po: Array = [[60.0, "term", "7", 1.0], [100.0, "unit", "shop", 1.0], [125.0, "savings", "", 1.0]]
	var pk: Array = game._smart_pick(po)
	po[1][0] = 400.0
	var pk2: Array = game._smart_pick(po)
	_check(String(pk[1]) == "unit" and String(pk2[1]) == "term", "smart income: a unit at 100 h beats a term at 60 h; at 400 h the term wins")
	# Head office: only Better managers, by what it adds (no more "payback 0" buys).
	_eco14_setup(game)
	game.cash = 1.0e15
	for mid in ["shop", "food", "taxi", "shipping", "factory"]:
		game.hire_manager(mid)   # without one, Better managers adds nothing and there was nothing to check
	game.recalc()
	_check(game._smart_office(1.0e30).size() == 1, "smart income: head office offers one thing once managers take a cut")
	for o in game._smart_office(1.0e30):
		_check(String(o[2]) == "mgr" and float(o[0]) > 0.0, "smart income: head office only offers Better managers, by its real payback")
	# A unit two short of a milestone is priced with the run that reaches it.
	_eco14_setup(game)
	game.biz["taxi"]["units"] = 23
	game.recalc()
	var one: float = game.unit_price("taxi") / game.unit_gain("taxi", 1)
	var uo: Array = game._smart_unit_opt("taxi", 1.0e30)
	_check(float(uo[0]) <= one + 1e-9, "smart income: the milestone counts (%.0f h with it, %.0f h alone)" % [float(uo[0]), one])
	# Text at £0, £736B and £999Qa: never broken, and a phone's toast fits 320.
	for c in [0.0, 7.36e11, 9.99e17]:
		_eco14_setup(game)
		game.cash = c
		game.recalc()
		var t: String = game.smart_preview_text(1.0, _ss_allow(game.SMART_KINDS))
		_check(t.begins_with("Next press: ") and not t.contains("nan") and not t.contains("inf") and not t.contains("%"), "smart income: the sheet's line at %s reads \"%s\"" % [game.money_short(c), t])
	for g in [0.0, 7.36e11, 9.99e17]:
		var fake: Array = [{"text": "x", "spent": 9.99e17, "kind": "biz", "id": "shop"}, {"text": "y", "spent": 1.0, "kind": "shares", "id": ""}]
		for l in [g, 0.0]:
			var t: String = game.smart_summary(fake, 2, g, 9.99e17 if l == 0.0 else 0.0)
			var lab := UI.label(t, UI.FS_SECONDARY, UI.TEXT, true)
			var w: float = lab.get_minimum_size().x + 40.0
			lab.free()
			_check(w <= 320.0 - 16.0 and not t.contains("nan"), "smart income: a phone's toast fits 320 (%s, %.0f px)" % [t, w])
	game.sim_time = st0


func _smartspend(game) -> void:
	## Smart spend (1.4.x): settings, every kind of buy, ranked by the payback
	## the game really pays; caps, the loan rule and the share of cash hold.
	game.restore_guard = false
	_eco14_setup(game)
	var d0: Dictionary = game.smart_spend
	_check(not bool(d0["set"]) and bool(d0["biz"]) and not bool(d0["shares"]) and not bool(d0["crypto"]) and not bool(d0["bank"]) and not bool(d0["prop"]) and float(d0["frac"]) == 0.5,
		"smart spend: starts not set up, Companies on, the rest off, Half")
	var r24: Dictionary = game.to_dict()
	r24.erase("smart_spend")
	r24["version"] = 24
	var mg: Dictionary = game._migrate(r24)
	_check(int(mg["version"]) == game.SAVE_VERSION and game.SAVE_VERSION >= 26 and typeof(mg.get("smart_spend")) == TYPE_DICTIONARY and not bool(mg["smart_spend"]["set"]),
		"smart spend: a v24 save migrates with it not set up")
	var junk: Dictionary = game.smart_clean({"set": "yes", "biz": false, "shares": 1, "frac": 0.33, "evil": true})
	_check(not bool(junk["set"]) and not bool(junk["biz"]) and bool(junk["shares"]) and float(junk["frac"]) == 0.5 and not junk.has("evil") and game.smart_clean(NAN)["frac"] == 0.5,
		"smart spend: an edited save is cleaned (known keys, true or false, a quarter, half or all)")
	_check(game.REBIRTH_KEEP.has("smart_spend"), "smart spend: the settings survive a rebirth")
	game.set_smart_spend({"biz": false, "bank": true, "frac": 0.25})
	var back: Dictionary = game.to_dict()
	game.smart_spend = game.smart_defaults()
	game.smart_spend = game.smart_clean(back["smart_spend"])
	_check(game.smart_spend_set() and bool(game.smart_spend["bank"]) and not bool(game.smart_spend["biz"]) and float(game.smart_spend["frac"]) == 0.25,
		"smart spend: Save marks it set up and the settings save and load")

	# Working out the options changes nothing.
	var sh0: Dictionary = game.shares.duplicate(true)
	var bz0: Dictionary = game.biz.duplicate(true)
	var c0: float = game.cash
	var inc0: float = game.income_per_hour
	game._smart_all(game.cash, _ss_allow(game.SMART_KINDS))
	_check(game.shares == sh0 and game.biz == bz0 and game.cash == c0 and game.income_per_hour == inc0, "smart spend: ranking leaves the game as it was")

	# Ranking: with everything on, the first buy is the quickest payback.
	var opts: Array = game._smart_all(game.cash * 0.001, _ss_allow(game.SMART_KINDS))
	var best: Array = game._smart_pick(opts)   # 1.11.x: parking waits for buys that raise income
	var kind_of := {"unit": "biz", "expand": "biz", "step": "biz", "office": "office", "savings": "savings", "term": "term",
		"shares": "shares", "crypto": "crypto", "prop": "prop", "imp": "imp", "synergy": "biz", "open": "biz", "loan": "loan", "gpu": "pc", "cool": "pc"}
	_check(_ss_first(game, 0.001, _ss_allow(game.SMART_KINDS)) == String(kind_of[String(best[1])]), "smart spend: everything on buys the quickest payback first (%s, %.0f h)" % [best[1], float(best[0])])
	# Each kind wins when it pays back fastest.
	_eco14_setup(game)
	_check(_ss_first(game, 0.01, _ss_allow(["biz", "shares"])) in ["biz", "office"], "smart spend: companies beat shares")
	_eco14_setup(game)
	_check(_ss_first(game, 0.01, _ss_allow(["crypto", "shares"])) == "crypto", "smart spend: a lock (PEPE %.0f h) beats shares" % (1.0 / game.stake_rate("PEPE")))
	_eco14_setup(game)
	_check(_ss_first(game, 0.01, _ss_allow(["bank", "crypto"])) == "crypto", "smart spend: no new term while a loan would pay for itself (a term blocks loans)")
	_eco14_setup(game)
	game.open_term(1, 1.0)   # a term runs: no loan can be taken anyway
	_check(_ss_first(game, 0.01, _ss_allow(["bank", "shares", "crypto"])) == "term", "smart spend: a 7-day term (70 h) beats locks, savings and shares")
	_eco14_setup(game)
	game.open_term(7, game.term_cap_left())
	_check(_ss_first(game, 0.01, _ss_allow(["bank", "shares"])) == "savings", "smart spend: savings (125 h) beat shares once the terms are full")
	_eco14_setup(game)
	game.open_term(7, game.term_cap_left())
	game.deposit(game.auto_deposit_room())
	_check(_ss_first(game, 0.01, _ss_allow(["bank", "shares"])) == "shares", "smart spend: shares win once the bank is full")
	_eco14_setup(game)
	_check(_ss_first(game, 0.5, _ss_allow(["prop", "shares"])) == "prop", "smart spend: property (about two days) beats shares")
	_eco14_setup(game)
	var first_p: Array = game.spend_smart(1.0, _ss_allow(["prop"]))
	var want_p := -1
	for i in range(game.property_count()):
		if want_p < 0 or game.prop_price(i) / game.rent_quote(i) < game.prop_price(want_p) / game.rent_quote(want_p):
			want_p = i
	_check(not first_p.is_empty() and String(first_p[0]["id"]) == str(want_p), "smart spend: the property with the quickest payback comes first")
	# Shares: the best yield the game pays now (dividends after bonuses and caps).
	_eco14_setup(game)
	var sh_best := ""
	var sh_y := -1.0
	for st in Data.STOCKS:
		if game.dividend_rate_day(st[0]) > sh_y:
			sh_y = game.dividend_rate_day(st[0])
			sh_best = st[0]
	game.spend_smart(0.001, _ss_allow(["shares"]))
	# Once the best is at the dividend cap, the last sliver (an hour of income
	# at most) may go to the next best: the best still gets nearly all of it.
	var sh_all := 0.0
	for k in game.shares:
		sh_all += float(game.shares[k]["cost"])
	var sh_top: float = float(game.shares[sh_best]["cost"]) if game.shares.has(sh_best) else 0.0
	_check(sh_top > 0.0 and sh_all - sh_top <= maxf(1.0, game.income_per_hour) * 1.01, "smart spend: shares go to the best yield (%s, %s of %s)" % [sh_best, game.money_short(sh_top), game.money_short(sh_all)])

	# Share of cash: a quarter, half and all.
	for f in [0.25, 0.5, 1.0]:
		_eco14_setup(game)
		var cs: float = game.cash
		var got: Array = game.spend_smart(f, _ss_allow(game.SMART_KINDS))
		var spent := 0.0
		for g in got:
			spent += float(g["spent"])
		_check(not got.is_empty() and game.cash >= cs * (1.0 - f) - 0.01 and game.cash >= 0.0 and absf(spent - (cs - game.cash)) < cs * 1e-9 + 0.01,
			"smart spend: %d%% spends at most that share, and the list adds up to what left cash (%s of %s)" % [int(f * 100.0), game.money_short(cs - game.cash), game.money_short(cs)])

	# Caps: never past the lock cap, the full-rate line or the term cap.
	_eco14_setup(game)
	game.spend_smart(1.0, _ss_allow(["crypto", "bank"]))
	_check(game.stake_room_left() < game.cap_income() * Data.STAKE_CAP * 0.001 + 1.0 and game.staking_per_hour() <= game.cap_income() * Data.STAKE_CAP * 1.0001 + 1.0,
		"smart spend: locks fill the lock cap and stop there")
	_check(game.savings() <= game._savings_cap_h() / Data.BANK_RATE_H * 1.0001 + 1.0 and game.terms_total() <= game.term_cap() + 1.0, "smart spend: savings stop at the full-rate line, terms at the term cap")
	var cs2: float = game.cash
	_check(game.spend_smart(1.0, _ss_allow(["crypto", "bank"])).is_empty() and game.cash == cs2, "smart spend: a second press past every cap buys nothing")
	_eco14_setup(game)
	game.spend_smart(1.0, _ss_allow(["shares"]))
	_check(game.dividend_cap_scale() > 0.94, "smart spend: shares stop at the dividend cap (%.2f paid)" % game.dividend_cap_scale())
	# Crypto locks only what it bought.
	_eco14_setup(game)
	game.buy_asset("coin", "PEPE", 1000.0)
	var pq: float = game.holding(game.coins, "PEPE")
	game.spend_smart(0.001, _ss_allow(["crypto"]))
	_check(absf(game.holding(game.coins, "PEPE") - pq) < pq * 1e-6 and game.staked("PEPE") > 0.0, "smart spend: it locks the coins it buys, never ones you held")

	# The loan rule: never banks while you owe; never borrows, sells or repays.
	_eco14_setup(game)
	game.take_loan(game.loan_limit())
	var ow: float = game.loan_owed()
	var sv: float = game.savings()
	game.spend_smart(1.0, _ss_allow(["bank"]))
	_check(game.loan().is_empty() or (game.savings() == sv and game.terms().is_empty() and game.loan_owed() <= ow), "smart spend: never deposits or locks a term while you owe the bank (paid off first, then it may)")
	_check(game.loan().is_empty() or game.loan_owed() < ow, "1.11.x smart spend: with only the bank on, spare cash pays the loan early")
	_eco14_setup(game)
	game.buy_asset("share", "NRV", 1.0e6)
	var nq: float = game.holding(game.shares, "NRV")
	game.spend_smart(1.0, _ss_allow(game.SMART_KINDS))
	_check(game.holding(game.shares, "NRV") >= nq and game.loan().is_empty(), "smart spend: never sells and never borrows")

	# Nothing worth buying.
	_eco14_setup(game)
	_check(game.spend_smart(1.0, _ss_allow([])).is_empty(), "smart spend: every switch off buys nothing")
	game.cash = 0.5
	_check(game.spend_smart(1.0, _ss_allow(game.SMART_KINDS)).is_empty(), "smart spend: under £1 buys nothing")
	game.cash = -5000.0
	_check(game.spend_smart(1.0, _ss_allow(game.SMART_KINDS)).is_empty() and game.cash == -5000.0, "smart spend: cash in the minus buys nothing")

	# The button: the saved settings, and a toast from what was really bought.
	_eco14_setup(game)
	game.set_smart_spend({"biz": true, "shares": true, "crypto": false, "bank": false, "prop": false, "frac": 0.25})
	var cb: float = game.cash
	var gb: Array = game.spend_smart_now()
	var line: String = game.smart_summary(gb)
	_check(game.cash >= cb * 0.75 - 0.01 and line.begins_with("Spent %s: " % game.money_short(cb - game.cash)), "smart spend: the button spends the saved share; the toast says what left cash (%s)" % line)
	var ids := {}
	for g in gb:
		if String(g["kind"]) == "biz":
			ids[String(g["id"])] = true
	_check(ids.is_empty() or line.contains("%d compan" % ids.size()), "smart spend: the toast counts the companies bought for")
	_check(game.smart_summary([{"spent": 4.2e6, "kind": "biz", "id": "a"}, {"spent": 1.0, "kind": "biz", "id": "b"}, {"spent": 1.0, "kind": "biz", "id": "c"}, {"spent": 1.0, "kind": "shares", "id": ""}]).ends_with(": 3 companies, shares"),
		"smart spend: toast reads \"Spent £4.2M: 3 companies, shares\"")

	# Exploits: buying then selling loses the spread; nothing comes back free.
	_eco14_setup(game)
	var ce: float = game.cash
	game.spend_smart(0.01, _ss_allow(["shares"]))
	for sym in game.shares.keys():
		game.sell_asset("share", sym, 1.0)
	_check(game.cash < ce, "smart spend: buying shares and selling at once loses money (%s)" % game.money_short(game.cash - ce))
	# The pacing robot's Spend smart player presses the real button's call
	# (no shortcut of its own), with the settings saved the real way.
	var sim := FileAccess.get_file_as_string("res://tests/pacing_sim.gd")
	_check(sim.contains("g.spend_smart_now()") and sim.contains("g.set_smart_spend(") and sim.count("spend_smart(") == 0 and sim.contains("SIM_SMART"),
		"smart spend: the pacing robot spends through Game.spend_smart_now, like the button")
	# Topping up a 10-day holding just before the hourly payout, then
	# selling the top-up after it: one hour's dividends on it against the
	# 0.5% spread (best case: every sector held, full holding bonus).
	_eco14_setup(game)
	for st in Data.STOCKS:
		game.buy_asset("share", st[0], 2000.0)
		game.shares[st[0]]["held"] = Data.SHARE_HOLD_DAYS * 86400.0
	game.recalc()
	var pt_best := 0.0
	for st in Data.STOCKS:
		var top_up: float = game.holding(game.shares, st[0]) * game.price(st[0]) * 0.01
		var hour_pay: float = game._div_if(st[0], top_up) - game.dividends_per_hour()
		pt_best = maxf(pt_best, hour_pay / top_up)
	_check(pt_best < Data.SELL_SPREAD, "smart spend: a top-up just before the payout earns less in an hour than selling it costs (best %.2f%% against %.2f%%)" % [pt_best * 100.0, Data.SELL_SPREAD * 100.0])
	# A rebirth keeps the settings.
	_eco14_setup(game)
	game.set_smart_spend({"biz": true, "crypto": true, "frac": 1.0})
	game.cash = 1.0e13
	_check(game.can_rebirth() and game.do_rebirth() > 0 and game.smart_spend_set() and bool(game.smart_spend["crypto"]) and float(game.smart_spend["frac"]) == 1.0,
		"smart spend: a rebirth keeps the settings")
	_new_game(game, true)
	_check(not game.smart_spend_set(), "smart spend: a reset asks again")
	# The bank is never spent by itself (owner's rule): at £0 cash with money
	# in savings, Spend smart buys nothing and savings stay as they are.
	_new_game(game, true)
	game.sim_time = 5000.0
	game.cash = 2.0e6
	game.open_business("shop", "Sam's Shop")
	game.buy_units("shop", 3)
	game.set_auto_deposit(true)
	game.cash = 0.0
	game.bank["saved"] = 5.0e5
	_check(game.smart_spendable() == 0.0, "smart spend: savings never count as spendable")
	var got_ad: Array = game.spend_smart(1.0, {"biz": true, "bank": true, "frac": 1.0, "set": true})
	_check(got_ad.is_empty() and game.cash == 0.0 and absf(game.savings() - 5.0e5) < 0.01, "smart spend: at £0 cash it buys nothing and leaves the bank alone")
	game.cash = 1.0e5
	var s_before: float = game.savings()
	got_ad = game.spend_smart(1.0, {"biz": true, "frac": 1.0, "set": true})
	_check(game.savings() >= s_before - 0.01 and game.cash >= 0.0, "smart spend: with cash it spends only cash, never savings")
	game.set_auto_deposit(false)
	_new_game(game, true)
	game.sim_time = -1.0


func _autodep(game) -> void:
	## Auto deposit (1.4.x): every pound earned goes straight into savings,
	## never through cash; cash already held stays. To cash instead while you
	## owe, during a casino round, while cash is in the minus, and past the
	## full-rate line (the rest of a part fit). It never pays anything itself.
	game.restore_guard = false
	_eco14_setup(game)
	_check(not game.auto_deposit, "auto deposit: off by default")
	var r20: Dictionary = game.to_dict()
	r20.erase("auto_deposit")
	r20["version"] = 23
	var mg: Dictionary = game._migrate(r20)
	_check(game.SAVE_VERSION >= 24 and int(mg["version"]) == game.SAVE_VERSION and mg.has("auto_deposit") and not bool(mg["auto_deposit"]), "auto deposit: a v23 save migrates on with it off")
	_check(not game.banking(), "auto deposit: off, nothing is banked")
	# Company income each tick: into savings; cash stays still.
	game.cash = 1000.0
	game.set_auto_deposit(true)
	_check(game.banking(), "auto deposit: on, earnings go to the bank")
	var s0: float = game.savings()
	var e0: float = game.total_earned
	var i0: float = float(game.counters.get("interest_earned", 0.0))
	for i in 10:
		game.advance(1.0)
	var inc: float = game.total_earned - e0
	var gained: float = game.savings() - s0 - (float(game.counters.get("interest_earned", 0.0)) - i0)
	_check(inc > 0.0 and game.cash == 1000.0 and absf(gained - inc) <= inc * 1e-9 + 1e-6, "auto deposit: income lands in savings, cash stays at %s (%s in)" % [game.money_short(game.cash), game.money_short(inc)])
	_check(absf(float(game.auto_deposit_status()["moved"]) - inc) <= inc * 1e-9 + 1e-6, "auto deposit: counts what it banked")
	# A tap, a golden sun's cash, a claimed reward, the wheel: banked too.
	var s1: float = game.savings()
	var tv: float = game.tap()
	_check(tv > 0.0 and game.cash == 1000.0 and absf(game.savings() - s1 - tv) < 1e-6 and absf(game.last_banked - tv) < 1e-6, "auto deposit: a tap goes to the bank (%s)" % game.money_short(tv))
	s1 = game.savings()
	game._pay(500.0)
	_check(game.cash == 1000.0 and absf(game.savings() - s1 - 500.0) < 1e-6, "auto deposit: a golden sun or deal's pay goes to the bank")
	game.add_reward("autodep_test", "goal", "Test", 700.0)
	s1 = game.savings()
	var got: float = game.claim("autodep_test")
	_check(got == 700.0 and game.cash == 1000.0 and absf(game.savings() - s1 - 700.0) < 1e-6, "auto deposit: a claimed goal reward goes to the bank")
	# Dividends: banked, unless reinvested (then cash, which buys the shares).
	s1 = game.savings()
	game._earn(300.0)
	_check(game.cash == 1000.0 and absf(game.savings() - s1 - 300.0) < 1e-6, "auto deposit: dividends go to the bank")
	game._earn(300.0, true)
	_check(game.cash == 1300.0, "auto deposit: reinvested dividends stay in cash, to buy shares")
	game.cash = 1000.0
	# Money that is not earned stays as it is: a sale, a withdrawal.
	s1 = game.savings()
	game.withdraw(100.0)
	_check(game.cash == 1100.0 and absf(game.savings() - (s1 - 100.0)) < 1e-6, "auto deposit: a withdrawal lands in cash")
	game.cash = 1000.0
	# Past the full-rate line every pound still goes in (it earns no more
	# interest there, so nothing is gained): taps never "sometimes" skip it.
	var full: float = float(game.savings_rate_now()["full_rate_up_to"])
	game.bank["saved"] = full - 100.0
	game._earn(1000.0)
	_check(absf(game.savings() - (full + 900.0)) <= full * 1e-9 + 1e-6 and absf(game.cash - 1000.0) < 1e-6, "auto deposit: past the full-rate line, it all still goes to the bank")
	_check(game.banking() and String(game.auto_deposit_status()["why"]) == "", "auto deposit: full savings keep banking")
	var ph0: float = game.savings_per_hour()
	game._earn(1000.0)
	_check(absf(game.cash - 1000.0) < 1e-6 and absf(game.savings_per_hour() - ph0) <= ph0 * 1e-9 + 1e-9, "auto deposit: money past the line earns no extra interest")
	# Never while you owe: borrow or save, never both.
	game.withdraw(game.savings())
	game.cash = 0.0
	game.recalc()
	_check(game.take_loan(game.loan_limit()), "auto deposit: a loan can be taken with it on")
	var c_l: float = game.cash
	game._earn(1000.0)
	_check(absf(game.cash - c_l - 1000.0) < 1e-6 and game.savings() == 0.0 and String(game.auto_deposit_status()["why"]) == "Paused: you owe the bank", "auto deposit: while you owe, earnings go to cash")
	game.cash = 1.0e13
	game.repay_loan()
	s1 = game.savings()
	game._earn(1000.0)
	_check(absf(game.savings() - s1 - 1000.0) < 1e-6, "auto deposit: banks again once the loan is paid off")
	# The minus is paid off first.
	game.cash = -500.0
	s1 = game.savings()
	game._earn(800.0)
	_check(game.cash == 0.0 and absf(game.savings() - s1 - 300.0) < 1e-6, "auto deposit: earnings pay off the minus first, the rest is banked")
	# Never during a casino round.
	game.cash = 1000.0
	game.ui["crash_round"] = {"stake": 100.0}
	s1 = game.savings()
	game._earn(1000.0)
	_check(game.casino_round_live() and game.cash == 2000.0 and game.savings() == s1 and String(game.auto_deposit_status()["why"]) == "Paused: casino round", "auto deposit: during a casino round, earnings go to cash")
	game.ui.erase("crash_round")
	game.ui["tower_round"] = {"over": true}
	_check(not game.casino_round_live(), "auto deposit: a finished Tower round doesn't count")
	game.ui.erase("tower_round")
	# Interest comes only from time in savings: an hour's income banked in
	# one step earns nothing for that hour.
	game.withdraw(game.savings())
	game.cash = 0.0
	var i1: float = float(game.counters.get("interest_earned", 0.0))
	game.advance(3600.0)
	_check(game.savings() > 0.0 and float(game.counters.get("interest_earned", 0.0)) == i1, "auto deposit: a step's income earns no interest for that step (%s in)" % game.money_short(game.savings()))
	game.advance(3600.0)
	_check(float(game.counters.get("interest_earned", 0.0)) > i1, "auto deposit: then it earns, like a deposit by hand")
	# Same money as before: the same income with it on or off pays the same
	# (cash + savings, less interest), and the on run's interest is what a
	# hand deposit at the same moments would earn.
	var runs := []
	for on in [false, true]:
		seed(11)
		_eco14_setup(game)
		game._tap_rng.seed = 11   # crits the same in both runs
		game.cash = 0.0
		game.set_auto_deposit(on)
		var ib: float = float(game.counters.get("interest_earned", 0.0))
		var hand := 0.0   # interest a hand deposit after each step earns (off run)
		for k in 120:
			game.advance(60.0)
			game.tap()
			if not on:
				var held: float = game.cash
				game.deposit(held)   # the off run deposits by hand after every step
		hand = float(game.counters.get("interest_earned", 0.0)) - ib
		runs.append([game.cash + game.savings() - hand, hand, game.total_earned])
	_check(absf(float(runs[0][0]) - float(runs[1][0])) <= float(runs[0][0]) * 1e-9 and absf(float(runs[0][2]) - float(runs[1][2])) <= float(runs[0][2]) * 1e-9, "auto deposit: pays exactly the same total as before (%s)" % game.money_short(float(runs[1][0])))
	_check(absf(float(runs[0][1]) - float(runs[1][1])) <= float(runs[0][1]) * 1e-6 + 1e-6, "auto deposit: interest is what a hand deposit earns (%s and %s)" % [game.money_short(float(runs[0][1])), game.money_short(float(runs[1][1]))])
	# A deposit and withdraw loop pays nothing: moving money is free and earns
	# only by time in savings.
	var nw0: float = game.net_worth()
	var int0: float = float(game.counters.get("interest_earned", 0.0))
	for i in 50:
		game.withdraw(game.savings())
		game.deposit(game.cash)
	_check(absf(game.net_worth() - nw0) <= nw0 * 1e-9 and float(game.counters.get("interest_earned", 0.0)) == int0, "auto deposit: a withdraw and re-deposit loop gains nothing")
	# Time away: the same pay with it on or off, banked when on; the cash
	# stays; the interest is only on what was saved before.
	var away := []
	for on in [false, true]:
		seed(7)
		_eco14_setup(game)
		game.demand_hold = true   # hours away: demand would move under it
		game.set_auto_deposit(on)
		game.withdraw(game.savings())
		game.deposit(5.0e5)   # some savings already in, so interest is paid while away
		game.cash = 0.0
		var s_in: float = game.savings()
		var ia: float = float(game.counters.get("interest_earned", 0.0))
		game.sim_time += 5.0 * 3600.0
		game.apply_offline(5.0 * 3600.0)
		away.append([game.away_earned, float(game.counters.get("interest_earned", 0.0)) - ia, game.cash + game.savings(), game.savings() - s_in - (float(game.counters.get("interest_earned", 0.0)) - ia), game.cash, float(game.away_parts.get("banked", 0.0))])
	_check(absf(float(away[0][0]) - float(away[1][0])) <= float(away[0][0]) * 1e-6 and absf(float(away[0][1]) - float(away[1][1])) < 0.01 and float(away[1][1]) > 0.0 and absf(float(away[0][2]) - float(away[1][2])) <= float(away[0][2]) * 1e-6, "auto deposit: time away pays the same with it on or off (%s, interest %s)" % [game.money_short(float(away[1][0])), game.money_short(float(away[1][1]))])
	_check(absf(float(away[0][3])) < 0.01 and float(away[1][4]) <= 0.01 and absf(float(away[1][3]) - float(away[1][0])) <= float(away[1][0]) * 1e-6 and absf(float(away[1][5]) - float(away[1][0])) <= float(away[1][0]) * 1e-6, "auto deposit: away pay goes to the bank, cash stays (%s)" % game.money_short(float(away[1][3])))
	var ep: GDScript = load("res://scripts/earn_page.gd")   # loaded here: the page needs the autoloads to compile
	_check(game.away_unseen and String(ep.away_body(float(away[1][0]), float(away[1][5]))).ends_with("in your bank") and String(ep.away_body(1000.0, 0.0)).ends_with("in your cash"), "auto deposit: the Away card says where the pay went")
	# A backup code carries the switch.
	game.set_auto_deposit(true)
	var code: String = game.backup_code()
	var gk := str(int(game.started_at))
	_new_game(game, true)
	for sfx in ["", "!", "t"]:
		game._guard.erase(gk + sfx)
	_check(not game.auto_deposit and game.restore_code(code) and game.auto_deposit, "auto deposit: a backup code round-trips the switch")
	# Rebirth keeps the setting and empties the bank, as before.
	game.cash = 1.0e13
	game._earn(1.0e6)
	var sv: float = game.savings()
	_check(sv > 0.0 and game.can_rebirth() and game.do_rebirth() > 0, "auto deposit: rebirth with savings in the bank (%s saved)" % game.money_short(sv))
	_check(game.auto_deposit and game.savings() == 0.0, "auto deposit: rebirth keeps the switch and empties savings")
	_new_game(game, true)
	_check(not game.auto_deposit, "auto deposit: a reset turns it off")
	game.sim_time = -1.0


func _eco14(game) -> void:
	## 1.4 economy: the bank, shares, property and crypto are worth using, with
	## no loops: borrow or save, days kept count only paid time, flipping loses.
	game.restore_guard = false
	_eco14_setup(game)
	var day := 86400.0
	# --- Bank: borrow or save, never both.
	game.deposit(1.0e9)
	var lim: float = game.loan_limit()
	game.cash = 0.0
	var lim_tot: float = game.loan_total(lim)   # R2: before the loan (the next one costs more)
	_check(game.loan_block_reason() == "" and game.take_loan(lim), "1.4 bank: a loan can be taken with savings in the bank")
	var sv0: float = game.savings()
	game._bank_tick(3600.0)
	_check(game.savings() == sv0 and game.savings_per_hour() == 0.0 and bool(game.savings_rate_now()["paused"]), "1.4 bank: savings earn nothing while you owe (no borrow-to-save loop)")
	game.cash = 1.0e9
	game.deposit(5.0e8)
	game._bank_tick(3600.0)
	_check(game.savings() == sv0 + 5.0e8, "1.4 bank: cash put in while you owe earns nothing either")
	_check(not game.open_term(1, 1000.0), "1.4 bank: no fixed term while you owe")
	_check(lim_tot > lim and absf(game.loan_left_total() - lim_tot) < 1.0, "1.4 bank: repaying costs more than you borrowed (%s for %s)" % [game.money_short(game.loan_total(lim)), game.money_short(lim)])
	game.cash = 1.0e12
	game.repay_loan()
	game._bank_tick(3600.0)
	_check(game.savings() > sv0 + 5.0e8, "1.4 bank: savings earn again once the loan is paid")
	var proj: Array = game.savings_projection(game.savings(), 2)
	game._bank_tick(3600.0)
	game._bank_tick(3600.0)
	_check(proj.size() == 3 and absf(float(proj[2]) - game.savings()) < 0.01, "1.4 pages: the savings projection is what two hours pay (%s)" % game.money_short(float(proj[2])))
	game.counters["loan_heat"] = 0.0   # R2: the loans above made the next dearer; start plain
	var lq: Dictionary = game.loan_quote(1000.0)
	_check(int(lq["count"]) == game.loan_payments() and absf(float(lq["total"]) - 1200.0) < 1e-6 and absf(float(lq["total"]) - game.loan_total(1000.0)) < 1e-9 and absf(float(lq["interest"]) - 200.0) < 1e-6, "1.4 pages: a loan quote adds up")
	game.open_term(1, 1000.0)
	_check(game.loan_block_reason() != "" and not game.take_loan(1000.0), "1.4 bank: no loan while a fixed term runs (no lock-then-borrow loop)")
	game.break_term(0)
	_check(game.loan_block_reason() == "", "1.4 bank: a loan is possible again once the term ends")
	# A loan's payback figure is honest: what it buys really earns it back no
	# sooner than the figure says (prices rise as you buy, so a little later).
	game.withdraw(game.savings())
	game.cash = 0.0
	game.recalc()
	var amt: float = game.loan_limit()
	var promise_h: float = game.loan_payback_days(amt) * 24.0
	var bt: int = game.loan_best_term(amt)
	var ut: int = bt if bt >= 0 else Data.LOAN_TERM_DEFAULT
	_check(promise_h < INF and promise_h >= game.best_buy_payback_h() * game.loan_total(amt, ut) / amt - 1e-6 and game.loan_worth_it(amt) == (promise_h <= game.loan_length_h(ut)), "1.4 bank: loan payback is what you repay over what the loan's buys earn, never quicker than the best buy alone (%.1f h)" % promise_h)
	var wi: Dictionary = game.worth_it()
	var best_ph := INF   # 1.12.x: with leases the quickest unowned property may be any of them
	for pq in range(game.property_count()):
		if not game.prop_owned(pq):
			best_ph = minf(best_ph, game.prop_payback_h(pq))
	_check(float(wi["best_buy_h"]) == game.best_buy_payback_h() and absf(float(wi["loan_h"]) - promise_h) < 1e-6 and absf(float(wi["savings_h"]) - 1.0 / Data.BANK_RATE_H) < 1e-6 and absf(float(wi["property_h"]) - best_ph) < best_ph * 1e-9 and game.prop_price(7) / (game.rent_quote(7) - game.prop_lease()) < game.prop_price(6) / (game.rent_quote(6) - game.prop_lease()) * 0.8 and float((wi["term_h"] as Dictionary)[7]) < float(wi["savings_h"]), "1.4: the worth-it table reads the game's own figures (best buy %.0f h, savings %.0f h, 7-day term %.0f h)" % [float(wi["best_buy_h"]), float(wi["savings_h"]), float((wi["term_h"] as Dictionary)[7])])
	var inc0: float = game.income_per_hour
	game.take_loan(amt, ut)
	game.spend_smart(1.0)
	var gained: float = game.income_per_hour - inc0
	var real_h: float = game.loan_total(amt, ut) / maxf(1e-9, gained)
	# (Unit milestones can make it a little quicker than the figure, never much.)
	_check(gained > 0.0 and real_h >= promise_h * 0.8 and real_h <= promise_h * 2.0, "1.4 bank: spent on companies, the loan pays back in %.1f h (figure %.1f h)" % [real_h, promise_h])
	game.repay_loan()
	# --- Shares: days kept, blended on a new buy; counted from paid time only.
	_eco14_setup(game)
	game.buy_asset("share", "NRV", 1.0e6)
	var base_r: float = game._div_base("NRV")
	_check(game.share_held_days("NRV") == 0.0 and absf(game.dividend_rate("NRV") - base_r) < base_r * 1e-9, "1.4 shares: a new holding starts at 0 days and the base rate")
	game._accrue(3.0 * day)
	_check(absf(game.share_held_days("NRV") - 3.0) < 1e-6 and absf(game.share_hold_bonus("NRV") - 3.0 * Data.SHARE_HOLD_STEP) < 1e-6, "1.4 shares: 3 days kept, +%d%%" % int(round(game.share_hold_bonus("NRV") * 100.0)))
	_check(absf(game.dividend_rate("NRV") - base_r * (1.0 + game.share_bonus("NRV"))) < base_r * 1e-9 and game.share_bonus("NRV") > 0.0, "1.4 shares: the rate shown includes the holding bonus")
	game._accrue(30.0 * day)
	_check(absf(game.share_held_days("NRV") - Data.SHARE_HOLD_DAYS) < 1e-6, "1.4 shares: days kept stop at %d" % int(Data.SHARE_HOLD_DAYS))
	var q_old: float = game.holding(game.shares, "NRV")
	game.buy_asset("share", "NRV", q_old * game.price("NRV") * 9.0)
	_check(absf(game.share_held_days("NRV") - Data.SHARE_HOLD_DAYS / 10.0) < 0.01, "1.4 shares: 9 times more bought blends the days down to %.2f (old shares can't lend their days)" % game.share_held_days("NRV"))
	game.sell_asset("share", "NRV", 0.5)
	_check(absf(game.share_held_days("NRV") - Data.SHARE_HOLD_DAYS / 10.0) < 0.01, "1.4 shares: selling part keeps the days")
	game.sell_asset("share", "NRV", 1.0)
	game.buy_asset("share", "NRV", 1.0e6)
	_check(game.share_held_days("NRV") == 0.0, "1.4 shares: selling all and buying back starts again at 0 days")
	# Away time and the clock: a week away (or a clock set a week forward)
	# ages a holding by the away cap only.
	var h0: float = game.share_held_days("NRV")
	game.sim_time += 7.0 * day
	game.apply_offline(7.0 * day)
	var aged_h: float = (game.share_held_days("NRV") - h0) * 24.0
	_check(aged_h <= game.offline_cap_h() + 0.01 and aged_h > 0.0, "1.4 shares: a week away ages a holding by the away cap only (%.1f h)" % aged_h)
	# Sector bonus: three sectors of at least 5% each; a penny holding doesn't count.
	game.buy_asset("share", "OSB", 1.0e6)
	game.buy_asset("share", "BWM", 1.0e6)
	game.buy_asset("share", "HCF", 100.0)
	_check(game.share_sectors_held().size() == 3 and absf(game.share_sector_bonus() - 2.0 * Data.SHARE_SECTOR_STEP) < 1e-9, "1.4 shares: 3 sectors held, +%d%% on all (a penny holding doesn't count)" % int(round(game.share_sector_bonus() * 100.0)))
	_check(absf(game.hold_bonus("NRV") + game.portfolio_bonus() - game.share_bonus("NRV")) < 1e-9, "1.4 pages: hold_bonus + portfolio_bonus = the bonus paid")
	var c_d0: float = game.cash
	game.div_reinvest = false
	game.div_hour = int(floor(game.now() / 3600.0)) - 1
	var shown_h: float = 0.0
	for sym in game.shares.keys():
		shown_h += game.holding(game.shares, sym) * game.dividend_rate(sym)
	game._pay_dividends()
	_check(absf(game.cash - c_d0 - shown_h) < maxf(0.001, shown_h * 1e-6), "1.4 shares: an hour pays what the rates with bonuses show (%s)" % game.money_short(shown_h))
	# The bonuses are capped against company income; base dividends never are.
	game.buy_asset("share", "NRV", 5.0e11)
	game._accrue(20.0 * day)
	game.recalc()
	var base_all: float = 0.0
	for sym in game.shares.keys():
		base_all += game.holding(game.shares, sym) * game._div_base(sym)
	var bonus_paid: float = game.dividends_per_hour() - base_all
	var sb_parts: Dictionary = game._share_bonus_parts()
	var bonus_raw: float = 0.0
	for sym in game.shares.keys():
		bonus_raw += game.holding(game.shares, sym) * game._div_base(sym) * (game.share_hold_bonus(sym) + float(sb_parts["sector"]))
	_check(game.share_bonus_capped() and bonus_raw * float(sb_parts["scale"]) <= Data.DIV_BONUS_CAP * game.business_per_hour() * 1.0001, "1.4 shares: bonuses pay at most %d%% of company income (%s of %s)" % [int(Data.DIV_BONUS_CAP * 100.0), game.money_short(bonus_raw * float(sb_parts["scale"])), game.money_short(game.business_per_hour())])
	_check(game.dividends_capped() and game.dividends_per_hour() <= maxf(Data.DIV_CAP_FLOOR, Data.DIV_CAP * game.business_per_hour()) * 1.0001 and game.dividends_per_hour() > 0.0, "1.4 fix: all dividends pay at most %d%% of company income (%s)" % [int(Data.DIV_CAP * 100.0), game.money_short(game.dividends_per_hour())])
	# A backup restore keeps the days as they were (no gain, no loss).
	var hd: float = game.share_held_days("NRV")
	_check(game.restore_code(game.backup_code()) and absf(game.share_held_days("NRV") - hd) < 1e-6, "1.4 shares: a backup restore keeps the days kept")
	# --- Property: rent and value grow with days owned; flipping never pays.
	_eco14_setup(game)
	var pi := 10
	game.buy_property(pi)
	var r0: float = game.prop_rent(pi)
	var v0: float = game.prop_value(pi)
	_check(absf(r0 - game.rent_quote(pi)) < r0 * 1e-9 and game.property_rent_growth(pi) == 0.0, "1.4 property: a new property pays the quoted rent")
	var pvg: float = game.props_value_growth()
	var pv0: float = game.props_value()
	game._accrue(3600.0)
	_check(pvg > 0.0 and absf(game.props_value() - pv0 - pvg) < pvg * 1e-6 and game.prop_tenant_text(pi) != "", "1.4 pages: property value grows %s an hour, as shown" % game.money_short(pvg))
	game._accrue(10.0 * day - 3600.0)
	var ls: float = game.prop_lease()   # 1.12.x: the lease part doesn't grow with the days
	_check(absf(game.prop_rent(pi) - ls - (r0 - ls) * (1.0 + 10.0 * Data.PROP_RENT_GROW)) < r0 * 1e-6 and absf(game.prop_value(pi) - v0 * (1.0 + 10.0 * Data.PROP_VALUE_GROW)) < v0 * 1e-6, "1.4 property: 10 days owned, rent +%d%%, value +%d%%" % [int(round(game.property_rent_growth(pi) * 100.0)), int(round(game.property_value_growth(pi) * 100.0))])
	game._accrue(100.0 * day)
	var r_full: float = game.prop_rent(pi)
	_check(absf(game.property_rent_growth(pi) - Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS) < 1e-9 and absf(game.property_rent_full(pi) - r_full) < r_full * 1e-9, "1.4 property: growth stops at +%d%%" % int(round(Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS * 100.0)))
	_check(is_equal_approx(game.sell_property_value(pi), game.prop_value(pi) * (1.0 - Data.SELL_TAX)), "1.4 property: the sale price includes the grown value, less tax")
	# Flip at full growth: the cash it frees is less than the rent lost while
	# a bought-back property grows again (read from the game's own rent).
	var flip_gain: float = game.sell_property_value(pi) - game.prop_price(pi)
	var lost := 0.0
	for d in int(Data.PROP_GROW_DAYS):
		game.props[str(pi)]["held"] = float(d) * day
		lost += (r_full - game.prop_rent(pi)) * 24.0
	game.props[str(pi)]["held"] = Data.PROP_GROW_DAYS * day
	_check(flip_gain < lost * 0.2, "1.4 property: flipping frees %s but loses %s of rent while it grows back" % [game.money_short(flip_gain), game.money_short(lost)])
	game.sell_property(pi)
	game.buy_property(pi)
	_check(game.prop_held_days(pi) == 0.0 and absf(game.prop_rent(pi) - r0) < r0 * 1e-9, "1.4 property: bought back, it starts again from the quoted rent")
	game.sim_time += 30.0 * day
	game.apply_offline(30.0 * day)
	_check(game.prop_held_days(pi) * 24.0 <= game.offline_cap_h() + 0.01, "1.4 property: a month away (or a clock set forward) ages it by the away cap only")
	# --- Crypto: locks capped at a share of base income; miner payback is the game's.
	_eco14_setup(game)
	game.buy_asset("coin", "PEPE", 1.0e11)
	game.stake("PEPE", 1.0)
	_check(game.staking_per_hour() <= Data.STAKE_CAP * maxf(game.cap_income(), 200.0) * 1.0001 and game.stake_room_left() < 1.0 and game.cap_income() <= game.base_income() * (1.0 + 1e-9), "1.4 crypto: all locks pay at most %d%% of company income and rent (never of dividends)" % int(Data.STAKE_CAP * 100.0))
	_check(not game.unstake("PEPE") and game.stake_left("PEPE") > 23.0 * 3600.0, "1.4 crypto: locked coins stay locked for a day")
	var stk0: float = game.staking_per_hour()
	game.ibost_until = game.now() + 3600.0
	game.recalc()
	var stk_b: float = game.staking_per_hour()
	game.ibost_until = 0.0
	game.recalc()
	_check(absf(stk_b - stk0) < stk0 * 1e-6, "1.4 crypto: the x2 income boost doesn't double what locks may earn (no timing trick)")
	_check(game.coin_day_swing("PEPE") > game.coin_day_swing("BTC") * 3.0 and game.stake_rate("PEPE") > game.stake_rate("BTC") * 3.0, "1.4 crypto: riskier coins swing more and pay more (PEPE %.0f%% a day, BTC %.0f%%)" % [game.coin_day_swing("PEPE"), game.coin_day_swing("BTC")])
	game.set_mine_target("BTC")
	_check(absf(game.miner_payback_h() - game.rig_price() / game.miner_gain()) < 1e-6 and game.miner_payback_h() < 48.0, "1.4 crypto: the first miner pays back in %.0f h" % game.miner_payback_h())
	# --- Saves: a v22 save loads with 0 days kept and the same value.
	_eco14_setup(game)
	game.buy_asset("share", "NRV", 1.0e6)
	game.buy_property(3)
	game._accrue(5.0 * day)
	var old: Dictionary = JSON.parse_string(game.save_json())
	old["version"] = 22
	for k in ["shares", "props"]:
		for id in (old[k] as Dictionary).keys():
			(old[k][id] as Dictionary).erase("held")
	var mig: Dictionary = game._migrate(old)
	_check(int(mig["version"]) == game.SAVE_VERSION and float(mig["shares"]["NRV"]["held"]) == 0.0 and float(mig["props"]["3"]["held"]) == 0.0, "1.4 saves: a v22 save gets 0 days kept on what it owns")
	# A loan taken before 1.4 keeps its 5 payments, one every 4 hours.
	var ol: Dictionary = JSON.parse_string(game.save_json())
	ol["version"] = 22
	ol["bank"] = {"saved": 0.0, "loan": {"amount": 1000.0, "payment": 250.0, "left": 5, "next": game.now() + 4.0 * 3600.0}}
	var olm: Dictionary = game._migrate(ol)
	_check(int(olm["bank"]["loan"]["payments"]) == 5 and float(olm["bank"]["loan"]["every_h"]) == 4.0, "1.4 saves: a running old loan keeps 5 payments, 4 hours apart")
	game.bank = olm["bank"]
	game.cash = 1.0e6
	game.sim_time += 8.0 * 3600.0 + 1.0
	game._bank_tick(0.0)
	_check(int(game.loan()["left"]) == 3 and game.loan_payments() == 5 and game.loan_every_h() == 4.0 and absf(game.loan_owed() - 750.0) < 0.01, "1.4 saves: and its payments still fall due every 4 hours")
	game.bank = {"saved": 0.0, "loan": {}}
	_check(game.loan_payments() == int(game.loan_term(Data.LOAN_TERM_DEFAULT)["payments"]) and game.loan_every_h() == Data.LOAN_EVERY_H, "1.4: a new loan uses today's terms")
	_check(float(olm["bank"]["loan"]["rate_h"]) == 0.0 and absf(float(olm["bank"]["loan"]["owed"]) - 750.0) < 0.01 and float(olm["bank"]["loan"]["fee_min"]) == 0.0, "1.11.x saves: an old loan moves over with no interest of its own: the same 250 a payment (750 left after two)")
	var bad: Dictionary = JSON.parse_string(game.save_json())
	bad["shares"]["NRV"]["held"] = "lots"
	_check(game.save_problem(bad) != "", "1.4 saves: a backup with bad days kept is refused")
	game.shares["NRV"]["held"] = 1.0e30
	_check(game.share_held_days("NRV") == Data.SHARE_HOLD_DAYS, "1.4 saves: an edited huge days kept is read at the limit")
	_new_game(game, true)


func _short_codes(game, long_code: String) -> void:
	## 1.12: short codes (S2, SaveCode). Much shorter than SOL1, the same game
	## back, typos caught, and every old code still reads.
	var short: String = game.short_code()
	_check(short.begins_with("S2") and short.length() * 3 < long_code.length() * 2, "a short code is far shorter (%d vs %d chars, a test game with everything open)" % [short.length(), long_code.length()])
	_check(SaveCode.encode(SaveCode.base()).length() < 80, "a game like the base is a code of a few characters (%d: only the changes are kept)" % SaveCode.encode(SaveCode.base()).length())
	_check(SaveCodeBase.JSON_TEXT.sha256_text() == "760561212e3a39271e268f67c415c119253b91a253669b5757ae156f59877dd4", "the short code's base game never changes (every S2 code needs it)")
	var keep_cash: float = game.cash
	var keep_props: int = game.props_owned()
	game.cash = 1.0
	_check(game.restore_code(short) and absf(game.cash - keep_cash) <= maxf(1.0, keep_cash * 1e-6) and game.props_owned() == keep_props, "a short code restores the game (%.2f/%.2f)" % [game.cash, keep_cash])
	var cash_now: float = game.cash
	var typos := 0
	for i in [3, short.length() / 2, short.length() - 2]:
		var ch := "A" if short[i] != "A" else "B"
		if not game.restore_code(short.left(i) + ch + short.substr(i + 1)) and game.restore_error.contains("typo"):
			typos += 1
	_check(typos == 3 and not game.restore_code(short.left(short.length() - 5)) and game.cash == cash_now, "a mistyped or cut-off short code is refused and changes nothing")
	_check(game.restore_code("  " + short.left(40) + "\n" + short.substr(40) + " "), "spaces and line breaks from a chat app are ignored")
	# Codes made by older and current Sols decode to the same game, always.
	var s2: String = FileAccess.get_file_as_string("res://tests/fixtures/codes/s2_v53.txt")
	var want = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/codes/s2_v53.json"))
	_check(JSON.stringify(JSON.parse_string(JSON.stringify(SaveCode.decode(s2))), "", true) == JSON.stringify(want, "", true), "a saved S2 code (v53) still decodes to the same game")
	# A SOL1 code exactly as older Sols made it (gzip + base64 of the save), built
	# here from the v42 save fixture (a stored one trips R12's key check).
	var v42_text: String = FileAccess.get_file_as_string("res://tests/fixtures/saves/save_v42.json")
	var sol1: String = _code_of(v42_text)
	var v42 = JSON.parse_string(v42_text)
	_check(game.restore_code(sol1) and absf(game.cash - float(v42["cash"])) <= maxf(1.0, float(v42["cash"]) * 1e-3) and game.biz.size() == (v42["biz"] as Dictionary).size(), "an old SOL1 code (v42) still restores")
	_check(game.restore_code(s2) and absf(game.cash - float(want["cash"])) <= maxf(1.0, float(want["cash"]) * 1e-3), "the saved S2 code restores")
	# Charts survive at about 1%; the market stays today's.
	var h: Array = SaveCode._chart_unpack(SaveCode._chart_pack([[600, 1.5e12, 2.0e9], [1200, 1.52e12, 0.0], [1800, -3.0e6, 12.5]]))
	_check(h.size() == 3 and h[2][0] == 1800 and absf(h[1][1] - 1.52e12) < 1.52e10 and h[1][2] == 0.0 and absf(h[2][1] + 3.0e6) < 3.0e4, "the Stats chart packs to about 1%")
	_check(not short.contains("price_hist") and SaveCode.decode(short) != null and not (SaveCode.decode(short) as Dictionary).has("prices"), "a short code carries no market")
	# Move to another device: one box takes a move code, a backup code or a link.
	var lk: String = MoveDevice.link(short)
	_check(MoveDevice.kind(lk) == "backup" and MoveDevice.code_in(lk) == short and MoveDevice.kind(short) == "backup" and MoveDevice.kind(long_code) == "backup"
		and MoveDevice.kind("abcde-12345") == "cloud" and MoveDevice.kind(" ABCDE 12345 ") == "cloud" and MoveDevice.kind("hello") == "" and MoveDevice.kind("") == "",
		"Move: the box tells a move code, a backup code and a link apart")
	_check(lk.begins_with(Data.CLOUD_URL + "/#S2") and not lk.contains("?"), "Move: the link keeps the code after # (never sent to a server)")
	_check(game.restore_code(MoveDevice.code_in("Sol game:\n" + lk + "\n")), "Move: a link pasted with words around it restores")
	game.restore_code(long_code)


func _code_of(json_text: String) -> String:
	## A backup code for raw JSON (tests: damaged codes).
	var raw := json_text.to_utf8_buffer()
	return "SOL1:" + str(raw.size()) + ":" + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))



func _comeback(game) -> void:
	## 1.3.x: rewards calendar, monthly goals, wider daily goals, next step,
	## visit notes and the Away time steps.
	game._tz_bias_min = 0
	_new_game(game, true)
	var day0: float = floor(2.0e9 / 86400.0) * 86400.0 + 10.0 * 3600.0   # 10:00 on some day
	game.sim_time = day0
	game.counters["clock_seen"] = day0
	game.cash = 1.0e6
	game.open_business("shop", "Come Back Shop")
	game.recalc()
	# Calendar: the first open of a day fills one box; the same day fills nothing.
	game._ensure_daily()
	var cs: Dictionary = game.calendar_state()
	_check(int(cs["box"]) == 0 and bool(cs["today"]) and bool(cs["ready"]), "calendar: the first open fills box 1 (%s)" % str(cs))
	var want1: float = maxf(Data.CAL_MIN, game.base_income() * float(Data.CAL_REWARDS[0][0]) / 60.0)
	var shown1: float = float(cs["rewards"][0]["money"])
	var c_cal: float = game.cash
	var got1: float = game.claim_calendar()
	_check(absf(got1 - want1) < 0.01 and absf(shown1 - want1) < 0.01 and absf(game.cash - c_cal - want1) < 0.01, "calendar: box 1 pays what it shows (%s)" % game.money_short(got1))
	_check(game.claim_calendar() == 0.0 and not bool(game.calendar_state()["ready"]), "calendar: a box can't be claimed twice")
	var u_keep: int = int(game.biz["shop"]["units"])
	game.biz["shop"]["units"] = u_keep + 40
	game.recalc()
	var after1: float = float(game.calendar_state()["rewards"][0]["money"])
	_check(absf(after1 - got1) < 0.01 and game.calendar_money(0) > got1 + 0.01, "calendar: a claimed box keeps showing what it paid, as income grows (%s, paid %s, now %s)" % [game.money_short(after1), game.money_short(got1), game.money_short(game.calendar_money(0))])
	game.biz["shop"]["units"] = u_keep
	game.recalc()
	game._ensure_daily()
	_check(game._cal_waiting() == 0 and int(game.calendar["box"]) == 1, "calendar: the same day fills nothing more")
	# Missing three days just waits: the next open fills box 2, not box 1.
	game.sim_time += 4.0 * 86400.0
	game._ensure_daily()
	_check(not game.reward_for("cal:0:1").is_empty() and int(game.calendar_state()["box"]) == 1, "calendar: missed days pause it (box 2 next, never back to 1)")
	_check(game.streak == 1 and game.streak_lost == 0, "the streak is a record only: a missed day reports nothing lost")
	# Clock set back, then forward to a day already filled: nothing more.
	var d_fill: float = game.sim_time
	game.sim_time = d_fill - 2.0 * 86400.0
	game._ensure_daily()
	game.sim_time = d_fill + 3600.0
	game._ensure_daily()
	_check(game._cal_waiting() == 1, "calendar: setting the clock back and forward fills nothing")
	game.claim_calendar()
	# Seven boxes: the Rush box starts a Rush, box 7 counts a full week.
	for i in 5:
		game.sim_time += 86400.0
		game._ensure_daily()
	_check(String(game.reward_for("cal:0:3").get("boost", "")) == "rush", "calendar: box 4 is a Rush")
	game.claim_calendar()
	_check(game.rush_active(), "calendar: claiming the Rush box starts a Rush")
	_check(int(game.calendar["week"]) == 1 and int(game.counters.get("cal_weeks", 0)) == 1 and int(game.calendar["box"]) == 0, "calendar: seven boxes make a full week, then it starts again")
	game.rush_until = 0.0
	game.recalc()
	# Monthly goals: three, one always "Play on 12 days"; paid once, amount fixed.
	# r7: from the 1st, for a list made with the whole month left.
	game.sim_time += game.month_left() + 3600.0
	game._ensure_daily()
	var mg: Array = game.monthly_goals()
	_check(mg.size() == 3 and String(mg[0]["id"]) == "days", "monthly: three goals, the first is days played")
	var mid: String = String(mg[1]["id"])
	var need: float = float(mg[1]["need"])
	game._advance(game.monthly, mid, need, "monthly")
	var mg2: Array = game.monthly_goals()
	var m_amt: float = float(mg2[1]["reward"])
	_check(bool(mg2[1]["done"]) and not bool(mg2[1]["claimed"]) and absf(m_amt - maxf(Data.MONTHLY_REWARD_MIN, game.base_income() * Data.MONTHLY_REWARD_H)) < 0.01, "monthly: a finished goal waits with its reward (%s)" % game.money_short(m_amt))
	game.biz["shop"]["units"] = int(game.biz["shop"]["units"]) + 1
	game.recalc()
	_check(absf(float(game.monthly_goals()[1]["reward"]) - m_amt) < 0.01, "monthly: the reward is fixed when done, even if income grows")
	var c_m: float = game.cash
	_check(absf(game.claim_monthly(1) - m_amt) < 0.01 and absf(game.cash - c_m - m_amt) < 0.01, "monthly: claiming pays what it showed")
	_check(game.claim_monthly(1) == 0.0 and game.claim_monthly(0) == 0.0 and game.claim_monthly(7) == 0.0, "monthly: no paying twice, nothing for unfinished or missing goals")
	var month_now: int = int(game.monthly["month"])
	game.sim_time += 40.0 * 86400.0
	game._ensure_monthly()
	var month_next: int = int(game.monthly["month"])
	game.sim_time -= 40.0 * 86400.0
	game._ensure_monthly()
	_check(month_next == month_now + 1 or month_next == month_now + 2, "monthly: a new month brings new goals")
	_check(int(game.monthly["month"]) == month_next, "monthly: setting the clock back doesn't bring old months back")
	game.sim_time += 40.0 * 86400.0
	# Daily goals pay 1.25 h and only offer what you can do now.
	_check(absf(game.daily_reward() - maxf(Data.DAILY_REWARD_MIN, game.base_income() * Data.DAILY_REWARD_H)) < 0.01, "daily goals pay 1.25 h of income")
	var kinds := {}
	for i in 40:
		game.sim_time += 86400.0
		game._ensure_daily()
		for t in game.daily["tasks"]:
			kinds[String(t["id"])] = true
	_check(not kinds.has("wheel") and not kinds.has("job"), "daily goals: no wheel without the casino, no contract without a company that takes them (%s)" % str(kinds.keys()))
	_check(kinds.size() >= 8, "daily goals: a wider mix (%d kinds seen)" % kinds.size())
	# Next step: the price and wait shown are the real ones.
	game.claim_all()
	game.rush_until = 0.0
	game.recalc()
	game.cash = 0.0
	game.income_per_hour = 1.0e6   # the next buy is minutes away, so not "stuck"
	game._ns_at = -1.0e18
	var ns: Dictionary = game.next_step()
	var real: Array = [game.unit_price("shop"), game.expansion_cost("shop"), float(game.away_steps()["next_price"])]
	for b in game.businesses():
		if not game.biz.has(b["id"]):
			real.append(float(b["cost"]))
			break
	var ok_price := false
	for p in real:
		if absf(float(p) - float(ns["cost"])) < 0.01:
			ok_price = true
	_check(String(ns["kind"]) == "wait" and ok_price, "next step: with no cash it names a real price (%s, %s)" % [ns["text"], game.money_short(float(ns["cost"]))])
	if String(ns["kind"]) == "wait":
		_check(absf(float(ns["wait_s"]) - float(ns["cost"]) / game.income_per_hour * 3600.0) < 1.0, "next step: the wait is the price over income")
		game.cash = float(ns["cost"])
		game._ns_at = -1.0e18
		var ns2: Dictionary = game.next_step()
		_check(String(ns2["kind"]) == "ready" and String(ns2["text"]).contains(game.money_short(float(ns2["cost"]))) and float(ns2["cost"]) <= game.cash, "next step: once affordable it says buy, at the real price (%s)" % ns2["text"])
	game.add_reward("test:1", "goal", "Test", 500.0)
	game._ns_at = -1.0e18
	var ns3: Dictionary = game.next_step()
	_check(String(ns3["kind"]) == "ready" and String(ns3["text"]).begins_with("Collect"), "next step: a waiting reward comes first (%s)" % ns3["text"])
	# A second reward at once (no wait for the cache): Collect shows the
	# same total Claim all pays.
	game.add_reward("test:2", "goal", "Test 2", 700.0)
	var ns4: Dictionary = game.next_step()
	var due := 0.0
	for r in game.rewards:
		due += float(r.get("amount", 0.0))
	_check(String(ns4["text"]) == "Collect " + game.money_short(due), "next step: Collect matches the Claim all total straight away (%s, due %s)" % [ns4["text"], game.money_short(due)])
	game.claim_all()
	# Stuck: the next buy is days away and a company is worn: suggest a service.
	# (Level 1 and a full shop, so even tapping can't reach the next buy soon.)
	game.biz["shop"]["cond"] = 0.6
	game.level = 1
	game.biz["shop"]["units"] = game.capacity("shop")
	game.recalc()
	game.cash = game.service_cost("shop") + 1.0
	game.income_per_hour = 1.0
	game._ns_at = -1.0e18
	var hs: Dictionary = game.next_step()
	_check(String(hs["kind"]) == "hint" and String(hs["text"]).begins_with("Service") and String(hs["target"]) == "shop", "next step: when stuck it suggests a cheap useful step (%s)" % hs["text"])
	game.recalc()
	# Visit notes: kept on the phone, short summary, and they set the stuck time.
	game.visits = []
	for i in 3:
		game._start_visit()
		game.note_screen("business")
		game.sim_time += 120.0
		game._end_visit()
	_check(game.visits.size() == 3 and String(game.visits[0]["exit"]) == "business" and absf(float(game.visits[0]["len"]) - 120.0) < 0.01, "visit notes: length and the page left from")
	_check(absf(game.stuck_after_s() - clampf(120.0 * Data.STUCK_PER_VISIT, Data.STUCK_MIN_S, Data.STUCK_S)) < 0.01, "visit notes: short visits mean help comes sooner (%.0f s)" % game.stuck_after_s())
	var summ: String = game.play_summary()
	_check(summ.contains("business 3") and summ.contains("usually 2 min"), "visit notes: a plain summary (%s)" % summ)
	for i in 40:
		game._start_visit()
		game.sim_time += 5.0
		game._end_visit()
	_check(game.visits.size() == Data.VISITS_KEEP, "visit notes: only the last %d are kept" % Data.VISITS_KEEP)
	# Away time steps: the cap shown is the cap paid, also with a flicked clock.
	game.cash = 1.0e9
	var st0: Dictionary = game.away_steps()
	_check(is_equal_approx(float(st0["hours_now"]), game.offline_cap_h()) and is_equal_approx(float(st0["hours_now"]), Data.OFFLINE_CAP_H), "away time: starts at 8 h")
	var c_a: float = game.cash
	_check(game.buy_away_step() and absf(c_a - game.cash - float(st0["next_price"])) < 0.01 and is_equal_approx(game.offline_cap_h(), float(st0["next_hours"])), "away time: a step costs its price and adds an hour")
	game.buy_away_step()
	game.recalc()
	var cap: float = game.offline_cap_h()
	var inc: float = game.income_per_hour
	var c_off: float = game.cash
	game.apply_offline(48.0 * 3600.0)
	var paid_off: float = (game.cash - c_off) / inc
	_check(paid_off <= cap * 1.05 + 0.05 and paid_off >= cap * 0.9, "away time: two days away pay the cap shown (%.2f h of %.0f h)" % [paid_off, cap])
	var ct0: float = game.sim_time
	game.counters["clock_seen"] = ct0
	var c_fl: float = game.cash
	for flick in 4:
		game._paused_at = game.sim_time
		game.sim_time = ct0 + cap * 3600.0
		game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		game._paused_at = game.sim_time
		game.sim_time = ct0
		game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var fl_h: float = (game.cash - c_fl) / maxf(1.0, game.income_per_hour)
	_check(fl_h < cap + 1.5, "away time: flicking the clock pays at most one cap (%.1f h of %.0f h)" % [fl_h, cap])
	game.away_lv = Data.AWAY_STEP_PRICES.size()
	_check(not game.buy_away_step() and float(game.away_steps()["next_price"]) == 0.0, "away time: no step past the last")
	# The Away card's parts are honest: a loan paid while away doesn't make
	# the earnings look negative (which hid the card and its Claim button).
	game.away_lv = 0
	game.cash = 0.0
	game.recalc()
	game.counters["clock_seen"] = game.sim_time   # (earlier checks ran on the real clock: a loan waits for a clock behind)
	game.take_loan(game.loan_limit())
	game.cash = 0.0
	game.add_reward("test:away", "goal", "Test", 100.0)
	game.away_unseen = false   # a card not looked at adds the next absence to it (r7)
	game.sim_time += 30.0 * 3600.0
	game.apply_offline(30.0 * 3600.0)
	var aws: Dictionary = game.away_summary()
	var parts: Dictionary = aws["parts"]
	_check(float(aws["earned"]) >= 0.0 and float(parts["loan_repaid"]) > 0.0 and absf(float(parts["capped_h"]) - (30.0 - Data.OFFLINE_CAP_H)) < 0.01 and absf(float(parts["cap_h"]) - Data.OFFLINE_CAP_H) < 0.01 and game.away_unseen, "away card: loan payments shown apart, earnings never negative, capped hours and cap given (%s)" % str(parts))
	_check(absf(float(parts["income"]) - (game.income_per_hour - game.dividends_per_hour()) * Data.OFFLINE_CAP_H) < maxf(1.0, game.income_per_hour * 0.05), "away card: income is the capped hours of income")
	var cb: Dictionary = game.claim_breakdown()
	_check(int(cb["goals"]) >= 1 and int(cb["count"]) == game.rewards.size() and float(cb["total"]) >= 100.0, "claim breakdown counts what waits (%s)" % str(cb))
	game.claim_all()
	game.bank["loan"] = {}
	# Saves: the new fields round-trip, damaged ones are refused, old saves move over.
	var sd: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	_check(game.save_problem(sd) == "", "1.3.x: a save with the calendar, monthly goals and visit notes is fine (%s)" % game.save_problem(sd))
	var bad1: Dictionary = sd.duplicate(true)
	bad1["calendar"]["box"] = 9
	var bad2: Dictionary = sd.duplicate(true)
	bad2["away_lv"] = 99
	var bad3: Dictionary = sd.duplicate(true)
	bad3["monthly"]["tasks"] = [{"id": 5}]
	var bad4: Dictionary = sd.duplicate(true)
	bad4["visits"] = ["x"]
	_check(game.save_problem(bad1) != "" and game.save_problem(bad2) != "" and game.save_problem(bad3) != "" and game.save_problem(bad4) != "", "1.3.x: damaged calendar, away steps, monthly goals or visit notes are refused")
	var old: Dictionary = sd.duplicate(true)
	old["version"] = 21
	old.erase("calendar")
	old.erase("monthly")
	old.erase("visits")
	old.erase("away_lv")
	old["upgrades"] = {"away1": true, "away2": true, "tap": true}
	old["streak_day"] = 12345
	var mig: Dictionary = game._migrate(old)
	_check(int(mig["version"]) == game.SAVE_VERSION and int(mig["away_lv"]) == 4 and not (mig["upgrades"] as Dictionary).has("away1") and not (mig["upgrades"] as Dictionary).has("away2") and (mig["upgrades"] as Dictionary).has("tap"), "v22: Overnight crew and Weekend staff become 4 Away time steps (12 h, as before)")
	_check(int(mig["calendar"]["day"]) == 12345 and int(mig["calendar"]["box"]) == 0, "v22: the calendar starts at box 1, today already counted")
	var old1: Dictionary = sd.duplicate(true)
	old1["version"] = 21
	old1["upgrades"] = {"away1": true}
	_check(int(game._migrate(old1)["away_lv"]) == 2, "v22: Overnight crew alone becomes 2 steps (10 h)")
	# Rebirth keeps the calendar, monthly goals and visit notes; Away time resets.
	var cal_keep: Dictionary = game.calendar.duplicate(true)
	var mon_keep: Dictionary = game.monthly.duplicate(true)
	var vis_n: int = game.visits.size()
	game.cash = 2.0e10
	game.recalc()
	var rb_got: int = game.do_rebirth()
	_check(rb_got > 0 and game.calendar == cal_keep and game.monthly == mon_keep and game.visits.size() == vis_n and game.away_lv == 0, "rebirth keeps the calendar, monthly goals and visit notes; Away time resets")
	game._tz_bias_min = int(Time.get_time_zone_from_system().get("bias", 0))


func _decode(code: String) -> Dictionary:
	## A backup code's data, as restore_code reads it (tests: what a code holds).
	var parts := code.substr(5).split(":", false, 1)
	var raw := Marshalls.base64_to_raw(parts[1]).decompress(int(parts[0]), FileAccess.COMPRESSION_GZIP)
	var d = JSON.parse_string(raw.get_string_from_utf8())
	return d if typeof(d) == TYPE_DICTIONARY else {}


func _fixwave(game) -> void:
	## 1.3.x fix wave: backup secrets, trade guard, honest previews and rates,
	## rebirth goals, the term floor, tapping waits, late ladders, hints.
	game.sim_time = -1.0
	game.restore_guard = false
	_new_game(game, true)
	# 1. A backup code holds no casino round in play and no jackpot salt.
	game.grant_node("u_casino")
	game.cash = 1.0e6
	game.buy_chips(5000.0)
	game.ui["tower_round"] = {"layout": [1, 2, 3], "bet": 500.0}
	game.ui["crash_round"] = {"crash": 1.68}
	game.casino["jp_salt"] = 12345.0
	var bd := _decode(game.backup_code())
	_check(not (bd["ui"] as Dictionary).has("tower_round") and not (bd["ui"] as Dictionary).has("crash_round") and not (bd["casino"] as Dictionary).has("jp_salt"), "a backup code leaves out casino rounds in play and the jackpot salt")
	_check(game.ui.has("tower_round") and game.ui.has("crash_round") and int(game.casino["jp_salt"]) == 12345, "making a code leaves the live round and salt alone")
	_check(game.restore_code(game.backup_code()) and int(game.casino.get("jp_salt", 0.0)) != 0 and int(game.casino.get("jp_salt", 0.0)) != 12345 and game.ui.has("tower_round"), "a restore gives a fresh salt and keeps the live round")
	game.ui.erase("tower_round")
	game.ui.erase("crash_round")
	# 1.9.x cheat check: free spins in play (a bonus buy) are never in a code,
	# and a restore keeps the live count: a code made just after a buy can't
	# hand back spins already played (play them, restore, play them again).
	game.ui["slots_free"] = {"theme": "classic", "left": 10, "line": 5.0, "won": 0.0, "cost": 1670.0, "run": game.rebirths()}
	var fcode: String = game.backup_code()
	_check(not (_decode(fcode)["ui"] as Dictionary).has("slots_free") and game.ui.has("slots_free"), "a backup code leaves out free spins in play (and the live ones stay)")
	game.ui.erase("slots_free")   # the spins are played
	var dfree: Dictionary = game.to_dict().duplicate(true)
	(dfree["ui"] as Dictionary)["slots_free"] = {"theme": "classic", "left": 10, "line": 5.0, "won": 0.0, "cost": 1670.0, "run": game.rebirths()}
	_check(game.restore_code(_code_of(JSON.stringify(dfree))) and not game.ui.has("slots_free"), "a copy made mid-feature can't bring the played spins back")
	game.ui["slots_free"] = {"theme": "classic", "left": 3, "line": 5.0, "won": 0.0, "cost": 1670.0, "run": game.rebirths()}
	_check(game.restore_code(fcode) and int((game.ui.get("slots_free", {}) as Dictionary).get("left", 0)) == 3, "a restore keeps the free spins left now")
	game.ui.erase("slots_free")
	_free_spins_r7(game)
	# Only bets of at least 1% of the max bet roll for the jackpot; the salt is never 0.
	game.casino["jp_salt"] = 0.0
	var jn0 := int(game.counters.get("jp_n", 0))
	var tiny: float = game.jackpot_min_bet() * 0.5
	_check(is_equal_approx(game.jackpot_min_bet(), game.jackpot_full_bet() * Data.JP_MIN_FRAC) and Data.JP_MIN_FRAC >= 0.01, "the jackpot's smallest bet is 1% of the max bet")
	_check(game.casino_stake(tiny) and int(game.counters.get("jp_n", 0)) == jn0, "a bet under 1% of the max bet doesn't count towards the jackpot rolls")
	_check(game.casino_stake(game.jackpot_min_bet()) and int(game.counters.get("jp_n", 0)) == jn0 + 1 and int(game.casino.get("jp_salt", 0.0)) != 0, "a 1% bet counts, and the rolls get a secret salt")
	# 2. Restore as undo: a code from before a trade can't come back into this game.
	_new_game(game, true)
	game.restore_guard = true
	game.cash = 1.0e6
	game.save_game()
	var tcode: String = game.backup_code()
	var tk := str(int(game.started_at)) + "t"
	game._guard_load()
	game._guard.erase(tk)
	game.buy_asset("share", "NRV", 1000.0, false)   # the automatic dividend buy isn't a trade
	_check(not game._guard.has(tk), "the dividend reinvest buy doesn't mark a trade")
	_check(game.buy_asset("share", "NRV", 1000.0) and game._guard.has(tk), "buying shares marks a trade")
	_check(not game.restore_code(tcode) and game.restore_error == "Older than your last trade. Use a newer code.", "a code from before a trade is refused (%s)" % game.restore_error)
	game.save_game()
	var tcode2: String = game.backup_code()
	_check(game.restore_code(tcode2), "a code made after the trade still restores")
	for k in ["t", "!", ""]:
		game._guard.erase(str(int(game.started_at)) + k)
	game._guard_write()
	# 1.10 play test: 55 quick Start overs never push an old game's bet mark out.
	var g_keep: Dictionary = game._guard.duplicate()
	game._guard["1000!"] = 5.0   # an old game with a bet
	game._guard["1000"] = 5.0
	for i in 60:
		game._guard[str(2000 + i)] = 1.0   # newer games, no marks
	game._guard_write()
	_check(game._guard.has("1000!") and not game._guard.has("2000"), "the restore guard keeps an old game's bet mark past 50 newer games")
	game._guard = g_keep
	game._guard_write()
	_check(game.mastery_cost(200) > 0 and game.mastery_cost(200) >= game.mastery_cost(90), "a huge Mastery rank never wraps round to free (%d)" % game.mastery_cost(200))
	game.restore_guard = false
	# 3. Miner preview: what the next miner adds is what it really adds.
	_new_game(game, true)
	game.cash = 1.0e9
	game.open_business("shop", "Miner Shop")
	game.biz["shop"]["stage"] = Data.MAX_STAGE   # a big shop, so the mining cap doesn't hide the miners
	game.biz["shop"]["units"] = game.capacity("shop")
	game.recalc()
	var mine_ok: bool = not game.mining_capped()
	var mine_txt := ""
	for mi in 5:
		var pre: float = game.miner_gain()
		var mv0: float = game.mining_value_per_hour()
		game.buy_miner()
		var real_gain: float = game.mining_value_per_hour() - mv0
		if absf(pre - real_gain) > maxf(0.01, real_gain * 1e-6):
			mine_ok = false
		mine_txt += "%.0f/%.0f " % [pre, real_gain]
	_check(mine_ok and game.rigs_total() == 5 and not game.mining_capped(), "miner preview gain = real gain of the next miner (%s)" % mine_txt)
	# 4. After a rebirth: "Earn £X" goals start again from the new income;
	# the day's wheel spin stays used; RBP can't overflow.
	_new_game(game, true)
	game.grant_node("u_casino")
	game.cash = 2.0e10
	game.open_business("shop", "Rebirth Shop")
	game.recalc()
	game.income_per_hour = 1.0e9
	game.weekly = {"week": game._week(), "tasks": [{"id": "earn", "text": "Earn £30B", "goal": 3.0e10, "progress": 1.0e9, "done": false, "money": true}]}
	game.daily = {"day": game._today(), "tasks": [{"id": "earn", "text": "Earn £6B", "goal": 6.0e9, "progress": 0.0, "done": false, "money": true}]}
	game.spin_wheel()
	var wday := int(game.casino.get("wheel_day", -1))
	_check(game.do_rebirth() > 0, "rebirth for the goal checks")
	var wt: Dictionary = game.weekly["tasks"][0]
	var dt: Dictionary = game.daily["tasks"][0]
	var want_w: float = maxf(Data.EARN_GOAL_WEEKLY_MIN, game.income_per_hour * Data.EARN_GOAL_WEEKLY_H)
	_check(absf(float(wt["goal"]) - want_w) < 0.01 and float(wt["progress"]) == 0.0 and String(wt["text"]) == "Earn %s" % game.money_short(want_w), "after a rebirth the weekly Earn goal is set from the new income (%s)" % wt["text"])
	_check(float(dt["goal"]) < 6.0e9 and String(dt["text"]).begins_with("Earn "), "and the daily one too (%s)" % dt["text"])
	_check(wday == game._today() and int(game.casino.get("wheel_day", -1)) == wday and not game.wheel_ready(), "a rebirth keeps the day's wheel spin used (no second spin)")
	_check(game.rbp_for(1.0e300) > 0 and game.rbp_for(INF) > 0 and game.rbp_for(1.0e300) <= int(Data.RBP_MAX) and game.rbp_for(NAN) == 0, "RBP never wraps below zero on a huge net worth (%d)" % game.rbp_for(1.0e300))
	# 5. Tree complete: a rebirth still opens (never a dead end, a6 #2); its
	# points are kept as spare points. Next step doesn't push it.
	game.cash = 1.0e13
	game.recalc()
	_check(game.can_rebirth() and not game.tree_complete(), "can rebirth with £10T and an open tree")
	for n in RebirthTree.nodes():
		if String(n["id"]) != "core":
			game.rebirth["nodes"][String(n["id"])] = true
	game._rb_cache = {}
	game.recalc()
	game._ns_at = -1.0e18
	_check(String(game.next_step()["kind"]) != "rebirth", "next step never says rebirth with the tree complete")
	var tc_free: int = game.rbp_free()
	var tc_pend: int = game.rebirth_pending()
	var tc_runs: int = game.rebirths()
	var tc_got: int = game.do_rebirth() if game.tree_complete() and game.can_rebirth() else 0
	_check(tc_pend > 0 and tc_got == tc_pend and game.rebirths() == tc_runs + 1 and game.rbp_free() == tc_free + tc_pend and game.tree_complete() and game.cash < 1.0e13,
		"with the whole tree owned a rebirth still resets the run and keeps %d spare points" % tc_got)
	# 1.10 B1: Mastery. Spare points buy ranks, each costlier, paid through rb().
	game.rebirth["earned"] = game.rbp_spent() + 10000   # the tree above was filled without paying
	var inc0: float = game.rb("income")
	var free0: int = game.rbp_free()
	var c0: int = game.mastery_cost(0)
	var c1: int = game.mastery_cost(1)
	_check(game.mastery_open() and game.mastery_rank("biz") == 0 and c0 == int(Data.MASTERY_BASE) and c1 > c0, "1.10: Mastery opens with the tree complete; rank 2 costs more (%d, %d)" % [c0, c1])
	_check(game.buy_mastery("biz") and game.mastery_rank("biz") == 1 and game.rbp_free() == free0 - c0 and is_equal_approx(game.rb("income"), inc0) and is_equal_approx(game.mastery_x("income"), 1.0 + float(Data.MASTERY[0][3])), "1.10: a rank is paid in points and adds its stat (income %.2f to %.2f)" % [inc0, game.rb("income")])
	_check(not game.buy_mastery("nope") and game.mastery_rank("nope") == 0, "1.10: an unknown track buys nothing")
	var keep_free: int = game.rbp_free()
	game.rebirth["earned"] = int(game.rebirth["earned"]) - keep_free + c1 - 1
	_check(not game.buy_mastery("biz") and game.mastery_rank("biz") == 1, "1.10: not without the points")
	game.rebirth["earned"] = int(game.rebirth["earned"]) + keep_free - c1 + 1
	var tc_runs2: int = game.rebirths()
	game.cash = game.rebirth_at() * 2.0
	game.recalc()
	game.do_rebirth()
	_check(game.rebirths() == tc_runs2 + 1 and game.mastery_rank("biz") == 1, "1.10: a rebirth keeps Mastery ranks")
	var pr: Array = game.past_runs()
	_check(not pr.is_empty() and int(pr[-1]["n"]) == game.rebirths() and int(pr[-1]["pts"]) > 0 and float(pr[-1]["gain"]) > 0.0 and load("res://scripts/records_page.gd").past_lines()[0][0].begins_with("Run %d" % game.rebirths()), "1.10: Past runs keeps each rebirth, newest first on Records (%s)" % str(pr[-1]))
	var keep_runs = game.rebirth.get("runs")
	game.rebirth["runs"] = [{"n": 1, "days": "x"}, 7, {"n": 2, "days": 1.0, "gain": 5.0, "pts": 3, "tw": 99, "at": 1.0}]
	var cl: Array = game.past_runs()
	_check(cl.size() == 1 and int(cl[0]["tw"]) == Data.RUN_TWISTS.size() - 1, "1.10: damaged past runs are left out or clamped")
	game.rebirth["runs"] = keep_runs
	# 1.10 B4: City events. 3 April: the Harbour Festival week.
	var keep_sim: float = game.sim_time
	game.sim_time = float(Time.get_unix_time_from_datetime_dict({"year": 2027, "month": 4, "day": 3, "hour": 12, "minute": 0, "second": 0}))
	var ev: Dictionary = game.city_event()
	game.city_tick()
	var key := int(ev.get("key", -1))
	_check(String(ev.get("name", "")) == String(Data.CITY_EVENTS[3][0]) and float(ev["left_s"]) > 4.0 * 86400.0 and float(ev["left_s"]) < 5.0 * 86400.0 and game.city_have(0) == 0.0 and not game.city_won(key), "1.10: on 3 April the Harbour Festival runs, 4 days and a bit left, from nothing")
	var goals: Array = ev["goals"]
	for gi in goals.size():
		var m := String(goals[gi][0])
		var need := int(goals[gi][1])
		match m:
			"taps": game.taps += need
			"boosts": game.boosts_used += need
			"expansions": game.counters["expansions"] = float(game.counters.get("expansions", 0)) + need
			_: game.counters[{"suns": "suns", "deals": "deals", "goals": "goals_done"}[m]] = float(game.counters.get({"suns": "suns", "deals": "deals", "goals": "goals_done"}[m], 0)) + need
		if gi == 0:
			game.city_tick()
			_check(game.city_have(0) == float(need) and not game.city_won(key), "1.10: one goal met is not the badge yet")
	game.city_tick()
	var badges: Array = game.city_badges()
	_check(game.city_won(key) and badges.size() >= 1 and String(badges[-1]["name"]) == String(Data.CITY_EVENTS[3][0]) and int(badges[-1]["year"]) == 2027, "1.10: all three win the badge (%s)" % str(badges))
	var cash_e: float = game.cash
	game.city_tick()
	_check(game.cash == cash_e and game.city_badges().size() == badges.size(), "1.10: a badge pays no money and is won once")
	game.sim_time = float(Time.get_unix_time_from_datetime_dict({"year": 2027, "month": 4, "day": 20, "hour": 12, "minute": 0, "second": 0}))
	_check(game.city_event().is_empty() and String(game.city_next()["name"]) == String(Data.CITY_EVENTS[4][0]) and game.city_have(0) == 0.0, "1.10: after the week no event runs; the next is named")
	game.sim_time = keep_sim
	var junk_m: Dictionary = game.rebirth.duplicate(true)
	game.rebirth["mastery"] = {"biz": "x", "tap": -4, "rent": INF}
	game._rb_cache = {}
	_check(game.mastery_rank("biz") == 0 and game.mastery_rank("tap") == 0 and game.mastery_rank("rent") == 0 and game.mastery_spent() == 0, "1.10: damaged Mastery ranks read as none")
	game.rebirth = junk_m
	game._rb_cache = {}
	# 6. Term cap: about a day of base income early on (floor £1K, was £10K).
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Term Shop")
	game.recalc()
	_check(Data.TERM_CAP_MIN <= 1000.0 and is_equal_approx(game.term_cap(), maxf(Data.TERM_CAP_MIN, game.base_income() * Data.TERM_CAP_H)), "the term cap is a day of base income (floor %s): %s" % [game.money_short(Data.TERM_CAP_MIN), game.money_short(game.term_cap())])
	# 7. Waits early on count tapping when it beats company income.
	game.cash = 0.0
	game.recalc()
	_check(game.tapping_beats_income(), "day 1: two minutes of tapping beat an hour of the shop")
	var need: float = game.tap_pace_per_s() * 200.0
	var plan: Dictionary = game.afford_plan(need)
	var want_s: float = need / (game.tap_pace_per_s() + game.income_per_hour / 3600.0)
	_check(bool(plan["tap"]) and absf(float(plan["s"]) - want_s) < 0.01 and game.afford_text(need) == "%d min of tapping" % int(ceil(want_s / 60.0)) and game.eta(need) == game.afford_text(need), "a day-1 wait is tapping time (%s)" % game.afford_text(need))
	# Paid through the real path: that many seconds of plain taps at the pace
	# (no combo; crits only add) plus the income meanwhile cover the cost.
	var c_tap0: float = game.cash
	for ti in int(ceil(float(plan["s"]) * Data.TAP_PACE)):
		game.tap(1.0)
	game.advance(float(plan["s"]))
	_check(game.cash - c_tap0 >= need - 0.01, "the tapping wait is honest: real taps reach the price (%s of %s)" % [game.money(game.cash - c_tap0), game.money(need)])
	game.cash = 0.0
	var far: float = game.tap_pace_per_s() * Data.TAP_PLAN_S * 3.0
	_check(not game.afford_text(far).contains("tapping"), "never promises more tapping than a hand lasts (%s)" % game.afford_text(far))
	# While you are tapping the wait stays tapping time for longer (it said
	# "17 min" for a buy a minute of taps away); half a minute later it is
	# income time again.
	game.income_per_hour = game.tap_pace_per_s() * (Data.TAP_BEATS_S + Data.TAP_BEATS_NOW_S) * 0.5
	game.last_tap_at = game.now()
	_check(game.tapping_beats_income() and game.afford_text(need).contains("tapping"), "while tapping the wait is tapping time (%s)" % game.afford_text(need))
	game.last_tap_at = game.now() - Data.TAP_NOW_S - 5.0
	_check(not game.tapping_beats_income() and not game.afford_text(need).contains("tapping"), "taps over: the wait is income time (%s)" % game.afford_text(need))
	game.income_per_hour = 1.0e9
	_check(not game.tapping_beats_income() and game.afford_text(game.income_per_hour * 3.0) == "3 h", "with real income the wait is income time (%s)" % game.afford_text(game.income_per_hour * 3.0))
	game.recalc()
	# 8. Opening a company: the preview is what one unit really pays.
	game.cash = 1.0e9
	game.home = 2
	game.mergers["retail"] = true   # lifts food trucks, among others
	game.grant_node("emp_g")        # tree: company income
	game.recalc()
	var food_pre: float = game.open_income_preview("food")
	game.open_business("food", "Preview Trucks")
	game.recalc()
	_check(food_pre > 0.0 and absf(food_pre - game.biz_income("food")) < maxf(0.001, food_pre * 1e-9) and game.merger_mult("food") > 1.0 and game.rb("income") > 0.0, "open preview counts mergers and the tree (%s vs %s)" % [game.money(food_pre), game.money(game.biz_income("food"))])
	var sbp_path := "res://scripts/start_business_page.gd"
	if ResourceLoader.exists(sbp_path):
		var sbp_scr = load(sbp_path)
		var has_oi := false
		for mth in sbp_scr.get_script_method_list():
			if String(mth["name"]) == "open_income":
				has_oi = true
		if has_oi:
			game.biz.erase("taxi")
			var sbp_pre: float = sbp_scr.open_income("taxi")
			game.cash = 1.0e9
			game.open_business("taxi", "Page Taxis")
			game.recalc()
			_check(absf(sbp_pre - game.biz_income("taxi")) < maxf(0.001, sbp_pre * 1e-9), "the open sheet shows what the company pays once open (%s)" % game.money(sbp_pre))
	var oid := ""
	for b in game.businesses():
		if not game.biz.has(b["id"]):
			oid = String(b["id"])
			break
	var o_pre: float = game.open_income_preview(oid)
	game.open_business(oid, "Preview Co")
	game.recalc()
	_check(o_pre > 0.0 and absf(o_pre - game.biz_income(oid)) < maxf(0.001, o_pre * 1e-9) and not is_equal_approx(o_pre, float(Data.business(oid)["unit_income"]) * game.global_mult()), "open preview = what the company pays once open (%s vs %s)" % [game.money(o_pre), game.money(game.biz_income(oid))])
	# 9. Rates shown are the rates paid.
	game.deposit(game.cash * 0.5)
	var sr: Dictionary = game.savings_rate_now()
	var sav0: float = game.savings()
	game._bank_tick(3600.0)
	_check(absf(game.savings() - sav0 - float(sr["per_h"])) < 0.01 and bool(sr["capped"]) and absf(float(sr["full_rate_up_to"]) * Data.BANK_RATE_H - float(sr["per_h"])) < 0.01, "savings: shown per hour = paid, full rate up to %s" % game.money_short(float(sr["full_rate_up_to"])))
	game.withdraw(game.savings())
	game.buy_asset("coin", "SOL", 50000.0)
	var sol_q: float = game.holding(game.coins, "SOL")
	var shown_day: float = game.stake_rate_day("SOL", sol_q)
	game.stake("SOL", 1.0)
	var st0: float = game.staked("SOL")
	game._accrue(3600.0)
	var paid_day: float = (game.staked("SOL") - st0) / st0 * 24.0 * 100.0
	# (After the hour the lock holds the coins it earned, so the capped rate a day is a hair lower: 1% slack.)
	_check(shown_day <= game.stake_rate("SOL") * 2400.0 * 1.0001 and absf(shown_day - paid_day) < shown_day * 0.01 and absf(game.stake_rate_day("SOL") - shown_day) < shown_day * 0.01, "staking: the real rate a day after the cap is what's paid (%.3f%% vs %.3f%%, uncapped %.3f%%, after %.3f%%)" % [shown_day, paid_day, game.stake_rate("SOL") * 2400.0, game.stake_rate_day("SOL")])
	game.buy_asset("share", "NRV", 50000.0)
	var nrv: Array = game._stock("NRV")
	var dr_day: float = game.dividend_rate_day("NRV")
	_check(absf(dr_day - game.dividend_rate("NRV") * 24.0 / game.price("NRV") * 100.0) < 1e-9 and absf(game.dividends_per_hour() - game.holding(game.shares, "NRV") * game.dividend_rate("NRV")) < 1e-6, "dividends: the rate a day shown is the rate paid (%.2f%%)" % dr_day)
	game.div_reinvest = false
	game.div_hour = int(floor(game.now() / 3600.0)) - 1
	var c_div0: float = game.cash
	game._pay_dividends()
	var div_paid: float = game.cash - c_div0
	var div_shown: float = dr_day / 100.0 / 24.0 * game.holding(game.shares, "NRV") * game.price("NRV")
	_check(div_paid > 0.0 and absf(div_paid - div_shown) < maxf(0.001, div_shown * 1e-6), "dividends: an hour pays the shown %% a day / 24 (%s vs %s)" % [game.money(div_paid), game.money(div_shown)])
	var p_keep: float = game.price("NRV")
	game.prices["NRV"] = float(nrv[2]) * 0.5
	var dip_day: float = game.dividend_rate_day("NRV")
	game.prices["NRV"] = float(nrv[2])
	var base_day: float = game.dividend_rate_day("NRV")
	game.prices["NRV"] = p_keep
	_check(absf(dip_day - base_day) < base_day * 1e-6, "a share bought in a dip pays its usual yield, not double (%.2f%% vs %.2f%%)" % [dip_day, base_day])
	# 10. Late ladders: more medals, rivals and a rank above Old money, no more income.
	var top_worth := 0.0
	for a in game.achievements():
		if String(a["m"]) == "worth":
			top_worth = maxf(top_worth, float(a["goal"]))
	_check(top_worth >= 1.0e18 and float(Data.RANKS[-1][0]) > 1.0e18 and String(Data.RANKS[-2][1]) == "Old money" and float(Data.RIVALS[-1][2]) > 1.0e18, "late ladders go past £1Qi (medal %s, rank %s)" % [game.money_short(top_worth), Data.RANKS[-1][1]])
	var riv_sorted := true
	for ri in range(1, Data.RIVALS.size()):
		if float(Data.RIVALS[ri][2]) <= float(Data.RIVALS[ri - 1][2]):
			riv_sorted = false
	_check(riv_sorted, "rivals stay in order of fortune")
	for a in game.achievements():
		game.achieved[a["id"]] = true
	_check(is_equal_approx(game.ach_bonus(), Data.ACH_BONUS_CAP), "every achievement still gives at most +15% income")
	game.achieved = {}
	# 11. Every kind of achievement says how to earn it; suns name the daily limit.
	var no_how: Array = []
	for a in game.achievements():
		if game.ach_how(String(a["m"])) == "":
			no_how.append(a["m"])
	_check(no_how.is_empty() and game.ach_how("suns").contains(str(game.sun_per_day())) and game.ach_how("crypto_profit") == "Sell coins at a profit" and game.next_achievement().has("how"), "achievements say how to earn them (%s) %s" % [game.ach_how("suns"), str(no_how)])
	# 12. The wheel pays about 26 minutes of income on average (as BALANCE.md says).
	var w_tot := 0.0
	var w_min := 0.0
	for w in Data.WHEEL:
		w_tot += float(w[2])
		w_min += float(w[1]) * float(w[2])
	_check(absf(w_min / w_tot - 26.0) < 0.5, "the wheel averages about 26 minutes (%.1f)" % (w_min / w_tot))
	# Run records (for Records): time to £1B and £10B this run and best ever,
	# this run's best day, golden suns caught today.
	_new_game(game, true)
	game.sim_time = 2.0e9
	game.started_at = game.sim_time
	game.counters.erase("run_started")
	game.sim_time += 3600.0
	game.cash = 2.0e9
	game._check_achievements()
	_check(is_equal_approx(float(game.counters.get("run_1b_s", -1.0)), 3600.0) and not game.counters.has("run_10b_s") and is_equal_approx(float(game.counters.get("best_1b_s", -1.0)), 3600.0), "run records: £1B an hour into the run")
	game.sim_time += 3600.0
	game.cash = 2.0e10
	game._check_achievements()
	game._day_add(500.0)
	_check(is_equal_approx(float(game.counters.get("run_10b_s", -1.0)), 7200.0) and float(game.counters.get("run_best_day", 0.0)) >= 500.0, "run records: £10B two hours in, and this run's best day")
	game.do_rebirth()
	_check(not game.counters.has("run_1b_s") and not game.counters.has("run_10b_s") and float(game.counters["run_best_day"]) == 0.0 and is_equal_approx(game.run_start(), game.sim_time) and is_equal_approx(float(game.counters["best_10b_s"]), 7200.0), "a rebirth starts the run times again; the bests stay")
	game.sim_time += 1800.0
	game.cash = 2.0e10
	game._check_achievements()
	_check(is_equal_approx(float(game.counters["run_10b_s"]), 1800.0) and is_equal_approx(float(game.counters["best_10b_s"]), 1800.0) and is_equal_approx(float(game.counters["best_1b_s"]), 1800.0), "a quicker run sets a new best")
	var sun0: int = game.suns_caught_today()
	game.catch_sun()
	_check(game.suns_caught_today() == sun0 + 1 and game.medal_how("suns") == game.ach_how("suns"), "golden suns caught today are counted")
	var t_names := ""
	for a in game.achievements():
		if String(a["id"]) == "worth_6" or String(a["id"]) == "stake_3":
			t_names += String(a["title"]) + "; "
	_check(t_names.contains("Net worth £1M") and t_names.contains("£1K from locked coins"), "medal names say net worth and locked coins (%s)" % t_names)
	game.sim_time = -1.0
	# A run that passed a mark before the records existed: "not known" (-1), no best.
	game.counters.erase("run_tracked")
	game.counters.erase("run_1b_s")
	game.counters.erase("run_10b_s")
	game.counters.erase("best_1b_s")
	game.counters.erase("best_10b_s")
	game.sim_time = 2.0e9 + 400.0 * 86400.0
	game.cash = 2.0e10
	game._check_achievements()
	_check(float(game.counters["run_1b_s"]) == -1.0 and float(game.counters["run_10b_s"]) == -1.0 and not game.counters.has("best_10b_s"), "an old run already past £10B has no made-up time")
	# Calendar and monthly goals pay what they show (W3's pages).
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Calendar Shop")
	game.recalc()
	game.rewards = []
	game.rush_until = 0.0
	var ctoday: int = game._today()
	game.calendar = {"box": 2, "day": ctoday - 2, "week": 0}
	game._fill_calendar(ctoday - 1)
	game._fill_calendar(ctoday)
	var cal_sum := 0.0
	for rw in game.rewards:
		if String(rw["key"]).begins_with("cal:"):
			cal_sum += float(rw["amount"])
	var c_cal0: float = game.cash
	var cal_got: float = game.claim_calendar()
	_check(cal_sum > 0.0 and absf(cal_got - cal_sum) < 0.01 and absf(game.cash - c_cal0 - cal_sum) < 0.01 and game.rush_active(), "the calendar pays the waiting gifts and starts a Rush on the Rush day (%s)" % game.money(cal_got))
	game.rush_until = 0.0
	game._ensure_monthly()
	var mt: Dictionary = game.monthly["tasks"][0]
	game._advance(game.monthly, String(mt["id"]), float(mt["goal"]), "monthly")
	var m_show: float = float(game.monthly_goals()[0]["reward"])
	var c_m0: float = game.cash
	var m_got: float = game.claim_monthly(0)
	_check(m_show > 0.0 and absf(m_got - m_show) < 0.01 and absf(game.cash - c_m0 - m_show) < 0.01, "a monthly goal pays the reward it shows (%s)" % game.money(m_got))
	game.sim_time = -1.0
	# A. The tap boost waits long enough that tiny visits can't farm it.
	_check(game.BOOST_COOLDOWN_S >= 1800.0 and game.BOOST_COOLDOWN_S <= 3600.0, "the tap boost's wait is 30 to 60 minutes (%d min)" % int(game.BOOST_COOLDOWN_S / 60.0))
	# ...but a long visit still boosts every 11 minutes: 10 minutes of play also make it ready.
	_new_game(game, true)
	game.sim_time = 2.0e9
	game.boost_ready_at = 0.0
	_check(game.start_boost() and not game.boost_ready(), "boost used: it waits")
	game.sim_time += 1800.0
	_check(not game.boost_ready() and game.boost_wait_progress() < 1.0 and absf(game.boost_cooldown_left() - (game.BOOST_LEN_S + game.BOOST_PLAY_S)) < 0.01, "half an hour away: still waiting, 11 minutes of play to go (%s)" % game.clock(game.boost_cooldown_left()))
	game._boost_play_tick(330.0)
	_check(absf(game.boost_wait_progress() - 0.5) < 0.01, "half the play done: the ring is half full")
	game._boost_play_tick(game.BOOST_LEN_S + game.BOOST_PLAY_S)
	_check(game.boost_ready() and game.boost_wait_progress() == 1.0, "ten minutes of play make it ready")
	game.start_boost()
	game.sim_time += game.BOOST_LEN_S + game.BOOST_COOLDOWN_S
	_check(game.boost_ready(), "or an hour on the clock")
	game.sim_time = -1.0
	_new_game(game, true)


func _free_spins_r7(game: Node) -> void:
	# r7: every slot keeps its own waiting free spins (the others sit under
	# "held"); each record is cleaned on load, and none comes back once spent.
	var keep_ui: Dictionary = game.ui.duplicate(true)
	var rec := func(th: String, left: int) -> Dictionary:
		return {"theme": th, "left": left, "line": 5.0, "won": 2.0, "jp": 0.0, "cost": 0.0, "n": 10, "run": game.rebirths(), "fs": {}}
	var three: Dictionary = rec.call("classic", 3)
	three["held"] = {"neon": rec.call("neon", 7), "vault": rec.call("vault", 9)}
	three["held"]["neon"]["fs"] = {"meter": 3.5}
	three["held"]["vault"]["fs"] = {"sticky": {"7": 5}}
	var through := func(v) -> Dictionary:   # what a save on disk loads back as
		return game.free_clean(JSON.parse_string(JSON.stringify(v)))
	var old: Dictionary = through.call(rec.call("classic", 4))
	_check(int(old["left"]) == 4 and not old.has("held"), "r7: an older save's free spins (no held) load as they were")
	var t: Dictionary = through.call(three)
	_check(int(t["left"]) == 3 and int(t["held"]["neon"]["left"]) == 7 and int(t["held"]["vault"]["left"]) == 9 and float(t["held"]["neon"]["fs"]["meter"]) == 3.5 and int(t["held"]["vault"]["fs"]["sticky"]["7"]) == 5, "r7: three machines' free spins all load back with their meter and wilds")
	var bad: Dictionary = three.duplicate(true)
	bad["held"]["neon"]["line"] = NAN
	bad["held"]["vault"]["left"] = "9"
	bad["held"]["nosuch"] = rec.call("nosuch", 5)
	bad["held"]["classic"] = rec.call("classic", 500)
	_check(not game.free_clean(bad).has("held") and int(game.free_clean(bad)["left"]) == 3, "r7: damaged or unknown waiting spins are dropped, the good ones stay")
	bad = three.duplicate(true)
	bad["left"] = 1e9
	var up: Dictionary = game.free_clean(bad)
	_check(up["theme"] == "neon" and int(up["left"]) == 7 and (up["held"] as Dictionary).keys() == ["vault"], "r7: a damaged main record gives its place to a waiting one")
	_check(game.free_clean([1]).is_empty() and game.free_clean({"theme": "neon", "left": 0, "line": 1.0, "run": 0, "held": 5}).is_empty(), "r7: nothing sound left is no free spins at all")
	# Through the real load, and spent spins stay spent.
	game.ui["slots_free"] = three.duplicate(true)
	var code: String = game.backup_code()
	var dc: Dictionary = game.to_dict().duplicate(true)
	_check(not (_decode(code)["ui"] as Dictionary).has("slots_free"), "r7: a code carries no machine's waiting spins")
	var now3: Dictionary = game.ui["slots_free"]
	(now3["held"] as Dictionary).erase("neon")   # played since
	_check(game.restore_code(_code_of(JSON.stringify(dc))) and (game.ui["slots_free"]["held"] as Dictionary).keys() == ["vault"], "r7: a copy can't bring back a held machine's played spins")
	game.ui["slots_free"]["held"]["neon"] = {"theme": "neon", "left": INF, "line": 1.0, "run": 0}
	_check(game.restore_code(code) and (game.ui["slots_free"]["held"] as Dictionary).keys() == ["vault"], "r7: the load itself cleans the held records")
	game.ui = keep_ui


func _desk_fresh(game, t: float) -> void:
	game.away_unseen = false   # each check reads one absence
	## A clean desktop state at sim time t: here, in front, nothing seen yet.
	game.sim_time = t
	game.desktop = true
	game._desk_away_at = 0.0
	game._desk_seen_at = -1.0
	game._desk_focus = true
	game._desk_blur_at = -1.0
	game.note_input()



func _desk_real_back(game, label: String, want: float) -> void:
	## Back at the PC: paid once, in full, and never again.
	game.away_unseen = false   # each check reads one absence
	game.note_input()
	var got: float = game.away_seconds
	_check(not game.desk_away() and absf(got - want) < 6.0, "desktop (real clock): %s is paid in full (%s, want %s)" % [label, game.clock(got), game.clock(want)])
	var c0: float = game.cash
	game._slow_dt = 0.5
	game.note_input()
	game._desk_tick()
	_check(not game.desk_away() and game.cash - c0 < maxf(1.0, game.income_shown_h() / 3600.0 * 10.0), "desktop (real clock): %s is never paid twice (another frame and click)" % label)


func _desk_real_wait(game) -> float:
	## Open with nobody there: a frame every 20 s (each owing pay) until it
	## goes away. Returns the seconds it took.
	for i in 200:
		game.test_clock_s += 20.0
		game._slow_dt = 0.5
		if game._desk_tick():
			return game.test_clock_s
	return -1.0


func _desk_real_clock(game) -> void:
	## w4 HIGH: on the real clock the last tick before going away ran after
	## the PC woke and marked the whole sleep as seen, so it paid nothing.
	## Every way of being away, on the real clock with a frame's pay owed.
	var keep_sim: float = game.sim_time
	var keep_seen = game.counters.get("clock_seen", 0.0)
	var start := func():
		game.sim_time = -1.0
		game.test_clock_s = 0.0
		game.counters["clock_seen"] = 0.0   # the sim clock above runs far ahead of the real one
		game.desktop = true
		game._desk_away_at = 0.0
		game._desk_seen_at = -1.0
		game._desk_focus = true
		game._desk_blur_at = -1.0
		game.note_input()
		game._desk_tick()
		game._slow_dt = 0.5
	# 1. The PC slept (and a hidden tab the browser froze): a frame an hour late.
	start.call()
	game.test_clock_s = 3600.0
	_check(game._desk_tick() and game.desk_away(), "desktop (real clock): a frame an hour late is time away")
	_desk_real_back(game, "a sleep", 3600.0)
	# 2. Plain idle: no input for DESK_IDLE_S, then an hour.
	start.call()
	var went := _desk_real_wait(game)
	_check(game.desk_away() and absf(went - Data.DESK_IDLE_S) <= 20.0, "desktop (real clock): no input for %d s is away (at %d s)" % [int(Data.DESK_IDLE_S), int(went)])
	game.test_clock_s += 3600.0
	game._desk_tick()
	_desk_real_back(game, "idle", went + 3600.0)
	# 3. Minimised, or a tab left in the background: DESK_BLUR_S, then an hour.
	start.call()
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	went = _desk_real_wait(game)
	_check(game.desk_away() and absf(went - Data.DESK_BLUR_S) <= 20.0, "desktop (real clock): %d s in the background is away (at %d s)" % [int(Data.DESK_BLUR_S), int(went)])
	game.test_clock_s += 3600.0
	game._desk_tick()
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_desk_real_back(game, "the background", went + 3600.0)
	# 4. Closed and opened again an hour later, then at once again.
	start.call()
	game.away_unseen = false   # v59: a card not read yet is saved and added to: these are read
	game.save_game()
	game.test_clock_s = 3600.0
	game.load_game()
	game.desktop = true
	_check(absf(game.away_seconds - 3600.0) < 6.0, "desktop (real clock): closed for an hour is paid in full (%s)" % game.clock(game.away_seconds))
	game.away_unseen = false
	game.save_game()
	game.load_game()
	game.desktop = true
	_check(game.away_seconds < 6.0, "desktop (real clock): opened again at once pays nothing more (%s)" % game.clock(game.away_seconds))
	# 5. Asleep while away (idle, then the PC slept): still paid once, in full.
	start.call()
	went = _desk_real_wait(game)
	game.test_clock_s += 3600.0
	game._slow_dt = 0.5
	game._desk_tick()
	_desk_real_back(game, "idle then a sleep", went + 3600.0)
	game.test_clock_s = 0.0
	game.sim_time = keep_sim
	game.counters["clock_seen"] = keep_seen
	game._desk_seen_at = -1.0

func _key(pressed := true, echo := false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.pressed = pressed
	ev.echo = echo
	return ev


func _desktop(game) -> void:
	## Desktop (Windows build): a PC left open is time away, not play. The
	## phone (desktop false) never changes.
	var keep_desk: bool = game.desktop
	game.restore_guard = false
	_new_game(game, true)
	_check(not game.desktop or OS.get_cmdline_user_args().has("--desktop"), "desktop: off in tests unless asked for")
	# Phone: nothing goes away, all open time is play.
	game.desktop = false
	game.sim_time = 3.0e9
	game._desk_away_at = 0.0
	game._desk_seen_at = -1.0
	game.sim_time += 7200.0
	_check(not game._desk_tick() and not game.desk_away() and game._play_dt(1.0) == 1.0 and game.desk_play_in(400.0) == 400.0, "phone: open is play, never away (two hours with no touch)")
	game.note_input(_key())
	_check(not game.desk_away(), "phone: input does nothing to away")

	# 1. No input for DESK_IDLE_S: away. Only DESK_ACTIVE_S of it counts as
	# play, the same number the pacing robot uses (desk_play_in).
	game.cash = 2.0e5
	game.open_business("shop", "Shop")
	game.buy_units("shop", 8)
	game.recalc()
	_desk_fresh(game, 3.0e9)
	var play := 0.0
	var went := -1
	for k in 400:
		game.sim_time += 1.0
		if game._desk_tick():
			if went < 0:
				went = k + 1
			continue
		play += game._play_dt(1.0)
	_check(went == int(Data.DESK_IDLE_S), "desktop: no input for %d s goes away (went at %d s)" % [int(Data.DESK_IDLE_S), went])
	_check(absf(play - game.desk_play_in(400.0)) < 0.01 and absf(play - Data.DESK_ACTIVE_S) < 0.01, "desktop: only the first %d s after the last input count as play, as the robot counts (%.0f / %.0f)" % [int(Data.DESK_ACTIVE_S), play, game.desk_play_in(400.0)])
	_check(game.desk_away() and float(game.to_dict()["saved_at"]) == game._desk_away_at, "desktop: while away the save says you left then")
	game._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check(game.desk_away() and float(game.to_dict()["saved_at"]) == game._desk_away_at, "desktop: closing the window while away keeps that time")
	# 24 hours away: paid like a closed phone, capped, with the away card.
	var flow: float = game.income_per_hour - float(game._income_parts.get("div", 0.0))
	var cap: float = game.offline_cap_h()
	game.rush_until = game.sim_time + 600.0   # a Rush running when you left pays nothing while away
	var deal_w: float = game.deal_wait
	var sun_w: float = game.sun_wait
	var c0: float = game.cash
	var left_at: float = game._desk_away_at
	game.sim_time = left_at + 86400.0
	_check(game._desk_tick() and game.desk_away(), "desktop: still away a day later")
	game._input(_key(true, true))
	game._input(_key(false))
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(5, 0)
	game._input(mm)
	_check(game.desk_away(), "desktop: key repeat, a release or the mouse moving don't count as coming back")
	game._input(_key())
	_check(not game.desk_away() and game.away_unseen and absf(game.away_seconds - 86400.0 - Data.DESK_IDLE_S) < 1.0, "desktop: a key press comes back and shows the away card, away since the last input (%s)" % game.clock(game.away_seconds))
	var got: float = float(game.away_parts.get("income", 0.0))
	var want_away: float = flow * (cap - Data.DESK_IDLE_S / 3600.0)
	_check(flow > 0.0 and absf(got - want_away) <= want_away * 0.01 and float(game.away_parts.get("capped_h", 0.0)) > 15.0, "desktop: a day away pays the away cap less the open minutes already paid, like a phone closed at the last touch (%s vs %s)" % [game.money(got), game.money(want_away)])
	_check(game.cash - c0 <= game.away_earned + 0.01, "desktop: nothing else was paid for the day away (no Rush, no live income)")
	_check(game.deal_wait == deal_w and game.sun_wait == sun_w, "desktop: deals and suns don't come closer while away")

	# 2. A mouse that only moves (or a jiggler) keeps you here for at most DESK_MOVE_ONLY_S.
	_desk_fresh(game, 3.1e9)
	var t0: float = game.sim_time
	went = -1
	for k in 1500:
		game.sim_time += 1.0
		if k % 30 == 0:
			game._input(mm)
		if game._desk_tick():
			went = int(game.sim_time - t0)
			break
	_check(went == int(Data.DESK_MOVE_ONLY_S), "desktop: the mouse only moving goes away after %d min (went at %d s)" % [int(Data.DESK_MOVE_ONLY_S / 60.0), went])
	game._input(mm)
	_check(game.desk_away(), "desktop: moving the mouse doesn't come back; a click does")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._input(click)
	_check(not game.desk_away(), "desktop: a click comes back")

	# 3. In the background (or minimised) for DESK_BLUR_S: away, even with the mouse moving over it.
	_desk_fresh(game, 3.2e9)
	t0 = game.sim_time
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(game._play_dt(1.0) == 0.0, "desktop: in the background nothing counts as play")
	went = -1
	for k in 900:
		game.sim_time += 1.0
		if k % 20 == 0:
			game._input(mm)
		if game._desk_tick():
			went = int(game.sim_time - t0)
			break
	_check(went == int(Data.DESK_BLUR_S), "desktop: %d min in the background goes away (went at %d s)" % [int(Data.DESK_BLUR_S / 60.0), went])
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(game.desk_away(), "desktop: the window coming to the front by itself doesn't come back")
	game.sim_time += 600.0
	game._input(click)
	_check(not game.desk_away() and game._play_dt(1.0) == 1.0 and absf(game.away_seconds - 900.0) < 1.0, "desktop: a click in front comes back; time in the background counts as away (%s)" % game.clock(game.away_seconds))

	# 4. The PC slept with Sol open: the gap is time away from the last frame seen.
	_desk_fresh(game, 3.3e9)
	game._desk_tick()
	var seen: float = game.sim_time
	game.sim_time += 3600.0
	_check(game._desk_tick() and game._desk_away_at == seen, "desktop: a frame an hour late (the PC slept) is time away from the last frame")
	game.note_input()
	_check(not game.desk_away() and absf(game.away_seconds - 3600.0) < 1.0, "desktop: coming back after the sleep pays the hour as time away (%s)" % game.clock(game.away_seconds))
	# The clock going back never makes you away.
	game.sim_time -= 7200.0
	_check(not game._desk_tick() and not game.desk_away(), "desktop: the clock going back doesn't make you away")
	_desk_real_clock(game)

	# 4b. Keep running when idle (PC setting, on by default since 1.10.x): an
	# open window never goes away, and its live hours use up the whole cap,
	# so the PC sleeping after then pays nothing more.
	_desk_fresh(game, 3.35e9)
	game.desk_stay_on = true
	var st_cap: float = game.offline_cap_h() * 3600.0
	var st_t0: float = game.sim_time
	var st_went := -1.0
	game.sim_time = st_t0 + 7200.0   # two hours live with nobody there (not away yet: the save notes them)
	var st_live: float = float(game.to_dict()["counters"].get("live_idle_s", -1.0))
	game.sim_time = st_t0
	game._desk_seen_at = -1.0
	game.note_input()
	var st_fresh: bool = not game.to_dict()["counters"].has("live_idle_s")
	_check(absf(st_live - 7200.0) < 1.0 and st_fresh, "desktop, keep running when idle: the save notes live idle hours (%.0f s) so a load counts them towards the cap" % st_live)
	while game.sim_time - st_t0 < st_cap + 120.0:
		game.sim_time += 20.0
		if game._desk_tick():
			st_went = game.sim_time - st_t0
			break
	# 1.10.x: while the window stays open it never goes away (it stopped at the cap before).
	_check(st_went < 0.0, "desktop, keep running when idle: never away while open, past the away cap (%.0f s)" % st_went)
	# The PC sleeping is still time away: after a long open night it pays no
	# more for the sleep (the live hours already used up the cap).
	game.sim_time += 86400.0
	_check(game._desk_tick() and game.desk_away() and absf(game._desk_grace - st_cap) <= 20.0, "desktop, keep running when idle: the PC sleeping is away, with the cap used (%.0f s of %.0f)" % [game._desk_grace, st_cap])
	game.note_input()
	_check(not game.desk_away() and float(game.away_parts.get("income", 0.0)) <= game.income_per_hour * 20.0 / 3600.0 + 0.01, "desktop, keep running when idle: the time away after it pays no more (%s)" % game.money(float(game.away_parts.get("income", 0.0))))
	game.desk_stay_on = false

	# 5. Coming back happens before the screen sees the click, so it acts on paid-up cash.
	_desk_fresh(game, 3.4e9)
	game.desk_go_away()
	var probe := Control.new()
	probe.set_anchors_preset(Control.PRESET_FULL_RECT)
	probe.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(probe)
	await process_frame
	var seen_away := [null]
	probe.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and seen_away[0] == null:
			seen_away[0] = game.desk_away())
	game.sim_time += 1800.0
	var pc := InputEventMouseButton.new()
	pc.button_index = MOUSE_BUTTON_LEFT
	pc.pressed = true
	pc.position = Vector2(20, 20)
	pc.global_position = pc.position
	root.push_input(pc, true)
	var pr: InputEventMouseButton = pc.duplicate()
	pr.pressed = false
	root.push_input(pr, true)
	await process_frame
	_check(seen_away[0] == false and not game.desk_away(), "desktop: a click while away comes back before the screen handles it (seen %s)" % str(seen_away[0]))
	probe.queue_free()

	# 5b. The real frames (not the sim clock): away pays nothing live; idle
	# but not yet away earns, while play timers stand still.
	game.sim_time = -1.0
	_new_game(game, true)
	game.cash = 2.0e5
	game.open_business("shop", "Shop")
	game.buy_units("shop", 8)
	game.recalc()
	game.desktop = true
	game._desk_away_at = 0.0
	game._desk_seen_at = -1.0
	game._desk_focus = true
	game.deal = {}
	game.deal_wait = 5000.0
	game.sun_wait = 5000.0
	var fps0: int = Engine.max_fps
	var rt: float = game.now()
	game._desk_input_at = rt - Data.DESK_ACTIVE_S - 5.0
	game._desk_press_at = game._desk_input_at
	var rc0: float = game.cash
	var dw0: float = game.deal_wait
	var sw0: float = game.sun_wait
	# Income is paid on the slow tick (SLOW_TICK_S), so wait for real time to
	# pass two of them, not a fixed count of frames: fast frames (CI) once
	# added up to less than one tick and paid nothing yet.
	var t_idle := Time.get_ticks_msec()
	for i in 3:
		await process_frame
	while Time.get_ticks_msec() - t_idle < int(game.SLOW_TICK_S * 2000.0) + 20 and not game.desk_away():
		await process_frame
	_check(not game.desk_away() and game.cash > rc0 and game.deal_wait == dw0 and game.sun_wait == sw0, "desktop frames: idle a minute, income still comes but deals and suns wait (%s %s %s %s)" % [game.desk_away(), game.cash > rc0, game.deal_wait == dw0, game.sun_wait == sw0])
	game.note_input()
	for i in 3:
		await process_frame
	_check(game.deal_wait < dw0 and game.sun_wait < sw0, "desktop frames: active again, deals and suns come closer")
	game._desk_input_at = game.now() - Data.DESK_IDLE_S - 1.0
	game._desk_press_at = game._desk_input_at
	await process_frame
	var rc1: float = game.cash
	var dw1: float = game.deal_wait
	# A save due right after leaving (a slow CI machine met it by chance) once
	# paid the last frames' income while away.
	_check(game.desk_away() and game._slow_dt == 0.0, "desktop frames: going away pays the last frames first (%.4f s left)" % game._slow_dt)
	game._save_soon = true
	game._save_timer = 1.0
	for i in 3:
		await process_frame
	_check(game.desk_away() and game.cash == rc1 and game.deal_wait == dw1, "desktop frames: five minutes without input goes away and nothing is paid live (away %s, paid %s, deals %s)" % [game.desk_away(), game.cash - rc1, game.deal_wait - dw1])
	game.note_input()
	_check(not game.desk_away() and Engine.max_fps == fps0, "desktop frames: coming back puts the frame rate back as it was (%d)" % Engine.max_fps)

	# 6. Keyboard taps: only a fresh press taps, through tap() itself.
	game.sim_time = -1.0
	game.desktop = true
	game._desk_away_at = 0.0
	_new_game(game, true)
	game.tap_cap = true
	game.boost_until = 0.0
	game.frenzy_until = 0.0
	var taps0: int = game.taps
	var cash0: float = game.cash
	var echo := _key(true, true)
	for i in 100:
		game.key_tap(echo)
	game.key_tap(_key(false))
	_check(game.taps == taps0 and game.cash == cash0 and not game.key_tap_ok(echo) and game.key_tap_ok(_key()), "key taps: holding a key (repeat) or letting go pays nothing")
	game._tap_tokens = 7.0
	game._tap_ms = Time.get_ticks_msec()
	var paid := 0
	for i in 50:
		if game.key_tap(_key()) > 0.0:
			paid += 1
	_check(paid >= 7 and paid <= 8, "key taps: 50 presses at once pay at most 7 or 8, like the mouse (%d)" % paid)
	game._tap_tokens = 7.0
	game._tap_ms = Time.get_ticks_msec()
	var both := 0
	for i in 10:
		if game.tap() > 0.0:
			both += 1
		if game.key_tap(_key()) > 0.0:
			both += 1
	_check(both <= 8, "key taps share the 7 a second with the mouse (%d paid of 20)" % both)
	game._tap_tokens = 7.0
	var v_key: float = game.key_tap(_key())
	var want: float = game.tap_value() * (game.crit_mult() if game.last_tap_crit else 1.0)
	_check(absf(v_key - want) <= want * 1e-6, "key taps pay like a thumb, in full (%s vs %s)" % [game.money(v_key), game.money(want)])
	game._tap_tokens = 7.0
	game.boost_ready_at = 0.0
	game.start_boost()
	var v_b: float = game.key_tap(_key(), 1.0)
	var want_b: float = game.tap_value() * game.BOOST_MULT * (game.crit_mult() if game.last_tap_crit else 1.0)
	_check(absf(v_b - want_b) <= want_b * 1e-6, "key taps get the x3 boost like any tap (%s vs %s)" % [game.money(v_b), game.money(want_b)])
	game.boost_until = 0.0
	game.tap_cap = false

	# 7. One save format: a backup code from a desktop game restores on a phone
	# and the other way round (restore guard on, as on a new device).
	game.restore_guard = true
	game.sim_time = -1.0
	game.desktop = true
	_new_game(game, true)
	game.cash = 4.0e5
	game.open_business("shop", "Desk Shop")
	game.buy_units("shop", 3)
	game.cash = 12345.67
	game.desk_go_away()
	game.desk_come_back()
	game.cash = 12345.67   # away pay for real time under load is not what this checks
	var code_d: String = game.backup_code()
	var keys_d: Array = _decode(code_d).keys()
	var gk_d := str(int(game.started_at))
	game.desktop = false
	_new_game(game, true)
	for sfx in ["", "!", "t"]:
		game._guard.erase(gk_d + sfx)
	var ok_d: bool = game.restore_code(code_d)
	_check(ok_d and game.cash >= 12345.66 and game.cash < 12345.67 + 1.0 and game.owns("shop") and String(game.biz["shop"]["name"]) == "Desk Shop", "a backup code from the PC restores on a phone (ok %s, cash %.2f, error '%s', same start %s)" % [ok_d, game.cash, game.restore_error, str(int(game.started_at)) == gk_d])
	_new_game(game, true)
	game.cash = 4.0e5
	game.open_business("shop", "Phone Shop")
	game.cash = 7654.32
	var code_p: String = game.backup_code()
	var keys_p: Array = _decode(code_p).keys()
	var gk_p := str(int(game.started_at))
	game.desktop = true
	game._desk_away_at = 0.0
	_new_game(game, true)
	for sfx in ["", "!", "t"]:
		game._guard.erase(gk_p + sfx)
	_check(game.restore_code(code_p) and game.cash >= 7654.31 and game.cash < 7654.32 + 1.0 and String(game.biz["shop"]["name"]) == "Phone Shop", "a backup code from a phone restores on the PC")
	keys_d.sort()
	keys_p.sort()
	_check(keys_d == keys_p and not keys_d.has("desktop"), "the PC and the phone write the same save fields")
	game.restore_guard = false
	game.desktop = keep_desk
	game._desk_away_at = 0.0
	game._desk_seen_at = -1.0
	game._desk_focus = true
	game.sim_time = -1.0
	_new_game(game, true)


func _secret_gifts(game) -> void:
	## 1.11.2: each secret but the logo pays about half an hour of reward
	## income once ever; the toast says the number paid; the logo's 5% comes
	## once a run; no gift moves rebirth points; the list shows each secret.
	game.cash = 1.0e9
	game.recalc()
	var want: float = maxf(Data.SECRET_GIFT_FLOOR, game.reward_income() * Data.SECRET_GIFT_MIN / 60.0)
	_check(absf(game.secret_gift() - want) < 0.01 and is_equal_approx(Data.SECRET_GIFT_MIN, 30.0), "secret gifts: half an hour of reward income (%s)" % game.money_short(want))
	var got := [0.0]
	var cb := func(_n: String, paid: float): got[0] = paid
	game.secret_found.connect(cb)
	var c0: float = game.cash
	var rg0: float = game.run_gain()
	var rp0: int = game.rebirth_pending()
	_check(game.find_secret("combo"), "secret gifts: In the zone found")
	var paid: float = got[0]
	_check(paid > 0.0 and absf(game.cash - c0 - paid) < 0.01 and absf(game.secret_paid("combo") - paid) < 0.01, "secret gifts: the toast's number is the number paid (%s)" % game.money_short(paid))
	_check(game.secret_toast("In the zone", paid) == "Secret found: In the zone. +" + game.money_short(paid), "secret gifts: the toast reads %s" % game.secret_toast("In the zone", paid))
	_check(absf(game.run_gain() - rg0) < 1.0 and game.rebirth_pending() == rp0, "secret gifts: a gift adds no rebirth points")
	c0 = game.cash
	_check(not game.find_secret("combo") and absf(game.cash - c0) < 0.001, "secret gifts: a secret pays once")
	# The logo: once a run, the secret counted once, rebirth points unmoved.
	var lp0: float = game.secret_paid("logo")
	rg0 = game.run_gain()
	var lv: float = game.claim_logo_egg(game.logo_egg_amount())
	_check(lv > 0.0 and not game.logo_egg_ready() and game.claim_logo_egg() == 0.0, "secret gifts: the logo pays once this run")
	_check(absf(game.run_gain() - rg0) < 1.0 and absf(game.secret_paid("logo") - (maxf(0.0, lp0) + lv)) < 0.01, "secret gifts: the logo's gift adds no rebirth points and is added up")
	game.secret_found.disconnect(cb)
	# w4: found with nothing listening (while the save loads: back after a
	# week away) is held for main's toast, never lost.
	var sf_cons: Array = game.secret_found.get_connections()
	for sc in sf_cons:
		game.secret_found.disconnect(sc["callable"])
	game.counters.erase("secret_away")
	game.counters.erase("egg_paid_away")
	game.secrets_held.clear()
	_check(game.find_secret("away") and game.secrets_held.size() == 1 and absf(float(game.secrets_held[0][1]) - game.secret_paid("away")) < 0.01, "secret gifts: one found while loading is held for its toast (%d held)" % game.secrets_held.size())
	game.secrets_held.clear()
	for sc in sf_cons:
		game.secret_found.connect(sc["callable"])
	# A save from before 1.11.2: found, nothing recorded, no back pay.
	game.counters["secret_tour"] = 5.0
	c0 = game.cash
	game._check_achievements()
	_check(game.secret_paid("tour") < 0.0 and absf(game.cash - c0) < 0.001, "secret gifts: an old find gets no back pay")
	var rows: Array = AchievementsPage.secret_rows()
	var by := {}
	for r in rows:
		by[String(r["id"])] = r
	var night_n := 0
	for i in range(Data.SECRETS.size()):
		if String(Data.SECRETS[i][0]) == "night":
			night_n = i + 1
	_check(rows.size() == Data.SECRETS.size() and String(by["combo"]["title"]) == "In the zone" and String(by["combo"]["value"]) == "+" + game.money_short(game.secret_paid("combo")), "secret gifts: a found secret's row shows its name and what it paid")
	_check(String(by["night"]["title"]) == "Secret #%d" % night_n and String(by["night"]["value"]) == "?????" and String(by["night"]["sub"]) == "", "secret gifts: an unfound one is Secret #N, ?????, no hint")
	_check(String(by["tour"]["value"]) == "Found", "secret gifts: an old find shows Found")


func _secrets(game) -> void:
	## Secrets (easter eggs): the logo's gift is 5% of net worth, paid once
	## per save (a rebirth and a reload keep the mark); each secret found once
	## climbs the Secrets medal ("Secret #1", never how), which is an extra:
	## not in completion, no income bonus.
	_new_game(game, true)
	game.cash = 1.0e6
	game.recalc()
	_check(game.logo_egg_ready() and game.secrets_found().is_empty(), "secrets: a new game has found none")
	var want: float = game.net_worth() * Data.EGG_LOGO_SHARE
	_check(absf(game.logo_egg_amount() - want) < 0.01 and is_equal_approx(Data.EGG_LOGO_SHARE, 0.05), "secrets: the logo gift is 5%% of net worth (%s)" % game.money_short(want))
	var c0: float = game.cash
	var got: float = game.claim_logo_egg(game.logo_egg_amount())
	_check(absf(got - want) < 0.01 and absf(game.cash - c0 - got) < 0.01, "secrets: the gift pays what the sheet said")
	_check(game.claim_logo_egg() == 0.0 and not game.logo_egg_ready(), "secrets: the gift pays once")
	game._check_achievements()
	_check(game.secrets_found().has("logo") and game.achieved.has("secret_1"), "secrets: the logo is a secret and climbs Secrets to Secret #1")
	var plain := 0
	for k in game.achieved:
		if not String(k).begins_with("secret_"):
			plain += 1
	_check(is_equal_approx(game.ach_bonus(), minf(Data.ACH_BONUS_CAP, Data.ACH_BONUS * float(plain))) and "secrets" in Data.MEDALS_EXTRA and game.reward_for("ach:secret_1").is_empty(), "secrets: no income bonus, no cash, not in completion")
	_check(not game.find_secret("logo") and not game.find_secret("nope"), "secrets: each counts once; unknown ids do nothing")
	var ttl := ""
	for a in game.achievements():
		if String(a["m"]) == "secrets":
			ttl += String(a["title"]) + "|"
	_check(ttl.begins_with("Secret #1|Secret #2") and String(Data.ACH_HOW["secrets"]).find("logo") < 0, "secrets: the list says Secret #1, #2, ... and never how")
	game.apply_offline(Data.EGG_AWAY_S + 60.0)
	_check(game.secrets_found().has("away"), "secrets: back after a week away")
	var back: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	var bc: Dictionary = back["counters"]
	_check(float(bc.get("egg_logo", 0.0)) > 0.0 and float(bc.get("secret_logo", 0.0)) > 0.0 and float(bc.get("secret_away", 0.0)) > 0.0 and game.save_problem(back) == "", "secrets: saved as plain numbers in counters (no new field)")
	game.cash = 1.0e15
	game.recalc()
	var rbn: int = game.rebirths()
	game.do_rebirth()
	var sf: Dictionary = game.secrets_found()
	_check(game.rebirths() == rbn + 1 and game.logo_egg_ready() and sf.has("logo") and sf.has("away"), "secrets: a rebirth keeps them found, and the logo's gift comes back for the new run (%d rebirths, %s)" % [game.rebirths(), str(sf.keys())])
	_secret_gifts(game)
	# Hidden spots: N taps in a row find each once; slow taps and scrolls never do.
	var spots := {"sun": 9, "moon": 9, "bin": 5, "corner": 5, "coin": 8, "casino": 7, "notes": 5, "rival": 5}
	var found_all := true
	for id in spots:
		SecretSpot.reset(id)
		var ok: bool = not game.secrets_found().has(id)
		var t0 := 1000000
		for i in range(int(spots[id]) - 1):
			ok = ok and not SecretSpot.hit(id, int(spots[id]), t0 + i * 300)
		ok = ok and not game.secrets_found().has(id) and SecretSpot.hit(id, int(spots[id]), t0 + 4000) == false   # a slow tap restarts
		SecretSpot.reset(id)
		for i in range(int(spots[id]) - 1):
			SecretSpot.hit(id, int(spots[id]), t0 + 9000 + i * 300)
		ok = ok and SecretSpot.hit(id, int(spots[id]), t0 + 9000 + (int(spots[id]) - 1) * 300) and game.secrets_found().has(id)
		for i in range(int(spots[id])):   # never twice
			ok = ok and not SecretSpot.hit(id, int(spots[id]), t0 + 20000 + i * 300)
		found_all = found_all and ok
	_check(found_all, "secrets: each hidden spot is found by its taps in a row, once, and never by slow taps")
	var spot := SecretSpot.new()
	spot.id = "bin"
	spot.taps = 2
	SecretSpot.reset("bin")
	var before := int(SecretSpot._n.get("bin", 0))
	var dn := InputEventMouseButton.new()
	dn.button_index = MOUSE_BUTTON_LEFT
	dn.pressed = true
	dn.position = Vector2(5, 5)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(5, 60)   # a scroll, not a tap
	spot._gui_input(dn)
	spot._gui_input(up)
	_check(int(SecretSpot._n.get("bin", 0)) == before, "secrets: a scroll wobble over a hidden spot does not count")
	spot.free()
	_check(Data.SECRETS.size() == 13 and Data.SECRETS.size() >= 5, "secrets: thirteen in all (ids are never renamed)")
	_check(Data.EGG_COMBO > Data.COMBO_FULL and Data.EGG_COMBO >= 400, "secrets: In the zone asks for a combo past full combo (%d)" % Data.EGG_COMBO)
	# Goals say plainly what to do and where: every goal kind has a how line.
	var gids: Array = ["taps", "boost", "invest", "units", "expand", "sun", "deal", "earn", "service", "job", "item", "level", "wheel", "record", "edit", "upload"]
	for m in Data.MONTHLY_POOL:
		gids.append(String(m[0]))
	for ev in Data.CITY_EVENTS:
		for cg in ev[1]:
			gids.append(String(cg[0]))
	var how_ok := true
	for gid in gids:
		var hw: String = Data.goal_how(String(gid))
		how_ok = how_ok and hw != "" and hw.find("%") < 0 and hw.find("\u2014") < 0
	_check(how_ok, "goals: every daily, weekly, monthly and city event goal has a plain how line")
	_check(Data.goal_how("deal").find(str(int(Data.DEAL_EVERY_MIN[0]))) >= 0, "goals: the deal line reads its timing from Data")
	_new_game(game, true)


func _tapnums(game) -> void:
	## 1.9.2 (owner: "the upgrade said +£700, I only got £1,200"): the Level
	## gain is shown on the chip's basis (boost on or off, no combo), so the
	## tap after buying pays exactly before + gain. The chip no longer counts
	## the combo, which a pause or a buy breaks.
	for boosted in [false, true]:
		_new_game(game, true)
		game.cash = 1.0e9
		game.recalc()
		if boosted:
			game.boost_until = game.now() + 60.0
		var mult: float = game.BOOST_MULT if boosted else 1.0
		var lv: int = game.level
		var before: float = game.tap_value() * mult
		game.level = lv + 1
		var after: float = game.tap_value() * mult
		game.level = lv
		var gain := after - before
		_check(game.level_up(), "taps: level up")
		var v: float = game.tap(1.0)
		if game.last_tap_crit:
			v /= game.crit_mult()
		_check(absf(v - (before + gain)) <= maxf(0.01, v * 1e-9), "taps: the next tap pays the shown %s + %s = %s (boost %s, paid %s)" % [game.money_short(before), game.money_short(gain), game.money_short(before + gain), "on" if boosted else "off", game.money_short(v)])
	var src := FileAccess.get_file_as_string("res://scripts/earn_page.gd")
	_check(src.contains("Game.money_short(shown) + \" a tap\"") and src.contains("var nv := _tap_at(lv + 1) * k"), "taps: the chip has no combo in it, and Level's gain uses the chip's basis")
	_new_game(game, true)


func _cloud(game) -> void:
	## Cloud save (1.9): codes read as the server reads them; only a good
	## answer counts (a backup code, or a code of the right shape); every
	## failure says so calmly and changes nothing; hidden with no server set.
	var CS = load("res://scripts/cloud_save.gd")
	_check(CS.norm_code("abcde-fghjk") == "ABCDEFGHJK" and CS.norm_code(" oo1il uvwxy ") == "00111VVWXY" and CS.norm_code("short") == "" and CS.norm_code("ABCDE-FGHJK!") == "", "cloud: codes read the way people type them, as the server does")
	_check(CS.pretty("ABCDEFGHJK") == "ABCDE-FGHJK", "cloud: shown as ABCDE-FGHJK")
	var ok_save: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"code": "ABCDEFGHJK", "days": 90}).to_utf8_buffer(), "code")
	var odd_code: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"code": "abc"}).to_utf8_buffer(), "code")
	var ok_load: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"data": game.BACKUP_PREFIX + "1:AAAA"}).to_utf8_buffer(), "data")
	var not_sol: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"data": "<html>"}).to_utf8_buffer(), "data")
	_check(bool(ok_save["ok"]) and String(ok_save["value"]) == "ABCDEFGHJK" and not bool(odd_code["ok"]) and bool(ok_load["ok"]) and not bool(not_sol["ok"]), "cloud: only a code of the right shape or a Sol backup code is taken")
	var offline: Dictionary = CS.read(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray(), "data")
	var gone: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 404, JSON.stringify({"error": "not_found"}).to_utf8_buffer(), "data")
	var many: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 429, JSON.stringify({"error": "too_many"}).to_utf8_buffer(), "data")
	var junk: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 502, "Bad gateway".to_utf8_buffer(), "code")
	_check(not bool(offline["ok"]) and String(offline["value"]).contains("Nothing changed") and String(gone["value"]).contains("No save with that code") and String(many["value"]).contains("Too many") and String(junk["value"]).contains("Nothing changed"), "cloud: offline, unknown code, too many tries and a broken answer all say so calmly")
	_check(CS.on() == (Data.CLOUD_URL != "") and (Data.CLOUD_URL == "" or (Data.CLOUD_URL.begins_with("https://") and not Data.CLOUD_URL.ends_with("/"))), "cloud: on only with a server address (https, no slash at the end)")
	# The web switches (1.9) are off everywhere but a browser: phones and the PC never change.
	var WH = load("res://scripts/web_host.gd")
	_check(load("res://scripts/saves_page.gd").file_name({"year": 2026, "month": 3, "day": 7}) == "sol-game-2026-03-07.txt", "web: a game saved to a file is named by its date only (1.10 D2)")
	_check(not WH.on() and not WH.wide() and WH.origin() == "" and CS.base() == Data.CLOUD_URL, "web: off outside a browser (layout, away rules and cloud address unchanged)")
	# One code per game (CloudSync): kept in its own file per slot, never in the save;
	# a new game in the slot isn't linked; forget unlinks; the status line says when.
	var SY = load("res://scripts/cloud_sync.gd")
	SY.forget()
	_check(SY.link().is_empty() and SY.status_line() == "Not saved to the cloud yet", "cloud: a game starts with no code")
	SY.set_link("abcde-fghjk")
	var lk: Dictionary = SY.link()
	_check(String(lk.get("code", "")) == "ABCDEFGHJK" and bool(lk["auto"]) and SY.status_line().begins_with("ABCDE-FGHJK · saved"), "cloud: a code is kept for this game, kept up to date by default (%s)" % SY.status_line())
	_check(not JSON.stringify(game.to_dict()).contains("ABCDEFGHJK") and not game.backup_code().contains("ABCDEFGHJK"), "cloud: the code is never in the save or a backup code")
	SY.set_auto(false)
	_check(not bool(SY.link()["auto"]), "cloud: Keep it up to date can be turned off")
	var keep_start: float = game.started_at
	game.started_at = keep_start + 1000.0
	_check(SY.link().is_empty(), "cloud: a new game in this slot isn't linked to the old game's code (never overwrites it)")
	game.started_at = keep_start
	# 1.10 D1: no silent overwrites. The device keeps the number of the cloud
	# save it last matched; a "newer" answer keeps the cloud's facts as an
	# open choice (status line says so) until a save or restore matches again.
	var newer: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 409, JSON.stringify({"error": "newer", "cloud": {"n": 5}}).to_utf8_buffer(), "code")
	_check(not bool(newer["ok"]) and String(newer["value"]) == CS.NEWER, "cloud: a newer cloud save is told apart from a failure")
	SY.set_link("abcde-fghjk", true, 4)
	_check(SY.seen() == 4 and SY.conflict().is_empty(), "cloud: the link keeps the save number this device matched (4)")
	SY._set_conflict({"n": 5, "play": 7200, "worth": 3.0e9, "rb": 2, "at": 1.7e9, "name": "Sam"})
	var cf: Dictionary = SY.conflict()
	_check(int(cf.get("n", 0)) == 5 and not cf.has("name") and SY.status_line().contains("choose") and SY.facts_text(cf).contains("2 rebirths"), "cloud: the cloud's newer facts wait as a choice (%s)" % SY.facts_text(cf))
	_check(not JSON.stringify(game.to_dict()).contains("conflict") and SY.facts_text({}).begins_with("Saved before"), "cloud: the choice lives beside the save, never in it; old saves say they have no details")
	var fn: Dictionary = SY.facts_now()
	_check(fn.keys().size() == 3 and (fn["worth"] is float) and (fn["rb"] is int) and (fn["play"] is int), "cloud: a save's facts are three numbers only")
	SY.set_link("abcde-fghjk", true, 6)
	_check(SY.conflict().is_empty() and SY.seen() == 6, "cloud: matching the cloud again closes the choice")
	SY.forget()
	_check(SY.link().is_empty(), "cloud: Stop using this code unlinks it")
	var UP = load("res://scripts/updater.gd")
	_check(UP.web_version_of('{"version": "1.9.2"}') == "1.9.2" and UP.web_version_of('{"version": "<b>"}') == "" and UP.web_version_of("oops") == "", "web: the version file is read only when it holds a version")
	# What goes up is the backup code.
	var up: String = game.backup_code()
	_check(up.begins_with(game.BACKUP_PREFIX) and up.length() < 900000, "cloud: the upload is the backup code, under the server's size limit (%d characters)" % up.length())
	# 1.12: the cloud keeps the SOL1 code (its server takes only that); what
	# comes back from it still restores, after short codes came in.
	var got: Dictionary = CS.read(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"data": up}).to_utf8_buffer(), "data")
	var guard_was: bool = game.restore_guard
	game.restore_guard = false
	_check(bool(got["ok"]) and String(got["value"]) == up and game.restore_code(String(got["value"])), "cloud: a save that comes back from the cloud restores (round trip)")
	game.restore_guard = guard_was


func _choices(game) -> void:
	## 1.12.x fun pass, real choices: demand (a few owned companies earn more
	## or less for a few hours, chosen by the clock and the save's seed) and
	## Compare (the quickest paybacks, from Smart spend's numbers; the row's
	## price is the price paid and its payback is price / the income added).
	_new_game(game, true)
	game.cash = 1.0e15
	var ids: Array = []
	for b in Data.BUSINESSES.slice(0, Data.DEMAND_MIN - 1):
		game.open_business(String(b["id"]), "Test")
		ids.append(String(b["id"]))
	game.recalc()
	_check(game.demand().is_empty() and game.demand_tag(ids[0]) == "", "choices: no demand below %d companies" % Data.DEMAND_MIN)
	for b in Data.BUSINESSES.slice(Data.DEMAND_MIN - 1, 8):
		game.open_business(String(b["id"]), "Test")
	game.sim_time = 1.8e9
	game.recalc()
	var dm: Dictionary = game.demand()
	var hot := 0
	var slow := 0
	for id in dm.keys():
		_check(game.biz.has(id), "choices: demand only picks owned companies")
		if float(dm[id]) > 1.0:
			hot += 1
		else:
			slow += 1
	_check(hot == Data.DEMAND_HOT_N and slow == Data.DEMAND_SLOW_N, "choices: %d in demand and %d quiet (%s)" % [hot, slow, str(dm)])
	var qid := ""
	var qbest := INF
	for id in game.biz.keys():
		game.demand_hold = true
		for o in game.smart_biz_opts(id, game.MONEY_MAX):
			if float(o[0]) < qbest:
				qbest = float(o[0])
				qid = String(id)
		game.demand_hold = false
	_check(game.demand_tag(qid) == "Quiet", "choices: the quickest-paying company (%s) is the quiet one" % qid)
	var hid := ""
	for id in dm.keys():
		if float(dm[id]) > 1.0:
			hid = String(id)
	var plain: float = game.biz_income(hid) / Data.DEMAND_HOT
	_check(is_equal_approx(game.demand_mult(hid), Data.DEMAND_HOT) and game.demand_tag(hid) == "In demand", "choices: in demand pays x%.1f" % Data.DEMAND_HOT)
	game.sim_time += game.demand_left_s() - 1.0
	_check(str(game.demand()) == str(dm), "choices: the same picks until the window ends")
	var changed := false
	for k in 8:
		game.sim_time += Data.DEMAND_H * 3600.0
		game.recalc()
		if str(game.demand()) != str(dm):
			changed = true
	_check(changed, "choices: demand moves through the day")
	_check(game.demand_left_s() > 0.0 and game.demand_left_s() <= Data.DEMAND_H * 3600.0, "choices: the next change is within %d h" % int(Data.DEMAND_H))
	_check(plain > 0.0, "choices: the plain income is there")
	# Compare: sorted, and the shown numbers are the paid numbers.
	var opts: Array = game.compare_options(6)
	var sorted := opts.size() >= 2
	for i in range(1, opts.size()):
		sorted = sorted and float(opts[i]["hours"]) >= float(opts[i - 1]["hours"])
	_check(sorted, "choices: Compare lists %d buys, quickest first" % opts.size())
	var unit_ok := false
	for d in opts:
		var o: Array = d["o"]
		if not d.has("run_n"):
			_check(is_equal_approx(float(d["hours"]) * float(d["gain"]), float(d["price"])), "choices: %s's payback is its price / its gain" % String(d["name"]))
		if String(o[1]) == "unit" and not unit_ok:
			var id := String(o[2])
			_check(is_equal_approx(float(d["price"]), game.unit_price(id)), "choices: a unit row shows the unit's price")
			var c0: float = game.cash
			var i0: float = game.biz_income(id)
			_check(game.compare_buy(o), "choices: Compare buys the row")
			_check(is_equal_approx(c0 - game.cash, float(d["price"])), "choices: the price shown is the price paid (%s)" % game.money_short(float(d["price"])))
			_check(absf((game.biz_income(id) - i0) - float(d["gain"])) <= float(d["gain"]) * 1e-6, "choices: the income added is the gain shown (%s/h)" % game.money_short(float(d["gain"])))
			unit_ok = true
	_check(unit_ok, "choices: a unit was among the best buys")
	_compare_r7(game)
	game.cash = 0.0
	var o0: Array = game.compare_options(1)
	_check(o0.size() == 1 and not bool(o0[0]["can"]) and not game.compare_buy(o0[0]["o"]), "choices: no buy without the money")
	game.sim_time = -1.0
	game.recalc()


func _compare_r7(game) -> void:
	## r7: Compare said a new company, or a unit near a milestone, adds 2 to 3
	## times what the one buy really adds: every row's gain is now measured.
	var ComparePage = load("res://scripts/compare_page.gd")
	var keep: Dictionary = game.biz.duplicate(true)
	var kept_cash: float = game.cash
	var fid: String = String(game.biz.keys()[1])
	game.biz[fid]["stage"] = 5
	game.biz[fid]["units"] = 23
	game.cash = 1.0e15
	game.recalc()
	var seen := {}
	for d in game.compare_options(60):
		var o: Array = d["o"]
		var kind := String(o[1])
		if not kind in ["unit", "open", "step"]:
			continue
		var b0: Dictionary = game.biz.duplicate(true)
		var c0: float = game.cash
		game.demand_hold = true
		game.recalc()
		var i0: float = game.business_per_hour()
		var one: Dictionary = {}
		for e in game.compare_options(60):
			if e["o"][1] == o[1] and e["o"][2] == o[2]:
				one = e
		if not one.is_empty() and game.compare_buy(one["o"]):
			game.recalc()
			var got: float = game.business_per_hour() - i0
			_check(absf(got - float(one["gain"])) <= absf(got) * 0.01, "r7 compare: %s %s adds what it says (%s, paid %s)" % [kind, String(o[2]), game.money_short(float(one["gain"])), game.money_short(got)])
			if one.has("run_n"):
				seen[kind] = true
				var words: String = ComparePage.buy_words(one)
				_check(words.contains(game.money_short(float(one["gain"]))) and words.contains(game.money_short(float(one["run_price"]))) and float(one["run_price"]) > float(one["price"]), "r7 compare: %s says the run it pays back with (%s)" % [kind, words])
				if kind == "unit":
					game.buy_units(String(o[2]), int(one["run_n"]) - 1)
					game.recalc()
					var all: float = game.business_per_hour() - i0
					_check(absf(float(one["run_price"]) / all - float(one["hours"])) <= float(one["hours"]) * 0.01, "r7 compare: the units up to the milestone pay back in the hours shown")
		game.demand_hold = false
		game.biz = b0
		game.cash = c0
		game.recalc()
	_check(seen.has("unit") and seen.has("open"), "r7 compare: a unit near a milestone and a new company were both checked")
	game.biz = keep
	game.cash = kept_cash
	game.recalc()


func _c3(game) -> void:
	_rent_r7(game)
	## C3 (1.9): megaprojects. Shut until every company is owned; one stage at
	## a time, paid then built, with the perk picked from the project's two
	## and paid once built; the money counts in net worth; a finished project
	## is a medal; saved, migrated and cleared by a rebirth.
	_new_game(game, true)
	_check(not game.mega_open() and game.mega_next().is_empty() and not game.mega_buy("biz"), "c3: shut before every company is owned")
	game.cash = 1.0e18
	for b in Data.BUSINESSES:
		game.open_business(String(b["id"]), "Test %s" % String(b["id"]))
	game.recalc()
	var nx: Dictionary = game.mega_next()
	_check(game.mega_open() and int(nx.get("i", -1)) == 0 and int(nx["stage"]) == 0 and is_equal_approx(float(nx["cost"]), Data.MEGA_BASE), "c3: opens with every company: %s stage 1 for %s" % [String(Data.MEGAPROJECTS[0]["name"]), game.money_short(float(nx.get("cost", 0.0)))])
	var p0: Array = Data.MEGAPROJECTS[0]["perks"]
	var other := ""
	for k in Data.MEGA_PERKS.keys():
		if not k in p0:
			other = String(k)
	_check(other == "" or not game.mega_buy(other), "c3: a perk the project doesn't offer can't be picked")
	game.cash = float(nx["cost"]) * 0.5
	game.recalc()
	_check(not game.mega_buy(String(p0[0])), "c3: not without the money")
	game.cash = float(nx["cost"]) * 2.0
	game.recalc()
	var nw0: float = game.net_worth()
	var stat := "biz" if "biz" in p0 else String(p0[0])
	var inc0: float = game.biz_income("shop")
	_check(game.mega_buy(stat) and game.mega_building() and game.mega_next().is_empty() and not game.mega_buy(stat), "c3: one stage at a time")
	_check(absf(game.net_worth() - nw0) < nw0 * 1e-9 and is_equal_approx(game.cash, float(nx["cost"])), "c3: what is paid counts in net worth (building never lowers it)")
	_check(is_equal_approx(game.biz_income("shop"), inc0) and absf(game.mega_left() - Data.MEGA_BUILD_H[0] * 3600.0) < 5.0, "c3: the perk waits for the build (%s left)" % UI.dur(game.mega_left()))
	var id0 := String(Data.MEGAPROJECTS[0]["id"])
	_check(load("res://scripts/mega_page.gd").building_text(id0) == "Building: " + load("res://scripts/mega_page.gd").perk_text(stat), "r7 c3: the page says the perk being built (%s)" % load("res://scripts/mega_page.gd").building_text(id0))
	# r7: a clock set ahead (its time away held back) and then put right never
	# leaves a stage waiting longer than it takes to build.
	game.mega_hold(7.0 * 86400.0)
	game.mega_tick()
	_check(absf(game.mega_left() - game.mega_build_s(0)) < 5.0, "r7 c3: a clock put back leaves at most the stage's own time (%s)" % UI.dur(game.mega_left()))
	game.mega[id0]["until"] = game.now() - 1.0
	game.mega_tick()
	game.recalc()
	var amt := float(Data.MEGA_PERKS[stat][1])
	_check(game.mega_stage(0) == 1 and not game.mega_building() and is_equal_approx(game.mega_x(stat), 1.0 + amt) and absf(game.biz_income("shop") - inc0 * (1.0 + amt if stat == "biz" else 1.0)) < inc0 * 1e-9, "c3: built: %s pays from now (shop %s to %s)" % [load("res://scripts/mega_page.gd").perk_text(stat), game.money_short(inc0), game.money_short(game.biz_income("shop"))])
	for st in range(1, Data.MEGA_STAGES):
		game.cash = game.mega_cost(0, st)
		var pl0: float = game.mega_project_left()
		game.mega_buy(String(p0[1]))
		var pl_want := 0.0
		for j in range(st, Data.MEGA_STAGES):
			pl_want += float(Data.MEGA_BUILD_H[j]) * 3600.0
		_check(game.mega_finishing() == (st == Data.MEGA_STAGES - 1) and absf(pl0 - pl_want) < 1.0 and absf(game.mega_project_left() - pl_want) < 5.0, "c3: stage %d: %s of building left in the project, finishing only on the last" % [st + 1, UI.dur(game.mega_project_left())])
		game.mega[id0]["until"] = game.now() - 1.0
		game.mega_tick()
	game.recalc()
	game._check_achievements()
	_check(game.megas_done() == 1 and game.metric("megas") == 1.0 and game.achieved.has("mega_1") and game.mega_current() == 1, "c3: four stages finish it: a medal, and the next project opens")
	_check(load("res://scripts/mega_page.gd").status_line().contains(String(Data.MEGAPROJECTS[1]["name"])), "c3: the page names the next one")
	# The building left, against how long your runs last (none yet: just the first part).
	var mp_s = load("res://scripts/mega_page.gd")
	var runs_was = game.rebirth.get("runs", [])
	game.rebirth["runs"] = []
	var tl0 := String(mp_s.time_line())
	game.rebirth["runs"] = [[4.2, 1], [14.0, 2], [6.1, 3], [5.9, 4]].map(func(x): return {"n": x[1], "days": x[0], "gain": 1.0, "pts": 1, "tw": 0, "at": 1.0})
	var tl1 := String(mp_s.time_line())
	game.rebirth["runs"] = runs_was
	_check(tl0 == "3d 12h of building left in all." and tl1 == "3d 12h of building left in all. Your runs last about 6 days. This is day %d." % (int(game.run_age() / 86400.0) + 1), "c3: the page sets the building left beside your last three runs (%s)" % tl1)
	# Saved, cleaned and migrated.
	var back: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	var clean: Dictionary = game.mega_clean(back["mega"])
	_check(int((clean[id0] as Dictionary)["stage"]) == Data.MEGA_STAGES and (clean[id0]["perks"] as Array).size() == Data.MEGA_STAGES, "c3: saved and read back")
	var junk: Dictionary = game.mega_clean({"port": {"perks": ["biz", "nope", 3], "until": "x", "paid": -5}, "evil": {}})
	_check(junk.size() == 1 and int(junk["port"]["stage"]) == 1 and float(junk["port"]["until"]) == 0.0 and float(junk["port"]["paid"]) == 0.0, "c3: a damaged record is cleaned (%s)" % str(junk))
	var old: Dictionary = back.duplicate(true)
	old.erase("mega")
	old["version"] = 42
	game._migrate(old)
	_check(int(old["version"]) == game.SAVE_VERSION and typeof(old.get("mega")) == TYPE_DICTIONARY and (old["mega"] as Dictionary).is_empty() and game._version_floor({"mega": {}}) >= 43, "c3: a v42 save gets none started")
	# 1.10 (owner): a clock set forward 3 days builds for the away cap only.
	var nx1: Dictionary = game.mega_next()
	game.cash = float(nx1["cost"])
	game.mega_buy(String((nx1["perks"] as Array)[0]))
	var left1: float = game.mega_left()
	var cap_s: float = game.offline_cap_h() * 3600.0
	if game.sim_time >= 0.0:
		game.sim_time += 3.0 * 86400.0   # the clock moves on (left there: a clock set back is its own case)
	else:
		game.test_clock_s += 3.0 * 86400.0
	game.apply_offline(3.0 * 86400.0)
	var left2: float = game.mega_left()
	_check(left1 > cap_s and game.mega_building() and absf(left2 - (left1 - cap_s)) < 120.0, "1.10: a clock 3 days on builds for the away cap only (%s left, was %s)" % [UI.dur(left2), UI.dur(left1)])
	# A rebirth clears them (the medal and the count stay).
	game.cash = 1.0e18
	game.recalc()
	game.do_rebirth()
	_check(game.mega.is_empty() and game.megas_done() == 0 and game.metric("megas") == 1.0 and game.achieved.has("mega_1"), "c3: a rebirth clears them; the medal stays")
	_new_game(game, true)


func _p1114(game) -> void:
	## 1.11.4 audit fixes: the service hint says what a service adds now;
	## a merger and a megaproject stage read as next steps; a jackpot rolled
	## but not paid is paid by a rebirth, never dropped; selling an item takes
	## its goal count back.
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Sam's Shop")
	game.recalc()
	var full: int = game.service_gain_pct("shop")
	_check(full == int(round(Data.WELL_KEPT * (1.0 - game.well_kept("shop")) * 100.0)) and full <= int(round(Data.WELL_KEPT * 100.0)), "p1114: the service hint's gain is the well-kept bonus still missing (+%d%%)" % full)
	_check(game._buy_text([0.0, "merge", "holding", 1.0]) == "Merge into Sol Holdings", "p1114: a ready merger reads as a next step (%s)" % game._buy_text([0.0, "merge", "holding", 1.0]))
	game.casino["jp_due"] = 500.0
	var chips0: float = game.chips()
	game.settle_jackpot()
	_check(absf(game.chips() - chips0 - 500.0) < 0.01 and float(game.casino["jp_due"]) == 0.0, "p1114: settle_jackpot pays what is waiting into chips")
	var src: String = FileAccess.get_file_as_string("res://scripts/game_state.gd")
	var rb_at := src.find("func do_rebirth() -> int:")
	_check(rb_at > 0 and src.find("_jackpot_take()", rb_at) > 0 and src.find("_jackpot_take()", rb_at) < src.find("_rake_rebirth()", rb_at), "p1114: the jackpot comes to cash before anything resets")
	_new_game(game, true)
	game.cash = 1.0e6
	var col: String = String(Data.COLLECTIONS[0]["id"]) if typeof(Data.COLLECTIONS[0]) == TYPE_DICTIONARY else ""
	if col != "":
		game.cash = 1.0e12
		if not game.daily.has("tasks"):
			game.daily["tasks"] = []
		(game.daily["tasks"] as Array).append({"id": "item", "text": "Buy 3 items", "progress": 0.0, "goal": 3.0, "done": false})
		var before := -1.0
		for t in game.daily.get("tasks", []):
			if String(t["id"]) == "item" and not bool(t["done"]):
				before = float(t["progress"])
		if game.buy_item(col, 0):
			game.sell_item(col, 0)
			var after := -2.0
			for t in game.daily.get("tasks", []):
				if String(t["id"]) == "item" and not bool(t["done"]):
					after = float(t["progress"])
			_check(after == before, "p1114: buying and selling an item leaves an item goal where it was (%s, %s)" % [str(before), str(after)])


	# Save v49: an upgraded save's videos keep their views and pay (luck 1)
	# and a running edit needs half the time left; a reload keeps the luck.
	_new_game(game, true)
	var old48 = JSON.parse_string(JSON.stringify(game.to_dict()))
	old48["version"] = 48
	old48["videos"] = [{"id": 7, "topic": "gaming", "len": 2, "q": 70, "state": "editing", "work": 240.0, "left": 120.0},
		{"id": 8, "topic": "tech", "len": 1, "q": 60, "state": "live", "pot": 5000.0, "rpm": 2.0, "views": 100.0}]
	var mig49: Dictionary = game._migrate(old48)
	var ve: Dictionary = mig49["videos"][0]
	var vl: Dictionary = mig49["videos"][1]
	_check(int(mig49["version"]) == game.SAVE_VERSION and float(ve["lk"]) == 1.0 and float(ve["left"]) == 60.0 and float(ve["work"]) == 120.0 and float(vl["lk"]) == 1.0 and float(vl["pot"]) == 5000.0 and float(vl["rpm"]) == 2.0,
		"p1114: v48 to v49: luck 1 on old videos, views and pay kept, a running edit's time halved")
	var cleaned: Array = game._vids_clean(mig49["videos"])
	_check(cleaned.size() == 2 and float(cleaned[1]["lk"]) == 1.0, "p1114: the upgraded videos pass the save's clean-up")
	var junk_lk: Array = game._vids_clean([{"id": 9, "topic": "tech", "len": 1, "q": 60, "state": "live", "lk": 99.0}, {"id": 10, "topic": "tech", "len": 1, "q": 60, "state": "live"}])
	_check(float(junk_lk[0]["lk"]) == float(Data.VID_LUCK_CLAMP[1]) and float(junk_lk[1]["lk"]) == 1.0, "p1114: a damaged luck is clamped, a missing one loads as 1")


func _lf_cap_clock(game) -> void:
	## A clock pulled back keeps what today's Landfall pay already took.
	_new_game(game, true)
	var today: int = game._today()
	game.lf["ph"] = Data.LF_DAY_CAP_H
	game.lf["ph_day"] = today + 2
	game._lf_days_to(today)
	_check(game.lf_cap_left() == 0.0 and game.lf_quote("hard", 1) == 0.0, "lf: pulling the clock back doesn't free the day's pay cap")
	# r8: nor does an hour back over midnight (_lf_days_to waits for a week).
	game.lf["ph_day"] = today + 1
	_check(game.lf_cap_left() == 0.0 and game.lf_quote("hard", 1) == 0.0, "lf: a clock set back over midnight doesn't free the day's pay cap")
	# r8: an open match keeps its age, so a win after a small step back pays.
	game.lf["ph"] = 0.0
	game.sim_time = -1.0
	game._pc_grant(["landfall"])
	game.lf_start("hard")
	game.lf["open"]["at"] = game.now() + 3600.0 - 120.0
	game._last_now = game.now() + 3600.0
	game._process(0.01)
	_check(absf(game.now() - float(game.lf["open"]["at"]) - 120.0) < 2.0 and bool(game.lf_finish("hard", 1, false, 4)["ok"]), "lf: a clock set back mid-match keeps the match's age, and the win pays")


func _lf_allied_pay(game) -> void:
	## r8: a Hard win shared with an ally pays each of you half of 1st prize,
	## and still counts as a win. Easy, Normal and team games pay in full.
	_new_game(game, true)
	game._pc_grant(["landfall"])
	for d in [["hard", true, 0.5], ["hard", false, 1.0], ["normal", true, 1.0]]:
		game.lf["ph"] = 0.0
		game.lf_start(d[0])
		game.lf["open"]["at"] = game.now() - 120.0
		var want: float = game.lf_income() * float(Data.LF_PAY_MIN[d[0]][0]) / 60.0 * d[2]
		var wins0 := int(game.lf["wins"].get(d[0], 0))
		_check(absf(game.lf_quote(d[0], 1, false, d[1]) - want) < 0.01, "lf: the quote for a win on %s%s is what is paid" % [d[0], " with an ally" if d[1] else ""])
		var r: Dictionary = game.lf_finish(d[0], 1, false, 5, {"allied": d[1]})
		_check(bool(r["ok"]) and absf(float(r["pay"]) - want) < 0.01 and int(game.lf["wins"].get(d[0], 0)) == wins0 + 1, "lf: a win on %s%s pays %d%% of 1st prize and counts as a win" % [d[0], " with an ally" if d[1] else "", int(d[2] * 100.0)])


func _lf_prefs(game) -> void:
	## Landfall remembers the troop share (5 to 100%, steps of 5) and the map
	## size; a save keeps both, junk is cleaned, an old save gets the defaults.
	_new_game(game, true)
	_check(game.lf_send() == Data.LF_SEND_DEFAULT and game.lf_size() == "small", "lf prefs: defaults")
	game.lf_set_send(47)
	game.lf_set_size("large")
	_check(game.lf_send() == 45 and game.lf_size() == "large", "lf prefs: send rounds to a step, size kept")
	game.lf_set_send(0)
	_check(game.lf_send() == Data.LF_SEND_MIN, "lf prefs: never under the least share")
	game.lf_set_size("huge")
	_check(game.lf_size() == "large", "lf prefs: an unknown size is ignored")
	var c: Dictionary = game.lf_clean({"send": 300, "size": "tiny"})
	_check(int(c.send) == 100 and str(c.map) == "island", "lf prefs: a bad saved record is cleaned")
	var old := {"version": 51, "lf": {"played": 2}}
	var m: Dictionary = game._migrate(old)
	_check(int(m.lf.send) == Data.LF_SEND_DEFAULT and str(m.lf.map) == "island" and not m.lf.has("size"), "lf prefs: v51 save gets the defaults")


func _lf_play(game, diff: String, place: int, out: bool, players: int, info := {}, new_day := true) -> Dictionary:
	## One match through the real calls (a new day first unless told not to).
	if new_day:
		game.sim_time += 86400.0
	game.lf_start(diff)
	game.sim_time += Data.LF_MIN_S + 1.0
	return game.lf_finish(diff, place, out, players, info)


func _lf112(game) -> void:
	## 1.12: Landfall's levels. The curve rises from level 1 to 100; the XP
	## quoted is the XP paid (parts add up); the first win of the day adds its
	## bonus once; a practice match gives a quarter; locked maps, modes and
	## looks are refused; perks and the income bonus are capped (perks halved
	## on Hard) and the income bonus never reaches rewards, caps or loans;
	## ranks rise and fall (never under 0); challenges finish once and pay
	## once; an old v52 save migrates; a rebirth keeps the lot; a refused
	## finish gives nothing.
	_new_game(game, true)
	var keep_sim: float = game.sim_time
	game.sim_time = 1.8e9
	var day0: int = game._today()
	game.sim_time = float(day0) * 86400.0 + 43200.0 - float(game._tz_bias_min) * 60.0 + 86400.0
	game.cash = 1.0e6
	game.open_business("shop", "Sam's Shop")
	game.recalc()
	game._pc_grant(["landfall"])
	# The curve.
	var mono := true
	var exact := true
	for lv in range(1, Data.LF_MAX_LEVEL):
		if game.lf_xp_for(lv + 1) <= game.lf_xp_for(lv):
			mono = false
		if game.lf_level_for(game.lf_xp_for(lv)) != lv or game.lf_level_for(maxi(0, game.lf_xp_for(lv + 1) - 1)) != lv:
			exact = false
	_check(mono and exact and game.lf_xp_for(1) == 0 and game.lf_level_for(0) == 1 and game.lf_level_for(2000000000) == Data.LF_MAX_LEVEL and game.lf_xp_for(Data.LF_MAX_LEVEL) == game.lf_xp_for(Data.LF_MAX_LEVEL + 5),
		"lf 1.12: the level curve rises from 1 to %d, each level starts where it says" % Data.LF_MAX_LEVEL)
	_check(game.lf_xp_for(10) > 3000 and game.lf_xp_for(10) < 7000 and game.lf_xp_for(50) > 30000 and game.lf_xp_for(50) < 55000 and game.lf_xp_for(100) > 80000 and game.lf_xp_for(100) < 130000,
		"lf 1.12: the curve's pace (level 10 %d, 50 %d, 100 %d XP)" % [game.lf_xp_for(10), game.lf_xp_for(50), game.lf_xp_for(100)])
	var pr0: Dictionary = game.lf_level_progress()
	_check(int(pr0["level"]) == 1 and int(pr0["into"]) == 0 and int(pr0["need"]) == game.lf_xp_for(2) and int(pr0["total"]) == 0, "lf 1.12: a new player is level 1 with none")
	# A shown number is the number paid.
	var info := {"map": "island", "mode": "ffa", "taken": 420, "kos": 2, "builds": 6, "rivals": 4, "won": true}
	game.lf_start("normal")
	var xq: Dictionary = game.lf_xp_quote("normal", 1, false, 5, info)
	var ps := 0
	for pt in xq["parts"]:
		ps += int(pt[1])
	var x0: int = game.lf_xp()
	game.sim_time += Data.LF_MIN_S + 1.0
	var fr: Dictionary = game.lf_finish("normal", 1, false, 5, info)
	_check(bool(fr["ok"]) and int(fr["xp"]) == int(xq["xp"]) and ps == int(xq["xp"]) and game.lf_xp() - x0 == int(fr["xp"]) + int(fr.get("challenge_xp", 0)) and int(xq["xp"]) > 0 and int(xq["xp"]) <= Data.LF_XP_CAP + Data.LF_XP_FIRST_WIN,
		"lf 1.12: the XP quoted (%d) is the XP paid, its parts add up" % int(xq["xp"]))
	var has_first := false
	for pt in xq["parts"]:
		if str(pt[0]) == "First win today":
			has_first = true
	_check(has_first and int(fr["level_from"]) == 1 and int(fr["level_to"]) == game.lf_level(), "lf 1.12: the first win of the day adds its bonus")
	# ...once a day.
	var q2: Dictionary = game.lf_xp_quote("normal", 1, false, 5, info)
	var has2 := false
	for pt in q2["parts"]:
		if str(pt[0]) == "First win today":
			has2 = true
	_check(not has2, "lf 1.12: no second first-win bonus the same day")
	game.lf_start("normal")
	game.sim_time += Data.LF_MIN_S + 1.0
	var x1: int = game.lf_xp()
	var fr2: Dictionary = game.lf_finish("normal", 1, false, 5, info)
	_check(int(fr2["xp"]) == int(q2["xp"]) and game.lf_xp() - x1 >= int(q2["xp"]) and int(fr2["xp"]) < int(fr["xp"]), "lf 1.12: the second win that day pays its quote, less")
	game.sim_time += 86400.0
	var q3: Dictionary = game.lf_xp_quote("normal", 1, false, 5, info)
	_check(int(q3["xp"]) == int(fr["xp"]), "lf 1.12: the bonus is back the next day")
	# Weights: harder, bigger, more rivals and teams pay more; a match is capped.
	var base := {"map": "island", "mode": "ffa", "taken": 200, "kos": 1, "builds": 3, "rivals": 4}
	var ex: int = game.lf_xp_quote("easy", 2, false, 5, base)["xp"]
	var nx: int = game.lf_xp_quote("normal", 2, false, 5, base)["xp"]
	var hx: int = game.lf_xp_quote("hard", 2, false, 5, base)["xp"]
	var cont := base.duplicate()
	cont["map"] = "continent"
	var tm := base.duplicate()
	tm["mode"] = "team"
	var big := {"map": "continent", "mode": "team", "taken": 99999, "kos": 99, "builds": 999, "rivals": 12, "won": true}
	_check(ex < nx and nx < hx and int(game.lf_xp_quote("normal", 2, false, 5, cont)["xp"]) > nx and int(game.lf_xp_quote("normal", 2, false, 5, tm)["xp"]) > nx,
		"lf 1.12: harder, bigger and team matches give more XP (%d, %d, %d)" % [ex, nx, hx])
	_check(int(game.lf_xp_quote("hard", 1, false, 8, big)["xp"]) <= Data.LF_XP_CAP + Data.LF_XP_FIRST_WIN and game.lf_xp_quote("nope", 1, false, 5, base)["xp"] == 0 and int(game.lf_xp_quote("normal", 5, true, 5, {})["xp"]) >= 0,
		"lf 1.12: one match never gives over %d (+ the day's first win)" % Data.LF_XP_CAP)
	# Practice: a quarter.
	var full_q: int = game.lf_xp_quote("normal", 3, false, 5, base)["xp"]
	for _i in Data.LF_PAID_PER_DAY:
		game.lf_start("easy")
		game.lf_abandon()
	var pr_q: int = game.lf_xp_quote("normal", 3, false, 5, base)["xp"]
	_check(game.lf_share_next() == 0.0 and pr_q == int(round(float(full_q) * Data.LF_XP_PRACTICE)) and pr_q > 0, "lf 1.12: a practice match gives a quarter of the XP (%d of %d)" % [pr_q, full_q])
	game.lf_start("normal")
	game.sim_time += Data.LF_MIN_S + 1.0
	var x2: int = game.lf_xp()
	var pq: int = game.lf_xp_quote("normal", 3, false, 5, base)["xp"]
	var pf: Dictionary = game.lf_finish("normal", 3, false, 5, base)
	_check(int(pf["xp"]) == pq and game.lf_xp() - x2 >= pq, "lf 1.12: the practice XP quoted is the practice XP paid")
	# A refused finish gives nothing.
	game.sim_time += 86400.0
	game.lf_abandon()
	var x3: int = game.lf_xp()
	var rp3: int = int(game.lf["rp"])
	var rf1: Dictionary = game.lf_finish("normal", 1, false, 5, info)
	game.lf_start("normal")
	var rf2: Dictionary = game.lf_finish("normal", 1, false, 5, info)
	var rf3: Dictionary = game.lf_finish("hard", 1, false, 5, info)
	_check(not bool(rf1["ok"]) and not bool(rf2["ok"]) and not bool(rf3["ok"]) and int(rf1["xp"]) == 0 and int(rf2["xp"]) == 0 and game.lf_xp() == x3 and int(game.lf["rp"]) == rp3 and not game.lf_open().is_empty(),
		"lf 1.12: a refused finish (none open, too fast, wrong difficulty) gives no XP or rank points")
	game.lf_abandon()
	# Quitting costs what coming last on that map does (r8: it forgot the map).
	var map0 = game.lf["map"]
	for mp in ["island", "archipelago", "continent", "river"]:
		game.lf["xp"] = 1000000
		_check(game.lf_set_map(mp), "lf r8: %s is open" % mp)
		for df in ["normal", "hard"]:
			var lose: int = -game._lf_rp_delta(df, 5, false, 5, {"map": mp, "won": false})
			game.lf["plays"] = 0
			game.lf["rp"] = 100
			game.lf_start(df)
			game.sim_time += Data.LF_MIN_S + 1.0
			game.lf_abandon()
			_check(100 - int(game.lf["rp"]) == lose and lose > 0, "lf r8: quitting %s on %s costs its %d points (%d)" % [df, mp, lose, 100 - int(game.lf["rp"])])
	# A clock put back mid-match: a quit still costs, a win still pays (r8).
	game.lf["map"] = "island"
	game.lf["plays"] = 0
	game.lf["rp"] = 100
	game.lf_start("hard")
	game.sim_time -= 3600.0
	game.lf_abandon()
	_check(int(game.lf["rp"]) == 90, "lf r8: with the clock an hour back a quit still costs its points (%d)" % int(game.lf["rp"]))
	game.lf_start("hard")
	game.sim_time -= 3600.0
	_check(bool(game.lf_finish("hard", 1, false, 5, {"map": "island", "won": true})["ok"]), "lf r8: and a finished match still counts")
	game.lf["plays"] = Data.LF_PAID_PER_DAY + Data.LF_PRACTICE_XP_N + 1
	game.lf["day"] = game._today() + 1
	_check(int(game.lf_xp_quote("normal", 3, false, 5, base)["xp"]) == 0, "lf r8: a clock a day back doesn't lift the practice XP limit")
	game.lf["day"] = game._today()
	game.lf["plays"] = 0
	game.sim_time += 7200.0
	game.lf["map"] = map0
	# Unlocks and looks.
	_new_game(game, true)
	game.sim_time = float(day0) * 86400.0 + 43200.0 - float(game._tz_bias_min) * 60.0 + 3.0 * 86400.0
	game.cash = 1.0e6
	game.open_business("shop", "Sam's Shop")
	game.recalc()
	game._pc_grant(["landfall"])
	var refused: bool = not game.lf_set_map("continent") and not game.lf_set_map("river") and not game.lf_set_map("daily") and not game.lf_set_mode("team") and not game.lf_set_map("nowhere") and not game.lf_set_mode("duel")
	_check(refused and game.lf_map() == "island" and game.lf_mode() == "ffa" and not game.lf_unlocked("port") and not game.lf_unlocked("bombard") and game.lf_unlocked("city") and game.lf_unlock_level("bombard") == Data.LF_UNLOCKS["bombard"],
		"lf 1.12: locked maps and modes are refused at level 1")
	_check(game.lf_set_map("archipelago") and game.lf_size() == "large" and game.lf_set_map("island") and game.lf_size() == "small", "lf 1.12: the island and archipelago are open from the start")
	var lk0: Dictionary = game.lf_look()
	var looks_ok := true
	for slot in Data.LF_LOOK_SLOTS:
		looks_ok = looks_ok and int(Data.LF_LOOKS[slot][0]["lvl"]) == 1 and str(lk0[slot]) == str(Data.LF_LOOKS[slot][0]["id"])
	_check(looks_ok and Data.LF_LOOKS["border"].size() >= 8 and Data.LF_LOOKS["pattern"].size() >= 4 and Data.LF_LOOKS["flag"].size() >= 6 and Data.LF_LOOKS["title"].size() >= 12,
		"lf 1.12: level 1 has a default of each look")
	_check(not game.lf_set_look("border", "gold") and not game.lf_set_look("flag", "nope") and not game.lf_set_look("shape", "sun") and game.lf_set_look("flag", "none") and str(game.lf_look()["border"]) == "sun",
		"lf 1.12: a locked or unknown look is refused")
	game.lf["xp"] = game.lf_xp_for(10)
	_check(game.lf_level() == 10 and game.lf_unlocked("port") and game.lf_unlocked("team") and game.lf_unlocked("bombard") and game.lf_unlocked("daily") and game.lf_set_map("river") and game.lf_set_map("continent") and game.lf_set_mode("team") and game.lf_mode() == "team" and game.lf_set_look("flag", "pennant") and game.lf_set_look("title", "settler"),
		"lf 1.12: level 10 opens the maps, team games, bombards and early looks")
	game.lf["xp"] = 0
	_check(game.lf_map() == "island" and game.lf_mode() == "ffa" and str(game.lf_look()["flag"]) == "none", "lf 1.12: a pick the level no longer reaches reads as the default")
	# Perks.
	game.lf["xp"] = game.lf_xp_for(5)
	var pk5: Dictionary = game.lf_perks("normal")
	game.lf["xp"] = game.lf_xp_for(50)
	var pk50: Dictionary = game.lf_perks("normal")
	game.lf["xp"] = game.lf_xp_for(100)
	var pk100: Dictionary = game.lf_perks("normal")
	var pkh: Dictionary = game.lf_perks("hard")
	_check(is_equal_approx(float(pk5["troops"]), 0.01) and float(pk5["gold"]) == 0.0 and is_equal_approx(float(pk50["troops"]), 0.10) and is_equal_approx(float(pk50["gold"]), 0.05)
		and is_equal_approx(float(pk100["troops"]), 0.10) and is_equal_approx(float(pk100["gold"]), 0.05) and is_equal_approx(float(pkh["troops"]), 0.05) and is_equal_approx(float(pkh["gold"]), 0.025),
		"lf 1.12: perks grow by level, stop at 10% troops and 5% gold, and halve on Hard")
	# The income bonus.
	game.lf["xp"] = 0
	game.recalc()
	var ip_a: float = game.income_per_hour
	var base_a: float = game.base_income()
	var rew_a: float = game.reward_income()
	var plain_a: float = game._ip_plain()
	var tap_a: float = game.tap_value()
	var lfi_a: float = game.lf_income()
	game.lf["xp"] = game.lf_xp_for(9)
	_check(game.lf_income_bonus() == 0.0, "lf 1.12: no income bonus under level 10")
	game.lf["xp"] = game.lf_xp_for(10)
	_check(is_equal_approx(game.lf_income_bonus(), 0.01), "lf 1.12: +1% income at level 10")
	game.lf["xp"] = game.lf_xp_for(100)
	game.recalc()
	_check(is_equal_approx(game.lf_income_bonus(), 0.10) and game.lf_income_bonus() <= Data.LF_INCOME_MAX, "lf 1.12: the income bonus stops at 10%")
	var dvd: float = float(game._income_parts.get("div", 0.0))
	_check(absf(game.income_per_hour - (ip_a + (ip_a - dvd) * 0.10)) < 1e-6 * maxf(1.0, ip_a) and game.base_income() == base_a and game.reward_income() == rew_a and game._ip_plain() == plain_a and game.tap_value() == tap_a and game.lf_income() == lfi_a,
		"lf 1.12: the bonus lifts income (%s to %s) but never rewards, caps, loans or taps" % [game.money_short(ip_a), game.money_short(game.income_per_hour)])
	# With the x2 too: the x2 doubles the plain income only, the bonus stays 10%.
	game.lf["b_day"] = game._today()
	game.lf["b_used"] = false
	game.lf_boost_start()
	var parts_b: float = float(game._income_parts.get("biz", 0.0))
	var parts_r: float = float(game._income_parts.get("rent", 0.0))
	_check(absf(game.income_per_hour - ((parts_b + parts_r) * 2.0 + (parts_b + parts_r) * 0.10 + dvd)) < 1e-6 * maxf(1.0, ip_a) and game.base_income() == base_a and game.reward_income() == rew_a,
		"lf 1.12: the bonus and the x2 add (x2 on the plain income, +10% on top), rewards still see neither")
	game.lf["b_until"] = 0.0
	game.lf["xp"] = 0
	game.recalc()
	# Ranks.
	game.lf["rp"] = 0
	var w1: Dictionary = _lf_play(game, "normal", 1, false, 5, {"won": true})
	_check(str(w1["rank_from"]) == "Bronze" and int(game.lf["rp"]) == Data.LF_RP_WIN["normal"] and int(w1["rp"]) == Data.LF_RP_WIN["normal"] and str(w1["rank_to"]) == "Bronze", "lf 1.12: a Normal win earns %d rank points" % int(Data.LF_RP_WIN["normal"]))
	game.lf["rp"] = int(Data.LF_RANK_PTS[1]) - 1
	var w2: Dictionary = _lf_play(game, "normal", 1, false, 5, {"won": true})
	_check(str(w2["rank_from"]) == "Bronze" and str(w2["rank_to"]) == "Silver" and str(game.lf_rank()["name"]) == "Silver" and int(game.lf_rank()["i"]) == 1 and int(game.lf_rank()["floor"]) == Data.LF_RANK_PTS[1] and int(game.lf_rank()["next"]) == Data.LF_RANK_PTS[2], "lf 1.12: rank up to Silver")
	game.lf["rp"] = int(Data.LF_RANK_PTS[1])
	var l1: Dictionary = _lf_play(game, "hard", 5, false, 5, {"won": false})
	_check(str(l1["rank_from"]) == "Silver" and str(l1["rank_to"]) == "Bronze" and int(l1["rp"]) < 0, "lf 1.12: a last place on Hard can drop a rank")
	game.lf["rp"] = 3
	_lf_play(game, "hard", 5, true, 5, {"won": false})
	var easy_l: int = int(game.lf["rp"])
	game.lf["rp"] = 50
	_lf_play(game, "easy", 5, true, 5, {"won": false})
	_check(easy_l == 0 and int(game.lf["rp"]) == 50, "lf 1.12: rank points never go under 0; Easy takes none off")
	game.lf["rp"] = int(Data.LF_RANK_PTS[5])
	_check(str(game.lf_rank()["name"]) == "Champion" and int(game.lf_rank()["next"]) == -1, "lf 1.12: Champion is the top rank")
	game.lf["rp"] = 0
	# Challenges.
	game.sim_time += 86400.0
	var chs: Dictionary = game.lf_challenges()
	var ids := {}
	var distinct := true
	for lst in ["daily", "weekly"]:
		for e in chs[lst]:
			distinct = distinct and not ids.has(e["id"]) and str(e["text"]) != "" and int(e["need"]) > 0 and int(e["xp"]) > 0 and (lst == "weekly" or (not bool(e["done"]) and int(e["have"]) == 0))
			ids[e["id"]] = true
	_check((chs["daily"] as Array).size() == 3 and (chs["weekly"] as Array).size() == 3 and distinct, "lf 1.12: 3 daily and 3 weekly challenges, all different")
	var same: bool = str(game.lf_challenges()) == str(chs)
	var differ := false
	var first_ids := str(chs["daily"])
	var keep_t: float = game.sim_time
	for k in range(1, 12):
		game.sim_time = keep_t + float(k) * 86400.0
		if str(game.lf_challenges()["daily"]) != first_ids:
			differ = true
	game.sim_time = keep_t
	_check(same and differ and Data.LF_CHALLENGES.size() >= 26, "lf 1.12: a day's picks stay the same and change from day to day")
	game.lf["xp"] = 0
	game.lf["ch"]["daily"] = [{"id": "d_win1", "have": 0, "done": false}, {"id": "d_land300", "have": 0, "done": false}, {"id": "d_build5", "have": 0, "done": false}]
	game.lf["ch"]["weekly"] = [{"id": "w_play10", "have": 0, "done": false}, {"id": "w_land3000", "have": 0, "done": false}, {"id": "w_ko15", "have": 0, "done": false}]
	game.lf["ch"]["d"] = game._today()
	game.lf["ch"]["w"] = game._lf_week(game._today())
	var cx0: int = game.lf_xp()
	var cf: Dictionary = _lf_play(game, "easy", 1, false, 4, {"won": true, "taken": 400, "builds": 6, "kos": 1, "map": "island"}, false)
	var want_cx: int = 60 + 50 + 40
	_check((cf["challenges"] as Array).size() == 3 and int(cf["challenge_xp"]) == want_cx and game.lf_xp() - cx0 == int(cf["xp"]) + want_cx and "Win a match" in cf["challenges"] and "Take 300 land" in cf["challenges"] and "Build 5 buildings" in cf["challenges"],
		"lf 1.12: finished challenges are named and their XP (%d) given with the match" % want_cx)
	var after: Dictionary = game.lf_challenges()
	var all_done := true
	for e in after["daily"]:
		all_done = all_done and bool(e["done"]) and int(e["have"]) == int(e["need"])
	_check(all_done and int((after["weekly"] as Array)[0]["have"]) == 1 and int((after["weekly"] as Array)[1]["have"]) == 400, "lf 1.12: progress is kept (weekly 1 of 10 matches, 400 of 3,000 land)")
	var cx1: int = game.lf_xp()
	var cf2: Dictionary = _lf_play(game, "easy", 1, false, 4, {"won": true, "taken": 400, "builds": 6, "map": "island"}, false)
	_check((cf2["challenges"] as Array).is_empty() and int(cf2["challenge_xp"]) == 0 and game.lf_xp() - cx1 == int(cf2["xp"]), "lf 1.12: a finished challenge pays once")
	# Stats.
	var st: Dictionary = game.lf_stats()
	_check(int(st["kos"]) >= 1 and int(st["taken"]) >= 800 and int(st["builds"]) >= 12 and int(st["by_map"].get("island", 0)) >= 2 and int(st["best"].get("island", 0)) == 1 and st["wins"] is Dictionary and int(st["played"]) >= 2,
		"lf 1.12: stats count kos, land, buildings, matches by map and the best place")
	# Saves: new fields round-trip and junk is cleaned.
	game.lf_set_look("flag", "none")
	var back: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	var lc: Dictionary = game.lf_clean(back["lf"])
	_check(int(lc["xp"]) == game.lf_xp() and int(lc["rp"]) == int(game.lf["rp"]) and int(lc["xw"]) == int(game.lf["xw"]) and str(lc["map"]) == str(game.lf["map"]) and lc["tot"] == game.lf["tot"] and lc["look"] == game.lf["look"] and str(lc["ch"]) == str(game.lf_ch_clean(game.lf["ch"])),
		"lf 1.12: XP, rank, first-win day, challenges, looks, map and totals are saved and read back")
	var junk: Dictionary = game.lf_clean({"xp": "x", "rp": -5, "xw": "y", "map": "moon", "mode": 4, "look": {"border": "nope", "flag": 3}, "tot": {"kos": -1, "by_map": {"island": "z"}, "best": {"river": 99}}, "ch": {"d": 5, "w": 1, "daily": [{"id": "w_win5"}], "weekly": 7}})
	_check(int(junk["xp"]) == 0 and int(junk["rp"]) == 0 and int(junk["xw"]) == -1 and str(junk["map"]) == "island" and str(junk["mode"]) == "ffa" and junk["look"] == game.lf_look_default() and int(junk["tot"]["best"].get("river", 0)) == 13 and junk["ch"] == game.lf_ch_default(),
		"lf 1.12: junk XP, rank, map, mode, looks, totals and challenges fall back")
	# An old v52 save.
	var v52a := {"version": 52, "lf": {"played": 4, "send": 60, "size": "large", "wins": {"easy": 2, "normal": 1, "hard": 0}}}
	var v52b := {"version": 52, "lf": {"played": 1, "send": 30, "size": "small"}}
	game._migrate(v52a)
	game._migrate(v52b)
	var ma: Dictionary = game.lf_clean(v52a["lf"])
	var mb: Dictionary = game.lf_clean(v52b["lf"])
	_check(int(v52a["version"]) == game.SAVE_VERSION and game.SAVE_VERSION >= 53 and str(ma["map"]) == "archipelago" and str(mb["map"]) == "island" and not v52a["lf"].has("size") and int(ma["xp"]) == 0 and str(ma["mode"]) == "ffa" and int(ma["played"]) == 4 and int(ma["send"]) == 60 and int(ma["wins"]["easy"]) == 2,
		"lf 1.12: a v52 save migrates (large is the archipelago, small the island; the rest kept, XP none)")
	# A rebirth keeps XP and level; the clock going back keeps today's claims.
	game.lf["xp"] = game.lf_xp_for(12)
	game.lf["rp"] = 321
	game.cash = Data.REBIRTH_MIN * 2.0
	game.recalc()
	var lv_b: int = game.lf_level()
	var xp_b: int = game.lf_xp()
	_check(game.do_rebirth() > 0 and game.lf_xp() == xp_b and game.lf_level() == lv_b and lv_b == 12 and int(game.lf["rp"]) == 321 and game.lf_income_bonus() == 0.01,
		"lf 1.12: a rebirth keeps the XP, level and rank")
	game.lf["xw"] = game._today() + 5
	game.lf["ch"]["d"] = game._today() + 5
	game._lf_days_to(game._today())
	_check(int(game.lf["xw"]) == game._today() and int(game.lf["ch"]["d"]) == game._today(), "lf 1.12: a clock pulled back keeps today's markers used")
	# Review fixes: leaving a paid Normal or Hard match after LF_MIN_S costs rank points; a
	# quick leave does not; practice XP stops after LF_PRACTICE_XP_N practice matches a day.
	game.lf["rp"] = 50
	game.lf["map"] = "island"   # x1 points
	game.lf["open"] = {"diff": "hard", "seed": 1, "at": game.now() - Data.LF_MIN_S - 5.0, "full": true, "late": false}
	game.lf_abandon()
	var rp_left: int = int(game.lf["rp"])
	game.lf["open"] = {"diff": "hard", "seed": 1, "at": game.now() - 5.0, "full": true, "late": false}
	game.lf_abandon()
	_check(rp_left == 50 - int(Data.LF_RP_LOSS["hard"]) and int(game.lf["rp"]) == rp_left, "lf 1.12: leaving a paid Hard match late costs rank points, a quick leave does not")
	game.lf["day"] = game._today()
	game.lf["plays"] = Data.LF_PAID_PER_DAY + Data.LF_PRACTICE_XP_N + 1
	game.lf["open"] = {"diff": "easy", "seed": 1, "at": game.now() - 60.0, "full": false, "late": false}
	var late_q: Dictionary = game.lf_xp_quote("easy", 1, false, 4, {"taken": 200})
	game.lf["plays"] = Data.LF_PAID_PER_DAY + 1
	var early_q: Dictionary = game.lf_xp_quote("easy", 1, false, 4, {"taken": 200})
	game.lf["open"] = {}
	_check(int(late_q["xp"]) == 0 and int(early_q["xp"]) > 0, "lf 1.12: practice XP stops after the day's practice allowance (%d, %d)" % [int(late_q["xp"]), int(early_q["xp"])])
	game.sim_time = keep_sim
	_new_game(game, true)


func _lf111(game) -> void:
	## 1.11: Landfall's rewards and x2. A shown number is the number paid;
	## full pay then the late share; one bonus a day per difficulty; out pays
	## nothing; refused without an open match, on the wrong difficulty or too
	## fast; the x2 earned on the day's first win, doubling income, taps and
	## auto taps for LF_BOOST_S, never twice, gone at the day's end, and never
	## more than the seconds it ran while away; a rebirth keeps the record.
	_new_game(game, true)
	var keep_sim: float = game.sim_time
	game.sim_time = 1.8e9
	var day0: int = game._today()
	game.sim_time = float(day0) * 86400.0 + 43200.0 - float(game._tz_bias_min) * 60.0 + 86400.0   # noon tomorrow (local)
	game.cash = 1.0e6
	game.open_business("shop", "Sam's Shop")
	game.recalc()
	_check(game.lf_start("easy") == 0 and game.lf_open().is_empty(), "lf: no match without the app")
	game._pc_grant(["landfall"])
	_check(game.lf_start("tricky") == 0 and not bool(game.lf_finish("easy", 1, false, 4)["ok"]), "lf: an unknown difficulty, or a finish with no match open, is refused")
	var inc: float = game.lf_income()
	_check(inc >= Data.LF_MIN_INCOME_H and is_equal_approx(inc, maxf(game.reward_income(), Data.LF_MIN_INCOME_H)), "lf: pay is sized by reward income (%s/h)" % game.money_short(inc))
	var sd1: int = game.lf_start("easy")
	var c0: float = game.cash
	_check(sd1 > 0 and String(game.lf_open().get("diff", "")) == "easy" and game.lf_full_left() == Data.LF_FULL_PER_DAY - 1 and int(game.lf_stats()["played"]) == 1, "lf: a start counts a play and opens the match (seed %d)" % sd1)
	var fast: Dictionary = game.lf_finish("easy", 1, false, 4)
	game.sim_time += Data.LF_MIN_S + 1.0
	var wrong: Dictionary = game.lf_finish("normal", 1, false, 4)
	_check(not bool(fast["ok"]) and not bool(wrong["ok"]) and game.cash == c0 and not game.lf_open().is_empty(), "lf: a finish too fast or on the wrong difficulty pays nothing (the match stays open)")
	var q1: float = game.lf_quote("easy", 1)
	var b1: float = game.lf_bonus_quote("easy")
	var r1: Dictionary = game.lf_finish("easy", 1, false, 4)
	_check(bool(r1["ok"]) and float(r1["pay"]) == q1 and float(r1["bonus"]) == b1 and absf(game.cash - c0 - q1 - b1) < 1e-6 * (q1 + b1) and bool(r1["boost"]),
		"lf: the first win pays the quote %s and bonus %s (the numbers shown), and earns the x2" % [game.money(q1), game.money(b1)])
	_check(is_equal_approx(q1, inc * float(Data.LF_PAY_MIN["easy"][0]) / 60.0) and is_equal_approx(b1, inc * float(Data.LF_BONUS_MIN["easy"]) / 60.0), "lf: Easy 1st is %d minutes, its bonus %d" % [int(Data.LF_PAY_MIN["easy"][0]), int(Data.LF_BONUS_MIN["easy"])])
	_check(game.lf_open().is_empty() and game.lf_daily_done("easy") and game.lf_bonus_quote("easy") == 0.0 and not game.lf_daily_done("normal") and game.lf_bonus_quote("normal") > 0.0, "lf: Easy's bonus is claimed today; Normal's is still open")
	game.lf_start("easy")
	game.sim_time += 60.0
	var r2: Dictionary = game.lf_finish("easy", 1, false, 4)
	_check(bool(r2["ok"]) and float(r2["bonus"]) == 0.0 and not bool(r2["boost"]) and int(game.lf_stats()["wins"]["easy"]) == 2, "lf: a second win the same day: no bonus, no second x2")
	_check(is_equal_approx(game.lf_quote("hard", 2), game.lf_quote("hard", 1) * float(Data.LF_PAY_MIN["hard"][1]) / float(Data.LF_PAY_MIN["hard"][0])) and game.lf_quote("hard", 9) == game.lf_quote("hard", 4) and game.lf_quote("hard", 2, true) == 0.0, "lf: lower places pay less, out pays nothing")
	game.lf_start("normal")
	game.sim_time += 60.0
	var c3: float = game.cash
	var r3: Dictionary = game.lf_finish("normal", 6, true, 6)
	_check(bool(r3["ok"]) and float(r3["pay"]) == 0.0 and float(r3["bonus"]) == 0.0 and game.cash == c3 and game.lf_full_left() == 0, "lf: knocked out pays 0; three matches started use today's full pay")
	var full_q: float = game.lf_quote("normal", 1) / Data.LF_LATE_SHARE
	game.lf_start("normal")
	_check(not bool(game.lf_open()["full"]) and is_equal_approx(game.lf_quote("normal", 1), full_q * Data.LF_LATE_SHARE), "lf: the 4th match pays the late share (%d%%)" % int(Data.LF_LATE_SHARE * 100.0))
	game.lf_abandon()
	_check(game.lf_open().is_empty() and not bool(game.lf_finish("normal", 1, false, 4)["ok"]), "lf: an abandoned match can't be finished")
	for _i in Data.LF_PAID_PER_DAY - Data.LF_FULL_PER_DAY - 1:
		game.lf_start("normal")
		game.lf_abandon()
	_check(game.lf_share_next() == 0.0 and game.lf_quote("normal", 1) == 0.0, "lf: from match %d a day on, a match is practice and pays nothing" % (Data.LF_PAID_PER_DAY + 1))
	game.lf_start("normal")
	game.lf["open"]["at"] = float(game.lf["open"]["at"]) - Data.LF_MIN_S - 1.0
	var c9: float = game.cash
	var r9: Dictionary = game.lf_finish("normal", 1, false, 4)
	_check(float(r9["pay"]) == 0.0 and game.cash >= c9, "lf: a practice win pays no match pay (bonus %s)" % game.money_short(float(r9["bonus"])))
	game.lf_abandon()
	# The x2.
	var ip0: float = game.income_per_hour
	var tap0: float = game.tap_value()
	var base0: float = game.base_income()
	var rw0: float = game.reward_income()
	_check(game.lf_boost_have() and not game.lf_boost_active(), "lf: the x2 waits to be started")
	_check(game.lf_boost_start() and game.lf_boost_active() and not game.lf_boost_have() and not game.lf_boost_start() and is_equal_approx(game.lf_boost_left(), Data.LF_BOOST_S), "lf: the x2 starts once (never stacks)")
	_check(is_equal_approx(game.income_per_hour, ip0 * Data.LF_BOOST_MULT) and is_equal_approx(game.tap_value(), tap0 * Data.LF_BOOST_MULT), "lf: x2 income per hour (%s to %s) and taps" % [game.money_short(ip0), game.money_short(game.income_per_hour)])
	_check(is_equal_approx(game.base_income(), base0) and is_equal_approx(game.reward_income(), rw0) and is_equal_approx(game.lf_income(), inc), "lf: rewards, caps and match pay don't see the x2")
	var t_c: float = game.cash
	var tv: float = game.tap(1.0)
	var want: float = tap0 * Data.LF_BOOST_MULT * (game.crit_mult() if game.last_tap_crit else 1.0)
	_check(absf(tv - want) < want * 1e-9 and absf(game.cash - t_c - tv) < want * 1e-9, "lf: a tap pays x2 (%s)" % game.money(tv))
	game.auto_level = 1
	game.last_tap_at = game.now()
	var a_c: float = game.cash
	var n := 0
	for k in 5:
		n += game.auto_tick(1.0)
	_check(n > 0 and absf(game.cash - a_c - tap0 * Data.LF_BOOST_MULT * Data.AUTO_TAP_SHARE * float(n)) < 1e-6 * tap0, "lf: an auto tap pays x2")
	# How it combines (owner 1.11.x, BALANCE.md): boosts add up, x2 + x2 on companies.
	var ib_b: float = float(game._income_parts.get("biz", 0.0))   # companies plain (the x2 is added on top)
	var ib_r: float = float(game._income_parts.get("rent", 0.0))
	game.start_ibost()
	_check(absf(game.income_per_hour - (ib_b * 4.0 + ib_r * 2.0 + float(game._income_parts.get("div", 0.0)))) < 1e-6 * maxf(1.0, ip0), "lf: with the business x2 companies pay x2 + x2 = x4")
	# The owner's four tap boosts at once (boost x3, a sun's x5, the x3 combo,
	# Landfall's x2) add up to x13, and the shown total is the total paid.
	game.boost_until = game.now() + 30.0
	game.frenzy_until = game.now() + 20.0
	var o_p: float = game.tap_value() / Data.LF_BOOST_MULT   # one plain tap now (the business x2 moved its income share)
	var o_c: float = game.cash
	var o_t: float = game.tap(game.combo_mult(Data.COMBO_FULL))
	var o_want: float = o_p * (game.BOOST_MULT + Data.FRENZY_MULT + Data.COMBO_MAX_MULT + Data.LF_BOOST_MULT) * (game.crit_mult() if game.last_tap_crit else 1.0)
	_check(is_equal_approx(game.tap_stack(Data.COMBO_MAX_MULT), 13.0) and game.x_text(game.tap_stack(Data.COMBO_MAX_MULT)) == "×13" and absf(o_t - o_want) < o_want * 1e-9 and absf(game.cash - o_c - o_t) < o_want * 1e-9,
		"boosts add up: x3 boost + x5 sun + x3 combo + x2 Landfall pay x13 a tap (%s, want %s)" % [game.money(o_t), game.money(o_want)])
	_check(game.tap_boosts(Data.COMBO_MAX_MULT).size() == 4 and is_equal_approx(game.tap_value() * game.tap_boost_x(Data.COMBO_MAX_MULT), o_p * 13.0), "boosts add up: every boost is listed and the shown total is what a tap pays (%s, %s)" % [str(game.tap_boosts(Data.COMBO_MAX_MULT)), game.x_text(game.tap_stack(Data.COMBO_MAX_MULT))])
	# Income: the business x2, Landfall's x2 and a sun's Rush x2 add up on companies (x6), rent x4.
	game.rush_until = game.now() + 60.0
	var o_r: float = game.rush_per_hour()
	_check(absf(game.income_per_hour + o_r - (ib_b * 6.0 + ib_r * 4.0 + float(game._income_parts.get("div", 0.0)))) < 1e-6 * maxf(1.0, ip0) and game.income_boosts().size() == 3,
		"boosts add up: business x2 + Landfall x2 + Rush x2 pay companies x6 (%s an hour)" % game.money_short(game.income_per_hour + o_r))
	game.rush_until = 0.0
	game.frenzy_until = 0.0
	game.ibost_until = 0.0
	game.recalc()
	game.boost_until = game.now() + 30.0
	var tb: float = game.tap(1.0)
	var want_b: float = tap0 * (game.BOOST_MULT + Data.LF_BOOST_MULT) * (game.crit_mult() if game.last_tap_crit else 1.0)
	_check(absf(tb - want_b) < want_b * 1e-9, "lf: with the tap boost a tap pays x%d + x%d" % [int(game.BOOST_MULT), int(Data.LF_BOOST_MULT)])
	game.boost_until = 0.0
	game.auto_level = 0
	# The robot's shortcut: one long advance() pays what the game's short
	# ticks pay, x2 only for the seconds it ran (pacing_sim advances visits whole).
	var flow0: float = ip0 - float(game._income_parts.get("div", 0.0))
	game.lf["b_until"] = game.now() + 100.0
	game.recalc()
	var e0: float = game.total_earned
	game.sim_time += 300.0
	game.advance(300.0)
	var one: float = game.total_earned - e0
	_check(not game.lf_boost_active() and is_equal_approx(game.income_per_hour, ip0), "lf: income per hour back to x1 when it ends")
	var t_end: float = game.sim_time
	game.sim_time -= 300.0
	game.lf["b_until"] = game.now() + 100.0
	game.recalc()
	var e1: float = game.total_earned
	for k in 600:
		game.sim_time += 0.5
		game.advance(0.5)
	var many: float = game.total_earned - e1
	var formula: float = flow0 * (300.0 + 100.0) / 3600.0
	_check(absf(one - many) < many * 0.005 and absf(one - formula) < formula * 0.01, "lf: one long step pays what short ticks pay (%s, %s; x2 for 100 s of 300: %s)" % [game.money(one), game.money(many), game.money(formula)])
	game.sim_time = t_end
	# Away: x2 for the seconds it ran, never the whole time away.
	game.lf["b_until"] = game.now() + 600.0
	game.recalc()
	var w0: float = game.total_earned
	game.sim_time += 3600.0
	game.apply_offline(3600.0)
	var away: float = game.total_earned - w0
	var want_w: float = flow0 * (3600.0 + 600.0) / 3600.0
	_check(absf(away - want_w) < want_w * 0.02 and not game.lf_boost_active(), "lf: an hour away with 10 min of x2 pays 70 min of income (%s, want %s)" % [game.money(away), game.money(want_w)])
	# A new day: full pay, bonuses and the x2 open again; an unused x2 goes at the day's end.
	game.sim_time += 86400.0
	_check(game.lf_full_left() == Data.LF_FULL_PER_DAY and not game.lf_daily_done("easy") and game.lf_bonus_quote("easy") > 0.0 and not game.lf_boost_have(), "lf: a new day opens full pay and the bonuses again")
	game.lf_start("hard")
	game.sim_time += 120.0
	_check(bool(game.lf_finish("hard", 1, false, 5)["boost"]) and game.lf_boost_have() and game.lf_daily_done("hard"), "lf: the day's first win (on Hard) earns the x2")
	game.sim_time += 86400.0
	_check(not game.lf_boost_have() and not game.lf_boost_start(), "lf: an unused x2 is gone when the day ends")
	# Saved, cleaned, migrated, kept through a rebirth.
	game.lf_set_tutorial_seen()
	game.lf_start("easy")
	game.sim_time += 60.0
	game.lf_finish("easy", 1, false, 4)
	game.lf_start("normal")
	var back: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	var lc: Dictionary = game.lf_clean(back["lf"])
	_check(int(lc["played"]) == int(game.lf["played"]) and int(lc["wins"]["easy"]) == 3 and bool(lc["tut"]) and String(lc["open"]["diff"]) == "normal" and int(lc["won"]["easy"]) == game._today(), "lf: saved and read back")
	var junk: Dictionary = game.lf_clean({"played": "x", "wins": {"easy": -4, "evil": 9}, "won": [1], "b_until": INF, "open": {"diff": "nope", "seed": 1, "at": 0}, "tut": 1})
	_check(junk == game.lf_default(), "lf: a damaged record is cleaned (%s)" % str(junk))
	var old: Dictionary = back.duplicate(true)
	old.erase("lf")
	old["version"] = 44
	game._migrate(old)
	_check(int(old["version"]) == game.SAVE_VERSION and game.SAVE_VERSION >= 45 and old.get("lf") == game.lf_default() and game._version_floor({"lf": {}}) >= 45, "lf: a v44 save gets Landfall never played")
	game.cash = Data.REBIRTH_MIN * 2.0
	game.recalc()
	var played: int = int(game.lf["played"])
	_check(game.do_rebirth() > 0 and "lf" in game.REBIRTH_KEEP and game.lf_daily_done("easy") and int(game.lf["played"]) == played and game.lf_tutorial_seen() and game.lf_open().is_empty() and game.lf_bonus_quote("easy") == 0.0,
		"lf: a rebirth keeps the day's claims and stats (the open match goes)")
	game.sim_time = keep_sim
	_new_game(game, true)


func _c4(game) -> void:
	## C4 (1.9): run twists. Picked once, straight after a rebirth, from the
	## three offered (Calm always one); each changes its own number in the one
	## place it is paid, and its extra points are in every number shown and paid.
	_new_game(game, true)
	_check(game.run_twist_i() == 0 and not game.twist_picking() and not game.pick_twist(1), "c4: run 1 is Calm, with nothing to pick")
	game.cash = Data.REBIRTH_MIN * 2.0
	game.recalc()
	_check(game.do_rebirth() > 0 and game.twist_picking() and game.run_twist_i() == 0, "c4: a rebirth opens the choice (Calm until picked)")
	var offer: Array = game.twist_offer()
	_check(offer.size() == 3 and int(offer[0]) == 0 and offer == [0] + Data.RUN_TWIST_OFFERS[0], "c4: three offered, Calm first (%s)" % str(offer))
	var not_offered := -1
	for i in Data.RUN_TWISTS.size():
		if not i in offer:
			not_offered = i
	_check(not_offered < 0 or not game.pick_twist(not_offered), "c4: a twist not offered can't be picked")
	_check(game.pick_twist(int(offer[1])) and game.run_twist_i() == int(offer[1]) and not game.twist_picking() and not game.pick_twist(int(offer[2])), "c4: one pick, once")
	game.counters["twist_pick"] = 1.0
	game.counters["run_started"] = game.now() - Data.RUN_TWIST_PICK_S - 1.0
	_check(not game.twist_picking(), "c4: the choice closes after the run's first hour")
	game.counters["run_started"] = game.now()
	game.cash = 1.0e9
	game.open_business("factory", "Test Works")
	_check(not game.twist_picking(), "c4: and once a company past the gift is opened")
	game.counters.erase("twist_pick")
	# Each twist's numbers, in the one place each is paid.
	game.demand_hold = true   # Open market moves demand as well (checked in _plans)
	var page = load("res://scripts/rebirth_page.gd")
	game.rebirth["count"] = Data.REBIRTH_BONUS.size()   # past the first rebirths' bonus
	game.counters["run_started"] = game.now() - 86400.0
	for i in Data.RUN_TWISTS.size():
		var t: Dictionary = Data.RUN_TWISTS[i]
		game.counters["run_twist"] = 0.0
		game.recalc()
		var inc0: float = game.biz_income("shop")
		var rent0: float = game.rent_quote(0) - game.prop_lease()   # the rent part (1.12.x: the lease follows company income)
		var whole0: float = game.rent_quote(0)
		var mine0: float = game._mine_boosted() * game._mine_scale()
		game.cash = Data.RBP_REF * 100.0
		game.recalc()
		var pts0: int = game.rbp_for(game.run_gain() + game.claims_waiting())
		game.counters["run_twist"] = float(i)
		game.recalc()
		var ok: bool = absf(game.biz_income("shop") - inc0 * float(t.get("biz", 1.0)) * float(t.get("deep_lo", 1.0))) < inc0 * 1e-9 \
			and absf(game.rent_quote(0) - game.prop_lease() - rent0 * float(t.get("rent", 1.0))) < rent0 * 1e-9 + 1e-9 \
			and absf(game.mining_value_per_hour() - mine0 * float(t.get("mine", 1.0))) < mine0 * 1e-9 + 1e-9
		if not t.has("deep"):   # (Specialist changes what each company makes, so what it leases)
			ok = ok and absf(game.rent_quote(0) - whole0 * float(t.get("rent", 1.0))) < whole0 * 1e-6   # 1.12.13: all of the rent, leases too
		var want := int(floorf(float(pts0) * (1.0 + game.twist_pts(i)) + 1e-6))
		ok = ok and game.rebirth_pending() == want and int(game.rebirth_forecast()["now"]) == want
		var tl: String = page.twist_line()
		ok = ok and (tl == "" if float(t["pts"]) <= 0.0 else tl.contains(String(t["name"])) and page.forecast_line().contains(tl))
		_check(ok and float(t["pts"]) <= 0.2, "c4: %s pays as it says, and +%d%% points (%d, %s)" % [String(t["id"]), roundi(game.twist_pts(i) * 100.0), game.rebirth_pending(), tl])
		game.cash = 1.0e9
	game.demand_hold = false
	_plans(game, page)
	# Sprint and Race: the extra points only within their days.
	game.rebirth["runs"] = [{"n": 1, "days": 5.0, "gain": 1.0, "pts": 5, "tw": 0, "at": 1.0}]
	for i in Data.RUN_TWISTS.size():
		var t: Dictionary = Data.RUN_TWISTS[i]
		if game.twist_days(i) <= 0.0:
			continue
		game.counters["run_twist"] = float(i)
		game.cash = Data.RBP_REF * 100.0
		game.recalc()
		var base: int = game.rbp_for(game.run_gain())
		game.counters["run_started"] = game.now() - (game.twist_days(i) + 0.5) * 86400.0
		_check(game.rebirth_pending() == base and page.twist_line().contains("gone"), "c4: %s past its %d days gives no extra" % [String(t["id"]), int(game.twist_days(i))])
		# Clock set back to the run's first hour: the game has seen later, so no extra (1.9 play test).
		var cs0 = game.counters.get("clock_seen", 0.0)
		game.counters["run_started"] = game.now() - 3600.0
		game.counters["clock_seen"] = game.now() + (game.twist_days(i) + 0.5) * 86400.0
		_check(game.rebirth_pending() == base and not game.twist_pts_on() and not game.twist_picking(), "c4: %s with the clock set back gives no extra and no new pick" % String(t["id"]))
		game.counters["clock_seen"] = cs0
		game.counters["run_started"] = game.now() - 86400.0
	_race_r7(game)
	_check(Data.RUN_TWISTS[0]["pts"] == 0.0 and Data.RUN_TWIST_OFFERS.size() > 0, "c4: Calm is the plain choice")
	# Saved with the game, and a new rebirth starts Calm again until picked.
	game.counters["run_twist"] = 2.0
	var back: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	_check(int((back["counters"] as Dictionary).get("run_twist", 0)) == 2, "c4: the twist is saved")
	game.cash = Data.RBP_REF * 100.0
	game.recalc()
	game.do_rebirth()
	_check(game.run_twist_i() == 0 and game.twist_picking(), "c4: each rebirth starts Calm with a new choice")
	_new_game(game, true)


func _rent_r7(game) -> void:
	## r7: "Rent +12%" (a megaproject) and Mastery's Rent rank lift all of the
	## rent, the company leases (98% of it late on) too.
	_new_game(game, true)
	game.cash = 1.0e18
	for b in Data.BUSINESSES:
		game.open_business(String(b["id"]), "Test")
	for i in 5:
		game.buy_property(i)
	game.recalc()
	var r0: float = game.rent_per_hour()
	var b0: float = game.business_per_hour()
	var id := String(Data.MEGAPROJECTS[0]["id"])
	game.mega[id] = {"stage": 1, "perks": ["rent"], "until": 0.0, "paid": 0.0}
	game.recalc()
	var amt := float(Data.MEGA_PERKS["rent"][1])
	_check(r0 > 0.0 and game.prop_lease() > 0.0 and absf(game.rent_per_hour() / r0 - 1.0 - amt) < 1e-6 and is_equal_approx(game.business_per_hour(), b0), "r7 rent: %s pays +%.2f%%" % [load("res://scripts/mega_page.gd").perk_text("rent"), (game.rent_per_hour() / r0 - 1.0) * 100.0])
	game.mega = {}
	game.rebirth["mastery"] = {"rent": 10}
	game.recalc()
	_check(absf(game.rent_per_hour() / r0 - 1.3) < 1e-4, "r7 rent: ten Rent ranks (%s) pay +%.2f%%" % [load("res://scripts/mastery_page.gd").effect_text("rent", 10), (game.rent_per_hour() / r0 - 1.0) * 100.0])
	game.rebirth["mastery"] = {"all": 10}
	game.recalc()
	_check(absf(game.rent_per_hour() / r0 - 1.1) < 1e-3, "r7 rent: Everything counts once on the leases (+%.2f%%)" % ((game.rent_per_hour() / r0 - 1.0) * 100.0))
	game.rebirth["mastery"] = {}
	# This run's best day starts at nothing after a rebirth on the same day.
	game.cash = 0.0
	game._earn(5.0e9)
	game.cash = game.rebirth_at() * 3.0
	game.recalc()
	_check(game.do_rebirth() > 0, "r7 records: (setup) a rebirth")
	game._earn(1.0)
	_check(float(game.counters["run_best_day"]) == 1.0 and float(game.counters["best_day"]) >= 5.0e9, "r7 records: this run's best day has only this run's money")
	_new_game(game, true)


func _gate_r7(game) -> void:
	## r7: the steeper target starts with a run. A save from an older Sol, mid
	## run or with its rebirth already open, keeps the old target to its end.
	var reb: Dictionary = game.rebirth.duplicate(true)
	var cash0: float = game.cash
	var counts0: Dictionary = game.counters.duplicate(true)
	game.rebirth["count"] = 5
	game.rebirth["earned"] = 10000
	game.counters.erase("reb_min")
	var old: float = Data.REBIRTH_MIN_NEXT * pow(100.0, Data.REBIRTH_MIN_POW_V57)
	_check(is_equal_approx(game.rebirth_min(), old) and game.rebirth_target() > old * 5.0, "r7 gate: a run under way keeps its old target (%s, a new run %s)" % [game.money_short(game.rebirth_min()), game.money_short(game.rebirth_target())])
	game.cash = game.rebirth_at() * 1.2
	game.recalc()
	_check(game.can_rebirth(), "r7 gate: a rebirth already open stays open")
	game.save_game()
	var d: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	_check(not (d["counters"] as Dictionary).has("reb_min"), "r7 gate: (setup) an older save has no target of its own")
	var got: int = game.do_rebirth()
	var mine: float = game.rebirth_min()
	_check(got > 0 and is_equal_approx(mine, game.rebirth_target()) and is_equal_approx(float(game.counters["reb_min"]), mine), "r7 gate: the next run has the new target (%s)" % game.money_short(mine))
	game.rebirth["earned"] = int(game.rebirth["earned"]) + 5000
	_check(game.rebirth_min() == mine and game.rebirth_target() > mine, "r7 gate: the target never moves during a run")
	game.counters["reb_min"] = NAN
	_check(is_finite(game.rebirth_min()) and game.rebirth_min() > 0.0, "r7 gate: a damaged target falls back to the old rule")
	game.counters = counts0
	game.rebirth = reb
	game._rb_cache = {}
	game.cash = cash0
	game.recalc()


func _race_r7(game) -> void:
	## r7: a Race that ran out of time keeps its first-go points, one in time
	## uses them, and a rebirth made with the clock ahead can't freeze a Race.
	var race := 0
	for i in Data.RUN_TWISTS.size():
		if String(Data.RUN_TWISTS[i]["id"]) == "race":
			race = i
	var keep: Dictionary = game.rebirth.duplicate(true)
	for late in [true, false]:
		game.rebirth.erase("plans")
		game.counters["run_twist"] = float(race)
		game.counters["run_started"] = game.now() - (game.twist_days(race) + (0.5 if late else -0.5)) * 86400.0
		game.cash = Data.RBP_REF * 1.0e6
		game.recalc()
		_check(game.twist_pts_on() == not late and game.do_rebirth() > 0, "r7 race: (setup) a rebirth %s" % ("late" if late else "in time"))
		_check(game.plan_new(race) == late, "r7 race: a Race %s" % ("too late keeps its first-go points" if late else "in time uses its first go"))
	# Waiting past a Race's time never promises its extra points.
	game.counters["run_twist"] = float(race)
	game.cash = game.rebirth_at() * 1.5
	game.recalc()
	game.counters["run_started"] = game.now() - (game.twist_days(race) - 0.04) * 86400.0
	var fc: Dictionary = game.rebirth_forecast()
	var tgt: float = float(fc["at"]) - game.run_start_worth()
	_check(game.twist_pts_on() and int(fc["later"]) == game.with_bonus(game.rbp_for(tgt), tgt), "r7 race: Wait to %s shows the points paid there, after the time is up (%d)" % [game.money_short(float(fc["at"])), int(fc["later"])])
	game.counters["run_started"] = game.now() + 30.0 * 86400.0
	_check(not game.twist_pts_on(), "r7 race: a clock set ahead for the rebirth, then back, gives no extra points")
	game.rebirth = keep
	game.counters["run_twist"] = 0.0
	game.counters["run_started"] = game.now() - 86400.0
	game.counters.erase("reb_min")
	game.recalc()


func _plans(game, page) -> void:
	## Run plans: each rule is paid where it is shown, and its words match Data.
	var at := {}
	for i in Data.RUN_TWISTS.size():
		at[String(Data.RUN_TWISTS[i]["id"])] = i
	for o in Data.RUN_TWIST_OFFERS:
		_check(o.size() == 2 and int(o[0]) != int(o[1]) and int(o[0]) > 0 and int(o[1]) > 0, "plans: an offer is two different plans (%s)" % str(o))
	_check(Data.RUN_TWISTS[1]["id"] == "crypto" and Data.RUN_TWISTS[2]["id"] == "landlord" and Data.RUN_TWISTS[3]["id"] == "sprint", "plans: a run in progress keeps the twist it has")
	var t_deep: Dictionary = Data.RUN_TWISTS[at["deep"]]
	var st0: int = int(game.biz["shop"]["stage"])
	game.biz["shop"]["stage"] = int(t_deep["deep"])
	game.counters["run_twist"] = 0.0
	game.recalc()
	var inc: float = game.biz_income("shop")
	var up: float = game.unit_price("shop")
	var ec: float = game.expansion_cost("shop")
	var es: float = game.expansion_seconds("shop")
	game.counters["run_twist"] = float(at["deep"])
	game.recalc()
	_check(absf(game.biz_income("shop") - inc * float(t_deep["deep_hi"])) < inc * 1.0e-9, "plans: Specialist pays x%s from stage %d" % [str(t_deep["deep_hi"]), int(t_deep["deep"])])
	_check(String(t_deep["line"]).contains("stage %d" % int(t_deep["deep"])) and String(t_deep["line"]).contains("×%s" % str(t_deep["deep_hi"])), "plans: Specialist says its numbers")
	game.biz["shop"]["stage"] = int(t_deep["deep"]) - 1
	var was: float = game.biz_income("shop")
	var gain: float = game.expand_gain("shop")
	game.biz["shop"]["stage"] = int(t_deep["deep"])
	_check(absf(game.biz_income("shop") - was - gain) < maxf(1.0, was) * 1.0e-6, "plans: the expansion that gets there shows what it really adds")
	var t_b: Dictionary = Data.RUN_TWISTS[at["builder"]]
	game.counters["run_twist"] = float(at["builder"])
	_check(is_equal_approx(game.unit_price("shop"), up * float(t_b["unit_x"])) and is_equal_approx(game.expansion_cost("shop"), ec * float(t_b["exp_x"])) and is_equal_approx(game.expansion_seconds("shop"), es * float(t_b["exp_t"])), "plans: Builder's prices and build time are the ones it says")
	_check(String(t_b["line"]).contains("%d times" % roundi(1.0 / float(t_b["exp_t"]))) and String(t_b["line"]).contains("%d%% more" % roundi((float(t_b["unit_x"]) - 1.0) * 100.0)), "plans: Builder says its numbers")
	game.counters["run_twist"] = float(at["away"])
	_check(is_equal_approx(game.offline_cap_h(), maxf(float(Data.RUN_TWISTS[at["away"]]["away_h"]), game.offline_cap_h())) and String(Data.RUN_TWISTS[at["away"]]["line"]).contains("%d hours" % int(Data.RUN_TWISTS[at["away"]]["away_h"])), "plans: Hands off counts a day away")
	game.counters["run_twist"] = float(at["market"])
	_check(is_equal_approx(game.demand_h(), float(Data.RUN_TWISTS[at["market"]]["demand_h"])) and game.demand_left_s() <= game.demand_h() * 3600.0, "plans: Open market moves every %d h" % int(game.demand_h()))
	# A plan's three steps: one at a time, counted in this run, each paid once.
	var keep_rw: Array = game.rewards.duplicate(true)
	for id in Data.PLAN_STEPS.keys():
		_check(at.has(id) and (Data.PLAN_STEPS[id][2] as Array).size() == 3 and String(Data.PLAN_STEPS[id][1]).count("%s") == 1, "plan steps: %s has three" % id)
	game.counters["run_twist"] = float(at["builder"])
	game.counters.erase("plan_run")
	game.counters["expansions"] = 500.0
	game.rewards = []
	game.plan_tick()
	var st: Dictionary = game.plan_step()
	_check(int(st["n"]) == 0 and float(st["have"]) == 0.0 and game.rewards.is_empty(), "plan steps: only this run's expansions count")
	for i in 3:
		st = game.plan_step()
		var pay: float = float(st["pay"])
		game.counters["expansions"] = 500.0 + float(st["need"]) + float(game.counters.get("gaming_exp", 0))
		game.plan_tick()
		game.plan_tick()
		_check(game.rewards.size() == i + 1 and is_equal_approx(float(game.rewards[i]["amount"]), pay), "plan steps: Builder step %d pays the %s it showed, once" % [i + 1, game.money_short(pay)])
	_check(game.plan_step().is_empty(), "plan steps: none left after three")
	game.counters["run_twist"] = 0.0
	_check(game.plan_step().is_empty(), "plan steps: none on a Calm run")
	game.counters["run_twist"] = float(at["race"])
	game.plan_tick()
	_check(int(game.plan_step()["n"]) <= 1, "plan steps: a new plan starts again")
	game.rewards = keep_rw
	# The first time a plan is finished pays more, once.
	game.rebirth.erase("plans")
	game.rebirth["runs"] = []
	_check(game.plan_new(at["race"]) and is_equal_approx(game.twist_pts(at["race"]), float(Data.RUN_TWISTS[at["race"]]["pts"]) + Data.PLAN_FIRST_PTS) and not game.plan_new(0), "plans: a first go pays more")
	game.rebirth["plans"] = {"race": 1}
	_check(not game.plan_new(at["race"]), "plans: only the first go")
	game.rebirth["plans"] = "x"
	_check(game.plan_new(at["race"]), "plans: a damaged list reads as none")
	game.rebirth.erase("plans")
	# Race: a little under the last run, within its limits.
	for d in [[0.1, Data.RACE_MIN_D], [5.0, 4.5], [99.0, Data.RACE_MAX_D]]:
		game.rebirth["runs"] = [{"n": 1, "days": float(d[0]), "gain": 1.0, "pts": 5, "tw": 0, "at": 1.0}]
		_check(is_equal_approx(game.twist_days(at["race"]), float(d[1])), "plans: after a %s day run, Race gives %s days" % [str(d[0]), str(d[1])])
	_check(page.plan_line(at["race"]).contains("within"), "plans: Race says how long you have (%s)" % page.plan_line(at["race"]))
	game.rebirth["runs"] = []
	game.counters["run_twist"] = 0.0
	game.biz["shop"]["stage"] = st0
	game.recalc()


func _c2(game) -> void:
	## C2 (1.9): a rebirth opens at Data.REBIRTH_MIN, the same money gives the
	## same points as before, the forecast and Good time read from the game,
	## and every rebirth opens the first companies.
	_new_game(game, true)
	_gate_r7(game)
	_new_game(game, true)
	# 1.11.x (owner): the square root of what the run added, £10B 100, £40B
	# 200, £90B 300, £1T 1,000; past the soft cap (£1T) far more slowly.
	var sq_ok: bool = game.rbp_for(1.0e10) == 100 and game.rbp_for(4.0e10) == 200 and game.rbp_for(9.0e10) == 300 and game.rbp_for(1.0e12) == 1000
	_check(sq_ok, "c2: points are the square root: £10B %d, £40B %d, £90B %d, £1T %d" % [game.rbp_for(1.0e10), game.rbp_for(4.0e10), game.rbp_for(9.0e10), game.rbp_for(1.0e12)])
	_check(Data.RBP_SOFT_CAP == 1000.0 and game.rbp_for(2.0e12) < 1100 and game.rbp_for(1.0e18) < RebirthTree.total_cost() / 4, "c2: past £1T points grow slowly, so the tree takes its seven weeks (£2T: %d, £1Qi: %d)" % [game.rbp_for(2.0e12), game.rbp_for(1.0e18)])
	var at_min: int = game.rbp_for(Data.REBIRTH_MIN)
	_check(Data.REBIRTH_MIN < Data.RBP_REF and at_min > 0 and game.rbp_for(Data.REBIRTH_MIN * 0.999) == 0, "c2: a rebirth opens at %s (%d points)" % [game.money_short(Data.REBIRTH_MIN), at_min])
	var at_min_paid: int = game.with_bonus(at_min)   # a first rebirth, with its bonus
	_check(int(RebirthTree.node("start_g")["cost"]) * 2 <= at_min_paid, "c2: the first rebirth buys the start cash node with room to spare (%d of %d)" % [int(RebirthTree.node("start_g")["cost"]), at_min_paid])
	game.rebirth["count"] = 1
	_check(game.rebirth_min() == Data.REBIRTH_MIN_NEXT and game.rbp_for(Data.REBIRTH_MIN_NEXT * 0.999) == 0 and game.rbp_for(Data.REBIRTH_MIN_NEXT) > 0, "c2: later rebirths open at %s" % game.money_short(Data.REBIRTH_MIN_NEXT))
	# 1.12.x (owner: "I just rebirthed in 40 minutes"): later runs open at more.
	var earned_was: Variant = game.rebirth.get("earned", 0)
	var gates: Array = []
	for pts in [50, 100, 1200, 6000, 400000]:
		game.rebirth["earned"] = pts
		gates.append(game.rebirth_target())
	game.rebirth["earned"] = earned_was
	_check(gates[0] == Data.REBIRTH_MIN_NEXT and gates[1] == gates[0] and gates[2] > gates[1] * 100.0 and gates[3] > gates[2] and gates[4] == Data.REBIRTH_MIN_TOP, "gate: a rebirth opens at more as the points earned grow (%s)" % str(gates.map(func(v: float) -> String: return game.money_short(v))))
	var nodes_was: Dictionary = (game.rebirth["nodes"] as Dictionary).duplicate()
	for n in RebirthTree.nodes():
		game.rebirth["nodes"][String(n["id"])] = true
	game._rb_cache = {}
	_check(is_equal_approx(game.tap_tree_x(), (1.0 + sqrt(game.rb("tap"))) * game.mastery_x("tap")) and game.rb("tap") > 1.0, "gate: the whole tree's tap bonus is softened (+%d%% pays x%.1f)" % [int(game.rb("tap") * 100.0), game.tap_tree_x()])
	game.rebirth["nodes"] = nodes_was
	game._rb_cache = {}
	game.rebirth["count"] = 0
	# The forecast: points now, and at the round net worth near 100 x the gain.
	game.cash = Data.RBP_REF
	game.recalc()
	var n_bonus: int = Data.REBIRTH_BONUS.size()
	game.rebirth["count"] = n_bonus   # past the first rebirths' bonus
	var f: Dictionary = game.rebirth_forecast()
	var pct := roundi(100.0 * float(game.rbp_for(2.0e10) - 100) / 100.0)
	_check(int(f["now"]) == 100 and is_equal_approx(float(f["at"]), 2.0e10) and int(f["later"]) == game.rbp_for(2.0e10) and int(f["later"]) == 141 and int(f["pct"]) == pct, "c2: forecast at £10B: now 100, wait to £20B %d (+%d%%)" % [int(f["later"]), int(f["pct"])])
	var page = load("res://scripts/rebirth_page.gd")
	var line: String = page.forecast_line()
	_check(line == "Now: 100 pts · Wait to £20B: 141 pts (+41%)", "c2: the page says it (%s)" % line)
	# The first rebirths' bonus (Data.REBIRTH_BONUS): in every number shown and
	# paid, and said on the page; none from the third rebirth on.
	for bi in n_bonus:
		game.rebirth["count"] = bi
		var bd: Dictionary = Data.REBIRTH_BONUS[bi]
		var b_extra: int = mini(int(100.0 * (float(bd["x"]) - 1.0)), int(bd["cap"])) + int(bd["add"])
		var b_now: int = game.rebirth_pending()
		var b_line: String = page.forecast_line()
		if b_extra == 0:   # 1.11.x: the second rebirth's flat bonus is folded into the curve
			_check(b_now == 100 and not b_line.contains("bonus"), "c2: rebirth %d pays the curve alone (%d)" % [bi + 1, b_now])
			continue
		_check(b_now == 100 + b_extra and int(game.rebirth_forecast()["now"]) == b_now and b_line.contains("Now: %s pts" % game.group(b_now)) and b_line.contains("Includes %s bonus points (first rebirths)." % game.group(b_extra)), "c2: rebirth %d at £10B pays %d with its bonus, and the page says so (%s)" % [bi + 1, b_now, b_line.replace("\n", " ")])
	game.rebirth["count"] = n_bonus
	_check(game.rebirth_pending() == 100 and not page.forecast_line().contains("bonus"), "c2: the third rebirth has no bonus")
	game.cash = 1.0e21
	game.recalc()
	game.rebirth["count"] = 0
	var cap0: int = int(Data.REBIRTH_BONUS[0]["cap"]) + int(Data.REBIRTH_BONUS[0]["add"])
	_check(game.rebirth_pending() - game.rbp_for(game.run_gain()) == cap0, "c2: months of waiting get at most +%d from the first bonus" % cap0)
	game.rebirth["count"] = 0
	game.cash = Data.RBP_REF
	game.recalc()
	# Good time: at once while the tree is young...
	_check(game.rebirth_good_time(), "c2: a first rebirth is a good time as soon as it opens")
	game.cash = Data.REBIRTH_MIN * 0.5
	game.recalc()
	_check(not game.rebirth_good_time(), "c2: and never before it opens")
	# ...then once waiting stops adding to points per day (a day ago from the history).
	game.rebirth["count"] = Data.REBIRTH_BONUS.size()
	var t: float = game.now()
	var t0: float = t - 10.0 * 86400.0
	game.counters["run_started"] = t0
	game.counters["run_start_cash"] = 0.0
	var grow := func(d: float) -> float: return 1.0e7 * pow(2.0, d)   # doubling every day of play
	var flat := func(d: float) -> float: return 1.0e7 * pow(2.0, minf(d, 7.0))   # then stuck from day 7
	var hist := func(f: Callable, upto: float) -> Array:
		var hs: Array = []
		var d := 0.0
		while d <= upto:
			hs.append([t0 + d * 86400.0, f.call(d), 0.0])   # a visit's entries, every 2 hours of play
			d += 1.0 / 12.0
		return hs
	game.history = hist.call(grow, 9.9)
	game.cash = grow.call(10.0)
	game.recalc()
	_check(game.rebirth_pending() > 0 and game.rebirth_rate_trend() > 1.0 and not game.rebirth_good_time(), "c2: still growing fast: not yet (trend %.2f)" % game.rebirth_rate_trend())
	game.history = hist.call(flat, 9.9)
	game.cash = flat.call(10.0)
	_check(game.rebirth_rate_trend() <= 1.0 and game.rebirth_good_time(), "c2: growth has stalled: Good time (trend %.2f)" % game.rebirth_rate_trend())
	# A megaproject on its last stage holds Good time until it is built (a
	# rebirth would throw it away); an earlier stage never does.
	var mg_keep: Dictionary = game.mega.duplicate(true)
	var mg_id := String(Data.MEGAPROJECTS[0]["id"])
	game.mega[mg_id] = {"stage": Data.MEGA_STAGES - 1, "perks": ["biz", "biz", "biz"], "next": "biz", "until": game.now() + 3600.0}
	var held: bool = not game.rebirth_good_time() and game.can_rebirth()
	game.mega[mg_id]["stage"] = Data.MEGA_STAGES - 2
	_check(held and game.rebirth_good_time(), "c2: Good time waits for a megaproject's last stage, and only that; a rebirth stays open")
	game.mega = mg_keep
	game.history = hist.call(grow, 9.9)
	game.cash = grow.call(9.9) * 0.5
	_check(not game.rebirth_good_time(), "c2: a dip from a big buy doesn't set it off (best net worth counts, trend %.2f)" % game.rebirth_rate_trend())
	game.history = hist.call(grow, 8.75)   # then a day off: 30 hours away, which pays only the away cap
	game.cash = grow.call(8.75) * 1.3
	_check(not game.rebirth_good_time(), "c2: back from a day off, the time away counts only as paid (trend %.2f)" % game.rebirth_rate_trend())
	game.counters["run_started"] = t - 1.5 * 86400.0
	_check(not game.rebirth_good_time(), "c2: and a run under two days old is too soon to say")
	var rs := FileAccess.get_file_as_string("res://tests/pacing_sim.gd")
	_check(rs.contains("go = g.rebirth_good_time()"), "c2: the robot rebirths on the game's own Good time")
	# The gift: the first companies open, under last run's names.
	_new_game(game, true)
	game.cash = 1.0e6
	game.open_business("shop", "Corner Test")
	game.cash = Data.REBIRTH_MIN * 2.0
	game.recalc()
	_check(game.do_rebirth() > 0 and String(game.biz.get("shop", {}).get("name", "")) == "Corner Test" and String(game.biz.get("food", {}).get("name", "")) == String(Data.BUSINESSES[1]["names"][0]) and game.biz.has("taxi"), "c2: a rebirth opens shop, food and taxi (last run's name kept)")
	_check(game.income_per_hour > 0.0 and game.rebirth_pending() == 0 and game.do_rebirth() == 0, "c2: they earn from the start, and a second rebirth straight after gives nothing")
	_new_game(game, true)


func _r3_small(game) -> void:
	## Round 3: a rebirth clears the borrowing history with the loan; text that
	## isn't a code says so (not the bare "didn't work").
	_new_game(game, true)
	game.sim_time = 1.7e9
	game.cash = 0.0
	game.take_loan(game.loan_limit(), 0)
	_check(game.loan_heat() > 0.5, "R3: a loan leaves borrowing heat")
	game.cash = game.rebirth_at() * 2.0
	_check(game.do_rebirth() > 0, "R3: the rebirth went through")
	_check(game.loan_heat() == 0.0 and is_equal_approx(game.loan_fee_now(0), float(game.loan_term(0)["fee"])), "R3: after a rebirth the first loan costs its plain price")
	var guard0: bool = game.restore_guard
	game.restore_guard = false
	_check(not game.restore_code("hello world") and game.restore_error != "", "R3: plain text gets a reason (%s)" % game.restore_error)
	var c3: String = game.backup_code()
	_check(game.restore_code(c3.substr(0, 1).to_lower() + c3.substr(1)), "R3: a code whose first letter a phone made small still restores (%s)" % game.restore_error)
	game.restore_guard = guard0
	# Time away fades the head start: income shown after it is the rate now.
	game.cash = 5.0e4
	game.open_business("shop", Data.business("shop")["names"][0])
	for i in 8:
		game.buy_unit("shop")
	game.counters["run_earned"] = 0.0
	game.recalc()
	game.apply_offline(8.0 * 3600.0)
	var ih_away: float = game.income_per_hour
	game.recalc()
	_check(is_equal_approx(ih_away, game.income_per_hour), "R3: income after time away is already the new rate (%s, %s)" % [game.money(ih_away), game.money(game.income_per_hour)])
	# R22: exact powers of ten (log10(1000) came out as 2.999...).
	_check(is_equal_approx(CasinoGame.nice(1000.0), 1000.0) and is_equal_approx(CasinoGame.nice(1.0e6), 1.0e6) and is_equal_approx(CasinoGame.nice(1.0e12), 1.0e12), "R3: the casino's nice() keeps £1K, £1M and £1T (it halved them)")
	_check(game.money_short(1.0e66) == game.money_short(1.0e66 * 1.0000001) and not game.money_short(1.0e66).contains("9.9"), "R3: big numbers at an exact power of ten keep their first figure (%s)" % game.money_short(1.0e66))
	# Wave 4: an offer lapses after half an hour of play (its price went stale).
	game.deal = {"kind": "buyer", "id": "shop", "age": 0.0}
	game.tick_deals(game.DEAL_LIFE_S + 1.0)
	_check(game.deal.is_empty(), "R4: a deal lapses after %d minutes of play" % int(game.DEAL_LIFE_S / 60.0))
	# The guide carries on after a restart in its first minute (it was ended
	# for good once the save had a tap: "an old save").
	game.taps = 12
	game.ui["guide_done"] = false
	game.ui["guide_step"] = 1
	var host := Control.new()
	Guide.maybe_start(host)
	_check(not bool(game.ui.get("guide_done", false)) and host.get_child_count() == 1, "R3: a guide under way carries on after a restart")
	host.free()
	game.ui.erase("guide_step")
	var host2 := Control.new()
	Guide.maybe_start(host2)
	_check(bool(game.ui.get("guide_done", false)), "R3: a save that never had the guide (taps, no step) still skips it")
	host2.free()
	game.sim_time = -1.0
	_new_game(game, true)


func _r5_count_zero(game) -> void:
	## r5: a money count that starts at £0 shows "£0", not a blank (Profile's net worth).
	var cl := CountLabel.new(func(v: float) -> String: return game.money_short(v))
	cl.set_value(0.0)
	_check(cl.text != "", "r5: a count at £0 shows it (%s)" % cl.text)
	cl.caps_money = true
	cl.set_value(1.34e15, true)
	_check(cl.get_theme_font("font") == UI.caps_font(cl.text) and UI.caps_font("£1.34Qa") == UI.SEMI, "r6: a display figure with Qa uses the small-letter font (%s)" % cl.text)
	cl.free()
	var rec = load("res://scripts/records_page.gd")
	_check(not String(rec.days_text(40.0 / 1440.0)).contains("0.0") and rec.days_text(3.0) == "3.0 days", "r6: a 40-minute run reads %s, not 0.0 days" % rec.days_text(40.0 / 1440.0))
	var riv = load("res://scripts/rivals_page.gd")
	var sci0: bool = game.sci
	game.sci = true
	_check(riv.units_key([{"worth": 7.0e18}]) == "", "r6: with scientific numbers Rivals explains no Qi")
	game.sci = sci0


func _r5_boost_kept(game) -> void:
	## r5: a Rush or Frenzy waiting to claim at a rebirth isn't started and
	## wiped: its cash is paid, and the boost waits in the new run.
	_new_game(game, true)
	game.sim_time = 1.75e9
	game.cash = game.rebirth_at() * 2.0
	game.add_reward("cal:t:1", "streak", "Day 2 gift · Rush", 1000.0)
	game.reward_for("cal:t:1")["boost"] = "rush"
	game.add_reward("season:t:1", "season", "Season · Frenzy", 0.0)
	game.reward_for("season:t:1")["boost"] = "frenzy"
	game.add_reward("plain:t", "streak", "A gift", 500.0)
	var got: int = game.do_rebirth()
	var keys: Array = game.rewards.map(func(r): return String(r.get("key", "")))
	_check(got > 0 and keys.has("cal:t:1") and keys.has("season:t:1") and not keys.has("plain:t"), "r5 boosts: a waiting Rush and Frenzy wait in the new run; a cash gift was paid (%s)" % str(keys))
	_check(float(game.reward_for("cal:t:1").get("amount", -1.0)) == 0.0 and game.rush_until <= game.now(), "r5 boosts: the Rush's cash came at the rebirth, and no Rush runs yet")
	var r0: float = game.rush_until
	game.claim("cal:t:1")
	_check(game.rush_until >= game.now() + Data.RUSH_S - 1.0 and game.rush_until > r0, "r5 boosts: claimed in the new run, the Rush starts in full")


func _r4_loan(game) -> void:
	## R4: net worth takes off what paying the loan off now costs (loan_owed),
	## not every future payment with its interest. Borrowing moves worth by the
	## fee owed today only; repaying early never raises it (or rebirth points).
	_new_game(game, true)
	game.sim_time = 1.7e9
	game.cash = 5.0e6
	var nw0: float = game.net_worth()
	var rp0: int = game.rebirth_pending()
	var amt: float = minf(1.0e6, game.loan_limit())
	_check(game.take_loan(amt, 1), "R4 loan: a loan is taken")
	var nw1: float = game.net_worth()
	_check(absf((nw0 - nw1) - (game.loan_owed() - amt)) < 0.01 and game.loan_left_total() > game.loan_owed() + 1.0, "R4 loan: borrowing cuts net worth by the fee owed today only (%s), not the future interest (%s)" % [game.money_short(nw0 - nw1), game.money_short(game.loan_left_total() - amt)])
	_check(game.rebirth_pending() <= rp0, "R4 loan: borrowing never adds rebirth points")
	game.sim_time += 3.0 * 3600.0
	var nw2: float = game.net_worth()
	var part := minf(game.cash, game.loan_owed() * 0.4)
	game.pay_loan(part)
	_check(game.net_worth() <= nw2 + 0.01, "R4 loan: paying part early never raises net worth")
	var nw3: float = game.net_worth()
	game.pay_loan(game.loan_owed())
	_check(game.loan().is_empty() and game.net_worth() <= nw3 + 0.01 and game.net_worth() <= nw0 + 0.01, "R4 loan: paying it all off early never raises net worth or rebirth points past before the loan")
	_check(game.rebirth_pending() <= rp0, "R4 loan: nor the rebirth points after paying off")
	# An old save's loan (flat fee, no rate) loads and counts only what is owed.
	var ol: Dictionary = JSON.parse_string(game.save_json())
	ol["version"] = 22
	ol["bank"] = {"saved": 0.0, "loan": {"amount": 1000.0, "payment": 250.0, "left": 5, "next": game.now() + 4.0 * 3600.0}}
	game.bank = game._migrate(ol)["bank"]
	var cb: float = game.net_worth() + game.loan_owed()
	_check(absf(game.loan_owed() - 1250.0) < 0.01 and is_finite(game.net_worth()) and absf(cb - (game.net_worth() + 1250.0)) < 0.01, "R4 loan: an old save's flat-fee loan counts only what is owed (%s)" % game.money_short(game.loan_owed()))
	game.bank = {"saved": 0.0, "loan": {}}


func _r2_econ(game) -> void:
	## R2 economy: loans cost more the more often you borrow; Better managers
	## pay for themselves; Records dates for Rebirths and golden suns.
	_new_game(game, true)
	game.sim_time = 1.7e9
	game.cash = 0.0
	var lim: float = game.loan_limit()
	var f0: float = game.loan_fee_now(0)
	_check(is_equal_approx(f0, float(game.loan_term(0)["fee"])) and game.loan_heat() == 0.0, "R2 loans: with no recent loan a term costs its plain price")
	_check(game.take_loan(lim, 0), "R2 loans: the first loan is taken")
	var q1: Dictionary = game.loan_quote(lim, 0)
	_check(absf(game.loan_heat() - 1.0) < 0.001 and is_equal_approx(float(game.loan_quote(lim, 0)["fee"]), f0 * 2.0), "R2 loans: the next one costs double (x2 interest) right after")
	_check(absf(game.loan_fee_of(game.loan()) - f0) < 1.0e-6, "R2 loans: the running loan keeps the price it was taken at")
	game.cash = 1.0e30
	game.pay_loan(game.loan_owed())
	game.cash = 0.0
	game.sim_time += 3.0 * 86400.0
	_check(game.loan_heat() < 0.001, "R2 loans: three days later the heat has gone")
	_check(is_equal_approx(game.loan_fee_now(0), f0), "R2 loans: three days later the price is the plain one again")
	# Borrowing every day: the price keeps climbing (capped), never back to plain.
	var fee_prev := f0
	var climbed := true
	for d in 8:
		var okd: bool = game.take_loan(lim, 0)
		var fnow: float = game.loan_fee_now(0)
		climbed = climbed and okd and fnow >= fee_prev - 1.0e-9
		fee_prev = fnow
		game.cash = 1.0e30
		game.pay_loan(1.0e30)
		game.cash = 0.0
		game.sim_time += 86400.0
	_check(climbed and game.loan_fee_now(0) > f0 * 1.9 and game.loan_heat_mult() <= 1.0 + Data.LOAN_HEAT_X * Data.LOAN_HEAT_MAX + 1.0e-9, "R2 loans: a loan every day costs more than twice the plain price (now x%.1f)" % game.loan_heat_mult())
	_check(BankPage.loan_rule_text().find("2%") >= 0 and BankPage.loan_rule_text().find("Recent loans") >= 0, "R2 loans: the Borrow sheet states the rule, the heat now and the 2% least")
	var old_save: Dictionary = JSON.parse_string(game.save_json())
	old_save["version"] = 56
	(old_save["counters"] as Dictionary).erase("loan_heat")
	var mig: Dictionary = game._migrate(old_save)
	_check(int(mig["version"]) == game.SAVE_VERSION and game.SAVE_VERSION >= 57, "R2: a v56 save migrates to the new version")
	# Better managers.
	_new_game(game, true)
	game.cash = 1.0e9
	game.open_business("shop", "R2 Test")
	game.biz["shop"]["units"] = 2
	game.hire_manager("shop")
	game.recalc()
	var inc0: float = game.biz_income("shop")
	game.upgrades["mgr"] = true
	game.recalc()
	var inc1: float = game.biz_income("shop")
	game.upgrades.erase("mgr")
	game.recalc()
	_check(absf(inc1 / inc0 - 1.0 / (1.0 - Data.MANAGER_CUT)) < 0.001, "R2 managers: Better managers lift a managed company's pay by %.1f%% (the whole 10%% cut)" % ((inc1 / inc0 - 1.0) * 100.0))
	_check(float(game.upgrade("mgr")[3]) == Data.UP_MGR_PRICE and Data.UP_MGR_PRICE <= 1.0e9, "R2 managers: Better managers is a mid-game price (%s)" % game.money_short(Data.UP_MGR_PRICE))
	# Records dates.
	_new_game(game, true)
	var r0: Array = game.records()
	_check(float(r0[9][2]) == 0.0 and float(r0[10][2]) == 0.0, "R2 records: no dates before a rebirth or a sun")
	game.rebirth["runs"] = [{"n": 1, "days": 3.0, "gain": 1.0, "pts": 5.0, "tw": 1.0, "at": 1.7e9}]
	game.sim_time = 1.7e9 + 100.0
	game.catch_sun()
	var r1: Array = game.records()
	_check(String(r1[9][0]) == "Rebirths" and float(r1[9][2]) == 1.7e9, "R2 records: Rebirths shows the date of the last one")
	_check(String(r1[10][0]) == "Golden suns caught" and float(r1[10][2]) > 0.0, "R2 records: Golden suns caught shows when the last was caught")
	game.sim_time = -1.0
	_new_game(game, true)   # leave a clean game for the next group


func _rbfix(game) -> void:
	## Whole-game fixes (1.4.x): no free rebirth from the tree's start cash,
	## every achievement can be won, and mining's cap holds after the tree.
	game.restore_guard = false
	# 1. A rebirth pays only for what the run added, not for the start cash.
	_new_game(game, true)
	var last := ""
	var dearest := -1
	for n in RebirthTree.nodes():
		if String(n["id"]) != "core":
			game.rebirth["nodes"][String(n["id"])] = true
			if int(n["cost"]) > dearest:
				dearest = int(n["cost"])
				last = String(n["id"])
	game.rebirth["nodes"].erase(last)   # one node left, so rebirth stays open
	game._rb_cache = {}
	game.cash = 1.0e13
	game.recalc()
	_check(not game.tree_complete() and game.do_rebirth() > 0, "rbfix: rebirth with all but one node of the tree")
	var start: float = game.cash
	_check(start < game.rebirth_min() and start > 1.0e6 and is_equal_approx(start, RebirthTree.start_cash(game.rb("start"))), "rbfix: the full tree's start cash helps but stays under what a rebirth needs (1.12 soft cap: %s)" % game.money_short(start))
	_check(RebirthTree.start_cash(20.0) < 1.0e9 and RebirthTree.start_cash(5.0) == 2.0e4 * pow(2.5, 4.0), "1.12: the head start grows past £1M only slowly (20 steps %s), early steps as before" % game.money_short(RebirthTree.start_cash(20.0)))
	_check(game.rebirth_pending() == 0 and not game.can_rebirth() and game.do_rebirth() == 0, "rbfix: no rebirth again at once on the start cash alone")
	var gift_v: float = game.business_value()
	_check(is_equal_approx(game.rebirth_at(), start + gift_v + game.rebirth_min()) and is_equal_approx(float(game.counters.get("run_start_cash", -1.0)), start + gift_v), "rbfix: rebirth opens at the start cash (and the gift's companies) plus %s" % game.money_short(game.rebirth_min()))
	game.save_game()
	game.counters.erase("run_start_cash")
	game.load_game()
	_check(is_equal_approx(game.run_start_worth(), start + gift_v), "rbfix: the run's start cash survives a save and load")
	# Old saves have no run_start_cash: it is worked out from the tree, so they can't chain either.
	game.counters.erase("run_start_cash")
	game.rewards.clear()   # this test game's first medals (net worth £100K to £1B: £1.1B in all, some crossed at once on the start cash) wait to claim; once ever, so a real player had them in run 1
	_check(is_equal_approx(game.run_start_worth(), RebirthTree.start_cash(game.rb("start"))) and game.rebirth_pending() == 0, "rbfix: an old save without the run's start cash uses the tree's (no free rebirth; gain %s, %d)" % [game.money_short(game.run_gain()), game.rebirth_pending()])
	game.counters["run_start_cash"] = start + gift_v
	# Spending the start cash on everything at once can't lift net worth past it.
	var spent_ok := true
	for b in game.businesses():
		game.open_business(String(b["id"]), "Chain " + String(b["id"]))
	for id in game.biz.keys():
		game.buy_units(id, 50)
	for i in game.property_count():
		game.buy_property(i)
	for c in game.collections():
		for i in (c["items"] as Array).size():
			game.buy_item(String(c["id"]), i)
	while game.move_home():
		pass
	game.buy_asset("share", String(Data.STOCKS[0][0]), game.cash * 0.3)
	game.buy_asset("coin", String(Data.COINS[0][0]), game.cash * 0.3)
	game.take_loan(game.loan_limit())
	game.recalc()
	spent_ok = game.run_gain() < game.rebirth_min() and game.rebirth_pending() == 0
	_check(spent_ok, "rbfix: buying everything with the start cash gives no rebirth (gain %s, %d companies, %d properties, pending %d, waiting %s, min %s)" % [game.money_short(game.run_gain()), game.biz.size(), game.props.size(), game.rebirth_pending(), game.money_short(game.claims_waiting()), game.money_short(game.rebirth_min())])
	game.cash = start
	game.rewards.clear()   # goals the buys above finished would count too (a rebirth claims them)
	game.cash += game.rebirth_min() * 0.99 - game.run_gain()
	game.recalc()
	_check(game.rebirth_pending() == 0, "rbfix: just under %s earned still gives nothing" % game.money_short(game.rebirth_min()))
	game.cash += game.rebirth_min() * 0.02
	game.recalc()
	_check(game.can_rebirth() and game.rebirth_pending() == game.with_bonus(game.rbp_for(game.run_gain())) and game.rebirth_pending() >= game.rbp_for(game.rebirth_min()), "rbfix: %s earned on top opens it again (%d RBP)" % [game.money_short(game.rebirth_min()), game.rebirth_pending()])
	# Honest play pays the same: no start nodes, so nothing is taken off.
	_new_game(game, true)
	game.cash = 1.0e13
	game.recalc()
	_check(game.run_start_worth() == 0.0 and game.rebirth_pending() == game.with_bonus(1258), "rbfix: a run with no start cash still gets 1,258 RBP at £10T (and the first bonus)")
	# 2. Every count achievement asks for no more than exists in Data.
	var most := {"biz": Data.BUSINESSES.size(), "props": Data.PROPERTIES.size(), "collections": Data.COLLECTIONS.size(),
		"mergers": Data.MERGERS.size(), "home": Data.HOMES.size() - 1, "managers": Data.BUSINESSES.size(),
		"level": Data.MAX_LEVEL, "synergies": Data.SYNERGIES.size(), "full50": Data.BUSINESSES.size(),
		"upgrades": Data.UPGRADES.size(), "rivals": Data.RIVALS.size(), "expansions": Data.BUSINESSES.size() * Data.MAX_STAGE,
		"apps": Data.PC_APPS.filter(func(x): return not bool(x["builtin"]) and int(x["step"]) <= Data.PC_STEP).size(),
		"megas": Data.MEGAPROJECTS.size(), "secrets": Data.SECRETS.size()}
	var open_ended := ["taps", "worth", "shares", "crypto_profit", "dividends", "stake_earned", "suns", "deals", "goals", "boosts",
		"recorded", "edited", "uploaded", "subs"]
	var bad: Array = []
	for a in game.achievements():
		var m := String(a["m"])
		if most.has(m):
			if float(a["goal"]) > float(most[m]):
				bad.append("%s (%d of %d)" % [a["id"], int(a["goal"]), int(most[m])])
		elif not m in open_ended:
			bad.append("%s (metric %s not listed)" % [a["id"], m])
	_check(bad.is_empty(), "rbfix: every achievement can be won from Data %s" % str(bad))
	var office := {}
	for a in game.achievements():
		if String(a["id"]) == "office_10":
			office = a
	_check(not office.is_empty() and int(office["goal"]) == Data.UPGRADES.size(), "rbfix: the last Head office medal keeps its id and asks for every upgrade (%d)" % Data.UPGRADES.size())
	game.cash = 1.0e20
	for u in Data.UPGRADES:
		game.buy_upgrade(String(u[0]))
	game._check_achievements()
	_check(game.upgrades.size() == Data.UPGRADES.size() and game.achieved.has("office_10"), "rbfix: buying every Head office upgrade wins it")
	# 3. Mining's cap holds after the tree's mining bonus.
	_eco14_setup(game)
	for n in RebirthTree.nodes():
		game.rebirth["nodes"][String(n["id"])] = true
	game._rb_cache = {}
	for k in 30:
		game.cash = 1.0e15
		game.buy_rig("LTC")
	game.recalc()
	_check(game.rb("mine") > 1.0 and game.mining_capped(), "rbfix: the whole tree's mining bonus on 30 miners hits the cap (+%d%%)" % int(game.rb("mine") * 100.0))
	_check(game.mining_value_per_hour() <= game._mine_cap_value() * 1.000001 and game.mining_value_per_hour() <= game.mine_cap() * game.business_per_hour() * 1.000001 + Data.MINE_CAP_FLOOR, "rbfix: mining with the tree pays no more than its cap (%.1f%% of company income)" % (game.mining_value_per_hour() / maxf(1.0, game.business_per_hour()) * 100.0))
	game.rebirth["nodes"] = {}
	game._rb_cache = {}
	game.recalc()


func _house_sum(game, edges: Array, period_h: float, hours: float) -> float:
	## Income share earned over `hours` (5-minute steps) changing the edge
	## through `edges` every `period_h` hours (as soon as the lock allows).
	var total := 0.0
	var t := 0.0
	var i := 0
	var next := 0.0
	while t < hours * 3600.0:
		if t >= next:
			game.set_edge(int(edges[i % edges.size()]))
			i += 1
			next = t + period_h * 3600.0
		total += game.house_pay("gaming") / game.house_noise() * 300.0
		game.sim_time += 300.0
		game._house_visitors(300.0)
		t += 300.0
	return total / 3600.0


func _house(game) -> void:
	## The Casino company: opened by the Sol Casino node, income from the
	## house edge, a sweet spot per save that is never shown or re-rolled.
	game.restore_guard = false
	_new_game(game, true)
	game.sim_time = 2.0e9
	game.cash = 1.0e9
	_check(not game.open_business("gaming", "Test Casino") and not game.businesses().has(Data.GAMING), "house: no Casino company before the Sol Casino node")
	game.grant_node("u_casino")
	var names: Array = []
	for b in game.businesses():
		names.append(String(b["id"]))
	_check(names.find("gaming") == names.find("hotel") + 1 and game.open_business("gaming", "Test Casino") and game.house_edge() == Data.EDGE_START, "house: the node opens it, listed after the hotel, edge %d%%" % Data.EDGE_START)
	_check(game.metric("biz") == 0.0 and game.completion() == game.completion(), "house: it is tree content, not a step to the company medals")
	# Every seed's sweet spot lies in 8% to 22%, and seeds spread over it.
	var seen := {}
	var keep_seed: int = game.house_seed
	var in_range := true
	for k in 300:
		game.house_seed = game._house_seed_for(1.7e9 + float(k) * 3571.0)
		var sw := int(round(game.house_sweet() * 100.0))
		seen[sw] = true
		in_range = in_range and sw >= int(Data.EDGE_SWEET[0]) and sw <= int(Data.EDGE_SWEET[1])
	_check(in_range and seen.size() >= 13, "house: sweet spots stay in %d%% to %d%% and spread (%d values)" % [int(Data.EDGE_SWEET[0]), int(Data.EDGE_SWEET[1]), seen.size()])
	# The demand curve: visitors fall as the edge rises; settled pay peaks
	# at the sweet spot at exactly 1 (the company's unit_income), nowhere above.
	for sd in [keep_seed, 7, 99]:
		game.house_seed = sd
		var sweet: float = game.house_sweet()
		var mono := true
		var best_e := 0
		var best_p := -1.0
		for e in range(Data.EDGE_MIN, Data.EDGE_MAX + 1):
			var d1 := Data.edge_draw(float(e) / 100.0, sweet)
			var d2 := Data.edge_draw(float(e + 1) / 100.0, sweet)
			mono = mono and d2 < d1
			var p := Data.edge_pay(float(e) / 100.0, sweet, 1.0)
			if p > best_p:
				best_p = p
				best_e = e
		_check(mono and best_e == int(round(sweet * 100.0)) and is_equal_approx(best_p, 1.0), "house: visitors fall with the edge, pay peaks at the sweet spot (seed %d: %d%%)" % [sd, best_e])
	game.house_seed = keep_seed
	var sw0 := int(round(game.house_sweet() * 100.0))
	# Noise: the same at every edge in an hour, never above 1.
	var n_ok := true
	for h in 200:
		game.sim_time = 2.0e9 + float(h) * 3600.0
		var nz: float = game.house_noise()
		n_ok = n_ok and nz <= 1.0 and nz >= 1.0 - Data.VIS_NOISE - 1e-9
	_check(n_ok, "house: the hourly swing stays within 3%, never above 1")
	game.sim_time = 2.1e9
	# Lock: one change every 2 h; a clock set back doesn't open it.
	# The sweet spot is random: when it was the opening edge (1 save in 15)
	# setting it changed nothing, so no lock started. Begin one below it.
	game.biz["gaming"]["edge"] = sw0 - 1
	game.biz["gaming"]["ea"] = 0.0
	_check(game.set_edge(sw0) and not game.set_edge(sw0 + 3) and game.edge_lock_left() > 7000.0, "house: the edge locks for 2 h after a change")
	game.counters["clock_seen"] = game.sim_time
	game.sim_time -= 86400.0
	_check(not game.set_edge(sw0 + 3), "house: setting the clock back doesn't open the lock")
	game.sim_time += 86400.0 + Data.EDGE_LOCK_S + 1.0
	# Settle at the sweet spot, then lag: down is slow, up is at once.
	game._house_visitors(86400.0)
	_check(is_equal_approx(game.house_pay("gaming") / game.house_noise(), 1.0), "house: settled at the sweet spot pays the full rate")
	game.set_edge(maxi(1, sw0 - 5))
	var t_low: float = game.house_target()
	var lv0: float = game.house_level()
	game._house_visitors(3600.0)
	var lv1: float = game.house_level()
	game._house_visitors(12.0 * 3600.0)
	_check(lv1 > lv0 and lv1 < t_low - 0.05 * (t_low - lv0) and absf(game.house_level() - t_low) < 0.01, "house: visitors come back slowly after a lower edge (%.2f, %.2f of %.2f)" % [lv0, lv1, t_low])
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(sw0 + 15)
	_check(absf(game.house_level() - game.house_target()) < 1e-9, "house: visitors leave at once after a higher edge")
	# The real exploit check: no pattern of edges beats sitting at the sweet spot.
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(sw0)
	game._house_visitors(86400.0)
	var base_sum := _house_sum(game, [sw0], 1000.0, 72.0)
	var worst := 0.0
	var worst_txt := ""
	for pat in [[1, 40], [40, 1], [5, 30], [sw0 - 4, sw0 + 4], [sw0 + 4, sw0 - 4], [1, sw0], [sw0 + 8, sw0], [maxi(1, sw0 - 8), sw0 + 2]]:
		for per in [2.0, 3.0, 6.0, 12.0]:
			game.sim_time += Data.EDGE_LOCK_S + 1.0
			game.set_edge(sw0)
			game._house_visitors(86400.0)
			game.sim_time += Data.EDGE_LOCK_S + 1.0
			var got := _house_sum(game, pat, per, 72.0)
			if got / base_sum > worst:
				worst = got / base_sum
				worst_txt = "%s every %d h" % [str(pat), int(per)]
	_check(worst <= 1.0 + 1e-6, "house: no edge pattern beats the sweet spot (best other %.3f of it: %s)" % [worst, worst_txt])
	# Time away pays what the visitors would have, for the paid time only.
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(1)
	game._house_visitors(86400.0)
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(sw0)   # settled at 1%: many visitors; the sweet spot drops them at once
	_check(game.house_level() <= game.house_target() + 1e-9, "house: a jump from 1% to the sweet spot can't keep the 1% crowd")
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(sw0 + 10)
	game._house_visitors(86400.0)
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(sw0)   # few visitors: they come back over the hours away
	game.recalc()
	var r0: float = game.biz_income("gaming")
	var avg: float = game.house_avg(game.sim_time, game.offline_cap_h() * 3600.0)
	var pay0: float = game.house_pay("gaming")
	var c0: float = game.cash
	game.sim_time += 3.0 * 86400.0
	game.apply_offline(3.0 * 86400.0)
	var lv_after: float = game.house_level()
	_check(avg > pay0 and avg < 1.0 and game.cash - c0 >= r0 * game.offline_cap_h() * avg / pay0 * 0.98, "house: time away pays as visitors come back (avg %.2f, start %.2f)" % [avg, pay0])
	var want: float = game._house_level_after(Data.edge_draw(float(sw0 + 10) / 100.0, game.house_sweet()), game.offline_cap_h() * 3600.0)
	_check(absf(lv_after - want) < 0.01, "house: visitors move for the paid time away only (%.3f, want %.3f)" % [lv_after, want])
	# Upgrade steps cost the same at any edge (a starved casino can't buy cheap).
	game.biz["gaming"]["stage"] = 4
	game.biz["gaming"]["units"] = 12
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(sw0)
	game._house_visitors(86400.0)
	var cost_a: float = float(game.biz_up_next("gaming")["cost"])
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(40)
	var cost_b: float = float(game.biz_up_next("gaming")["cost"])
	_check(absf(cost_a - cost_b) <= cost_a * 1e-6, "house: an upgrade step costs the same at any edge (%s, %s)" % [game.money_short(cost_a), game.money_short(cost_b)])
	# The robot's unit gain matches the real income (the same edge factor).
	var sim = load("res://tests/pacing_sim.gd")
	var g40: float = sim.unit_gain(game, "gaming")
	var i40: float = game.biz_income("gaming") / game.house_noise()
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(sw0)
	game._house_visitors(86400.0)
	var gs: float = sim.unit_gain(game, "gaming")
	var is_: float = game.biz_income("gaming") / game.house_noise()
	var b: Dictionary = Data.GAMING
	_check(absf(g40 / gs - i40 / is_) < 1e-6 and is_equal_approx(gs, float(b["unit_income"]) * pow(float(b["stage_mult"]), 3)), "house: the robot's casino gain matches biz_income (%.4f, %.4f)" % [g40 / gs, i40 / is_])
	# Per £, at its best it earns less than the hotel and the TV station.
	var per := func(bd: Dictionary) -> float: return float(bd["unit_income"]) / float(bd["unit_cost"])
	_check(per.call(Data.GAMING) < per.call(Data.business("hotel")) and per.call(Data.GAMING) < per.call(Data.business("tv")), "house: at its sweet spot a table pays less per £ than a hotel floor or a TV channel")
	# Saves: edge, visitors and the lock round-trip; the seed survives
	# rebirth, backup, restore, and an old save always gets the same seed.
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(17)
	var lv_s: float = game.house_level()
	var ea_s: float = float(game.biz["gaming"]["ea"])
	var keep_t: float = game.sim_time
	game.sim_time = -1.0   # the real clock: saves are written
	game.save_game()
	game.load_game()
	_check(game.house_edge() == 17 and absf(game.house_level() - lv_s) < 0.02 and is_equal_approx(float(game.biz["gaming"]["ea"]), ea_s) and game.house_seed == keep_seed, "house: edge, visitors, lock and seed survive a save and load (%d %.3f/%.3f %d/%d)" % [game.house_edge(), game.house_level(), lv_s, game.house_seed, keep_seed])
	var code: String = game.backup_code()
	_check(int(_decode(code).get("house_seed", 0)) == keep_seed, "house: a backup code holds the seed")
	game.house_seed = 12345
	_check(game.restore_code(code) and game.house_seed == keep_seed, "house: a restore brings the same seed back (no re-roll)")
	var old: Dictionary = game.to_dict()
	old.erase("house_seed")
	old["version"] = 24
	var m1: Dictionary = game._migrate(old.duplicate(true))
	var m2: Dictionary = game._migrate(old.duplicate(true))
	_check(int(m1["house_seed"]) == int(m2["house_seed"]) and int(m1["house_seed"]) == game._house_seed_for(float(old["started_at"])) and int(m1["version"]) == game.SAVE_VERSION, "house: an old save always gets the same seed from its start")
	game.restore_code(_code_of(JSON.stringify(old)))
	_check(game.house_seed == game._house_seed_for(float(old["started_at"])), "house: an old backup restores with that same seed")
	game.sim_time = keep_t
	var seed_now: int = game.house_seed
	game.cash = 1.0e13
	game.recalc()
	_check(game.do_rebirth() > 0 and game.house_seed == seed_now and not game.biz.has("gaming"), "house: rebirth keeps the seed, the company goes")
	game.cash = 1.0e9
	_check(game.open_business("gaming", "Again") and game.house_edge() == Data.EDGE_START, "house: a reopened casino starts at %d%%" % Data.EDGE_START)
	# Selling and reopening can't clear the 2 h lock.
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game.set_edge(20)
	game.sell_business("gaming")
	game.open_business("gaming", "Again")
	_check(game.edge_lock_left() > 7000.0 and not game.set_edge(25), "house: selling and reopening keeps the edge lock")
	# A backup from before a change can't come back (no free undo of a bad edge).
	var keep_t2: float = game.sim_time
	game.sim_time = -1.0
	game.restore_guard = true
	game.counters["edge_at"] = 0.0
	game.biz["gaming"]["ea"] = 0.0
	game.counters["clock_seen"] = 0.0
	game.save_game()
	var pre_code: String = game.backup_code()
	var edge_ok: bool = game.set_edge(33)
	_check(edge_ok and not game.restore_code(pre_code) and game.house_edge() == 33, "house: a backup from before an edge change is refused")
	game.restore_guard = false
	game.sim_time = keep_t2
	# Damaged values load safely.
	game.biz["gaming"]["edge"] = "x"
	_check(game.house_edge() == Data.EDGE_START, "house: a non-number edge reads as the start edge")
	game.biz["gaming"]["edge"] = 900.0
	game.biz["gaming"]["lv"] = NAN
	_check(game.house_edge() == Data.EDGE_MAX and is_equal_approx(game.house_level(), game.house_target()) and is_finite(game.biz_income("gaming")), "house: a damaged edge or visitor level reads safely")


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _file_cash(path: String) -> float:
	## The cash in a save file (-1 when it doesn't parse).
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return float(d.get("cash", -1.0)) if typeof(d) == TYPE_DICTIONARY else -1.0


func _savefiles(game) -> void:
	## Fix-all review (save safety): the files on disk, not just the data.
	## Failed writes, damaged files, a newer version, unknown ids and records
	## of the wrong shape never cost a game or stop the game running.
	game.restore_guard = false
	game.sim_time = -1.0
	_new_game(game, true)
	var tmp_abs: String = ProjectSettings.globalize_path(game.SAVE_TMP)
	var trouble := [0]
	var on_trouble := func(_t): trouble[0] += 1
	game.save_trouble.connect(on_trouble)
	# Two saves a moment apart with nothing changed write once (L14).
	game.cash = 111.0
	game.save_game()
	game.cash = 222.0
	game.save_game()
	game.save_game()
	_check(_file_cash(game.SAVE_PATH) == 222.0 and _file_cash(game.SAVE_BAK) == 111.0, "the same save twice in a moment is written once (.bak keeps the one before)")
	# A failed write (full disk): main and .bak stay, the game stays unsaved.
	DirAccess.remove_absolute(tmp_abs)
	DirAccess.make_dir_absolute(tmp_abs)   # a folder where the file goes: every write fails
	game.cash = 333.0
	game.save_game()
	game.cash = 334.0
	game.save_game()
	_check(_file_cash(game.SAVE_PATH) == 222.0 and _file_cash(game.SAVE_BAK) == 111.0, "two failed writes keep both the main save and .bak (%.0f, %.0f)" % [_file_cash(game.SAVE_PATH), _file_cash(game.SAVE_BAK)])
	_check(game._dirty and game.save_failing and trouble[0] == 1, "a failed write keeps the game unsaved and tells the player once (%d)" % trouble[0])
	DirAccess.remove_absolute(tmp_abs)
	game.save_game()
	_check(not game.save_failing and _file_cash(game.SAVE_PATH) == 334.0 and _file_cash(game.SAVE_BAK) == 222.0, "the next save works again")
	# A backup restore goes through the same checked write.
	var rcode: String = game.backup_code()
	DirAccess.make_dir_absolute(tmp_abs)
	game.cash = 9.0
	_check(not game.restore_code(rcode) and game.restore_error != "" and game.cash == 9.0 and _file_cash(game.SAVE_PATH) == 334.0, "a restore that can't write changes nothing")
	DirAccess.remove_absolute(tmp_abs)
	game.save_game()
	# A damaged main with a good .bak: the .bak loads, the damaged one is kept aside.
	game.cash = 444.0
	game.save_game()
	_put(game.SAVE_BAK, FileAccess.get_file_as_string(game.SAVE_PATH))
	_put(game.SAVE_PATH, "{\"version\": 26, \"cash\": 1")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.SAVE_CORRUPT))
	game.load_game()
	_check(absf(game.cash - 444.0) < 1.0 and game.load_notice != "", "a damaged main save loads the .bak (%.0f, %s)" % [game.cash, game.load_notice])
	_check(FileAccess.get_file_as_string(game.SAVE_CORRUPT).begins_with("{\"version\": 26, \"cash\": 1"), "the damaged save is kept aside (save.corrupt.json)")
	game.cash = 445.0
	game.save_game()
	_check(_file_cash(game.SAVE_PATH) == 445.0 and _file_cash(game.SAVE_BAK) >= 444.0, "the next save never moves a damaged main over the good .bak")
	# Wrong types: a main that fails the checks loads the .bak too.
	_put(game.SAVE_PATH, "{\"version\": 26, \"cash\": \"lots\", \"level\": 3}")
	game.load_game()
	_check(absf(game.cash - 444.0) < 1.0, "a main save with a wrong-type cash loads the .bak (%.0f)" % game.cash)
	# Both damaged: a new game, a copy kept, and the player's own code works
	# (this phone's records of old games go with the lost save).
	game.restore_guard = true
	game.cash = 500.0
	game.save_game()
	var lost_code: String = game.backup_code()
	game._guard[str(int(game.started_at))] = game.now() + 3600.0   # an hour on since the code
	game._guard[str(int(game.started_at)) + "!"] = game.now() + 3600.0
	game._guard_write()
	_put(game.SAVE_PATH, "{\"cash\": 5")
	_put(game.SAVE_BAK, "not json")
	game._wipe_dir(game.ring_dir())   # 1.8: no older copies either (they come first: saves_test)
	for f in game.pre_update_files(game.slot_dir):   # nor copies kept before an update (pt4: the last fallback)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(String(f["path"])))
	game.load_game()
	_check(game.cash == 0.0 and game.load_notice.begins_with("Save damaged") and FileAccess.file_exists(game.SAVE_CORRUPT), "both files damaged: a new game, a copy kept, and a message")
	_check(not FileAccess.file_exists(game.GUARD_PATH) and game.restore_code(lost_code) and absf(game.cash - 500.0) < 1.0, "after a lost save the player's own backup code restores")
	# The guard still works otherwise (a reset is not a lost save).
	game._guard[str(int(game.started_at))] = game.now() + 3600.0
	game._guard_write()
	_new_game(game)
	_check(not game.restore_code(lost_code), "a reset still can't be undone with an older code")
	game._guard = {}
	game._guard_write()
	game.restore_guard = false
	# A save made by a newer Sol: not loaded, never overwritten.
	_new_game(game, true)
	game.cash = 555.0
	var newer: Dictionary = JSON.parse_string(game.save_json())
	newer["version"] = game.SAVE_VERSION + 1
	newer["future_field"] = "kept"
	_put(game.SAVE_PATH, JSON.stringify(newer))
	game.load_game()
	game.cash = 1.0
	game.save_game()
	var on_disk = JSON.parse_string(FileAccess.get_file_as_string(game.SAVE_PATH))
	_check(game.save_blocked and game.load_notice == "Made by a newer Sol. Update first." and typeof(on_disk) == TYPE_DICTIONARY and on_disk.get("future_field") == "kept", "a newer save is not loaded or overwritten")
	_check(not game.restore_code(_code_of(JSON.stringify(newer))) and game.restore_error == "Made by a newer Sol. Update first.", "a newer code says to update first")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.SAVE_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.SAVE_BAK))
	game.load_game()
	_check(not game.save_blocked and game.load_notice == "", "no save at all: a quiet new game")
	# Unknown ids (a company, property, item or tree node this version lacks)
	# are dropped on load; nothing fails on the next frames.
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/save_unknown_ids.json"))
	fx["saved_at"] = game.now()
	_put(game.SAVE_PATH, JSON.stringify(fx))
	game.load_game()
	game._process(1.0)
	game.recalc()
	_check(game.biz.has("shop") and not game.biz.has("gone_co") and game.props.has("0") and not game.props.has("999"), "unknown companies and properties are dropped on load")
	_check(game.items.has("watches:0") and game.items.size() == 1 and game.node_owned("u_casino") and not game.rebirth["nodes"].has("gone_node"), "unknown items and tree nodes are dropped on load")
	_check(is_finite(game.net_worth()) and game.items_value() > 0.0 and game.income_per_hour > 0.0, "a save with unknown ids plays on")
	# Records of the wrong shape: repaired or dropped, level clamped, no errors.
	var fb: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/save_bad_shapes.json"))
	fb["saved_at"] = game.now()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.SAVE_BAK))
	_put(game.SAVE_PATH, JSON.stringify(fb))
	game.load_game()
	game._process(1.0)
	game.recalc()
	_check(game.level == Data.MAX_LEVEL and game.biz.has("shop") and int(game.biz["shop"]["stage"]) == 1 and int(game.biz["shop"]["units"]) == 3 and game.biz.has("food") and not game.biz["food"].has("job"),
		"wrong-shape companies are repaired (1.8: a company with a damaged stage stays, at stage 1), the level is clamped")
	_check(not game.shares.has("NRV") and game.shares.has("OSB") and game.loan().is_empty() and not game.rewards.is_empty() and String(game.rewards[0].get("key")) == "r1" and game.payouts.size() == 1, "wrong-shape shares, loans, rewards and payouts are dropped (%s %s %s %s)" % [str(game.shares.keys()), str(game.loan()), str(game.rewards), str(game.payouts)])
	_check(absf(game.cash - 7000.0) < 50.0 and is_finite(game.net_worth()), "a save with damaged records still loads its cash")
	# Both files read but fail the checks: the main still loads (never a new game).
	var fb2: Dictionary = fb.duplicate(true)
	fb2["cash"] = 6000.0
	_put(game.SAVE_PATH, JSON.stringify(fb))
	_put(game.SAVE_BAK, JSON.stringify(fb2))
	game.load_game()
	_check(absf(game.cash - 7000.0) < 50.0 and game.load_notice.begins_with("Save damaged"), "main and .bak both fail the checks: the main loads, repaired, and says so (%.0f)" % game.cash)
	# Odd text in a name still saves and loads.
	_new_game(game, true)
	game.cash = 5.0e4
	game.open_business("shop", "Café Sam ☀ 日")
	game.save_game()
	game.load_game()
	_check(not game.save_failing and String(game.biz["shop"]["name"]) == "Café Sam ☀ 日", "a company name with accents and symbols saves and loads")
	var part_loan: Dictionary = game.to_dict()
	part_loan["bank"] = {"saved": 0.0, "loan": {"left": 2}}
	_check(game.save_problem(part_loan) != "", "a code with half a loan is refused (M7)")
	game.save_trouble.disconnect(on_trouble)
	# Reset: the game before it is kept apart; Reinvest dividends is cleared.
	_new_game(game, true)
	game.cash = 777.0
	game.div_reinvest = true
	game.save_game()
	_new_game(game)
	_check(_file_cash(game.SAVE_PRE_RESET) == 777.0 and not game.div_reinvest, "a reset keeps the old game in save.pre_reset.json and clears Reinvest dividends")
	# Codes stay short: the Stats chart goes in at a coarser step.
	_new_game(game, true)
	for i in game.HISTORY_MAX:
		game.history.append([1.7e9 + i * 300.0, 1000.0 + i, 10.0 + i])
	var hcode: String = game.backup_code()
	var hd: Dictionary = _decode(hcode)
	_check((hd.get("history", []) as Array).size() <= game.CODE_HISTORY_MAX and (hd["history"] as Array).back() == game.history.back(), "a backup code carries a thinned Stats chart (%d points, %d chars)" % [(hd.get("history", []) as Array).size(), hcode.length()])
	# Rebirth brings back every kept field by name.
	_new_game(game, true)
	for k in game.REBIRTH_KEEP:
		_check(k in game, "rebirth keeps a real field: %s" % k)
	game.cash = 1.0e13
	game.taps = 4321
	game.streak = 9
	game.sun_count = 2
	game.div_hour = 7
	game.house_seed = 12345
	game.vibrate = false
	var before: Dictionary = game.to_dict().duplicate(true)
	game.do_rebirth()
	var after: Dictionary = game.to_dict()
	var differ: Array = []
	for k in game.REBIRTH_KEEP:
		if k in ["casino", "counters", "rebirth", "ui", "smart_spend", "daily", "weekly"]:   # changed on purpose (chips go, run counters, earn goals reset)
			continue
		if JSON.stringify(before[k]) != JSON.stringify(after[k]):
			differ.append(k)
	_check(differ.is_empty() and game.rebirths() == 1, "a rebirth keeps every REBIRTH_KEEP field as it was %s" % str(differ))
	game.vibrate = true
	# The free wheel and golden suns: an older code can't come back to re-roll them (a1 H3).
	_new_game(game, true)
	game.grant_node("u_casino")
	game.casino.erase("wheel_day")
	game.save_game()
	var wcode: String = game.backup_code()
	game.restore_guard = true
	game.spin_wheel()
	_check(not game.restore_code(wcode) and game.restore_error.contains("spin"), "a backup from before a wheel spin can't spin again")
	game._guard = {}
	game._guard_write()
	var scode: String = game.backup_code()
	game.catch_sun()
	_check(not game.restore_code(scode) and game.restore_error.contains("sun"), "a backup from before a golden sun can't catch it again")
	game._guard = {}
	game._guard_write()
	game.restore_guard = false
	# Keep screen on: off by default (a2 H3); the Settings switch turns it on.
	_check(ProjectSettings.get_setting("display/window/energy_saving/keep_screen_on") == false, "the screen may sleep unless Keep screen on is switched on")
	_new_game(game, true)

func _w2fix(game) -> void:
	## 1.5.x full review, economy (W2): each fix holds.
	game.restore_guard = false
	# a1 L14: a second Rush adds its time on, never cuts a running one short.
	_eco14_setup(game)
	game.rush_until = game.now() + 500.0
	game.frenzy_until = 0.0
	var ok_rush := true
	for k in 40:
		game._tap_rng.seed = k
		var r0: float = game.rush_until
		var f0: float = game.frenzy_until
		game.catch_sun()
		if game.last_sun == "rush":
			ok_rush = ok_rush and absf(game.rush_until - (r0 + Data.RUSH_S)) < 0.01
		elif game.last_sun == "frenzy":
			ok_rush = ok_rush and absf(game.frenzy_until - (maxf(f0, game.now()) + Data.FRENZY_S)) < 0.01
	_check(ok_rush, "a1 L14: a Rush or Frenzy from a sun adds on to one already running")
	# a2 L13: rewards go through safe_money too.
	game.cash = 1.0e299
	game._pay(INF)
	_check(is_finite(game.cash) and game.cash <= game.MONEY_MAX and is_finite(game.total_earned), "a2 L13: a huge reward can't make cash infinite")
	game._pay(NAN)
	_check(not is_nan(game.cash), "a2 L13: a NaN reward pays nothing")
	# a1 M12: an ended term waiting in the claim list still counts in net worth.
	_eco14_setup(game)
	var t0: float = game.now()
	game.open_term(1, 1.0e6)
	var nw0: float = game.net_worth()
	game.sim_time = t0 + 86400.0 + 10.0
	game._tick_terms()
	var waiting: float = game.terms_waiting()
	_check(waiting > 1.0e6 and game.terms_total() == 0.0 and game.net_worth() >= nw0 + waiting - 1.0e6 - 1.0, "a1 M12: a matured term counts in net worth until claimed (%s)" % game.money_short(waiting))
	var nw1: float = game.net_worth()
	game.claim_all("term")
	_check(absf(game.net_worth() - nw1) < 1.0, "a1 M12: claiming it doesn't change net worth")
	# a1 L16: rewards are sized without dividends.
	_eco14_setup(game)
	game._income_parts["div"] = game.cap_income() * 5.0
	game.income_per_hour = float(game._income_parts["biz"]) + float(game._income_parts["div"]) + float(game._income_parts["rent"])
	_check(absf(game.daily_reward() - maxf(Data.DAILY_REWARD_MIN, game.cap_income() * Data.DAILY_REWARD_H)) < 0.01 and game.reward_income() < game.base_income(), "a1 L16: a daily goal pays hours of company income and rent, not dividends")
	game.recalc()
	# a2 M10: a clock set back pulls the x2 income boost back too.
	_eco14_setup(game)
	game.sim_time = -1.0
	game.ibost_until = game.now() + 600.0
	game._last_now = game.now() + 3600.0   # the clock just went back an hour
	game._process(0.016)
	_check(game.ibost_until < game.now() - 2000.0, "a2 M10: a clock set back pulls the x2 income boost back with it")
	game.ibost_until = 0.0
	game._last_now = 0.0
	# a2 M9: clock_seen is trusted at most 2 days ahead; terms wait while the clock is behind.
	_eco14_setup(game)
	var ct: float = game.now()
	game.counters["clock_seen"] = ct + 400.0 * 86400.0   # a phone once set a year ahead
	game._tick_terms()
	_check(absf(float(game.counters["clock_seen"]) - (ct + Data.CLOCK_TRUST_S)) < 1.0, "a2 M9: the latest time seen is trusted at most 7 days ahead")
	_check(game.clock_behind_s() > 86400.0 and game.term_block_reason() != "" and not game.open_term(1, 1000.0), "a2 M9: no term starts while the clock is behind (%s)" % game.term_block_reason())
	_check(_ss_first(game, 1.0, _ss_allow(["bank"])) != "term", "a2 M9: Smart spend opens no term then either")
	game.away_notes = []
	game.counters["clock_note"] = 0.0
	game.apply_offline(0.0)
	_check(game.away_unseen and str(game.away_notes).contains("behind"), "a1 M11: the away card says the clock is behind (%s)" % str(game.away_notes))
	game.away_notes = []
	game.apply_offline(0.0)
	_check(not str(game.away_notes).contains("behind"), "a1 M11: and says it once")
	game.sim_time = ct + Data.CLOCK_TRUST_S + 60.0
	game._tick_terms()
	_check(game.clock_behind_s() == 0.0 and game.term_block_reason() == "" and game.open_term(1, 1000.0), "a2 M9: a week on, all is normal again")
	# The pull-back happens once per save: a clock set back 8 days, then
	# forward again, can't pay time away over and over.
	var cfl: float = game.now()
	var paid_flick := 0.0
	for flick in 3:
		game.sim_time = cfl - 8.0 * 86400.0
		game._tick_terms()
		game._paused_at = game.sim_time
		game.sim_time = cfl + 60.0 * float(flick + 1)
		var cc0: float = game.cash
		game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		game._tick_terms()
		paid_flick += game.cash - cc0
	_check(paid_flick <= game.income_per_hour * 0.1 + 1.0, "a2 M9: a clock set back 8 days and forward again pays nothing (%.2f h)" % (paid_flick / maxf(1.0, game.income_per_hour)))
	# a1 M6: managers start expansions during time away, when the pay covered them.
	_eco14_setup(game)
	var mid := "shop"
	game.biz[mid]["units"] = game.capacity(mid)
	game.cash = 1.0e30
	game.hire_manager(mid)
	game.recalc()
	var ec: float = game.expansion_cost(mid)
	var es: float = game.expansion_seconds(mid)
	game.cash = ec   # enough at the start: the expansion starts as you leave
	var gap: float = 8.0 * 3600.0
	var st0: int = int(game.biz[mid]["stage"])
	game.sim_time += gap
	game.apply_offline(gap)
	var paid_h: float = (game.away_earned) / maxf(1.0, game.income_per_hour)
	var exp_left: float = game.expansion_left(mid) if game.expanding(mid) else 0.0
	_check(int(game.away_parts.get("managers_started", 0)) >= 1 and (int(game.biz[mid]["stage"]) > st0 or exp_left < es - 1.0), "a1 M6: a manager started the expansion while you were away (%.0f s left of %.0f, cost %s, pay %.1f h)" % [exp_left, es, game.money_short(ec), paid_h])
	# a1 M7 / a3 M7 / M13: see the auto clicker and mining checks; tree sums stay at their caps.
	var sums := {}
	for n in RebirthTree.nodes():
		for k in (n["fx"] as Dictionary).keys():
			sums[k] = float(sums.get(k, 0.0)) + float(n["fx"][k])
	_check(absf(float(sums["rbp"]) - 0.5) < 1e-6 and absf(float(sums["speed"]) - 0.5) < 1e-6 and 1 + int(round(float(sums["level"]))) == Data.MAX_LEVEL, "a1 M13: RBP, speed and start level add up to exactly their caps (%s, %s, %s)" % [str(sums["rbp"]), str(sums["speed"]), str(sums["level"])])
	_eco14_setup(game)
	var cap0: float = game.mine_cap()
	game.rebirth["nodes"] = {"dig_g": true, "dig_t3": true}
	game._rb_cache = {}
	_check(game.mine_cap() > cap0 and absf(game.mine_cap() - cap0 - Data.MINE_CAP_TREE * game.rb("mine")) < 1e-9, "a1 M13: the tree's mining lifts the mining cap")
	game.rebirth["nodes"] = {}
	game._rb_cache = {}
	# H5: every node costs no more than before 1.5.x, so no save goes below zero.
	var dear := 0
	for n in RebirthTree.nodes():
		if String(n["kind"]) in ["core", "unlock"]:
			continue
		if int(n["cost"]) > int(round(_old_cost(n))) * Data.RBP_SCALE:   # 1.8.2: points and prices x10
			dear += 1
	_check(dear == 0, "H5: no tree node got dearer (%d did)" % dear)
	# a6 #6: always-on twists slow expansions; Normal and timed ones don't.
	_eco14_setup(game)
	game.biz["shop"]["tw"] = "auto"
	var e_norm: float = game.expansion_seconds("shop")
	game.biz["shop"]["tw"] = "snacks"
	var e_snack: float = game.expansion_seconds("shop")
	game.biz["shop"]["tw"] = "seasonal"
	var e_season: float = game.expansion_seconds("shop")
	game.biz["taxi"]["night"] = true
	var e_night: float = game.expansion_seconds("taxi")
	game.biz["taxi"]["night"] = false
	_check(absf(e_snack / e_norm - Data.TWIST_SLOW_EXP) < 1e-6 and e_season == e_norm and absf(e_night / game.expansion_seconds("taxi") - Data.TWIST_SLOW_EXP) < 1e-6, "a6 #6: Snacks and night shift slow expansions x%s; Normal and Seasonal don't" % str(Data.TWIST_SLOW_EXP))
	var notes_ok := true
	for tid in Data.TWISTS.keys():
		for t in Data.TWISTS[tid]:
			if String(t[0]) in Data.TWIST_STEADY:
				notes_ok = notes_ok and String(t[2]).contains("slower")
	_check(notes_ok, "a6 #6: every always-on choice says it expands slower")
	game.biz["shop"]["tw"] = "auto"
	game.biz["shop"]["tw"] = "auto"
	# a1 M9: Smart spend keeps the next big step's price from shares, crypto, bank and property.
	_eco14_setup(game)
	var res: float = game.smart_reserve()
	_check(res > 0.0, "a1 M9: there is a next big step to keep for (%s)" % game.money_short(res))
	game.cash = res * 0.9
	var got: Array = game.spend_smart(1.0, _ss_allow(["shares", "crypto", "bank", "prop"]))
	_check(got.is_empty() and absf(game.cash - res * 0.9) < 1.0, "a1 M9: below the reserve, shares, crypto, bank and property buy nothing")
	game.cash = res * 1.5
	got = game.spend_smart(1.0, _ss_allow(["shares", "crypto", "bank", "prop"]))
	_check(not got.is_empty() and game.cash >= res - 1.0, "a1 M9: above it they spend only what is over (cash %s, reserve %s)" % [game.money_short(game.cash), game.money_short(res)])
	# a2 M4: a late game press re-ranks a few times, not once a buy.
	_eco14_setup(game)
	for id in game.biz.keys():
		game.biz[id]["units"] = 0
	game.cash = 1.0e15
	game.recalc()
	got = game.spend_smart(1.0, _ss_allow(["biz", "shares", "crypto", "bank", "prop"]))
	var units_now := 0
	for id in game.biz.keys():
		units_now += int(game.biz[id]["units"])
	_check(units_now >= 50 and game.smart_ranks * 5 <= n_buys_all(got), "a2 M4: %d buys with %d full re-ranks (was one a buy)" % [n_buys_all(got), game.smart_ranks])
	# The same picks as ranking everything after every buy (the old way), on the same game.
	_eco14_setup(game)
	for id in game.biz.keys():
		game.biz[id]["units"] = 0
	game.cash = 3.0e9
	game.recalc()
	var keep_state: Dictionary = game.biz.duplicate(true)
	var keep_syn: Dictionary = game.synergies.duplicate(true)   # 1.6: Smart spend buys synergies too
	var keep_ups: Dictionary = game.upgrades.duplicate(true)
	var fast: Array = game.spend_smart(1.0, _ss_allow(["biz"]))
	var fast_units := {}
	for id in game.biz.keys():
		fast_units[id] = int(game.biz[id]["units"])
	game.biz = keep_state.duplicate(true)
	game.synergies = keep_syn.duplicate(true)
	game.upgrades = keep_ups.duplicate(true)   # the same start: head office upgrades too
	game.cash = 3.0e9
	game.recalc()
	for guard in 3000:
		var op: Array = game._smart_all(game.cash, _ss_allow(["biz"]))
		if op.is_empty():
			break
		var bo: Array = op[0]
		for x in op:
			if float(x[0]) < float(bo[0]):
				bo = x
		if game._smart_buy(bo).is_empty():
			break
	var diff := 0
	for id in game.biz.keys():
		diff += absi(int(game.biz[id]["units"]) - int(fast_units.get(id, 0)))
	_check(not fast.is_empty() and diff <= 2, "a2 M4: the quick way buys the same units as re-ranking every buy (%d apart)" % diff)
	# a1 M8: the casino company pays more but still less per £ than its peers (checked in _house); a rough count.
	_eco14_setup(game)
	game.rebirth["nodes"] = {"u_casino": true}
	game._rb_cache = {}
	game.cash = 1.0e12
	game.open_business("gaming", "Casino")
	game.biz["gaming"]["units"] = 37
	game.recalc()
	var vis: float = game.house_visitors()
	var s2 := str(int(vis))
	_check(vis > 100.0 and s2.substr(2).replace("0", "") == "", "a1 M8: visitors read as a rough count (%s)" % s2)
	game.sim_time += Data.EDGE_LOCK_S + 1.0
	game._house_visitors(3.0 * 3600.0)
	game.set_edge(game.house_edge() + 6)
	_check(int(game.house_compare()["edge"]) > 0 and not bool(game.house_compare()["ready"]), "a6 #12: the last edge is kept; the word waits for 2 h")
	game._house_visitors(3.0 * 3600.0)
	var hc: Dictionary = game.house_compare()
	_check(bool(hc["ready"]) and String(hc["word"]) in ["more", "less", "about the same"], "a6 #12: after 2 h it says how the last edge did (%s)" % str(hc))
	game.rebirth["nodes"] = {}
	game._rb_cache = {}
	game.sim_time = -1.0
	_new_game(game, true)


func n_buys_all(got: Array) -> int:
	var n := 0
	for gg in got:
		var t := String(gg["text"])
		var m := t.rfind(": ")
		if m >= 0 and (t.ends_with(" units") or t.ends_with(" unit")):
			n += int(t.substr(m + 2).split(" ")[0])
		else:
			n += 1
	return n


func _old_cost(n: Dictionary) -> float:
	## A node's price before 1.5.x (rebirth_tree.gd's formulas with scale 1).
	var id := String(n["id"])
	var kind := String(n["kind"])
	var mult := 1.0 if kind == "small" else (2.0 if kind == "notable" else 4.0)
	var parts := id.split("_")
	var path := parts[1] if parts.size() > 1 else ""
	var letter := path.substr(0, 1)
	var k := int(path.substr(1)) if path.length() > 1 and path.substr(1).is_valid_int() else 0
	if id.begins_with("side_"):
		return RebirthTree.SIDE_COST
	if parts.size() == 2 and letter in ["x", "y"] and k > 0:
		return RebirthTree.SPUR_COST * pow(RebirthTree.SPUR_GROW, k - 1) * mult
	if parts.size() == 2 and letter == "d" and k > 0:
		return RebirthTree.FAR_COST * pow(RebirthTree.FAR_GROW, k - 1) * mult
	if parts.size() == 2 and letter in ["e", "f", "h"] and k > 0:
		return RebirthTree.FORK_COST * pow(RebirthTree.FORK_GROW, k - 1) * mult
	if parts.size() == 2 and letter == "r" and path.substr(1).is_valid_int():
		var off := k - 6
		var to_spur := mini(absi(off - 4), absi(off + 4))
		return RebirthTree.RIM_COST * pow(RebirthTree.RIM_GROW, to_spur) * mult
	return RebirthTree.COST_BASE * pow(RebirthTree.COST_GROWTH, float(int(n["depth"]) - 1)) * mult


func _v16(game) -> void:
	## 1.6 systems wiring (p1, p2, p6): every check reads the game's own numbers.
	game.restore_guard = false
	# p1 H1: spinning the wheel finishes the daily goal; L1: its cash is pay.
	_eco14_setup(game)
	game.grant_node("u_casino")
	game.casino["wheel_day"] = -1
	game.daily = {"day": game._today(), "tasks": [{"id": "wheel", "text": "Spin the daily wheel", "goal": 1, "progress": 0, "done": false, "money": false}]}
	var te0: float = game.total_earned
	var c0: float = game.cash
	var ch0: float = game.chips()
	var sp: Dictionary = game.spin_wheel()
	_check(not sp.is_empty() and bool(game.daily["tasks"][0]["done"]), "p1 H1: spinning the wheel finishes the daily goal")
	if String(sp.get("kind", "")) == "cash":
		_check(absf(game.total_earned - te0 - float(sp["amount"])) < 0.01 and absf(game.cash - c0 - float(sp["amount"])) < 0.01, "p1 L1: wheel cash is paid like any reward (counts as earned)")
	else:
		_check(absf(game.chips() - ch0 - float(sp["amount"])) < 0.01 and absf(game.total_earned - te0) < 0.01, "p1 L1: wheel chips go to chips, not earnings")
	# p6 F10: the wheel pays on at least WHEEL_MIN_H an hour, even with no company.
	_new_game(game, true)
	game.grant_node("u_casino")
	game.casino["wheel_day"] = -1
	var sp2: Dictionary = game.spin_wheel()
	_check(not sp2.is_empty() and float(sp2["amount"]) >= Data.WHEEL_MIN_H * 5.0 / 60.0 - 0.01, "p6 F10: the wheel pays on at least %s an hour with no company (%s)" % [game.money_short(Data.WHEEL_MIN_H), game.money_short(float(sp2.get("amount", 0.0)))])
	# 1.10.1: the next free spin is at local midnight, and the result says
	# what Auto deposit put in savings (the sheet's "where it went").
	_check(not game.wheel_ready() and game.wheel_next_s() > 0.0 and game.wheel_next_s() <= 86400.0 and absf(fmod(game._local_now() + game.wheel_next_s(), 86400.0)) < 1.0,
		"1.10.1: the next free spin comes at local midnight (in %s)" % game.wait_words(game.wheel_next_s()))
	game.casino["wheel_day"] = -1
	_check(game.wheel_next_s() == 0.0, "1.10.1: no wait while a free spin is ready")
	game.auto_deposit = true
	var sp3: Dictionary = {}
	for k in 40:   # until a cash slice comes up
		game.casino["wheel_day"] = -1
		sp3 = game.spin_wheel()
		if String(sp3.get("kind", "")) == "cash":
			break
	if String(sp3.get("kind", "")) == "cash":
		_check(absf(float(sp3.get("banked", -1.0)) - game.last_banked) < 0.01, "1.10.1: a wheel cash prize says what Auto deposit banked (%s of %s)" % [game.money_short(float(sp3.get("banked", 0.0))), game.money_short(float(sp3["amount"]))])
	game.auto_deposit = false
	# 1.10.x Keep clicking while idle: the robot's open-time clicking calls
	# the same auto_running / auto_tick. On (the default), with nobody tapping
	# it slows to AUTO_IDLE_RATE; off, it stops after AUTO_IDLE_S as before.
	_eco14_setup(game)
	game.auto_level = Data.AUTO_LEVELS.size()
	game.ui.erase("auto_idle")
	_check(game.auto_idle_on(), "1.10.x: Keep clicking while idle is on by default")
	game.last_tap_at = game.now() - Data.AUTO_IDLE_S - 5.0
	var it0 := int(game.counters.get("auto_taps", 0))
	for k in 600:
		game.auto_tick(1.0)
	var idle_n := int(game.counters.get("auto_taps", 0)) - it0
	_check(game.auto_idle() and absf(float(idle_n) - 600.0 * Data.AUTO_IDLE_RATE) <= 2.0, "1.10.x: idle, the auto clicker taps at its slow pace (%d taps in 10 min)" % idle_n)
	game.last_tap_at = game.now()
	it0 = int(game.counters.get("auto_taps", 0))
	for k in 10:
		game.auto_tick(1.0)
	_check(not game.auto_idle() and int(game.counters.get("auto_taps", 0)) - it0 >= int(game.auto_rate_now()) * 9, "1.10.x: right after a tap it runs at full speed")
	game.ui["auto_idle"] = false
	game.last_tap_at = game.now() - Data.AUTO_IDLE_S - 5.0
	it0 = int(game.counters.get("auto_taps", 0))
	for k in 60:
		game.auto_tick(1.0)
	_check(not game.auto_running() and int(game.counters.get("auto_taps", 0)) == it0, "1.10.x: with the switch off it stops after %d s idle, as before" % int(Data.AUTO_IDLE_S))
	game.ui.erase("auto_idle")
	# A PC away (asleep) never clicks; Keep running when idle never goes away while open.
	game.desktop = true
	game.desk_stay_on = true
	_check(float(game.desk_idle_limits()[0]) == INF and float(game.desk_idle_limits()[2]) == INF, "1.10.x: Keep running when idle never goes away while the window is open")
	game._desk_away_at = game.now()
	_check(not game.auto_running(), "1.10.x: a PC that is away (asleep) never auto clicks")
	game._desk_away_at = 0.0
	game.desk_stay_on = false
	game.desktop = false
	game.auto_level = 0
	# p1 H2: the monthly sun goal counts a caught sun.
	_eco14_setup(game)
	var sun_ok := false
	for pk in Data.MONTHLY_POOL:
		if String(pk[1]).contains("golden sun"):
			sun_ok = String(pk[0]) == "sun"
	game.monthly = {"month": game._month(), "tasks": [{"id": "sun", "text": "Catch 12 golden suns", "goal": 12.0, "progress": 0.0, "done": false}]}
	game.catch_sun()
	_check(sun_ok and float(game.monthly["tasks"][0]["progress"]) == 1.0, "p1 H2: the monthly golden sun goal moves when a sun is caught")
	# p1 M1: the expansion gain shown is what the stage pays (milestones and the manager's cut too).
	_eco14_setup(game)
	game.demand_hold = true   # the build takes hours: demand would move under it
	for id in ["shop", "food"]:
		game.biz[id]["stage"] = Data.MAX_STAGE - 1
		game.biz[id]["units"] = game.capacity(id)
	game.biz["food"]["manager"] = true   # the cut ends at the top stage
	game.recalc()
	for id in ["shop", "food"]:
		var shown: float = game.expand_gain(id)
		var shown_full: float = game.expand_gain(id, true)
		var page: Dictionary = load("res://scripts/business_page.gd").next_buy(id)
		var inc0: float = game.biz_income(id)
		game.cash = 1.0e15
		game.start_expansion(id)
		game.sim_time += game.expansion_seconds(id) + 1.0
		game._finish_expansions()
		var paid: float = game.biz_income(id) - inc0
		_check(paid > 0.0 and absf(shown - paid) < paid * 1e-9 and absf(float(page.get("gain", 0.0)) - paid) < paid * 1e-9, "p1 M1: %s expansion shows +%s/h and pays +%s/h" % [id, game.money_short(shown), game.money_short(paid)])
		var inc1: float = game.biz_income(id)
		while game.biz[id]["units"] < game.capacity(id):
			game.biz[id]["units"] = int(game.biz[id]["units"]) + 1
		game.recalc()
		_check(absf(game.biz_income(id) - inc0 - shown_full) < shown_full * 1e-9 and inc1 > inc0, "p1 M1: %s 'when full' is what the filled stage pays" % id)
	# p1 M2: an order deal counts in net worth, says when it pays, and is paid before a rebirth.
	_eco14_setup(game)
	game.deal = {"kind": "order", "id": "shop", "value": 1000.0, "title": "Quick deal", "text": "", "yes": ""}
	var nw0: float = game.net_worth()
	_check(game.accept_deal(), "p1 M2: an order deal is taken")
	var po: Dictionary = game.next_payout("shop")
	_check(absf(game.net_worth() - nw0 - 300.0) < 0.01 and absf(float(po.get("amount", 0.0)) - 1300.0) < 0.01 and float(po.get("left", 0.0)) > 3500.0, "p1 M2: it counts in net worth and pays £1.3K in about an hour")
	game.cash = 2.0e10
	game.add_reward("v16_wait", "goal", "Waiting", 5.0e9)
	game.recalc()
	var rb_want: int = game.with_bonus(game.rbp_for(game.run_gain() + game.claims_waiting()))
	var te1: float = game.total_earned
	var rb_got: int = game.do_rebirth()
	_check(rb_got == rb_want and rb_got > game.rbp_for(2.0e10 - 5.0e9) and game.payouts.is_empty() and game.rewards.is_empty() and game.total_earned >= te1 + 5.0e9 + 1300.0 - 1.0,
		"p1 M2, p6 F11: a rebirth pays the order and claims what waits first (%d RBP)" % rb_got)
	# p1 M3: the widget shows the away rate (no x2 boost), and no unused worth.
	_eco14_setup(game)
	game.ibost_until = game.now() + 3600.0
	game.recalc()
	var wd: Dictionary = game.widget_data()
	var away: float = game.away_rate()
	_check(not wd.has("worth") and String(wd["rate"]) == game.money_short(away) and away < game.income_per_hour and absf(away - (game.income_per_hour - game.business_per_hour() * 0.5)) < 0.01, "p1 M3: the widget shows the away rate %s, not the boosted %s" % [wd["rate"], game.money_short(game.income_per_hour)])
	game.ibost_until = 0.0
	game.recalc()
	# p1 M5: Stats has all six flows, and companies and rent keep totals.
	var parts: Array = load("res://scripts/stats_page.gd").IncomeMix.parts()
	var names: Array = parts.map(func(p): return String(p[0]))
	_check(parts.size() == 7 and names.has("Interest") and names.has("Locked coins") and names.has("Videos"), "p1 M5: Stats shows all seven income flows %s" % str(names))
	game.advance(3600.0)
	_check(float(game.counters.get("biz_earned", 0.0)) > 0.0, "p1 M5: what companies paid is kept for Stats")
	# p1 M6, p6 F3: Smart spend opens the next company, buys synergies, and says why when it can't; cash only.
	_eco14_setup(game)
	game.biz["taxi"]["stage"] = 3
	game.recalc()
	game.deposit(1.0e9)
	var sv0: float = game.savings()
	game.cash = 1.0e14
	var got: Array = game.spend_smart(1.0, _ss_allow(["biz"]))
	var texts: Array = got.map(func(g): return String(g["text"]))
	var opened := false
	var syn := false
	for t in texts:
		opened = opened or String(t).begins_with("Opened ")
		syn = syn or String(t).begins_with("Synergy: ")
	_check(opened and game.biz.has("construction") and syn and game.synergies.has("delivery") and absf(game.savings() - sv0) < 0.01, "p6 F3: Smart spend opens the next company and buys synergies, and never touches savings")
	_eco14_setup(game)
	game.cash = 1.0
	var none: Array = game.spend_smart(1.0, _ss_allow(["biz"]))
	var why_ok := false
	for b in Data.BUSINESSES:
		why_ok = why_ok or game.smart_why.begins_with("Saving for %s, " % String(b["name"]))
	for sy in Data.SYNERGIES:
		why_ok = why_ok or game.smart_why.begins_with("Saving for %s, " % String(sy[1]))
	_check(none.is_empty() and why_ok, "p6 F3: a press that buys nothing names the company buy or synergy it waits for (%s)" % game.smart_why)
	_eco14_setup(game)
	for id in game.biz.keys():
		game.biz[id]["units"] = game.capacity(id)
		game.biz[id]["exp_until"] = game.now() + 3600.0
	game.cash = 10.0
	game.spend_smart(1.0, _ss_allow(["biz"]))
	_check(game.smart_why == "Waiting for 5 expansions", "p6 F3: waiting on expansions says so (%s)" % game.smart_why)
	# p6 F5: a reset keeps the settings, the guide starts again.
	game.ui["vol"] = 0.2
	game.ui["text_size"] = 1.1
	game.ui["guide_done"] = true
	game.ui["invest_tab"] = 2
	game.sci = true
	_new_game(game)
	_check(float(game.ui.get("vol", 0.0)) == 0.2 and float(game.ui.get("text_size", 0.0)) == 1.1 and game.sci and not game.ui.has("guide_done") and not game.ui.has("invest_tab"), "p6 F5: a reset keeps the settings and starts the guide again")
	game.sci = false
	game.ui.erase("sci")
	# p6 F6: goals made before the first company are made again once there is one.
	_new_game(game, true)
	game.daily = {}
	game._ensure_daily()
	_check(game.daily["tasks"].size() == 1, "p6 F6: with no company the day has one goal")
	game.cash = 1.0e6
	game.open_business("shop", "Sam's Shop")
	game._ensure_daily()
	_check(game.daily["tasks"].size() == 3, "p6 F6: the first company remakes the day's goals (%d)" % game.daily["tasks"].size())
	# p6 F1: an ordinary win is not "capped"; a huge one is.
	_eco14_setup(game)
	game.grant_node("u_casino")
	game.casino_pay(100.0)
	var small_cut: bool = game.casino_capped
	game.casino_pay(game.casino_max_win() * 3.0)
	_check(not small_cut and game.casino_capped, "p6 F1: only a win past the limit counts as capped (the jackpot cut doesn't)")
	# p2 H1: a clock run ahead and pulled back brings the day markers back; once per 30 days played.
	# Coordinator: a swap of mined coins (cost 0) books no crypto profit, and the
	# new coins carry the old cost basis.
	_eco14_setup(game)
	game.coins["BTC"] = {"qty": 2.0, "cost": 0.0}
	var cp0: float = float(game.counters.get("crypto_profit", 0.0))
	var sw: float = game.convert_coin("BTC", "ETH", 1.0)
	_check(sw > 0.0 and float(game.counters.get("crypto_profit", 0.0)) == cp0 and float(game.coins["ETH"]["cost"]) < 0.01,
		"a coin swap books no crypto profit; the new coins keep the old cost (%s)" % game.money_short(float(game.coins["ETH"]["cost"])))
	# r7: Best trade is the profit on coins you bought; mined coins aren't a trade.
	_eco14_setup(game)
	game.counters.erase("best_trade")
	game._mine_pay("BTC", 2.0)
	game.sell_asset("coin", "BTC", 1.0)
	var bt_mined := float(game.counters.get("best_trade", 0.0))
	game.cash = 1.0e6
	game.buy_asset("coin", "BTC", 1.0e5)
	game._mine_pay("BTC", 50.0)
	game.coins["BTC"]["cost"] = float(game.coins["BTC"]["cost"]) * 0.5   # as if bought at half the price
	game.convert_coin("BTC", "ETH", 1.0)   # a swap keeps which coins were free
	game.sell_asset("coin", "ETH", 0.5)
	var bt_mix := float(game.counters.get("best_trade", 0.0))
	_check(bt_mined == 0.0 and bt_mix > 2.0e4 and bt_mix < 2.6e4, "r7: Best trade leaves out coins that were mined (%.0f, then %.0f of about 25,000)" % [bt_mined, bt_mix])
	_new_game(game, true)
	var t0: float = game.now()
	var today: int = game._today()
	game.counters["clock_seen"] = t0 + 30.0 * 86400.0
	game.streak_day = today + 30
	game.daily = {"day": today + 30, "tasks": []}
	game.weekly = {"week": game._week() + 4, "tasks": []}
	game.calendar["day"] = today + 30
	game.casino["wheel_day"] = today + 30
	game.season = {"week": game._week() + 4, "pts": 0.0, "got": []}
	game._see_clock(t0)
	_check(game.streak_day == today and int(game.daily["day"]) == today and int(game.weekly["week"]) == game._week() and int(game.calendar["day"]) == today and int(game.casino["wheel_day"]) == today and int(game.season["week"]) == game._week() and game.clock_behind_s() <= Data.CLOCK_TRUST_S + 1.0,
		"p2 H1: a pull-back brings daily, weekly, calendar, streak, season and wheel back to today")
	game.counters["clock_seen"] = t0 + 30.0 * 86400.0
	game._see_clock(t0)
	var held_back: bool = game.clock_behind_s() > 20.0 * 86400.0
	game.counters["days_played"] = float(game.counters.get("days_played", 0.0)) + Data.CLOCK_PULL_DAYS
	game._see_clock(t0)
	_check(held_back and game.clock_behind_s() <= Data.CLOCK_TRUST_S + 1.0, "p2 H1: a second pull-back waits %d days played" % int(Data.CLOCK_PULL_DAYS))
	# p2 M5: the clock guard never travels in a backup code.
	var code: String = game.backup_code()
	var parts_c := code.substr(game.BACKUP_PREFIX.length()).split(":", false, 1)
	var raw := Marshalls.base64_to_raw(parts_c[1]).decompress(int(parts_c[0]), FileAccess.COMPRESSION_GZIP)
	var cd: Dictionary = JSON.parse_string(raw.get_string_from_utf8())
	_check(not (cd["counters"] as Dictionary).has("clock_seen") and not (cd["counters"] as Dictionary).has("clock_pulls") and game.counters.has("clock_seen"), "p2 M5: a backup code carries no clock guard")
	# p2 M1: huge, infinite and broken numbers read sensibly.
	_check(game.money_short(1.2e40) == "£1.2e40" and game.money(INF) == "£1e300" and game.money_short(NAN) == "£0" and game.cash_text(-INF) == "-£1e300" and game.money_short(9.0e35) == "£900Dc",
		"p2 M1: money past the last suffix is scientific, never inf or nan (%s, %s, %s)" % [game.money_short(1.2e40), game.money(INF), game.money_short(NAN)])
	# p2 M2: a rebirth's points have a sensible ceiling.
	_check(game.rbp_for(1.0e299) == int(Data.RBP_MAX) and game.rbp_for(1.0e25) < int(Data.RBP_MAX), "p2 M2: rebirth points stop at %s" % game.group(int(Data.RBP_MAX)))
	# p2 S5: the Stats history is whole seconds and six figures.
	game._record_history()
	var hp: Array = game.history[-1]
	_check(float(hp[0]) == roundf(float(hp[0])) and game.sig6(123456789.0) == 123457000.0 and JSON.stringify(game.sig6(1.23456789)) == "1.23457", "p2 S5: history points are whole seconds and six figures")
	# p2 S1: the cached dividend follows a price move.
	_eco14_setup(game)
	game.buy_asset("share", "NRV", 1.0e6)
	var r0: float = game.dividend_rate("NRV")
	var pk: float = game.price("NRV")
	game.prices["NRV"] = pk * 0.5
	var r1: float = game.dividend_rate("NRV")
	game.prices["NRV"] = pk
	_check(r1 < r0 and absf(game.dividend_rate("NRV") - r0) < r0 * 1e-9, "p2 S1: the kept dividend rate follows the price")
	# A v26 save loads: the monthly sun goal is moved over, unused counters go.
	_new_game(game, true)
	game.sim_time = -1.0
	var d26: Dictionary = game.to_dict()
	d26["version"] = 26
	d26["saved_at"] = game.now()
	d26["monthly"] = {"month": game._month(), "tasks": [{"id": "suns", "text": "Catch 12 golden suns", "goal": 12.0, "progress": 3.0, "done": false}]}
	d26["counters"]["rigs_bought"] = 4.0
	d26["counters"]["auto_bought"] = 2.0
	d26["counters"]["clock_pulls"] = 1.0
	d26["payouts"] = [{"amount": 1300.0, "at": game.now() + 1800.0}]
	d26["history"] = [[1700000000.123, 123456789.123456, 4567.891234]]
	var f26 := FileAccess.open(game.SAVE_PATH, FileAccess.WRITE)
	f26.store_string(JSON.stringify(d26))
	f26.close()
	game.load_game()
	var mt: Dictionary = game.monthly["tasks"][0]
	game.catch_sun()
	_check(String(mt["id"]) == "sun" and float(mt["progress"]) == 4.0 and not game.counters.has("rigs_bought") and not game.counters.has("auto_bought") and float(game.history[0][1]) == 123457000.0 and int(game.to_dict()["version"]) == game.SAVE_VERSION and game.next_payout().size() == 2 and game.next_payout("shop").is_empty() and game._clock_pull_ok() == (float(game.counters.get("days_played", 0.0)) >= Data.CLOCK_PULL_DAYS),
		"v26 save loads: the monthly sun goal is moved over and counts, old counters go, history is rounded")
	_new_game(game, true)


func _png(path: String) -> Image:
	## A PNG read as bytes (not through the import system, as the exporters read it).
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _logo_checks() -> void:
	## The Split sun logo (docs/DESIGN.md, Logo): app icons, boot splash, SunMark.
	# Windows .ico: exactly the six sizes Godot 4.4's export reads; the 16 px
	# frame is its own master, with no pale bar.
	var ico := FileAccess.get_file_as_bytes("res://assets/icon.ico")
	var sizes: Array = []
	var small: Image = null
	if ico.size() > 6 and ico.decode_u16(2) == 1:
		for k in ico.decode_u16(4):
			var e := 6 + 16 * k
			var w := ico[e] if ico[e] != 0 else 256
			sizes.append(w)
			if w == 16:
				small = Image.new()
				if small.load_png_from_buffer(ico.slice(ico.decode_u32(e + 12), ico.decode_u32(e + 12) + ico.decode_u32(e + 8))) != OK:
					small = null
	sizes.sort()
	_check(sizes == [16, 32, 48, 64, 128, 256], "icon.ico holds 16, 32, 48, 64, 128 and 256 px (%s)" % [sizes])
	var bar16 := 0
	var red16 := 0
	if small != null:
		small.convert(Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				var c := small.get_pixel(x, y)
				if c.a > 0.5 and Vector3(c.r - UI.TEXT.r, c.g - UI.TEXT.g, c.b - UI.TEXT.b).length() < 0.15:
					bar16 += 1
				if c.a > 0.5 and c.r > 0.8 and c.g < 0.3:
					red16 += 1
	_check(small != null and bar16 == 0 and red16 > 30, "the 16 px icon is the hand-drawn master: red halves, no pale bar (%d bar, %d red px)" % [bar16, red16])
	# Android adaptive foreground and monochrome: every painted pixel inside the
	# 66 dp safe circle (radius 132 of 432), so no launcher mask clips the mark.
	for n in ["fg", "mono"]:
		var img := _png("res://android/icon_%s_432.png" % n)
		var far := 0.0
		var painted := 0
		if img != null:
			for y in img.get_height():
				for x in img.get_width():
					if img.get_pixel(x, y).a > 0.0:
						painted += 1
						far = maxf(far, Vector2(x + 0.5 - 216.0, y + 0.5 - 216.0).length())
		_check(img != null and img.get_size() == Vector2i(432, 432) and painted > 1000 and far <= 132.0, "adaptive %s icon stays inside the 66 dp safe circle (reaches %.1f of 132)" % [n, far])
	var bg := _png("res://android/icon_bg_432.png")
	_check(bg != null and bg.get_pixel(5, 5).is_equal_approx(UI.SKY) and bg.get_pixel(216, 216).is_equal_approx(UI.SKY), "adaptive background is flat SKY")
	# Boot splash: on, the symbol about 30% of the width, transparent round it
	# (so the BG colour shows), and small enough not to slow the start.
	var sp_path := String(ProjectSettings.get_setting("application/boot_splash/image", ""))
	var sp := _png(sp_path) if sp_path != "" else null
	var box := sp.get_used_rect() if sp != null else Rect2i()
	var share := float(box.size.x) / float(sp.get_width()) if sp != null else 0.0
	_check(bool(ProjectSettings.get_setting("application/boot_splash/show_image", false)) and sp != null and sp.get_pixel(0, 0).a == 0.0
		and absf(share - 0.3) < 0.03 and absf(box.get_center().x - sp.get_width() / 2) <= 2 and FileAccess.get_file_as_bytes(sp_path).size() < 64 * 1024
		and (ProjectSettings.get_setting("application/boot_splash/bg_color") as Color).to_html(false) == UI.BG.to_html(false),
		"boot splash shows the Split sun at %d%% of the width on BG" % roundi(share * 100.0))
	# SunMark: every point inside REACH * r, both halves the same red, the bar between them.
	var top := SunMark.half(Vector2(-SunMark.SHIFT, -SunMark.HALF_GAP), 1.0, true)
	var bottom := SunMark.half(Vector2(SunMark.SHIFT, SunMark.HALF_GAP), 1.0, false)
	var reach := 0.0
	for q in top + bottom:
		reach = maxf(reach, q.length())
	_check(absf(reach - SunMark.REACH) < 0.01 and top[0].y < 0.0 and bottom[0].y > 0.0 and SunMark.box(8.0).y == 18.0, "SunMark matches geometry.txt (reach %.3f r)" % reach)

func _chip_fills(rows: Array, buttons: Array) -> int:
	## How many PriceChip fills (TEXT) a page shows: Row value labels and buttons.
	var n := 0
	for r in rows:
		if r == null or not (r as Control).is_visible_in_tree():
			continue
		var sb = (r as Row).value_l.get_theme_stylebox("normal")
		if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color == UI.TEXT:
			n += 1
	for b in buttons:
		if b == null or not (b as Control).is_visible_in_tree():
			continue
		var sb = (b as Button).get_theme_stylebox("normal")
		if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color == UI.TEXT:
			n += 1
	return n


func _price_chips(game, main) -> void:
	## 1.6 PriceChip: one look for every pay or claim chip, and a fill means
	## the one best next buy on the screen, never more than one, never one
	## you can't pay for.
	_new_game(game)
	_check(PriceChip.state(false, true) == PriceChip.WAIT and PriceChip.state(true, true) == PriceChip.PICK and PriceChip.state(true) == PriceChip.READY, "PriceChip: a pick you can't pay is a wait, not a fill")
	var b := PriceChip.make("£1K")
	root.add_child(b)
	await process_frame
	var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
	var shape := b.size.y + sb.expand_margin_top + sb.expand_margin_bottom
	_check(b.size.y >= 48.0 and absf(shape - PriceChip.SHAPE_H) < 0.5 and sb.bg_color.a == 0.0 and sb.border_color == UI.DIM and sb.border_width_top == 1, "PriceChip: a 36 px ready shape (1 px DIM edge) in a 48 px tap target (%d in %d)" % [int(shape), int(b.size.y)])
	PriceChip.paint(b, PriceChip.WAIT)
	sb = b.get_theme_stylebox("normal") as StyleBoxFlat
	_check(sb.bg_color.a == 0.0 and sb.border_width_top == 0 and b.get_theme_color("font_color") == UI.SUB and bool(b.get_meta("blocked", false)), "PriceChip: wait is SUB words with no edge, and a tap says not yet")
	PriceChip.paint(b, PriceChip.PICK)
	sb = b.get_theme_stylebox("normal") as StyleBoxFlat
	_check(sb.bg_color == UI.TEXT and b.get_theme_color("font_color") == UI.INK and not bool(b.get_meta("blocked", true)), "PriceChip: the pick is the TEXT fill")
	b.queue_free()
	_check(ClaimList.claim_pill_box().bg_color.a == 0.0 and ClaimList.claim_pill_box().border_color == UI.DIM, "Claim pills use the PriceChip ready look")
	# Labels read their numbers from Data and Game (a number shown is the number paid).
	var bt_r: String = ClaimList.boost_text("rush")
	var bt_f: String = ClaimList.boost_text("frenzy")
	_check(bt_r == "×2 companies, rent · %d min" % roundi(Data.RUSH_S / 60.0) and bt_f == "×%d taps · %d s" % [int(Data.FRENZY_MULT), roundi(Data.FRENZY_S)], "claim rows: Rush and Frenzy read Data (%s, %s)" % [bt_r, bt_f])
	var aw_st: Dictionary = game.away_steps()
	var aw_txt: String = HeadOfficePage.away_step(aw_st)
	_check(aw_txt == "+%d h" % (int(aw_st["next_hours"]) - int(aw_st["hours_now"])), "head office: the Away time step reads Game.away_steps() (%s)" % aw_txt)
	var ct: String = EarnPage.combo_tip(0)
	var ct_t: String = EarnPage.combo_tip(7)
	_check(ct == "Tap fast for a combo: up to ×%s at %d in a row. It adds to other boosts." % [EarnPage._num(Data.COMBO_MAX_MULT), Data.COMBO_FULL] and ct_t.contains("Now 7 in a row") and not ct_t.contains("Tired"),
		"earn: the combo tooltip reads Data (%s | %s)" % [ct, ct_t])
	var wc: float = game.cash + maxf(1.0, game.income_per_hour) * 5.0
	var we: String = PriceChip.short_eta(wc)
	_check(we == "" or PriceChip.wait_text("£5", wc) == "£5 · in " + we, "PriceChip: a wait to afford reads \"in 6 d\", never like a download time (%s)" % PriceChip.wait_text("£5", wc))
	_check(PriceChip.short_eta(1e30) == "" and PriceChip.wait_text("£5", 1e30) == "£5", "PriceChip: a wait months away shows just the price")
	# Head office: with cash for several upgrades, exactly one fill, on the cheapest.
	game.cash = 2.5e6
	var ho = HeadOfficePage.new()
	main.push(ho)
	await create_timer(0.5).timeout
	ho.refresh()
	var pid := HeadOfficePage.pick_id()
	var pick_cost := INF
	for u in Data.UPGRADES:
		if String(u[0]) == pid:
			pick_cost = float(u[3])
	_check(pid != "" and pick_cost <= game.cash and _chip_fills(ho._rows.values() + [ho._away], []) == 1, "Head office: one filled chip, on a buy you can pay (%s)" % pid)
	game.cash = 0.0
	ho.refresh()
	_check(HeadOfficePage.pick_id() == "" and _chip_fills(ho._rows.values() + [ho._away], []) == 0, "Head office: no fill when nothing is in reach")
	main.pop()
	await create_timer(0.5).timeout
	# A company page: at most one fill across +1, Expand, the upgrade and partners.
	game.cash = 1e9
	_check(game.open_business("shop", "Chip Test") and game.biz.has("shop"), "PriceChip: a company to look at")
	game.buy_units("shop", 3)
	for cash in [0.0, 5e3, 5e5, 5e7]:
		game.cash = cash
		var bd = BusinessDetail.new("shop")
		main.push(bd)
		await create_timer(0.5).timeout
		bd.refresh()
		var fills := _chip_fills(bd._syn_rows.values(), [bd._buy, bd._exp_btn, bd._up_btn, bd._service_btn, bd._tw_btn])
		var which: Array = []
		for k in ["_buy", "_exp_btn", "_up_btn", "_service_btn", "_tw_btn"]:
			if bd.get(k) != null and _chip_fills([], [bd.get(k)]) > 0:
				which.append(k)
		_check(fills <= 1 and (fills == 0 or cash > 0.0), "Company page at %s: at most one filled pay button, none with no cash (%s)" % [game.money_short(cash), ",".join(which)])
		main.pop()
		await create_timer(0.5).timeout
	# The upgrade as the pick: a full company whose next step costs less than
	# its expansion, with cash for the step alone. Only the step is filled;
	# +1 can't buy and Expand is out of reach.
	game.biz["shop"]["stage"] = 2
	game.biz["shop"]["units"] = game.capacity("shop")
	var nx: Dictionary = game.biz_up_next("shop")
	var ec: float = game.expansion_cost("shop")
	_check(not nx.is_empty() and bool(nx["ready"]) and float(nx["cost"]) < ec, "PriceChip: a company whose next upgrade is in reach before its expansion (%s vs %s)" % [game.money_short(float(nx.get("cost", 0.0))), game.money_short(ec)])
	game.cash = float(nx.get("cost", 0.0))
	var bu = BusinessDetail.new("shop")
	main.push(bu)
	await create_timer(0.5).timeout
	bu.refresh()
	var all_fills := _chip_fills(bu._syn_rows.values(), [bu._buy, bu._exp_btn, bu._up_btn, bu._service_btn, bu._tw_btn])
	_check(bu._pick == "step" and all_fills == 1 and _chip_fills([], [bu._up_btn]) == 1 and _chip_fills([], [bu._exp_btn]) == 0, "Company page: the upgrade is the one filled chip when it is the best buy (pick %s, %d fills)" % [bu._pick, all_fills])
	main.pop()
	await create_timer(0.5).timeout
	_new_game(game)


func _ch18_game(game) -> void:
	game.restore_guard = false
	game.sim_time = 1.8e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO   # 1.8.1: the pace curve flat (its own checks set it)
	game.cash = 1.0e9
	game.open_business("shop", "Sam's Shop")
	game.recalc()
	game._pc_grant(["camera", "editor", "tube", "studio", "mail"])
	game.pc["net"] = Data.NET_LEVELS.size() - 1


func _ch18_video(game, topic: String, length: int, score: int, title_i := 0, thumb_i := 0) -> int:
	## A recording edited and uploaded (live), with these choices; its id.
	game.record_video(topic, length, score)
	var id: int = int(game.recordings[-1]["id"])
	game.edit_video(id)
	game.advance(game.edit_left_s(id) + 1.0)
	game.upload_video(id, title_i, thumb_i)
	game.advance(game.upload_left_s(id) + 0.5)
	return id


func _invested_sum(game) -> float:
	var t := 0.0
	for id in game.biz.keys():
		t += float(game.biz[id]["invested"])
	return t


func _away_c6(game) -> void:
	## C6: the away briefing (what stopped, one best buy that buys once) and the
	## posting streak's grace day (a missed day holds once a week, two reset).
	_ch18_game(game)
	game.cash = 0.0
	game.recalc()
	var b: Dictionary = AwayBrief.best()
	_check(not b.is_empty() and not bool(b["can"]) and float(b["price"]) > 0.0 and String(b["name"]) == String(game.biz["shop"].get("name", Data.business("shop")["name"])), "away brief: the best buy is named (your company's own name) with its price, and Buy waits for the cash (%s)" % str(b))
	var inv0 := _invested_sum(game)
	_check(game.buy_best().is_empty() and is_equal_approx(_invested_sum(game), inv0) and game.cash == 0.0, "away brief: Buy with too little cash buys nothing")
	var price: float = float(game.best_buy()[3])
	game.cash = price * 3.0
	var got: Array = game.buy_best()
	_check(not got.is_empty() and absf(_invested_sum(game) - inv0 - price) < 0.01 and absf(game.cash - price * 2.0) < 0.01, "away brief: Buy pays the shown price once (%s)" % str(got))
	# What stopped.
	game.biz["shop"]["units"] = game.capacity("shop")
	_check(AwayBrief.stops().any(func(st): return String(st["text"]) == "%s full" % String(Data.business("shop")["name"])), "away brief: a full company is listed")
	game.record_video("tech", 1, 80)
	_check(AwayBrief.stops().any(func(st): return String(st["text"]) == "Editor idle"), "away brief: an idle editor with a recording waiting is listed")
	_check(AwayBrief.stops().size() <= AwayBrief.MAX_STOPS, "away brief: at most %d things stopped" % AwayBrief.MAX_STOPS)
	# Grace day: one missed day holds (once a week), two reset.
	_ch18_game(game)
	var day: float = Data.VID_DAY_S
	game.channel["t"] = 7.0 * day + 5.0
	game.channel["st_day"] = 5
	game.channel["st_n"] = 4
	game.channel["st_g"] = -1
	_check(game.grace_ready() and game.streak_days() == 4, "grace: a day missed, the streak still shows (%d)" % game.streak_days())
	_ch18_video(game, "tech", 2, 80)
	_check(int(game.channel["st_n"]) == 5 and int(game.channel["st_day"]) == 7 and int(game.channel["st_g"]) == 7 and not game.grace_ready() and game.grace_back_days() == Data.VID_GRACE_EVERY, "grace: the upload after one missed day goes on from 4 to 5 and uses the grace")
	game.channel["t"] = 13.0 * day + 5.0
	game.channel["st_day"] = 11
	game.channel["st_n"] = 5
	_check(game.streak_days() == 0, "grace: a second miss within a week shows no streak")
	_ch18_video(game, "tech", 2, 80)
	_check(int(game.channel["st_n"]) == 1 and int(game.channel["st_day"]) == 13, "grace: and the next upload starts again at 1")
	game.channel["t"] = 14.0 * day + 5.0 + float(Data.VID_GRACE_EVERY) * day
	game.channel["st_day"] = 19
	game.channel["st_n"] = 3
	_check(game.grace_ready() and game.streak_days() == 3, "grace: it is back a week after it was used")
	game.channel["t"] = 23.0 * day + 5.0
	_check(game.streak_days() == 0, "grace: two days missed reset the streak as before")
	game.channel["t"] = 20.0 * day + 5.0
	game.channel["st_day"] = 19
	_check(game.streak_days() == 3, "grace: posting every day is unchanged")
	# Saves: an old save gets an unused grace; it is saved and a rebirth gives it back.
	var o38 := {"version": 38, "channel": {"uploaded": 7, "boost_n": 3, "st_n": 2, "st_day": 4}}
	game._migrate(o38)
	_check(int(o38["version"]) == game.SAVE_VERSION and int(o38["channel"]["st_g"]) == -1 and int(game._chan_clean(o38["channel"])["st_g"]) == -1 and int(game._chan_clean({"st_n": 2})["st_g"]) == -1, "grace: an old save loads with the grace unused")
	_check(game._version_floor({"channel": {"st_g": -1, "up_pday": 1, "boost_n": 1}, "pip": {}}) >= 40, "grace: a save with a damaged version number is read as v40 by its st_g")
	game.channel["st_g"] = 9
	var kept: Dictionary = game._chan_clean(JSON.parse_string(JSON.stringify(game.channel)))
	_check(int(kept["st_g"]) == 9, "grace: the day it was used is saved")
	game.cash = 1.0e13
	game.recalc()
	game.do_rebirth()
	_check(int(game.channel["st_g"]) == -1, "grace: a rebirth starts the streak, and its grace, again")
	game.sim_time = 1.8e9
	_new_game(game)
	game.sim_time = -1.0


func _channel18(game) -> void:
	## 1.8: the channel (PLAN_1.8.md Part 2 and 2b, the owner's asks): early
	## views, titles and thumbnails, viral chance, the starter boost,
	## promotions, the editor, goals, brand deals, old saves, save and load.
	_ch18_game(game)
	# ---- the early channel (owner: six uploads got about 120 views) ----
	var first: int = _ch18_video(game, "gaming", 2, 65)
	var v1: Dictionary = game.video_by_id(first)
	game.advance(60.0)
	var at1m: float = game.video_views(v1)
	game.advance(9.0 * 60.0)
	var at10m: float = game.video_views(v1)
	_check(at1m >= 5.0 and at10m >= 50.0, "ch: a first video shows views within a minute (%d) and %d by ten minutes" % [int(at1m), int(at10m)])
	var net_keep: int = int(game.pc["net"])
	game.pc["net"] = 0
	game.record_video("cars", 2, 65)
	var dial: int = int(game.recordings[-1]["id"])
	game.edit_video(dial)
	game.advance(game.edit_left_s(dial) + 1.0)
	_check(game.upload_secs(dial) <= 4.0 * 60.0 and game.upload_mbps() == Data.VID_UP_MIN_MBPS, "ch: on Dial-up a Normal video uploads in %d minutes (was 4 hours, then 13)" % int(game.upload_secs(dial) / 60.0))
	_check(game.edit_base_s(1) <= 120.0 and game.edit_base_s(3) <= 360.0, "1.9.3: editing takes minutes, not a chore (Short %d min, Long %d min with no parts)" % [int(game.edit_base_s(1) / 60.0), int(game.edit_base_s(3) / 60.0)])
	game.delete_recording(dial)
	game.videos.erase(game.video_by_id(dial))
	game.pc["net"] = net_keep
	for i in 5:
		_ch18_video(game, ["cooking", "tech", "cars", "vlogs", "pranks"][i], 2, 65)
		game.advance(1800.0)
	game.advance(12.0 * 3600.0)
	var vw := 0.0
	var sb := 0.0
	for v in game.videos:
		vw += game.video_views(v)
		sb += float(v["subs"])
	_check(vw >= 3000.0 and sb >= 60.0, "ch: six sensible uploads reach %s views and %d subscribers within a day of play (at least 3,000 and 60)" % [game.group(int(vw)), int(sb)])
	_check(absf(float(game.channel["subs"]) - sb) < 1.0 and float(game.channel["subs"]) < Data.VID_PAY_SUBS_MIN, "ch: those subscribers are the channel's, still short of pay (%d of %s)" % [int(game.channel["subs"]), game.group(int(Data.VID_PAY_SUBS_MIN))])
	# ---- the starter boost (1.8.1): the first 20 uploads of a run, on base views only ----
	var boosts: Array = []
	var bok := true
	for i in 6:
		var bx := float(game.video_by_id(int(game.videos[i]["id"]))["sb"])
		boosts.append(snappedf(bx, 0.01))
		bok = bok and bx > 1.0 and bx <= float(Data.VID_START_BOOST[i]) + 1e-9 and (i == 0 or bx < float(boosts[i - 1]) + 1e-9)
	_check(bok and Data.VID_START_BOOST.size() == 20 and int(game.channel["boost_n"]) == 6 and game.starter_boost() == float(Data.VID_START_BOOST[6]), "ch: the first uploads get the starter boost %s, fading over 20" % str(boosts))
	_check(Data.VID_START_BOOST.max() == float(Data.VID_START_BOOST[0]) and float(Data.VID_START_BOOST[-1]) > 1.0, "ch: the boost's first entry is its largest")
	# ---- titles and thumbnails: no slot is always best; preview = upload ----
	_ch18_game(game)
	game.channel["subs"] = 5000.0
	game.channel["boost_n"] = Data.VID_START_BOOST.size()
	var best_t := [0, 0, 0]
	var best_h := [0, 0, 0]
	var best_f := 0.0
	var rand_f := 0.0
	var n := 0
	for i in 300:
		game.recordings = []
		game.videos = []
		game.record_video(Data.VID_TOPICS[i % Data.VID_TOPICS.size()], 1 + i % 3, 80)
		var id: int = int(game.recordings[-1]["id"])
		game.edit_video(id)
		game.video_by_id(id)["state"] = "edited"
		var bp: Array = game.best_pick(id)
		best_t[int(bp[0])] += 1
		best_h[game.thumb_order(id).find(int(bp[1]))] += 1
		best_f += game.pick_fit(id, int(bp[0]), int(bp[1]))
		for t in 3:
			for h in 3:
				rand_f += game.pick_fit(id, t, h) / 9.0
		n += 1
	var top_share := 0.0
	for k in 3:
		top_share = maxf(top_share, maxf(float(best_t[k]), float(best_h[k])) / float(n))
	_check(top_share <= 0.4, "ch: over %d videos each title and thumbnail slot is best about equally often (titles %s, thumbnails %s; most %.0f%%)" % [n, str(best_t), str(best_h), top_share * 100.0])
	best_f /= float(n)
	rand_f /= float(n)
	_check(best_f > 1.2 and best_f < 1.33 and rand_f > 1.0 and rand_f < best_f - 0.12, "ch: a careful pick averages x%.2f (1.7's best about x1.28), a careless one x%.2f" % [best_f, rand_f])
	game.recordings = []
	game.videos = []
	game.record_video("gaming", 3, 80)
	var pid: int = int(game.recordings[-1]["id"])
	game.edit_video(pid)
	game.advance(game.edit_left_s(pid) + 1.0)
	var pk: Array = game.best_pick(pid)
	var pre: Dictionary = game.upload_preview(pid, int(pk[0]), int(pk[1]))
	var pre2: Dictionary = game.upload_preview(pid, (int(pk[0]) + 1) % 3, int(pk[1]))
	_check(float(pre["views"]) > float(pre2["views"]) and absf(float(pre["views"]) / float(pre2["views"]) - game.pick_fit(pid, int(pk[0]), int(pk[1])) / game.pick_fit(pid, (int(pk[0]) + 1) % 3, int(pk[1]))) < 1e-6, "ch: the preview's views follow the pick (best x%.2f)" % game.pick_fit(pid, int(pk[0]), int(pk[1])))
	game.upload_video(pid, int(pk[0]), int(pk[1]))
	var pv: Dictionary = game.video_by_id(pid)
	_check(absf(float(pv["pot"]) / float(pv["vx"]) / float(pv["lk"]) - float(pre["views"])) < 0.01 and absf(float(pv["vc"]) - float(pre["viral"])) < 1e-9, "ch: the upload gets the views (x its luck) and viral chance the preview showed")
	# ---- viral chance: fair numbers, a hard cap, the parts add up ----
	_ch18_game(game)
	game.channel["boost_n"] = Data.VID_START_BOOST.size()
	game.channel["subs"] = 200000.0   # no small-channel lift
	game.record_video("vlogs", 3, 40)   # vlogs suit Short: Long is the wrong length
	var cid: int = int(game.recordings[-1]["id"])
	game.edit_video(cid)
	game.advance(game.edit_left_s(cid) + 1.0)
	var worst := [0, 0]
	var lo := 1.0
	for t in 3:
		for h in 3:
			if game.viral_chance(cid, t, h) < lo:
				lo = game.viral_chance(cid, t, h)
				worst = [t, h]
	var careless: float = game.viral_chance(cid, int(worst[0]), int(worst[1]))
	_check(careless >= 0.01 and careless <= 0.02, "ch: a careless video's viral chance is %.1f%% (1 to 2%%)" % (careless * 100.0))
	var parts_sum := Data.VID_VIRAL_BASE
	for p in game.viral_parts(cid, 0, 0):
		parts_sum += float(p["pts"])
	_check(absf(parts_sum - game.viral_chance(cid, 0, 0)) < 1e-9 and game.viral_parts(cid, 0, 0).size() == 8, "ch: the chance is the base plus its eight parts")
	# pt2 3: the hints agree with the views: the best pick (the suited pair
	# counted) earns the title's and the thumbnail's share, and a part says
	# "could fit better" only when changing that part alone gets more views.
	var bp: Array = game.best_pick(cid)
	var bparts: Array = game.viral_parts(cid, int(bp[0]), int(bp[1]))
	var hints_ok: bool = float(bparts[2]["pts"]) > 0.0 and float(bparts[3]["pts"]) > 0.0
	for t in 3:
		for h in 3:
			var vp: Array = game.viral_parts(cid, t, h)
			var t_up := false
			var h_up := false
			for i in 3:
				t_up = t_up or game.pick_fit(cid, i, h) > game.pick_fit(cid, t, h) + 1e-9
				h_up = h_up or game.pick_fit(cid, t, i) > game.pick_fit(cid, t, h) + 1e-9
			hints_ok = hints_ok and (float(vp[2]["pts"]) > 0.0) == (not t_up) and (float(vp[3]["pts"]) > 0.0) == (not h_up)
	_check(hints_ok, "ch: the best pick earns the title's and thumbnail's viral share; 'could fit better' only when another choice gets more views")
	var all_max := Data.VID_VIRAL_BASE
	for k in Data.VID_VIRAL_PTS:
		all_max += float(Data.VID_VIRAL_PTS[k])
	_check(all_max >= 0.115 and all_max <= Data.VID_VIRAL_MAX, "ch: everything right is %.1f%%, under the %d%% cap" % [all_max * 100.0, int(Data.VID_VIRAL_MAX * 100.0)])
	# A well-made video: good take, best pick, the right length, a day's streak.
	game.channel["subs"] = 20000.0
	game.record_video("gaming", 3, 85)
	var wid: int = int(game.recordings[-1]["id"])
	game.edit_video(wid)
	game.advance(game.edit_left_s(wid) + 1.0)
	var trend: bool = game.is_trending("gaming")
	var whi := 0.0
	for t in 3:
		for h in 3:
			if game.viral_chance(wid, t, h) > whi:
				whi = game.viral_chance(wid, t, h)
	var well: float = whi - (float(Data.VID_VIRAL_PTS["trend"]) if trend else 0.0)
	_check(well >= 0.05 and well <= 0.08, "ch: a well-made video's viral chance is %.1f%% (5 to 8%%, trend aside)" % (well * 100.0))
	# ---- promotions ----
	_ch18_game(game)
	game.channel["subs"] = 5000.0
	game.channel["boost_n"] = Data.VID_START_BOOST.size()
	var prid: int = _ch18_video(game, "tech", 3, 80)
	_check(game.promo_block_reason(prid, 1) == "" and game.promo_block_reason(9999, 1) != "", "ch: a live video can be promoted")
	var pp: Dictionary = game.promo_preview(prid, 1)
	var pfl := Data.VID_PROMO_MIN * float(Data.VID_PROMO[1]["h"]) / float(Data.VID_PROMO[0]["h"])
	var pexp := clampf(Data.VID_PROMO_SHARE * float(pp["views"]) * float(game.video_by_id(prid)["rpm"]) / 1000.0, pfl, maxf(pfl, float(Data.VID_PROMO[1]["h"]) * game.reward_income()))
	_check(absf(float(pp["price"]) - pexp) < 0.01 and float(pp["lo"]) < float(pp["views"]) and float(pp["views"]) < float(pp["hi"]), "ch: a Medium promotion costs %s for %s to %s extra views" % [game.money_short(float(pp["price"])), game.group(int(pp["lo"])), game.group(int(pp["hi"]))])
	var pcode: String = game.backup_code()
	var c0: float = game.cash
	var sh0: float = game.video_share()
	_check(game.promote(prid, 1) and absf(c0 - game.cash - float(pp["price"])) < 0.01 and game.promo_block_reason(prid, 0) == "Already promoted", "ch: Promote pays the price shown; one at a time a video")
	var pr: Dictionary = game.video_by_id(prid)
	_check(absf(game.video_share() - sh0) < 1e-12 and absf(float(pr["pr_p"]) - float(pp["pay"]) * float(pr["pr_luck"])) < 0.01 and absf(float(pp["pay"]) - clampf(game._promo_worth(game.video_by_id(prid), 1), float(pp["price"]), float(pp["price"]) * Data.VID_PROMO_PAY)) < 0.01,
		"ch: a promotion's ad pay is outside the share limit: never cut by it, never cutting the next upload")
	var luck1: float = float(pr["pr_luck"])
	_check(luck1 >= float(Data.VID_PROMO_LUCK[0]) and luck1 <= float(Data.VID_PROMO_LUCK[0]) + float(Data.VID_PROMO_LUCK[1]) and absf(float(pr["pr_v"]) - float(pp["views"]) * luck1) < 0.01, "ch: its result is luck x%.2f, inside the range shown" % luck1)
	game.restore_code(pcode)
	game.promote(prid, 1)
	_check(float(game.video_by_id(prid)["pr_luck"]) == luck1, "ch: a restored backup can't re-roll a promotion")
	pr = game.video_by_id(prid)
	var e0: float = float(pr["earned"])
	var s0: float = float(game.channel["subs"])
	game.sim_time += 3.0 * 86400.0
	_check(float(pr["pv"]) == 0.0, "ch: a clock set forward brings no promoted views")
	game.advance(Data.VID_PROMO_S * 0.5)
	_check(absf(float(pr["pv"]) - float(pr["pr_v"]) * 0.5) < 1.0 and game.promo_left_s(prid) > 0.0, "ch: half the window, half the extra views (%d)" % int(pr["pv"]))
	game.advance(Data.VID_PROMO_S)
	_check(absf(float(pr["pv"]) - float(pr["pr_v"])) < 1.0 and not game._promo_on(pr) and float(game.channel["subs"]) > s0, "ch: all the extra views by the end; subscribers grow")
	_check(float(pr["earned"]) - e0 >= float(pr["pr_p"]) - 0.01, "ch: and its ad pay (%s) is paid" % game.money_short(float(pr["pr_p"])))
	var pch: Dictionary = game.video_chart(prid)
	var step: float = 3600.0 if String(pch["unit"]) == "hour" else 86400.0
	_check((pch["promo"] as Array).size() == 2 and int(pch["promo"][0]) == int(floor(float(pr["pr_a0"]) / step)), "ch: its chart shades the window from the age it was promoted (%s %d)" % [String(pch["unit"]), int(pch["promo"][0]) if (pch["promo"] as Array).size() == 2 else -1])
	# 1.8 play test (pt2 2), 1.10.5 (owner: "fine if they profit"): the average
	# promotion pays back a little more than its price as ad pay over its day
	# (some far less, some over three times), never a money printer.
	var mean := 0.0
	var under := 0
	for k in 4000:
		var lk := float(Data.VID_PROMO_LUCK[0]) + float(Data.VID_PROMO_LUCK[1]) * pow((float(k) + 0.5) / 4000.0, 2.0)
		mean += lk
		under += 1 if lk * Data.VID_PROMO_PAY < 1.0 else 0
	mean /= 4000.0
	var pay_back := Data.VID_PROMO_PAY * mean
	_check(pay_back >= 1.2 and pay_back <= 1.6 and under > 1000 and under < 2400 and Data.VID_PROMO_PAY * (float(Data.VID_PROMO_LUCK[0]) + float(Data.VID_PROMO_LUCK[1])) >= 2.0,
		"ch: on average a promotion pays back %d%% of its price as ad pay (at most 160%%); some lose, the lucky ones over twice (%d%% below the price)" % [int(pay_back * 100.0), int(under / 40.0)])
	_check(PcStudio.promo_intro().contains("on average up to about %d%%" % int(round(pay_back * 10.0) * 10.0)), "ch: Promote's intro says the average paid back: " + PcStudio.promo_intro())
	# 1.10.5 (owner: "too expensive on the higher income levels"): the most a
	# promotion costs is a small share of a day's reward income, so three Big
	# a day gain at most a few percent of it on average.
	var big_h := float(Data.VID_PROMO[2]["h"])
	var gain_day := Data.VID_PROMO_DAY * big_h * (pay_back - 1.0) / 24.0
	_check(big_h <= 1.0 and absf(game.promo_price(2) - maxf(Data.VID_PROMO_MIN * big_h / float(Data.VID_PROMO[0]["h"]), big_h * game.reward_income())) < 0.01 and gain_day <= 0.06,
		"ch: a Big promotion costs at most %.1f h of reward income; three a day gain at most %.1f%% of a day's on average" % [big_h, gain_day * 100.0])
	# The real seeded luck of 300 promotions averages near the same.
	var lsum := 0.0
	for k in 300:
		lsum += game._promo_luck({"id": 100000 + k, "pr_n": 0})
	_check(absf(lsum / 300.0 - 1.0) < 0.12, "ch: 300 seeded promotions average luck %.2f" % (lsum / 300.0))
	# The price floor grows with the size (pt3 F): Small < Medium < Big on a tiny income.
	var fl: Array = Data.VID_PROMO.map(func(x): return Data.VID_PROMO_MIN * float(x["h"]) / float(Data.VID_PROMO[0]["h"]))
	_check(float(fl[0]) < float(fl[1]) and float(fl[1]) < float(fl[2]) and game.promo_price(0) < game.promo_price(1) and game.promo_price(1) < game.promo_price(2),
		"ch: Small < Medium < Big, the floor too (%s, %s, %s)" % [game.money_short(float(fl[0])), game.money_short(float(fl[1])), game.money_short(float(fl[2]))])
	# 1.8.1 (owner): a small channel pays the floor, never hours of a big income.
	var sm_subs: float = game.channel["subs"]
	game.channel["subs"] = 300.0
	_check(game.promo_price(2, prid) == Data.VID_PROMO_MIN * float(Data.VID_PROMO[2]["h"]) / float(Data.VID_PROMO[0]["h"]) and game.promo_price(2) >= game.promo_price(2, prid),
		"ch: a 300-subscriber channel's Big promotion costs the floor, %s (from hours of income it would be %s)" % [game.money_short(game.promo_price(2, prid)), game.money_short(game.promo_price(2))])
	game.channel["subs"] = sm_subs
	# The daily cap, on paid days.
	game.channel["pr_pday"] = game._paid_day()
	game.channel["pr_n"] = Data.VID_PROMO_DAY
	var p2: int = _ch18_video(game, "cars", 1, 70)
	_check(game.promo_block_reason(p2, 0).contains("play day") and not game.promote(p2, 0), "ch: at most %d promotions a day" % Data.VID_PROMO_DAY)
	game.channel["pr_n"] = 0
	game.cash = 0.0
	_check(not game.promote(p2, 0), "ch: no promotion without the cash")
	game.cash = 1.0e9
	# ---- the editor ----
	_ch18_game(game)
	game.channel["xp"] = game.skill_xp_for(20)
	_check(game.editor_level(2) == 20 - Data.VID_ED_GAP and game.editor_level(0) == 8 and game.editor_quality(70, 2) < game.final_quality(70) and game.editor_quality(70, 0) < game.editor_quality(70, 2), "ch: editors work a little under you (Pro %d, Junior %d, yours %d from a 70)" % [game.editor_quality(70, 2), game.editor_quality(70, 0), game.final_quality(70)])
	game.channel["xp"] = game.skill_xp_for(50)
	_check(game.editor_quality(60, 2) < game.final_quality(60) and game.skill_effects(mini(game.editor_level(2), Data.VID_ED_FX_LV)).size() < Data.VID_EFFECTS.size(), "ch: never the best effects")
	game.channel["xp"] = game.skill_xp_for(20)
	var xp0: float = float(game.channel["xp"])
	_check(game.hire_editor(1) and game.editor_tier() == 1 and int(game.channel["hired"]) == 0, "ch: hire an editor (the goal waits for an edit they finish)")
	game.record_video("cooking", 2, 70)
	var eid: int = int(game.recordings[-1]["id"])
	game.advance(60.0)
	_check(game.video_by_id(eid).is_empty() and game.edit_block_reason(eid) == "", "ch: a fresh recording is still yours to edit")
	game.record_video("tech", 2, 70)
	game.advance(Data.VID_ED_WAIT_S)
	var ev: Dictionary = game.video_by_id(eid)
	_check(not ev.is_empty() and String(ev["state"]) == "editing" and int(ev["q"]) == game.editor_quality(70) and float(ev["ed"]) > 0.0 and game.recordings.size() == 1, "ch: after %d minutes the editor takes the oldest recording, one at a time (quality %d)" % [int(Data.VID_ED_WAIT_S / 60.0), int(ev.get("q", 0))])
	var cash1: float = game.cash
	var wage: float = game.editor_wage_h()
	game.advance(3600.0)
	_check(String(game.video_by_id(eid)["state"]) == "edited" and float(game.channel["xp"]) == xp0 and float(game.channel["ed_paid"]) > 0.0, "ch: the editor's edit gives you no skill; the wage is paid")
	_check(int(game.channel["hired"]) == 2, "ch: the editor goal counts their finished edits, the next recording's too (%d)" % int(game.channel["hired"]))   # r7: a long step stops at each edit, as play does
	game.channel["ed_paid"] = 0.0
	game.advance(3600.0)
	_check(absf(float(game.channel["ed_paid"]) - wage) < wage * 0.01 + 0.01, "ch: the wage is %s an hour (%s paid)" % [game.money_short(wage), game.money_short(float(game.channel["ed_paid"]))])
	game.cash = 0.0
	game._editor_tick(60.0)
	_check(game.editor_tier() == -1, "ch: an editor with no cash for the wage leaves")
	# Auto deposit keeps cash at £0: the wage comes out of savings then.
	var was_auto: bool = game.auto_deposit
	var was_saved: float = game.savings()
	game.auto_deposit = true
	game.bank["saved"] = 1.0e9
	game.hire_editor(0)
	var due: float = game.editor_wage_h() * 60.0 / 3600.0
	game._editor_tick(60.0)
	_check(game.banking() and game.editor_tier() == 0 and game.cash == 0.0 and absf((1.0e9 - game.savings()) - due) < 0.001, "ch: with Auto deposit on, an editor's wage comes from savings (%s)" % game.money(due))
	game.bank["saved"] = 0.0
	game._editor_tick(60.0)
	_check(game.editor_tier() == -1 and game.savings() == 0.0, "ch: with no cash and nothing saved the editor leaves")
	game.auto_deposit = was_auto
	game.bank["saved"] = was_saved
	game.cash = 1.0e9
	game.hire_editor(2)
	_check(game.fire_editor() and game.editor_tier() == -1, "ch: you can let them go")
	# pt3 E: letting an editor go mid-edit stops it; the recording comes back as it was.
	var h0: int = int(game.channel["hired"])
	game.recordings.clear()   # room on the PC
	game.videos.clear()
	game.record_video("cars", 2, 66)
	var fid: int = int(game.recordings[-1]["id"])
	var fq: int = int(game.recordings[-1]["q"])
	game.hire_editor(2)
	game.advance(Data.VID_ED_WAIT_S + 1.0)
	_check(String(game.video_by_id(fid).get("state", "")) == "editing" and float(game.video_by_id(fid).get("ed", 0.0)) > 0.0, "ch: the editor starts on it")
	game.hire_editor(0)
	var sw: Dictionary = game.video_by_id(fid)
	_check(not sw.is_empty() and String(sw["state"]) == "editing" and int(sw["q"]) == game.editor_quality(fq, 0), "ch: a swap hands the edit to the new editor at their own quality (%d)" % int(sw.get("q", -1)))
	game.advance(60.0)
	game.fire_editor()
	var back: Dictionary = game.recording_by_id(fid)
	_check(game.video_by_id(fid).is_empty() and not back.is_empty() and int(back["q"]) == fq and int(game.channel["hired"]) == h0, "ch: letting them go mid-edit stops it: the recording is back as it was and the goal is not won")
	game.advance(Data.VID_ED_WAIT_S * 4.0)
	_check(game.video_by_id(fid).is_empty() and not game.recording_by_id(fid).is_empty(), "ch: and nobody finishes it for free")
	game.hire_editor(1)
	_check(String(game.video_by_id(fid).get("state", "")) == "editing", "ch: hired again, an editor takes it up")
	game.cash = 0.0
	game._editor_tick(60.0)
	_check(game.editor_tier() == -1 and not game.recording_by_id(fid).is_empty() and game.video_by_id(fid).is_empty(), "ch: an editor who leaves unpaid stops their edit too")
	game.cash = 1.0e9
	game.delete_recording(fid)
	# ---- channel goals ----
	game.channel["uploaded"] = 10
	var suns0: float = float(game.counters.get("suns", 0))
	_check(game.claim_channel_goal("videos10") and not game.claim_channel_goal("videos10") and not game.claim_channel_goal("views1m") and float(game.counters.get("suns", 0)) == suns0 + 1.0, "ch: a done goal pays one golden sun (%s), once" % game.last_sun)
	# ---- brand deals ----
	_ch18_game(game)
	game.channel["subs"] = 5000.0
	game.channel["boost_n"] = Data.VID_START_BOOST.size()
	game._new_sponsor()
	var sp: Dictionary = game.sponsors()[0]
	sp["len"] = 3
	sp["q"] = 60
	_check(String(sp["state"]) == "offer" and Data.VID_BRANDS[String(sp["topic"])].has(String(sp["from"])), "ch: an offer arrives from a made-up %s company (%s)" % [game.topic_name(String(sp["topic"])), String(sp["from"])])
	_check(game.accept_sponsor(int(sp["id"])) and String(sp["state"]) == "deal" and not game.accept_sponsor(int(sp["id"])), "ch: Accept makes it a deal, once")
	var other: String = Data.VID_TOPICS[(Data.VID_TOPICS.find(String(sp["topic"])) + 1) % Data.VID_TOPICS.size()]
	var w1: int = _ch18_video(game, other, 3, 90)
	var w2: int = _ch18_video(game, String(sp["topic"]), 1, 90)
	var w3: int = _ch18_video(game, String(sp["topic"]), 3, 30)
	_check(String(sp["state"]) == "deal" and int(game.video_by_id(w1)["sponsor"]) == 0 and int(game.video_by_id(w2)["sponsor"]) == 0 and int(game.video_by_id(w3)["sponsor"]) == 0, "ch: a video of another topic, too short or too weak doesn't meet it")
	var w4: int = _ch18_video(game, String(sp["topic"]), 3, 90)
	_check(String(sp["state"]) == "ready" and float(sp["got"]) > 0.0 and int(game.video_by_id(w4)["sponsor"]) == int(sp["id"]), "ch: a matching video makes it ready to claim (%s)" % game.money_short(float(sp["got"])))
	game.advance(Data.VID_SPONSOR_DUE_S * 3.0)
	_check(String(sp["state"]) == "ready", "ch: money to claim never runs out")
	var got: float = float(sp["got"])
	var cc: float = game.cash
	_check(absf(game.claim_deal(int(sp["id"])) - got) < 0.01 and absf(game.cash - cc - got) < 0.01 and game.claim_deal(int(sp["id"])) == 0.0, "ch: Claim pays it once")
	game._new_sponsor()
	var sp2: Dictionary = game.sponsors()[-1]
	game.accept_sponsor(int(sp2["id"]))
	game.advance(Data.VID_SPONSOR_DUE_S + 10.0)
	_check(String(sp2["state"]) == "gone" and game.deal_delete_warning(int(sp2["id"])) == "", "ch: a deal not met in time ends politely")
	game._new_sponsor()
	var sp3: Dictionary = game.sponsors()[-1]
	sp3["state"] = "ready"
	sp3["got"] = 100.0
	_check(game.deal_delete_warning(int(sp3["id"])).contains(game.money_short(100.0)) and game.delete_mail(int(sp3["id"])) and game._sponsor(int(sp3["id"])).is_empty(), "ch: deleting money to claim warns first (%s)" % game.deal_delete_warning(int(sp3["id"])))
	var nkeep: int = game.sponsors().size()
	_check(game.clear_old_mail(["welcome"]) >= 2 and game.note_deleted("welcome") and game.sponsors().filter(func(x): return String(x["state"]) in ["done", "gone"]).is_empty(), "ch: Clear old deletes claimed and ended deals and notes (%d emails before)" % nkeep)
	for k in 30:
		game._new_sponsor()
		game.sponsors()[-1]["state"] = "gone"
	game._tick_sponsors(1.0)
	_check(game.sponsors().size() <= Data.VID_MAIL_KEEP, "ch: Mail keeps at most %d emails" % Data.VID_MAIL_KEEP)
	# ---- save and load, rebirth, old saves ----
	_ch18_game(game)
	game.channel["subs"] = 5000.0
	var sid: int = _ch18_video(game, "tech", 3, 80)
	game.promote(sid, 0)
	game.hire_editor(0)
	game._new_sponsor()
	game.accept_sponsor(int(game.sponsors()[-1]["id"]))
	game.advance(3600.0)
	var before: Dictionary = game.channel.duplicate(true)
	var bv: Dictionary = game.video_by_id(sid).duplicate(true)
	game._write_save(game.save_json())
	game.load_game()
	var after_v: Dictionary = game.video_by_id(sid)
	var keys_ok := true
	for k in ["boost_n", "st_n", "st_day", "pr_n", "promos", "ed", "hired", "viral_n"]:
		keys_ok = keys_ok and int(game.channel[k]) == int(before[k])
	for k in ["pr_v", "pr_f", "pr_t0", "pv", "sb", "vc", "t_up"]:
		keys_ok = keys_ok and absf(float(after_v[k]) - float(bv[k])) <= absf(float(bv[k])) * 1e-5 + 1e-6
	_check(keys_ok and (game.channel["days"] as Array).size() == (before["days"] as Array).size() and String(game.sponsors()[-1]["state"]) == "deal", "ch: save and load keep the promotion, editor, streak, boost, days and deals")
	# A big channel barely feels the boost, so a rebirth can't farm it.
	var bk_subs: float = game.channel["subs"]
	var bk_n: int = game.channel["boost_n"]
	game.channel["subs"] = 1.0e6
	game.channel["boost_n"] = 0
	var big_id: int = _ch18_video(game, "tech", 2, 80)
	_check(not game.video_by_id(big_id).is_empty() and float(game.video_by_id(big_id)["sb"]) < 1.05, "ch: a million-subscriber channel's boost is next to none")
	game.channel["subs"] = bk_subs
	game.channel["boost_n"] = bk_n
	game.cash = 1.0e13
	game.recalc()
	game.do_rebirth()
	_check(game.editor_tier() == -1 and game.sponsors().is_empty() and not game._promo_on(game.video_by_id(sid)) and int(game.channel["boost_n"]) == 0 and int(game.channel["st_n"]) == 0 and float(game.counters.get("run_earned", -1.0)) == 0.0 and game.early_mult() == 1.0 + Data.EARLY_X, "ch: a rebirth lets the editor go, ends promotions and deals, and starts the starter boost, the streak and the head start again")
	# A v32 save: 3+ uploads get no starter boost; fewer only the rest; offers carried over.
	var o32 := {"version": 32, "channel": {"uploaded": 4, "t": 10.0, "sponsors": [{"id": 3, "topic": "cars", "from": "A bike shop", "pay": 900.0, "ends": 999.0, "accepted": true}]}, "videos": []}
	game._migrate(o32)
	var oc: Dictionary = game._chan_clean(o32["channel"])
	var o32c := {"version": 32, "channel": {"uploaded": 1}, "videos": [{"state": "live", "age": 3.0 * 3600.0}]}
	game._migrate(o32c)
	var old_share := 1.0 - exp(-3.0 * 3600.0 / Data.VID_TAU)
	_check(absf(game.view_share(float(o32c["videos"][0]["age"])) - old_share) < 1e-6, "ch: a video live at the update keeps the share of its views it had (%.1f%%), so it still reaches its total" % (old_share * 100.0))
	var o32b := {"version": 32, "channel": {"uploaded": 1}, "videos": [{"state": "uploading"}]}
	game._migrate(o32b)
	_check(int(o32["version"]) == game.SAVE_VERSION and int(oc["boost_n"]) == 4 and int(o32b["channel"]["boost_n"]) == 2 and String(oc["sponsors"][0]["state"]) == "deal" and int(oc["sponsors"][0]["len"]) == 1,
		"ch: a v32 save with 4 uploads gets the boost from its 5th, one with 1 (and 1 going up) from its 3rd; its accepted offer is a deal")
	# An upload started before 1.8 with a sponsor: its money waits in Mail.
	_ch18_game(game)
	game.record_video("cars", 1, 80)
	var ou: int = int(game.recordings[-1]["id"])
	game.edit_video(ou)
	game.advance(game.edit_left_s(ou) + 1.0)
	game.upload_video(ou, 0, 0)
	game.video_by_id(ou)["sp_pay"] = 777.0
	game.video_by_id(ou)["sponsor"] = 424242
	game.advance(game.upload_left_s(ou) + 1.0)
	_check(game.deals_ready().size() == 1 and absf(game.deal_money() - 777.0) < 0.01, "ch: an old upload's sponsor money waits in Mail to be claimed")
	game.sim_time = 1.8e9
	_new_game(game)
	game.sim_time = -1.0


func _videos17(game) -> void:
	## 1.7 step 2: videos. Record, edit, upload, views, pay, sponsors, merch,
	## awards, Quick record, rebirth. Every number shown is the number paid;
	## every timer runs on paid time; a backup can't re-roll a score or a
	## viral hit.
	game.restore_guard = false
	game.sim_time = 1.8e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO   # 1.8.1: the pace curve flat (its own checks set it)
	game.unlock_all()   # C1: goals count (a Record goal below)
	game.cash = 1.0e9
	game.open_business("shop", "Sam's Shop")
	game.recalc()
	_check(game.reward_income() > 0.0 and game.buy_pc(), "vid: a game with a company and a PC")
	# Apps: Camera, then Video Editor, then VidTube; Mail after the first upload, free.
	_check(game.record_block_reason() == "Needs the Camera app" and not game.record_video("gaming", 1, 80), "vid: no recording without the Camera app")
	var ok_chain: bool = game.app_block_reason("editor") == "Needs Camera first" and game.app_block_reason("tube") == "Needs Video Editor first" and game.app_block_reason("mail") == "Needs %s first" % Data.TUBE_NAME
	game.pc["net"] = Data.NET_LEVELS.size() - 1   # downloads instant
	var c0: float = game.cash
	var cp: float = game.app_price("camera")
	ok_chain = ok_chain and game.buy_app("camera") and absf(c0 - cp - game.cash) < 0.01 and game.app_installed("camera")
	ok_chain = ok_chain and game.buy_app("editor") and game.buy_app("tube") and game.app_block_reason("mail") == "After your first upload" and game.app_price("mail") == 0.0
	_check(ok_chain, "vid: Camera (%s), then Video Editor, then %s; Mail after the first upload, free" % [game.money_short(cp), Data.TUBE_NAME])
	game.pc["net"] = 1
	# Bad input never records.
	var bad: bool = not game.record_video("gaming", 1, 80.0) and not game.record_video("gaming", 1, 101) and not game.record_video("gaming", 1, -1)
	bad = bad and not game.record_video("nope", 1, 50) and not game.record_video("gaming", 0, 50) and not game.record_video("gaming", 4, 50) and not game.record_video("gaming", 1, "80")
	_check(bad and game.recordings.is_empty() and int(game.channel["recorded"]) == 0, "vid: a score must be a whole number 0..100, a known topic and 1 to 3 rounds")
	# The webcam: the text's number is the quality recorded; the price shown is paid.
	var txt: String = game.part_gain_text("cam")
	var pp: float = game.part_price("cam")
	c0 = game.cash
	_check(game.buy_part("cam") and absf(c0 - pp - game.cash) < 0.01 and game.part_level("cam") == 1, "vid: the webcam costs what it shows (%s)" % game.money_short(pp))
	_check(game.record_video("gaming", 1, game.VID_CAM_SHOW) and int(game.recordings[-1]["q"]) == game.cam_quality(game.VID_CAM_SHOW) and txt.contains("records at %d" % int(game.recordings[-1]["q"])),
		"vid: the webcam's text is what it records (%s; recorded %d)" % [txt, int(game.recordings[-1]["q"])])
	# Storage: the slots shown are the slots there are.
	var slots: int = game.rec_slots()
	while game.rec_room() > 0:
		game.record_video("cooking", 2, 70)
	_check(game.recordings.size() == slots and game.record_block_reason().begins_with("Storage full") and not game.record_video("cooking", 1, 70), "vid: storage holds %d recordings, then says it is full" % slots)
	var st_txt: String = game.part_gain_text("storage")
	_check(game.buy_part("storage") and st_txt.contains("Keep %d" % game.rec_slots()) and game.rec_room() == Data.VID_REC_PER_LEVEL, "vid: more storage holds what it says (%s)" % st_txt)
	for r in game.recordings.duplicate():
		game.delete_recording(int(r["id"]))
	# Quick record: not before VID_QUICK_AFTER mini-game recordings; then the
	# average less a tenth, rounded down, never above the average.
	_check(not game.quick_record_ready() and not game.quick_record("cars", 1) and game.quick_record_left() == Data.VID_QUICK_AFTER - int(game.channel["mg_n"]), "vid: Quick record waits for %d recordings" % Data.VID_QUICK_AFTER)
	game.channel["mg_n"] = 0
	game.channel["mg_sum"] = 0.0
	var scores := [91, 77, 85, 64, 99]
	var n := 0
	while not game.quick_record_ready():
		game.record_video("cars", 1, scores[n % scores.size()])
		n += 1
		game.delete_recording(int(game.recordings[-1]["id"]))
	var avg: float = game.mini_game_avg()
	var qs: int = game.quick_record_score()
	_check(n == Data.VID_QUICK_AFTER and qs == int(floor(avg * Data.VID_QUICK_SHARE)) and float(qs) <= avg, "vid: Quick record opens after %d and gives %d for an average of %.1f" % [n, qs, avg])
	_check(game.quick_record("cars", 2) and int(game.recordings[-1]["score"]) == qs and bool(game.recordings[-1]["quick"]) and int(game.channel["mg_n"]) == n, "vid: a Quick record takes that score and doesn't count towards the average")
	game.delete_recording(int(game.recordings[-1]["id"]))
	# E4: record and delete can't farm the Record medals or goals: a deleted
	# recording un-counts (the mini-game average keeps it).
	var rec0: int = int(game.channel["recorded"])
	var mgn0: int = int(game.channel["mg_n"])
	game.daily = {"day": game._today(), "tasks": [{"id": "record", "text": "Record 3 videos", "goal": 3, "progress": 0, "done": false, "money": false}]}
	for k in 30:
		game.quick_record("cars", 1)
		game.delete_recording(int(game.recordings[-1]["id"]))
	game.record_video("cars", 1, 5)
	game.delete_recording(int(game.recordings[-1]["id"]))
	_check(int(game.channel["recorded"]) == rec0 and float(game.daily["tasks"][0]["progress"]) == 0.0 and not bool(game.daily["tasks"][0]["done"]) and int(game.channel["mg_n"]) == mgn0 + 1,
		"vid: record then delete counts nothing towards medals or goals (recorded %d, goal %s of 3); the bad take stays in the average" % [int(game.channel["recorded"]), str(game.daily["tasks"][0]["progress"])])
	game.daily = {}
	# E3: a take under way when the game quits is kept on the next load.
	var rn0: int = game.recordings.size()
	game.set_pending_take("vlogs", 2, 41)
	game.daily = {"day": game._today(), "tasks": [{"id": "record", "text": "Record a video", "goal": 1, "progress": 0, "done": false, "money": false}]}
	var tk_save: Dictionary = JSON.parse_string(game.save_json())
	_check((tk_save["channel"]["take"] as Dictionary).get("score", -1) == 41.0, "vid: a take under way is in the save")
	game._write_save(game.save_json())
	game.load_game()
	_check(game.recordings.size() == rn0 + 1 and int(game.recordings[-1]["score"]) == 41 and int(game.recordings[-1]["len"]) == 2 and game.pending_take().is_empty() and int(game.channel["mg_n"]) == mgn0 + 2,
		"vid: quitting mid-take keeps the take (score 41) on the next load, once")
	_check(bool(game.daily["tasks"][0]["done"]) and absf(float(game.daily["tasks"][0]["amt"]) - game.daily_reward()) < 0.01,
		"vid: a take kept on load finishes a Record goal at the reward of the loaded game (%s)" % game.money_short(float(game.daily["tasks"][0].get("amt", 0.0))))
	game.daily = {}
	game._write_save(game.save_json())
	game.load_game()
	_check(game.recordings.size() == rn0 + 1, "vid: a second load records it no more")
	game.delete_recording(int(game.recordings[-1]["id"]))
	game.set_pending_take("vlogs", 2, 41)
	game.clear_pending_take()
	_check(game.pending_take().is_empty(), "vid: a take that ends (or is left) clears it")
	# M1 (1.7 round 2): a backup made mid-take, restored while the live
	# Camera still runs the take, copied it into a recording each time.
	var guard_keep: bool = game.restore_guard
	game.restore_guard = false
	game._save_soon = false
	game.set_pending_take("vlogs", 2, 92)
	_check(game._save_soon, "vid: a new take is saved within a second (a hard kill keeps it)")
	var rn1: int = game.recordings.size()
	var mg1: int = int(game.channel["mg_n"])
	var take_code: String = game.backup_code()
	var take_parts: PackedStringArray = take_code.substr(game.BACKUP_PREFIX.length()).split(":", false, 1)
	var take_raw := Marshalls.base64_to_raw(take_parts[1]).decompress(int(take_parts[0]), FileAccess.COMPRESSION_GZIP)
	var take_d: Dictionary = JSON.parse_string(take_raw.get_string_from_utf8())
	_check(not (take_d["channel"] as Dictionary).has("take") and not game.pending_take().is_empty(), "vid: a backup code never carries a take under way (the live game keeps it)")
	for k in 3:
		game.restore_code(take_code)
		game.set_pending_take("vlogs", 2, 92)   # the live Camera puts it back
	_check(game.recordings.size() == rn1 and int(game.channel["mg_n"]) == mg1, "vid: backup and restore mid-take, 3 times: no copies of the take (%d recordings, was %d)" % [game.recordings.size(), rn1])
	# A code from an older Sol made mid-take: its take is dropped on restore.
	var old_d: Dictionary = take_d.duplicate(true)
	old_d["channel"]["take"] = {"topic": "vlogs", "len": 2, "score": 92}
	var old_raw := JSON.stringify(old_d).to_utf8_buffer()
	game.restore_code(game.BACKUP_PREFIX + str(old_raw.size()) + ":" + Marshalls.raw_to_base64(old_raw.compress(FileAccess.COMPRESSION_GZIP)))
	_check(game.recordings.size() == rn1 and int(game.channel["mg_n"]) == mg1, "vid: an old code with a take in it restores no recording")
	game.clear_pending_take()
	game.restore_guard = guard_keep
	# 1.7 exploit 3, A: a restore kept the code's market clock, and mood ends
	# and meme jumps are drawn from it, so watching 9 minutes, restoring and
	# buying replayed the same jumps. The live clock stays now.
	game.restore_guard = false
	var mt_code: String = game.backup_code()
	var mt_live := float(game.counters.get("market_ticks", 0)) + 9.0
	game.counters["market_ticks"] = mt_live
	game.restore_code(mt_code)
	_check(float(game.counters.get("market_ticks", 0)) == mt_live, "market: a restore keeps the live market clock, so it can't replay meme jumps (%d, live %d)" % [int(game.counters.get("market_ticks", 0)), int(mt_live)])
	game.restore_guard = guard_keep
	# B: a coin's price meets its fair price each minute (half way left half
	# of every move for the next minute: buying after a rising minute paid).
	if not game.market_plain:
		var lag_far := 0.0
		for lag_c in Data.COINS:
			game.prices[lag_c[0]] = exp(float(game.fair_log.get(lag_c[0], log(float(lag_c[2]))))) * 1.5
		game._market_tick(1)
		for lag_c in Data.COINS:
			lag_far = maxf(lag_far, absf(log(game.price(lag_c[0])) - float(game.fair_log[lag_c[0]])) / float(lag_c[3]))
		_check(lag_far < 0.2, "market: a coin's price meets its fair price within a minute (worst gap %.3f of its volatility)" % lag_far)
	# C: a far-fallen coin saved under 1e-17 loads back as 0 in JSON: it is
	# rebuilt from its fair price, and nothing sells at £0.
	var z_sym: String = Data.COINS[0][0]
	var z_keep: Dictionary = game.coins.duplicate(true)
	game.coins[z_sym] = {"qty": 100.0, "cost": 1.0}
	game.prices[z_sym] = 0.0
	var z_cash: float = game.cash
	_check(game.sell_asset("coin", z_sym, 1.0) == 0.0 and game.cash == z_cash and float(game.coins[z_sym]["qty"]) == 100.0, "market: nothing sells at a price of £0 (the coins stay)")
	game.save_game()
	game.load_game()
	_check(game.price(z_sym) > 0.0 and absf(log(game.price(z_sym)) - float(game.fair_log[z_sym])) < 1e-6, "market: a coin saved at £0 loads back at its fair price")
	game.coins = z_keep
	# Editing: paid time only, faster with the processor, more at once with memory.
	game.record_video("gaming", 3, 80)
	var rid: int = int(game.recordings[-1]["id"])
	var rq: int = int(game.recordings[-1]["q"])
	var es: float = game.edit_secs(rid)
	_check(absf(es - game.edit_base_s(3) / game.edit_speed()) < 0.01 and game.edit_speed() == 1.0, "vid: a Long edit takes %s with no processor or cards" % game.clock(es))
	var fq: int = game.final_quality(rq)
	_check(game.edit_video(rid) and game.recordings.is_empty() and int(game.video_by_id(rid)["q"]) == fq and game.edit_progress(rid) == 0.0, "vid: an edit starts; the final quality is the one shown (%d from %d)" % [fq, rq])
	game.record_video("gaming", 1, 80)
	var rid2: int = int(game.recordings[-1]["id"])
	_check(game.edit_block_reason(rid2) != "" and not game.edit_video(rid2), "vid: one edit at a time with no memory (%s)" % game.edit_block_reason(rid2))
	var ram_txt: String = game.part_gain_text("ram")
	_check(game.buy_part("ram") and game.edit_slots() == 2 and ram_txt.contains("Edit 2") and game.edit_video(rid2), "vid: memory edits two at once (%s)" % ram_txt)
	game.sim_time += 3.0 * 86400.0   # a clock set forward edits nothing
	_check(game.edit_progress(rid) == 0.0, "vid: a clock set forward doesn't move an edit")
	game.advance(es * 0.5)
	_check(absf(game.edit_progress(rid) - 0.5) < 0.01 and absf(game.edit_left_s(rid) - es * 0.5) < 1.0, "vid: half the time, half edited")
	var code: String = game.backup_code()
	var xp0: float = float(game.channel["xp"])
	game.advance(es)
	_check(String(game.video_by_id(rid)["state"]) == "edited" and float(game.channel["xp"]) == xp0 + Data.VID_XP_ROUND * 3.0 and int(game.channel["edited"]) == 2, "vid: edits finish on time and give skill (%d points a round)" % int(Data.VID_XP_ROUND))
	_check(game.restore_code(code) and absf(game.edit_progress(rid) - 0.5) < 0.02 and float(game.channel["xp"]) == xp0, "vid: a restored backup comes back half edited, no skill given twice")
	game.video_by_id(rid)["left"] = 1.0e9
	game.video_by_id(rid)["work"] = 2.0e9
	game.apply_offline(7.0 * 86400.0)
	var moved: float = 1.0e9 - float(game.video_by_id(rid)["left"])
	_check(absf(moved - game.offline_cap_h() * 3600.0 * game.edit_speed()) < 2.0, "vid: a week away edits for the away cap only (%.0f s)" % moved)
	game.video_by_id(rid)["left"] = 0.0
	game.advance(es + 1.0)
	# Skill: levels and effects come from the points.
	_check(game.skill_level(0.0) == 1 and game.skill_level(game.skill_xp_for(5)) == 5 and game.skill_level(game.skill_xp_for(5) - 1.0) == 4 and game.skill_level(1.0e12) == Data.VID_SKILL_MAX, "vid: editing skill levels 1 to %d" % Data.VID_SKILL_MAX)
	_check(game.final_quality(60, 1) == 60 and game.final_quality(60, Data.VID_SKILL_MAX) == mini(100, 60 + int(40.0 * Data.VID_SKILL_GAP) + 9) and game.final_quality(100, 50) == 100 and game.skill_effects(5).size() == 1, "vid: skill and effects raise quality, never past 100")
	# Upload: three made-up titles, three thumbnails; what the preview shows is paid.
	var titles: Array = game.title_options(rid)
	_check(titles.size() == 3 and titles[0] != titles[1] and titles[1] != titles[2] and titles == game.title_options(rid), "vid: three titles, the same each time (%s)" % ", ".join(titles))
	game.channel["subs"] = 5000.0
	var up_s: float = game.upload_secs(rid)
	var pre: Dictionary = game.upload_preview(rid, 1, 2)
	var vx: float = game._viral_x(rid, float(pre["viral"]))
	_check(game.upload_video(rid, 1, 2) and String(game.video_by_id(rid)["title"]) == String(titles[1]) and absf(game.upload_left_s(rid) - up_s) < 0.5, "vid: an upload starts (%s on Broadband)" % game.clock(up_s))
	var v: Dictionary = game.video_by_id(rid)
	var lk: float = game.video_luck(rid)
	_check(absf(float(v["pot"]) - float(pre["views"]) * lk * vx) < 0.01 and absf(float(v["rpm"]) * float(v["pot"]) / 1000.0 - game.upload_pay(float(v["pot"]), int(v["len"]), float(pre["day_soft"]), float(pre["pay_soft"]))) < 0.01 and bool(pre["paid"]), "vid: views are the preview's middle x luck (x%.2f) x viral (x%.1f) and pay is views_pay of them" % [lk, vx])
	_check(float(pre["lo"]) < float(pre["views"]) and float(pre["hi"]) > float(pre["views"]) and absf(float(pre["pay"]) - game.upload_pay(float(pre["views"]), int(v["len"]), float(pre["day_soft"]), float(pre["pay_soft"]))) < 0.01, "vid: the preview gives a range around its middle, and the middle's pay")
	game.sim_time += 86400.0
	_check(game.upload_progress(rid) == 0.0, "vid: a clock set forward uploads nothing")
	game.advance(up_s * 0.5)
	_check(absf(game.upload_progress(rid) - 0.5) < 0.01, "vid: half the time, half uploaded")
	var cash_a: float = game.cash
	var paid_a: float = float(game.counters.get("video_earned", 0.0))
	game.advance(up_s * 0.5 + 0.5)
	_check(String(v["state"]) == "live" and int(game.channel["uploaded"]) == 1 and float(v["views"]) < float(v["pot"]) * 0.001, "vid: it goes live with views still to come")
	game.advance(6.0 * 3600.0)
	var want_share: float = game.view_share(float(v["age"]))
	var paid: float = float(game.counters.get("video_earned", 0.0)) - paid_a
	_check(absf(float(v["views"]) - float(v["pot"]) * want_share) < 1.0 and absf(paid - float(v["views"]) * float(v["rpm"]) / 1000.0) < 0.01 * paid + 0.01 and absf(float(v["earned"]) - paid) < 0.01,
		"vid: views follow the curve (%.0f%% in after 6 h) and pay views x pay per 1,000 / 1,000 (%s)" % [want_share * 100.0, game.money_short(paid)])
	_check(game.cash - cash_a >= paid - 0.01 and game.video_pay_per_hour() > 0.0, "vid: the pay reaches cash")
	game.advance(3.0 * 86400.0)
	_check(float(v["views"]) > float(v["pot"]) * 0.95 and float(v["views"]) <= float(v["pot"]) + 0.001 and float(game.channel["subs"]) > 5000.0, "vid: most views come within a few days, never past the total; subscribers grow")
	# Viral is seeded: a backup can't re-roll it.
	game.record_video("tech", 1, 90)
	var rid3: int = int(game.recordings[-1]["id"])
	game.edit_video(rid3)
	game.advance(game.edit_base_s(1) + 1.0)
	var code3: String = game.backup_code()
	game.upload_video(rid3, 0, 0)
	var vx1: float = float(game.video_by_id(rid3)["vx"])
	game.restore_code(code3)
	game.upload_video(rid3, 2, 1)
	_check(float(game.video_by_id(rid3)["vx"]) == vx1, "vid: the viral roll is the same after a restore and other choices (x%.1f)" % vx1)
	var hits := 0
	for i in 2000:
		if game._viral_x(100000 + i, 0.04) > 1.0:
			hits += 1
	_check(hits > 40 and hits < 120, "vid: a 4%% viral chance hits about 4%% of videos (%d of 2,000)" % hits)
	# 1.11.4: pay is for views only. Equal views pay the same at any
	# subscriber count, from the first view; more views never pay less.
	var p_small: float = 0.0
	var p_big: float = 0.0
	game.channel["subs"] = 10.0
	p_small = game.views_pay(5000.0, 2, 1.0)
	game.channel["subs"] = 5.0e6
	p_big = game.views_pay(5000.0, 2, 1.0)
	_check(p_small > 0.0 and absf(p_small - p_big) < 0.01, "vid: 5,000 views pay the same at 10 and 5M subscribers (%s)" % game.money_short(p_small))
	var mono := true
	var last := 0.0
	for k in 40:
		var pk: float = game.views_pay(pow(10.0, float(k) / 5.0), 3, 1.0)
		mono = mono and pk >= last - 1e-9
		last = pk
	# Past the bend pay grows only slowly: views worth 10 times the cap pay
	# under (1 + VID_PAY_TAIL x ln 11) x the cap, never 10 times.
	var r3: float = float(Data.VID_LENGTHS[2]["rpm"])
	var bend_v: float = 10.0 * Data.VID_PAY_CAP_H / Data.VID_RPM_H * 1000.0   # raw 10 times the Long cap
	var p10: float = game.views_pay(bend_v, 3, 1.0) / maxf(1.0, game.reward_income())
	_check(mono and p10 <= Data.VID_PAY_CAP_H * r3 * (1.0 + Data.VID_PAY_TAIL * log(11.0)) + 0.001 and p10 > Data.VID_PAY_CAP_H * r3, "vid: more views never pay less; past the bend pay grows slowly (%.2f h at 10 times the cap)" % p10)
	# The day's upload limit counts once: below the bend pay follows the
	# views it already cut; past the bend (a huge channel) it cuts the pay
	# too, so many uploads a day never pay many times over (1.11.4 review).
	var day: float = 0.25
	_check(absf(game.upload_pay(1000.0 * day, 2, day, 1.0) - game.views_pay(1000.0, 2, 1.0) * day) < 0.01 and game.upload_pay(1.0e9 * day, 2, day, 1.0) <= game.views_pay(1.0e9, 2, 1.0) * day + 0.01, "vid: the day's upload limit counts once, on views and pay alike")
	game.channel["subs"] = 10.0
	var low: Dictionary = game.upload_preview(rid3, 0, 0)
	_check(bool(low.get("paid", false)) and float(low.get("pay", 0.0)) > 0.0, "vid: a new channel's views pay too")
	# Sponsors: Mail after the first upload; the offer's pay is paid on the upload.
	game.channel["subs"] = 5000.0
	_check(game.app_block_reason("mail") == "" and game.app_price("mail") == 0.0, "vid: Mail opens after the first upload, free")
	game.pc["net"] = Data.NET_LEVELS.size() - 1
	game.buy_app("mail")
	game.channel["sp_wait"] = 1.0
	game.advance(2.0)
	_check(game.sponsors().size() == 1 and not bool(game.sponsors()[0]["accepted"]), "vid: a sponsor offer arrives in Mail")
	var sp: Dictionary = game.sponsors()[0]
	var sp_pay: float = float(sp["pay"])
	_check(absf(sp_pay - Data.VID_SPONSOR_H * game.reward_income() * game.subs_factor()) < sp_pay * 0.01 + 0.01 and absf(game.sponsor_left_s(int(sp["id"])) - Data.VID_SPONSOR_WAIT_S) < 5.0, "vid: the offer pays %s and waits %s for an answer" % [game.money_short(sp_pay), game.clock(Data.VID_SPONSOR_WAIT_S)])
	_check(game.accept_sponsor(int(sp["id"])) and absf(game.sponsor_left_s(int(sp["id"])) - Data.VID_SPONSOR_DUE_S) < 1.0, "vid: accepted, it gives %s to upload the video" % game.clock(Data.VID_SPONSOR_DUE_S))
	game.record_video(String(sp["topic"]), 1, 80)
	var rid4: int = int(game.recordings[-1]["id"])
	game.edit_video(rid4)
	game.advance(game.edit_base_s(1) + 1.0)
	var sp0: float = float(game.counters.get("sponsor_earned", 0.0))
	var sp_pre: Dictionary = game.upload_preview(rid4, 0, 0)
	var sp_fit: float = game.sponsor_fit(1, int(game.video_by_id(rid4)["q"]))
	var sp_want: float = sp_pay * sp_fit * float(sp_pre["soft"])
	game.upload_video(rid4, 0, 0)
	game.advance(5.0)
	# 1.8 (owner): the money waits in Mail until Claim.
	_check(float(game.counters.get("sponsor_earned", 0.0)) == sp0 and String(game._sponsor(int(sp["id"]))["state"]) == "ready", "vid: once the video is live the deal is ready to claim, not paid by itself")
	var cash_sp: float = game.cash
	var sp_got: float = game.claim_deal(int(sp["id"]))
	_check(absf(sp_got - float(sp_pre["sponsor"])) < 0.01 and absf(sp_got - sp_want) < sp_want * 0.001 + 0.01 and sp_got < sp_pay and absf(game.cash - cash_sp - sp_got) < 0.01 and game.deals_open().is_empty() and game.claim_deal(int(sp["id"])) == 0.0,
		"vid: Claim pays what the preview said (%s of a %s offer: a Short, quality %d), once" % [game.money_short(sp_got), game.money_short(sp_pay), int(game.video_by_id(rid4)["q"])])
	game.delete_mail(int(sp["id"]))
	# E1: the offer is a good Long video's pay; a score-0 Short gets a tenth, a good Long all of it.
	_check(game.sponsor_fit(3, int(Data.VID_SPONSOR_GOOD)) == 1.0 and game.sponsor_fit(3, 100) == 1.0 and absf(game.sponsor_fit(1, 0) - 0.1) < 1e-9 and game.sponsor_fit(2, 50) < game.sponsor_fit(2, 90),
		"vid: sponsor pay follows the video (Long at %d: all of the offer; score-0 Short: %.2f)" % [int(Data.VID_SPONSOR_GOOD), game.sponsor_fit(1, 0)])
	game.channel["sp_wait"] = 1.0
	game.advance(2.0)
	var sp2: Dictionary = game.deals_open()[0]
	_check(game.decline_sponsor(int(sp2["id"])) and game.deals_open().is_empty(), "vid: an offer can be declined")
	game.channel["sp_wait"] = 1.0
	game.advance(2.0)
	game.advance(Data.VID_SPONSOR_WAIT_S + 10.0)
	_check(game.deals_open().size() <= Data.VID_SPONSOR_MAX and game.deals_open().filter(func(x): return float(x["ends"]) <= float(game.channel["t"])).is_empty() and game.sponsors().any(func(x): return String(x["state"]) == "gone"), "vid: an unanswered offer runs out (it ends politely)")
	# Merch at 100K subscribers: what it says an hour is what it pays.
	game.channel["subs"] = Data.VID_MERCH_SUBS - 1.0
	_check(not game.merch_open() and game.merch_per_hour() == 0.0, "vid: no merch under %s subscribers" % game.group(int(Data.VID_MERCH_SUBS)))
	game.channel["subs"] = Data.VID_MERCH_SUBS
	for vv in game.videos:
		vv["state"] = "done"
	var mh: float = game.merch_per_hour()
	var m0: float = float(game.counters.get("merch_earned", 0.0))
	game.advance(3600.0)
	_check(game.merch_open() and absf(mh - game.reward_income() * float(Data.VID_MERCH_SHARE[0])) < 0.01 and absf(float(game.counters.get("merch_earned", 0.0)) - m0 - mh) < mh * 0.001 + 0.01, "vid: merch pays %s an hour at the Silver award, as shown" % game.money_short(mh))
	game._check_achievements()
	_check(game.achieved.has("award_silver") and not game.achieved.has("award_gold") and game.award_level() == 1, "vid: the Silver creator award is a medal")
	var comp0: float = game.completion()
	game.achieved.erase("award_silver")
	_check(absf(game.completion() - comp0) < 1e-9 and game.ach_counted_total() == game.achievements().size() - game.achievements().filter(func(a): return String(a["m"]) in Data.MEDALS_EXTRA).size(), "vid: video and app medals are extras (completion counts the others)")
	game.achieved["award_silver"] = true
	# The day's soft limit: the first VID_FULL_DAY uploads in full, then less; a clock set back keeps the count.
	var soft_ok: bool = game.upload_soft(1) == 1.0 and game.upload_soft(Data.VID_FULL_DAY) == 1.0 and game.upload_soft(Data.VID_FULL_DAY * 2) == 0.25
	game.channel["up_pday"] = game._paid_day()
	game.channel["up_n"] = 3   # three uploads this day of paid time
	var up_n: int = game.uploads_today()
	soft_ok = soft_ok and up_n == 3 and game.upload_soft() == 1.0
	game.sim_time -= 86400.0
	soft_ok = soft_ok and game.uploads_today() == up_n and up_n > 0
	game.sim_time += 2.0 * 86400.0
	var fwd_n: int = game.uploads_today()
	var fwd_soft: float = game.upload_soft()
	game.sim_time -= 86400.0
	_check(soft_ok and fwd_n == up_n and fwd_soft == game.upload_soft(), "vid: uploads past %d a day get less; a clock set back or forward keeps the count (%d, %d forward)" % [Data.VID_FULL_DAY, up_n, fwd_n])
	# E2: the count is by days of paid time (channel.t), not the calendar.
	var ct: float = float(game.channel["t"])
	var day_end: float = (floor(ct / Data.VID_DAY_S) + 1.0) * Data.VID_DAY_S
	game.channel["t"] = day_end - 1.0
	var in_day: int = game.uploads_today()
	game.channel["t"] = day_end + 1.0
	var past_day: int = game.uploads_today()
	game.channel["t"] = ct
	_check(in_day == 3 and past_day == 0, "vid: uploads count until a day of paid time ends (%d just before, %d after)" % [in_day, past_day])
	# A clock that once ran far ahead: the pull-back brings the trend's day back to today.
	var today: int = game._today()
	game.channel["tday"] = today + 400
	game._days_to_today(game.now())
	_check(int(game.channel["tday"]) == today and game.uploads_today() == up_n, "vid: a clock pull-back brings the trend's day back to today (uploads keep their count)")
	# A v30 save: today's uploads carry over (as made now), an older day's go.
	var v30 := {"version": 30, "channel": {"t": 500.0, "up_day": today, "up_n": 6}}
	game._migrate(v30)
	var v30b := {"version": 30, "channel": {"t": 500.0, "up_day": today - 1, "up_n": 6}}
	game._migrate(v30b)
	var c30: Dictionary = game._chan_clean(v30["channel"])
	_check(int(v30["version"]) == game.SAVE_VERSION and int(c30["up_n"]) == 6 and int(c30["up_pday"]) == 0 and int(v30b["channel"]["up_n"]) == 0 and not c30.has("up_day"), "vid: a v30 save keeps today's 6 uploads in this paid day, not yesterday's")
	var tr: Array = game.trending_topics()
	_check(tr.size() >= 1 and tr.size() <= 2 and tr == game.trending_topics(), "vid: one or two topics trend today (%s)" % ", ".join(tr))
	# Goals: video goals only once the app is there.
	var vid_goal := false
	for i in 40:
		game.daily = {}
		game._ensure_daily()
		for t in game.daily["tasks"]:
			vid_goal = vid_goal or String(t["id"]) in ["record", "edit", "upload"]
	_check(vid_goal, "vid: video goals come once the apps are installed")
	# Save and load keep it all.
	var n_v: int = game.videos.size()
	var subs0: float = float(game.channel["subs"])
	game.record_video("vlogs", 1, 55)
	game._write_save(game.save_json())   # (save_game() skips while sim_time runs)
	game.load_game()
	_check(game.videos.size() == n_v and absf(float(game.channel["subs"]) - subs0) < 1.0 and game.recordings.size() == 1 and int(game.recordings[0]["score"]) == 55,
		"vid: save and load keep recordings, videos and the channel (%d of %d videos, %s of %s subscribers, %d recordings)" % [game.videos.size(), n_v, game.money_short(float(game.channel["subs"])), game.money_short(subs0), game.recordings.size()])
	# Rebirth (owner): 20% of subscribers, half the skill level; recordings and
	# work in progress go with the PC; uploaded videos stay but get no more views.
	game.channel["subs"] = 50000.0
	game.channel["xp"] = game.skill_xp_for(21) + 5.0
	game.record_video("vlogs", 1, 60)
	game.edit_video(int(game.recordings[-1]["id"]))
	var live_n := 0
	for vv in game.videos:
		if String(vv["state"]) in ["live", "done"]:
			live_n += 1
	game.cash = 1.0e13
	game.recalc()
	_check(game.do_rebirth() > 0 and float(game.channel["subs"]) == 10000.0 and game.skill_level() == 10 and game.recordings.is_empty() and game.videos.size() == live_n, "vid: a rebirth keeps 20%% of subscribers (%s) and half the skill (level %d); work in progress goes" % [game.group(int(game.channel["subs"])), game.skill_level()])
	var views0: float = float(game.channel["views"])
	game.advance(86400.0)
	var all_done: bool = true
	for vv in game.videos:
		all_done = all_done and String(vv["state"]) == "done"
	_check(all_done and float(game.channel["views"]) == views0 and not game.app_installed("camera"), "vid: the back catalogue stops getting views; the Camera must be bought again")
	# V5: after a rebirth, unfinished video goals (their app gone) are replaced; finished ones stay.
	game.daily = {"day": game._today(), "tasks": [{"id": "upload", "text": "Upload a video", "goal": 1, "progress": 0, "done": false, "money": false},
		{"id": "record", "text": "Record a video", "goal": 1, "progress": 1, "done": true, "money": false},
		{"id": "taps", "text": "Tap 200 times", "goal": 200, "progress": 5, "done": false, "money": false}]}
	game.weekly = {"week": game._week(), "tasks": [{"id": "upload", "text": "Upload 5 videos", "goal": 5.0, "progress": 2.0, "done": false, "money": false}]}
	var dts: Array = game.daily_tasks()
	var ids5: Array = dts.map(func(t): return String(t["id"]))
	var taps5: Array = dts.filter(func(t): return String(t["id"]) == "taps")
	_check("upload" not in ids5 and "record" in ids5 and taps5.size() == 1 and float(taps5[0]["progress"]) == 5.0 and not (game.weekly["tasks"] as Array).any(func(t): return String(t["id"]) == "upload"),
		"vid: after a rebirth, goals whose app is gone are replaced (%s; week: %s)" % [", ".join(ids5), String(game.weekly["tasks"][0]["id"])])
	# A v28 save loads with an empty channel.
	var old := {"version": 28, "cash": 5.0}
	game._migrate(old)
	_check(int(old["version"]) == game.SAVE_VERSION and (old["recordings"] as Array).is_empty() and (old["videos"] as Array).is_empty() and float(old["channel"]["subs"]) == 0.0, "vid: a v28 save gets an empty channel")
	var dmg: Dictionary = game._chan_clean({"subs": INF, "name": "Sam​'s  channel that is far too long to keep", "sponsors": [{"id": 1}], "mg_n": 2, "mg_sum": 900.0})
	_check(float(dmg["subs"]) == 0.0 and String(dmg["name"]).length() <= 24 and not String(dmg["name"]).contains("​") and (dmg["sponsors"] as Array).is_empty() and float(dmg["mg_sum"]) == 200.0, "vid: a damaged channel loads safe (%s)" % String(dmg["name"]))
	# The guard: after a recording, an older backup can't come back.
	game.sim_time = -1.0
	game.restore_guard = true
	game._pc_grant(["camera"])
	var gcode: String = game.backup_code()
	await create_timer(1.1).timeout
	game.record_video("vlogs", 1, 40)
	_check(not game.restore_code(gcode) and game.restore_error.contains("recording"), "vid: a backup older than a recording can't come back (%s)" % game.restore_error)
	game.restore_guard = false
	game.sim_time = 1.8e9
	_new_game(game)
	game.sim_time = -1.0



func _fixed_prices(game) -> void:
	## 1.12.x (owner: "the PC apps should just be one set price"): every PC,
	## app, internet, part, wallpaper, bot and bot upgrade price is its Data
	## number, the same on a tiny income and a huge one, and a buy pays
	## exactly the price shown (docs/PRICES.md).
	_new_game(game)
	game.pc["owned"] = true
	var want := func() -> Dictionary:
		var d := {"pc": Data.PC_PRICE}
		for a in Data.PC_APPS:
			if not bool(a["builtin"]):
				d["app:" + String(a["id"])] = float(a["price"])
		d["net"] = float(Data.NET_LEVELS[game.net_level() + 1]["price"])
		for id in ["psu", "ram", "storage", "cam"]:
			d["part:" + id] = float(Data.PC_PARTS[id]["prices"][game.part_level(id)])
		for k in ["speed", "cool"]:
			d["mup:" + k] = float(Data.MINER_UPS[k]["prices"][game.miner_up_level(k)])
		for w in Data.PC_WALLPAPERS:
			d["wall:" + String(w["id"])] = float(w["price"])
		d["bot"] = float(Data.BOTS[game.bot_tier()]["price"])
		for k in Data.BOT_UP_ORDER:
			d["botup:" + k] = float(Data.BOT_UPS[k]["prices"][game.bot_up_level(k)])
		return d
	var got := func() -> Dictionary:
		var keep_pc: bool = game.pc["owned"]
		game.pc["owned"] = false
		var d := {"pc": game.pc_price()}
		game.pc["owned"] = keep_pc
		for a in Data.PC_APPS:
			if not bool(a["builtin"]):
				d["app:" + String(a["id"])] = game.app_price(String(a["id"]))
		d["net"] = game.net_price()
		for id in ["psu", "ram", "storage", "cam"]:
			d["part:" + id] = game.part_price(id)
		for k in ["speed", "cool"]:
			d["mup:" + k] = game.miner_up_cost(k)
		for w in Data.PC_WALLPAPERS:
			d["wall:" + String(w["id"])] = PcStyle.price(String(w["id"]))
		d["bot"] = game.bot_price()
		for k in Data.BOT_UP_ORDER:
			d["botup:" + k] = game.bot_up_price(k)
		return d
	var small: Dictionary = got.call()
	_check(small == want.call(), "prices: every PC, app, part, wallpaper and bot price is its Data number")
	var cheap: String = Guide._cheapest_app()
	_check(cheap != "" and game.app_price(cheap) <= 2.0 * Data.PC_PRICE, "prices: the guide's app step names a paid app about as cheap as the PC (%s, %s)" % [cheap, game.money_short(game.app_price(cheap))])
	game.cash = 1.0e9
	game.open_business("shop", "Sam's Shop")
	if game.biz.has("shop"):
		game.biz["shop"]["units"] = 400
	game.recalc()
	var big: Dictionary = got.call()
	_check(game.reward_income() > 1000.0 and big == small, "prices: a far bigger income moves none of them (income %s an hour)" % game.money_short(game.reward_income()))
	# A buy pays exactly the price shown.
	game.cash = 1.0e12   # small enough that a £2K buy shows to the penny
	var paid := func(price: float, buy: Callable) -> bool:
		var c0: float = game.cash
		return bool(buy.call()) and absf((c0 - game.cash) - price) < 0.01
	var bad: Array = []
	for id in ["speed", "camera", "landfall", "pip"]:
		if not paid.call(game.app_price(id), func(): return game.buy_app(id)):
			bad.append(id)
	game._pc_grant(["speed"])   # a download on Dial-up takes minutes; the internet needs it done
	if not paid.call(game.net_price(), func(): return game.buy_net()):
		bad.append("net")
	if not paid.call(game.bot_price(), func(): return game.buy_bot()):
		bad.append("bot %s" % game.bot_block_reason())
	for i in 2:
		if not paid.call(game.bot_up_price("res"), func(): return game.buy_bot_up("res")):
			bad.append("res")
	_check(bad.is_empty() and game.bot_up_level("res") == 2 and game.net_level() == 1, "prices: apps, internet, a bot and two upgrade levels each pay the price shown %s" % str(bad))
	_check(got.call() == want.call(), "prices: the next level's price is its own Data number")

func _pc17(game, main) -> void:
	## 1.7 step 1: the PC. Shares, coins and mining live in its apps; parts,
	## downloads on paid time, internet levels, heat, power, Auto-sell and the
	## rebirth reset. Every price shown is the price paid.
	game.restore_guard = false
	game.sim_time = 1.8e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO   # 1.8.1: the pace curve flat (its own checks set it)
	_check(not game.pc_owned() and game.pc_price() == Data.PC_PRICE, "pc: a new game has no PC; it costs %s" % game.money_short(game.pc_price()))
	_check(Data.OS_NAME == "Helios OS" and Data.TUBE_NAME == "VidTube" and Data.pc_app("tube")["name"] == Data.TUBE_NAME, "pc: the system and video site names live in Data")
	# Gating: no PC, no shares or coins, with the reason the page shows.
	game.cash = 1.0e6
	_check(not game.buy_asset("share", "NRV", 1000.0) and not game.buy_asset("coin", "BTC", 1000.0) and game.shares.is_empty() and game.coins.is_empty(), "pc: no shares or coins without a PC")
	_check(game.trade_block_reason("share") == "Needs a PC" and game.app_block_reason("stocks") == "Needs a PC" and game.miner_block_reason() == "Needs a PC", "pc: the reason is \"Needs a PC\"")
	var sg: Array = game.spend_smart(1.0, {"biz": false, "shares": true, "crypto": true, "bank": false, "prop": false})
	_check(game.shares.is_empty() and game.coins.is_empty() and game.cash == 1.0e6 and sg.is_empty(), "pc: Smart spend never buys shares or coins before their app")
	# Goals never ask to invest before there is a way to (no PC, no property in reach).
	game.open_business("shop", "Sam's Shop")
	game.cash = 0.0
	game.recalc()
	var asks := 0
	for i in 60:
		game.daily = {}
		game.weekly = {}
		game.monthly = {}
		game._ensure_daily()
		game._ensure_weekly()
		game._ensure_monthly()
		for book in [game.daily, game.weekly, game.monthly]:
			for t in book.get("tasks", []):
				if String(t["id"]) == "invest":
					asks += 1
	_check(not game._can_invest() and asks == 0 and game.weekly["tasks"].size() == 3, "pc: no Invest goal before the PC (60 days, weeks and months made)")
	game.cash = 1.0e6
	# A new player's pages open without a PC, and again with a download running.
	for ti in 5:
		main.show_page(ti)
		await process_frame
	_check(true, "pc: every tab opens on a new game with no PC")
	# Buying the PC: the price shown is the price paid.
	game.cash = game.pc_price() - 1.0
	_check(not game.can_buy_pc() and not game.buy_pc(), "pc: can't buy the PC a pound short")
	game.cash = 1.0e6
	var pp: float = game.pc_price()
	_check(game.buy_pc() and game.pc_owned() and absf(1.0e6 - pp - game.cash) < 0.01, "pc: buying the PC pays exactly its price (%s)" % game.money_short(pp))
	_check(not game.buy_pc(), "pc: one PC only")
	_check(game.app_installed("installer") and game.app_installed("computer") and game.app_installed("bin") and not game.app_installed("stocks"), "pc: App Installer, My Computer and Bin come built in")
	_check(game.trade_block_reason("share") == "Needs the Stocks app" and game.trade_block_reason("coin") == "Needs Coin Wallet", "pc: shares need the Stocks app, coins need Coin Wallet")
	_check(game.app_block_reason("miner") == "Needs Coin Wallet first" and game.app_block_reason("watch") == "Coming soon" and game.app_block_reason("stocks") == ""
		and game.app_block_reason("camera") == "" and game.app_block_reason("editor") == "Needs Camera first" and game.app_block_reason("tube") == "Needs Video Editor first",
		"pc: Crypto Miner needs Coin Wallet first; Video Editor needs Camera, VidTube the Editor; Market Watch is coming soon")
	_check(not game.stake("BTC", 1.0) and game.convert_coin("BTC", "ETH", 1.0) == 0.0, "pc: no locks or swaps without Coin Wallet")
	# Download time from size and internet speed, at every level.
	var times_ok := true
	for i in Data.NET_LEVELS.size():
		game.pc["net"] = i
		var want: float = float(Data.pc_app("stocks")["size_mb"]) * 8.0 / float(Data.NET_LEVELS[i]["mbps"])
		times_ok = times_ok and absf(game.app_install_secs("stocks") - want) < 1e-6 and game.net_mbps() == float(Data.NET_LEVELS[i]["mbps"])
	_check(times_ok, "pc: download time = size x 8 / Mbps at each internet level")
	game.pc["net"] = 0
	_check(game.app_install_secs("stocks") > 300.0 and game.app_install_secs("miner") > 600.0, "pc: Dial-up is slow (Stocks %.0f s)" % game.app_install_secs("stocks"))
	# Buy Stocks on Dial-up: pays its price, downloads on paid time.
	var ap: float = game.app_price("stocks")
	var c0: float = game.cash
	var secs: float = game.app_install_secs("stocks")
	var got_sig := [""]
	var on_sig := func(id): got_sig[0] = id
	game.app_installed_sig.connect(on_sig)
	_check(game.buy_app("stocks") and absf(c0 - ap - game.cash) < 0.01 and game.app_installing("stocks") == 0.0 and not game.app_installed("stocks"), "pc: an app pays its price and starts downloading (%s)" % game.money_short(ap))
	_check(game.app_block_reason("stocks") == "Installing" and not game.buy_app("stocks"), "pc: one download per app")
	game.sim_time += 3.0 * 86400.0   # a clock set forward moves no download
	_check(game.app_installing("stocks") == 0.0, "pc: a clock set forward doesn't move a download")
	game.advance(secs * 0.5)
	_check(absf(game.app_installing("stocks") - 0.5) < 0.01 and absf(game.app_install_left_s("stocks") - secs * 0.5) < 1.0, "pc: half the time, half downloaded (%.2f)" % game.app_installing("stocks"))
	# A backup made now and restored after it finishes: back to half, never twice.
	var code: String = game.backup_code()
	var cash_code: float = game.cash
	game.advance(secs * 0.5 + 1.0)
	_check(game.app_installed("stocks") and game.app_installing("stocks") < 0.0 and got_sig[0] == "stocks", "pc: the download finishes on time and says so")
	_check(game.buy_asset("share", "NRV", 1000.0), "pc: with Stocks installed shares can be bought")
	_check(game.restore_code(code) and not game.app_installed("stocks") and absf(game.app_installing("stocks") - 0.5) < 0.02 and absf(game.cash - cash_code) < 0.01, "pc: a restored backup comes back half downloaded, nothing given twice")
	game.app_installed_sig.disconnect(on_sig)
	for ti in 5:
		main.show_page(ti)
		await process_frame
	_check(true, "pc: every tab opens while an app downloads")
	# Time away: a download moves by the away cap at most.
	var cap_s: float = game.offline_cap_h() * 3600.0
	var big_mb: float = game.net_mbps() / 8.0 * cap_s * 2.0
	game.pc["installs"] = [{"id": "speed", "mb": big_mb, "left": big_mb}]
	game.apply_offline(7.0 * 86400.0)
	_check(absf(game.app_installing("speed") - 0.5) < 0.01, "pc: a week away downloads for the away cap only (%.2f)" % game.app_installing("speed"))
	game.pc["installs"] = []
	game.pc["net"] = Data.NET_LEVELS.size() - 1
	c0 = game.cash
	_check(game.buy_app("notes") and game.app_installed("notes") and game.cash == c0, "pc: Notepad is free and a tiny download is instant on Gigabit")
	# Internet levels need Speed Test; the price shown is paid.
	game.pc["net"] = 0
	_check(game.net_block_reason() == "Needs the Speed Test app" and not game.buy_net(), "pc: a faster line needs the Speed Test app")
	game._pc_grant(["speed"])
	var np: float = game.net_price()
	c0 = game.cash
	_check(game.buy_net() and game.net_level() == 1 and absf(c0 - np - game.cash) < 0.01, "pc: Broadband pays its price (%s)" % game.money_short(np))
	# Parts: the price and gain shown are the price paid and the gain made.
	_check(game.part_block_reason("gpu") == "Needs the Crypto Miner app" and not game.buy_part("gpu"), "pc: graphics cards mine only with Crypto Miner")
	game._pc_grant(["wallet", "miner"])
	game.set_mine_target("BTC")
	game.cash = 1.0e9
	var parts_ok := true
	var why := ""
	for pid in ["gpu", "cpu", "psu"]:   # under the £2K mining floor of a game with no companies, so nothing is capped
		var price: float = game.part_price(pid)
		var gain: float = game.part_gain(pid)
		var text: String = game.part_gain_text(pid)
		var m0: float = game.mining_value_per_hour()
		var cb: float = game.cash
		var lv: int = game.part_level(pid)
		var bought: bool = game.buy_part(pid)
		var paid: float = cb - game.cash
		var real: float = game.mining_value_per_hour() - m0
		if not bought or absf(paid - price) > 0.01 or absf(real - gain) > 0.01 or game.part_level(pid) != lv + 1 or not text.contains(game.money_short(gain)):
			parts_ok = false
			why += "%s: paid %.2f of %.2f, gain %.2f of %.2f, %s; " % [pid, paid, price, real, gain, text]
	_check(parts_ok, "pc: each part costs what it shows and adds what it says %s" % why)
	_check(game.part_level("gpu") == game.rigs_total() and game.part_level("cpu") == game.miner_up_level("speed"), "pc: graphics cards are the miners, the processor is Faster chips")
	_check(game.part_block_reason("cool") == "Opens at 10 graphics cards" and game.part_block_reason("ram") == "Needs the Video Editor app" and game.part_block_reason("cam") == "Needs the Camera app"
		and game.part_gain_text("cam") == "A 60 score records at 62 (now 60)", "pc: cooling opens at 10 cards; video parts need their apps (%s)" % game.part_gain_text("cam"))
	var gross: float = game.mine_gross_h()
	_check(not game.mining_capped() and absf(game.mine_power_cost_h() - gross * Data.POWER_SHARE[1]) < 0.01 and absf(game.mining_value_per_hour() - gross * (1.0 - Data.POWER_SHARE[1])) < 0.01, "pc: power comes straight off mining (%.0f%%)" % (Data.POWER_SHARE[1] * 100.0))
	_check(game.mine_hashrate() > 0.0 and game.mine_net_h() == game.mining_value_per_hour(), "pc: a hash rate is shown; without Auto-sell the net is the mining value")
	# 1.8: power is small (5% at the base power supply) and each power supply
	# level lifts the mining cap, the number My Computer's line shows.
	var cap_pts := int(round(Data.PSU_CAP_STEP * 100.0))
	_check(Data.POWER_SHARE[0] <= 0.05 and absf(game.mine_cap() - (Data.MINE_CAP + Data.PSU_CAP_STEP * game.part_level("psu"))) < 1e-9
		and (game.part_gain_text("psu").contains("cap +%d points" % cap_pts) if cap_pts > 0 else not game.part_gain_text("psu").contains("cap +"))
		and game.part_gain_text("psu").contains("power %d%%" % int(round(Data.POWER_SHARE[2] * 100.0))),
		"pc: power is 5%% at most, the power supply's line names the power share paid and any cap lift (%d points) (%s)" % [cap_pts, game.part_gain_text("psu")])
	# V8: Smart spend (crypto on) buys graphics cards when they pay back in cash (Auto-sell), through buy_part.
	var n_g: int = game.rigs_total()
	game.mine_autosell = false
	var sm_no: Array = game.spend_smart(1.0, {"set": true, "biz": false, "shares": false, "crypto": true, "bank": false, "prop": false, "frac": 1.0})
	_check(game.rigs_total() == n_g and not sm_no.any(func(x): return String(x["kind"]) == "pc"), "pc: without Auto-sell Smart spend buys no graphics cards (mined coins aren't cash)")
	game.mine_autosell = true
	var sm_ok: Array = game.spend_smart(1.0, {"set": true, "biz": false, "shares": false, "crypto": true, "bank": false, "prop": false, "frac": 1.0})
	var sm_pc: bool = sm_ok.any(func(x): return String(x["kind"]) == "pc")
	_check(game.rigs_total() > n_g and sm_pc and game.smart_summary(sm_ok).contains("PC parts"), "pc: Smart spend buys graphics cards (%d to %d: %s)" % [n_g, game.rigs_total(), game.smart_summary(sm_ok)])
	game.mine_autosell = false
	# D7: at the cap a processor or power supply adds nothing, so it isn't sold.
	var keep_cap: Dictionary = game.miners.duplicate()
	game.miners["n"] = 15
	game.miners["hash"] = 1.0e12
	game.recalc()
	_check(game.mining_capped() and game.part_block_reason("cpu") == "Adds nothing at the cap" and game.part_block_reason("psu") == "Adds nothing at the cap" and not game.buy_part("psu"),
		"pc: at the mining cap the processor and power supply say they add nothing (%s)" % game.part_block_reason("cpu"))
	game.miners["n"] = 5
	game.recalc()
	_check(game.part_gain_text("gpu").begins_with("At the cap · cooling opens at 5 more cards") and game.part_block_reason("gpu") == "", "pc: under 10 cards at the cap a card still sells and says it opens cooling (%s)" % game.part_gain_text("gpu"))
	# 1.12.x: the processor costs its set price, whatever mining makes.
	game.miners["n"] = 1
	game.miners["hash"] = Data.RIG_BASE
	game.miners["speed"] = 0
	game.recalc()
	_check(game.part_price("cpu") == float(Data.MINER_UPS["speed"]["prices"][0]), "pc: the processor costs its set price (%s)" % game.money_short(game.part_price("cpu")))
	# M2 (1.7 round 2): the coin you mine moves neither the processor's and
	# power supply's prices nor "Adds nothing at the cap" (a switch to a
	# coin slowed by news was half price, and lifted the cap for a moment).
	var keep_target: String = game.mine_target
	var keep_eff: Dictionary = game.mine_eff.duplicate()
	game.miners["n"] = 15
	game.miners["hash"] = 1.0e12   # far over the cap: priced from mining itself
	game.mine_eff = {}
	game.set_mine_target("ETH")
	game.recalc()
	var p_cpu: float = game.part_price("cpu")
	var p_psu: float = game.part_price("psu")
	game.mine_eff = {"SOL": 0.5}
	game.set_mine_target("SOL")
	game.recalc()
	_check(p_cpu == float(Data.MINER_UPS["speed"]["prices"][game.miner_up_level("speed")]) and absf(game.part_price("cpu") - p_cpu) < 1e-6 * p_cpu and absf(game.part_price("psu") - p_psu) < 1e-6 * p_psu,
		"pc: a coin slowed by news costs the processor and power supply the same (%s and %s)" % [game.money_short(p_cpu), game.money_short(p_psu)])
	game.mine_eff = {}
	game.set_mine_target("BTC")
	game.market["halve"]["t"] = 0.0   # just after a halving: Bitcoin mines at x0.7
	game.recalc()
	_check(absf(game.part_price("cpu") - p_cpu) < 1e-6 * p_cpu and absf(game.btc_mine_mult() - Data.HALVING_LOW) < 1e-9, "pc: Bitcoin just after a halving costs the processor the same")
	# Just over the cap at normal speed, under it on the slow coin.
	game.set_mine_target("ETH")
	game.recalc()
	game.miners["hash"] = 1.0e12 * 1.4 * game._mine_cap_value() / maxf(1.0, game._mine_boosted())
	game.recalc()
	var capped_eth: bool = game.mining_capped()
	game.mine_eff = {"SOL": 0.5}
	game.set_mine_target("SOL")
	game.recalc()
	_check(capped_eth and not game.mining_capped() and game.part_block_reason("psu") == "Adds nothing at the cap" and (game.app_installed("editor") or game.part_block_reason("cpu") == "Adds nothing at the cap") and not game.buy_part("psu"),
		"pc: switching to a slow coin doesn't open parts that add nothing at the cap (%s)" % game.part_block_reason("psu"))
	game.mine_eff = keep_eff
	game.set_mine_target(keep_target)
	game.miners = keep_cap
	game.recalc()
	# Heat: cards past the cooling's room are refused ("Too hot").
	var keep_m: Dictionary = game.miners.duplicate()
	game.miners["n"] = 21
	_check(not game.pc_hot() and game.part_block_reason("gpu") == "Too hot. Better cooling first." and game.pc_heat() > 0.8, "pc: a 22nd card without cooling would be too hot (heat %.2f)" % game.pc_heat())
	game.miners["cool"] = 1
	_check(not game.part_block_reason("gpu").begins_with("Too hot"), "pc: cooling makes room for more cards")
	var rooms_ok: bool = game.cards_room(0) == 21 and game.cards_room(1) == 36 and game.cards_room(2) == Data.RIG_MAX
	for cl in 2:
		game.miners["cool"] = cl
		game.miners["n"] = game.cards_room(cl) - 1
		rooms_ok = rooms_ok and not game.part_block_reason("gpu").begins_with("Too hot")
		game.miners["n"] = game.cards_room(cl)
		rooms_ok = rooms_ok and game.part_block_reason("gpu").begins_with("Too hot")
	game.miners["n"] = 12
	game.miners["cool"] = 0
	rooms_ok = rooms_ok and game.part_gain_text("cool").contains("room for %d cards" % game.cards_room(1))
	_check(rooms_ok, "pc: the cards cooling has room for (%d, %d, %d) are the last cards a buy accepts, as shown" % [game.cards_room(0), game.cards_room(1), game.cards_room(2)])
	game.miners["n"] = 30
	game.miners["cool"] = 0
	var cold: float = game.mine_gross_h()
	_check(game.pc_hot() and absf(cold / (game._mine_raw_value() * (1.0 + game.rb("mine"))) - (1.0 - Data.HOT_SLOW)) < 0.001, "pc: a hot PC mines %d%% slower" % int(Data.HOT_SLOW * 100.0))
	game.miners = keep_m
	game.recalc()
	# Auto-sell: mined coins go straight to cash at the sale spread.
	var q0: float = game.holding(game.coins, "BTC")
	var want_q: float = game.mine_per_hour("BTC")
	game.advance(3600.0)
	var mined: float = game.holding(game.coins, "BTC") - q0
	_check(mined > 0.0 and absf(mined - want_q) < want_q * 0.001, "pc: without Auto-sell an hour mines the coins shown (%.6f of %.6f BTC)" % [mined, want_q])
	game.set_mine_autosell(true)
	q0 = game.holding(game.coins, "BTC")
	c0 = game.cash
	var net_h: float = game.mine_net_h()
	var inc_h: float = game.income_per_hour
	_check(absf(net_h - game.mining_value_per_hour() * (1.0 - Data.SELL_SPREAD)) < 0.01, "pc: Auto-sell's net is after the sale spread")   # same moment: prices move with time
	game.advance(3600.0)
	_check(game.holding(game.coins, "BTC") == q0 and absf(game.cash - c0 - net_h - inc_h) < maxf(1.0, net_h * 0.01), "pc: Auto-sell pays the shown net into cash, no coins (%s an hour)" % game.money_short(net_h))
	game.apply_offline(2.0 * 3600.0)
	var ap2: Dictionary = game.away_parts
	_check(float(ap2.get("mined_sold", 0.0)) > 0.0 and absf(float(ap2["mined_sold"]) - float(ap2["mined"]) * (1.0 - Data.SELL_SPREAD)) < maxf(1.0, float(ap2["mined"]) * 0.001), "pc: away with Auto-sell, the card's mined part says how much is already in the cash (%s of %s)" % [game.money_short(float(ap2.get("mined_sold", 0.0))), game.money_short(float(ap2.get("mined", 0.0)))])
	# Owner (1.11.11): with Auto deposit on, Auto-sell's money goes to the
	# bank like every other earning; off, to cash. The Miner's line says which.
	var keep_ad: bool = game.auto_deposit
	game.set_auto_deposit(true)
	var bank_free: bool = game.banking()
	c0 = game.cash
	var sv0: float = game.savings()
	var sold0: float = float(game.counters.get("mined_sold", 0.0))
	game._mine_pay("BTC", 0.01)
	var sold_b: float = float(game.counters.get("mined_sold", 0.0)) - sold0
	_check(bank_free and sold_b > 0.0 and game.cash == c0 and absf(game.savings() - sv0 - sold_b) < 0.01, "pc: Auto-sell with Auto deposit on pays the bank, not cash (%s)" % game.money_short(sold_b))
	_check(PcMiner.autosell_text(2).contains("the bank"), "pc: Auto-sell's line says the bank while Auto deposit takes earnings")
	game.set_auto_deposit(false)
	c0 = game.cash
	sv0 = game.savings()
	sold0 = float(game.counters.get("mined_sold", 0.0))
	game._mine_pay("BTC", 0.01)
	var sold_c: float = float(game.counters.get("mined_sold", 0.0)) - sold0
	_check(sold_c > 0.0 and absf(game.cash - c0 - sold_c) < 0.01 and game.savings() == sv0, "pc: Auto-sell with Auto deposit off pays cash, not the bank")
	_check(PcMiner.autosell_text(2).contains("cash"), "pc: Auto-sell's line says cash while Auto deposit is off")
	game.set_auto_deposit(keep_ad)
	# Rebirth: the PC goes; buying it again is cheap and quick.
	game.cash = 3.0e10
	game.recalc()
	_check(game.do_rebirth() > 0 and not game.pc_owned() and game.pc.get("apps", {}).is_empty() and game.rigs_total() == 0 and game.net_level() == 0, "pc: a rebirth resets the PC, apps, parts and internet")
	_check(game.mine_autosell, "pc: Auto-sell is a setting a rebirth keeps")
	_check(game.pc_price() == Data.PC_REBIRTH_PRICE, "pc: after a rebirth the PC costs %s" % game.money_short(Data.PC_REBIRTH_PRICE))
	var slow := 0.0
	for a in Data.PC_APPS:
		if int(a["step"]) == 1 and not bool(a["builtin"]):
			slow = maxf(slow, game.app_install_secs(String(a["id"])))
	_check(slow < 60.0, "pc: after a rebirth every step-1 app downloads in under a minute on Dial-up (%.0f s)" % slow)
	_check("pc" in game.REBIRTH_RESET and "mine_autosell" in game.REBIRTH_KEEP, "pc: the PC is in the rebirth reset list, Auto-sell in the keep list")
	game.sim_time = -1.0
	_new_game(game, true)


func _pc_old_saves(game) -> void:
	## 1.7 (owner): a 1.6 save with miners, shares, coins and locks loads with
	## its holdings unchanged, the PC free with Stocks, Coin Wallet and Crypto
	## Miner, and every pound spent on miners and miner upgrades back in cash,
	## once (a reload or a restored old backup code never refunds twice).
	game.restore_guard = false
	game.sim_time = 1.8e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO   # 1.8.1: the pace curve flat (its own checks set it)
	var d: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	d["version"] = 27
	d.erase("pc")
	d.erase("mine_autosell")
	var n := 12
	var hash_paid := 0.0
	for i in n:
		hash_paid += Data.RIG_BASE * pow(Data.RIG_GROWTH, i)
	d["miners"] = {"n": n, "hash": hash_paid, "speed": 2, "cool": 1}
	d["mine_target"] = "BTC"
	d["mine_eff"] = {}
	d["cash"] = 5000.0
	d["shares"] = {"NRV": {"qty": 10.0, "cost": 1000.0, "held": 3600.0}}
	d["coins"] = {"BTC": {"qty": 0.5, "cost": 20000.0}, "SOL": {"qty": 3.0, "cost": 300.0, "staked": 2.0, "stake_until": 1.8e9 + 3600.0}}
	d["saved_at"] = 1.8e9   # no time away, so nothing is mined or locked meanwhile
	var old_json := JSON.stringify(d)
	# Expected refund, from the price formulas: each miner at RIG_BASE x
	# RIG_GROWTH^i (the cash the save records), and each upgrade level at its
	# floor or OLD_UP_REFUND (30%) of today's price, whichever is more (today's
	# full price would pay back 3 to 4 times what was spent).
	game.miners = (d["miners"] as Dictionary).duplicate()
	game.recalc()
	var want := hash_paid
	var floors := hash_paid
	for kind in ["speed", "cool"]:
		var u: Dictionary = Data.MINER_UPS[kind]
		var base: float = game._mine_raw_value() if kind == "speed" else float(game._income_parts.get("biz", 0.0))
		var today := maxf(float(u["min"]), base * float(u["hours"]))
		for k in (2 if kind == "speed" else 1):
			var g := pow(float(u["growth"]), k)
			want += maxf(float(u["min"]) * g, game.OLD_UP_REFUND * today * g)
			floors += float(u["min"]) * g
	game.miners = {"n": 0, "hash": 0.0}
	game.recalc()
	_put(game.SAVE_PATH, old_json)
	game.load_game()
	var got: float = game.pc_refund()
	_check(absf(floors - hash_paid - 240000.0) < 0.01 and got >= floors - 0.01, "old save: upgrades refund at least their floors (£50K + £90K + £100K)")
	want = got
	_check(absf(game.cash - 5000.0 - want) < 0.01 and want > hash_paid, "old save: miners and upgrades refunded, about what was paid, %s (got %s)" % [game.money_short(want), game.money_short(game.cash - 5000.0)])
	_check(game.pc_owned() and game.app_installed("stocks") and game.app_installed("wallet") and game.app_installed("miner"), "old save: the PC with Stocks, Coin Wallet and Crypto Miner, free")
	_check(game.rigs_total() == 0 and game.miner_up_level("speed") == 0 and game.miner_up_level("cool") == 0 and game.mining_value_per_hour() == 0.0 and game.mine_target == "BTC", "old save: mining starts again from no parts (the coin choice stays)")
	_check(game.holding(game.shares, "NRV") == 10.0 and game.holding(game.coins, "BTC") == 0.5 and game.holding(game.coins, "SOL") == 3.0 and game.staked("SOL") == 2.0 and game.stake_left("SOL") > 0.0, "old save: shares, coins and locks unchanged")
	game.save_game()
	game.load_game()
	_check(absf(game.cash - 5000.0 - want) < 0.01, "old save: a reload never refunds again")
	game.pc_refund_seen()
	_check(game.pc_refund() == 0.0, "old save: the refund note shows once")
	var new_code: String = game.backup_code()
	_check(game.restore_code(_code_of(old_json)) and absf(game.cash - 5000.0 - want) < 0.01 and game.app_installed("miner"), "old save: a backup code from before the update refunds once on restore, not twice")
	_check(game.restore_code(new_code) and absf(game.cash - 5000.0 - want) < 0.01 and game.pc_refund() == 0.0, "old save: a code from after the update refunds nothing")
	# Shares only: the PC with Stocks, nothing refunded.
	var d2: Dictionary = JSON.parse_string(old_json)
	d2["miners"] = {"n": 0, "hash": 0.0}
	d2["coins"] = {}
	_put(game.SAVE_PATH, JSON.stringify(d2))
	game.load_game()
	_check(game.pc_owned() and game.app_installed("stocks") and not game.app_installed("wallet") and not game.app_installed("miner") and game.cash == 5000.0 and game.pc_refund() == 0.0, "old save: shares only gets the PC with Stocks, no refund")
	# Nothing to move: no PC.
	d2["shares"] = {}
	_put(game.SAVE_PATH, JSON.stringify(d2))
	game.load_game()
	_check(not game.pc_owned(), "old save: no shares, coins or miners, no free PC")
	game.sim_time = -1.0
	_new_game(game, true)


func _pip19(game, main) -> void:
	## 1.9 Part B: Pip, the Bot Trader's own PC app. Free, needs Stocks, not
	## counted for the apps medals; it opens; its moods, lines, looks and
	## away report come from Game; its bubbles can be turned off (saved);
	## an old save with Stocks gets it; opening it never moves money.
	game.restore_guard = false
	game.sim_time = 1.9e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO
	game.recalc()
	game.cash = 1.0e9
	game._pc_grant(["wallet"])
	var a: Dictionary = Data.pc_app("pip")
	_check(not a.is_empty() and game.app_price("pip") == 0.0 and String(a["needs"]) == "stocks" and game.app_block_reason("pip") == "Needs Stocks first", "pip: a free app that needs Stocks first (%s)" % game.app_block_reason("pip"))
	game._pc_grant(["stocks"])
	var apps0: int = game.apps_installed_count()
	_check(game.buy_app("pip") and game.cash == 1.0e9, "pip: App Installer adds it, free")
	game._tick_installs(1.0e6)
	_check(game.app_installed("pip") and game.apps_installed_count() == apps0, "pip: installed, and not counted for the apps medals (%d)" % game.apps_installed_count())
	# Moods, from Game alone.
	_check(PcPip.mood() == "sleepy", "pip mood: no bot is sleepy")
	game.buy_bot()
	_check(PcPip.mood() == "sleepy" and PcPip.looks().is_empty(), "pip mood: a bot with no cash in is sleepy, and has no looks yet")
	game.bot_deposit(game.bot_cap())
	_check(PcPip.mood() == "thinking", "pip mood: just traded is thinking (%s)" % PcPip.mood())
	for it in game.bot_trades():
		it["t"] = game.now() - 3600.0
	game.bot["day_v"] = game.bot_value()
	_check(PcPip.mood() == "idle", "pip mood: a flat day is idle (%s)" % PcPip.mood())
	game.bot["day_v"] = game.bot_value() / 1.01
	_check(PcPip.mood() == "happy", "pip mood: a day up is happy")
	game.bot["day_v"] = game.bot_value() / 0.97
	_check(PcPip.mood() == "oops", "pip mood: a day down 3% is oops")
	game.bot["day_v"] = game.bot_value()
	game.bot["paused"] = true
	_check(PcPip.mood() == "oops", "pip mood: the safety net's pause is oops")
	game.bot["paused"] = false
	var words_ok := true
	for m in Data.PIP_MOODS.keys():
		words_ok = words_ok and PcPip.mood_word(String(m)) != ""
	_check(words_ok and Data.PIP_MOODS.size() == 5, "pip: five moods, each with a word")
	# Lines: 3 to 6 words, a few for each moment, varied, humble on a loss.
	var bad: Array = []
	for mo in Data.PIP_LINES.keys():
		var seen := {}
		for k in 40:
			var t: String = PcPip.pip_line(String(mo), k, "12")
			seen[t] = true
			var n := t.split(" ", false).size()
			if n < 3 or n > 6 or t.contains("%"):
				bad.append(t)
		if seen.size() < 2:
			bad.append("one line for " + String(mo))
	_check(bad.is_empty(), "pip lines: 3 to 6 words, varied for every moment %s" % str(bad))
	_check(PcPip.pip_line("oops", 3).length() > 0 and PcPip.trade_moment({"text": "Safety net: sold everything"})[0] == "oops"
		and PcPip.trade_moment({"buy": true, "qty": 12.0})[0] == "buy", "pip: a sale by the safety net is an oops, a buy is a buy")
	# Looks: from the upgrades, one hat at a time.
	game.bot["ups"]["net"] = 1
	game.bot["tier"] = 3
	var lk: Array = PcPip.looks()
	_check(lk.has("tophat") and not lk.has("cap") and lk.has("scarf") and not lk.has("monocle") and PcPip.next_look() == "Crown with the Quant bot",
		"pip looks: the best hat and the scarf from the upgrades %s, next %s" % [str(lk), PcPip.next_look()])
	game.bot["ups"]["net"] = 0
	game.bot["tier"] = 1
	# A new best: said at most once a trading day, and only for a clear step.
	var dep0: float = float(game.bot["dep"])
	game.bot["dep"] = dep0 - game.bot_value() * 0.05   # some profit to be proud of
	game.pip_seen()
	game.pip["best"] = game.bot_profit() - game.bot_value() * 0.001
	_check(not game.pip_new_best(), "pip best: a tiny step past the best says nothing")
	game.pip["best"] = game.bot_profit() - game.bot_value() * 0.01
	var nb1: bool = game.pip_new_best()
	game.pip["best"] = game.bot_profit() - game.bot_value() * 0.01
	var nb2: bool = game.pip_new_best()
	game.bot["day"] = int(game.bot["day"]) + 1
	game.pip["best"] = game.bot_profit() - game.bot_value() * 0.01
	var nb3: bool = game.pip_new_best()
	game.bot["day"] = int(game.bot["day"]) - 1
	game.bot["dep"] = dep0
	_check(nb1 and not nb2 and nb3, "pip best: once a trading day (%s %s %s)" % [nb1, nb2, nb3])
	# Away report: profit only (a deposit never reads as a gain).
	game.pip_seen()
	_check(game.pip_away().is_empty(), "pip away: just seen, nothing to report")
	game.pip["seen_t"] = game.now() - 3600.0
	game.pip["seen_p"] = game.bot_profit() - 2.1e6
	var aw: Dictionary = game.pip_away()
	_check(absf(float(aw.get("profit", 0.0)) - 2.1e6) < 1.0 and PcPip.away_text(aw) == "+£2.1M while you were away", "pip away: %s" % PcPip.away_text(aw))
	# Opening Pip moves no money, and shows today's number in green or grey.
	var cash0: float = game.cash
	var bal0: float = game.bot_value()
	main.set("_last_push_ms", -100000)
	main.open_pc("pip")
	await create_timer(0.8).timeout
	var pg = main._stack.back() if not main._stack.is_empty() else null
	var pip = pg.app if pg is PcAppPage else null
	_check(pip is PcPip and pip.face != null and pip._today_l.visible, "pip: My PC opens Pip with its face and today's number")
	if pip is PcPip:
		pip.refresh_app()
		var col: Color = pip._today_l.get_theme_color("font_color")
		_check(col == UI.UP or col == UI.sub(), "pip: today is green or grey, never red")
		_check(pip._report_l.text.ends_with("while you were away"), "pip: the away line shows on opening (%s)" % pip._report_l.text)
		# Less motion: a still Pip.
		var rm: bool = game.reduce_motion
		game.reduce_motion = false
		pip.face.sync_motion()
		var moving: bool = pip.face.is_processing()
		game.reduce_motion = true
		pip.face.sync_motion()
		_check(moving and not pip.face.is_processing(), "pip: floats while shown, still with Less motion")
		game.reduce_motion = rm
		pip.face.sync_motion()
		game.set_pip_quiet(true)
		pip.said = ""
		pip.say("best", 7)
		_check(pip.said == "", "pip: with bubbles off Pip never speaks")
		game.set_pip_quiet(false)
		pip.say("best", 7)
		_check(pip.said != "", "pip: with bubbles on it speaks when something happened (%s)" % pip.said)
	_check(game.cash == cash0 and absf(game.bot_value() - bal0) < 0.01, "pip: opening Pip moves no money")
	main.pop()
	await create_timer(0.5).timeout
	# The setting is saved and comes back.
	game.set_pip_quiet(true)
	_put(game.SAVE_PATH, game.save_json())   # save_game() skips while the sim clock runs
	game.pip = game.pip_default()
	game.load_game()
	_check(game.pip_quiet(), "pip: bubbles off is saved")
	_check("pip" in game.REBIRTH_KEEP and not "pip" in game.REBIRTH_RESET, "pip: its setting is kept by a rebirth")
	var code: String = game.backup_code()
	game.set_pip_quiet(false)
	_check(game.restore_code(code) and game.pip_quiet(), "pip: a backup code carries the setting")
	# An old save (v37) with Stocks and money in the bot: Pip installed, the bot as it was.
	var d: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	d["version"] = 37
	d.erase("pip")
	(d["pc"]["apps"] as Dictionary).erase("pip")
	d["saved_at"] = game.now()
	var bot_dep := float(d["bot"]["dep"])
	var bot_hold: Array = (d["bot"]["hold"] as Dictionary).keys()
	var bv: float = game.bot_value()
	_put(game.SAVE_PATH, JSON.stringify(d))
	game.load_game()
	_check(game.app_installed("pip") and game.app_installed("stocks") and not game.pip_quiet() and absf(game.bot_value() - bv) < 0.01
		and game.bot_tier() == 1 and float(game.bot["dep"]) == bot_dep and (game.bot["hold"] as Dictionary).keys() == bot_hold,
		"pip: an old save with Stocks gets Pip, its bot unchanged (%s)" % game.money_short(game.bot_value()))
	(d["pc"]["apps"] as Dictionary).erase("stocks")
	_put(game.SAVE_PATH, JSON.stringify(d))
	game.load_game()
	_check(not game.app_installed("pip"), "pip: an old save without Stocks doesn't get Pip")
	game.sim_time = -1.0
	_new_game(game, true)


func _map_gone(game) -> void:
	## The town map is gone (v44): an old save or backup code that still
	## carries its "map" field loads, the field is dropped and nothing else
	## changes; the map's own leftover files are deleted at start.
	game.restore_guard = false
	game.sim_time = 1.8e9
	_new_game(game, true)
	game.cash = 123456.0
	game.open_business("shop", "Sam's Shop")
	game.recalc()
	_check(game.SAVE_VERSION >= 44 and not game.to_dict().has("map") and game.get("map") == null, "map gone: v44 on, and a save holds no map")
	# A v43 save with the map's field: _migrate drops it and changes nothing else.
	var base: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	base.erase("away_card")   # nor (v59) an away card
	base.erase("lf")   # 1.11 (v45): a v43 or v44 save holds no Landfall record
	for rk in ["rk", "rk_ready", "rk_wk"]:
		(base["casino"] as Dictionary).erase(rk)   # v46: nor rakeback
	var old: Dictionary = base.duplicate(true)
	old["version"] = 43
	old["map"] = {"seed": 4242, "mode": "made", "town": 2}
	var mg: Dictionary = game._migrate(old.duplicate(true))
	var want: Dictionary = base.duplicate(true)
	want["version"] = game.SAVE_VERSION
	want["lf"] = game.lf_default()   # v45: Landfall, never played
	want["away_card"] = {}   # v59: nothing waiting to be read
	if not (want["counters"] as Dictionary).has("cas_day"):
		want["counters"]["cas_day"] = []   # v47: the casino's day-by-day result, empty
	(want["casino"] as Dictionary).merge({"rk": 0.0, "rk_ready": 0.0, "rk_wk": -1.0})   # v48: no rakeback yet
	game._migrate_v50(want)   # v50: rebirth points rescaled
	var c55: Dictionary = want["casino"]   # v55: Casino nights counted
	var st55 := int(c55.get("night", 0))
	c55["night_n"] = 1 if st55 == 3 else 0
	if st55 == 3 and int((want["rebirth"] as Dictionary).get("count", 0)) == 0:
		c55["night"] = 0
	_check(int(mg["version"]) == game.SAVE_VERSION and not mg.has("map") and JSON.stringify(mg) == JSON.stringify(want), "map gone: a v43 save loses its map field and nothing else")
	_check(game.save_version_of(old) == 43, "map gone: a v43 save still reads as v43")
	var dmg: Dictionary = old.duplicate(true)
	dmg["version"] = "x"
	_check(game.save_version_of(dmg) == 43, "map gone: a damaged v43 save is still found to be v43 (%d)" % game.save_version_of(dmg))
	var nov: Dictionary = base.duplicate(true)
	nov.erase("version")
	_check(game.save_version_of(nov) == 44, "map gone: a v44 save with no version number is read as v44 (no map field) (%d)" % game.save_version_of(nov))
	var dmg32: Dictionary = {"map": {"seed": 1}, "market": {}}
	_check(game._version_floor(dmg32) == 32, "map gone: a damaged save with only the map's field is still at least v32")
	# Loading it: the same game, with no map.
	_put(game.SAVE_PATH, JSON.stringify(old))
	game.load_game()
	var after: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	_check(game.save_held == "" and not after.has("map") and game.cash == 123456.0 - float(Data.business("shop")["cost"]) and game.owns("shop") and String(game.biz["shop"]["name"]) == "Sam's Shop",
		"map gone: a v43 save with a map loads as it was, with no map")
	# A backup code from before (v43, with a map) restores.
	var cd: Dictionary = _decode(game.backup_code())
	_check(not cd.has("map"), "map gone: a new backup code holds no map")
	cd["version"] = 43
	cd["map"] = {"seed": 99, "mode": "real", "town": 1, "cell": [5, 6]}
	var cash0: float = game.cash
	game.cash = 1.0
	_check(game.restore_code(_code_of(JSON.stringify(cd))) and game.cash == cash0 and game.owns("shop") and not game.to_dict().has("map"), "map gone: a backup code with a map restores, without the map")
	# The map's own files (outside the save) are deleted once, quietly.
	var dir := "user://smoke_old_map"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in ["place.json", "index.json", "area_1_2.bin"]:
		_put(dir.path_join(f), "{}")
	_check("user://map" in game.old_map_dirs() and game.forget_map_files([dir]) == 1 and not DirAccess.dir_exists_absolute(dir), "map gone: the old map folder and its files are deleted")
	_check(game.forget_map_files([dir]) == 0, "map gone: with nothing left there is nothing to do")
	game.sim_time = -1.0
	_new_game(game, true)


func _c1(game, main) -> void:
	## C1 (1.9): one thing at a time. A new game opens the PC with the first
	## company, the Bank at £50K, Property at £5M and Goals (with the calendar
	## and the season) with the third company; the gates are in the Game
	## calls; the chip previews from a third of the way with words from Data;
	## a New line once; the rescue rule after 30 minutes of play with no buy;
	## open stays open through a rebirth; a save from before v39 opens all.
	game.restore_guard = false
	game.sim_time = 1.95e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO
	game.recalc()
	_check(not game.unlock_open("pc") and not game.unlock_open("bank") and not game.unlock_open("property") and not game.unlock_open("goals"),
		"c1: a new game has the PC, Bank, Property and Goals shut")
	game.cash = 1.0e6
	_check(not game.deposit(1000.0) and game.savings() == 0.0 and not game.take_loan(1000.0) and game.loan().is_empty() and not game.open_term(1, 1000.0) and game.terms_total() == 0.0,
		"c1: no deposit, loan or fixed term before the Bank opens")
	_check(game.loan_block_reason() == "Opens at %s net worth" % game.money_short(float(game.unlock_def("bank")["need"])) and game.term_block_reason() == game.loan_block_reason(),
		"c1: the Bank's buttons say when it opens (%s)" % game.loan_block_reason())
	game.set_auto_deposit(true)
	_check(not game.auto_deposit and not game.banking(), "c1: no Auto deposit before the Bank opens")
	_check(not game.buy_property(0) and game.props.is_empty() and game.cash == 1.0e6, "c1: no property before it opens")
	_check(not game.can_buy_pc() and not game.buy_pc() and not game.pc_owned(), "c1: no PC before the first company")
	var sm: Array = game._smart_other(INF, {"prop": true, "bank": true, "crypto": false, "shares": false, "reserve": 0.0})
	_check(sm.is_empty(), "c1: Spend smart offers no bank or property before they open (%d)" % sm.size())
	game.daily = {"day": game._today(), "tasks": [{"id": "taps", "text": "Tap 5 times", "goal": 5, "progress": 0, "done": false, "money": false}]}
	game._task_progress("taps", 10.0)
	var pts0 := float(game.season.get("pts", 0.0))
	game.season_add(50.0)
	_check(float(game.daily["tasks"][0]["progress"]) == 0.0 and game.rewards.is_empty() and float(game.season.get("pts", 0.0)) == pts0 and game._gifts_held() and game._goal_step().is_empty(),
		"c1: before Goals open, goals and the season don't count and the calendar's box waits")
	# The words come from Data.UNLOCKS, as paid.
	_check(game.unlock_need_text("bank") == game.money_short(float(game.unlock_def("bank")["need"])) and game.unlock_need_text("property") == game.money_short(float(game.unlock_def("property")["need"]))
		and game.unlock_need_text("goals") == "%d companies" % int(game.unlock_def("goals")["need"]), "c1: the chip's words are Data's numbers (%s, %s, %s)" % [game.unlock_need_text("bank"), game.unlock_need_text("property"), game.unlock_need_text("goals")])
	# Preview from about a third of the way.
	var need_b := float(game.unlock_def("bank")["need"])
	game.cash = need_b * 0.3
	_check(game.unlock_next().is_empty(), "c1: no chip under a third of the way")
	# Never a wall of locks: at most 3 shut things in preview at any size of game.
	var most := 0
	for firms in 4:
		for w in [0.0, 1.0e4, 2.0e4, 5.0e4, 2.0e6, 4.0e6, 1.0e8]:
			var near := 0
			for u in Data.UNLOCKS:
				var id := String(u["id"])
				if not game.unlock_open(id):
					var p: float = clampf(float(firms) / float(u["need"]), 0.0, 1.0) if String(u["kind"]) == "firms" else game.unlock_progress(id, w)
					if p >= Data.UNLOCK_PREVIEW and p < 1.0:   # at 1 it opens
						near += 1
			most = maxi(most, near)
	_check(most <= 3, "c1: never more than 3 shut things in preview (%d at most)" % most)
	game.cash = need_b * 0.4
	var nx: Dictionary = game.unlock_next()
	_check(String(nx.get("id", "")) == "bank" and absf(float(nx.get("progress", 0.0)) - 0.4) < 0.001, "c1: the chip shows the Bank at 40%% of the way (%s)" % str(nx))
	var earn = main._pages[0]
	main.show_page(0)
	game.ui["guide_done"] = true   # r8: a reset starts the guide again (it hides the chip and the Next row)
	earn._refresh()
	_check(earn._unl_box.visible and earn._unl_l.text == "Next: Bank at %s net worth" % game.money_short(need_b), "c1: Earn's chip says \"%s\"" % earn._unl_l.text)
	_check(earn._unl_box.mouse_filter == Control.MOUSE_FILTER_IGNORE and not earn._tasks.visible, "c1: the chip lets taps through to the tower; no Goals glyph yet")
	# The first company opens the PC; the Bank opens with net worth.
	game.cash = 1.0e4
	_check(game.open_business("shop", "Unlock Test") and game.unlock_open("pc") and game.can_buy_pc(), "c1: the first company opens the PC")
	game.cash = need_b + 1.0
	game.unlock_tick()
	_check(game.unlock_open("bank") and game.unlock_new() == "bank" and game.unlock_next().is_empty(), "c1: £50K net worth opens the Bank, New, and no chip beside it")
	earn._refresh()
	_check(earn._next.visible and earn._next_cap.text == "New" and earn._next_l.text == String(game.unlock_def("bank")["line"]) and earn._next_target == "unlock:bank",
		"c1: Earn's Next row says the Bank's line once (%s)" % earn._next_l.text)
	_check(game.deposit(100.0) and game.savings() == 100.0, "c1: once open, the Bank takes a deposit")
	game.unlock_line_ms = -100000
	game.unlock_play(Data.UNLOCK_NEW_S + 1.0)
	_check(game.unlock_new() == "bank", "c1: a New line that isn't on screen keeps its time (1.9 play test)")
	earn._note_new_shown()
	game.unlock_play(Data.UNLOCK_NEW_S + 1.0)
	_check(game.unlock_new() == "", "c1: an untapped New line counts as seen after its time on screen")
	# The rescue rule: 30 minutes of play with no buy opens the next one.
	game.unlocks["idle"] = 0.0
	game.unlock_play(Data.UNLOCK_RESCUE_S - 60.0)
	game.cash += 5000.0
	game.buy_unit("shop")
	game.unlock_play(120.0)
	_check(not game.unlock_open("goals") and not game.unlock_open("property"), "c1: a buy restarts the rescue clock")
	game.unlock_play(Data.UNLOCK_RESCUE_S)
	_check(game.unlock_open("goals") and not game.unlock_open("property") and game.unlock_new() == "goals", "c1: rescue: 30 min of play with no buy opens the next (Goals, the furthest along)")
	game.unlock_seen("goals")
	game.cash = 6.0e6
	game.unlock_tick()
	_check(game.unlock_open("property") and game.buy_property(0), "c1: £5M opens Property, and it buys")
	# Old saves keep everything; a damaged record never locks money away.
	var d: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	d["version"] = 38
	d.erase("unlocks")
	d["saved_at"] = game.now()
	_put(game.SAVE_PATH, JSON.stringify(d))
	game.unlocks = game.unlocks_default()
	game.load_game()
	var all_open := true
	for u in Data.UNLOCKS:
		all_open = all_open and bool(game.unlocks["open"].get(u["id"], false))
	_check(all_open and game.unlock_new() == "" and int(game.to_dict()["version"]) == game.SAVE_VERSION and game.load_notice == "", "c1: a v38 save opens everything, nothing New (%s)" % game.load_notice)
	d["version"] = game.SAVE_VERSION
	d["unlocks"] = {"open": {}, "seen": {}}
	_put(game.SAVE_PATH, JSON.stringify(d))
	game.load_game()
	_check(game.unlock_open("bank") and game.unlock_open("property") and game.unlock_open("pc"), "c1: money in the bank or a property keeps them open, whatever the record says")
	game.unlock_all()
	game._write_save(game.save_json())
	game.unlocks = game.unlocks_default()
	game.load_game()
	_check(game.unlock_open("goals") and game.unlock_new() == "" and game.load_notice == "", "c1: the record round-trips through a save, sound (%s)" % game.load_notice)
	# A rebirth keeps what is open, even opened by companies alone.
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO
	game.cash = 1.0e13
	for id in ["shop", "food", "taxi"]:
		game.open_business(id, "Test")
	game.cash = 1.0e13
	game.recalc()
	var c1_rb: bool = game.do_rebirth() > 0 and game.biz.size() == Data.REBIRTH_GIFT
	game.biz.clear()   # C2's gift opens three companies: take them away, Goals must stay open anyway
	_check("unlocks" in game.REBIRTH_KEEP and not "unlocks" in game.REBIRTH_RESET and c1_rb and game.unlock_open("goals") and game.unlock_open("bank") and game.unlock_open("pc") and game.unlock_open("property"),
		"c1: a rebirth keeps them open (Goals with no companies left)")
	# The robot counts play time as the game does.
	var gs := FileAccess.get_file_as_string("res://scripts/game_state.gd")
	var sim := FileAccess.get_file_as_string("res://tests/pacing_sim.gd")
	_check(gs.contains("unlock_play(play)") and sim.contains("g.unlock_play(active_s)") and sim.contains("g.unlock_open(\"property\")"),
		"c1: the robot counts play time and waits for Property as the game does")
	game.sim_time = -1.0
	_new_game(game, true)


func _nights(game) -> void:
	## 1.12.x: a casino taster in the first run: a night at each of
	## Data.NIGHT_NEEDS in turn, then never again; a rebirth ends them; a v54
	## save that had its night gets the next ones in its first run.
	game.restore_guard = false
	game.sim_time = 1.95e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO
	game.unlock_all()
	game.cash = 1.0e4
	game.open_business("shop", "Night Test")
	for i in Data.NIGHT_NEEDS.size():
		game.cash = float(Data.NIGHT_NEEDS[i]) * 0.9
		game.recalc()
		game.unlock_tick()
		_check(not game.night_offered() and game.night_n() == i, "nights: none before %s (night %d)" % [game.money_short(float(Data.NIGHT_NEEDS[i])), i + 1])
		game.cash = float(Data.NIGHT_NEEDS[i]) * 1.01
		game.recalc()
		game.unlock_tick()
		_check(game.night_offered() and game.night_start(), "nights: night %d at %s" % [i + 1, game.money_short(float(Data.NIGHT_NEEDS[i]))])
		var g0: float = game.night_given()
		game.casino["chips"] = g0 * 1.5
		var c0: float = game.cash
		var back: float = game.night_end()
		_check(is_equal_approx(back, g0 * 1.5) and is_equal_approx(game.cash, c0 + back), "nights: a small win is kept (%s from a %s pile)" % [game.money_short(back), game.money_short(g0)])
	_check(game.night_state() == 3 and game.night_n() == Data.NIGHT_NEEDS.size(), "nights: after %d nights, no more" % Data.NIGHT_NEEDS.size())
	game.cash = 1.0e15
	game.recalc()
	game.unlock_tick()
	_check(not game.night_offered(), "nights: not offered again")
	# A save from before: its one night counts as the first.
	var d: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	d["version"] = 54
	d["casino"]["night"] = 3
	d.erase("night_n")
	(d["casino"] as Dictionary).erase("night_n")
	var m: Dictionary = game._migrate(d)
	_check(int(m["casino"]["night_n"]) == 1 and int(m["casino"]["night"]) == 0 and int(m["version"]) >= 55, "nights: a v54 save that had its night gets the next ones (night_n 1)")
	d = JSON.parse_string(JSON.stringify(game.to_dict()))
	d["version"] = 54
	d["casino"]["night"] = 3
	(d["casino"] as Dictionary).erase("night_n")
	d["rebirth"]["count"] = 2
	m = game._migrate(d)
	_check(int(m["casino"]["night"]) == 3, "nights: a later run's v54 save stays done")
	game.casino["night"] = 0
	game.casino["night_n"] = 1
	game.rebirth["count"] = 1
	game.unlock_tick()
	_check(not game.night_offered(), "nights: never after a rebirth")
	game.rebirth["count"] = 0
	game.sim_time = -1.0


func _side_weight(game) -> void:
	## 1.12.x: side systems that matter. Tenants: each property pays
	## Data.PROP_LEASE of plain company income on top of its rent, shown in
	## the quote and the rent; improvements and days don't grow that part.
	_eco14_setup(game)
	game.demand_hold = true
	var plain: float = game._income_parts["plain"]
	_check(plain > 0.0 and is_equal_approx(game.prop_lease(), Data.PROP_LEASE * plain), "side: leases pay %.1f%% of plain company income a property" % (Data.PROP_LEASE * 100.0))
	var q: float = game.rent_quote(0)
	game.cash = 1.0e15
	game.buy_property(0)
	game.recalc()
	_check(absf(game.prop_rent(0) - q) <= q * 1e-9, "side: the rent shown before a buy is the rent paid (%s/h)" % game.money_short(q))
	var r0: float = game.rent_per_hour()
	_check(absf(game._income_parts["rent"] - r0) <= r0 * 1e-9 and r0 >= game.prop_lease(), "side: income counts the leases")
	game.buy_property(1)
	game.recalc()
	_check(absf(game.rent_per_hour() - game.prop_rent(0) - game.prop_rent(1)) < 1e-6 * game.rent_per_hour(), "side: each property pays its lease")
	var full: float = game.property_rent_full(0)
	var t: float = game.prop_lease()
	_check(full > game.prop_rent(0) and absf((full - t) - (game.prop_rent(0) - t) * (1.0 + Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS)) < full * 1e-9, "side: only the rent part grows with the days")
	# Landfall: a day's match pay and bonuses stop at Data.LF_DAY_CAP_H hours of reward income.
	game._pc_grant(["landfall"])
	game.sim_time = 2.0e9 + 3600.0
	var inc: float = game.lf_income()
	var total := 0.0
	var last := -1.0
	for k in 5:
		var df: String = ["normal", "hard", "easy", "hard", "hard"][k]   # bonuses near the cap too
		var lq: float = game.lf_quote(df, 1)
		var lb: float = game.lf_bonus_quote(df)
		game.lf_start(df)
		game.sim_time += 120.0
		var r: Dictionary = game.lf_finish(df, 1, false, 4)
		var got := float(r["pay"]) + float(r["bonus"])
		_check(bool(r["ok"]) and absf(float(r["pay"]) - lq) <= lq * 1e-9 + 1e-6 and absf(float(r["bonus"]) - lb) <= lb * 1e-9 + 1e-6, "side: Landfall match %d pays what it quoted (%s)" % [k + 1, game.money_short(got)])
		total += got
		last = got
	_check(total <= inc * Data.LF_DAY_CAP_H * 1.000001 and total >= inc * Data.LF_DAY_CAP_H * 0.999 and last == 0.0 and game.lf_quote("hard", 1) == 0.0, "side: a day of wins stops at %d h of income (%s)" % [int(Data.LF_DAY_CAP_H), game.money_short(total)])
	game.sim_time += 86400.0
	_check(game.lf_quote("hard", 1) > 0.0, "side: the next day pays again")
	game.demand_hold = false
	# Landfall: the quote is Data's minutes of reward income.
	_check(is_equal_approx(game.lf_quote("hard", 1), game.lf_income() * float(Data.LF_PAY_MIN["hard"][0]) / 60.0 * game.lf_share_next()), "side: Landfall Hard 1st pays %d minutes of income" % int(Data.LF_PAY_MIN["hard"][0]))


func _week_one(game) -> void:
	## 1.12.x: days 5, 6 and 7 played each bring a one-day event; all three
	## goals pay the shown reward once, through the claims; none after day 7.
	_eco14_setup(game)
	game.counters["days_played"] = 4.0
	game.week_tick()
	_check(game.week_event().is_empty(), "week one: nothing on day 4")
	for i in Data.WEEK_ONE.size():
		var ev0: Dictionary = Data.WEEK_ONE[i]
		game.counters["days_played"] = float(int(ev0["day"]))
		game.week_tick()
		var ev: Dictionary = game.week_event()
		_check(not ev.is_empty() and String(ev["name"]) == String(ev0["name"]) and not bool(ev["won"]) and game.week_have(0) == 0.0, "week one: day %d is %s" % [int(ev0["day"]), String(ev0["name"])])
		var shown: float = game.week_reward()
		var n0: int = game.rewards.size()
		for g in (ev0["goals"] as Array).size():
			var k := String(ev0["goals"][g][0])
			var need := float(ev0["goals"][g][1])
			match k:
				"taps":
					game.taps += int(need)
				"boosts":
					game.boosts_used += int(need)
				"rivals":
					game.cash += 1.0e15
					game.recalc()
				"goals":
					game.counters["goals_done"] = float(game.counters.get("goals_done", 0)) + need
				"props":
					game.cash += 1.0e15
					for pq in range(game.property_count()):
						if not game.prop_owned(pq):
							game.buy_property(pq)
							break
				_:
					game.counters[k] = float(game.counters.get(k, 0)) + need
			if g < 2:
				game.week_tick()
				_check(game.rewards.size() == n0, "week one: %s not paid with goal %d of 3" % [String(ev0["name"]), g + 1])
		shown = game.week_reward()   # the card's number at the moment the last goal is met (a property buy raises rent, so income)
		game.week_tick()
		var r: Dictionary = game.reward_for("week1:%d" % i)
		_check(not r.is_empty() and is_equal_approx(float(r["amount"]), shown) and bool(game.week_event()["won"]), "week one: all three pay the %s shown" % game.money_short(shown))
		game.week_tick()
		_check(game.rewards.size() == n0 + 1, "week one: paid once")
	game.counters["days_played"] = 8.0
	_check(game.week_event().is_empty(), "week one: nothing on day 8")
	# Event days from then on: three in every seven days played, no repeat for
	# three weeks, each paid once, less than week one's.
	var ed_days: Array = []
	var ed_names: Array = []
	for dp in range(8, 29):
		game.counters["days_played"] = float(dp)
		var e2: Dictionary = game.week_event()
		if not e2.is_empty():
			ed_days.append(dp)
			ed_names.append(String(e2["name"]))
	var ed_uniq := {}
	for nm in ed_names:
		ed_uniq[nm] = true
	_check(ed_days == [10, 12, 14, 17, 19, 21, 24, 26, 28] and ed_uniq.size() == Data.EVENT_DAYS.size(), "event days: days 10, 12, 14, then every week, all %d before one returns (%s)" % [Data.EVENT_DAYS.size(), str(ed_days)])
	var ed_words := true
	for e3 in Data.EVENT_DAYS:
		for gg in e3["goals"]:
			ed_words = ed_words and String(gg[0]) in ["taps", "suns", "boosts", "deals", "goals", "expansions"] and String(gg[2]).count("%s") == 1 and int(gg[1]) >= 1 and (String(gg[0]) != "suns" or int(gg[1]) <= Data.SUN_PER_DAY)
	_check(ed_words, "event days: goals a day can always hold")
	for dp in [10, 73]:   # the first, and one that has come round again
		game.counters["days_played"] = float(dp)
		game.week_tick()
		var e4: Dictionary = game.week_event()
		var n4: int = game.rewards.size()
		_check(not bool(e4["won"]) and game.week_have(0) == 0.0, "event days: day %d (%s) starts from nothing" % [dp, String(e4["name"])])
		for gg in e4["goals"]:
			match String(gg[0]):
				"taps":
					game.taps += int(gg[1])
				"boosts":
					game.boosts_used += int(gg[1])
				"goals":
					game.counters["goals_done"] = float(game.counters.get("goals_done", 0)) + float(gg[1])
				_:
					game.counters[String(gg[0])] = float(game.counters.get(String(gg[0]), 0)) + float(gg[1])
		var s4: float = game.week_reward()
		game.week_tick()
		game.week_tick()
		var r4: Dictionary = game.reward_for("evday:%d" % dp)
		_check(game.rewards.size() == n4 + 1 and is_equal_approx(float(r4.get("amount", 0.0)), s4) and is_equal_approx(s4, maxf(Data.DAILY_REWARD_MIN, game.reward_income() * Data.EVENT_DAY_REWARD_H)) and bool(game.week_event()["won"]), "event days: day %d pays the %s shown, once" % [dp, game.money_short(s4)])


func _c5(game, main) -> void:
	## C5 (1.9): the Casino night. Offered once, at the first £1B of a first
	## run; a free pile of about 10 minutes of income; the house's chips
	## can't be bought up or cashed by hand, and leaving pays back at most the
	## pile; once only, through a rebirth and a reload; an old save is
	## offered it once in its first run, a later run never.
	game.restore_guard = false
	game.sim_time = 1.95e9
	game.reset_game(true)
	game.counters["run_earned"] = Data.MID_TO
	game.unlock_all()
	game.cash = 1.0e4
	game.open_business("shop", "Night Test")
	game.cash = Data.NIGHT_NEED * 0.9
	game.recalc()
	game.unlock_tick()
	_check(game.night_state() == 0 and not game.night_offered() and not game.casino_open(), "c5: under %s there is no Casino night" % game.money_short(Data.NIGHT_NEED))
	game.cash = Data.NIGHT_NEED * 1.01
	game.recalc()
	game.unlock_tick()
	_check(game.night_offered() and game.night_state() == 1 and not game.casino_open() and not game.casino_full(), "c5: the first %s offers it, the casino still shut" % game.money_short(Data.NIGHT_NEED))
	game.unlock_tick()
	_check(game.night_state() == 1, "c5: the offer is made once")
	var earn = main._pages[0]
	main.show_page(0)
	game.ui["guide_done"] = true   # r8: a reset starts the guide again (it hides the chip and the Next row)
	game.rewards.clear()
	earn._refresh()
	_check(earn._next.visible and earn._next_cap.text == "New" and earn._next_l.text == Data.NIGHT_LINE and earn._next_target == "night", "c5: Earn's Next row offers it (%s)" % earn._next_l.text)
	var items = main.page(3)
	items.refresh()
	_check(items._casino_row.title_l.text == "Casino night" and items._casino_chev.visible and not items._casino_lock.visible, "c5: the Items row says Casino night, not locked")
	main._update_badges()
	_check((main._nav._badges[3] as Control).visible, "c5: the Items tab wears a dot")
	# The pile: about 10 minutes of income, as shown.
	var cash0: float = game.cash
	var want := floorf(game.wheel_hour() * Data.NIGHT_MIN / 60.0)
	_check(game.night_pile() == want and want >= 1.0, "c5: the pile is %d minutes of income (%s)" % [int(Data.NIGHT_MIN), game.money(want)])
	_check(game.night_start() and game.night_active() and game.chips() == want and game.night_given() == want and game.cash == cash0 and game.casino_open() and not game.casino_full(),
		"c5: taking it gives the pile as chips, no cash taken")
	_check(not game.night_start() and not game.night_offered(), "c5: a night in play can't be started again")
	# The house's chips: no wheel, no company, no buying or cashing by hand.
	_check(not game.wheel_ready() and not game.buy_chips(1000.0) and not game.cash_out(want) and game.chips() == want and game.cash == cash0, "c5: no wheel, no buying, no cashing out by hand")
	game.open_business(game.GAMING_ID, "Night Casino")
	_check(not game.biz.has(game.GAMING_ID) and not game.tables_open(), "c5: the Casino company and High tables stay shut")
	# Play: a win beyond the keep (1.12.x: x2 the pile) pays back no more than it.
	game.casino["night_n"] = Data.NIGHT_NEEDS.size() - 1   # this is the last night (_nights checks the others)
	var bet := minf(want, game.casino_max_bet())
	_check(game.casino_stake(bet) and absf(game.chips() - (want - bet)) < 0.01, "c5: the games take bets from the pile")
	game.casino["chips"] = want * 50.0
	var back: float = game.night_end()
	_check(back == want * Data.NIGHT_KEEP_X and absf(game.cash - (cash0 + want * Data.NIGHT_KEEP_X)) < 0.01 and game.chips() == 0.0 and game.night_state() == 3 and not game.casino_open(),
		"c5: leaving with 50x the pile pays back %dx the pile (%s)" % [int(Data.NIGHT_KEEP_X), game.money(back)])
	_check(not game.night_offered() and not game.night_start() and game.night_end() == 0.0, "c5: once only: no second start, no second payout")
	game.unlock_tick()
	_check(game.night_state() == 3 and not game.casino_open(), "c5: it is not offered again")
	var cash1: float = game.cash
	game.casino["chips"] = 5.0e6
	_check(not game.cash_out(5.0e6) and game.cash == cash1, "c5: leftover chips after the night can't be cashed out either")
	game.casino["chips"] = 0.0
	# A smaller leftover pays only what is left; chips gone ends it.
	game.casino["night"] = 1
	game.casino["night_given"] = 0.0
	_check(game.night_start(), "c5: (second run of the check) starts")
	# The house's chips stay out of your casino stats (r8).
	var cnt0 := JSON.stringify([game.counters.get("casino_bet", 0.0), game.counters.get("casino_won", 0.0), game.counters.get("casino_rounds", 0), game.counters.get("casino_best", 0.0), game.counters.get("cg", {}), game.counters.get("cas_day", [])])
	var gm0: String = game.casino_game
	var nc0: float = game.chips()
	game.casino_game = "plinko"
	_check(game.casino_stake(nc0 * 0.1) and game.casino_pay(nc0 * 0.3, true, nc0 * 0.1) > 0.0 and absf(game.chips() - nc0 * 1.2) < 0.01, "c5: a night's round still pays its chips")
	_check(JSON.stringify([game.counters.get("casino_bet", 0.0), game.counters.get("casino_won", 0.0), game.counters.get("casino_rounds", 0), game.counters.get("casino_best", 0.0), game.counters.get("cg", {}), game.counters.get("cas_day", [])]) == cnt0, "c5: and adds nothing to your casino stats")
	game.casino_game = gm0
	game.casino["chips"] = nc0
	var g2: float = game.night_given()
	var cash2: float = game.cash
	game.casino["chips"] = g2 * 0.4
	_check(game.night_end() == g2 * 0.4 and absf(game.cash - (cash2 + g2 * 0.4)) < 0.01, "c5: leaving with 40%% of the pile pays back 40%%")
	game.casino["night"] = 1
	game.night_start()
	var cash3: float = game.cash
	game.casino["chips"] = 0.0
	_check(game.night_check() != "" and game.night_state() == 3 and game.cash == cash3 and not game.casino_open(), "c5: the chips running out ends it, with words, nothing back")
	# The casino screen asks, and a night ends when its screen goes.
	game.casino["night"] = 1
	game.night_start()
	var pg := CasinoPage.new()
	main.push(pg, true)
	await process_frame
	pg.refresh()
	_check(pg._night_l.visible and not pg._wallet_btns.visible and pg._night_l.text == "Free chips tonight. Leave any time and keep up to %s." % game.money_short(game.night_keep()), "c5: the lobby hides Buy and Cash out and says what leaving pays (%s)" % pg._night_l.text)
	main.pop()
	await create_timer(0.6).timeout   # the page slides away, then leaves the tree
	_check(game.night_state() == 3 and not game.casino_open(), "c5: leaving the lobby ends the night")
	# Nobody at the tables for three ticks (a game loaded mid-night): it ends.
	game.casino["night"] = 1
	game.night_start()
	var cash4: float = game.cash
	for i in 3:
		game.unlock_tick()
	_check(game.night_state() == 3 and game.cash > cash4 - 0.01, "c5: a night with no casino screen up ends after three ticks")
	# Saves: the record round-trips; an old save is offered it once in a first run.
	game.casino["night"] = 1
	game.night_start()
	var d: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	_check(int(d["casino"]["night"]) == 2 and float(d["casino"]["night_given"]) == game.night_given() and int(d["version"]) == game.SAVE_VERSION and game.SAVE_VERSION >= 42, "c5: the night is in the save (v%d)" % game.SAVE_VERSION)
	d["saved_at"] = game.now()
	_put(game.SAVE_PATH, JSON.stringify(d))
	var given: float = game.night_given()
	game.casino = {"chips": 0.0}
	game.load_game()
	_check(game.night_active() and game.night_given() == given and game.load_notice == "", "c5: a reload keeps a night in play (%s)" % game.load_notice)
	var old: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	old["version"] = 40
	old["casino"] = {"open": false, "chips": 0.0}
	old["saved_at"] = game.now()
	_put(game.SAVE_PATH, JSON.stringify(old))
	game.casino = {"chips": 0.0}
	game.load_game()
	_check(game.night_state() == 0 and int(game.to_dict()["version"]) == game.SAVE_VERSION and game.load_notice == "", "c5: a v40 save loads with no night yet (%s)" % game.load_notice)
	game.unlock_tick()
	_check(game.night_offered(), "c5: a v40 save past %s in its first run is offered it once" % game.money_short(Data.NIGHT_NEED))
	game.casino["night"] = 0
	game.rebirth["count"] = 1
	game.unlock_tick()
	_check(game.night_state() == 0 and not game.night_offered(), "c5: a later run is never offered it")
	game.casino["night_n"] = Data.NIGHT_NEEDS.size() - 1   # the nights below are the last one (1.12.x: _nights checks the rest)
	# Value that can't escape the pile: net worth counts only the pile, no jackpot
	# rolls on the house's chips, free spins won on them are dropped.
	game.rebirth["count"] = 0
	game.casino["night"] = 1
	game.night_start()
	var w0: float = game.net_worth()
	game.casino["chips"] = game.night_given() * 40.0
	_check(absf(game.net_worth() - w0 - game.night_given() * (Data.NIGHT_KEEP_X - 1.0)) < 1.0, "c5: a win over the keep is not net worth (it can never be cashed)")
	var jn0: float = float(game.counters.get("jp_n", 0.0))
	game.jp_force = 1
	var bigbet: float = minf(game.chips(), game.casino_max_bet())
	_check(game.casino_stake(bigbet) and float(game.counters.get("jp_n", 0.0)) == jn0 and game.jackpot_pending() == 0.0 and game.jp_force == 1, "c5: bets on the house's chips never roll the jackpot")
	game.jp_force = 0
	game.ui["slots_free"] = {"theme": "x", "left": 3, "line": 1, "won": 5.0, "cost": 1.0, "run": 0, "held": {"neon": {"theme": "neon", "left": 4, "line": 1.0, "run": 0}}}
	game.night_end()
	_check(not game.ui.has("slots_free"), "c5: free spins won on the house's chips are dropped when the night ends")
	# A damaged version number: the record's mark says v42, so a finished night stays finished.
	var fl: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	fl.erase("version")
	_check(game.save_version_of(fl) >= 45 and int(fl["casino"]["night"]) == 3, "c5: a save with no version number is read as v%d from the night's record" % game.save_version_of(fl))
	var fm: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	fm["version"] = 40
	var mg: Dictionary = game._migrate(fm)
	_check(int(mg["casino"]["night_n"]) == 1 and int(mg["version"]) == game.SAVE_VERSION, "c5: the v42 step leaves a night's record that is already there (it counts as had)")
	# A rebirth: an offer left alone is gone for good; a night in play ends first.
	game.rebirth["count"] = 0
	game.casino["night"] = 1
	game.night_start()
	game.casino["chips"] = 123.0
	game.rewards.clear()
	game.cash = 1.0e13
	game.recalc()
	var cash5: float = game.cash
	_check(game.do_rebirth() > 0 and game.night_state() == 3 and game.chips() == 0.0 and not game.casino_open() and game.rebirths() == 1, "c5: a rebirth during a night ends it, chips gone")
	game.casino["night"] = 1
	_check(not game.night_offered(), "c5: after a rebirth the offer is closed whatever the record says")
	_check(cash5 > 0.0 and "casino" in game.REBIRTH_KEEP, "c5: the night's record is kept through a rebirth")
	game.sim_time = -1.0
	_new_game(game, true)


func _lean(game) -> void:
	## 1.10.2 (speed): the screen is drawn only when something on it changed
	## (low-processor mode; the game still runs every frame), and the rebirth
	## map redraws on a page refresh only when the tree or the points changed.
	_check(bool(ProjectSettings.get_setting("application/run/low_processor_mode", false)), "lean: low-processor mode is on (an unchanged screen isn't drawn again)")
	var map = RebirthPage.TreeView.new()
	map.size = Vector2(360, 420)
	root.add_child(map)
	await process_frame
	await process_frame
	var draws := [0]
	map.draw.connect(func(): draws[0] += 1)
	map.redraw_if_changed()
	await process_frame
	var first: int = draws[0]
	for i in 4:
		map.redraw_if_changed()
		await process_frame
	var idle: int = draws[0] - first
	game.rebirth["earned"] = int(game.rebirth.get("earned", 0)) + 50   # more points to spend: the map shows it
	game._rb_cache = {}
	map.redraw_if_changed()
	await process_frame
	_check(idle == 0 and draws[0] - first == 1, "lean: the rebirth map redraws on a refresh only when the points or tree change (%d idle, %d after)" % [idle, draws[0] - first])
	map.free()


func _number_safety(game) -> void:
	## The speed pass: money stays right from £0 to £999 quadrillion and far
	## beyond: no "nan", "inf", "-£0" or 1.2e18 shown, the sums never
	## overflow, and the big figures read as they should.
	var sci0: bool = game.sci
	game.sci = false
	var vals := [0.0, -0.0, 0.001, -0.001, -0.004, 0.004, 0.5, -0.5, 999.4, 999.6, 1.0e5, 7.36e11, -7.36e11, 9.99e17, 9.996e17, 1.0e18, 9.2e18, 1.0e21, 1.0e30, 9.99e35, 1.0e300, INF, -INF, NAN]
	var bad: Array = []
	for v in vals:
		var texts := [game.money(v), game.money_short(v), game.cash_text(v), Plain.money(v), Plain.signed(v), UI.per_h(v, true)]
		for t in texts:
			var low := String(t).to_lower()
			if low.contains("nan") or low.contains("inf") or String(t).begins_with("-£0") and not String(t).begins_with("-£0.") or String(t).contains("-£0.00") or String(t).contains("+£0/") or String(t).contains("+£0 /"):
				bad.append("%s: %s" % [str(v), t])
			elif absf(v) < 9.99e35 and String(t).contains("e"):
				bad.append("%s: %s" % [str(v), t])
	_check(bad.is_empty(), "numbers: no nan, inf, -£0, +£0 or e-notation shown from £0 to £999 decillion %s" % str(bad))
	var exp_ok: bool = game.money_short(0.0) == "£0" and game.money(0.0) == "£0.00" and game.cash_text(-0.001) == "£0.00" and game.money_short(7.36e11) == "£736B" \
		and game.money_short(-7.36e11) == "-£736B" and game.money_short(9.99e17) == "£999Qa" and game.money_short(9.996e17) == "£1Qi" and game.money(7.36e11) == "£736B" \
		and game.cash_text(7.36e11) == "£736B" and game.money_short(1.0e33 * 999.0) == "£999Dc" and Plain.change(-0.001) == "▲ +0.00%" and game.money_short(NAN) == "£0"
	_check(exp_ok, "numbers: £0, £736B, £999Qa and £999Dc read right (%s, %s, %s, %s, %s)" % [game.money_short(0.0), game.money_short(7.36e11), game.cash_text(7.36e11), game.money_short(9.99e17), game.money_short(9.996e17)])
	# The sums: earning, paying and net worth stay finite and exact enough at the top.
	_new_game(game, true)
	game.cash = 9.99e17
	game._earn(1.0e18)
	var c1: float = game.cash
	game.cash = game.MONEY_MAX
	game._earn(game.MONEY_MAX)
	game._earn(INF)
	game._earn(NAN)
	var c2: float = game.cash
	game.recalc()
	_check(absf(c1 - 1.999e18) < 1.0e4 and is_finite(c2) and c2 == game.MONEY_MAX and is_finite(game.net_worth()) and is_finite(game.total_earned) and is_finite(game.income_per_hour), "numbers: £999Qa plus £1Qi is £1.999Qi, and money stops at the top, never inf or NaN (%s, %s)" % [game.money_short(c1), game.money_short(c2)])
	game.sci = true
	_check(game.money_short(7.36e11) == "£7.36e11" and game.money_short(500.0) == "£500", "numbers: the Scientific setting still writes 7.36e11 when asked (%s)" % game.money_short(7.36e11))
	game.sci = sci0
	_new_game(game, true)


func _loan_advice_build(game, stage: int, flat: bool) -> void:
	## A run with `stage` companies opened and filled from their own money,
	## no cash, the pace curve where it is (or flat at MID_TO).
	seed(7 + stage)
	_new_game(game, true)
	game.demand_hold = true   # a term of days: the advice reads income now, demand moves every few hours
	game.sim_time = 1.7e9
	game.counters["clock_seen"] = 0.0
	game.counters["run_earned"] = Data.MID_TO if flat else 0.0
	for k in stage:
		var b: Dictionary = Data.BUSINESSES[k]
		game.cash = float(b["cost"])
		game.open_business(String(b["id"]), String(b["id"]))
		game.cash = float(b["cost"]) * 40.0
		game.spend_smart(1.0, {"set": true, "biz": true})
	game.cash = 0.0
	game.recalc()


func _loan_advice_check(game) -> void:
	## The speed pass: the Bank's loan advice ("On companies it earns back in
	## 13h · Worth it over 1 day ✓") matches what is paid. For runs at six
	## stages, early in the pace curve and flat: the same run played through
	## the term twice (10-minute steps, the real tick), once without the loan
	## and once borrowing the most and spending it on companies. A term the
	## advice calls worth it leaves you better off by its last payment.
	var said_ok := 0
	var wrong_yes: Array = []
	var wrong_no := 0
	var text_ok := true
	for flat in [false, true]:
		for stage in [2, 4, 6, 8, 10, 12]:
			_loan_advice_build(game, stage, flat)
			var lim: float = game.loan_limit()
			var bt: int = game.loan_best_term(lim)
			var hint: String = BankPage.loan_hint()
			var h: float = game.loan_payback_days(lim, bt) * 24.0
			if h < INF:
				text_ok = text_ok and hint.contains(Plain.dur(h * 3600.0)) and (hint.contains("Worth it over %s ✓" % BankPage.term_name(bt)) if bt >= 0 else hint.ends_with("Too slow to be worth it"))
			var term: int = bt if bt >= 0 else Data.LOAN_TERMS.size() - 1
			var ends: Array = []
			for with_loan in [false, true]:
				_loan_advice_build(game, stage, flat)
				seed(99)
				if with_loan:
					game.take_loan(lim, term)
					game.spend_smart(1.0, {"set": true, "biz": true})
				var t := 0.0
				while t < game.loan_length_h(term) * 3600.0 + 1.0:
					game.sim_time += 600.0
					game.advance(600.0)
					t += 600.0
				ends.append(game.cash + game.savings())
			var diff: float = float(ends[1]) - float(ends[0])
			if bt >= 0:
				said_ok += 1
				if diff < 0.0:
					wrong_yes.append("%d%s %s" % [stage, "f" if flat else "", game.money_short(diff)])
			elif diff >= 0.0:
				wrong_no += 1
	_check(text_ok, "loan advice: the line shows the game's own payback and term")
	_check(said_ok >= 4 and wrong_yes.is_empty(), "loan advice: every loan it calls worth it (%d of 12 runs) leaves you better off by its last payment %s" % [said_ok, str(wrong_yes)])
	_check(wrong_no <= 3, "loan advice: it rarely says no to a loan that would pay (%d of %d)" % [wrong_no, 12 - said_ok])


func _loan_terms_check(game) -> void:
	## 1.11.x loans: pick a term (shorter is cheaper), interest by the hour on
	## what you owe, pay back any amount any time; what is shown is paid.
	_new_game(game, true)
	game.sim_time = 1.7e9
	game.counters["clock_seen"] = 0.0   # (earlier checks ran on the real clock)
	game.cash = 0.0
	var q0: Dictionary = game.loan_quote(3000.0, 0)
	var q1: Dictionary = game.loan_quote(3000.0, 1)
	var q2: Dictionary = game.loan_quote(3000.0, 2)
	var ok := true
	for i in Data.LOAN_TERMS.size():
		var qi: Dictionary = game.loan_quote(3000.0, i)
		ok = ok and absf(float(qi["total"]) - 3000.0 * (1.0 + float(Data.LOAN_TERMS[i][1]))) < 1e-6 and int(qi["count"]) == int(Data.LOAN_TERMS[i][2])
	_check(ok and float(q0["total"]) < float(q1["total"]) and float(q1["total"]) < float(q2["total"]), "1.11.x loans: each term held to the end costs its rate; shorter is cheaper (%s / %s / %s)" % [game.money_short(float(q0["total"])), game.money_short(float(q1["total"])), game.money_short(float(q2["total"]))])
	# A 1-day loan: every payment as shown, the total as quoted.
	_check(game.take_loan(3000.0, 0) and float(game.loan()["term_h"]) == 24.0, "1.11.x loans: a 1-day loan")
	game.cash = 0.0
	var shown: Array = []
	var paid: Array = []
	for k in int(q0["count"]):
		shown.append(game.loan_next_payment())
		var c0: float = game.cash
		game.sim_time = float(game.loan()["next"]) + 1.0
		game._bank_tick(1.0)
		paid.append(c0 - game.cash)
	var same := true
	for k in shown.size():
		same = same and absf(float(shown[k]) - float(paid[k])) < 0.01
	_check(same and game.loan().is_empty() and absf(game.cash + float(q0["total"])) < 0.01 and absf(float(paid[0]) - float(q0["payment"])) < 0.01, "1.11.x loans: each payment is the one shown, and all of them the quoted total (%s)" % str(paid))
	# Borrow and repay at once: never free (the 2% least).
	game.cash = 1.0e6
	var why0: String = game.loan_block_reason()
	game.take_loan(4000.0, 0)
	var all0: float = game.loan_owed()
	_check(not game.loan().is_empty(), "1.11.x loans: a second loan after the first (%s)" % why0)
	_check(absf(all0 - 4000.0 * (1.0 + Data.LOAN_MIN_FEE)) < 0.01 and game.pay_loan(all0) > 0.0 and game.loan().is_empty() and absf(game.cash - 1.0e6 + 4000.0 * Data.LOAN_MIN_FEE) < 0.01, "1.11.x loans: borrowing and paying back at once costs the 2% least")
	# Pay part early: interest so far first, then what you owe; it saves what it says.
	game.cash = 1.0e6
	game.take_loan(4000.0, 1)
	game.sim_time += 3.0 * 3600.0
	game._bank_tick(1.0)
	var left0: float = game.loan_left_total()
	var next0: float = game.loan_next_payment()
	var sv: float = game.loan_pay_saves(2000.0)
	var c1: float = game.cash
	var p: float = game.pay_loan(2000.0)
	_check(absf(p - 2000.0) < 0.01 and absf(c1 - game.cash - 2000.0) < 0.01 and sv > 0.0 and absf(game.loan_left_total() + 2000.0 - (left0 - sv)) < 0.01 and game.loan_next_payment() < next0, "1.11.x loans: paying part early saves what it says (%s) and the next payment drops" % game.money_short(sv))
	# All of it early costs less than holding to the end, by what it says.
	game.sim_time += 10.0 * 3600.0
	game._bank_tick(1.0)
	var lt: float = game.loan_left_total()
	var all1: float = game.loan_owed()
	var sv_all: float = game.loan_pay_saves(all1)
	var c2: float = game.cash
	_check(all1 < lt and absf(sv_all - (lt - all1)) < 0.01 and game.pay_loan(1.0e12) > 0.0 and game.loan().is_empty() and absf(c2 - game.cash - all1) < 0.01, "1.11.x loans: paying all early costs %s, not %s (saves %s)" % [game.money_short(all1), game.money_short(lt), game.money_short(sv_all)])
	# A clock moved back takes no interest off.
	game.take_loan(4000.0, 2)
	game.sim_time += 5.0 * 3600.0
	game._bank_tick(1.0)
	var ow5: float = game.loan_owed()
	game.sim_time -= 4.0 * 3600.0
	game._bank_tick(1.0)
	_check(game.loan_owed() >= ow5 - 0.001, "1.11.x loans: moving the clock back takes no interest off")
	# Set back below the latest time seen, interest and payments still run on that time.
	game.counters["clock_seen"] = game.sim_time + 9.0 * 3600.0
	var left_cb: int = int(game.loan()["left"])
	var cash_cb: float = game.cash
	game._bank_tick(1.0)
	_check(int(game.loan()["left"]) < left_cb and cash_cb - game.cash + game.loan_owed() > ow5 + 1.0, "1.11.x loans: a clock set back stops neither payments nor interest (exploit hunt)")
	game.cash = 1.0e6
	game.pay_loan(1.0e12)
	_check(game.loan_block_reason() == "Clock is behind" and not game.take_loan(1000.0), "1.11.x loans: no loan while the clock is behind (as terms)")
	game.counters["clock_seen"] = 0.0
	# Paying back over the minus or with no cash does nothing.
	game.cash = -5.0
	_check(game.pay_loan(100.0) == 0.0, "1.11.x loans: no paying back from the minus")
	game.cash = 1.0e6
	game.pay_loan(1.0e12)
	# A loan never pays by itself: the longest term, held, costs more than any fixed term earns
	# on the same money over the same days (borrow or save, never both, stays too).
	game.take_loan(game.loan_limit(), 2)
	_check(not game.open_term(1, 1000.0) and game.savings_paused(), "1.11.x loans: no fixed term and no interest on savings while you owe")
	game.pay_loan(1.0e15)



func _blueprints(game) -> void:
	## What an earlier run built costs less to build again. The price shown is
	## the price paid, in every place that quotes one.
	_new_game(game)
	game.cash = 1.0e13
	game.open_business("shop", "Blue Shop")
	_check(game.blueprint_stage("shop") == 0 and game.blueprint_text("shop") == "" and is_equal_approx(game.unit_price("shop"), Data.unit_price(Data.business("shop"), 0)), "blueprints: a first run pays the full price")
	game.biz["shop"]["stage"] = 3
	game.biz["shop"]["units"] = 25
	game.recalc()
	game.cash = maxf(game.cash, game.rebirth_at() * 4.0)
	_check(game.do_rebirth() > 0 and int(game.rebirth["bp"]["shop"]) == 3 and game.rebirth["bp"].size() == 1, "blueprints: a rebirth keeps the stage each company reached (%s)" % str(game.rebirth.get("bp")))
	game.cash = 1.0e13
	var b: Dictionary = Data.business("shop")
	_check(is_equal_approx(game.unit_price("shop"), Data.unit_price(b, 0) * Data.BLUEPRINT_X), "blueprints: units you had before cost %d%%" % int(Data.BLUEPRINT_X * 100.0))
	_check(is_equal_approx(game.expansion_cost("shop"), Data.expansion_cost(b, 1) * Data.BLUEPRINT_X), "blueprints: a stage you built before costs less")
	_check(game.blueprint_text("shop").contains("up to stage 3"), "blueprints: said in words (%s)" % game.blueprint_text("shop"))
	# Fill all: what the More list says is what is paid.
	var bp: Object = load("res://scripts/business_page.gd").new()
	root.add_child(bp)
	await process_frame
	var plan: Array = bp._fill_plan()
	var c0: float = game.cash
	var n: int = game.fill_all()
	_check(n == int(plan[0]) and absf((c0 - game.cash) - float(plan[1])) < maxf(1.0, float(plan[1]) * 1.0e-6), "blueprints: Fill all pays the price it shows (%d units, %s)" % [n, game.money(float(plan[1]))])
	bp.queue_free()
	# The Expand button's price is the price; buying many adds up the same.
	var want: float = game.expansion_cost("shop")
	c0 = game.cash
	_check(game.start_expansion("shop") and absf(c0 - game.cash - want) < maxf(1.0, want * 1.0e-6), "blueprints: expanding pays the price shown")
	game.biz["shop"]["exp_until"] = 0.0
	# New ground is at the full price again.
	game.biz["shop"]["stage"] = 5
	game.biz["shop"]["units"] = 3 * Data.UNITS_PER_STAGE
	_check(is_equal_approx(game.unit_price("shop"), Data.unit_price(b, 3 * Data.UNITS_PER_STAGE - 1)) and is_equal_approx(game.expansion_cost("shop"), Data.expansion_cost(b, 5)) and game.blueprint_text("shop") == "", "blueprints: past the old peak it is the full price")
	game.biz["shop"]["units"] = 3 * Data.UNITS_PER_STAGE - 1
	_check(is_equal_approx(game.unit_price("shop"), Data.unit_price(b, 3 * Data.UNITS_PER_STAGE - 2) * Data.BLUEPRINT_X), "blueprints: the last old unit is still cheap")
	# A worse run never lowers a blueprint, and none counts past the cap.
	var kept: Dictionary = game._blueprints_save({"shop": {"stage": 2}}, {"shop": 9})
	game.rebirth["bp"] = kept
	_check(int(kept["shop"]) == 9 and game.blueprint_stage("shop") == mini(9, Data.BLUEPRINT_MAX), "blueprints: the best run counts, up to stage %d" % Data.BLUEPRINT_MAX)
	# Damaged saves read as none.
	for junk in ["x", 4, {"shop": "x"}, {"shop": -3}, {"shop": NAN}, {"shop": INF}, null]:
		game.rebirth["bp"] = junk
		if game.blueprint_stage("shop") != 0 or not is_equal_approx(game.blueprint_x("shop", 0), 1.0):
			_check(false, "blueprints: damaged value %s reads as none" % str(junk))
	game.rebirth.erase("bp")
	_check(game.blueprint_stage("shop") == 0, "blueprints: an older save has none until its next rebirth")
	_new_game(game)


func _service_all_tab(game) -> void:
	## 1.11.2 (the owner serviced companies one by one): the Business tab
	## shows Service all as soon as a company needs it; the price on it is
	## what Game charges, and with nothing due it goes (a phone) or greys.
	_new_game(game)
	game.cash = 1.0e12
	var n := 0
	for b in game.businesses():
		if n >= 3:
			break
		game.open_business(String(b["id"]), String(b["names"][0]))
		n += 1
	var bp = BusinessPage.new()
	root.add_child(bp)
	await process_frame
	bp.refresh()
	# The run plan's rule sits on Business while one changes companies (1.12.13).
	var tw_was: float = float(game.counters.get("run_twist", 0.0))
	game.counters["run_twist"] = 2.0
	bp.refresh()
	var pn: Label = bp.find_child("PlanNote", true, false)
	_check(pn != null and pn.visible and pn.text == game.plan_note("biz") and pn.text != "", "Business says the run plan's rule (%s)" % (pn.text if pn != null else "none"))
	game.counters["run_twist"] = 0.0
	bp.refresh()
	_check(pn != null and not pn.visible, "and nothing on a Calm run")
	game.counters["run_twist"] = tw_was
	var btn: Button = bp.find_child("ServiceAll", true, false)
	_check(btn != null and not btn.visible and btn.disabled and btn.text == "All serviced", "service all: out of the way with nothing due (%s)" % (btn.text if btn != null else "none"))
	for id in game.biz.keys():
		game.biz[id]["svc"] = true
		game.biz[id]["cond"] = 0.3
	var pill: Button = bp.find_child("BoostPill", true, false)
	_check(pill != null and pill.is_visible_in_tree() and pill.text == bp.boost_text(), "x2 income is a pill beside the income (%s)" % (pill.text if pill != null else "none"))
	var due: Array = game.needs_service()
	var cost: float = game.service_all_cost()
	bp.refresh()
	_check(not due.is_empty() and cost > 0.0 and btn.visible and not btn.disabled and btn.text == "Service all · " + game.money_short(cost), "service all: the button shows Game's price (%s, %d due)" % [btn.text, due.size()])
	var before: float = game.cash
	btn.pressed.emit()
	var paid: float = before - game.cash   # measured at once (income comes in every frame)
	await process_frame
	_check(game.needs_service().is_empty() and absf(paid - cost) < maxf(0.01, cost * 1.0e-9) and btn.text == "All serviced", "service all: a press pays exactly the price shown (%.2f of %.2f)" % [paid, cost])
	bp.queue_free()
	await process_frame


func _bughunt_a(game) -> void:
	## Bug hunt, owner A: dividends and expansions on paid time, saved Rush and
	## Frenzy, achievement pay, running jobs at a rebirth, buffs pulled back,
	## the name filter, damaged codes, away notes, term ids, Landfall at rebirth.
	_new_game(game, true)
	game.restore_guard = false
	game.sim_time = 1.9e9
	game._tz_bias_min = 0
	# A1: a clock set back and forward again pays the same dividend hours once.
	game.cash = 1.0e9
	game.buy_asset("share", "NRV", 1.0e6)
	game.advance(1.0)
	var dh0: int = game.div_hour
	game.sim_time += 3.0 * 3600.0
	game.advance(1.0)
	var dv1: float = float(game.counters.get("dividends_earned", 0.0))
	_check(dv1 > 0.0 and game.div_hour > dh0, "A1: dividends pay after hours pass (%s)" % game.money_short(dv1))
	var dh1: int = game.div_hour
	game.sim_time -= 3.0 * 3600.0
	game.advance(1.0)
	_check(game.div_hour == dh1, "A1: a clock set back never lowers the dividend hour")
	game.sim_time += 3.0 * 3600.0
	game.advance(1.0)
	_check(is_equal_approx(float(game.counters.get("dividends_earned", 0.0)), dv1), "A1: back and forward again pays the same hours once")
	# A2: an expansion waits for paid time: a clock moved a week on builds for the away cap only.
	game.cash = 1.0e12
	game.open_business("shop", "Shop")
	game.biz["shop"]["units"] = game.capacity("shop")
	game.start_expansion("shop")
	var exp_s: float = game.expansion_seconds("shop")
	var cap_s: float = game.offline_cap_h() * 3600.0
	game.sim_time += 7.0 * 86400.0
	game.apply_offline(7.0 * 86400.0)
	var long_exp: bool = exp_s <= cap_s
	_check(long_exp or game.expanding("shop"), "A2: a week on does not finish an expansion past the away cap")
	if long_exp:
		_check(int(game.biz["shop"]["stage"]) == 2, "A2: an expansion inside the cap still finishes")
	game.biz["shop"]["exp_until"] = game.sim_time + 3.0 * cap_s
	game.biz["shop"]["exp_len"] = 3.0 * cap_s   # r8: a build is never held for longer than it takes
	game.biz["shop"]["stage"] = 2
	game.sim_time += 3.0 * cap_s
	game.apply_offline(3.0 * cap_s)
	_check(game.expanding("shop") and game.expansion_left("shop") > 1.5 * cap_s, "A2: time past the away cap holds an expansion back (%s left)" % UI.dur(game.expansion_left("shop")))
	game.biz["shop"]["exp_until"] = 0.0
	# A3: Rush and Frenzy survive a save and a load; a rebirth clears them.
	var sim_keep: float = game.sim_time
	game.sim_time = -1.0   # the real clock: a save is written and read back
	game.rush_until = game.now() + 300.0
	game.frenzy_until = game.now() + 15.0
	game.save_game()
	game.rush_until = 0.0
	game.frenzy_until = 0.0
	game.load_game()
	_check(game.rush_active() and game.frenzy_active(), "A3: a claimed Rush and Frenzy come back after a reload")
	game.sim_time = sim_keep
	_check("rush_until" in game.REBIRTH_RESET and "frenzy_until" in game.REBIRTH_RESET, "A3: both are cleared by a rebirth")
	game.rush_until = game.now() + 1.0e7
	game.clamp_buffs()
	_check(game.rush_until <= game.now() + Data.RUSH_S * 3.0 + 1.0, "A3: a loaded Rush is clamped")
	game.rush_until = 0.0
	game.frenzy_until = 0.0
	# A4: an achievement reward is pay, not an "Earn" goal.
	game.rewards = []
	game.add_reward("ach:test_a4", "ach", "Test", 1000.0)
	var re0: float = float(game.counters.get("run_earned", 0.0))
	var cash4: float = game.cash
	game.claim("ach:test_a4")
	_check(absf(game.cash - cash4 - 1000.0) < 0.01 and float(game.counters.get("run_earned", 0.0)) == re0, "A4: an achievement reward pays without counting as earned")
	# A5: a running job pays at a rebirth.
	_new_game(game, true)
	game.sim_time = 1.9e9
	game.cash = 1.0e12
	game.open_business("shop", "Shop")
	game.biz["shop"]["units"] = game.capacity("shop")
	game.biz["shop"]["stage"] = 3
	game.recalc()
	_check(game.start_job("shipping", 0) if game.biz.has("shipping") else true, "A5: a job starts (or no shipping yet)")
	if not game.biz.has("shipping"):
		game.open_business("shipping", "Ship")
		game.biz["shipping"]["units"] = game.capacity("shipping")
		game.recalc()
		game.start_job("shipping", 0)
	var jfull: float = float(game.job("shipping")["pay"])
	_check(game.jobs_running_total() < jfull * 0.01, "A5 (wave 4): a job just started counts for almost nothing at a rebirth (it paid in full)")
	var jj: Dictionary = game.job("shipping")
	var jhalf: float = (float(jj["ends"]) - float(jj["start"])) * 0.5
	jj["start"] = float(jj["start"]) - jhalf   # half done
	jj["ends"] = float(jj["ends"]) - jhalf
	var jp: float = jfull * 0.5
	_check(jp > 0.0 and absf(game.jobs_running_total() - jp) < jfull * 0.01 and absf(game.claims_waiting() - game.jobs_running_total()) < 0.01, "A5: a running job counts its done share in what a rebirth pays on")
	var c5: float = game.cash
	game._jobs_pay_all()
	_check(absf(game.cash - c5 - jp) < jfull * 0.01 and game.job("shipping").is_empty(), "A5: paying running jobs puts their done share in cash")
	# A8: a clock set back pulls the buff waits back too.
	game.sim_time = -1.0
	game.test_clock_s = 0.0
	game._last_now = game.now()
	game.ibost_ready_at = game.now() + 3.0 * 3600.0
	game.test_clock_s -= 2.0 * 3600.0
	game._process(0.016)
	_check(absf(game.ibost_ready_at - (game.now() + 3.0 * 3600.0)) < 5.0, "A8: the x2 boost's wait is pulled back with the clock")
	# A6: a slow frame pays the real time it took (up to a few seconds).
	game.ibost_ready_at = 0.0
	game.recalc()
	game._slow_dt = 0.0
	game._last_now = game.now()
	game.test_clock_s += 3.0
	game._process(0.1)
	game._slow_dt = 0.0
	game._last_now = game.now()
	var cash6: float = game.cash
	game.test_clock_s += 3.0
	game._process(0.1)
	var got6: float = game.cash - cash6
	var want6: float = game.income_per_hour * 3.0 / 3600.0
	_check(got6 > want6 * 0.8 and got6 < want6 * 1.3, "A6: a 3 s frame pays about 3 s of income (%s of %s)" % [str(got6), str(want6)])
	game._last_now = game.now()
	cash6 = game.cash
	game.test_clock_s += 60.0
	game._process(0.1)
	_check(game.cash - cash6 < want6 * 0.5, "A6: a minute's gap is not paid by the frame (away logic pays it)")
	game.test_clock_s = 0.0
	game.sim_time = 1.9e9
	# A9: the name filter drops the word joiner and the isolates.
	var nm: String = game.clean_channel_name("Sam\u2060\u2066my\u2069 Co")
	_check(nm == "Sammy Co", "A9: invisible joiners are stripped (%s)" % nm)
	# A10: a damaged long code says typo, with no engine error.
	var code: String = game.backup_code()
	var cut: String = code.substr(0, code.length() - 12) + "!!!!!!!!!!!!"
	_check(not game.restore_code(cut) and game.restore_error.contains("typo"), "A10: a damaged long code gives the typo message (%s)" % game.restore_error)
	_check(not game.restore_code(code.substr(0, code.length() - 40)) and game.restore_error.contains("typo"), "A10: a cut long code gives the typo message")
	_check(game.restore_code(code) or game.restore_error != "typo", "A10: the whole code is still read")
	# A11: a matured term is not 'Interest' in the away parts; reinvested dividends count as earned.
	_new_game(game, true)
	game.sim_time = 1.9e9
	game.cash = 1.0e9
	game.counters["clock_seen"] = 0.0
	game.open_term(1, 1.0e6)
	game.sim_time += 2.0 * 86400.0
	game.apply_offline(2.0 * 86400.0)
	_check(float(game.away_parts.get("interest", 0.0)) < 1.0 and float(game.away_parts.get("terms_waiting", 0.0)) > 1.0, "A11: a matured term is waiting, not 'Interest' (%s)" % str(game.away_parts.get("interest")))
	# A12: break a term by id.
	game.claim_all()
	game.cash = 1.0e9
	game.open_term(7, 400.0)
	game.open_term(3, 400.0)
	var tid: int = int(game.terms()[0]["id"])
	var c12: float = game.cash
	_check(game.break_term_id(tid) > 0.0 and game.terms().size() == 1 and int(game.terms()[0]["days"]) == 3 and game.cash > c12 and game.break_term_id(tid) == 0.0, "A12: break_term_id breaks that term only")
	# A13 and A14: a rebirth costs an open paid Landfall match its rank points.
	_new_game(game, true)
	game.sim_time = 1.9e9
	game._pc_grant(["landfall"])
	game.lf["rp"] = 500
	_check(game.lf_start("normal") > 0, "A13: a match opens")
	game.sim_time += Data.LF_MIN_S + 5.0
	game.cash = 1.0e15
	game.counters["run_start_cash"] = 0.0
	game.recalc()
	var rp0: int = int(game.lf["rp"])
	game.do_rebirth()
	_check(game.lf_open().is_empty() and int(game.lf["rp"]) < rp0, "A13: a rebirth closes a paid match with the quit's rank loss (%d to %d)" % [rp0, int(game.lf["rp"])])


func _r7(game) -> void:
	## Round 7 fixes: Earn, Business, Goals.
	# Mastery's rent ranks are in the rent that is paid.
	_new_game(game, true)
	game.sim_time = 1.8e9
	game.props = {"0": {"imps": [], "held": 0.0}}
	var row0: float = game.prop_rent(0)
	var paid0: float = game.rent_per_hour()
	game.rebirth["mastery"] = {"rent": 20, "all": 5}
	game._rb_cache = {}
	_check(paid0 > 0.0 and game.prop_rent(0) > row0 * 1.05 and is_equal_approx(game.rent_per_hour(), game.prop_rent(0)),
		"r7: Mastery's rent ranks are paid (row %.2f, paid %.2f, before %.2f)" % [game.prop_rent(0), game.rent_per_hour(), paid0])
	# Selling a company pays its running job for the time done.
	_new_game(game, true)
	game.cash = 1.0e12
	game.open_business("shipping", "Sam's Ships")
	game.start_job("shipping", 0)
	var j: Dictionary = game.job("shipping")
	game.sim_time += (float(j.get("ends", 0.0)) - float(j.get("start", 0.0))) * 0.5
	var c0: float = game.cash
	var price: float = game.sell_price("shipping")
	var got: float = game.sell_business("shipping")
	_check(not j.is_empty() and absf(got - price - float(j["pay"]) * 0.5) < maxf(1.0, float(j["pay"]) * 0.01) and absf(game.cash - c0 - got) < 1.0, "r7: selling a company pays its job for the time done, and says so (%.0f of %.0f)" % [got - price, float(j.get("pay", 0.0))])
	# A buyer never takes the unit that holds a bonus.
	_new_game(game, true)
	game.cash = 1.0e9
	game.open_business("shop", "Sam's Shop")
	game.biz["shop"]["units"] = int(Data.MILESTONES[0][0])
	game.deal = {"kind": "buyer", "id": "shop", "value": 100.0, "model": 1}
	_check(not game.accept_deal() and int(game.biz["shop"]["units"]) == int(Data.MILESTONES[0][0]), "r7: a buyer's offer can't cost a units bonus")
	game.deal = {"kind": "buyer", "id": "shop", "value": 100.0, "model": 1}
	game.tick_deals(0.1)
	_check(game.deal.is_empty(), "r7: ...and the offer goes away")
	# Compare: what one buy adds is what it says, for every kind of company buy.
	game.biz["shop"]["stage"] = 5
	game.biz["shop"]["units"] = 20
	game.recalc()
	var worst := ""
	var seen := {}
	for d in game.compare_options(20):
		var o: Array = d["o"]
		if not String(o[1]) in ["unit", "open"]:
			continue
		seen[String(o[1])] = true
		var id := String(o[2])
		var real: float = game.unit_gain(id, 1) if String(o[1]) == "unit" else game.open_income_preview(id)
		if absf(float(d["gain"]) - real) > real * 1e-6 or not d.has("run_n"):
			worst += "%s says %.1f, adds %.1f. " % [id, float(d["gain"]), real]
	_check(seen.size() == 2 and worst == "", "r7: Compare says what one unit or a new company adds %s%s" % [str(seen.keys()), worst])
	# Goals: a month's list made late only asks for what still fits.
	_new_game(game, true)
	game.cash = 1.0e9
	game.open_business("shop", "Sam's Shop")
	var bad := ""
	for day in [24, 29]:   # eight days left in two weeks, then three in one
		game.sim_time = float(Time.get_unix_time_from_datetime_string("2026-12-%dT12:00:00" % day)) - float(game._tz_bias_min) * 60.0
		var most := {"days": 32 - day, "goals": (32 - day) * 3, "weeklies": 6 if day == 24 else 3}
		for k in 40:
			game.monthly = {}
			var mg: Array = game.monthly_goals()
			if mg.size() != 3:
				bad += "%d goals " % mg.size()
			for t in mg:
				if float(t["need"]) > float(most.get(String(t["id"]), 1.0e9)):
					bad += "%s %d on the %dth " % [t["id"], int(t["need"]), day]
	_check(bad == "", "r7: a month's goals made late in it can still be done %s" % bad)
	# "Finish 3 expansions" needs three left.
	for id in game.biz:
		game.biz[id]["stage"] = Data.MAX_STAGE - 2
	_check(not game._weekly_pool().any(func(t): return String(t["id"]) == "expand"), "r7: no 3-expansion goal with two left")
	# The day's golden suns: a clock set back doesn't start them again.
	game._tz_bias_min = 0
	game.sun_day = game._today()
	game.sun_count = 3
	game.sun_wait = 1.0e9
	game.sim_time -= 86400.0
	game.tick_sun(0.0)
	_check(game.sun_count == 3, "r7: a clock set back keeps the day's golden suns count (%d)" % game.sun_count)
	game.sim_time += 86400.0
	# An unread away card survives a quick hop to another app.
	game.away_unseen = false
	game.sim_time += 9.0 * 3600.0
	game.apply_offline(9.0 * 3600.0)
	var earned: float = game.away_earned
	game.sim_time += 3.0
	game.apply_offline(3.0)
	_check(game.away_unseen and earned > 1.0 and game.away_earned >= earned and game.away_seconds >= 9.0 * 3600.0, "r7: a quick hop keeps the unread away card (%s)" % game.money_short(game.away_earned))
	# Goals' "left" time runs to local midnight, where the list changes.
	game._tz_bias_min = 60
	game.sim_time = float(Time.get_unix_time_from_datetime_string("2026-07-10T22:30:00"))
	var gp = load("res://scripts/goals_page.gd").new()
	root.add_child(gp)
	await create_timer(0.1).timeout
	gp.refresh()
	var day_left: String = gp.left_text(1800.0)   # 23:30 local (UTC midnight is 90 minutes away)
	_check(String(gp._day_note.text).ends_with(" " + day_left), "r7: Today's time left runs to local midnight (%s)" % gp._day_note.text)
	gp.queue_free()
	# Card coolers at the mining limit say so, and are never the suggested buy.
	_new_game(game, true)
	game.cash = 1.0e15
	game.open_business("shop", "Sam's Shop")
	game.set_mine_target("BTC")
	game.miners["n"] = 100000
	game.miners["hash"] = 1.0e12
	game.recalc()
	var ho = load("res://scripts/head_office_page.gd")
	_check(game.mining_capped() and ho.mine_full("mine") and ho.change_line("mine", "") == "Mining is at its limit now", "r7: Card coolers say mining is at its limit (%s)" % ho.change_line("mine", ""))
	for u in Data.UPGRADES:
		if String(u[0]) != "mine":
			game.upgrades[u[0]] = true
	game.away_lv = 99
	_check(ho.pick_id() != "mine", "r7: ...and are not the suggested buy (%s)" % ho.pick_id())
	# A job row shows what a start pays now, not what it paid before a buy.
	_new_game(game, true)
	game.cash = 1.0e12
	game.open_business("construction", "Sam's Builders")
	var bd = load("res://scripts/business_detail.gd").new("construction")
	root.add_child(bd)
	await create_timer(0.1).timeout
	bd.refresh()
	game.biz["construction"]["units"] = 5
	game.recalc()
	bd.refresh()
	var said := ""
	for ch in bd._job_box.get_children():
		if not ch.is_queued_for_deletion():
			said = ch.value_l.text
			break
	var pays := "+" + String(game.money_short(game.job_pay("construction", game.job_offers("construction")[0])))
	_check(said == pays, "r7: a job row shows what it pays now (%s, %s)" % [said, pays])
	# A double tap on the Buy that fills a company doesn't start the build too.
	game.biz["construction"]["units"] = game.capacity("construction") - 1
	game.recalc()
	bd.refresh()
	bd._on_buy()
	bd._on_expand()
	var early: bool = game.expanding("construction")
	await create_timer(0.7).timeout
	bd._on_expand()
	_check(int(game.biz["construction"]["units"]) == game.capacity("construction") and not early and game.expanding("construction"), "r7: a double tap on the last unit doesn't also expand; a later tap does")
	bd.queue_free()
	# Every Settings switch stays through Reset, a switch of game and a restore.
	var rx := RegEx.create_from_string("Game\\.ui\\[\"([a-z_]+)\"\\] = ")
	var lost: Array = []
	for m in rx.search_all(FileAccess.get_file_as_string("res://scripts/settings_page.gd")):
		if not m.get_string(1) in game.SETTINGS_UI and not m.get_string(1) in lost:
			lost.append(m.get_string(1))
	_check(lost.is_empty() and "auto_idle" in game.SETTINGS_UI, "r7: every Settings switch is kept as a setting %s" % str(lost))
	# Records: this run's best day starts at a rebirth; the best company is kept as you play.
	_new_game(game, true)
	game._day_add(5.0e9)
	game.counters["run_best_day"] = 0.0
	game.counters["run_day_earned"] = 0.0   # as do_rebirth leaves them
	game._day_add(10.0)
	_check(float(game.counters["run_best_day"]) == 10.0 and float(game.counters["best_day"]) >= 5.0e9, "r7: this run's best day leaves out the day's money from before a rebirth (%.0f)" % float(game.counters["run_best_day"]))
	game.cash = 1.0e30
	game.open_business("construction", "Sam's Builders")
	game.recalc()
	game.counters.erase("best_company")
	var was_proc: bool = game.is_processing()
	var sim_was: float = game.sim_time
	game.sim_time = -1.0   # the frame loop only runs on the real clock
	game._check_timer = 1.0
	game._process(0.01)
	game.sim_time = sim_was
	_check(float(game.counters.get("best_company", 0.0)) > 1000.0, "r7: Best company is kept without opening Records (%.1f, %.1f)" % [float(game.counters.get("best_company", 0.0)), game.biz_income("construction")])
	game.set_process(was_proc)
	# Profile's Money rows add up to net worth.
	game.mega = {"sea": {"stage": 1, "paid": 3.0e29}}
	game.casino["chips"] = 4.0e29
	game.payouts.append({"amount": 1.0e29, "at": game.now() + 3600.0, "id": "construction"})
	var mv: Dictionary = load("res://scripts/profile_page.gd").money_vals()
	var sum := 0.0
	for k in mv:
		sum += float(mv[k])
	_check(absf(sum - game.loan_owed() - game.net_worth()) < game.net_worth() * 1e-9 and float(mv["other"]) >= 4.9e29, "r7: Profile's Money rows add up to net worth (%s, %s)" % [game.money_short(sum), game.money_short(game.net_worth())])
	game.mega = {}
	# Stats: a young run's chart says when its line really starts.
	game.history = [[int(game.now()) - 100, 1.0, 1.0], [int(game.now()) - 50, 2.0, 1.0]]
	var stp = load("res://scripts/stats_page.gd").new()
	root.add_child(stp)
	await create_timer(0.1).timeout
	stp.refresh()
	_check(stp._starts.is_empty() or not String((stp._starts[0] as Label).text).contains("24 hours"), "r7: a new run's chart doesn't say 24 hours ago (%s)" % (stp._starts[0].text if not stp._starts.is_empty() else "none"))
	stp.queue_free()
	_new_game(game, true)
	game.cash = 1.0e12
	game.open_business("construction", "Sam's Builders")
	# Service all goes when tapped: the same double tap opens no row under it.
	var bp = load("res://scripts/business_page.gd").new()
	root.add_child(bp)
	await create_timer(0.1).timeout
	var opened := [0]
	bp.push_page.connect(func(p): opened[0] += 1; p.free())
	game.biz["construction"]["cond"] = 0.3
	bp._on_service_all()
	bp._office_row.pressed.emit()
	var at_once: int = opened[0]
	await create_timer(0.7).timeout
	bp._office_row.pressed.emit()
	_check(at_once == 0 and opened[0] == 1, "r7: a double tap on Service all doesn't open Head office (%d, %d)" % [at_once, opened[0]])
	bp.queue_free()
	game._tz_bias_min = int(Time.get_time_zone_from_system().get("bias", 0))
	game.sim_time = -1.0
	_new_game(game, true)
	await process_frame


func _r8(game) -> void:
	## r8: a player on their 3rd to 10th rebirth: every number shown is the number paid.
	# Items: "+X /h" is what completing the set really adds, boosts or not.
	for st in ["plain", "well kept", "x2", "x2, Holding"]:
		_new_game(game, true)
		game.sim_time = 1.8e9
		game.cash = 1.0e12
		for id in ["shop", "food", "taxi"]:
			game.open_business(id, "Sam " + id)
			game.biz[id]["units"] = 20
			game.biz[id]["cond"] = 0.75 if st == "plain" else 1.0
		game.props["0"] = {"imps": [false, false, false, false, false], "held": 0.0}
		if st.contains("x2"):
			game.ibost_until = game.sim_time + 3600.0
		if st.contains("Holding"):
			game.mergers["holding"] = true
		game.recalc()
		var was: float = game.income_per_hour
		var says: float = load("res://scripts/items_page.gd").gain_h(float(game.collection("watches")["bonus"]))
		for i in (game.collection("watches")["items"] as Array).size():
			game.items["watches:%d" % i] = true
		game.recalc()
		var add: float = game.income_per_hour - was
		_check(add > 0.0 and absf(says - add) <= add * 0.001, "r8 items: %s: a full set adds what Items says (%.2f, paid %.2f)" % [st, says, add])
	# Mastery: Everything names what it pays, and only that.
	_new_game(game, true)
	game.rebirth["mastery"] = {"all": 10}
	var all_on := ["income", "rent", "div", "tap"].map(func(k): return game.mastery_x(k) > 1.0)
	var all_words: String = load("res://scripts/mastery_page.gd").effect_text("all", 10)
	_check(all_on == [true, true, true, false] and all_words == "+10% companies, rent and dividends", "r8 mastery: Everything says what it multiplies (%s)" % all_words)
	# Stats: the best income and the chart hold the income the page shows, videos too.
	game.videos = [{"state": "live", "pot": 1.0e6, "age": 3600.0, "rpm": 5.0}]
	game._record_history()
	_check(game.income_shown_h() > game.income_per_hour and absf(float(game.history[-1][2]) - game.income_shown_h()) <= game.income_shown_h() * 1e-4, "r8 stats: the chart ends at the income shown (%s, %s)" % [str(game.history[-1][2]), str(game.income_shown_h())])
	game.videos = []
	# Season: a claimed prize shows no sum it didn't pay, and points stop at the top.
	_new_game(game, true)
	game._ensure_season()
	game.season["pts"] = 430.0
	game.season["got"] = [0]
	var st_txt: String = load("res://scripts/goals_page.gd").season_text()
	_check(st_txt.get_slice("\n", 0).ends_with("points: Cash  (got)"), "r8 season: a claimed prize names no sum (%s)" % st_txt.get_slice("\n", 0))
	# Rebirth: rakeback and a jackpot on their way count in the points shown.
	_new_game(game, true)
	game.sim_time = 1.8e9
	game.rebirth["count"] = 5
	game.counters["run_start_cash"] = 0.0
	game.cash = game.rebirth_at() * 1.5
	game.recalc()
	var bare: int = game.rebirth_pending()
	game._rake_roll()
	game.casino["rk"] = game.rebirth_at()
	game.casino["jp_due"] = game.rebirth_at()
	var shown: int = game.rebirth_pending()
	var paid: int = game.do_rebirth()
	_check(bare > 0 and shown > bare and shown == paid, "r8 rebirth: rakeback and jackpot waiting are in the points shown (%d, %d, paid %d)" % [bare, shown, paid])
	# A Race about to run out: never "+-16%".
	var rp8 = load("res://scripts/rebirth_page.gd")
	for i in Data.RUN_TWISTS.size():
		if String(Data.RUN_TWISTS[i]["id"]) == "race":
			game.counters["run_twist"] = float(i)
	game.cash = 2.0e12
	game.recalc()
	var fc8: Dictionary = game.rebirth_forecast()
	_check(int(fc8["later"]) < int(fc8["now"]) and rp8.short_line().begins_with("Waiting to ") and rp8.short_line().contains("no more points") and rp8.forecast_line().contains("(-") and not (rp8.short_line() + rp8.forecast_line()).contains("+-"),
		"r8 race: waiting past its time says so (%s | %s)" % [rp8.short_line(), rp8.forecast_line()])
	game.sim_time = -1.0
	_new_game(game, true)
