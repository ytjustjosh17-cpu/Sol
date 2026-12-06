extends SceneTree
## Stress test: spam, odd input, clock changes, a year away, huge numbers.
var fails := 0
func _ok(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c: fails += 1
func _initialize() -> void:
	create_timer(400.0).timeout.connect(func():
		print("FAIL  test timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()
func _sane() -> bool:
	for k in Data.STOCKS + Data.COINS:
		var p: float = root.get_node("Game").price(k[0])
		if is_nan(p) or is_inf(p) or p <= 0.0 or p > float(k[2]) * 1000.0 or p < float(k[2]) / 1000.0:
			print("   bad price ", k[0], " ", p)
			return false
	return true
func _run() -> void:
	var g = root.get_node("Game")
	seed(42)
	g.reset_game()
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g.cash = 1000.0
	for i in 2000:
		g.buy_asset("coin", "PEPE", 0.37)
	_ok(g.cash >= 0.0, "spam-buying 2000 times never goes below $0 (cash %.2f)" % g.cash)
	_ok(not g.buy_asset("share", "NRV", -50.0), "negative buy refused")
	_ok(not g.buy_asset("share", "NRV", 1e12), "buy more than cash refused")
	_ok(not g.buy_asset("share", "NOPE", 10.0), "unknown symbol refused")
	var c0: float = g.cash
	_ok(g.sell_asset("coin", "PEPE", 5.0) >= 0.0 and g.holding(g.coins, "PEPE") == 0.0, "sell fraction above 1 clamps to all")
	_ok(g.sell_asset("coin", "PEPE", -1.0) == 0.0, "negative sell does nothing")
	_ok(not g.stake("SOL", 1.0), "stake with no coins refused")
	g.buy_asset("coin", "SOL", 100.0)
	_ok(not g.stake("SOL", 0.0), "stake zero refused")
	g.stake("SOL", 1.0)
	_ok(not g.unstake("SOL") and not g.unstake("SOL"), "double unlock early refused")
	# Phone clock set back two days.
	g.sim_time = g.now() - 2 * 86400.0
	var st: float = g.staked("SOL")
	g.advance(-50.0)
	g.apply_offline(-3600.0)
	_ok(g.staked("SOL") >= st and g.cash >= 0.0 and _sane(), "clock going backwards breaks nothing")
	# 1.4: days kept on shares and property never pass their limits, and odd
	# time steps leave them alone.
	g.cash += 1.0e6
	g.buy_asset("share", "NRV", 1000.0)
	g.buy_property(0)
	var held0: float = g.share_held_days("NRV")
	g._accrue(NAN)
	g._accrue(-86400.0)
	g._accrue(INF)
	_ok(g.share_held_days("NRV") == held0 and g.prop_held_days(0) == 0.0, "1.4: NaN, negative or endless time ages nothing")
	# A year away, in weekly chunks.
	var calib0 := _calib_ms()
	var t := Time.get_ticks_msec()
	_year_away(g)
	var took := Time.get_ticks_msec() - t
	_ok(_sane(), "prices stay sensible after a year away")
	_ok(g.share_held_days("NRV") <= Data.SHARE_HOLD_DAYS and g.prop_held_days(0) <= Data.PROP_GROW_DAYS and is_finite(g.dividends_per_hour()) and is_finite(g.prop_rent(0)), "1.4: a year away keeps days kept within their limits (%.1f, %.1f)" % [g.share_held_days("NRV"), g.prop_held_days(0)])
	# The 15 s limit is for a quiet machine. A busy one (other test lanes,
	# helpers rendering) runs everything slower, so scale the limit by a
	# fixed CPU loop (about 80 ms when quiet), timed just before and just
	# after, keeping the slower: the load can change during the year. Never
	# below 15 s. Over the limit, one more year is timed and the faster
	# counts: a real slowdown is slow both times, a burst of load is not.
	var limit := 15000.0 * maxf(1.0, maxf(calib0, _calib_ms()) / 80.0)
	if took >= limit:
		print("INFO  a year of catch-up took %d ms (limit %d ms): timing it once more" % [took, int(limit)])
		calib0 = _calib_ms()
		t = Time.get_ticks_msec()
		_year_away(g)
		var took2 := Time.get_ticks_msec() - t
		var limit2 := 15000.0 * maxf(1.0, maxf(calib0, _calib_ms()) / 80.0)
		if float(took2) / limit2 < float(took) / limit:
			took = took2
			limit = limit2
	_ok(took < limit, "a year of catch-up is quick (%d ms, limit %d ms)" % [took, int(limit)])
	_ok(g.unstake("SOL"), "unlock works after time away")
	# A year of play minute by minute for one coin path (fast check on drift).
	var hourly := {"BTC": [], "SOL": [], "PEPE": []}
	for i in 60 * 24 * 30:
		g._market_tick()
		if i % 60 == 0:
			for sym in hourly.keys():
				hourly[sym].append(log(g.price(sym)))
	_ok(_sane(), "prices stay sensible after a month of live ticks")
	# 1.4: each coin's typical day matches what the game says, and low-risk
	# coins move less than wild ones.
	var rms := {}
	for sym in hourly.keys():
		var a: Array = hourly[sym]
		var s2 := 0.0
		for k in range(24, a.size()):
			s2 += pow(float(a[k]) - float(a[k - 24]), 2.0)
		rms[sym] = (exp(sqrt(s2 / float(a.size() - 24))) - 1.0) * 100.0
	var fits := true
	for sym in rms.keys():
		fits = fits and float(rms[sym]) > g.coin_day_swing(sym) * 0.4 and float(rms[sym]) < g.coin_day_swing(sym) * 2.5
	_ok(fits and float(rms["BTC"]) < float(rms["PEPE"]), "1.4: coins move about as much a day as they say (BTC %.0f%% vs %.0f%%, SOL %.0f%% vs %.0f%%, PEPE %.0f%% vs %.0f%%)" % [rms["BTC"], g.coin_day_swing("BTC"), rms["SOL"], g.coin_day_swing("SOL"), rms["PEPE"], g.coin_day_swing("PEPE")])
	_ok(g.money_short(1e18) != "" and g.money_short(1e30) != "", "huge numbers format (%s)" % g.money_short(1e30))
	_endless(g)
	g.save_game()
	g.load_game()
	_ok(_sane() and g.news.size() <= g.NEWS_MAX, "save and load after stress")
	g.sim_time = -1.0
	g.reset_game()
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _endless(g) -> void:
	## 1.4 fix: the whole tree owned (so no rebirth is ever offered), every
	## company full, and 400 days of reinvesting all cash in shares twice a
	## day. Before the dividend cap, net worth overflowed to NaN on day 91.
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g.sim_time = 1.8e9
	for n in RebirthTree.nodes():
		g.rebirth["nodes"][String(n["id"])] = true
	g._rb_cache = {}
	for b in g.businesses():
		g.cash = 1.0e30
		g.open_business(b["id"], "Endless " + String(b["id"]))
		g.biz[b["id"]]["stage"] = Data.MAX_STAGE
		g.biz[b["id"]]["units"] = Data.MAX_STAGE * Data.UNITS_PER_STAGE
	g.cash = 1.0e12
	g.div_reinvest = true
	g.recalc()
	var worst := 0.0
	for k in 800:
		g.sim_time += 12.0 * 3600.0
		g.apply_offline(12.0 * 3600.0)
		g.buy_asset("share", "NRV" if k % 2 == 0 else "RDR", g.cash * 0.9)
		worst = maxf(worst, g.dividends_per_hour() / maxf(1.0, g.business_per_hour()))
	var nw: float = g.net_worth()
	_ok(is_finite(nw) and is_finite(g.cash) and is_finite(g.income_per_hour) and nw < g.MONEY_MAX, "1.4: 400 days with the whole tree and no rebirth stay finite (worth %s)" % g.money_short(nw))
	_ok(Data.DIV_CAP <= 1.0 and worst <= Data.DIV_CAP * 1.0001, "1.4: dividends never pass %d%% of company income (at most %.2f)" % [int(Data.DIV_CAP * 100.0), worst])
	var txt: String = g.save_json()
	var back = JSON.parse_string(txt)
	_ok(typeof(back) == TYPE_DICTIONARY and is_equal_approx(float(back["cash"]), g.cash), "1.4: and the save round-trips")
	# A damaged save with inf or NaN in it loads repaired.
	_ok(g._finite({"a": INF, "b": NAN, "c": [-INF]}).hash() == {"a": g.MONEY_MAX, "b": 0.0, "c": [-g.MONEY_MAX]}.hash() and g.safe_money(NAN) == 0.0, "1.4: inf becomes the largest figure and NaN 0 on save and load")
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps


func _year_away(g) -> void:
	for w in 52:
		g.sim_time += 7 * 86400.0
		g.apply_offline(7 * 86400.0)


func _calib_ms() -> float:
	## Time a fixed loop twice and keep the faster run (machine speed right now).
	var best := INF
	for k in 2:
		var t := Time.get_ticks_msec()
		var x := 0.0
		for i in 2000000:
			x += sqrt(float(i)) * 0.5
		best = minf(best, float(Time.get_ticks_msec() - t) + (0.0 if x > 0.0 else 1.0))
	return best
