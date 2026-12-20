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
	## Shares stay within x1000 of their base. Coins (1.7 H1: fair in money,
	## so their typical path drifts down for good, with no floor in reach)
	## stay finite, above zero and under x1000.
	for k in Data.STOCKS + Data.COINS:
		var p: float = root.get_node("Game").price(k[0])
		var coin: bool = not Data.coin(k[0]).is_empty()
		if is_nan(p) or is_inf(p) or p <= 0.0 or p > float(k[2]) * 1000.0 or (not coin and p < float(k[2]) / 1000.0):
			print("   bad price ", k[0], " ", p)
			return false
	return true


func _tiny_coins(g) -> void:
	## 1.7 H1: a coin a billionth of its base, and one pushed to the far floor,
	## still trades, locks, mines, sets alerts and saves with finite numbers.
	var keep_p: Dictionary = g.prices.duplicate()
	var keep_f: Dictionary = g.fair_log.duplicate()
	g.prices["DOGE"] = 0.15e-9
	g.fair_log["DOGE"] = log(0.15e-9)
	g.fair_log["PEPE"] = log(8.0e-6) - 1000.0   # far past the floor: the next step puts it back on it
	g.cash = 1.0e12
	var ok: bool = g.buy_asset("coin", "DOGE", 1.0e9) and is_finite(g.holding(g.coins, "DOGE")) and g.holding(g.coins, "DOGE") > 0.0
	ok = ok and g.stake("DOGE", 0.5) and is_finite(g.stake_earn_per_hour("DOGE"))
	var got: float = g.sell_asset("coin", "DOGE", 1.0)
	ok = ok and is_finite(got) and got > 0.0 and is_finite(g.alert_price("DOGE", -10.0)) and g.alert_price("DOGE", -10.0) > 0.0
	g.set_mine_target("DOGE")
	ok = ok and is_finite(g.mine_per_hour("DOGE"))
	for i in 96:
		g._tick_t = -1.0
		g.counters["market_ticks"] = float(g.counters.get("market_ticks", 0)) + 15
		g._market_tick(15)
	ok = ok and g.price("PEPE") > 0.0 and is_finite(g.price("PEPE")) and float(g.fair_log["PEPE"]) >= log(8.0e-6) - Data.COIN_FLOOR_LOG - 1.0
	var d: Dictionary = JSON.parse_string(g.save_json())
	ok = ok and d != null and float(d["prices"]["DOGE"]) > 0.0
	_ok(ok, "1.7: a coin at a billionth of its base trades, locks, mines and saves; one far below stays finite on the floor")
	# Loaded back as it was: no lift, no refusal. (A save writes prices to
	# about 17 decimal places, so one far below a penny's billionth comes back
	# as 0 and is set from its fair price on the next step; fair_log is a log
	# and keeps it.)
	g.prices["DOGE"] = 0.15e-9
	g.fair_log["DOGE"] = log(0.15e-9)
	var fl_pepe: float = float(g.fair_log["PEPE"])
	var keep_file := FileAccess.get_file_as_string(g.SAVE_PATH) if FileAccess.file_exists(g.SAVE_PATH) else ""
	g._write_save(g.save_json())
	g.load_game()
	if keep_file != "":
		var f := FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)
		f.store_string(keep_file)
		f.close()
	var same := func(a: float, b: float) -> bool: return absf(a - b) <= absf(b) * 1e-9
	_ok(same.call(g.price("DOGE"), 0.15e-9) and same.call(float(g.fair_log["DOGE"]), log(0.15e-9)) and same.call(float(g.fair_log["PEPE"]), fl_pepe),
		"1.7: a save with fallen coins loads them as they were (Dogecoin %s, was 1.5e-10)" % str(g.price("DOGE")))
	g.prices = keep_p
	g.fair_log = keep_f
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
		# The minute count moves as in play (the moods and meme jumps are
		# seeded by it: a fixed count drew the same numbers every minute).
		g.counters["market_ticks"] = float(g.counters.get("market_ticks", 0)) + 1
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
	_tiny_coins(g)
	_endless(g)
	_videos_huge(g)
	_videos_batch(g)
	_review_dec(g)
	g.save_game()
	g.load_game()
	_ok(_sane() and g.news.size() <= g.NEWS_MAX, "save and load after stress")
	g.sim_time = -1.0
	_save_safety(g)
	g.reset_game()
	# A fresh game with the money for a PC but no company yet: the reason is the
	# unlock, never "Need -£200 more".
	g.cash = g.pc_price() + 200.0
	var why_pc: String = g.pc_buy_problem()
	_ok(not g.can_buy_pc() and why_pc.begins_with("Opens") and not why_pc.contains("-"), "Buy a PC before it opens says why (%s)" % why_pc)
	g.cash = 0.0
	_pc_grant_safe(g)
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


func _videos_huge(g) -> void:
	## 1.7 step 2: a channel at the subscriber ceiling, 300 Quick record
	## uploads in one day and a year of views stay finite, keep at most
	## VID_KEEP videos, pay inside the day's soft limit and round-trip the save.
	g.reset_game(true)
	g.sim_time = 1.8e9
	g.cash = 1.0e9
	g._pc_grant(["camera", "editor", "tube", "studio", "mail"])
	g.pc["net"] = Data.NET_LEVELS.size() - 1
	g.pc["parts"]["ram"] = Data.PC_PARTS["ram"]["max"]
	g.pc["parts"]["storage"] = Data.PC_PARTS["storage"]["max"]
	g.open_business("shop", "Sam's Shop")
	g.recalc()
	g.channel["subs"] = 1.0e15   # past the ceiling on purpose
	g.channel["mg_n"] = 50
	g.channel["mg_sum"] = 5000.0
	g.channel["xp"] = 1.0e9
	var spam_ok := true
	var hours_promised := 0.0
	var t_day: float = float(g.channel["t"])
	var v_top := 0.0
	for i in 300:
		if not g.quick_record("pranks", 3):
			break
		var rid: int = int(g.recordings[-1]["id"])
		g.edit_video(rid)
		g.advance(3600.0)
		g.channel["t"] = t_day   # E2: the day counts paid time; all 300 go into one 24 h
		var pre: Dictionary = g.upload_preview(rid, 0, 0)
		v_top = maxf(v_top, float(pre.get("views", 0.0)))
		hours_promised += float(pre.get("pay", 0.0)) / maxf(1.0, g.reward_income())
		spam_ok = spam_ok and g.upload_video(rid, 0, 0)
		g.advance(60.0)
	# The most one full video can promise: Long, quality 100, the best title
	# on a trending day, the best thumbnail. (The channel's paid clock is
	# held at one moment for the uploads, so all 300 are one day's.)
	var full_h: float = g.views_pay_h(v_top * float(Data.VID_LUCK_CLAMP[1]), 3)   # 1.11.4: the most views one upload could get, as pay
	_ok(spam_ok and hours_promised > 0.0 and hours_promised <= full_h * float(Data.VID_FULL_DAY) * 2.2, "1.7: 300 uploads in a day promise at most about twice VID_FULL_DAY full videos (%.1f h of income, one is at most %.1f h)" % [hours_promised, full_h])
	_ok(float(g.channel["subs"]) <= Data.VID_SUBS_MAX and g.videos.size() <= Data.VID_KEEP, "1.7: subscribers stay at the ceiling (%s), the list stays short (%d)" % [g.money_short(float(g.channel["subs"])), g.videos.size()])
	for w in 52:
		g.sim_time += 7 * 86400.0
		g.apply_offline(7 * 86400.0)
	var fin: bool = is_finite(g.cash) and is_finite(float(g.channel["views"])) and is_finite(g.video_earned()) and g.cash < g.MONEY_MAX
	for v in g.videos:
		fin = fin and is_finite(float(v["views"])) and float(v["views"]) <= float(v["pot"]) + 1.0
	_ok(fin and g.videos.size() <= Data.VID_KEEP, "1.7: a year of views on a huge channel stays finite (%s views, %d videos kept)" % [g.money_short(float(g.channel["views"])), g.videos.size()])
	var back = JSON.parse_string(g.save_json())
	_ok(typeof(back) == TYPE_DICTIONARY and g.save_problem(back) == "", "1.7: and the save passes the backup checks")
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])


static func _promo_got(g) -> float:
	## Promotions' ad pay paid so far (each one's pay x the share of its window gone).
	var t := 0.0
	for v in g.videos:
		t += float(v.get("pr_p", 0.0)) * float(v.get("pr_f", 0.0))
	return t


func _videos_batch(g) -> void:
	## 1.7 step 2, the worst case for the pay limits: flat income, a big
	## channel, perfect Long videos on a trending topic (or a sponsor's) with
	## the best title and thumbnail, uploaded eight at once each 24 h of paid
	## time for 12 days, every sponsor taken (Mail). ALL video money a day
	## (views, sponsors and merch: E1) must settle under VID_BATCH_MAX of a
	## day's reward income.
	g.reset_game(true)
	g.sim_time = 1.8e9
	g.cash = 1.0e9
	g.counters["run_earned"] = Data.MID_TO   # 1.8.1: the pace curve flat, so income holds still
	g._pc_grant(["camera", "editor", "tube", "mail", "studio"])   # 1.8 play test: without Studio the promotions below never ran
	g.pc["net"] = Data.NET_LEVELS.size() - 1
	g.pc["parts"]["ram"] = Data.PC_PARTS["ram"]["max"]
	g.pc["parts"]["storage"] = Data.PC_PARTS["storage"]["max"]
	g.open_business("shop", "Sam's Shop")
	g.recalc()
	g.channel["subs"] = 1.0e6
	g.channel["mg_n"] = 50
	g.channel["mg_sum"] = 5000.0
	g.channel["xp"] = 1.0e9
	g.channel["uploaded"] = 1   # Mail opens after a first upload
	var ri: float = g.reward_income()
	var shares: Array = []
	var pr_paid := 0.0
	var pr_avg := 0.0
	var pr_spent0: float = float(g.counters.get("promo_spent", 0.0))
	for day in 12:
		g.sim_time += 86400.0
		var p0: float = g.video_earned()
		var g0 := _promo_got(g)
		var t0: float = float(g.channel["t"])
		var topic: String = String(g.trending_topics()[0])
		var topics: Array = []
		for sp in g.sponsors():
			if String(sp["state"]) == "offer":
				g.accept_sponsor(int(sp["id"]))
			if String(sp["state"]) == "deal":
				topics.append(String(sp["topic"]))
		while topics.size() < 8:
			topics.append(topic)
		for k in 8:
			g.quick_record(String(topics[k]), 3)
		for r in g.recordings.duplicate():
			while g.edit_block_reason(int(r["id"])) != "":
				g.advance(60.0)
			g.edit_video(int(r["id"]))
		while g.editing_count() > 0:
			g.advance(60.0)
		var spent := 0.0
		for v in g.videos.duplicate():
			if String(v["state"]) == "edited":
				var id := int(v["id"])
				var bp: Array = g.best_pick(id)   # 1.8: the best title and thumbnail pair
				g.upload_video(id, int(bp[0]), int(bp[1]))
		# 1.8: and three Big promotions a day (the most allowed) on videos still getting views.
		g.advance(600.0)
		for v in g.videos.duplicate():
			if g.promo_block_reason(int(v["id"]), 2) == "":
				g.cash = maxf(g.cash, g.promo_price(2))
				if g.promote(int(v["id"]), 2):
					pr_paid += float(v["pr_p"])
					pr_avg += float(v["pr_p"]) / float(v["pr_luck"])   # its ad pay at average luck
		g.advance(maxf(1.0, 86400.0 - (float(g.channel["t"]) - t0)))   # 24 h of paid time a round
		for sp in g.deals_ready():
			g.claim_deal(int(sp["id"]))   # 1.8: deal money is claimed in Mail
		g.channel["subs"] = 1.0e6   # flat, like the income
		# 1.8 play test: a promotion's ad pay is its own price coming back (about
		# all of it on average, checked below), so it is outside the share: the
		# share is every other video money (promotions still add subscribers,
		# views and viral chance to it).
		shares.append((g.video_earned() - p0 - (_promo_got(g) - g0)) / (24.0 * ri))
	var late := 0.0
	for i in range(6, shares.size()):
		late = maxf(late, float(shares[i]))
	print("   video pay a day as a share of a day's reward income: ", shares.map(func(x): return snappedf(x, 0.01)))
	var pr_spent: float = float(g.counters.get("promo_spent", 0.0)) - pr_spent0
	var pr_gain := (pr_avg - pr_spent) / (12.0 * 24.0 * ri)   # on average: luck only spreads it
	_ok(pr_spent > 0.0 and pr_paid <= pr_spent * 1.7 and pr_gain <= 0.06, "1.10.5: three Big promotions a day pay back %d%% of their price as ad pay (%d%% at average luck), on average a gain of %.1f%% of a day's reward income (never a money printer: at most 170%%, 6%%)" % [int(pr_paid / maxf(1.0, pr_spent) * 100.0), int(pr_avg / maxf(1.0, pr_spent) * 100.0), pr_gain * 100.0])
	_ok(absf(g.reward_income() - ri) < ri * 0.01 and late <= VID_BATCH_MAX, "1.7: eight perfect videos a day, every sponsor, three Big promotions (1.8) and merch settle at %d%% of a day's reward income (at most %d%%)" % [int(late * 100.0), int(VID_BATCH_MAX * 100.0)])
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])


const VID_BATCH_MAX := 0.4   # BALANCE.md, 1.7 step 2: about a third at worst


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


# ---- 1.8 save safety (S2, S3) -------------------------------------------------

const SAVE_FILES := ["user://save.json", "user://save.json.bak", "user://save.json.tmp", "user://save.corrupt.json"]


func _put_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _clear_saves() -> void:
	for p in SAVE_FILES:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("save.v"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))


func _rich_save(g) -> Dictionary:
	## A game with something in every part that matters: companies,
	## properties, shares, coins, the bank, rebirths and cash.
	g.reset_game(true)
	g.unlock_all()   # a rich save is past every C1 unlock
	g._pc_grant(["stocks", "wallet", "miner"])
	g.cash = 1.0e15
	var n := 0
	for b in Data.BUSINESSES:
		if n >= 4:
			break
		if g.open_business(String(b["id"]), "Sam's " + String(b["name"])):
			g.buy_units(String(b["id"]), 3)
			n += 1
	for i in 3:
		g.buy_property(i)
	g.buy_asset("share", "NRV", 1.0e6)
	g.buy_asset("coin", "BTC", 1.0e6)
	g.buy_asset("coin", "SOL", 1.0e6)
	g.deposit(1.0e9)
	g.rebirth["count"] = 3
	g.counters["clock_seen"] = g.now()
	g.cash = 4.0e14
	g.recalc()
	return JSON.parse_string(g.save_json())


func _core(g) -> Dictionary:
	return {"cash": g.cash, "biz": g.biz.keys(), "props": g.props.size(), "shares": g.shares.size(), "coins": g.coins.size(),
		"bank": g.savings(), "rebirth": int(g.rebirth.get("count", 0))}


func _same_core(a: Dictionary, b: Dictionary) -> bool:
	var keys_a: Array = a["biz"].duplicate()
	var keys_b: Array = b["biz"].duplicate()
	keys_a.sort()
	keys_b.sort()
	return absf(float(a["cash"]) - float(b["cash"])) <= absf(float(b["cash"])) * 0.01 and keys_a == keys_b and a["props"] == b["props"] \
		and a["shares"] == b["shares"] and a["coins"] == b["coins"] and absf(float(a["bank"]) - float(b["bank"])) <= absf(float(b["bank"])) * 0.01 + 1.0 \
		and a["rebirth"] == b["rebirth"]


func _break(d: Dictionary, path: Array, v) -> Dictionary:
	var out: Dictionary = d.duplicate(true)
	var at = out
	for i in path.size() - 1:
		at = at[path[i]]
	at[path.back()] = v
	return out


func _paths(v, pre: Array, out: Array, depth: int) -> void:
	## Every place in a save, three levels down (the big histories are left
	## to their first entries, so the list stays short).
	if depth > 3:
		return
	if typeof(v) == TYPE_DICTIONARY:
		var n := 0
		for k in v.keys():
			n += 1
			if n > 6 and pre.size() > 0 and String(pre[0]) in ["price_hist", "hist_q", "hist_h", "hist_m", "prices", "fair_log", "moods", "trends", "coin_shift"]:
				break
			out.append(pre + [k])
			_paths(v[k], pre + [k], out, depth + 1)
	elif typeof(v) == TYPE_ARRAY and not (v as Array).is_empty():
		out.append(pre + [0])
		_paths(v[0], pre + [0], out, depth + 1)


func _load_case(g, text: String) -> Dictionary:
	## Loads a save file and plays a little of it: an hour of market, a
	## recalc, the day's checks and a save. Returns what survived.
	_clear_saves()
	_put_text("user://save.json", text)
	g.load_game()
	if not g.save_blocked:
		for i in 4:
			g.counters["market_ticks"] = float(g.counters.get("market_ticks", 0)) + 15
			g._market_tick(15)
		g.recalc()
		g._record_prices(15)
		g.net_worth()
		g.save_json()
	return _core(g)


func _save_safety(g) -> void:
	var base := _rich_save(g)
	var base_text := JSON.stringify(base)
	var want := _load_case(g, base_text)
	_ok(not g.save_blocked and g.load_notice == "" and want["biz"].size() == 4 and want["props"] == 3 and want["rebirth"] == 3 and float(want["bank"]) > 0.0,
		"1.8: a sound rich save loads with no notice (4 companies, 3 properties, the bank, 3 rebirths)")
	# The three the audit named: a fair-price repair over a damaged price, a
	# damaged clock guard, a version that isn't a number.
	var named := [[["prices", "BTC"], null, "prices.BTC = null"], [["counters", "clock_seen"], null, "counters.clock_seen = null"],
		[["version"], "x", "version = \"x\""], [["fair_log", "SOL"], [], "fair_log.SOL = []"], [["bank", "saved"], null, "bank.saved = null"]]
	for c in named:
		var got := _load_case(g, JSON.stringify(_break(base, c[0], c[1])))
		var kept := _same_core(got, want) if c[0][0] != "bank" else _same_core(got, want.merged({"bank": got["bank"]}, true))
		_ok(kept and not g.save_blocked and g.load_notice != "" and FileAccess.file_exists("user://save.corrupt.json"),
			"1.8: a save with %s loads the rest of the game whole, says so and keeps the damaged file aside" % c[2])
	for bad_v in ["x", -1.0, 2.5, null, []]:
		var vx := _break(base, ["version"], bad_v)
		vx["market"]["mood"] = "bull"
		_load_case(g, JSON.stringify(vx))
		# A market minute during the load can end the mood by chance (more
		# often on a busy machine): then "since" moved on with it.
		var moved: bool = float(g.market.get("since", 0.0)) > float((vx["market"] as Dictionary).get("since", 0.0))
		_ok((g.coin_mood() == "bull" or moved) and g.channel.size() == (base["channel"] as Dictionary).size() and g.load_notice != "",
			"1.8: a damaged version number (%s) never re-runs old upgrades over a new save (the market's mood and the channel stay) and says so" % str(bad_v))
	# A damaged main with a good .bak: the good copy loads.
	_clear_saves()
	_put_text("user://save.json", JSON.stringify(_break(base, ["biz"], "x")))
	_put_text("user://save.json.bak", base_text)
	g.load_game()
	_ok(_same_core(_core(g), want) and g.load_notice.contains("last good copy"), "1.8: a damaged main with a good .bak loads the .bak (every company kept)")
	# Breaks at random (seeded) all over the save, with every kind of bad value.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1808
	var places: Array = []
	_paths(base, [], places, 0)
	var bads := [null, "x", [], {}, -1.0, true]
	var lost: Array = []
	var cases := 0
	for i in 120:
		var at: Array = places[rng.randi() % places.size()]
		var bad = bads[rng.randi() % bads.size()]
		var text := JSON.stringify(_break(base, at, bad))
		var got := _load_case(g, text)
		cases += 1
		# A break inside the core itself may lose that part; then the game
		# must say so and keep the damaged file aside (never silently).
		var core_hit: bool = String(at[0]) in ["cash", "biz", "props", "shares", "coins", "bank", "rebirth"]
		if at.size() == 1 and core_hit and g._same_kind(bad, base[at[0]]):
			continue   # an empty book in place of a full one is a sound save, just a different game
		var told: bool = g.load_notice != "" and FileAccess.get_file_as_string("user://save.corrupt.json") == text
		if not (_same_core(got, want) or (core_hit and told)) or g.save_blocked:
			lost.append("%s=%s" % [".".join(at.map(func(x): return str(x))), str(bad)])
	_ok(lost.is_empty(), "1.8: %d random breaks across the save: the companies, properties, holdings, bank, rebirths and cash always survive or the game says so and keeps the file %s" % [cases, str(lost.slice(0, 6))])
	# The latch: a load that didn't keep the core is never saved over.
	_clear_saves()
	_put_text("user://save.json", base_text)
	g.load_game()
	var d2: Dictionary = base.duplicate(true)
	d2["cash"] = 5.0
	_ok(g._load_kept(base) and not g._load_kept(d2), "1.8: the load check sees a game that doesn't hold what its file holds")
	g._load_whole = false   # as when a load stopped part-way, before its own check
	g.cash += 1.0e6
	g.save_game()
	_ok(FileAccess.get_file_as_string("user://save.json") == base_text, "1.8: a load that stopped part-way is never saved over")
	g._load_whole = true
	g._hold_damaged()
	g.cash += 1.0e6
	g.save_game()
	_ok(FileAccess.get_file_as_string("user://save.json") == base_text and not FileAccess.file_exists("user://save.json.tmp"),
		"1.8: a game that didn't load whole is never saved over (the file is byte for byte as it was)")
	# S3: an older save is kept once before it is upgraded; two such copies stay.
	_clear_saves()
	var old: Dictionary = base.duplicate(true)
	old["version"] = 31
	old.erase("sol_version")
	var old_text := JSON.stringify(old)
	_put_text("user://save.v20.json", "{}")
	_put_text("user://save.v21.json", "{}")
	_put_text("user://save.json", old_text)
	g.load_game()
	g.save_game()
	var kept: Array = []
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("save.v"):
			kept.append(f)
	kept.sort()
	_ok(FileAccess.get_file_as_string("user://save.v31.json") == old_text and kept == ["save.v21.json", "save.v31.json"] and int(JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))["version"]) == g.SAVE_VERSION,
		"1.8: a v31 save is kept as save.v31.json, byte for byte, before the upgrade; only the newest two copies stay (%s)" % str(kept))
	g.load_game()
	_ok(FileAccess.get_file_as_string("user://save.v31.json") == old_text, "1.8: a save already upgraded makes no new copy")
	_clear_saves()


func _pc_grant_safe(g) -> void:
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps


func _review_dec(g) -> void:
	## 1.12 stress review: what the testers broke, each now held.
	# Buffs after the clock went back while Sol was shut.
	g.ibost_until = g.now() + 1.0e9
	g.ibost_ready_at = g.now() + 2.0e9
	g.boost_until = g.now() + 3.0e8
	g.boost_ready_at = g.now() + 4.0e8
	g.lf["b_until"] = g.now() + 1.0e9
	g.clamp_buffs()
	_ok(g.ibost_left() <= g.IBOOST_LEN_S + 1.0 and g.ibost_cooldown_left() <= g.IBOOST_LEN_S + g.IBOOST_COOLDOWN_S + 1.0
		and g.boost_until <= g.now() + g.BOOST_LEN_S + 1.0 and g.boost_ready_at <= g.boost_until + g.BOOST_COOLDOWN_S + 1.0
		and float(g.lf["b_until"]) <= g.now() + Data.LF_BOOST_S + 1.0, "a buff and its wait never run past their length from now after a load")
	var keep: float = g.sim_time
	g.ibost_until = g.now() + g.IBOOST_LEN_S
	g.ibost_ready_at = g.ibost_until + g.IBOOST_COOLDOWN_S
	g.save_game()
	g.sim_time = keep - 86400.0 * 365.0   # the clock a year back, then Sol opens
	g.load_game()
	_ok(g.ibost_left() <= g.IBOOST_LEN_S + 1.0 and g.ibost_cooldown_left() <= g.IBOOST_LEN_S + g.IBOOST_COOLDOWN_S + 1.0,
		"the clock set back while shut can't stretch the x2 (%.0f h left)" % (g.ibost_left() / 3600.0))
	g.sim_time = keep
	g.ibost_until = 0.0
	g.ibost_ready_at = 0.0
	g.boost_until = 0.0
	g.boost_ready_at = 0.0
	g.lf["b_until"] = 0.0
	# Typed bets: a decimal comma is refused, a thousands comma is read.
	_ok(is_equal_approx(load("res://scripts/casino_game.gd").parse_bet("1,200", 1e9), 1200.0) and is_equal_approx(load("res://scripts/casino_game.gd").parse_bet("1,200,000", 1e9), 1.2e6)
		and load("res://scripts/casino_game.gd").parse_bet("1,5M", 1e9) < 0.0 and load("res://scripts/casino_game.gd").parse_bet("1,2,3", 1e9) < 0.0,
		"a bet of 1,5M is not read as 15M; 1,200 is 1200")
	# Backup codes: savings or chips below zero are refused.
	var d: Dictionary = g.to_dict().duplicate(true)   # to_dict shares the live bank and casino
	d["bank"]["saved"] = -5.0
	_ok(g.save_problem(d) != "", "a code with savings below zero is refused")
	d = g.to_dict().duplicate(true)
	d["casino"]["chips"] = -5.0
	_ok(g.save_problem(d) != "", "a code with chips below zero is refused")
	var why: String = g.save_problem(g.to_dict())
	_ok(why == "", "the game's own code still passes (%s)" % why)
	# Odd ids are refused, not a script error.
	var c0: float = g.cash
	_ok(not g.buy_item("relics", 9999) and not g.buy_item("nope", 0) and not g.collection_done("nope") and g.collection_count("nope") == 0 and g.cash == c0,
		"an item or collection that doesn't exist buys nothing")
	# v54 (1.12): tree prices grow with depth; an older save keeps every node
	# owned and exactly its spare points.
	var d53: Dictionary = g.to_dict().duplicate(true)
	var own := {}
	var old_cost := 0
	var new_cost := 0
	for n in RebirthTree.nodes():
		if int(n["cost"]) > 0 and own.size() < 40 and (int(n.get("depth", 0)) % 3 == 0 or int(n.get("depth", 0)) > 20):
			own[String(n["id"])] = true
			old_cost += int(n["cost_v53"])
			new_cost += int(n["cost"])
	d53["version"] = 53
	d53["rebirth"]["nodes"] = own
	d53["rebirth"]["earned"] = old_cost + 123
	d53["rebirth"]["mastery"] = {}
	var m54: Dictionary = g._migrate(d53)
	_ok(int(m54["version"]) >= 54 and (m54["rebirth"]["nodes"] as Dictionary).size() == own.size() and int(m54["rebirth"]["earned"]) - new_cost == 123 and new_cost > old_cost,
		"v54: deeper nodes cost more (%d to %d for %d owned), owned nodes and 123 spare points stay" % [old_cost, new_cost, own.size()])
	var deep_ok := true
	for n in RebirthTree.nodes():
		if int(n["cost"]) > 0 and int(n["cost"]) != RebirthTree.depth_price(float(n["base_cost"]), int(n.get("depth", 1))):
			deep_ok = false
	_ok(deep_ok and RebirthTree.depth_price(10.0, 1) == roundi(10.0 * Data.RBP_TREE_X), "every node's price is its base x RBP_TREE_X x the depth curve (depth 1 as before)")
	# The owner's case: about £3T, about 90 nodes owned near the centre and a
	# rebirth worth 1,184 points. After v54 the same nodes and spare points,
	# and those 1,184 points buy far fewer of the next nodes.
	var d_own: Dictionary = g.to_dict().duplicate(true)
	var own90 := {"core": true}
	var v53_spent := 0
	while own90.size() < 91:
		var pick := ""
		for n in RebirthTree.nodes():
			var id := String(n["id"])
			if own90.has(id) or int(n["cost"]) <= 0:
				continue
			var linked := false
			for l in n.get("links", []):
				linked = linked or own90.has(String(l))
			if linked and (pick == "" or int(n["cost_v53"]) < int(RebirthTree.node(pick)["cost_v53"])):
				pick = id
		own90[pick] = true
		v53_spent += int(RebirthTree.node(pick)["cost_v53"])
	d_own["version"] = 53
	d_own["cash"] = 3.0e12
	d_own["rebirth"]["nodes"] = own90.duplicate()
	d_own["rebirth"]["earned"] = v53_spent + 40
	d_own["rebirth"]["mastery"] = {}
	var m_own: Dictionary = g._migrate(d_own)
	var new_spent := 0
	for id in own90.keys():
		new_spent += int(RebirthTree.node(String(id)).get("cost", 0))
	_ok((m_own["rebirth"]["nodes"] as Dictionary).size() == 91 and int(m_own["rebirth"]["earned"]) - new_spent == 40 and float(m_own["cash"]) == 3.0e12,
		"v54, a save like the owner's (90 nodes, £3T): every node kept and 40 spare points stay 40")
	var buys := []
	for key in ["cost_v53", "cost"]:
		var have := own90.duplicate()
		var pts := 1184
		var k := 0
		while true:
			var best := ""
			for n in RebirthTree.nodes():
				var id := String(n["id"])
				if have.has(id) or int(n["cost"]) <= 0:
					continue
				var ok_l := false
				for l in n.get("links", []):
					ok_l = ok_l or have.has(String(l))
				if ok_l and (best == "" or int(n[key]) < int(RebirthTree.node(best)[key])):
					best = id
			if best == "" or int(RebirthTree.node(best)[key]) > pts:
				break
			pts -= int(RebirthTree.node(best)[key])
			have[best] = true
			k += 1
		buys.append(k)
	_ok(int(buys[1]) * 3 <= int(buys[0]) * 2, "1,184 points after 90 nodes buy %d nodes now, %d at the old prices (at most two thirds)" % [buys[1], buys[0]])
	# A game's name keeps no hidden or direction-flipping characters.
	var was: String = g.slot_name(1)
	var kept: String = g.rename_slot(1, "Sam\u200b\u202e\ufeffs game")
	g.rename_slot(1, was)
	_ok(kept == "Sams game", "a game's name drops zero-width and right-to-left characters (%s)" % kept.c_escape())
