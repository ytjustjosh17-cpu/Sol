extends SceneTree
## The Bot Trader (1.8): its rules, and a long run on the real share market.
##   $G --headless --path . -s res://tests/bot_test.gd             (CI: rules, then 4 seeds x 30 days)
##   $G --headless --path . -s res://tests/bot_test.gd -- long     (BALANCE.md: 12 seeds x 90 days, every bot)
## Rules: it needs the Stocks app; a bot, an upgrade, a deposit and a
## withdrawal cost and pay exactly what they show; deposits stop at the size
## limit and while you owe; a deposit and withdraw loop never gains; the edge
## runs on paid time only (time away up to the away cap, nothing for a clock
## set back); the safety net is a real sale and a pause; a rebirth pays the
## balance back and gives the same points; a save, a restart and an old save
## keep it; its picks are its own random numbers (a restart can't re-roll).
## Long run: many bots on one market (5-minute steps, all time paid): each
## bot's average a day matches the average it shows, stays above zero and
## far below what companies pay, its worst day stays near the safety net,
## and with no edge it does no better than the market.

const SEEDS_QUICK := 4
const DAYS_QUICK := 30
const SEEDS_LONG := 12
const DAYS_LONG := 90
const STEP_MIN := 5
const AVG_TOL := 0.012        # quick run: measured average within 1.2 points a day of the shown one
const AVG_TOL_LONG := 0.006
const COMPANY_DAY := 0.25     # the slowest best company buy in the robot pays back in about 90 h: 26% a day
const NET_SLACK := 0.08       # a news jump inside one market step can carry a day past the net

var fails := 0
var g


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _fresh(sd := 7) -> void:
	seed(sd)
	g._tap_rng.seed = sd
	g._news_rng.seed = sd + 1
	g.reset_game(true)
	g.unlock_all()   # C1: the bank (loans) is open, as in a game past £50K
	g.sim_time = 1.7e9
	g.started_at = g.sim_time
	g.recalc()


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	var long := OS.get_cmdline_user_args().has("long")
	if not long:
		_rules()
		_paid_time()
		_net()
		_rebirth()
		_saves()
		await _cheats()
	_long_run(SEEDS_LONG if long else SEEDS_QUICK, DAYS_LONG if long else DAYS_QUICK, long)
	g.sim_time = -1.0
	g.reset_game(true)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# ---- rules -------------------------------------------------------------------

func _rules() -> void:
	_fresh()
	g.cash = 1.0e7
	_ok(g.bot_block_reason() == "Needs a PC" and not g.buy_bot() and not g.bot_owned(), "bot: needs the PC and the Stocks app (%s)" % g.bot_block_reason())
	g._pc_grant(["stocks"])
	var p: float = g.bot_price()
	var c0: float = g.cash
	_ok(g.buy_bot() and g.bot_tier() == 1 and absf(c0 - g.cash - p) < 0.01 and g.bot_name() == "Starter", "bot: the Starter costs what it shows (%s)" % g.money_short(p))
	_ok(g.bot_price() > p * 10.0 and g.bot_price(3) > g.bot_price(2) * 10.0 and g.bot_price(4) > g.bot_price(3) * 10.0, "bot: better bots cost much more (%s, %s, %s)" % [g.money_short(g.bot_price(2)), g.money_short(g.bot_price(3)), g.money_short(g.bot_price(4))])
	# Upgrades: dearer at each level, paid as shown (1.12.x: set prices, up to £100B).
	g.cash = 1.0e12
	var ups_ok := true
	for k in Data.BOT_UP_ORDER:
		var last := 0.0
		while g.bot_up_level(k) < g.bot_up_max(k):
			var up: float = g.bot_up_price(k)
			var cb: float = g.cash
			if up <= last or not g.buy_bot_up(k) or absf(cb - g.cash - up) > 0.01:
				ups_ok = false
			last = up
		if g.bot_up_price(k) != 0.0 or g.buy_bot_up(k):
			ups_ok = false
	_ok(ups_ok, "bot: every upgrade costs what it shows, dearer at each level, none past the top")
	_ok(g.bot_strat() == 2 and g.bot_set_strat(0) and g.bot_strat() == 0 and not g.bot_set_strat(3), "bot: strategies bought can be switched")
	g.bot["ups"]["size"] = 0
	# Deposits: up to the size limit, never past it.
	var cap: float = g.bot_cap()
	c0 = g.cash
	_ok(g.bot_deposit(cap * 3.0) and absf(c0 - g.cash - cap) < 0.01 and g.bot_value() <= cap + 0.01 and g.bot_room() < cap * Data.SELL_SPREAD, "bot: a deposit stops at the size limit (%s)" % g.money_short(cap))
	var inv: float = g.bot_invested()
	_ok(inv > 0.0 and absf(inv / maxf(1.0, g.bot_value()) - g.bot_invest_share()) < 0.02, "bot: a deposit buys shares at once, its strategy's share (%.0f%%)" % (inv / maxf(1.0, g.bot_value()) * 100.0))
	_ok(absf(g.bot_profit() - (g.bot_value() - cap)) < 0.01 and g.bot_profit() <= 0.0 and g.bot_profit() > -cap * Data.SELL_SPREAD, "bot: the balance is what selling now pays (the spread: %s)" % g.money_short(g.bot_profit()))
	# Withdraw part: exactly the amount asked.
	c0 = g.cash
	var v0: float = g.bot_value()
	var got: float = g.bot_withdraw(v0 * 0.5)
	_ok(absf(got - v0 * 0.5) < 0.01 and absf(g.cash - c0 - got) < 0.01 and absf(g.bot_value() - v0 * 0.5) < 0.01, "bot: a part withdrawal pays exactly what was asked (%s)" % g.money_short(got))
	# Withdraw all: exactly the balance shown.
	v0 = g.bot_value()
	c0 = g.cash
	got = g.bot_withdraw(INF)
	_ok(absf(got - v0) < 0.01 and absf(g.cash - c0 - v0) < 0.01 and g.bot_value() < 0.01 and (g.bot["hold"] as Dictionary).is_empty(), "bot: withdrawing all pays the balance shown (%s)" % g.money_short(got))
	# A deposit and withdraw loop never gains.
	c0 = g.cash
	for i in 20:
		g.bot_deposit(cap)
		g.bot_withdraw(INF)
	_ok(g.cash <= c0 + 0.01, "bot: twenty deposit and withdraw loops never gain (lost %s)" % g.money_short(c0 - g.cash))
	# 1.8 play test: a part withdrawal that sells shares (90% of a Bold bot,
	# past its cash) paid the sale twice. Each strategy, part loops never gain.
	for st in 3:
		g.bot_set_strat(st)
		c0 = g.cash
		var pv_ok := true
		for i in 10:
			g.bot_deposit(cap)
			var pv: float = g.bot_value()
			var pc: float = g.cash
			var pg: float = g.bot_withdraw(pv * 0.9)
			if absf(pg - pv * 0.9) > 0.01 or absf(g.cash - pc - pg) > 0.01 or absf(g.bot_value() - pv * 0.1) > 0.01:
				pv_ok = false
			g.bot_withdraw(INF)
		_ok(pv_ok and g.cash <= c0 + 0.01, "bot: a part withdrawal that sells shares pays exactly what was asked, loops never gain (strategy %d, lost %s)" % [st, g.money_short(c0 - g.cash)])
	# Taking money out on a down day leaves today's percentage as it was (the
	# pounds were taken off the day's start, so the safety net sold the rest).
	g.bot_set_strat(1)
	g.bot_deposit(cap)
	g.bot["day_v"] = g.bot_value() / 0.97   # down 3% today, inside the net (4% at its safest)
	var day0: float = g.bot_day_pct()
	g.bot_withdraw(g.bot_value() * 0.9)
	var day1: float = g.bot_day_pct()
	g._bot_watch()
	_ok(absf(day1 - day0) < 0.01 and not g.bot_paused(), "bot: a withdrawal on a down day keeps today's %% (%.1f%% then %.1f%%) and never trips the safety net" % [day0, day1])
	g.bot["paused"] = false
	g.bot_withdraw(INF)
	_ok(float(g.bot["day_v"]) == 0.0, "bot: withdrawing all leaves no day's start behind (%.2f)" % float(g.bot["day_v"]))
	# Borrow or save, never both.
	_ok(g.take_loan(g.loan_limit() * 0.5) and g.bot_deposit_reason() == "Pay off your loan first" and not g.bot_deposit(1000.0), "bot: no deposits while you owe the bank")
	g.bank["loan"] = {}
	# Its picks come from its own random numbers: the shared ones don't move.
	seed(99)
	var r0 := randf()
	seed(99)
	g.bot_deposit(cap)
	g._bot_step()
	_ok(is_equal_approx(randf(), r0), "bot: trading never draws the shared random numbers (the market and the robot stay as they were)")
	g.bot_withdraw(INF)


func _paid_time() -> void:
	## The edge runs on paid time only: time away pays up to the away cap,
	## a clock set back pays nothing.
	_fresh()
	g._pc_grant(["stocks"])
	g.cash = 1.0e7
	g.buy_bot()
	g.bot_deposit(g.bot_cap())
	var e0: float = float(g.bot["edge_paid"])
	var c0: float = float(g.bot["clock"])
	var inv: float = g.bot_invested()
	g.sim_time += 3.0 * 86400.0
	g.apply_offline(3.0 * 86400.0)
	var paid_h: float = (float(g.bot["clock"]) - c0) / 3600.0
	_ok(absf(paid_h - g.offline_cap_h()) < 0.01, "bot: three days away count %.1f h, the away cap (%.1f h)" % [paid_h, g.offline_cap_h()])
	var want: float = inv * g.bot_edge_day() * paid_h / 24.0
	var e1: float = float(g.bot["edge_paid"]) - e0
	_ok(e1 > 0.0 and e1 < want * 1.3 + 1.0, "bot: its edge pays for the capped hours only (%s, about %s)" % [g.money_short(e1), g.money_short(want)])
	var parked := false
	for it in g.bot_trades():
		parked = parked or String(it.get("text", "")).begins_with("Waited in cash")
	_ok(parked and not (g.bot["hold"] as Dictionary).is_empty(), "bot: past the away cap it waited in cash (no market drift for unpaid time), then bought back on paid time")
	var keep_c: float = float(g.bot["clock"])
	var keep_e: float = float(g.bot["edge_paid"])
	g.sim_time -= 86400.0
	g.advance(-86400.0)
	g.apply_offline(-86400.0)
	_ok(float(g.bot["clock"]) == keep_c and float(g.bot["edge_paid"]) == keep_e, "bot: a clock set back pays and trades nothing")


func _net() -> void:
	## A day that falls past the net sells everything at the price then and
	## pauses until the next trading day.
	_fresh()
	g._pc_grant(["stocks"])
	g.cash = 1.0e7
	g.buy_bot()
	g.bot_deposit(g.bot_cap())
	var v0: float = g.bot_value()
	for sym in (g.bot["hold"] as Dictionary).keys():
		g.prices[sym] = g.price(sym) * 0.6   # a crash
	var crashed: float = g.bot_value()
	g._bot_watch()
	_ok(g.bot_paused() and (g.bot["hold"] as Dictionary).is_empty() and absf(g.bot_value() - crashed) < 0.01 and int(g.bot["nets"]) == 1,
		"bot: past the net it sells everything at the price then and pauses (%s of %s)" % [g.money_short(crashed), g.money_short(v0)])
	_ok(g.bot_status().begins_with("Safety net"), "bot: and says so (%s)" % g.bot_status())
	g._bot_tick(3600.0)
	_ok(g.bot_paused() and (g.bot["hold"] as Dictionary).is_empty(), "bot: paused, it doesn't trade")
	g._bot_tick(g.bot_day_left_s() + 1.0)
	_ok(not g.bot_paused() and not (g.bot["hold"] as Dictionary).is_empty(), "bot: the next trading day it trades again")


func _rebirth() -> void:
	_fresh()
	g._pc_grant(["stocks"])
	g.cash = 2.0e10
	g.buy_bot()
	g.bot["ups"]["size"] = 3
	g.bot_deposit(g.bot_cap())
	g.cash += 1.0e10 - g.run_gain() + 5.0e9   # enough for a rebirth
	g.recalc()
	var pend: int = g.rebirth_pending()
	var nw: float = g.net_worth()
	var bal: float = g.bot_value()
	g._bot_rebirth()
	_ok(bal > 0.0 and absf(g.net_worth() - nw) < 0.01 * maxf(1.0, nw * 1e-9) and g.rebirth_pending() == pend, "bot: paying it back changes neither net worth nor the rebirth's points (%d)" % pend)
	g.bot_deposit(g.bot_cap())
	var before: int = int(g.rebirth.get("earned", 0))
	var got: int = g.do_rebirth()
	_ok(got == pend and int(g.rebirth["earned"]) == before + got and not g.bot_owned() and g.bot_value() == 0.0, "bot: a rebirth pays its balance back first, then the bot starts again")


func _saves() -> void:
	_fresh()
	g._pc_grant(["stocks"])
	g.cash = 1.0e7
	g.buy_bot()
	g.buy_bot_up("strat")
	g.bot_deposit(g.bot_cap())
	g._bot_tick(7.0 * 3600.0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict()))
	var keep: Dictionary = g.bot.duplicate(true)
	var cl: Dictionary = g.bot_clean(d["bot"])
	var same := int(cl["tier"]) == int(keep["tier"]) and int(cl["strat"]) == int(keep["strat"]) and absf(float(cl["cash"]) - float(keep["cash"])) < 1e-6 \
		and (cl["hold"] as Dictionary).size() == (keep["hold"] as Dictionary).size() and int(cl["steps"]) == int(keep["steps"]) and int(cl["seed"]) == int(keep["seed"]) \
		and absf(float(cl["clock"]) - float(keep["clock"])) < 1e-6 and JSON.stringify(cl["ups"]) == JSON.stringify(g.bot_clean(keep)["ups"])
	for sym in (keep["hold"] as Dictionary).keys():
		same = same and absf(float(cl["hold"].get(sym, 0.0)) - float(keep["hold"][sym])) < 1e-9 * float(keep["hold"][sym])
	_ok(same, "bot: a save keeps it whole")
	# A restart can't re-roll a pick: the same record makes the same trades.
	g.bot = g.bot_clean(keep.duplicate(true))
	g.bot["next"] = 0.0
	g._bot_tick(1.0)
	var a := JSON.stringify(g.bot["hold"])
	g.bot = g.bot_clean(keep.duplicate(true))
	g.bot["next"] = 0.0
	g._bot_tick(1.0)
	_ok(JSON.stringify(g.bot["hold"]) == a, "bot: reloaded, it makes the same trades")
	var old: Dictionary = d.duplicate(true)
	old.erase("bot")
	old["version"] = 32
	var m: Dictionary = g._migrate(old)
	_ok(int(m["version"]) >= 35 and m.has("bot") and not g.bot_clean(m["bot"]).is_empty() and int(g.bot_clean(m["bot"])["tier"]) == 0, "bot: a v32 save loads with no bot")
	var bad := {"tier": 9, "hold": {"XXX": 5.0, "NRV": -3.0, "OSB": "x"}, "cash": NAN, "strat": 7, "ups": {"strat": 1, "size": 99}}
	var bc: Dictionary = g.bot_clean(bad)
	_ok(int(bc["tier"]) == Data.BOTS.size() and (bc["hold"] as Dictionary).is_empty() and float(bc["cash"]) == 0.0 and int(bc["strat"]) == 1 and int(bc["ups"]["size"]) == 3, "bot: a damaged record loads safely")
	_ok("bot" in g.REBIRTH_RESET and not "bot" in g.REBIRTH_KEEP, "bot: a rebirth resets it (after paying it back)")


func _cheats() -> void:
	## The cheat-finder's tries: a strategy switch trades nothing at once, a
	## backup older than a deposit can't come back, and a restart keeps the
	## bot as the market left it.
	_fresh()
	g._pc_grant(["stocks"])
	g.cash = 1.0e7
	g.buy_bot()
	g.buy_bot_up("strat")
	g.bot_deposit(g.bot_cap())
	var h0 := JSON.stringify(g.bot["hold"])
	var c0: float = float(g.bot["cash"])
	g.bot_set_strat(1)
	g.bot_set_strat(0)
	g.bot_set_strat(1)
	_ok(JSON.stringify(g.bot["hold"]) == h0 and float(g.bot["cash"]) == c0, "bot: switching strategy back and forth trades nothing (it waits for the next trade)")
	# Backup, deposit, restore: refused (the restore guard marks a deposit as a trade).
	var keep_t: float = g.sim_time
	g.sim_time = -1.0
	var keep_guard: bool = g.restore_guard
	g.restore_guard = true
	var code: String = g.backup_code()
	await create_timer(1.1).timeout   # the code's second and the deposit's differ
	g.bot_withdraw(INF)
	_ok(not g.restore_code(code) and g.restore_error.contains("trade"), "bot: a backup from before a withdrawal can't be restored (%s)" % g.restore_error)
	g.restore_guard = keep_guard
	g.sim_time = keep_t
	# The edge counts only time the game pays: an hour of play pays an hour.
	g.bot_deposit(g.bot_cap())
	var e0: float = float(g.bot["edge_paid"])
	var inv: float = g.bot_invested()
	g.advance(3600.0)
	var e1: float = float(g.bot["edge_paid"]) - e0
	_ok(absf(e1 - inv * g.bot_edge_day() / 24.0) < inv * g.bot_edge_day() / 24.0 * 0.2 + 0.01, "bot: an hour of play pays an hour of edge (%s)" % g.money_short(e1))


# ---- the long run -------------------------------------------------------------

func _long_run(seeds: int, days: int, long: bool) -> void:
	## Many bots side by side on one market. Each has its own record; the
	## market never sees them (they draw no shared random numbers).
	var cfgs: Array = []   # [label, tier, strat, res, net, edge off]
	for t in ([1, 2, 3, 4] if long else [1, 4]):
		for s in 3:
			for r in ([0, 3] if long or t == 4 else [0]):
				cfgs.append(["%s %s R%d" % [Data.BOTS[t - 1]["name"], Data.BOT_STRATS[s]["name"], r], t, s, r, 0, false])
	cfgs.append(["Quant Bold R3, no edge", 4, 2, 3, 0, true])
	cfgs.append(["Quant Bold R3, net 3", 4, 2, 3, 3, false])
	var stats := []
	for c in cfgs:
		stats.append({"days": [], "weeks": [], "low": 1.0, "nets": 0})
	for sd in seeds:
		_fresh(1000 + sd)
		g._pc_grant(["stocks"])
		var bots: Array = []
		var vals: Array = []
		for ci in cfgs.size():
			var c: Array = cfgs[ci]
			var b: Dictionary = g.bot_default()
			b["tier"] = c[1]
			b["strat"] = c[2]
			b["ups"] = {"strat": 2, "net": c[4], "res": c[3], "size": 0}
			b["seed"] = 77 + sd * 131 + ci
			g.bot = b
			g.cash = 1.0e6
			g.bot_deposit(40000.0)
			bots.append(g.bot)
			vals.append([g.bot_value()])
		# A size limit far over what any bot here reaches, so the averages are
		# the bots' own, not cash waiting over the limit (nothing below
		# recalculates income, so this holds for the run).
		g._income_parts["plain"] = 1.0e12
		var steps := days * 1440 / STEP_MIN
		var no_edge: Dictionary = {}
		for i in steps:
			g.counters["market_ticks"] = int(g.counters.get("market_ticks", 0)) + STEP_MIN
			g.sim_time += STEP_MIN * 60.0
			g._market_tick(STEP_MIN)
			for ci in bots.size():
				g.bot = bots[ci]
				g._bot_watch()
				if bool(cfgs[ci][5]):
					# No edge: the same bot with its edge taken off again.
					var e0 := float(g.bot["edge_paid"])
					g._bot_tick(STEP_MIN * 60.0)
					var add := float(g.bot["edge_paid"]) - e0
					var inv: float = g.bot_invested()
					if add > 0.0 and inv > 0.0:
						var f := 1.0 - add / inv / (1.0 + add / inv)
						for sym in (g.bot["hold"] as Dictionary).keys():
							g.bot["hold"][sym] = float(g.bot["hold"][sym]) * f
				else:
					g._bot_tick(STEP_MIN * 60.0)
				if (i + 1) % (1440 / STEP_MIN) == 0:
					(vals[ci] as Array).append(g.bot_value())
		for ci in bots.size():
			var v: Array = vals[ci]
			var st: Dictionary = stats[ci]
			for k in range(1, v.size()):
				(st["days"] as Array).append(float(v[k]) / float(v[k - 1]) - 1.0)
				st["low"] = minf(float(st["low"]), float(v[k]) / float(v[0]))
			for k in range(7, v.size(), 7):
				(st["weeks"] as Array).append(float(v[k]) / float(v[k - 7]) - 1.0)
			st["nets"] = int(st["nets"]) + int(bots[ci]["nets"])
	print("Bot Trader, %d seeds x %d days (all time paid), a day as a share of the balance:" % [seeds, days])
	print("  %-28s %7s %7s %7s %6s %8s %9s %7s %7s %5s" % ["bot", "shown", "mean", "median", "sd", "worst", "worst wk", "lose d", "lose wk", "nets"])
	var tol := AVG_TOL_LONG if long else AVG_TOL
	var res := {}
	for ci in cfgs.size():
		var c: Array = cfgs[ci]
		var st: Dictionary = stats[ci]
		var dd: Array = st["days"]
		var ww: Array = st["weeks"]
		var shown: float = g.bot_avg_day(c[1], c[2], c[3])
		if bool(c[5]):
			shown -= g.bot_invest_share(c[2]) * g.bot_edge_day(c[1], c[3])
		var mean := _mean(dd)
		var lose_d := float(dd.filter(func(x): return x < 0.0).size()) / maxf(1.0, dd.size())
		var lose_w := float(ww.filter(func(x): return x < 0.0).size()) / maxf(1.0, ww.size())
		res[c[0]] = {"mean": mean, "worst": dd.min(), "shown": shown, "low": float(st["low"]), "net": c[4]}
		print("  %-28s %6.2f%% %6.2f%% %6.2f%% %5.2f%% %7.1f%% %8.1f%% %6.0f%% %6.0f%% %5d" % [c[0], shown * 100.0, mean * 100.0, _median(dd) * 100.0,
			_sd(dd) * 100.0, float(dd.min()) * 100.0, float(ww.min() if not ww.is_empty() else 0.0) * 100.0, lose_d * 100.0, lose_w * 100.0, int(st["nets"])])
	var avg_ok := true
	var why := ""
	for k in res.keys():
		var r: Dictionary = res[k]
		# Long: within 0.25 points or a fifth of the shown average, whichever is more.
		var lim: float = maxf(0.0025, 0.2 * float(r["shown"])) if long else tol
		if absf(float(r["mean"]) - float(r["shown"])) > lim:
			avg_ok = false
			why += "%s %.2f%% shown %.2f%%; " % [k, float(r["mean"]) * 100.0, float(r["shown"]) * 100.0]
	_ok(avg_ok, "bot: each bot's average a day is the one it shows (within %s) %s" % ["0.25 points or a fifth" if long else "%.1f points" % (tol * 100.0), why])
	# A bolder strategy has a higher average, for every bot run here.
	var order_ok := true
	var owhy := ""
	for t in range(1, Data.BOTS.size() + 1):
		for r in [0, 3]:
			var ks: Array = []
			for st in 3:
				ks.append("%s %s R%d" % [Data.BOTS[t - 1]["name"], Data.BOT_STRATS[st]["name"], r])
			if res.has(ks[0]) and res.has(ks[1]) and res.has(ks[2]):
				var m: Array = [float(res[ks[0]]["mean"]), float(res[ks[1]]["mean"]), float(res[ks[2]]["mean"])]
				# The short CI run is too lucky to rank Balanced against Bold; the long one does.
				if not (m[0] < m[2] and (not long or (m[0] < m[1] and m[1] < m[2]))):
					order_ok = false
					owhy += "%s: %.2f / %.2f / %.2f; " % [ks[0].get_slice(" ", 0) + " R%d" % r, m[0] * 100.0, m[1] * 100.0, m[2] * 100.0]
	_ok(order_ok, "bot: %s %s" % ["Careful, Balanced and Bold average more in that order" if long else "Bold averages more than Careful", owhy])
	var pos := true
	var below := true
	var net_ok := true
	var keeps := true
	for k in res.keys():
		var r: Dictionary = res[k]
		pos = pos and (String(k).ends_with("no edge") or float(r["mean"]) > 0.0)
		below = below and float(r["mean"]) < COMPANY_DAY / 3.0
		net_ok = net_ok and float(r["worst"]) > -(g.bot_net_share(int(r["net"])) + NET_SLACK)
		keeps = keeps and float(r["low"]) > 0.4
	_ok(pos, "bot: every bot gains on average (more than money past the bank's full-rate line, which earns nothing)")
	_ok(below, "bot: every bot's average is far below what companies pay (under a third of %.0f%% a day)" % (COMPANY_DAY * 100.0))
	_ok(net_ok, "bot: no day loses much past the safety net (a news jump inside a step at most)")
	_ok(keeps, "bot: no bot ever falls under 40% of what went in")
	var top: Dictionary = res["Quant Bold R3"]
	var low: Dictionary = res["Starter Careful R0"]
	_ok(float(top["mean"]) > float(low["mean"]), "bot: the best bot does better than the first on average")
	# Above the bank at full size: the top bot at its biggest pays more an
	# hour than full savings can (BANK_CAP of base income).
	var top_h: float = g.bot_avg_day(4, 2, 3) * Data.BOT_SIZE_H[Data.BOT_SIZE_H.size() - 1] / 24.0
	_ok(top_h > Data.BANK_CAP, "bot: the best bot at full size pays %.1f%% of base income an hour, more than full savings (%.0f%%)" % [top_h * 100.0, Data.BANK_CAP * 100.0])


static func _mean(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += float(x)
	return s / maxf(1.0, a.size())


static func _median(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return float(b[b.size() / 2])


static func _sd(a: Array) -> float:
	var m := _mean(a)
	var s := 0.0
	for x in a:
		s += (float(x) - m) * (float(x) - m)
	return sqrt(s / maxf(1.0, a.size()))
