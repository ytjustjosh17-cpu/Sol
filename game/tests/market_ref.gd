extends RefCounted
## The market's steps written plainly, one record at a time: how Game moved
## prices before MarketRun (scripts/market_run.gd) and still the reference it
## must match bit for bit (speed_same_test). Only tests use this: change a
## rule of the market in both.

var g


func _init(game) -> void:
	g = game


func live(minutes: int, catching_up: bool) -> void:
	## Game.advance()'s minutes, one by one.
	for i in minutes:
		g._bump("market_ticks")
		if catching_up:
			g._tick_t = g.now() - float(minutes - 1 - i) * 60.0
		_market_tick()
		_record_prices(1)
	g._tick_t = -1.0


func _market_tick(minutes := 1) -> void:
	## One market step of `minutes` (1 normally, 60 for fast-forward while away).
	var m := float(minutes)
	var ticks := float(g.counters.get("market_ticks", 0))
	# News effects fade slowly (half gone in about 20 days) and stay within limits,
	# so prices can't run away over months of play.
	var keep := pow(0.999976, m)
	for k in g.moods.keys():
		g.moods[k] = clampf(exp(log(maxf(float(g.moods[k]), 1e-6)) * keep), 0.2, 5.0)
	# Random moves go into the fair price itself (a random walk), and the
	# price follows it closely. So a dip isn't a promise of a bounce, and
	# buy-low/sell-high on the chart has no built-in edge.
	var follow := 1.0 - pow(0.5, m)
	var lifts = g.sector_lifts()   # once a tick, one pass (a year of catch-up stays quick)
	for s in Data.STOCKS:
		var sym: String = s[0]
		var vol: float = Data.SECTOR_VOL.get(s[4], 0.006)
		g.moods[sym] = clampf(float(g.moods.get(sym, 1.0)) * exp(randfn(0.0, vol * 0.45 * sqrt(m))), 0.2, 5.0)
		var fair := float(s[2]) * exp(Data.STOCK_GROWTH * ticks) * float(g.moods.get(sym, 1.0)) * float(g.moods.get(s[4], 1.0)) * float(lifts.get(s[4], 1.0))
		_step(sym, fair, follow, vol * 0.04 * sqrt(m))
	# 1.7 step 3: the crypto mood first (its own random numbers): it may end
	# now, with its sharp move the other way, and it sets this step's swing
	# and tilt. Then meme coins' own jumps.
	var mvol := 1.0
	var m_lift := 0.0   # this step's mood lift and its chance of ending (H1: each coin's tilt is set from them)
	var m_end := 0.0
	if not g.market_plain:
		var mr := RandomNumberGenerator.new()
		mr.seed = hash([g.house_seed, int(ticks), "mkt"])
		m_lift = float(Data.MOODS[g.coin_mood()]["lift"])
		m_end = g.mood_end_chance(g.coin_mood(), m)
		_mood_step(m, mr)
		mvol = float(Data.MOODS[g.coin_mood()]["vol"])
		_meme_jumps(m, mr)
	# Two passes: the shared random numbers are drawn in the same order as
	# ever (a coin's trend, its move, its price noise), then each coin's move
	# is mixed with Bitcoin's in the same minute (Data.COIN_BETA).
	var draws := {}
	for c in Data.COINS:
		var sym: String = c[0]
		# Coins wander in boom and bust phases that change every few hours.
		# 1.4: trends and news scale with the coin's own risk (COIN_RISK_MID is
		# a middling coin), so a low-risk coin really moves less than a wild one.
		if not g.trends.has(sym) or randf() < m / 180.0:
			g.trends[sym] = randfn(0.0, 0.0002 * float(c[3]) / Data.COIN_RISK_MID * (1.0 if g.market_plain else Data.MOOD_TREND))
		draws[sym] = [randfn(0.0, 1.0), randfn(0.0, 1.0)]
	var zb: float = draws["BTC"][0] if draws.has("BTC") else 0.0
	for c in Data.COINS:
		var sym: String = c[0]
		var z: float = draws[sym][0]
		var sd := float(c[3]) * 0.2 * sqrt(m)
		var f_log := float(g.fair_log.get(sym, log(float(c[2])))) + float(g.trends[sym]) * m
		if not g.market_plain:
			var b = g.coin_beta(sym)
			z = b * zb + sqrt(maxf(0.0, 1.0 - b * b)) * z
			sd *= Data.MOOD_NOISE * mvol * (Data.MEME_CALM if sym in Data.MEME_COINS else 1.0)
			# H1 (1.7): every move is fair in money, not only in log terms.
			# A walk with no drift in log grows in money (by half its
			# variance), and a spread of coins rebalanced every day harvested
			# that at about 3.6% a day. So the walk gives back half its
			# variance, and the mood's tilt is set so that the tilt and the
			# end move cancel in money (the tilt is a little smaller in a Bull
			# run, a little bigger in a Crash). A coin's price is then a fair
			# bet from any moment: its expected value stays flat, its typical
			# path drifts slowly down (as real coins do), and holding or
			# rebalancing coins has no edge beyond luck (market_test).
			f_log += g.mood_tilt(m_lift, m_end, sym) - 0.5 * sd * sd
		f_log += sd * z
		# No pull back home (1.1): any pull made dips bounce, which the market
		# test caught. Coins wander freely within wide limits (x20 either way).
		# 1.7 H1: no real floor under a coin now: a fair coin drifts down
		# slowly, and a floor would turn into a one-way bet (it can rise, not
		# fall). The only one is far below any save (Data.COIN_FLOOR_LOG), so
		# the numbers stay finite.
		var anchor := log(float(c[2])) + float(g.coin_shift.get(sym, 0.0))
		g.fair_log[sym] = clampf(f_log, anchor - 3.0, anchor + 3.0) if g.market_plain else clampf(f_log, anchor - Data.COIN_FLOOR_LOG, anchor + 3.0)
		g.coin_shift[sym] = float(g.coin_shift.get(sym, 0.0)) * pow(0.99995, m)
		var fair := exp(float(g.fair_log[sym]))
		var p = g.price(sym)
		if p <= 0.0:
			p = fair
		# 1.7: a coin's price meets its fair price at once. Following it half
		# way each minute left half of every move for the next minute, and
		# buying after a rising minute paid about 0.3% a trade (4% a day).
		# The old market (the robot's SIM_MKT_PLAIN) keeps its follow.
		var cf = follow if g.market_plain else 1.0
		p *= exp((log(fair) - log(p)) * cf + float(c[3]) * 0.03 * sqrt(m) * float(draws[sym][1]))
		g.prices[sym] = p
	for k in g.mine_eff.keys():
		# Mining news wears off over about two days.
		g.mine_eff[k] = 1.0 + (float(g.mine_eff[k]) - 1.0) * pow(0.9995, m)
	if randf() < m / Data.NEWS_EVERY_MIN:
		g._news_event()
	g._market_after()   # 1.7 step 3: all-time highs and price alerts


func _step(sym: String, fair: float, pull: float, noise: float) -> void:
	var p = g.price(sym)
	if p <= 0.0:
		p = fair
	p *= exp((log(fair) - log(p)) * pull + randfn(0.0, noise))
	g.prices[sym] = p


func _record_prices(minutes: int) -> void:
	## Adds a point to each history. 15-minute steps (catching up) feed the
	## day and week charts directly.
	g._heavy_cache.clear()
	var t := int(g.counters.get("market_ticks", 0))
	for sym in g.prices.keys():
		_push(g.price_hist, sym, g.MARKET_HIST)
		if minutes >= 15 or t % 15 == 0:
			_push(g.hist_q, sym, g.HIST_Q)
		if t % 60 == 0:
			_push(g.hist_h, sym, g.HIST_H)
		if t % 360 == 0:
			_push(g.hist_m, sym, g.HIST_M)
	g._bot_watch()   # 1.8: the Bot Trader's safety net after every market step, live or catching up


func _catch_up(quarters: int, end_t: float) -> void:
	## Fast-forwards the market in 15-minute steps without news pop-ups.
	g._quiet = true
	for i in quarters:
		# Stay on 15-minute marks so the hourly chart gets every 4th step.
		g.counters["market_ticks"] = floorf(float(g.counters.get("market_ticks", 0)) / 15.0) * 15.0 + 15.0
		g._tick_t = end_t - float(quarters - 1 - i) * 900.0
		_market_tick(15)
		_record_prices(15)
	g._tick_t = -1.0
	g._quiet = false


func _push(store: Dictionary, sym: String, cap: int) -> void:
	var h: Array = store.get(sym, [])
	h.append(g._sig(g.prices[sym]))
	while h.size() > cap:
		h.pop_front()
	store[sym] = h


func _mood_step(m: float, rng: RandomNumberGenerator) -> float:
	## One market step of the mood: it may end now, and if it does the coins
	## give the lift back at once. Returns the old tilt for a middling coin
	## (lift x the chance of ending); the market now tilts each coin by
	## mood_tilt() (H1), so on average the tilt and the end cancel in money,
	## whatever the mood shows.
	var id = g.coin_mood()
	var p_end = g.mood_end_chance(id, m)
	var lift := float(Data.MOODS[id]["lift"])
	var tilt = lift * p_end
	if rng.randf() >= p_end:
		return tilt
	# It ends: the sharp move the other way, then the next mood.
	if lift != 0.0:
		for c in Data.COINS:
			var f := exp(-lift * g.mood_scale(c[0]))
			g.fair_log[c[0]] = float(g.fair_log.get(c[0], log(float(c[2])))) + log(f)
			g.prices[c[0]] = g.price(c[0]) * f
	var total := 0.0
	for k in Data.MOOD_ORDER:
		if k != id:
			total += float(Data.MOODS[k]["weight"])
	var pick := rng.randf() * total
	var next = id
	for k in Data.MOOD_ORDER:
		if k == id:
			continue
		next = k
		pick -= float(Data.MOODS[k]["weight"])
		if pick < 0.0:
			break
	g.market["mood"] = next
	g.market["since"] = g._tick_t if g._tick_t >= 0.0 else g.now()
	var text: String = Data.MOOD_NEWS[next]
	if Data.MOOD_END.has(id):
		text = "%s. Now: %s" % [Data.MOOD_END[id], g.mood_name(next)]
	g._add_news({"text": text, "sym": "", "pct": 0.0, "mood": next}, true)
	return tilt


func _meme_jumps(m: float, rng: RandomNumberGenerator) -> void:
	## Meme coins jump on their own now and then, up or down alike (the same
	## size in log terms, so a jump is no tip either way).
	var p := 1.0 - exp(-m * Data.MEME_JUMP_H / 60.0)
	for sym in Data.MEME_COINS:
		if rng.randf() >= p or Data.coin(sym).is_empty():
			continue
		var a := rng.randf_range(Data.MEME_JUMP[0], Data.MEME_JUMP[1])
		var j := a * (1.0 if rng.randf() < 0.5 else -1.0) + log(g.fair_move(exp(a)))   # H1: fair in money
		g.fair_log[sym] = float(g.fair_log.get(sym, log(float(Data.coin(sym)[2])))) + j
		g.prices[sym] = g.price(sym) * exp(j)
