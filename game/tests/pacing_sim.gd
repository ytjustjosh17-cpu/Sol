extends SceneTree
## Pacing simulator: a robot player plays a few short sessions a day.
##   godot --headless --path game -s res://tests/pacing_sim.gd -- [days]
##   godot --headless --path game -s res://tests/pacing_sim.gd -- check
## "check" (tools/check_all.sh, lane b, so CI too): one seeded week, then the
## pace must sit in wide ranges (CHECK_RANGES). It catches a change that makes
## the game far faster or slower by accident; the full runs in BALANCE.md
## are still the real measure. It also checks the thorough habits use the
## buttons' own Game calls (_check_habits).

var g
var log_lines: Array = []
var marks := {}
var trader := ""   # "", "news" (buy good news) or "dip" (buy bad news)
var trade_profit := 0.0


func _initialize() -> void:
	_run.call_deferred()


var policy := "never"   # rebirth policy (SIM_REBIRTH): never, asap, patient, rate (the Good time marker), sched (SIM_SCHED sweeps), old (the rate rule before C2)
var check_mode := false
const CHECK_DAYS := 7
# [milestone key, earliest day, latest day] for the seeded check week. Wide on
# purpose: the aim is to catch a pace that is several times off, not to pin
# today's numbers (seed 1234, thorough robot, 1.5.3: £1M day 2.9, £10M day 4.9).
const CHECK_RANGES := [["biz1", 0.0, 1.0], ["biz3", 0.2, 3.0], ["nw6", 1.0, 6.0], ["nw7", 2.0, 7.0]]
# "rebirths" (check_all, so CI too; 1.12, owner: "pretty easy after the second
# rebirth"): the rate robot plays REB_DAYS with every rebirth, and from the
# third run on, every run until the whole tree must last REB_MIN_RUN days.
const REB_DAYS := 40
const REB_MIN_RUN := 2.5   # the rate robot waits at least 2 paid days; before 1.12 runs 6 on took 2.0
var reb_mode := false
var run_lengths: Array = []   # [run number, days] for every finished run
const CHECK_WORTH := [2.0e7, 5.0e9]   # net worth after the week (1.5.3: £148M; SIM_PLAIN=1 £120M)
var run := 1
var run_start := 0.0
var best_rate := 0.0
var tree_said := false
var run_peak := 0.0
var run_rates: Array = []
var run_opened := false
var empty_rebirths := 0   # C2: rebirths that bought no tree node (should be none)
# C3 (1.9): deserts. The play time between real steps (an expansion, merger,
# property, item, synergy, head office upgrade or megaproject stage: not a
# unit or a level), and the longest such wait after day 21 of the game.
var step_n := -1
var step_t := 0.0
var desert := [0.0, 0.0]   # [longest wait in seconds, the day it ended]


func _mark(key: String, label: String) -> void:
	if run > 1:
		key = "r%d_%s" % [run, key]
		label = "run %d: %s" % [run, label]
	if not marks.has(key):
		var d: float = (g.sim_time - g.started_at) / 86400.0
		marks[key] = d
		print("  %-34s day %5.1f" % [label, d])


func _trade() -> void:
	## Sells last session's trade, then bets 30% of cash on the newest headline.
	if trader == "hold":
		_hold_trade()
		return
	if g.has_meta("trade"):
		var tr: Array = g.get_meta("trade")
		var got: float = g.sell_asset(tr[0], tr[1], 1.0)
		trade_profit += got - float(tr[2])
		g.remove_meta("trade")
	if g.news.is_empty():
		return
	var it: Dictionary = g.news[g.news.size() - 1]
	var sym := String(it["sym"])
	var kind := "share" if not g._stock(sym).is_empty() else ("coin" if not g._coin(sym).is_empty() else "")
	if kind == "" or g.holding(g.shares if kind == "share" else g.coins, sym) > 0.0:
		return
	var up := float(it["pct"]) > 0.0
	if (trader == "news" and up) or (trader == "dip" and not up):
		var amt: float = g.cash * 0.3
		if amt > 100.0 and g.buy_asset(kind, sym, amt):
			g.set_meta("trade", [kind, sym, amt])


var holds: Array = []   # [sym, cash spent, buy time]


func _hold_trade() -> void:
	## Buys every coin crash with most of the cash and holds for 3 days.
	for i in range(holds.size() - 1, -1, -1):
		var h: Array = holds[i]
		if g.sim_time - float(h[2]) >= 3 * 86400.0:
			trade_profit += g.sell_asset("coin", h[0], 1.0) - float(h[1])
			holds.remove_at(i)
	for k in range(g.news.size() - 1, maxi(-1, g.news.size() - 6), -1):
		var it: Dictionary = g.news[k]
		var sym := String(it["sym"])
		if g._coin(sym).is_empty() or float(it["pct"]) > -10.0 or float(it["t"]) < g.sim_time - 6 * 3600.0:
			continue
		if g.coins.has(sym):
			continue
		var amt: float = g.cash * 0.8
		if amt > 100.0 and g.buy_asset("coin", sym, amt):
			holds.append([sym, amt, g.sim_time])


var gamble_net := 0.0
var gamble_jackpots := 0
var gamble_sessions := 0
var gamble_staked := 0.0
var gamble_gross := 0.0
var gamble_got := 0.0
var gamble_paid := 0.0
var gamble_jp_total := 0.0
var gamble_rake := 0.0   # rakeback claimed into chips
var _slot: SlotMath


func _gamble() -> void:
	## Gambler persona (SIM_GAMBLE=1): 40 max-bet spins on the high-risk slot
	## every session, playing out free spins, then cashing out.
	if not g.casino_open():
		return   # opens with the Sol Casino node after a rebirth
	if _slot == null:
		_slot = SlotMath.new("vault", 4242 + int(OS.get_environment("SIM_SEED")))
	var line: float = g.casino_ref_bet() / float(SlotMath.LINES)
	var need: float = g.casino_ref_bet() * 40.0
	if g.cash < need * 2.0:
		return
	var c0: float = g.cash
	gamble_sessions += 1
	if OS.get_environment("SIM_JP") == "1" and gamble_sessions % 10 == 1:
		g.jp_force = 1   # luckiest-ever persona: a jackpot every 10th session
	g.buy_chips(need)
	g.casino_game = "vault"   # the lobby sets it as the game opens: rakeback reads its edge
	# Rakeback: what is paid in full is claimed every session (Claim);
	# SIM_RAKE=now also takes this week's at 90% (Claim all now).
	gamble_rake += g.rake_claim(OS.get_environment("SIM_RAKE") == "now")
	var free := 0
	for i in 40:
		if not g.casino_stake(line * SlotMath.LINES):
			break
		var r: Dictionary = _slot.spin(line)
		gamble_gross += float(r["total"])
		gamble_got += g.casino_pay(float(r["total"]), true, line * SlotMath.LINES)
		free += int(r["free_spins_awarded"])
		while free > 0:
			free -= 1
			var fr: Dictionary = _slot.spin(line, true)
			gamble_gross += float(fr["total"])
			gamble_got += g.casino_pay(float(fr["total"]), true, line * SlotMath.LINES)
			free += int(fr["free_spins_awarded"])
		var jp: float = g.settle_jackpot()   # the game pays a won jackpot when the round ends
		if jp > 0.0:
			gamble_jackpots += 1
			gamble_jp_total += jp
	gamble_staked += need
	gamble_paid += g.chips()
	g.cash_out(g.chips())
	gamble_net += g.cash - c0




func _session(visit_s: float) -> void:
	# 1.11: Landfall's matches first (the visit was made longer by them). By
	# default the match time earns nothing else: deals, suns, the auto clicker
	# and taps get the visit's usual seconds, so the robot's daily play stays
	# what the pace targets assume and only Landfall's own pay and x2 are
	# measured. SIM_LF_EXT=1: the longer visit counts as play time too (the
	# keen player who sits longer; BALANCE.md "Landfall (1.11)").
	var lf_s := _lf_play()
	var active_s := visit_s if OS.get_environment("SIM_LF_EXT") == "1" else maxf(0.0, visit_s - lf_s)
	var d0: Dictionary = _snap() if diary else {}
	var earned0: float = g.total_earned
	if OS.get_environment("SIM_GAMBLE") == "1":
		_gamble()
	if OS.get_environment("SIM_LOAN") == "1" and g.loan().is_empty() and g.cash >= 0.0:
		g.take_loan(g.loan_limit())   # borrower persona: always the biggest loan
	if trader in ["news", "dip", "hold"]:
		_trade()
	# C1: the visit's play time (the rescue rule and the New line), as the
	# game counts it in _process.
	g.unlock_play(active_s)
	# Tap for a while (3 taps a second), using the tap boost when ready.
	if g.boost_ready():
		g.start_boost()
	# 1.11: Landfall's x2 at the start of a later visit's tapping, as a
	# player would use it.
	if _lf_on() and OS.get_environment("SIM_LF_X2") != "0" and (g.run_gain() > g.rebirth_min() * 0.02 if sit else sess_i == 2 % session_n) and g.lf_boost_have() and g.lf_boost_start():
		lf_log["boosts"] += 1
	# Deals turn up while playing; the robot takes every one.
	if trader != "nodeals":
		g.tick_deals(active_s)
		if not g.deal.is_empty():
			g.accept_deal()
	# Golden suns turn up while playing; the robot catches every one.
	if trader != "nodeals":
		var before_c: int = g.sun_count
		g.tick_sun(active_s)
		if g.sun_count > before_c:
			g.catch_sun()
			# The robot's taps are instant, so turn buffs into what they'd pay
			# over their real length (20 s of taps at 3 a second, 10 min of Rush).
			if g.last_sun == "frenzy":
				g.frenzy_until = 0.0
				g._earn(_frenzy_tap() * Data.FRENZY_S * (_taps_s() if sit else 3.0))
			elif g.last_sun == "rush":
				g.rush_until = 0.0
				g._earn(g.rush_per_hour() * Data.RUSH_S / 3600.0)   # boosts add up, as the game pays it
	# SIM_VIDEOS=1: record a video first; the mini-game's rounds are time
	# not spent tapping.
	var rec_s := _vid_record() if videos_on else 0.0
	var tap_start: float = g.total_earned
	var rate := _taps_s()
	var taps := int(maxf(0.0, active_s - rec_s - (lf_s if visit_s == active_s else 0.0)) * rate)
	# Taps never tire (owner 1.11.x removed "Tired"): every tap pays in full,
	# as tap() does. The auto clicker has its own heat inside the game (a1
	# M7), so the robot just calls auto_tick.
	# The tap boost lasts BOOST_LEN_S of real time, so only that many seconds
	# of taps get it (the robot's taps are instant, so end it by count).
	var boosted := int(g.BOOST_LEN_S * rate) if g.boost_active() else 0
	# A long visit boosts again each time the wait is over (as a player would).
	var again := 0
	if boosted > 0:
		var nb: float = g.BOOST_LEN_S + minf(g.BOOST_COOLDOWN_S, g.BOOST_PLAY_S)
		while nb * float(again + 1) < active_s:
			again += 1
		boosted = int(g.BOOST_LEN_S * rate) * (again + 1)
	for i in taps:
		if i == boosted and g.boost_active():
			g.boost_until = g.now()
		# Taps come in bursts of about 40 s (120 taps), so combos build up and
		# drop like a real thumb's would (1.2 combo pay).
		var cb: float = g.combo_mult((i if sit else i % 120) + 1)   # a sitter holds the combo through each 2-minute stretch
		g.tap(cb)
	var tapped: float = g.total_earned - tap_start
	if again > 0:
		g.boosts_used += again
		var nb2: float = g.BOOST_LEN_S + minf(g.BOOST_COOLDOWN_S, g.BOOST_PLAY_S)
		g.boost_ready_at = g.now() + float(again) * nb2 + g.BOOST_LEN_S + g.BOOST_COOLDOWN_S
		g.counters["boost_play"] = g.BOOST_LEN_S + g.BOOST_PLAY_S - (active_s - float(again) * nb2)
	elif boosted > 0:
		g.counters["boost_play"] = maxf(0.0, g.BOOST_LEN_S + g.BOOST_PLAY_S - active_s)
	else:
		g._boost_play_tick(active_s)   # play time counts down the boost's wait
	for k in int(active_s):
		g.auto_tick(1.0)   # the auto clicker runs while the robot plays (its own heat, as in the game)
	# Buy the next auto clicker level when it costs under a tenth of cash.
	if g.auto_cost() > 0.0 and g.auto_cost() < g.cash * 0.1:
		var a_cost: float = g.auto_cost()
		if g.buy_auto() and OS.get_environment("SIM_AUTO_LOG") == "1":
			# Payback in minutes of open play at the auto clicker's new speed.
			var per_min: float = g.tap_value() * Data.AUTO_TAP_SHARE * 60.0 / g.auto_interval()
			print("AUTO lv%d day %.2f cost %s tap %s income %s/h payback %.0f min" % [g.auto_level, (g.sim_time - 1.7e9) / 86400.0, g.money_short(a_cost), g.money_short(g.tap_value()), g.money_short(g.income_per_hour), a_cost / maxf(per_min, 1e-9)])
	g.ibost_ready() and g.start_ibost()
	g._check_achievements()
	var claim_start: float = g.total_earned
	g.claim_all()   # claims every waiting reward before spending, like a player would
	var claimed: float = g.total_earned - claim_start
	# Season boosts start on claim; the robot's taps are instant, so pay what
	# they'd give over their real length (as for the golden sun's buffs).
	if g.rush_active():
		g._earn(g.rush_per_hour() * maxf(0.0, g.rush_until - g.now()) / 3600.0)
		g.rush_until = 0.0
	if g.frenzy_active():
		g._earn(_frenzy_tap() * maxf(0.0, g.frenzy_until - g.now()) * (_taps_s() if sit else 3.0))
		g.frenzy_until = 0.0
	_v13()
	if OS.get_environment("SIM_FULL") == "1":
		_full_mopup()
	_thorough()
	_eco_start()
	_bot_start()
	_restock()
	var cash_pre: float = g.cash
	var d1: Dictionary = _snap() if diary else {}
	_spend()
	_desert_mark()
	if videos_on:
		_vid_work()
	g.claim_all()
	left_waiting = maxi(left_waiting, g.unclaimed())   # every reward claimed, as a player taps Claim all
	_bot_end()
	_eco_end()
	g._check_achievements()
	g.daily_tasks()
	if diary:
		var t: float = g.sim_time - 1.7e9
		var day: int = int(t / 86400.0) + 1
		var hh: float = fmod(t, 86400.0) / 3600.0
		print("DIARY Day %d %02d:%02d | worth %s, %s/h | had %s; tapped %d times for %s, claimed %s, cash now %s | spent %s on: %s" % [
			day, int(hh), int(fmod(hh, 1.0) * 60.0), g.money_short(g.net_worth()), g.money_short(g.income_per_hour),
			g.money_short(float(d0["cash"])), int(active_s * rate), g.money_short(tapped), g.money_short(claimed), g.money_short(cash_pre),
			g.money_short(maxf(0.0, cash_pre - g.cash)), ", ".join(_diff(d1, _snap())) if not _diff(d1, _snap()).is_empty() else "nothing"])


func _taps_s() -> float:
	## Taps a second: SIM_TAPS, at most what the game pays (an auto clicker at 50 a second gets 7).
	var v := OS.get_environment("SIM_TAPS")
	return minf(float(v if v != "" else ("1" if desk == "active" else "3")), Data.TAP_CAP_S)


func _spend() -> void:
	# SIM_GREEDY=1: a payback-hungry player who buys miners whenever it can and
	# sells what they mine (keeping £60M for a merger). Finds mining runaways.
	if OS.get_environment("SIM_GREEDY") == "1" and g.mine_target != "":
		var _v: float = g.holding(g.coins, g.mine_target) * g.price(g.mine_target)
		if _v > 6.0e7:
			g.sell_asset("coin", g.mine_target, (_v - 6.0e7) / _v)
	var guard := 0
	var bought := true
	while bought and guard < 4000:
		guard += 1
		bought = false
		# Level up while cheap compared to cash.
		if g.can_level_up() and g.level_cost() < g.cash * 0.5:
			g.level_up(); bought = true; continue
		# Mergers.
		for m in Data.MERGERS:
			if not g.mergers.has(m["id"]) and g.merger_ready(m) and g.cash >= m["cost"]:
				g.merge(m["id"]); bought = true
		# 1.7: the PC and its money apps, as soon as sensible (the buttons'
		# own Game calls: buy_pc, buy_app, buy_net).
		if _pc_buys():
			bought = true
		if videos_on and _vid_buys():
			bought = true
		# Mining rigs when one pays back within 3 days and costs under a tenth of cash.
		# Mined coins are kept (they count for the Coin Exchange merger).
		# Point the miners at whichever coin news has sped up (free to switch).
		if g.rigs_total() > 0:
			var best_c: String = g.mine_target
			for mc in Data.COINS:
				# 1.7 step 3: the Miner's one number (mining news, and the halving for BTC).
				if g.coin_mine_mult(mc[0]) > g.coin_mine_mult(best_c) + 0.05:
					best_c = mc[0]
			if best_c != g.mine_target:
				g.set_mine_target(best_c)
		var rsym := ""
		var rbest := 0.0
		if g.rigs_total() < Data.RIG_MAX and g.rig_price() < g.cash * (1.0 if OS.get_environment("SIM_GREEDY") == "1" else 0.1):
			for rc in Data.COINS:
				var rgain: float = g.rig_gain(rc[0])
				if rgain > rbest:
					rbest = rgain
					rsym = rc[0]
		# 1.7: a miner is a graphics card in the PC (My Computer's buy_part).
		if trader not in ["news", "dip", "hold", "nomine"] and g.rigs_total() < Data.RIG_MAX and rsym != "" and rbest * 72.0 >= g.rig_price():
			if g.mine_target == "":
				g.set_mine_target(rsym)
			if g.buy_part("gpu"):
				bought = true
		# Processor (Faster chips) and cooling when they cost under a tenth of
		# cash; cooling once mining is capped or the next card would be too hot.
		for pk in ["cpu", "cool"]:
			var mc: float = g.part_price(pk)
			var hot: bool = g.part_block_reason("gpu").begins_with("Too hot")
			# Too hot for the next card: cooling is what lets mining grow, so
			# a player keen to mine pays up to a quarter of cash for it.
			var share := 0.25 if (pk == "cool" and hot and trader not in ["news", "dip", "hold", "nomine"]) else 0.1
			if g.rigs_total() > 0 and mc > 0.0 and mc < g.cash * share and (pk == "cpu" or g.mining_capped() or hot):
				if g.buy_part(pk):
					bought = true
		# Power supply when it pays back within 3 days and costs under a tenth of cash.
		var pp: float = g.part_price("psu")
		if g.rigs_total() > 0 and pp > 0.0 and pp < g.cash * 0.1 and g.part_gain("psu") * 72.0 >= pp:
			if g.buy_part("psu"):
				bought = true
		# Fixed terms: a careful saver locks spare cash for 7 days when cash
		# is well above what's left under the cap.
		# 1.4: a term blocks borrowing, so not while a loan would pay for itself.
		if not smart_spend and g.term_cap_left() > 1000.0 and g.cash > g.term_cap_left() * 4.0 and not (smart_eco and g.loan_worth_it(g.loan_limit())):
			g.open_term(7, g.term_cap_left())
		# Company upgrade steps when ready and under a fifth of cash (they are
		# priced to pay back no faster than units, so this is a fair buy).
		for bid in ([] if smart_spend else g.biz.keys()):
			var nx: Dictionary = g.biz_up_next(bid)
			if not nx.is_empty() and bool(nx["ready"]) and float(nx["cost"]) <= g.cash * 0.2:
				g.buy_biz_up(bid); bought = true
		# Head office upgrades when they cost under a fifth of cash.
		for up in ([] if smart_spend else Data.UPGRADES):
			if not g.has_up(up[0]) and float(up[3]) <= g.cash * 0.2:
				g.buy_upgrade(up[0]); bought = true
		# Away time steps the same way (1.3.x: they replaced two of those upgrades).
		var aw: Dictionary = g.away_steps()
		if float(aw["next_price"]) > 0.0 and float(aw["next_price"]) <= g.cash * 0.2:
			g.buy_away_step(); bought = true
		# C3: the next megaproject stage when it costs under 60% of cash, with
		# the companies perk where one is offered (Game.mega_buy, as the page).
		var mnx: Dictionary = g.mega_next()
		if not mnx.is_empty() and float(mnx["cost"]) <= g.cash * 0.6:
			var mperks: Array = mnx["perks"]
			var mp := OS.get_environment("SIM_PERK")   # SIM_PERK=rent: that perk wherever it is offered
			if g.mega_buy(mp if mp in mperks else ("biz" if "biz" in mperks else String(mperks[0]))):
				bought = true
				print("  MEGA %s stage %d on day %.1f" % [String(Data.MEGAPROJECTS[int(mnx["i"])]["id"]), int(mnx["stage"]) + 1, (g.sim_time - g.started_at) / 86400.0])
		# Synergies when they pay back within about a day.
		for sy in Data.SYNERGIES:
			if g.synergy_ready(sy[0]) and g.cash >= float(sy[6]) and g.biz_income(sy[4]) * (float(sy[5]) - 1.0) * 24.0 >= float(sy[6]):
				g.buy_synergy(sy[0]); bought = true
		# Open the next business.
		for b in g.businesses():
			if b["id"] == "gaming" and OS.get_environment("SIM_NOGAMING") == "1":
				continue   # control: the Sol Casino node without its company
			if not g.owns(b["id"]) and g.cash >= b["cost"]:
				if not g.open_business(b["id"], b["names"][0]):
					break   # never counted as a buy when refused (no endless loop)
				bought = true
				# The Casino company: the robot plays the worst case, a player
				# who knows the save's sweet spot and sets it at once.
				if b["id"] == "gaming":
					g.set_edge(int(round(g.house_sweet() * 100.0)))
					print("  Casino company opened, day %.1f, edge %d%%" % [(g.sim_time - g.started_at) / 86400.0, g.house_edge()])
				break
		# Expand full companies.
		for b in g.businesses():
			var id: String = b["id"]
			if id == "gaming" and OS.get_environment("SIM_CAREFUL") == "1":
				continue   # a careful player: casino units by payback only, never its expansions
			if g.owns(id) and g.biz[id]["units"] >= g.capacity(id) and g.can_expand(id):
				g.start_expansion(id); bought = true
		# 1.4: a property that pays back as fast as the best company buy (the
		# game's own figures) comes first, like a sensible player would see it.
		# SIM_SMART: Spend smart makes every company, property, share, lock
		# and bank buy (the real button), in place of the robot's own picks.
		if smart_spend:
			if OS.get_environment("SIM_SMART_BENCH") == "1":
				_smart_bench()
			var t_us := Time.get_ticks_usec()
			var inc0: float = g.income_shown_h()
			var sm_got: Array = g.spend_smart_now()
			if OS.get_environment("SIM_SMART_LOG") == "1" and not sm_got.is_empty():
				_smart_log(sm_got, inc0)
			var t_ms := float(Time.get_ticks_usec() - t_us) / 1000.0
			smart_ms_max = maxf(smart_ms_max, t_ms)
			smart_ms_sum += t_ms
			smart_calls += 1
			smart_rank_max = maxi(smart_rank_max, int(g.smart_ranks))
			if not sm_got.is_empty():
				smart_presses += 1
				bought = true
				continue
		if smart_eco and not smart_spend:
			var pi: int = _best_property()
			if pi >= 0 and g.unlock_open("property") and g.prop_price(pi) <= g.cash and g.prop_payback_h(pi) <= g.best_buy_payback_h() * 1.1:
				g.buy_property(pi); bought = true; continue
		# Best value unit.
		var best := ""
		var best_roi := 0.0
		for b in ([] if smart_spend else g.businesses()):
			var id: String = b["id"]
			if g.owns(id) and g.biz[id]["units"] < g.capacity(id):
				var p: float = g.unit_price(id)
				var gain: float = unit_gain(g, id)
				var roi := gain / p
				if p <= g.cash and roi > best_roi:
					best_roi = roi
					best = id
		if best != "":
			g.buy_unit(best); bought = true; continue
		# Hire managers when cheap compared to cash.
		if trader != "nodeals":
			for id in g.biz.keys():
				if not g.has_manager(id) and g.manager_cost(id) <= g.cash * 0.15 and not (id == "gaming" and OS.get_environment("SIM_CAREFUL") == "1"):
					g.hire_manager(id); bought = true
		# Move home when it is a small part of cash.
		if trader != "nohome" and g.next_home_cost() > 0.0 and g.next_home_cost() <= g.cash * 0.4:
			g.move_home(); bought = true
		# Property: cheapest one not owned, if it is a small part of cash.
		for i in range(0 if smart_spend or not g.unlock_open("property") else g.property_count()):   # C1: property opens at £5M
			if not g.prop_owned(i) and g.prop_price(i) <= g.cash * 0.6:
				g.buy_property(i); bought = true
				break
		for k in ([] if smart_spend else g.props.keys()):
			for j in range(Data.IMPROVEMENTS.size()):
				if g.improve_property(int(k), j):
					bought = true
		# Collections: cheapest missing item if affordable.
		var cheapest := ["", -1, INF]
		for c in g.collections():
			for i in range(c["items"].size()):
				if not g.item_owned(c["id"], i) and float(c["items"][i][1]) < cheapest[2]:
					cheapest = [c["id"], i, float(c["items"][i][1])]
		if cheapest[1] >= 0 and cheapest[2] <= g.cash * 0.5:
			g.buy_item(cheapest[0], cheapest[1]); bought = true
		# Investing leftovers for the mergers that need shares and crypto.
		if not bought and g.cash > 50000.0 and not smart_spend:
			if smart_eco:
				# 1.4: spread over the best-paying share of each sector (the
				# sector bonus), so the holding bonus can build up.
				var part: float = g.cash * 0.25 / float(Data.SECTORS.size())
				for sec in Data.SECTORS:
					var bs := ""
					var by := -1.0
					for st in Data.STOCKS:
						if st[4] == sec and g.dividend_rate_day(st[0]) > by:
							by = g.dividend_rate_day(st[0])
							bs = st[0]
					if bs != "":
						g.buy_asset("share", bs, part)
			else:
				g.buy_asset("share", "NRV", g.cash * 0.25)
			g.buy_asset("coin", "SOL", g.cash * 0.05)


var bench_worst := 0.0


func _smart_log(got: Array, inc0: float) -> void:
	## SIM_SMART_LOG=1: one line a press: day, spent, shown income before and
	## after, and what each kind took (money that adds no shown income at once).
	var spent := 0.0
	var by := {}
	for x in got:
		spent += float(x["spent"])
		var k := String(x["kind"])
		by[k] = float(by.get(k, 0.0)) + float(x["spent"])
	var inc1: float = g.income_shown_h()
	var parts: Array = []
	for k in by.keys():
		parts.append("%s=%s" % [k, g.money_short(by[k])])
	var bi := 1e30
	var bk := ""
	for o in g._smart_all(1e30, {"biz": true, "shares": true, "prop": true}):
		if float(o[0]) < bi:
			bi = float(o[0])
			bk = String(o[1])
	parts.append("best_income_h=%d(%s)" % [int(minf(bi, 1e9)), bk])
	if OS.get_environment("SIM_SMART_LOG_ITEMS") == "1":
		for x in got:
			parts.append("[%s %s]" % [x["text"], g.money_short(x["spent"])])
		parts.append("later=%s/h" % g.money_short(g.smart_later_h))
	print("SMARTLOG day=%.2f run=%d spent=%s inc0=%s inc1=%s cash=%s %s" % [(g.sim_time - g.started_at) / 86400.0, run, String.num_scientific(spent), String.num_scientific(inc0), String.num_scientific(inc1), String.num_scientific(g.cash), " ".join(parts)])


func _smart_bench() -> void:
	## SIM_SMART_BENCH=1 (a2 M4): times the press three times on the same
	## state and keeps the quickest, so a busy machine doesn't read high.
	var keep := {"cash": g.cash, "biz": g.biz.duplicate(true), "shares": g.shares.duplicate(true), "coins": g.coins.duplicate(true),
		"props": g.props.duplicate(true), "bank": g.bank.duplicate(true), "upgrades": g.upgrades.duplicate(true), "counters": g.counters.duplicate(true)}
	var best := INF
	for k in 3:
		for f in keep.keys():
			g.set(f, keep[f].duplicate(true) if typeof(keep[f]) == TYPE_DICTIONARY else keep[f])
		g.recalc()
		var t := Time.get_ticks_usec()
		g.spend_smart_now()
		best = minf(best, float(Time.get_ticks_usec() - t) / 1000.0)
	for f in keep.keys():
		g.set(f, keep[f].duplicate(true) if typeof(keep[f]) == TYPE_DICTIONARY else keep[f])
	g.recalc()
	if best > bench_worst:
		bench_worst = best
		print("BENCH press %.1f ms (quickest of 3) on day %.1f, worth %s" % [best, (g.sim_time - g.started_at) / 86400.0, g.money_short(g.net_worth())])


static func unit_gain(gs, id: String) -> float:
	## What the robot thinks one more unit of the chosen model pays (before
	## the global bonuses): unit income x the stage x the model, and for the
	## Casino company its edge and visitors now (smoke checks it against
	## biz_income).
	var b: Dictionary = Data.business(id)
	var v: float = float(b["unit_income"]) * pow(float(b["stage_mult"]), int(gs.biz[id]["stage"]) - 1) * float(Data.MODELS[gs.model_of(id)][1])
	if id == "gaming":
		v *= Data.edge_pay(float(gs.house_edge()) / 100.0, gs.house_sweet(), gs.house_level())
	return v


func _milestones() -> void:
	var nw: float = g.net_worth()
	if g.biz.size() >= 1: _mark("biz1", "First company")
	if g.biz.size() >= 3: _mark("biz3", "Three companies")
	if g.biz.size() >= 6: _mark("biz6", "Six companies")
	if g.biz.size() >= 11: _mark("biz11", "Eleven companies")
	if g.biz.size() - (1 if g.biz.has("gaming") else 0) >= Data.BUSINESSES.size(): _mark("bizall", "All companies")
	if g.props_owned() >= 1: _mark("prop1", "First property")
	for u in Data.UNLOCKS:   # C1 (1.9): when each system opened (Game.unlocks)
		if bool(g.unlocks["open"].get(u["id"], false)): _mark("u_" + String(u["id"]), "%s opens" % String(u["name"]))
	for e in [5, 6, 7, 8, 9, 10, 11, 12]:
		if nw >= pow(10.0, e): _mark("nw%d" % e, "Net worth $1e%d" % e)
	for n in [1, 3, 6]:
		if g.mergers.size() >= n: _mark("mg%d" % n, "%d merger(s)" % n)
	for p in [10, 25, 50, 75, 90, 100]:
		if g.completion() >= p / 100.0 - 0.0001: _mark("c%d" % p, "Completion %d%%" % p)


func _maybe_rebirth() -> void:
	## Rebirths by the chosen policy, then spends RBP on the tree.
	var pend: int = g.rebirth_pending()
	if pend > 0 and not run_opened:
		run_opened = true
		run_open_d = (g.sim_time - g.started_at) / 86400.0 - run_start
		print("OPENED run %d day %.2f (run day %.2f)" % [run, (g.sim_time - g.started_at) / 86400.0, (g.sim_time - g.started_at) / 86400.0 - run_start])
	if pend <= 0 or policy == "never" or not g.can_rebirth() or (g.tree_complete() and OS.get_environment("SIM_RANKS") == "" and more_runs >= int(OS.get_environment("SIM_MORE"))):   # SIM_TREE=all: one run that never ends
		return
	var earned := int(g.rebirth.get("earned", 0))
	var go := false
	if policy == "asap":
		go = true
	elif policy == "rate":
		# C2: a sensible player rebirths when the Rebirth page shows Good time
		# (Game.rebirth_good_time: at once while the tree is young, then once
		# waiting stops adding to points per day): the game's own call, no copy.
		# (The page shows none once the tree is complete: the same rule then.)
		go = g.rebirth_good_time() or (g.tree_complete() and g.rebirth_rate_trend() <= 1.0)
	elif policy == "sched":
		# SIM_SCHED (sweeps): each run's stop, "open", N days or "peak"; the last repeats.
		var parts: PackedStringArray = OS.get_environment("SIM_SCHED").split(",")
		var rule := parts[mini(run - 1, parts.size() - 1)]
		var d_run2: float = (g.sim_time - g.started_at) / 86400.0 - run_start
		if rule == "open":
			go = true
		elif rule == "peak":
			# Points per day of the run (on its best gain so far), against a day ago.
			run_peak = maxf(run_peak, g.run_gain())
			var r2 := float(g.rbp_for(run_peak)) / maxf(0.5, d_run2)
			var ago := -1.0
			for e in run_rates:
				if float(e[0]) <= d_run2 - 1.0:
					ago = float(e[1])
			run_rates.append([d_run2, r2])
			go = ago > 0.0 and r2 <= ago and d_run2 > 2.0
		else:
			go = d_run2 >= float(rule)
	elif policy == "old":
		# Before C2 (the old "rate"): rebirth once RBP per day of this run
		# drops 8% under its best. One visit's dip decided a run (the rate trap).
		var d_run: float = maxf(0.5, (g.sim_time - g.started_at) / 86400.0 - run_start)
		var rate := float(pend) / d_run
		if rate > best_rate:
			best_rate = rate
		# SIM_RATE_MIN: the shortest run in days (default 2).
		var min_run := float(OS.get_environment("SIM_RATE_MIN")) if OS.get_environment("SIM_RATE_MIN") != "" else 2.0
		go = rate < best_rate * 0.92 and d_run > min_run
	elif policy == "patient":
		go = pend >= maxi(10 * Data.RBP_SCALE, earned) or (g.completion() >= 0.95 and pend >= maxi(10 * Data.RBP_SCALE, earned / 2))
	if not go:
		return
	if g.tree_complete():
		more_runs += 1   # SIM_MORE=N: N more rebirths once the whole tree is owned
	var d: float = (g.sim_time - g.started_at) / 86400.0
	var opens: float = g.rebirth_min()
	var opened_d := run_open_d
	var got: int = g.do_rebirth()
	print("  REBIRTH %d on day %5.1f (run took %4.1f days, opened after %.1f): +%d RBP, opens at %s, %d points in all" % [g.rebirths(), d, d - run_start, opened_d, got, g.money_short(opens), int(g.rebirth.get("earned", 0))])
	run_lengths.append([g.rebirths(), d - run_start])
	_pick_twist()
	if g.rebirths() == 1:
		print("FIRST_REBIRTH day %.2f (+%d RBP)" % [d, got])
	elif g.rebirths() == 2:
		print("SECOND_RUN %.2f days (+%d RBP)" % [d - run_start, got])
	run += 1
	run_start = d
	best_rate = 0.0
	run_peak = 0.0
	run_rates = []
	run_opened = false
	var owned_before: int = g.tree_owned_count()
	_spend_rbp()
	if g.tree_owned_count() == owned_before and not g.tree_complete():
		empty_rebirths += 1
		print("EMPTY_REBIRTH %d: bought no node" % g.rebirths())


func _pick_twist() -> void:
	## C4: the next run's twist, from the three offered, as the game offers them.
	## SIM_TWIST: "best" (default, the most extra points: the fastest tree) or
	## "calm" (no twist). Only Game.pick_twist, the call the sheet makes.
	var offer: Array = g.twist_offer()
	var pick: int = 0
	var want := OS.get_environment("SIM_TWIST")
	if want != "calm":
		for i in offer:
			if g.twist_pts(i) > g.twist_pts(pick):
				pick = i
	for i in Data.RUN_TWISTS.size():   # SIM_TWIST=builder: that plan every run, to measure it alone
		if String(Data.RUN_TWISTS[i]["id"]) == want and i > 0:
			g.counters["run_twist"] = float(i)
			g.counters.erase("twist_pick")
			g.recalc()
			print("    twist: %s (forced)" % want)
			return
	var ok: bool = g.pick_twist(pick)
	print("    twist: %s%s" % [String(Data.RUN_TWISTS[pick]["id"]), "" if ok else " (refused)"])


func _tap_first(n: Dictionary) -> float:
	## SIM_NODES' order: the price, a third of it for a tap node.
	return float(n["cost"]) * (0.33 if (n["fx"] as Dictionary).has("tap") else 1.0)


func _spend_rbp() -> void:
	## Cheapest open node first; among equal prices, start cash first (C2: the
	## first rebirth always buys it), then money nodes.
	var pref := ["start", "income", "all", "rent", "div", "level", "speed", "away", "tap", "mine", "rbp"]
	while true:
		var best := {}
		var best_score := 1e18
		for n in RebirthTree.nodes():
			if not g.node_open(String(n["id"])):
				continue
			var score := float(n["cost"]) * 100.0
			for k in (n["fx"] as Dictionary).keys():
				var i := pref.find(k)
				score += float(i if i >= 0 else 50)
			if score < best_score:
				best_score = score
				best = n
		if best.is_empty() or int(best["cost"]) > g.rbp_free():
			break
		g.buy_node(String(best["id"]))
	print("    tree: %d of %d nodes, %d RBP left" % [g.tree_owned_count(), RebirthTree.nodes().size() - 1, g.rbp_free()])
	if g.tree_owned_count() >= RebirthTree.nodes().size() - 1:
		_mark("tree", "Whole tree bought")
		if not tree_said:
			tree_said = true
			print("TREE day %.2f (%d rebirths, %d bought no node)" % [(g.sim_time - g.started_at) / 86400.0, g.rebirths(), empty_rebirths])


# ---- desktop personas (SIM_DESK) -------------------------------------------
# SIM_DESK=open: Sol is left open on a PC between the visits, all day and
# night. SIM_DESK=active: at the PC four 2-hour sittings a day with Sol in
# front (clicking, catching every sun and deal, tapping SIM_TAPS a second,
# default 1), left open between. SIM_DESK_OLD=1 plays the same by the rules
# before the desktop away switch: open = live income with no cap, and every
# open second counts as play.
const SIT_MIN_MINUTES := 90.0
const SIT_MIN_LATE := 80.0   # past 90 nodes, and the whole tree with 60 Mastery ranks (sitter all)
var sit_min := SIT_MIN_MINUTES
var more_runs := 0       # rebirths since the whole tree was owned (SIM_MORE)
var run_open_d := 0.0    # the day of this run its rebirth opened
var sit_mode := false
var sit := OS.get_environment("SIM_SIT") == "1"   # r7: holds the combo, takes the x2 and Landfall when they pay most
var lf_sit_day := -1
var sat_s := 0.0
var sat_runs: Array = []
var desk := OS.get_environment("SIM_DESK")
var desk_old := OS.get_environment("SIM_DESK_OLD") == "1"
var desk_aways := 0


func _open_idle(length: float, play: float) -> void:
	## Sol open with nobody at the PC for `length` seconds, of which `play`
	## count as play: suns float past unseen, a deal waits for the next visit,
	## the boost's play wait runs down, and income is paid live, an hour at a
	## time (dividends on each hour, as the open game pays them).
	var left := play
	while left > 0.0:
		var st := minf(60.0, left)
		g.tick_sun(st)   # spawned and missed: nobody is there to catch it
		left -= st
	if trader != "nodeals":
		g.tick_deals(play)
	g._boost_play_tick(play)
	var rest := length
	while rest > 0.0:
		# Keep clicking while idle (1.10.x): the auto clicker taps through the
		# open time by the game's own rule (auto_running, auto_tick and its
		# heat), a minute at a time.
		var clicking: bool = g.auto_running()
		var st2 := minf(60.0 if clicking else 3600.0, rest)
		g.sim_time += st2
		g.advance(st2)
		if clicking:
			for i in int(st2):
				g.auto_tick(1.0)
		rest -= st2


func _desk_gap(t0: float, t1: float) -> void:
	## From the end of one visit (t0) to the next (t1) with Sol left open.
	var gap := t1 - t0
	g.sim_time = t0
	if desk_old:
		_open_idle(gap, gap)
		g.sim_time = t1
		return
	g.note_input()   # the last click of the visit
	var lim := float(g.desk_idle_limits()[0])   # SIM_STAY=1: Keep running when idle (the away cap)
	var grace := minf(gap, lim)
	_open_idle(grace, g.desk_play_in(grace))   # the game's own rule (a smoke check runs the real frames)
	g.sim_time = t0 + grace
	if gap >= lim:
		g._desk_seen_at = g.sim_time   # the frames ran up to here
		if not g._desk_tick() or not g.desk_away():
			push_error("robot: the desktop switch did not go away after %d s" % int(grace))
		desk_aways += 1
		g.sim_time = t1
		g.note_input()   # back at the PC: the game pays the time away (capped) as a phone does
	else:
		g.sim_time = t1


func _frenzy_tap() -> float:
	## What a sun's x5 adds to one tap: boosts add up, and the robot's bursts
	## almost always hold a combo, so the x5 is added whole (tap_stack).
	var plain: float = g.tap_value() / (Data.LF_BOOST_MULT if g.lf_boost_active() else 1.0)
	return plain * Data.FRENZY_MULT


func _run() -> void:
	g = root.get_node("Game")
	var days := 35
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "check":
		check_mode = true
		days = CHECK_DAYS
		args = args.slice(1)
	elif args.size() > 0 and args[0] == "rebirths":
		reb_mode = true
		days = REB_DAYS
		args = args.slice(1)
		OS.set_environment("SIM_FULL", "1")
		OS.set_environment("SIM_REBIRTH", "rate")
	elif args.size() > 0 and args[0] == "sitter":
		# The owner's 40-minute rebirth: a fourth run with 90 nodes, tapped at
		# full speed for hours, a rebirth the moment one opens.
		sit_mode = true
		sit = true
		days = 4   # the quickest runs come on days 2 to 4 (r7: 2 days missed one of 70 minutes)
		args = args.slice(1)
		if args.size() > 0 and args[0] == "all":
			# The worst case there is: the whole tree and 60 Mastery ranks.
			args = args.slice(1)
			sit_min = SIT_MIN_LATE
			OS.set_environment("SIM_NODES", str(RebirthTree.nodes().size() - 1))
			if OS.get_environment("SIM_RANKS") == "":
				OS.set_environment("SIM_RANKS", "60")
		elif args.size() > 0 and int(args[0]) > 0:
			# r7: any number of nodes (sitter 200, sitter 350).
			sit_min = SIT_MIN_LATE
			OS.set_environment("SIM_NODES", args[0])
			args = args.slice(1)
			# r8: and a seed (sitter 200 1): one seed hid a run of 72 minutes.
			if args.size() > 0 and int(args[0]) > 0:
				OS.set_environment("SIM_SEED", args[0])
				args = args.slice(1)
		OS.set_environment("SIM_REBIRTH", "asap")
		OS.set_environment("SIM_TAPS", str(Data.TAP_CAP_S))
		if OS.get_environment("SIM_NODES") == "":
			OS.set_environment("SIM_NODES", "90")
		if OS.get_environment("SIM_TWIST") == "":
			OS.set_environment("SIM_TWIST", "builder")   # the quickest plan for a sitter: the worst case
	elif args.size() > 0:
		days = int(args[0])
	if args.size() > 1:
		trader = args[1]
	if OS.get_environment("SIM_REBIRTH") != "":
		policy = OS.get_environment("SIM_REBIRTH")
	seed(int(OS.get_environment("SIM_SEED")) if OS.get_environment("SIM_SEED") != "" else 1234)
	g._tap_rng.seed = int(OS.get_environment("SIM_SEED")) if OS.get_environment("SIM_SEED") != "" else 1234
	g._news_rng.seed = g._tap_rng.seed + 1
	# SIM_MKT_PLAIN=1: the market as before 1.7 step 3 (no moods, Bitcoin
	# lead, meme jumps or halving): the null check (BALANCE.md).
	g.market_plain = OS.get_environment("SIM_MKT_PLAIN") == "1"
	# 1.8: the keen creator reads the crypto mood (Crypto trends), which reads
	# the market's made-up back history; built from the real clock it made
	# two runs of one seed differ. Built on the robot's clock it repeats.
	if videos_on:
		g.sim_time = 1.7e9
	g.reset_game(true)
	if _habit("reinvest"):
		g.div_reinvest = true   # the Invest page's Reinvest dividends switch (a setting: it stays through rebirths)
	g.house_seed = maxi(1, hash("robot:%d" % g._tap_rng.seed) & 0x7fffffff)   # each seed its own sweet spot
	print("Casino sweet spot %d%%" % int(round(g.house_sweet() * 100.0)))
	g.sim_time = 1.7e9
	g.started_at = g.sim_time
	g.history = []
	# SIM_AUTODEP=1: the Auto deposit switch on from the start (every pound
	# earned goes to savings; the robot still takes savings out to spend at
	# the start of each visit). It stays on through rebirths.
	if OS.get_environment("SIM_AUTODEP") == "1":
		g.auto_deposit = true
	if OS.get_environment("SIM_STAY") == "1":
		g.desk_stay_on = true   # with SIM_DESK: the PC's Keep running when idle
	# SIM_AUTOIDLE=0: Keep clicking while idle off (1.10.x; on by default).
	g.ui["auto_idle"] = OS.get_environment("SIM_AUTOIDLE") != "0"
	# SIM_SMART=1: the Spend smart player, the worst case for pace: every
	# kind on and "All", pressed whenever it plays (the button's own call,
	# Game.spend_smart_now). It stays set up through rebirths.
	if smart_spend:
		# SIM_SMART_FRAC: another share of cash (0.25 or 0.5); SIM_SMART_ONLY:
		# the kinds on, as "biz,bank" (default every kind).
		var on: Array = OS.get_environment("SIM_SMART_ONLY").split(",") if OS.get_environment("SIM_SMART_ONLY") != "" else ["biz", "shares", "crypto", "bank", "prop"]
		var sf := float(OS.get_environment("SIM_SMART_FRAC")) if OS.get_environment("SIM_SMART_FRAC") != "" else 1.0
		g.set_smart_spend({"biz": on.has("biz"), "shares": on.has("shares"), "crypto": on.has("crypto"), "bank": on.has("bank"), "prop": on.has("prop"), "frac": sf})
	# SIM_TREE=all: every tree node owned from the start (a run that never
	# ends: the robot doesn't rebirth for spare points once the tree is complete).
	if OS.get_environment("SIM_TREE") == "all":
		for n in RebirthTree.nodes():
			g.rebirth["nodes"][String(n["id"])] = true
		g._rb_cache = {}
	# SIM_NODES=N: start on the fourth run with the N cheapest tree nodes owned,
	# tap nodes first (an owner-like save: about 90 nodes after 3 rebirths).
	if OS.get_environment("SIM_NODES") != "":
		g.rebirth["count"] = 3
		for i in int(OS.get_environment("SIM_NODES")):
			var pick := {}
			for n in RebirthTree.nodes():
				if g.node_open(String(n["id"])) and (pick.is_empty() or _tap_first(n) < _tap_first(pick)):
					pick = n
			g.rebirth["nodes"][String(pick["id"])] = true
			g.rebirth["earned"] = int(g.rebirth.get("earned", 0)) + int(pick["cost"])
			g._rb_cache = {}
		g.counters["reb_min"] = g.rebirth_target()   # as the last rebirth set it
		g.cash = RebirthTree.start_cash(g.rb("start"))
		g.level = g.start_level()
		g.counters["run_start_cash"] = g.cash
		# What that player has too: blueprints from the earlier runs (the most
		# they can give), and the plan being measured (SIM_TWIST=builder).
		var plans_bp := {}
		for b in g.businesses():
			plans_bp[String(b["id"])] = Data.MAX_STAGE
		g.rebirth["bp"] = plans_bp
		for i in Data.RUN_TWISTS.size():
			if String(Data.RUN_TWISTS[i]["id"]) == OS.get_environment("SIM_TWIST"):
				g.counters["run_twist"] = float(i)
	# SIM_RANKS=N (with SIM_NODES=669, the whole tree): N Mastery ranks, spread
	# over the five tracks, and the points they cost.
	if OS.get_environment("SIM_RANKS") != "":
		var ranks := {}
		for i in int(OS.get_environment("SIM_RANKS")):
			var tid := String(Data.MASTERY[i % Data.MASTERY.size()][0])
			ranks[tid] = int(ranks.get(tid, 0)) + 1
		g.rebirth["mastery"] = ranks
		g.rebirth["earned"] = g.rbp_spent()
		g.counters["reb_min"] = g.rebirth_target()
		print("RANKS %s, %d points in all, tree complete: %s, rebirth from %s" % [str(ranks), g.rbp_spent(), g.tree_complete(), g.money_short(g.rebirth_min())])
	# SIM_CASINO=1: the Sol Casino node owned from the start, so the first run
	# has the Casino company (to measure it on the usual milestones).
	if OS.get_environment("SIM_CASINO") == "1":
		g.rebirth["nodes"]["u_casino"] = true
		g._rb_cache = {}
	g.recalc()
	# Session start times (hours) and active seconds each.
	var sessions := [[8.0, 240.0], [12.5, 180.0], [18.0, 300.0], [22.5, 180.0]]
	# SIM_SCHED: other play patterns, to compare how fast each gets to £10B.
	match OS.get_environment("SIM_SCHED"):
		"once":    # one 15-minute visit in the evening
			sessions = [[19.0, 900.0]]
		"six":     # six 10-minute visits, 7am to 10pm (sleep stays under the 8 h cap... nearly)
			sessions = [[7.0, 600.0], [10.0, 600.0], [13.0, 600.0], [16.0, 600.0], [19.0, 600.0], [22.0, 600.0]]
		"heavy":   # six 30-minute visits: lots of tapping
			sessions = [[7.0, 1800.0], [10.0, 1800.0], [13.0, 1800.0], [16.0, 1800.0], [19.0, 1800.0], [22.0, 1800.0]]
		"alarm":   # every 4 hours round the clock, 10 minutes each (an alarm at night)
			sessions = [[2.0, 600.0], [6.0, 600.0], [10.0, 600.0], [14.0, 600.0], [18.0, 600.0], [22.0, 600.0]]
	# SIM_SESS: your own visits as "hour:seconds,hour:seconds,...". SIM_CHASE=N:
	# the boost-chaser, a 1-minute visit every N minutes from 7am to 10pm.
	if OS.get_environment("SIM_SESS") != "":
		sessions = []
		for part in OS.get_environment("SIM_SESS").split(","):
			var kv := part.split(":")
			sessions.append([float(kv[0]), float(kv[1])])
	if OS.get_environment("SIM_CHASE") != "":
		sessions = []
		var every := float(OS.get_environment("SIM_CHASE")) / 60.0
		var hc := 7.0
		while hc < 22.0:
			sessions.append([hc, 60.0])
			hc += every
	if desk == "active":
		sessions = [[9.0, 7200.0], [13.0, 7200.0], [17.0, 7200.0], [20.0, 7200.0]]
	# SIM_SIT=1: the sitter (owner 1.12.x: "I just rebirthed in 40 minutes").
	# Two long evenings' play a day, tapped as fast as the game pays, in
	# 2-minute stretches, and a rebirth the moment one opens, not at the end
	# of the visit (which hid every run shorter than a visit).
	if sit:
		sessions = [[12.0, 3600.0], [19.0, 10800.0]]
	g.desktop = desk != "" and not desk_old   # the old rules had no switch
	var ten_b := false
	session_n = sessions.size()
	var t_prev: float = g.sim_time
	print("Robot player: 4 sessions a day, about 15 minutes of play")
	if desk != "":
		print("Desktop: %s, %s" % [desk, "before the away switch" if desk_old else "with the away switch"])
	lf_rng.seed = hash("landfall:%d" % g._tap_rng.seed)
	for day in range(days):
		if OS.get_environment("SIM_SKIP") != "" and day % int(OS.get_environment("SIM_SKIP")) != 0:
			continue   # SIM_SKIP=2: a visit every second day
		for si in sessions.size():
			var s: Array = sessions[si]
			sess_i = si
			var start: float = 1.7e9 + day * 86400.0 + float(s[0]) * 3600.0
			var gap := start - t_prev
			if desk != "" and gap > 0.0:
				_desk_gap(t_prev, start)
			g.sim_time = start
			if desk == "" and gap > 0.0:
				g.apply_offline(gap)
			g._check_streak()
			# A long desktop sitting is played as back-to-back 11-minute
			# stretches (a boost each, deals and suns as they come).
			# 1.11: Landfall's matches make their visit longer (_lf_plan).
			var lf_t := _lf_plan() if _lf_on() and not sit and si == 1 % sessions.size() else 0.0
			var left := float(s[1]) + lf_t
			while left > 0.0:
				if sit and _lf_on() and lf_sit_day != day and g.run_gain() > g.rebirth_min() * 0.15:
					lf_sit_day = day   # today's Landfall matches once they pay well, late in a run
					left += _lf_plan()
				var part := minf(left, 120.0) if sit else (minf(left, 660.0) if desk == "active" else left)
				left -= part
				if desk != "" and not desk_old:
					g.note_input()
				_session(part)
				g.sim_time += part
				g.advance(part)
				_milestones()   # after each stretch of a long sitting too
				if sit:
					sat_s += part
					var n0: int = g.rebirths()
					_maybe_rebirth()
					if g.rebirths() > n0:
						print("SAT run %d: %.0f minutes played" % [g.rebirths(), sat_s / 60.0])
						sat_runs.append(sat_s / 60.0)
						sat_s = 0.0
				if not ten_b and g.net_worth() >= 1.0e10:
					ten_b = true
					print("TEN_B day %.2f (net worth £10B)" % ((g.sim_time - 1.7e9) / 86400.0))
					if OS.get_environment("SIM_STOP10") == "1":
						quit()
						return
			t_prev = g.sim_time
			_maybe_rebirth()
		print("day %2d  worth %10s  income/h %10s  companies %2d  stages %3d  props %2d  items %2d  mergers %d  done %4.1f%%  rigs %2d mine %4.1f%%" % [
			day + 1, g.money_short(g.net_worth()), g.money_short(g.income_per_hour), g.biz.size(),
			_stages(), g.props_owned(), g.items.size(), g.mergers.size(), g.completion() * 100.0,
			g.rigs_total(), g.mining_value_per_hour() / maxf(1.0, g.income_per_hour) * 100.0])
		if videos_on:
			print("VID day %2d  subs %s  videos %d  skill %d  paid %s  pay/h now %s (%.1f%% of income)" % [day + 1, g.money_short(float(g.channel["subs"])).trim_prefix("£"),
				int(g.channel["uploaded"]), g.skill_level(), g.money_short(g.video_earned()), g.money_short(g.video_pay_per_hour()), 100.0 * g.video_pay_per_hour() / maxf(1.0, g.income_per_hour)])
		# SIM_PARTS=1: where income comes from each day, and the best dividend yield.
		if OS.get_environment("SIM_PARTS") == "1":
			var best_y := 0.0
			for st in Data.STOCKS:
				best_y = maxf(best_y, g.dividend_rate(st[0]) * 24.0 / maxf(g.price(st[0]), 1e-9))
			print("PARTS day %2d  biz %s  div %s  rent %s  shares %s  best yield %.1f%% a day" % [day + 1,
				g.money_short(float(g._income_parts.get("biz", 0.0))), g.money_short(float(g._income_parts.get("div", 0.0))),
				g.money_short(float(g._income_parts.get("rent", 0.0))), g.money_short(g.book_value(g.shares)), best_y * 100.0])
		if OS.get_environment("SIM_ECO") == "1":
			_eco_line(day + 1)
		# Fully complete: the whole tree owned and the game's own completion
		# at the most it can reach (see _unreachable()). Nothing is left to do.
		if g.completion() >= _ceiling() - 0.0001:
			_mark("cmax", "Completion at its ceiling (%.2f%%)" % (_ceiling() * 100.0))
		if OS.get_environment("SIM_FULL") == "1" and g.tree_complete() and g.completion() >= _ceiling() - 0.0001 and more_runs >= int(OS.get_environment("SIM_MORE")):
			print("FULL day %d: whole tree owned and completion at its ceiling %.2f%%" % [day + 1, _ceiling() * 100.0])
			break
	_gaps()
	if OS.get_environment("SIM_GAMBLE") == "1":
		print("Gambler net from the casino: %s" % g.money_short(gamble_net))
		print("Gambler jackpots: %d, worth %s, %d bets counted" % [gamble_jackpots, g.money_short(gamble_jp_total), int(g.counters.get("jp_n", 0))])
		print("Gambler slot wins before caps and cut %s, paid %s (%.1f%% after the jackpot cut and the round cap)" % [g.money_short(gamble_gross), g.money_short(gamble_got), 100.0 * gamble_got / maxf(gamble_gross, 1.0)])
		print("Gambler return: %.2f%% (staked %s, paid %s); pot now %.1f h of income" % [100.0 * gamble_paid / maxf(gamble_staked, 1.0), g.money_short(gamble_staked), g.money_short(gamble_paid), g.jackpot_hours()])
		print("Gambler rakeback: claimed %s (%.2f%% of stakes), %s still waiting" % [g.money_short(gamble_rake), 100.0 * gamble_rake / maxf(gamble_staked, 1.0), g.money_short(g.rake_total())])
	if desk != "":
		print("Desktop: went away %d times" % desk_aways)
	if smart_eco:
		print("Bank and markets: %d loans worth %s, %d deposits, %d locks; interest %s, dividends %s, locked coins %s, mined %s" % [
			int(eco_log["loans"]), g.money_short(float(eco_log["loan_amt"])), int(eco_log["deposits"]), int(eco_log["stakes"]),
			g.money_short(float(g.counters.get("interest_earned", 0.0))), g.money_short(float(g.counters.get("dividends_earned", 0.0))),
			g.money_short(float(g.counters.get("stake_earned", 0.0))), g.money_short(float(g.counters.get("mined_value", 0.0)))])
		print("LOANS taken %d (game count %d), terms %s, paid early %d times, paid in all %s" % [int(eco_log["loans"]), int(g.counters.get("loans", 0)),
			str(eco_log.get("terms", {})), int(eco_log.get("early_pays", 0)), g.money_short(float(g.counters.get("loan_paid", 0.0)))])
	if smart_spend:
		print("Spend smart: %d presses (counter %d), savings %s, terms %s, shares %s, props %d" % [smart_presses,
			int(g.counters.get("spend_smart", 0)), g.money_short(g.savings()), g.money_short(g.terms_total()),
			g.money_short(g.book_value(g.shares)), g.props_owned()])
		print("Spend smart time: slowest %.1f ms, mean %.2f ms over %d calls; most re-ranks in one press %d" % [smart_ms_max, smart_ms_sum / maxf(1.0, float(smart_calls)), smart_calls, smart_rank_max])
	if trader in ["news", "dip", "hold"]:
		print("Trader (%s) profit from news trades: %s" % [trader, g.money_short(trade_profit)])
	if videos_on:
		print("VIRAL %d of %d uploads, mean chance %.2f%%" % [int(vid_log["vir"]), int(vid_log["up"]), 100.0 * float(vid_log["ch"]) / maxf(1.0, float(vid_log["up"]))])
		print("STUDIO deals claimed %d, promotions %d (spent %s, back %s, %d hits), editors hired %d (wages %s, now %s), goals claimed %d, best streak %d" % [int(vid_log["claimed"]), int(vid_log["promo"]),
			g.money_short(float(vid_log["promo_spent"])), g.money_short(float(vid_log["promo_back"])), int(g.channel.get("promo_hits", 0)), int(vid_log["hired"]), g.money_short(float(g.counters.get("editor_paid", 0.0))),
			String(Data.VID_EDITORS[g.editor_tier()]["name"]) if g.editor_tier() >= 0 else "none", int(vid_log["goals"]), int(g.channel.get("st_best", 0))])
		print("Videos: %d recorded (%d quick), %d edited, %d uploaded, %d sponsors taken; %s subscribers, %s views, skill %d; paid %s (views %s, sponsors %s, merch %s) = %.1f%% of all earned; webcam %d, storage %d, memory %d" % [
			int(g.channel["recorded"]), int(vid_log["quick"]), int(g.channel["edited"]), int(g.channel["uploaded"]), int(vid_log["sp"]),
			g.money_short(float(g.channel["subs"])).trim_prefix("£"), g.money_short(float(g.channel["views"])).trim_prefix("£"), g.skill_level(),
			g.money_short(g.video_earned()), g.money_short(float(g.counters.get("video_earned", 0.0))), g.money_short(float(g.counters.get("sponsor_earned", 0.0))),
			g.money_short(float(g.counters.get("merch_earned", 0.0))), 100.0 * g.video_earned() / maxf(1.0, g.total_earned),
			g.part_level("cam"), g.part_level("storage"), g.part_level("ram")])
	if not plain:
		print("Bot Trader: %s, %d buys, %d deposits, %d withdrawals, balance %s, profit %s, safety net %d times" % [g.bot_name() if g.bot_owned() else "none",
			int(habit_log["bot_buys"]), int(habit_log["bot_in"]), int(habit_log["bot_out"]), g.money_short(g.bot_value()), g.money_short(g.bot_profit()), int(g.bot.get("nets", 0))])
		print("Thorough: %d wheel spins, %d restocks, %d coin converts, dividends reinvested %s, %d goals done, %d calendar weeks, most rewards left unclaimed after a visit %d" % [
			int(habit_log["wheel"]), int(habit_log["restock"]), int(habit_log["convert"]), g.money_short(float(g.counters.get("div_reinvested", 0.0))),
			int(g.counters.get("goals_done", 0)), int(g.counters.get("cal_weeks", 0)), left_waiting])
	if _lf_on():
		print("LANDFALL %d matches, %d wins (stats: %d played), paid %s + bonus %s = %.2f%% of all earned; x2 earned %d, used %d; %.0f min played; quote mismatches %d, refused %d; level %d (%d XP), +%.0f%% income, rank %s" % [
			int(lf_log["matches"]), int(lf_log["wins"]), int(g.lf_stats()["played"]), g.money_short(float(lf_log["pay"])), g.money_short(float(lf_log["bonus"])),
			100.0 * (float(lf_log["pay"]) + float(lf_log["bonus"])) / maxf(1.0, g.total_earned), int(lf_log["earned"]), int(lf_log["boosts"]), float(lf_log["secs"]) / 60.0,
			int(lf_log["quote_bad"]), int(lf_log["refused"]), g.lf_level(), g.lf_xp(), 100.0 * g.lf_income_bonus(), str(g.lf_rank()["name"])])
	var open_wait: float = g.sim_time - step_t if (g.sim_time - g.started_at) / 86400.0 > 21.0 else 0.0
	print("DESERT longest wait between real steps after day 21: %.1f h (ended day %.1f); open now %.1f h" % [float(desert[0]) / 3600.0, float(desert[1]), open_wait / 3600.0])
	if check_mode:
		_check_ranges()
		return
	if reb_mode:
		_check_runs()
		return
	if sit_mode:
		var bad := 0
		for m in sat_runs:
			if float(m) < sit_min:
				bad += 1
		var ok := not sat_runs.is_empty() and bad == 0
		print("%s  tapping flat out from %s nodes, runs took %s minutes (at least %d each)" % ["PASS" if ok else "FAIL", OS.get_environment("SIM_NODES"), str(sat_runs), int(sit_min)])
		print("Failures: %d" % (0 if ok else 1))
		quit(0 if ok else 1)
		return
	quit()


func _check_runs() -> void:
	## Every run from the third until the whole tree lasts REB_MIN_RUN days.
	var fails := 0
	var n := 0
	for r in run_lengths:
		if int(r[0]) >= 3:
			n += 1
			var ok: bool = float(r[1]) >= REB_MIN_RUN
			print("%s  run %d took %.1f days (at least %.1f)" % ["PASS" if ok else "FAIL", int(r[0]), float(r[1]), REB_MIN_RUN])
			if not ok:
				fails += 1
	if n == 0:
		print("FAIL  no third run finished in %d days" % REB_DAYS)
		fails += 1
	print("Failures: %d" % fails)
	quit(1 if fails > 0 else 0)


func _check_ranges() -> void:
	## The seeded week must land inside wide ranges (see CHECK_RANGES).
	var fails := 0
	for r in CHECK_RANGES:
		var d: float = float(marks.get(String(r[0]), -1.0))
		var ok: bool = d >= float(r[1]) and d <= float(r[2])
		print("%s  %s on day %.1f (range %.1f to %.1f)" % ["PASS" if ok else "FAIL", r[0], d, float(r[1]), float(r[2])])
		if not ok:
			fails += 1
	var nw: float = g.net_worth()
	var ok_nw: bool = nw >= float(CHECK_WORTH[0]) and nw <= float(CHECK_WORTH[1])
	print("%s  net worth after %d days %s (range %s to %s)" % ["PASS" if ok_nw else "FAIL", CHECK_DAYS, g.money_short(nw),
		g.money_short(float(CHECK_WORTH[0])), g.money_short(float(CHECK_WORTH[1]))])
	if not ok_nw:
		fails += 1
	if not plain:
		fails += _check_habits()
	print("Failures: %d" % fails)
	quit(1 if fails > 0 else 0)


func _check_habits() -> int:
	## A robot shortcut needs a matching check against the real code: each
	## habit calls the same Game method as its button, and did its job.
	var fails := 0
	var sim := FileAccess.get_file_as_string("res://tests/pacing_sim.gd")
	# The calls are kept here without their "g." / "Game." prefix, so this
	# table can't match itself: the robot's own line must be there.
	# 1.7: pages move (Shares and Crypto into PC apps), so the button's call
	# is looked for in every game script, not one named page.
	var pairs := [
		["wheel", "spin_wheel()", "spin_wheel()"],
		["cash out", "cash_out(g.chips())", "cash_out("],
		["rakeback", "rake_claim(", "rake_claim("],
		["restock", "restock(\"shop\")", "restock(id)"],
		["convert", "convert_coin(", "convert_coin("],
		["reinvest", "div_reinvest = true", "div_reinvest = on"],
		["claims", "claim_all()", "claim_all()"],
		["bot deposit", "bot_deposit(spare)", "bot_deposit("],
		["bot withdraw", "bot_withdraw(INF)", "bot_withdraw("],
		["bot buy", "buy_bot()", "buy_bot()"],
		["bot upgrade", "buy_bot_up(k)", "buy_bot_up("],
	]
	var code := ""
	for f in DirAccess.get_files_at("res://scripts"):
		if String(f).ends_with(".gd"):
			code += FileAccess.get_file_as_string("res://scripts/" + String(f)) + "\n"
	for p in pairs:
		var ok: bool = sim.contains("g." + String(p[1])) and code.contains("Game." + String(p[2]))
		print("%s  habit %s: the robot calls %s, like the button" % ["PASS" if ok else "FAIL", p[0], p[1]])
		fails += 0 if ok else 1
	# The PC: the robot's calls are the Game methods the PC apps' buttons
	# use (API.md), and they did their job this week.
	for m in ["buy_pc()", "buy_app(id)", "buy_net()", "buy_part(\"gpu\")"]:
		var okm: bool = sim.contains("g." + m)
		print("%s  habit pc: the robot calls Game.%s" % ["PASS" if okm else "FAIL", m])
		fails += 0 if okm else 1
	# Videos (SIM_VIDEOS=1): the robot makes videos only through the Game
	# calls the Camera, Video Editor, VidTube and Mail windows use (API.md,
	# "Step 2"), each defined once in game_state.gd. The mini-game's score is
	# the one shortcut: the robot hands in 85 where the page hands in the
	# MiniGame's finished(score).
	var gs := FileAccess.get_file_as_string("res://scripts/game_state.gd")
	for m in ["record_video(", "quick_record(", "edit_video(", "upload_video(", "accept_sponsor(", "buy_part(pk)", "claim_deal(", "promote(", "hire_editor(", "claim_channel_goal("]:
		var okv: bool = sim.contains("g." + m) and (m.begins_with("buy_part") or gs.contains("func " + m))
		print("%s  habit videos: the robot calls Game.%s as the windows will" % ["PASS" if okv else "FAIL", m])
		fails += 0 if okv else 1
	# 1.11: Landfall. The robot calls the Game methods the app's buttons use,
	# each defined once in game_state.gd; the app screen (when in this tree)
	# calls them too. Its own clock hop is the one shortcut.
	var lf_app := "res://scripts/pc/apps/pc_landfall.gd"
	var app_code := FileAccess.get_file_as_string(lf_app) if FileAccess.file_exists(lf_app) else ""
	for m in ["lf_start(", "lf_finish(", "lf_quote(", "lf_bonus_quote(", "lf_boost_have()", "lf_boost_start()"]:
		var okl: bool = sim.contains("g." + m) and gs.contains("func " + m)
		if app_code != "" and m in ["lf_start(", "lf_finish(", "lf_boost_start()"]:
			okl = okl and app_code.contains(m)
		print("%s  habit landfall: the robot calls Game.%s%s" % ["PASS" if okl else "FAIL", m, ", like the app" if app_code != "" else ""])
		fails += 0 if okl else 1
	# What the week must show for the habits a first run can use (the wheel
	# needs the Sol Casino node, so only rebirth runs spin it).
	var shows := [
		["every goal and calendar gift claimed after each visit", left_waiting == 0],
		["a calendar box filled every day", int(g.calendar.get("box", 0)) + 7 * int(g.calendar.get("week", 0)) >= CHECK_DAYS],
		["the shop on Gadgets and restocked", int(habit_log["restock"]) > 0 and g.twist_mode("shop") == "gadgets"],
		# C1: the week now buys its first shares minutes before it ends, before any dividend hour; then there is nothing to reinvest.
		["dividends reinvested by the game (when any were paid)", g.div_reinvest and (float(g.counters.get("div_reinvested", 0.0)) > 0.0 or float(g.counters.get("dividends_earned", 0.0)) <= 0.0)],
		["every coin swap counted by the game", int(habit_log["convert"]) > 0 and int(g.counters.get("conversions", 0)) == int(habit_log["convert"])],
		["the PC bought and Stocks, Coin Wallet and Crypto Miner installed", int(habit_log["pc"]) == 1 and g.app_installed("stocks") and g.app_installed("wallet") and g.app_installed("miner")],
		["graphics cards bought through the PC", g.part_level("gpu") > 0],
	]
	if _lf_on():
		shows.append(["Landfall bought, played and paid as quoted (every match counted by the game)", g.app_installed("landfall") and int(lf_log["matches"]) >= 3
			and int(g.lf_stats()["played"]) == int(lf_log["matches"]) and int(lf_log["quote_bad"]) == 0 and int(lf_log["refused"]) == 0])
		shows.append(["Landfall's x2 earned on a first win and used", int(lf_log["earned"]) > 0 and (int(lf_log["boosts"]) > 0 or OS.get_environment("SIM_LF_X2") == "0")])
	for sh in shows:
		print("%s  habit: %s" % ["PASS" if bool(sh[1]) else "FAIL", sh[0]])
		fails += 0 if bool(sh[1]) else 1
	return fails


func _unreachable() -> Array:
	## Achievements no player can win: a count goal above the most there is
	## (Head office has 8 upgrades; Away time steps are counted apart).
	var out: Array = []
	for a in g.achievements():
		if String(a["m"]) == "upgrades" and float(a["goal"]) > float(Data.UPGRADES.size()):
			out.append(String(a["title"]))
	return out


func _ceiling() -> float:
	## The most completion() can reach: every unreachable achievement costs its share of the 10%.
	return 1.0 - 0.10 * float(_unreachable().size()) / float(maxi(1, g.ach_counted_total()))   # 1.7: video and app medals are extras


func _full_mopup() -> void:
	## SIM_FULL=1, the completionist: once the run's 6 mergers are done (they
	## need coins held), sells a quarter of the mined coin until crypto profit
	## passes £1B, and buys any synergy that is ready and under a fifth of cash.
	## Real game calls only (sell_asset, buy_synergy), no shortcut.
	if g.mergers.size() >= Data.MERGERS.size() and float(g.counters.get("crypto_profit", 0.0)) < 1.0e9:
		for c in g.coins.keys():
			var h: Dictionary = g.coins[c]
			if float(h["qty"]) > 0.0 and float(h["qty"]) * g.price(c) > float(h["cost"]) * 1.2:
				g.sell_asset("coin", c, 0.25)
				break
	for sy in Data.SYNERGIES:
		if g.synergy_ready(sy[0]) and float(sy[6]) <= g.cash * 0.2:
			g.buy_synergy(sy[0])


func _steps() -> int:
	## Real steps taken this run (see desert): stages, mergers, properties,
	## items, synergies, head office upgrades and megaproject stages.
	var n: int = g.mergers.size() + g.props.size() + g.items.size() + g.synergies.size() + g.upgrades.size()
	for id in g.biz.keys():
		n += int(g.biz[id]["stage"])
	if "mega" in g:
		for k in (g.get("mega") as Dictionary).keys():
			n += int((g.get("mega")[k] as Dictionary).get("stage", 0))
	return n


func _desert_mark() -> void:
	## After a visit's buys: a new real step ends a wait; after day 21 the
	## longest wait is kept (a rebirth starts the count again).
	var n := _steps()
	var t: float = g.sim_time
	if step_n < 0 or n < step_n:
		step_n = n
		step_t = t
		return
	if n > step_n:
		var day: float = (t - g.started_at) / 86400.0
		if day > 21.0 and t - step_t > float(desert[0]):
			desert = [t - step_t, day]
		step_n = n
		step_t = t


func _gaps() -> void:
	## What still stands between this run and 100% complete (the game's own
	## completion(): companies, mergers, base properties and collections,
	## achievements, level and home), and how much of the tree is owned.
	var miss: Array = []
	for a in g.achievements():
		if not g.achieved.has(a["id"]) and String(a["m"]) not in Data.MEDALS_EXTRA:   # 1.7: video and app medals are extras
			var money := String(a["m"]) in ["worth", "shares", "crypto_profit", "dividends", "stake_earned"]
			miss.append("%s (%s of %s)" % [a["title"], g.money_short(g.metric(a["m"])) if money else str(int(g.metric(a["m"]))),
				g.money_short(float(a["goal"])) if money else str(int(a["goal"]))])
	print("GAPS done %.2f%%  tree %d of %d  rebirths %d  level %d of %d  home %d of %d  mergers %d of %d  companies %d of %d" % [
		g.completion() * 100.0, g.tree_owned_count(), RebirthTree.nodes().size() - 1, g.rebirths(), g.level, Data.MAX_LEVEL,
		g.home, Data.HOMES.size() - 1, g.mergers.size(), Data.MERGERS.size(), g.biz.size(), Data.BUSINESSES.size()])
	if not miss.is_empty():
		print("GAPS achievements missing: %s" % ", ".join(miss))
	var tree_cost := 0
	for n in RebirthTree.nodes():
		tree_cost += int(n["cost"])
	print("GAPS RBP earned %d of %d the tree costs (%d free); rebirth now would give %d; can't ever be won: %s; ceiling %.2f%%" % [
		int(g.rebirth.get("earned", 0)), tree_cost, g.rbp_free(), g.rebirth_pending(), ", ".join(_unreachable()), _ceiling() * 100.0])


func _stages() -> int:
	var n := 0
	for id in g.biz.keys():
		n += int(g.biz[id]["stage"])
	return n


# ---- diary (SIM_DIARY=1): what the robot did each visit, in plain words ----
var diary := OS.get_environment("SIM_DIARY") == "1"


func _snap() -> Dictionary:
	var b := {}
	for id in g.biz.keys():
		b[id] = {"units": int(g.biz[id]["units"]), "stage": int(g.biz[id]["stage"]), "inv": float(g.biz[id]["invested"]),
			"mgr": g.has_manager(id), "up": g.biz_up_level(id)}
	var sh := {}
	for k in g.shares.keys():
		sh[k] = float(g.shares[k]["qty"])
	var co := {}
	for k in g.coins.keys():
		co[k] = float(g.coins[k]["qty"]) + float(g.coins[k].get("staked", 0.0))
	return {"cash": g.cash, "biz": b, "ups": g.upgrades.duplicate(), "props": g.props.keys(), "items": g.items.size(),
		"rigs": g.rigs_total(), "speed": g.miner_up_level("speed"), "cool": g.miner_up_level("cool"), "auto": g.auto_level,
		"level": g.level, "home": g.home, "terms": g.terms_total(), "mergers": g.mergers.size(), "syn": g.synergies.size(),
		"shares": sh, "coins": co}


func _biz_name(id: String) -> String:
	return String(Data.business(id).get("name", id))


func _diff(a: Dictionary, z: Dictionary) -> Array:
	var out: Array = []
	if int(z["level"]) > int(a["level"]):
		out.append("levelled up to %d" % int(z["level"]))
	if int(z["auto"]) > int(a["auto"]):
		out.append("auto clicker level %d" % int(z["auto"]))
	for id in z["biz"].keys():
		var zb: Dictionary = z["biz"][id]
		if not a["biz"].has(id):
			out.append("opened %s" % _biz_name(id))
			if int(zb["units"]) > 1:
				out.append("%d %s units (%s)" % [int(zb["units"]) - 1, _biz_name(id), g.money_short(float(zb["inv"]))])
			continue
		var ab: Dictionary = a["biz"][id]
		if int(zb["units"]) > int(ab["units"]):
			out.append("+%d %s units (%s)" % [int(zb["units"]) - int(ab["units"]), _biz_name(id), g.money_short(float(zb["inv"]) - float(ab["inv"]))])
		if int(zb["stage"]) > int(ab["stage"]):
			out.append("%s to stage %d" % [_biz_name(id), int(zb["stage"])])
		if bool(zb["mgr"]) and not bool(ab["mgr"]):
			out.append("manager for %s" % _biz_name(id))
		if int(zb["up"]) > int(ab["up"]):
			out.append("%s upgrade step %d" % [_biz_name(id), int(zb["up"])])
	for u in z["ups"]:
		if not a["ups"].has(u):
			out.append("head office: %s" % str(u))
	var np: int = z["props"].size() - a["props"].size()
	if np > 0:
		out.append("%d propert%s" % [np, "y" if np == 1 else "ies"])
	if int(z["items"]) > int(a["items"]):
		out.append("%d collection item%s" % [int(z["items"]) - int(a["items"]), "" if int(z["items"]) - int(a["items"]) == 1 else "s"])
	if int(z["rigs"]) > int(a["rigs"]):
		out.append("%d crypto miner%s" % [int(z["rigs"]) - int(a["rigs"]), "" if int(z["rigs"]) - int(a["rigs"]) == 1 else "s"])
	if int(z["speed"]) > int(a["speed"]) or int(z["cool"]) > int(a["cool"]):
		out.append("miner upgrades (speed %d, cooling %d)" % [int(z["speed"]), int(z["cool"])])
	if int(z["home"]) > int(a["home"]):
		out.append("moved home to %s" % String(Data.HOMES[int(z["home"])][0]))
	if float(z["terms"]) > float(a["terms"]) + 1.0:
		out.append("locked %s in a 7-day fixed term" % g.money_short(float(z["terms"]) - float(a["terms"])))
	if int(z["mergers"]) > int(a["mergers"]):
		out.append("a merger")
	if int(z["syn"]) > int(a["syn"]):
		out.append("%d synerg%s" % [int(z["syn"]) - int(a["syn"]), "y" if int(z["syn"]) - int(a["syn"]) == 1 else "ies"])
	for k in z["shares"].keys():
		var dq: float = float(z["shares"][k]) - float(a["shares"].get(k, 0.0))
		if dq > 0.0:
			out.append("%s shares worth %s at £%.2f" % [k, g.money_short(dq * g.price(k)), g.price(k)])
	for k in z["coins"].keys():
		var dq2: float = float(z["coins"][k]) - float(a["coins"].get(k, 0.0))
		if dq2 * g.price(k) > 1.0:
			out.append("%s coins worth %s at £%s" % [k, g.money_short(dq2 * g.price(k)), str(snappedf(g.price(k), 0.01))])
	return out


# ---- 1.3 personas ------------------------------------------------------------
# Default: services any company under 80% and buys Standard.
# SIM_IGNORE=1 never services (the "ignorer": must match 1.2's pace).
# SIM_MODEL=0 / 2 buys only Budget / Premium.
# SIM_TWIST=1 uses every twist sensibly and always has a contract and a
# project running (the "always-on" player).
func _v13() -> void:
	var m := OS.get_environment("SIM_MODEL")
	for id in g.biz.keys():
		if m != "":
			g.set_model(id, int(m))
		if OS.get_environment("SIM_IGNORE") != "1" and g.condition(id) < 0.80:
			g.service(id)
	if OS.get_environment("SIM_TWIST") != "1":
		return
	if g.biz.has("shop"):
		g.set_twist("shop", "snacks")
	if g.biz.has("food"):
		g.set_twist("food", "market")
	if g.biz.has("factory"):
		g.set_twist("factory", "electronics")
	if g.biz.has("taxi"):
		g.set_night("taxi", true)
	for jid in ["shipping", "construction"]:
		if g.biz.has(jid) and g.job(jid).is_empty():
			g.start_job(jid, 2 if jid == "construction" else 1)


# ---- 1.4: the bank, shares, property and crypto as a sensible player uses them.
# SIM_OLDECO=1 plays as before 1.4 (the "ignores the new systems" player): no
# savings, no loans, property only when cheap next to cash, NRV only, no locks.
var smart_eco := OS.get_environment("SIM_OLDECO") != "1"
var smart_spend := OS.get_environment("SIM_SMART") == "1"
var smart_presses := 0
var smart_ms_max := 0.0   # a2 M4: the slowest press (wall clock, so a busy machine reads high)
var smart_ms_sum := 0.0
var smart_calls := 0
var smart_rank_max := 0
var eco_log := {"loans": 0, "loan_amt": 0.0, "deposits": 0, "stakes": 0}


func _eco_start() -> void:
	## Start of a visit: savings come out to be spent; borrow when the game
	## says a loan pays for itself on the best buy; lock spare coins.
	if not smart_eco:
		return
	if g.savings() > 0.0:
		g.withdraw(g.savings())
	# SIM_LOANHOLD=1: the borrow-to-hold persona puts every loan it can get
	# into the best-paying share (looks for a loan that pays by itself).
	if OS.get_environment("SIM_LOANHOLD") == "1" and g.loan().is_empty() and g.cash >= 0.0 and g.loan_block_reason() == "":
		var la: float = g.loan_limit()
		if g.take_loan(la):
			var bsym := "NRV"
			for st in Data.STOCKS:
				if g.dividend_rate_day(st[0]) > g.dividend_rate_day(bsym):
					bsym = st[0]
			g.buy_asset("share", bsym, la)
			eco_log["loans"] += 1
			eco_log["loan_amt"] += la
	if OS.get_environment("SIM_LOAN") != "1" and g.loan().is_empty() and g.cash >= 0.0 and g.loan_block_reason() == "":
		var amt: float = g.loan_limit()
		# 1.11.x: the cheapest term on which the loan pays for itself.
		var lterm: int = g.loan_best_term(amt)
		if lterm >= 0 and g.take_loan(amt, lterm):
			var tl: Dictionary = eco_log.get("terms", {})
			tl[lterm] = int(tl.get(lterm, 0)) + 1
			eco_log["terms"] = tl
			eco_log["loans"] += 1
			eco_log["loan_amt"] += amt
	if OS.get_environment("SIM_GREEDY") != "1":
		for sym in g.coins.keys():
			if g.holding(g.coins, sym) * g.price(sym) > maxf(100.0, g.base_income() * 0.01) and g.stake(sym, 1.0):
				eco_log["stakes"] += 1


func _eco_end() -> void:
	## End of a visit: spare cash goes into savings (it earns while away).
	## (SIM_SMART: Spend smart banks what pays, up to the full-rate line.)
	if smart_spend or not smart_eco or g.cash <= 1.0:
		return
	if not g.loan().is_empty():
		# 1.11.x: cash left over pays the loan early when no company buy pays
		# back sooner than its interest (as Spend smart weighs it).
		if g.loan_interest_rate() > 0.0 and g.best_buy_payback_h() > 1.0 / g.loan_interest_rate() and g.pay_loan(g.cash) > 0.0:
			eco_log["early_pays"] = int(eco_log.get("early_pays", 0)) + 1
		return
	if g.deposit(g.cash):
		eco_log["deposits"] += 1


func _best_property() -> int:
	## The property not yet owned that pays back fastest.
	var best := -1
	var best_h := INF
	for i in range(g.property_count()):
		if not g.prop_owned(i) and g.prop_payback_h(i) < best_h:
			best_h = g.prop_payback_h(i)
			best = i
	return best


# ---- SIM_ECO=1: is each money system worth it today? -------------------------
# One line a day: the best company buy's payback in hours next to what the bank,
# shares, property, mining and staking pay, each as payback hours or a share of
# income, read from the game's own figures.
func _eco_line(day: int) -> void:
	var best := INF
	for o in g._smart_options(INF):
		if String(o[1]) != "office":
			best = minf(best, float(o[0]))
	var inc: float = maxf(1.0, g.base_income())
	var next_prop := INF
	for i in range(g.property_count()):
		if not g.prop_owned(i):
			next_prop = minf(next_prop, g.prop_price(i) / maxf(1e-9, g.rent_quote(i)))
	var miner: float = g.rig_price() / maxf(1e-9, g.miner_gain()) if g.rigs_total() < Data.RIG_MAX else INF
	var best_y := 0.0
	for st in Data.STOCKS:
		best_y = maxf(best_y, g.dividend_rate(st[0]) * 24.0 / maxf(g.price(st[0]), 1e-9))
	print("ECO day %2d  best buy %5.0f h | savings %.2f%%/h on up to %4.1f h of income, earns %4.1f%% of income | term 7d %.2f%%/h cap %4.1f h | loan %4.1f h of income, fee %.0f%% over %.0f h | shares best %.1f%%/day, div %4.1f%% of income | rent %4.1f%% of income, next property %4.0f h | miner %4.0f h, mining %4.1f%% | stake %4.1f%% of %4.1f%% | cash %4.1f h" % [
		day, best, g.savings_rate_now()["rate_h"] * 100.0, g.savings_rate_now()["full_rate_up_to"] / inc,
		g.savings_per_hour() / inc * 100.0, Data.TERMS[2][1] / (Data.TERMS[2][0] * 24.0) * 100.0, g.term_cap() / inc,
		g.loan_limit() / inc, float(g.loan_term(Data.LOAN_TERM_DEFAULT)["fee"]) * 100.0, g.loan_length_h(),
		best_y * 100.0, float(g._income_parts.get("div", 0.0)) / inc * 100.0,
		float(g._income_parts.get("rent", 0.0)) / inc * 100.0, next_prop, miner,
		g.mining_value_per_hour() / inc * 100.0, g.staking_per_hour() / inc * 100.0, Data.STAKE_CAP * 100.0, g.cash / inc])


# ---- the thorough daily player (the default since the 1.6 baseline) ---------
# Plays like someone who opens Sol a few times a day and uses every button:
# spins the free wheel when it is ready (chip prizes cashed out at the cage),
# keeps the shop on Gadgets and restocks it, reinvests dividends (the Invest
# switch), and swaps spare coins into the coin with the best lock rate before
# locking (only while locks are under their cap, so the swap can pay). Goals,
# monthly goals and calendar gifts were already claimed before: claim_all()
# takes every waiting reward each visit. SIM_PLAIN=1 plays as before (no
# habits); SIM_SKIP=wheel,restock,reinvest,convert turns single habits off.
var plain := OS.get_environment("SIM_PLAIN") == "1"
var skip: PackedStringArray = OS.get_environment("SIM_SKIP").split(",", false)
var habit_log := {"wheel": 0, "restock": 0, "convert": 0, "pc": 0, "apps": 0, "bot_in": 0, "bot_out": 0, "bot_buys": 0}


func _pc_buys() -> bool:
	## 1.7: a sensible player buys the PC at once, then Coin Wallet, Stocks
	## and Crypto Miner (and Speed Test and Broadband, which make the next
	## downloads quick) once each costs under half the cash.
	var any := false
	if not g.pc_owned():
		# C1: the game opens the PC with the first company (Game.can_buy_pc).
		if g.can_buy_pc() and g.pc_price() <= g.cash * 0.5 and g.buy_pc():
			habit_log["pc"] += 1
			any = true
		else:
			return false
	for id in ["speed", "wallet", "stocks", "miner"]:
		if g.app_block_reason(id) == "" and g.app_price(id) <= g.cash * 0.5 and g.buy_app(id):
			habit_log["apps"] += 1
			any = true
	if g.net_level() < 1 and g.net_block_reason() == "" and g.net_price() <= g.cash * 0.2 and g.buy_net():
		any = true
	# 1.11: Landfall, once it costs under half the cash.
	if _lf_on() and g.app_block_reason("landfall") == "" and g.app_price("landfall") <= g.cash * 0.5 and g.buy_app("landfall"):
		habit_log["apps"] += 1
		any = true
	return any


# ---- Landfall (1.11) ---------------------------------------------------------
# The robot owns Landfall once it can (above) and plays each difficulty it has
# reached once a day in its second visit (that visit grows by the matches'
# length): Easy first, Normal after LF_TO_NORMAL Easy wins, Hard after
# LF_TO_HARD Normal wins. Outcomes come from its own seeded draws (LF_WIN, then
# a place from LF_LOSS), and pay is the real Game.lf_start and lf_finish with
# the robot's clock moved by each match (then put back: the visit's other
# steps are instant at its start, as always). The x2 is used at the start of
# the third visit's tapping. SIM_LF=0 or SIM_SKIP=landfall: no Landfall.
const LF_WIN := {"easy": 0.8, "normal": 0.5, "hard": 0.25}
# A lost match: [place (0 = knocked out), chance].
const LF_LOSS := {"easy": [[2, 0.7], [3, 0.25], [0, 0.05]], "normal": [[2, 0.45], [3, 0.3], [4, 0.1], [0, 0.15]],
	"hard": [[2, 0.3], [3, 0.3], [4, 0.15], [0, 0.25]]}
const LF_TO_NORMAL := 5
const LF_TO_HARD := 8
var lf_rng := RandomNumberGenerator.new()
var lf_plan: Array = []   # today's matches: [diff, won, place, out, players, seconds]
var lf_log := {"matches": 0, "wins": 0, "pay": 0.0, "bonus": 0.0, "boosts": 0, "earned": 0, "quote_bad": 0, "refused": 0, "secs": 0.0, "xp": 0}
var sess_i := 0
var session_n := 4


func _lf_on() -> bool:
	return _habit("landfall") and OS.get_environment("SIM_LF") != "0"


func _lf_plan() -> float:
	## Draws today's matches; returns the seconds they take.
	lf_plan = []
	if not g.app_installed("landfall"):
		return 0.0
	var st: Dictionary = g.lf_stats()
	var diffs := ["easy"]
	if int(st["wins"]["easy"]) >= LF_TO_NORMAL:
		diffs.append("normal")
	if int(st["wins"]["normal"]) >= LF_TO_HARD:
		diffs.append("hard")
	var total := 0.0
	for df in diffs:
		var players := 4 + lf_rng.randi_range(0, 2)
		var won := lf_rng.randf() < float(LF_WIN[df])
		var place := 1
		var out := false
		var secs := lf_rng.randf_range(180.0, 330.0)   # a win by the land share, before the clock ends
		if not won:
			var r := lf_rng.randf()
			for pc in LF_LOSS[df]:
				r -= float(pc[1])
				if r < 0.0:
					place = int(pc[0])
					break
			if place == 1:
				place = 2
			out = place == 0
			place = players if out else mini(place, players)
			secs = lf_rng.randf_range(120.0, 300.0) if out else 360.0
		lf_plan.append([df, won, place, out, players, secs])
		total += secs
	return total


func _lf_play() -> float:
	## Plays the planned matches through the real calls; returns their seconds.
	if lf_plan.is_empty():
		return 0.0
	var t0: float = g.sim_time
	var total := 0.0
	for m in lf_plan:
		var df := String(m[0])
		if g.lf_start(df) <= 0:
			lf_log["refused"] += 1
			continue
		g.sim_time += float(m[5])
		var quote: float = g.lf_quote(df, int(m[2]), bool(m[3])) + (g.lf_bonus_quote(df) if bool(m[1]) else 0.0)
		# 1.12: the match's facts, from how it went (the robot plays no real
		# map): a win takes a lot of land and knocks out rivals, a second
		# place some, a knock-out almost none. Island, free for all.
		var won := bool(m[1])
		var place := int(m[2])
		var info := {"map": "island", "mode": "ffa", "won": won, "rivals": int(m[4]) - 1,
			"kos": 2 if won else (1 if place == 2 and not bool(m[3]) else 0),
			"taken": 400 if won else (250 if place <= 2 else 120), "builds": 8 if won else 4}
		var xq: Dictionary = g.lf_xp_quote(df, place, bool(m[3]), int(m[4]), info)
		var got: Dictionary = g.lf_finish(df, place, bool(m[3]), int(m[4]), info)
		if not bool(got.get("ok", false)):
			lf_log["refused"] += 1
			continue
		if absf(float(got["pay"]) + float(got["bonus"]) - quote) > absf(quote) * 1e-9:
			lf_log["quote_bad"] += 1
		if int(got.get("xp", -1)) != int(xq["xp"]):
			lf_log["quote_bad"] += 1
		lf_log["xp"] += int(got.get("xp", 0)) + int(got.get("challenge_xp", 0))
		lf_log["matches"] += 1
		lf_log["wins"] += 1 if bool(m[1]) else 0
		lf_log["pay"] += float(got["pay"])
		lf_log["bonus"] += float(got["bonus"])
		lf_log["earned"] += 1 if bool(got["boost"]) else 0
		total += float(m[5])
	g.sim_time = t0
	lf_log["secs"] += total
	lf_plan = []
	return total
var left_waiting := 0


# ---- videos (SIM_VIDEOS=1, 1.7 step 2) ---------------------------------------
# A keen creator: the Camera, Video Editor, VidTube and Mail as soon as each
# costs under a third of cash; a Long video every visit with a strong
# mini-game score (85, three rounds of about 30 s, time not spent tapping),
# plus a Quick record once it opens (not with SIM_VID_QUICK=0: one video a
# visit); every recording edited, every edit
# uploaded with the best title and thumbnail; every sponsor taken. Webcam,
# storage and memory under a quarter of cash (a tenth with SIM_VID_QUICK=0). All through the windows' Game calls.
var videos_on := OS.get_environment("SIM_VIDEOS") == "1"
const VID_SCORE := 85
const VID_ROUND_S := 30.0
var vid_log := {"quick": 0, "sp": 0, "up": 0, "ch": 0.0, "vir": 0, "claimed": 0, "promo": 0, "promo_spent": 0.0, "promo_back": 0.0, "hired": 0, "goals": 0}


func _vid_topic() -> String:
	## A sponsor's topic first, then today's trend.
	for sp in g.sponsors():
		if bool(sp["accepted"]):
			var covered := false
			for v in g.videos:
				if int(v.get("sponsor", 0)) == int(sp["id"]):
					covered = true
			for r in g.recordings:
				if String(r["topic"]) == String(sp["topic"]):
					covered = true
			if not covered:
				return String(sp["topic"])
	var tr: Array = g.trending_topics()
	return String(tr[0]) if not tr.is_empty() else "gaming"


func _vid_record() -> float:
	if g.monetised():
		_mark("vid1k", "1,000 subscribers (brand deals)")
	_vid_work()   # uploads first: an upload frees its storage
	# 1.8: brand deals: claim what is ready (Mail's Claim), take every offer.
	for sp in g.deals_ready():
		if g.claim_deal(int(sp["id"])) > 0.0:
			vid_log["claimed"] += 1
	for sp in g.sponsors():
		if String(sp["state"]) == "offer" and g.accept_sponsor(int(sp["id"])):
			vid_log["sp"] += 1
	_vid_studio()
	var used := 0.0
	if g.record_block_reason() == "" and g.record_video(_vid_topic(), 3, VID_SCORE):
		used = 3.0 * VID_ROUND_S
	# A Quick record only with room to spare (the next visit's recording comes first).
	if OS.get_environment("SIM_VID_QUICK") != "0" and g.quick_record_ready() and g.rec_room() >= 2 and g.quick_record(_vid_topic(), 3):
		vid_log["quick"] += 1
	return used


func _vid_work() -> void:
	## End of a visit: edit what was recorded, upload what is edited.
	for r in g.recordings.duplicate():
		if g.edit_block_reason(int(r["id"])) == "":
			g.edit_video(int(r["id"]))
	for v in g.videos.duplicate():
		var id := int(v["id"])
		if g.upload_block_reason(id) != "":
			continue
		# 1.11.4: as a careful player on the upload screen: from the first
		# title and the first thumbnail shown, tap the title marked "Best
		# reach", then the thumbnail marked so, twice over (upload_choices
		# is what the screen shows).
		var bt := 0
		var bh := int(g.thumb_order(id)[0])
		for rnd in 2:
			var ch: Dictionary = g.upload_choices(id, bt, bh)
			for i in 3:
				if bool(ch["titles"][i]["best"]):
					bt = i
					break
			ch = g.upload_choices(id, bt, bh)
			for i in 3:
				if bool(ch["thumbs"][i]["best"]):
					bh = i
					break
		if g.upload_video(id, bt, bh):
			var nv: Dictionary = g.video_by_id(id)
			vid_log["up"] += 1
			vid_log["ch"] += float(nv["vc"])
			if bool(nv["viral"]):
				vid_log["vir"] += 1


func _vid_studio() -> void:
	## 1.8, Studio: claim each done channel goal (its golden sun is caught
	## for you); promote the newest video still getting
	## views when a Medium costs at most 10% of cash (not with
	## SIM_VID_PROMO=0); hire the best editor whose wage is at most 10% of
	## what the videos pay an hour (not with SIM_VID_ED=0).
	if not g.app_installed("studio"):
		return
	for gl in g.channel_goals():
		if bool(gl["done"]) and not bool(gl["claimed"]) and g.claim_channel_goal(String(gl["id"])):
			vid_log["goals"] += 1   # (its golden sun is caught for you: a buff pays as the robot's caught suns do)
			if g.last_sun == "frenzy":
				g.frenzy_until = 0.0
				g._earn(_frenzy_tap() * Data.FRENZY_S * (_taps_s() if sit else 3.0))
			elif g.last_sun == "rush":
				g.rush_until = 0.0
				g._earn(g.rush_per_hour() * Data.RUSH_S / 3600.0)   # boosts add up, as the game pays it
	if OS.get_environment("SIM_VID_PROMO") != "0":
		for i in range(g.videos.size() - 1, -1, -1):
			var v: Dictionary = g.videos[i]
			if String(v["state"]) != "live":
				continue
			if g.promo_block_reason(int(v["id"]), 1) == "" and g.promo_price(1, int(v["id"])) <= g.cash * 0.1:
				var pr: float = g.promo_price(1, int(v["id"]))
				if g.promote(int(v["id"]), 1):
					vid_log["promo"] += 1
					vid_log["promo_spent"] += pr
					vid_log["promo_back"] += float(v["pr_p"])
			break
	if OS.get_environment("SIM_VID_ED") != "0":
		for t in range(Data.VID_EDITORS.size() - 1, -1, -1):
			if t <= g.editor_tier():
				break
			if g.hire_block_reason(t) == "" and g.editor_wage_h(t) <= 0.1 * g.video_pay_per_hour():
				if g.hire_editor(t):
					vid_log["hired"] += 1
				break


func _vid_buys() -> bool:
	var any := false
	for id in ["camera", "editor", "tube", "studio", "mail"]:
		if g.app_block_reason(id) == "" and g.app_price(id) <= g.cash / 3.0 and g.buy_app(id):
			any = true
	for pk in ["cam", "storage", "ram"]:
		var mc: float = g.part_price(pk)
		# A keen creator (Quick records too) pays more: storage and memory are what let them wait and get edited.
		var cut := 0.25 if OS.get_environment("SIM_VID_QUICK") != "0" else 0.1
		if g.part_block_reason(pk) == "" and mc > 0.0 and mc <= g.cash * cut:
			if g.buy_part(pk):
				any = true
	return any


# ---- the Bot Trader (1.8) ------------------------------------------------------
# A sensible player parks money in the bot only when no company buy pays
# back as fast as the bot's own average would (late, when there is little
# left to buy), and only what the bank's full rate can't take. Then the
# bot, its upgrades and better bots are bought once each costs under 2% of
# cash, and the best strategy bought is used. Money comes out at the start
# of a visit as soon as a company buy beats it again. All through the Stocks
# app's own Game calls (buy_bot, buy_bot_up, bot_set_strat, bot_deposit,
# bot_withdraw). SIM_SKIP=bot turns it off.
func _bot_worth() -> bool:
	## True when the bot pays more than the best company buy (or there is
	## nothing to buy): its average a day against the buy's payback.
	return g.best_buy_payback_h() > 24.0 / maxf(0.0001, g.bot_avg_day())


func _bot_start() -> void:
	if not _habit("bot") or not g.bot_owned() or g.bot_value() < 0.01:
		return
	if not _bot_worth() or not g.loan().is_empty():
		if g.bot_withdraw(INF) > 0.0:
			habit_log["bot_out"] += 1


func _bot_end() -> void:
	if OS.get_environment("SIM_BOT_LOG") == "1":
		print("BOT day %.2f payback %.0f h, worth %s, cash %s, loan %s, block '%s'" % [(g.sim_time - 1.7e9) / 86400.0, g.best_buy_payback_h(), _bot_worth(), g.money_short(g.cash), not g.loan().is_empty(), g.bot_block_reason()])
	if not _habit("bot") or not smart_eco or smart_spend or g.bot_block_reason() != "" or not g.loan().is_empty():
		return
	if not _bot_worth():
		return
	var guard := 0
	var more := true
	while more and guard < 20:
		guard += 1
		more = false
		if g.bot_price() > 0.0 and g.bot_price() <= g.cash * 0.02 and g.buy_bot():
			habit_log["bot_buys"] += 1
			more = true
		for k in Data.BOT_UP_ORDER:
			if g.bot_owned() and g.bot_up_price(k) > 0.0 and g.bot_up_price(k) <= g.cash * 0.02 and g.buy_bot_up(k):
				habit_log["bot_buys"] += 1
				more = true
	if not g.bot_owned():
		return
	if g.bot_strat() < g.bot_up_level("strat"):
		g.bot_set_strat(g.bot_up_level("strat"))
	var line: float = float(g.savings_rate_now()["full_rate_up_to"]) - g.savings()
	var spare: float = g.cash - maxf(0.0, line)
	if spare > 1.0 and g.bot_room() > 1.0 and g.bot_deposit(spare):
		habit_log["bot_in"] += 1


func _habit(k: String) -> bool:
	return not plain and not skip.has(k)


func _thorough() -> void:
	## Start of a visit, before savings come out and coins are locked.
	if _habit("wheel") and g.wheel_ready():
		if not g.spin_wheel().is_empty():
			habit_log["wheel"] += 1
		if g.chips() > 0.0 and OS.get_environment("SIM_GAMBLE") != "1":
			g.cash_out(g.chips())
	# Only for a player who locks coins (not SIM_OLDECO, not the greedy miner who sells them).
	if _habit("convert") and smart_eco and OS.get_environment("SIM_GREEDY") != "1" and g._stake_scale() >= 1.0:
		var best := ""
		for c in Data.COINS:
			if best == "" or g.stake_rate(c[0]) > g.stake_rate(best):
				best = c[0]
		for sym in g.coins.keys():
			if sym != best and g.stake_rate(sym) < g.stake_rate(best) * 0.8 \
					and g.holding(g.coins, sym) * g.price(sym) > maxf(100.0, g.base_income() * 0.01):
				if g.convert_coin(sym, best, 1.0) > 0.0:
					habit_log["convert"] += 1


func _restock() -> void:
	## The shop's Restock button (shown on Gadgets), once more than half the
	## day's stock has gone, as the button allows. SIM_TWIST picks Snacks.
	if not _habit("restock") or not g.biz.has("shop"):
		return
	if OS.get_environment("SIM_TWIST") != "1" and g.twist_mode("shop") == "auto":
		g.set_twist("shop", "gadgets")
	if g.twist_mode("shop") == "gadgets" and g.restock_left("shop") <= Data.RESTOCK_S * 0.5 and g.restock("shop"):
		habit_log["restock"] += 1
