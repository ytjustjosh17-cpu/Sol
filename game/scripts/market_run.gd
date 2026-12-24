class_name MarketRun
extends RefCounted
## The market's steps, quick (speed round 2): Game's prices, news effects and
## coin walks copied into flat lists, stepped `n` times and put back. The
## sums, their order and every random number drawn are exactly those of the
## plain version this replaced (tests/market_ref.gd; speed_same_test
## compares the two bit for bit), so prices are the same for the same seed.
## `g` is Game. Rare things that need the real records (news, a mood ending,
## price alerts, the Bot Trader's safety net) get them put back first and
## read again after.
## Chart points: only the ones that would still be there at the end are
## worked out, once each, however many charts share them.

var _g
var _sn := 0   # shares, then coins, in Data's order
var _cn := 0
var _syms: Array = []     # shares then coins
var _at := {}             # symbol -> its place in _syms
# Shares
var _s_base := PackedFloat64Array()
var _s_vol := PackedFloat64Array()
var _s_sec := PackedInt32Array()
# Coins
var _c_risk := PackedFloat64Array()
var _c_log := PackedFloat64Array()   # log of the base price
var _c_beta := PackedFloat64Array()
var _c_beta2 := PackedFloat64Array()   # the coin's own part of a move
var _c_calm := PackedFloat64Array()
var _btc := -1
var _memes := PackedInt32Array()
# Live values (put back by _store)
var _p := PackedFloat64Array()       # prices, shares then coins
var _mood := PackedFloat64Array()    # shares' news effects
var _sec := PackedFloat64Array()     # sectors' news effects
var _sec_has := PackedByteArray()
var _trend := PackedFloat64Array()
var _trend_has := PackedByteArray()
var _fair := PackedFloat64Array()
var _shift := PackedFloat64Array()
var _high := PackedFloat64Array()
var _other: Array = []               # news effects of anything else (an old save's)
var _rng := RandomNumberGenerator.new()
# How far each moves in a step, for the step size and market in _fig_for
var _fig_for := Vector2i(-1, -1)
var _s_sd := PackedFloat64Array()
var _s_noise := PackedFloat64Array()
var _t_sd := PackedFloat64Array()
var _c_noise := PackedFloat64Array()


func _init(g) -> void:
	_g = g
	for s in Data.STOCKS:
		_syms.append(String(s[0]))
		_s_base.append(float(s[2]))
		_s_vol.append(Data.SECTOR_VOL.get(s[4], 0.006))
		_s_sec.append(Data.SECTORS.find(s[4]))
	_sn = _syms.size()
	for c in Data.COINS:
		var b := float(Data.COIN_BETA.get(c[0], 0.5))
		if c[0] == "BTC":
			_btc = _c_risk.size()
		_syms.append(String(c[0]))
		_c_risk.append(float(c[3]))
		_c_log.append(log(float(c[2])))
		_c_beta.append(b)
		_c_beta2.append(sqrt(maxf(0.0, 1.0 - b * b)))
		_c_calm.append(Data.MEME_CALM if c[0] in Data.MEME_COINS else 1.0)
	_cn = _c_risk.size()
	for i in _syms.size():
		_at[_syms[i]] = i
	for sym in Data.MEME_COINS:
		var at: int = _at.get(sym, -1)
		if at >= _sn:
			_memes.append(at - _sn)


func _fetch() -> void:
	var g = _g
	var prices: Dictionary = g.prices
	var moods: Dictionary = g.moods
	var n := _sn + _cn
	_p.resize(n)
	for i in n:
		_p[i] = float(prices.get(_syms[i], 0.0))
	_mood.resize(_sn)
	for i in _sn:
		_mood[i] = float(moods.get(_syms[i], 1.0))
	_sec.resize(Data.SECTORS.size())
	_sec_has.resize(Data.SECTORS.size())
	var seen := 0
	for i in Data.SECTORS.size():
		var sc: String = Data.SECTORS[i]
		_sec_has[i] = 1 if moods.has(sc) else 0
		seen += _sec_has[i]
		_sec[i] = float(moods.get(sc, 1.0))
	_other.clear()
	for k in moods.keys():
		if not _at.has(k) and not (k in Data.SECTORS):
			_other.append(k)
	_trend.resize(_cn)
	_trend_has.resize(_cn)
	_fair.resize(_cn)
	_shift.resize(_cn)
	_high.resize(_cn)
	var trends: Dictionary = g.trends
	var fair_log: Dictionary = g.fair_log
	var shift: Dictionary = g.coin_shift
	var highs: Dictionary = g.market["ath"]
	for i in _cn:
		var sym: String = _syms[_sn + i]
		_trend_has[i] = 1 if trends.has(sym) else 0
		_trend[i] = float(trends.get(sym, 0.0))
		_fair[i] = float(fair_log.get(sym, _c_log[i]))
		_shift[i] = float(shift.get(sym, 0.0))
		_high[i] = float(highs.get(sym, 0.0))


func _fetch_moved(sym: String) -> void:
	## After a news story: only what it can have moved (a share, a sector and
	## its shares, or a coin).
	var g = _g
	var i: int = _at.get(sym, -1)
	if i >= _sn:
		var c := i - _sn
		_fair[c] = float(g.fair_log.get(sym, _c_log[c]))
		_shift[c] = float(g.coin_shift.get(sym, 0.0))
		_p[i] = float(g.prices.get(sym, 0.0))
	elif i >= 0:
		_mood[i] = float(g.moods.get(sym, 1.0))
		_p[i] = float(g.prices.get(sym, 0.0))
	else:
		var s := Data.SECTORS.find(sym)
		if s < 0:
			_fetch()
			return
		_sec_has[s] = 1 if g.moods.has(sym) else 0
		_sec[s] = float(g.moods.get(sym, 1.0))
		for k in _sn:
			if _s_sec[k] == s:
				_p[k] = float(g.prices.get(_syms[k], 0.0))


func _store() -> void:
	var g = _g
	var prices: Dictionary = g.prices
	var moods: Dictionary = g.moods
	for i in _sn:
		moods[_syms[i]] = _mood[i]
		prices[_syms[i]] = _p[i]
	for i in _sec.size():
		if _sec_has[i] != 0:
			moods[Data.SECTORS[i]] = _sec[i]
	var trends: Dictionary = g.trends
	var fair_log: Dictionary = g.fair_log
	var shift: Dictionary = g.coin_shift
	var highs: Dictionary = g.market["ath"]
	for i in _cn:
		var sym: String = _syms[_sn + i]
		if _trend_has[i] != 0:
			trends[sym] = _trend[i]
		fair_log[sym] = _fair[i]
		shift[sym] = _shift[i]
		prices[sym] = _p[_sn + i]
		if _high[i] > 0.0:
			highs[sym] = _high[i]


func tick(minutes: int) -> void:
	## One step at the minute Game is on (counters.market_ticks).
	run(1, minutes, false)


func run(n: int, minutes: int, moving := true, end_t := -1.0, then := 0) -> void:
	## `n` steps of `minutes`. moving: the market clock moves with each step
	## and each is recorded in the charts (time away); 15-minute steps stay on
	## 15-minute marks, so the hourly chart gets every 4th. end_t: when the
	## last one happened (news is stamped with its step's time; under 0: now).
	## then: how many single minutes are run straight after this (their points
	## push the oldest out of the 2-hour chart, so those are never made).
	if n <= 0:
		return
	var g = _g
	var counters: Dictionary = g.counters
	var plain: bool = g.market_plain
	var m := float(minutes)
	var root := sqrt(m)
	var keep := pow(0.999976, m)
	var follow := 1.0 - pow(0.5, m)
	var cf := follow if plain else 1.0
	var mine_keep := pow(0.9995, m)
	var shift_keep := pow(0.99995, m)
	var trend_p := m / 180.0
	var news_p := m / Data.NEWS_EVERY_MIN
	var meme_p := 1.0 - exp(-m * Data.MEME_JUMP_H / 60.0)
	# Your companies don't change between two steps: one look at their lift.
	var lift_of: Dictionary = g.sector_lifts()
	var nsec := Data.SECTORS.size()
	var lifts := PackedFloat64Array()
	for sc in Data.SECTORS:
		lifts.append(float(lift_of.get(sc, 1.0)))
	var sn := _sn
	var cn := _cn
	if _fig_for != Vector2i(minutes, int(plain)):
		_step_figs(minutes, plain, root)
	var s_sd := _s_sd
	var s_noise := _s_noise
	var t_sd := _t_sd
	var c_noise := _c_noise
	var c_sd := PackedFloat64Array()
	var c_add := PackedFloat64Array()
	c_sd.resize(cn)
	c_add.resize(cn)
	var z0 := PackedFloat64Array()
	var z1 := PackedFloat64Array()
	z0.resize(cn)
	z1.resize(cn)
	var low := 3.0 if plain else Data.COIN_FLOOR_LOG
	var btc := _btc
	var house: int = g.house_seed
	# The minutes of each step, and which steps' prices each chart keeps.
	var t0 := float(counters.get("market_ticks", 0))
	var keep_at := {}   # step -> its prices, for the charts
	var charts: Array = []
	if moving:
		if minutes >= 15:
			t0 = floorf(t0 / 15.0) * 15.0
		charts = _chart_steps(n, minutes, int(t0), then)
		for ch in charts:
			for i in ch[2]:
				keep_at[i] = null
	var bot: bool = moving and g.bot_owned()
	var mood := ""      # the crypto mood the figures below are for
	var m_end := 0.0
	var tilt := PackedFloat64Array()
	tilt.resize(cn)
	_fetch()
	for step in n:
		var ticks := t0
		if moving:
			ticks = t0 + float(step + 1) * m
			counters["market_ticks"] = ticks
			if end_t >= 0.0:
				g._tick_t = end_t - float(n - 1 - step) * m * 60.0
		# News effects fade slowly (half gone in about 20 days) and stay
		# within limits, so prices can't run away over months of play.
		for i in nsec:
			if _sec_has[i] != 0:
				_sec[i] = clampf(exp(log(maxf(_sec[i], 1e-6)) * keep), 0.2, 5.0)
		for k in _other:
			g.moods[k] = clampf(exp(log(maxf(float(g.moods[k]), 1e-6)) * keep), 0.2, 5.0)
		# Random moves go into the fair price itself (a random walk), and the
		# price follows it closely. So a dip isn't a promise of a bounce, and
		# buy-low/sell-high on the chart has no built-in edge.
		var grow := exp(Data.STOCK_GROWTH * ticks)
		for i in sn:
			var md := clampf(clampf(exp(log(maxf(_mood[i], 1e-6)) * keep), 0.2, 5.0) * exp(randfn(0.0, s_sd[i])), 0.2, 5.0)
			_mood[i] = md
			var sc := _s_sec[i]
			var fair := _s_base[i] * grow * md * _sec[sc] * lifts[sc]
			var p := _p[i]
			if p <= 0.0:
				p = fair
			_p[i] = p * exp((log(fair) - log(p)) * follow + randfn(0.0, s_noise[i]))
		# 1.7 step 3: the crypto mood first (its own random numbers): it may
		# end now, with its sharp move the other way, and it sets this step's
		# swing and tilt. Then meme coins' own jumps.
		if plain:
			if step == 0:
				for i in cn:
					c_sd[i] = _c_risk[i] * 0.2 * root
		else:
			_rng.seed = hash([house, int(ticks), "mkt"])
			var now_mood: String = g.coin_mood()
			if now_mood != mood:
				mood = now_mood
				m_end = g.mood_end_chance(mood, m)
				_mood_figs(mood, root, c_sd)
				for i in cn:
					tilt[i] = g.mood_tilt(float(Data.MOODS[mood]["lift"]), m_end, _syms[sn + i])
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
			if _rng.randf() < m_end:
				_store()
				g._mood_ends(mood, _rng)
				_fetch()
				_mood_figs(g.coin_mood(), root, c_sd)   # the new mood's swing, the old one's tilt
				mood = ""   # the next step works its figures out afresh
			for i in cn:
				c_add[i] = tilt[i] - 0.5 * c_sd[i] * c_sd[i]
			for i in _memes:
				if _rng.randf() >= meme_p:
					continue
				var a := _rng.randf_range(Data.MEME_JUMP[0], Data.MEME_JUMP[1])
				var j: float = a * (1.0 if _rng.randf() < 0.5 else -1.0) + log(g.fair_move(exp(a)))   # H1: fair in money
				_fair[i] += j
				_p[sn + i] *= exp(j)
		# Two passes: the shared random numbers are drawn in the same order as
		# ever (a coin's trend, its move, its price noise), then each coin's
		# move is mixed with Bitcoin's in the same minute (Data.COIN_BETA).
		for i in cn:
			if _trend_has[i] == 0 or randf() < trend_p:
				_trend[i] = randfn(0.0, t_sd[i])
				_trend_has[i] = 1
			z0[i] = randfn(0.0, 1.0)
			z1[i] = randfn(0.0, 1.0)
		var zb := z0[btc] if btc >= 0 else 0.0
		for i in cn:
			var f_log := _fair[i] + _trend[i] * m
			var z := z0[i]
			if not plain:
				z = _c_beta[i] * zb + _c_beta2[i] * z
				f_log += c_add[i]
			f_log += c_sd[i] * z
			# No pull back home (1.1): any pull made dips bounce, which the
			# market test caught. Coins wander freely within wide limits (x20
			# either way). 1.7 H1: no real floor under a coin now: a fair coin
			# drifts down slowly, and a floor would turn into a one-way bet
			# (it can rise, not fall). The only one is far below any save
			# (Data.COIN_FLOOR_LOG), so the numbers stay finite.
			var anchor := _c_log[i] + _shift[i]
			f_log = clampf(f_log, anchor - low, anchor + 3.0)
			_fair[i] = f_log
			_shift[i] *= shift_keep
			var fair := exp(f_log)
			var p := _p[sn + i]
			if p <= 0.0:
				p = fair
			# 1.7: a coin's price meets its fair price at once. Following it
			# half way each minute left half of every move for the next
			# minute, and buying after a rising minute paid about 0.3% a trade
			# (4% a day). The old market (SIM_MKT_PLAIN) keeps its follow.
			_p[sn + i] = p * exp((log(fair) - log(p)) * cf + c_noise[i] * z1[i])
		for k in g.mine_eff:
			# Mining news wears off over about two days.
			g.mine_eff[k] = 1.0 + (float(g.mine_eff[k]) - 1.0) * mine_keep
		if randf() < news_p:
			_store()
			var news_n: float = float(counters.get("news_total", 0.0))
			g._news_event()
			if float(counters.get("news_total", 0.0)) == news_n + 1.0:
				_fetch_moved(String(g.news[-1]["sym"]))
			else:
				_fetch()
		# After each step: all-time highs, then price alerts.
		if (g.market["alerts"] as Array).is_empty():
			for i in cn:
				if _p[sn + i] > _high[i]:
					_high[i] = _p[sn + i]
		else:
			_store()
			g._market_after()
			_fetch()
		if keep_at.has(step):
			keep_at[step] = _p.duplicate()
		if bot and (int(ticks) % 60 == 0 or not (g.bot["hold"] as Dictionary).is_empty()):
			_store()
			g._bot_watch()   # 1.8: the Bot Trader's safety net after every market step, live or catching up
	_store()
	if moving:
		_record(charts, keep_at)


func _step_figs(minutes: int, plain: bool, root: float) -> void:
	_fig_for = Vector2i(minutes, int(plain))
	for a in [_s_sd, _s_noise, _t_sd, _c_noise]:
		a.clear()
	for i in _sn:
		var vol := _s_vol[i]
		_s_sd.append(vol * 0.45 * root)
		_s_noise.append(vol * 0.04 * root)
	for i in _cn:
		_t_sd.append(0.0002 * _c_risk[i] / Data.COIN_RISK_MID * (1.0 if plain else Data.MOOD_TREND))
		_c_noise.append(_c_risk[i] * 0.03 * root)


func _mood_figs(id: String, root: float, c_sd: PackedFloat64Array) -> void:
	## Each coin's swing a step in this mood.
	var mvol := float(Data.MOODS[id]["vol"])
	for i in _cn:
		c_sd[i] = _c_risk[i] * 0.2 * root * (Data.MOOD_NOISE * mvol * _c_calm[i])


func _chart_steps(n: int, minutes: int, t0: int, then: int) -> Array:
	## For each chart [its points, how many it keeps, the steps it takes]: only
	## the last ones it has room for.
	var g = _g
	var out: Array = [[g.price_hist, g.MARKET_HIST, []], [g.hist_q, g.HIST_Q, []], [g.hist_h, g.HIST_H, []], [g.hist_m, g.HIST_M, []]]
	for i in n:
		var t := t0 + (i + 1) * minutes
		(out[0][2] as Array).append(i)
		if minutes >= 15 or t % 15 == 0:
			(out[1][2] as Array).append(i)
		if t % 60 == 0:
			(out[2][2] as Array).append(i)
		if t % 360 == 0:
			(out[3][2] as Array).append(i)
	if then > 0:   # (only when the two runs together fill it: nothing older is left to push out)
		if n + then >= int(out[0][1]):
			out[0][2] = (out[0][2] as Array).slice(maxi(0, n - maxi(0, int(out[0][1]) - then)))
			for sym in g.prices.keys():
				if g.price_hist.has(sym):
					g.price_hist[sym].clear()
	for ch in out:
		var steps: Array = ch[2]
		if steps.size() > int(ch[1]):
			ch[2] = steps.slice(steps.size() - int(ch[1]))
	return out


func _record(charts: Array, keep_at: Dictionary) -> void:
	## The kept steps' prices, into every chart that wants them.
	var g = _g
	var ln10 := log(10.0)
	g._heavy_cache.clear()
	for step in keep_at:
		var row: PackedFloat64Array = keep_at[step]
		for i in row.size():
			var v := row[i]
			if v > 0.0:   # Game._sig: five significant figures
				row[i] = snappedf(v, pow(10.0, floorf(log(v) / ln10) - 4.0))
		keep_at[step] = row
	for sym in g.prices.keys():
		var i: int = _at.get(sym, -1)
		var flat: float = g._sig(g.prices[sym]) if i < 0 else 0.0   # not on the market now: its price stands still
		for ch in charts:
			if (ch[2] as Array).is_empty():
				continue
			var h: Array = ch[0].get(sym, [])
			for step in ch[2]:
				h.append(flat if i < 0 else (keep_at[step] as PackedFloat64Array)[i])
			var over := h.size() - int(ch[1])
			if over == 1:
				h.pop_front()
			elif over > 0:
				h.assign(h.slice(over))
			ch[0][sym] = h
