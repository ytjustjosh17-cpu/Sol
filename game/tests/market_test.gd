extends SceneTree
## Market fairness: after crash news, pump news, a big dip or a price alert,
## prices should not reliably bounce, and other coins should not follow a big
## Bitcoin move later (that would let trading beat owning companies).
## Runs the market minute by minute for DAYS days on three seeds and compares
## the average return after each event with the plain average return.
## 1.7 step 3: a mood bot trades on the mood banner with the real Buy and Sell
## for DAYS x 20 days (15-minute steps) and must not beat holding; the
## halving and the moods can't be moved with the clock or a backup; the
## numbers the Coin Wallet shows are the numbers used; v29 saves migrate.
## 1.7 H1: a coin is a fair bet in money (its expected price stays flat), so
## event returns are compared in money against the coin's own normal, a
## spread of coins rebalanced every day must not beat cash, and a coin held
## alone must not drift to nothing within weeks.
## Usage: $G --headless --path . -s res://tests/market_test.gd [-- days]

const HORIZONS := [360, 1440, 4320]   # 6 h, 24 h, 72 h in minutes
const LIMITS := [0.03, 0.05, 0.08]    # largest allowed edge in log return
const LEAD_H := [15, 60]              # minutes after a big Bitcoin move
const LEAD_LIMIT := 0.003             # alt coins may not follow it later by more than 0.3%
const BOT_LIMIT := 0.05               # a mood bot's edge a day held, at most 5% (log)...
const BOT_SE := 4.0                   # ...or 4 standard errors when the luck is that wide
const DIP_DROP := 0.4                 # a dip: this far under the coin's own high...
const DIP_LOOK_H := 168               # ...of the last week (hours)
const SPREAD_LIMIT := 0.003           # H1: a spread of coins rebalanced daily beats cash by at most 0.3% a day (log)
const HOLD_60_MIN := 0.07             # H1: a coin held alone keeps at least this much over 60 days on its typical path (1.8 calmer moods: x0.09 measured; was 0.04 for x0.06)...
const HOLD_60_BTC := 0.65             # ...and Bitcoin this much (1.8: x0.77 measured, was 0.5 for x0.64)

var fails := 0
var coin_drift := {}   # H1: coin -> its typical log move a minute, from the mood bot's long run (other seeds)


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var g = root.get_node("Game")
	var days := 20
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		days = int(args[0])
	_mood_bot(g, days * 20)   # first: it measures each coin's typical drift for _events
	_events(g, days)
	_clock(g)
	_numbers(g)
	_old_save(g)
	g.sim_time = -1.0
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _fresh(g, sd: int) -> void:
	## A new market on this seed. The start time differs per seed, so each
	## has its own moods (they are seeded by the save, not the shared numbers).
	seed(sd)
	g.sim_time = 1.7e9 + float(sd) * 1.0e5
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g._quiet = true


func _tick(g, m := 1) -> void:
	g.sim_time += 60.0 * m
	g.counters["market_ticks"] = float(g.counters.get("market_ticks", 0)) + m
	g._market_tick(m)


func _events(g, days: int) -> void:
	var minutes := days * 1440
	var syms: Array = []
	for c in Data.COINS:
		syms.append(c[0])
	for s in Data.STOCKS:
		syms.append(s[0])
	var sums := {}   # kind -> [n, sum per horizon...]
	for kind in ["plain", "crash", "pump", "alert_over", "alert_under"]:
		sums[kind] = [0, 0.0, 0.0, 0.0]
	var lead := [0, 0.0, 0.0]   # cases, signed alt return after LEAD_H[0], [1]
	for sd in [11, 22, 33]:
		_fresh(g, sd)
		var hist := {}
		for s in syms:
			hist[s] = PackedFloat32Array()
		var events: Array = []   # [minute, sym, kind]
		var news_n := int(g.counters.get("news_total", 0))
		var seen := 0
		for t in minutes:
			_tick(g)
			for s in syms:
				hist[s].append(log(maxf(g.price(s), 1e-12)))
			# An alert bot: four coins always have one alert 10% over and one
			# 10% under today's price (both set again once one fires).
			if t % 60 == 0:
				for sy in ["BTC", "ETH", "DOGE", "PEPE"]:
					if g.alerts_for(sy).size() < 2:
						for al in g.alerts_for(sy):
							g.remove_alert(sy, float(al["at"]))
						g.add_alert(sy, g.alert_price(sy, 10.0))
						g.add_alert(sy, g.alert_price(sy, -10.0))
			var n2 := int(g.counters.get("news_total", 0))
			if n2 != news_n:
				# Every headline since the last step (an alert can come with news).
				for i in range(maxi(0, g.news.size() - (n2 - news_n)), g.news.size()):
					var it: Dictionary = g.news[i]
					var sy: String = it.get("sym", "")
					if not hist.has(sy):
						continue
					if it.has("alert"):
						events.append([t, sy, "alert_over" if bool(it.get("above", false)) else "alert_under"])
						seen += 1
					elif absf(float(it.get("pct", 0.0))) > 0.5 and not it.has("mine"):
						events.append([t, sy, "pump" if float(it["pct"]) > 0.0 else "crash"])
				news_n = n2
		g._quiet = false
		# Plain returns (every hour), shares together (1.7: a share's event is
		# measured against shares' normal). 1.7 H1: a coin's event is measured
		# against that coin's own typical drift, from the mood bot's long run
		# on other seeds: a fair coin's typical path drifts down by half its
		# variance, riskier coins faster. Dips are tested in that long run.
		var norm := {}
		var acc := [0, 0.0, 0.0, 0.0]
		for s in syms:
			if not g._coin(s).is_empty():
				norm[s] = [0.0]
				for hz in HORIZONS:
					norm[s].append(float(coin_drift.get(s, 0.0)) * float(hz))
				continue
			var h: PackedFloat32Array = hist[s]
			for t in range(0, minutes - HORIZONS[2], 60):
				_add(acc, h, t)
		var share_norm := [0.0, float(acc[1]) / float(acc[0]), float(acc[2]) / float(acc[0]), float(acc[3]) / float(acc[0])]
		for s in syms:
			if g._coin(s).is_empty():
				norm[s] = share_norm
		sums["plain"][0] = int(sums["plain"][0]) + int(acc[0])
		for e in events:
			if int(e[0]) + HORIZONS[2] < minutes:
				_add(sums[e[2]], hist[e[1]], int(e[0]), norm[e[1]])
		# Bitcoin leads in the same minute only: after Bitcoin moved 1% or
		# more in 15 minutes, the other coins (signed by its move) gain nothing more.
		var hb: PackedFloat32Array = hist["BTC"]
		for t in range(15, minutes - LEAD_H[1], 15):
			var mv: float = hb[t] - hb[t - 15]
			if absf(mv) < 0.01:
				continue
			for c in Data.COINS:
				if c[0] == "BTC":
					continue
				var h: PackedFloat32Array = hist[c[0]]
				lead[0] = int(lead[0]) + 1
				lead[1] = float(lead[1]) + signf(mv) * (h[t + LEAD_H[0]] - h[t])
				lead[2] = float(lead[2]) + signf(mv) * (h[t + LEAD_H[1]] - h[t])
		_ok(seen > 0, "seed %d: price alerts fired (%d)" % [sd, seen])
	# Price alerts: a bot buying when an "over" alert fires and selling on an
	# "under" one gains half the gap between the two (each coin's own drift
	# cancels out, so busy coins don't skew it).
	var ko: Array = sums["alert_over"]
	var ku: Array = sums["alert_under"]
	if int(ko[0]) >= 10 and int(ku[0]) >= 10:
		for i in 3:
			var gap: float = (ko[i + 1] / float(ko[0]) - ku[i + 1] / float(ku[0])) * 0.5
			_ok(absf(gap) < LIMITS[i], "price alerts: following them (buy over, sell under) gains %+.1f%% in %d h (%d and %d cases, limit %.0f%%)" % [gap * 100.0, HORIZONS[i] / 60, int(ko[0]), int(ku[0]), LIMITS[i] * 100.0])
	else:
		_ok(false, "price alerts fired too rarely to test (%d over, %d under)" % [int(ko[0]), int(ku[0])])
	for kind in ["crash", "pump"]:
		var k: Array = sums[kind]
		if int(k[0]) < 10:
			print("SKIP  %s: only %d cases" % [kind, int(k[0])])
			continue
		for i in 3:
			var edge: float = k[i + 1] / float(k[0])
			_ok(absf(edge) < LIMITS[i], "after %s, %d h return differs from normal by %+.1f%% (%d cases, limit %.0f%%)" % [kind, HORIZONS[i] / 60, edge * 100.0, int(k[0]), LIMITS[i] * 100.0])
	_ok(int(lead[0]) >= 50, "big Bitcoin moves to test the lead on (%d)" % int(lead[0]))
	if int(lead[0]) > 0:
		for i in 2:
			var e: float = float(lead[i + 1]) / float(lead[0])
			_ok(absf(e) < LEAD_LIMIT, "Bitcoin leads in the same minute only: other coins move %+.2f%% its way in the %d min after (limit %.1f%%)" % [e * 100.0, LEAD_H[i], LEAD_LIMIT * 100.0])


func _add(acc: Array, h: PackedFloat32Array, t: int, norm: Array = [0.0, 0.0, 0.0, 0.0]) -> void:
	## One case: the return after each horizon (log), less the normal for its
	## coin or share.
	acc[0] = int(acc[0]) + 1
	for i in 3:
		acc[i + 1] = float(acc[i + 1]) + (h[t + HORIZONS[i]] - h[t]) - float(norm[i + 1])


func _basket(g) -> float:
	## Equal money in every coin: the log of its value against the last step's.
	var v := 0.0
	for c in Data.COINS:
		v += g.price(c[0])
	return v


func _mood_bot(g, days: int) -> void:
	## Bots that read only the mood banner (Game.coin_mood()) and trade with
	## the real Buy and Sell, in 15-minute steps: the follower holds every
	## coin in a Bull run, the contrarian in a Crash, the calm one in Calm.
	## Each must not beat holding every coin, a day held, by more than luck.
	## Gross edges (no sale spread) per mood come from the same steps.
	var steps := days * 96
	var per := {}   # mood -> [steps, sum of basket log return, sum of squares]
	var all := [0, 0.0, 0.0]
	var bots := {"bull": [0.0, 0], "crash": [0.0, 0], "calm": [0.0, 0]}   # mood -> [log growth while in, steps in]
	var switches := 0
	var spread := [0, 0.0, 0.0]   # H1: days, sum and sum of squares of a daily-rebalanced spread's log growth
	var alone := {}   # H1: coin -> sum of daily log moves (its typical path)
	var dips := {}    # coin -> [cases, sum of log returns after each horizon]: DIP_DROP under its high of the last DIP_LOOK_H hours, a day apart
	for c in Data.COINS:
		alone[c[0]] = 0.0
		dips[c[0]] = [0, 0.0, 0.0, 0.0]
	for sd in [101, 202, 303]:
		_fresh(g, sd)
		var start := 1.0e9
		var mood: String = g.coin_mood()
		var prev: Dictionary = {}
		var day0: Dictionary = {}
		var hh := {}   # coin -> log price every hour
		for c in Data.COINS:
			prev[c[0]] = g.price(c[0])
			day0[c[0]] = g.price(c[0])
			hh[c[0]] = PackedFloat32Array()
		for i in steps:
			var r := 0.0
			_tick(g, 15)
			if i % 4 == 3:
				for c in Data.COINS:
					hh[c[0]].append(log(g.price(c[0])))
			if i % 96 == 95:
				# A day: equal money in every coin at its start, then sold.
				var dr := 0.0
				for c in Data.COINS:
					dr += g.price(c[0]) / float(day0[c[0]])
					alone[c[0]] = float(alone[c[0]]) + log(g.price(c[0]) / float(day0[c[0]]))
					day0[c[0]] = g.price(c[0])
				dr = log(dr / float(Data.COINS.size()))
				spread[0] = int(spread[0]) + 1
				spread[1] = float(spread[1]) + dr
				spread[2] = float(spread[2]) + dr * dr
			for c in Data.COINS:
				r += g.price(c[0]) / float(prev[c[0]])
				prev[c[0]] = g.price(c[0])
			r = log(r / float(Data.COINS.size()))   # equal money in each coin at the step's start
			if not per.has(mood):
				per[mood] = [0, 0.0, 0.0]
			per[mood][0] = int(per[mood][0]) + 1
			per[mood][1] = float(per[mood][1]) + r
			per[mood][2] = float(per[mood][2]) + r * r
			all[0] = int(all[0]) + 1
			all[1] = float(all[1]) + r
			all[2] = float(all[2]) + r * r
			var now_mood: String = g.coin_mood()
			if now_mood != mood:
				switches += 1
			mood = now_mood
		for c in Data.COINS:
			var h: PackedFloat32Array = hh[c[0]]
			var last := -100000
			for t in range(DIP_LOOK_H, h.size() - HORIZONS[2] / 60):
				var hi := h[t]
				for b in range(t - DIP_LOOK_H, t):
					hi = maxf(hi, h[b])
				if h[t] < hi + log(1.0 - DIP_DROP) and t - last >= 24:
					last = t
					dips[c[0]][0] = int(dips[c[0]][0]) + 1
					for k in 3:
						dips[c[0]][k + 1] = float(dips[c[0]][k + 1]) + h[t + HORIZONS[k] / 60] - h[t]
		# The real trades: replay the follower with Buy and Sell on a fresh run
		# of the same seed, so what it pays (the spread) is in.
		_fresh(g, sd)
		for b in bots.keys():
			g.cash = start
			var held := false
			var v0 := start
			var bm: String = g.coin_mood()
			for i in steps / 4:   # a quarter of the run each: the trades are slow
				if bm == b and not held:
					v0 = g.cash
					for c in Data.COINS:
						g.buy_asset("coin", c[0], v0 / float(Data.COINS.size()), false)
					held = true
				elif bm != b and held:
					for c in Data.COINS:
						g.sell_asset("coin", c[0], 1.0)
					bots[b][0] = float(bots[b][0]) + log(maxf(g.cash, 1.0) / v0)
					held = false
				if held:
					bots[b][1] = int(bots[b][1]) + 1
				_tick(g, 15)
				bm = g.coin_mood()
			if held:
				for c in Data.COINS:
					g.sell_asset("coin", c[0], 1.0)
				bots[b][0] = float(bots[b][0]) + log(maxf(g.cash, 1.0) / v0)
			g.coins = {}
		g._quiet = false
	_ok(switches >= 30, "moods change often enough to test (%d changes in %d days)" % [switches, days * 3])
	# H1: the spread harvested the swings at about +3.6% a day before 1.7.
	var sn := float(spread[0])
	var smean: float = float(spread[1]) / sn
	var sse: float = sqrt(maxf(0.0, float(spread[2]) / sn - smean * smean) / sn)
	_ok(smean < SPREAD_LIMIT, "equal money in every coin, rebalanced every day: %+.2f%% a day against cash (log, se %.2f%%, %.0f days on 3 seeds, limit %+.1f%%)" % [smean * 100.0, sse * 100.0, sn, SPREAD_LIMIT * 100.0])
	var worst := ""
	var worst_x := INF
	for c in Data.COINS:
		var x60: float = exp(float(alone[c[0]]) / sn * 60.0)
		if x60 < worst_x:
			worst_x = x60
			worst = c[0]
	var btc60: float = exp(float(alone["BTC"]) / sn * 60.0)
	for c in Data.COINS:
		coin_drift[c[0]] = float(alone[c[0]]) / sn / 1440.0
	# After a dip (40% under its week's high) a coin bounces no more than usual:
	# each case against that coin's own typical drift.
	var dn := 0
	var de := [0.0, 0.0, 0.0]
	for c in Data.COINS:
		var k: Array = dips[c[0]]
		dn += int(k[0])
		for j in 3:
			de[j] += float(k[j + 1]) - float(k[0]) * float(coin_drift[c[0]]) * float(HORIZONS[j])
	if dn < 30:
		_ok(false, "dips came too rarely to test (%d)" % dn)
	else:
		for j in 3:
			_ok(absf(de[j] / dn) < LIMITS[j], "after a dip, %d h return differs from normal by %+.1f%% (%d cases, limit %.0f%%)" % [HORIZONS[j] / 60, de[j] / dn * 100.0, dn, LIMITS[j] * 100.0])
	_ok(worst_x >= HOLD_60_MIN and btc60 >= HOLD_60_BTC, "a coin held alone for 60 days keeps x%.2f on its typical path at worst (%s, at least x%.2f), Bitcoin x%.2f (at least x%.2f)" % [worst_x, worst, HOLD_60_MIN, btc60, HOLD_60_BTC])
	var mean_all: float = float(all[1]) / float(all[0])
	for m in Data.MOOD_ORDER:
		if not per.has(m) or int(per[m][0]) < 200:
			_ok(false, "mood %s came too rarely to test (%d steps)" % [m, int(per.get(m, [0])[0])])
			continue
		var n := float(per[m][0])
		var mean: float = float(per[m][1]) / n
		var se: float = sqrt(maxf(0.0, float(per[m][2]) / n - mean * mean) / n)
		var edge: float = (mean - mean_all) * 96.0
		var lim: float = maxf(BOT_LIMIT, BOT_SE * se * 96.0)
		_ok(absf(edge) < lim, "holding coins only in %s: %+.2f%% a day against holding always (gross, %.0f days, limit %.1f%%)" % [Data.MOODS[m]["name"], edge * 100.0, n / 96.0, lim * 100.0])
	var hold_day: float = mean_all * 96.0
	for b in bots.keys():
		var in_days: float = float(bots[b][1]) / 96.0
		if in_days < 5.0:
			print("SKIP  the %s bot held for only %.1f days" % [b, in_days])
			continue
		var per_day: float = float(bots[b][0]) / in_days
		var n_mood: float = float(per.get(b, [1])[0])
		var se2: float = sqrt(maxf(0.0, float(per[b][2]) / n_mood - pow(float(per[b][1]) / n_mood, 2.0)) / maxf(1.0, float(bots[b][1]))) * 96.0
		var lim2: float = maxf(BOT_LIMIT, BOT_SE * se2)
		_ok(per_day - hold_day < lim2, "a bot buying every coin when the banner says %s and selling after: %+.2f%% a day held, holding always %+.2f%% (real trades, %.0f days in, limit +%.1f%%)" % [Data.MOODS[b]["name"], per_day * 100.0, hold_day * 100.0, in_days, lim2 * 100.0])


func _clock(g) -> void:
	## The halving counts paid time and the moods move with the market: a
	## clock set forward or back, or a backup restored, moves neither more
	## than time away would (the away cap), and a backup can't rewind them.
	_fresh(g, 7)
	g._quiet = false
	g.sim_time = 1.75e9
	var t0: float = float(g.market["halve"]["t"])
	var era0: int = g.halving_era()
	g.apply_offline(7.0 * 86400.0)   # the clock set a week forward
	var moved: float = float(g.market["halve"]["t"]) - t0 + float(g.halving_era() - era0) * Data.HALVING_DAYS * 86400.0
	_ok(moved <= g.offline_cap_h() * 3600.0 + 1.0, "clock set a week forward: the halving moves only the away cap (%.1f h of %.1f h)" % [moved / 3600.0, g.offline_cap_h()])
	var mood_before: String = g.coin_mood()
	var since_before: float = float(g.market["since"])
	var halve_before: Dictionary = (g.market["halve"] as Dictionary).duplicate()
	g.sim_time -= 3.0 * 86400.0   # and back three days
	g.apply_offline(-3.0 * 86400.0)
	g.advance(-3.0 * 86400.0)
	_ok(g.coin_mood() == mood_before and float(g.market["since"]) == since_before and float(g.market["halve"]["t"]) == float(halve_before["t"]), "clock set back: the mood and the halving don't move")
	# A backup made now, then a day of play, then the backup restored: the
	# market stays as it is now (no rewind, no re-roll).
	g.restore_guard = false
	var code: String = g.backup_code()
	for i in 96:
		g.sim_time += 900.0
		g.advance(900.0)
	var live := {"mood": g.coin_mood(), "since": float(g.market["since"]), "t": float(g.market["halve"]["t"]), "era": g.halving_era(), "btc": g.price("BTC")}
	_ok(g.restore_code(code), "backup restores")
	_ok(g.coin_mood() == live["mood"] and float(g.market["since"]) == float(live["since"]) and float(g.market["halve"]["t"]) == float(live["t"]) and g.halving_era() == int(live["era"]) and absf(g.price("BTC") - float(live["btc"])) <= float(live["btc"]) * 1e-9,
		"a restored backup keeps today's mood, halving and prices (no rewind)")
	g.restore_guard = true
	# The halving moves mining only: Bitcoin's price is the same just before and after.
	g.market["halve"]["t"] = Data.HALVING_DAYS * 86400.0 - 1.0
	var p0: float = g.price("BTC")
	var e0: int = g.halving_era()
	g._tick_halving(2.0)
	_ok(g.halving_era() == e0 + 1 and g.price("BTC") == p0 and absf(g.btc_mine_mult() - Data.HALVING_LOW) < 0.001, "the halving: Bitcoin mining pays half, its price doesn't move")
	g._tick_halving(-5.0)
	g._tick_halving(INF)
	g._tick_halving(NAN)
	_ok(g.halving_era() == e0 + 1, "the halving ignores time that isn't real (negative, endless, NaN)")


func _numbers(g) -> void:
	## What the Coin Wallet and the Miner show is what is used.
	_fresh(g, 9)
	g._quiet = false
	# Mining Bitcoin pays the halving's number (below the mining cap).
	g.miners = {"n": 1, "hash": 25000.0}
	g.set_mine_target("BTC")
	g.mine_eff = {}
	g.market["halve"]["t"] = 0.0
	g.recalc()
	var low: float = g.mining_value_per_hour()
	g.market["halve"]["t"] = Data.HALVING_DAYS * 86400.0 * 0.5
	g.recalc()
	var mid: float = g.mining_value_per_hour()
	_ok(low > 0.0 and absf(mid / low - g.btc_mine_mult() / Data.HALVING_LOW) < 1e-6 and absf(g.coin_mine_mult("BTC") - g.btc_mine_mult()) < 1e-9,
		"mining Bitcoin pays the number shown (x%.2f, then x%.2f)" % [Data.HALVING_LOW, g.btc_mine_mult()])
	_ok(absf(g.mine_per_hour("BTC") * g.price("BTC") - g.mining_value_per_hour()) < 1e-6 * g.mining_value_per_hour(), "the Miner's coins an hour are its £ an hour")
	_ok(absf(g.coin_mine_mult("ETH") - 1.0) < 1e-9, "the halving is Bitcoin's only")
	# All-time high: never under any price kept, and the % under it as shown.
	var hi_ok := true
	for c in Data.COINS:
		for store in [g.price_hist, g.hist_q, g.hist_h, g.hist_m]:
			for v in (store as Dictionary).get(c[0], []):
				hi_ok = hi_ok and float(v) <= g.ath(c[0]) * 1.000001
		hi_ok = hi_ok and absf(g.ath_under_pct(c[0]) - (1.0 - g.price(c[0]) / g.ath(c[0])) * 100.0) < 1e-9
	_ok(hi_ok, "each coin's all-time high is at least every price on its charts")
	var a0: float = g.ath("SOL")
	g.prices["SOL"] = a0 * 1.5
	g._market_after()
	_ok(absf(g.ath("SOL") - a0 * 1.5) < 1e-6 * a0 and g.ath_under_pct("SOL") < 1e-9, "a new high becomes the all-time high")
	# Alerts: the price offered is the price set; one fires once, quietly.
	var at: float = g.alert_price("ETH", 10.0)
	_ok(g.add_alert("ETH", at) and g.alerts_for("ETH").size() == 1 and float(g.alerts_for("ETH")[0]["at"]) == at and bool(g.alerts_for("ETH")[0]["above"]), "an alert keeps the price offered (%s)" % g.alert_money(at))
	_ok(not g.add_alert("ETH", at), "the same alert twice is refused")
	var heard := [0]
	var cb := func(_it): heard[0] += 1
	g.market_news.connect(cb)
	var n0: int = g.news.size()
	g.prices["ETH"] = at * 1.01
	g._market_after()
	g._market_after()
	g.market_news.disconnect(cb)
	_ok(g.news.size() == n0 + 1 and g.news.back().has("alert") and g.alerts_for("ETH").is_empty() and heard[0] == 0 and g.news_size(g.news.back()) == "",
		"an alert crossed: one quiet line in the news (no pop-up, no toast), then it is gone")
	_ok(g.news_is_coin(g.news.back()) and g.news_is_coin({"sym": "", "mood": "bull"}) and not g.news_is_coin({"sym": "Tech"}), "alerts and moods count as crypto news")
	for i in Data.ALERT_MAX:
		g.add_alert("BTC", g.price("BTC") * (2.0 + float(i)))
	_ok(not g.add_alert("BTC", g.price("BTC") * 50.0) and g.alert_block_reason() != "", "at most %d alerts" % Data.ALERT_MAX)
	_ok(not g.add_alert("BTC", -1.0) and not g.add_alert("BTC", INF) and not g.add_alert("NOPE", 5.0), "nonsense alerts are refused")
	g._pc_grant([])
	g.pc = g.pc_default()
	_ok(g.alert_block_reason() != "", "alerts need Coin Wallet")
	# News size tags.
	_ok(g.news_size({"pct": 5.0}) == "Small" and g.news_size({"pct": -12.0}) == "Big" and g.news_size({"pct": 40.0}) == "Huge" and g.news_size({"mood": "bull", "pct": 0.0}) == "Huge", "news size tags: small, big, huge")
	# A mood's tilt and the move that ends it cancel in money (H1: for every
	# mood, coin and step size), and so does a news move or a meme jump.
	var fair := true
	for id in Data.MOOD_ORDER:
		for m in [1.0, 15.0, 60.0]:
			var p_end: float = g.mood_end_chance(id, m)
			var lift: float = float(Data.MOODS[id]["lift"])
			for c in Data.COINS:
				var ev: float = exp(g.mood_tilt(lift, p_end, c[0])) * (1.0 - p_end + p_end * exp(-lift * g.mood_scale(c[0])))
				fair = fair and absf(ev - 1.0) < 1e-9
	for f in [1.05, 1.3, 1.875, exp(0.35)]:
		fair = fair and absf(0.5 * (f + 1.0 / f) * g.fair_move(f) - 1.0) < 1e-12
	_ok(fair, "every mood's tilt and its end move, news and meme jumps cancel on average in money")
	# The month chart: 30 days of 6-hourly points, ending on today's history.
	var hm: Array = g.series("BTC", "1M")
	_ok(hm.size() == g.HIST_M and absf(g.change_pct("BTC", 43200) - (g.price("BTC") / float(hm[maxi(0, hm.size() - 121)]) - 1.0) * 100.0) < 1e-6, "the month chart has 30 days and its move is the move shown")


func _old_save(g) -> void:
	## A v29 save (no market record, no month chart) loads: a calm market,
	## no alerts, the month chart and all-time highs built from its history.
	_fresh(g, 12)
	g._quiet = false
	g.sim_time = -1.0
	var d: Dictionary = g.to_dict()
	d["version"] = 29
	d.erase("market")
	d.erase("hist_m")
	d["saved_at"] = g.now()
	var btc: float = float(d["prices"]["BTC"])
	var f := FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	g.load_game()
	_ok(int(g.to_dict()["version"]) == g.SAVE_VERSION and g.coin_mood() == "calm" and (g.market["alerts"] as Array).is_empty() and g.halving_era() == 0, "a v29 save loads with a calm market and no alerts")
	var ok_m := true
	for c in Data.COINS:
		ok_m = ok_m and (g.hist_m.get(c[0], []) as Array).size() == g.HIST_M and g.ath(c[0]) >= g.price(c[0])
	_ok(ok_m and absf(g.price("BTC") - btc) <= btc * 0.05, "a v29 save gets a month chart and all-time highs for every coin, prices kept")
	# Bad shapes in the record are made safe.
	var bad := {"mood": "moon", "since": "x", "ath": {"BTC": -5.0, "NOPE": 3.0, "ETH": 2000.0}, "alerts": [{"sym": "BTC", "at": NAN}, {"sym": "SOL", "at": 100.0}, 5], "halve": {"era": -3, "t": 1.0e20}}
	var cl: Dictionary = g._market_clean(bad)
	_ok(cl["mood"] == "calm" and not (cl["ath"] as Dictionary).has("BTC") and (cl["ath"] as Dictionary).has("ETH") and (cl["alerts"] as Array).size() == 1 and int(cl["halve"]["era"]) == 0 and float(cl["halve"]["t"]) <= Data.HALVING_DAYS * 86400.0,
		"a broken market record is made safe")
