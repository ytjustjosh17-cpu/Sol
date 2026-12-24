extends SceneTree
## Casino fairness: every game and every bet must pay back less than it takes
## (the house always has a small edge), and no slot spin may pay more than
## 500 times the bet. Fixed seeds, so the numbers repeat exactly.
## Usage: $G --headless --path . -s res://tests/casino_test.gd [-- slot_spins bj_hands]

var fails := 0


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	create_timer(360.0).timeout.connect(func():   # 1.11.x: Neon Reef tumbles take longer
		print("FAIL  casino test took too long")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var t0 := Time.get_ticks_msec()
	var spins := 300000
	var bj_hands := 300000
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		spins = int(args[0])
	if args.size() > 1:
		bj_hands = int(args[1])
	_slots(spins)
	print("  (slots %.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	_lobby_returns()
	_clusters()
	_tumbles()
	_sticky()
	_roulette()
	_sicbo()
	_tower()
	_jackpot()
	_celebrations()
	var t1 := Time.get_ticks_msec()
	_blackjack(bj_hands)
	print("  (blackjack %.1f s)" % ((Time.get_ticks_msec() - t1) / 1000.0))
	print("Casino test took %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("Failures: %d" % fails)
	quit(1 if fails > 0 else 0)


func _lobby_returns() -> void:
	## The Data.CASINO_RETURN figures match the maths (kept for the tests; never shown to players).
	for th in SlotMath.THEMES.keys():
		var exact := float(SlotMath.new(th, 1).theoretical()["rtp"]) * 100.0
		var shown := float(Data.CASINO_RETURN.get(th, -1.0))
		_ok(absf(shown - exact) < 0.05, "lobby shows %s pays back %.1f%%, maths says %.2f%%" % [th, shown, exact])
	var lo := 1e9
	for risk in PlinkoMath.TABLES.keys():
		lo = minf(lo, PlinkoMath.rtp(String(risk)) * 100.0)
	_ok(absf(float(Data.CASINO_RETURN["plinko"]) - floorf(lo)) < 0.01, "lobby Plinko figure is its lowest return, rounded down (%.2f%%)" % lo)
	_ok(absf(float(Data.CASINO_RETURN["roulette"]) - 3600.0 / 37.0) < 0.05, "lobby roulette figure is 36/37")


func _clusters() -> void:
	## Neon Reef (1.11.x): an 8 x 6 grid, cluster pays. Hand-made grids check
	## the rule: 5 touching pay, 4 don't, diagonals don't join, a wild joins.
	var m := SlotMath.new("neon", 3)
	_ok(m.cluster and m.reels == 8 and m.rows == 6, "Neon Reef is an 8 x 6 cluster machine")
	var lemon := SlotMath.SYMBOLS.find("lemon")
	var bell := SlotMath.SYMBOLS.find("bell")
	var cells := PackedInt32Array()
	cells.resize(48)
	# A chessboard of sun and crown never makes a group.
	for i in 48:
		cells[i] = SlotMath.SYMBOLS.find("sun") if ((i / 6) + (i % 6)) % 2 == 0 else SlotMath.SYMBOLS.find("crown")
	_ok(m.find_clusters(cells).is_empty(), "no group on a chessboard (diagonals don't join)")
	var base := cells.duplicate()
	for c in [0, 1, 2, 3]:   # 4 lemons down reel 1
		cells[c] = lemon
	_ok(m.find_clusters(cells).is_empty(), "4 touching don't pay")
	cells[6] = lemon          # a 5th beside the first (reel 2, top)
	var w := m.find_clusters(cells)
	_ok(w.size() == 1 and int(w[0]["count"]) == 5 and String(w[0]["symbol"]) == "lemon", "5 touching pay as one group (%s)" % str(w))
	cells = base.duplicate()
	for c in [0, 1, 2, 3]:
		cells[c] = bell
	cells[4] = SlotMath.WILD
	w = m.find_clusters(cells)
	_ok(w.size() == 1 and int(w[0]["count"]) == 5 and String(w[0]["symbol"]) == "bell", "a wild joins a group of 4 to make 5")
	_ok(is_equal_approx(m.cluster_pay("lemon", 5), float(SlotMath.THEMES["neon"]["cluster"]["lemon"])) and m.cluster_pay("lemon", 4) == 0.0 and m.cluster_pay("lemon", 30) == m.cluster_pay("lemon", 15), "cluster pays: 5 is the base, under 5 nothing, 15 and up the top")
	# A spin's wins add up to what it pays (before the cap).
	var ok := true
	for i in 3000:
		var r: Dictionary = m.spin(1.0)
		var sum := float(r["scatter_pay"])
		for wn in r["wins"]:
			sum += float(wn["pay"])
		if not bool(r["capped"]) and absf(sum - float(r["total"])) > 1e-6:
			ok = false
		if (r["grid"] as Array).size() != 8 or (r["grid"][0] as Array).size() != 6:
			ok = false
	_ok(ok, "every Neon Reef spin is 8 x 6 and its groups add up to its pay")


func _tumbles() -> void:
	## Neon Reef (1.11.x): winning groups tumble away and the meter rises
	## METER_STEP a win; a paid spin starts at x1, free spins keep it.
	var m := SlotMath.new("neon", 21)
	_ok(m.tumble and not m.sticky, "Neon Reef tumbles with a meter")
	var ok_sum := true
	var ok_meter := true
	var ok_scat := true
	var multi := 0
	for i in 20000:
		var r: Dictionary = m.spin(1.0)
		var steps: Array = r["steps"]
		if float(r["meter_from"]) != 1.0:
			ok_meter = false
		var sum := float(r["scatter_pay"])
		for wn in r["wins"]:
			sum += float(wn["pay"])
			var want := minf(1.0 + SlotMath.METER_STEP * int(wn["step"]), SlotMath.METER_MAX)
			if not is_equal_approx(float(wn["x"]), want):
				ok_meter = false
		if not bool(r["capped"]) and absf(sum - float(r["total"])) > 1e-6:
			ok_sum = false
		if steps.size() > 1:
			multi += 1
		if not is_equal_approx(float(r["meter"]), minf(1.0 + SlotMath.METER_STEP * steps.size(), SlotMath.METER_MAX)):
			ok_meter = false
		# Scatters count where the spin lands; tumbles never drop one in.
		var n_land := 0
		for c in (r["landing"] as PackedInt32Array):
			if c == SlotMath.SCATTER:
				n_land += 1
		var n_end := 0
		for col in r["grid"]:
			for sym in col:
				if String(sym) == "scatter":
					n_end += 1
		if n_land != int(r["scatter"]) or n_end != n_land:
			ok_scat = false
	_ok(ok_sum, "every Neon Reef spin's tumble wins add up to its pay")
	_ok(ok_meter, "the meter starts at x1 on a paid spin and rises %.1f a tumble win" % SlotMath.METER_STEP)
	_ok(ok_scat, "scatters count where the reels land; tumbles never drop one in")
	_ok(multi > 0, "some spins tumble more than once (%d in 20,000)" % multi)
	# Free spins: the meter carries from spin to spin, and survives a save.
	m.free_begin()
	var carry := true
	var last := 1.0
	var top := 1.0
	for i in 400:
		var r: Dictionary = m.spin(1.0, true)
		if not is_equal_approx(float(r["meter_from"]), last):
			carry = false
		last = float(r["meter"])
		top = maxf(top, last)
	_ok(carry and top > 1.0 and top <= SlotMath.METER_MAX, "free spins keep the meter (reached x%.1f, never past x%d)" % [top, int(SlotMath.METER_MAX)])
	var saved: Dictionary = JSON.parse_string(JSON.stringify(m.free_state()))
	var m2 := SlotMath.new("neon", 22)
	m2.set_free_state(saved)
	_ok(is_equal_approx(float(m2.fs["meter"]), last), "the meter comes back from a save (x%.1f)" % last)
	m.free_begin()
	_ok(float(m.fs["meter"]) == 1.0, "a new feature starts the meter at x1")


func _sticky() -> void:
	## Iron Vault (1.11.x): in free spins wilds stick with x2, x3 or x5, and a
	## line win is times the sum of the multipliers on the wilds it uses.
	var m := SlotMath.new("vault", 31)
	_ok(m.sticky and not m.tumble, "Iron Vault has sticky wilds")
	var ok_stay := true
	var ok_x := true
	var ok_line := true
	var seen := 0
	for f in 300:
		m.free_begin()
		var held := {}
		for i in 10:
			var r: Dictionary = m.spin(1.0, true)
			var st: Dictionary = r["sticky"]
			for c in held:
				if not st.has(c) or int(st[c]) != int(held[c]) or String(r["grid"][int(c) / 3][int(c) % 3]) != "wild":
					ok_stay = false
			for c in st:
				if not SlotMath.STICKY_X.has(int(st[c])):
					ok_x = false
			for wn in r["wins"]:
				var line: Array = SlotMath.PAYLINES[int(wn["line"])]
				var sum := 0
				for k in int(wn["count"]):
					var cc := k * 3 + int(line[k])
					if String(r["grid"][k][int(line[k])]) == "wild":
						sum += int(st.get(cc, 0))
				if not is_equal_approx(float(wn["x"]), float(maxi(sum, 1))):
					ok_line = false
			held = st.duplicate()
			seen += st.size()
	_ok(ok_stay, "a sticky wild stays put with its multiplier for the rest of the feature")
	_ok(ok_x and seen > 0, "every sticky wild carries x2, x3 or x5 (%d seen)" % seen)
	_ok(ok_line, "a line pays times the sum of the multipliers on its wilds")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(m.free_state()))
	var m2 := SlotMath.new("vault", 32)
	m2.set_free_state(saved)
	_ok(m2.fs["sticky"].size() == m.fs["sticky"].size(), "sticky wilds come back from a save (%d)" % m.fs["sticky"].size())
	# Paid spins: no sticky wilds, no multipliers.
	var plain := true
	for i in 5000:
		var r: Dictionary = m.spin(1.0)
		if r.has("sticky"):
			plain = false
		for wn in r["wins"]:
			if float(wn.get("x", 1.0)) != 1.0:
				plain = false
	_ok(plain, "paid spins on Iron Vault have no sticky wilds or multipliers")


func _jackpot() -> void:
	## The jackpot's chance and size (its effect on the return is measured
	## in smoke_test with the real pot).
	var hits := 1.0 / Data.JP_CHANCE
	_ok(hits >= 5000.0 and hits <= 20000.0, "jackpot: 1 in %d bets (5,000 to 20,000)" % int(hits))
	_ok(Data.JP_SEED_H >= 12.0 and Data.JP_CAP_H <= 72.0, "jackpot: starts at %d h of income, stops at %d h" % [int(Data.JP_SEED_H), int(Data.JP_CAP_H)])


func _session(m: SlotMath, bet: float, fresh := true, spins := SlotMath.FREE_SPINS) -> float:
	## Plays a full free-spin round (10 spins, more if scatters come again).
	## fresh: a bought feature starts its own meter / sticky wilds (a won one
	## was started by the spin that won it).
	if fresh:
		m.free_begin()
	var left := spins
	var won := 0.0
	var guard := 0
	while left > 0 and guard < 2000:
		var r: Dictionary = m.spin(bet, true)
		won += float(r["total"])
		left += int(r["free_spins_awarded"]) - 1
		guard += 1
	return won


func _slots(spins: int) -> void:
	var bet := 1.0
	var spread := {}   # how far a round (a paid spin and the free spins it wins) strays from its average, in bets
	for th in SlotMath.THEMES.keys():
		var m := SlotMath.new(th, 1234)
		var sq := 0.0
		var big := 0
		var tb := m.total_bet(bet)
		var paid := 0.0
		var staked := 0.0
		var triggers := 0
		var biggest := 0.0
		var hits := 0
		var over_cap := false
		for i in range(spins):
			staked += tb
			var r: Dictionary = m.spin(bet)
			var won := float(r["total"])
			if won > 0.0:
				hits += 1
			if won > tb * SlotMath.MAX_WIN_X + 1e-6:
				over_cap = true
			biggest = maxf(biggest, won / tb)
			var round_x := won / tb
			if int(r["free_spins_awarded"]) > 0:
				triggers += 1
				var fs := _session(m, bet, false)
				biggest = maxf(biggest, fs / tb)
				paid += fs
				round_x += fs / tb
			paid += won
			sq += round_x * round_x
			big += int(round_x >= 50.0)
		var rtp := paid / staked
		spread[th] = sqrt(maxf(0.0, sq / spins - rtp * rtp))
		print("  %-16s spread %.2f bets, a round of 50x or more 1 in %d" % [th, spread[th], int(spins / maxi(1, big))])
		var ex: Dictionary = m.theoretical()
		print("  %-16s exact RTP %.2f%%, played %.2f%%  hit rate %.1f%%  free spins 1 in %d  biggest %.0fx" % [
			SlotMath.THEMES[th]["name"], float(ex["rtp"]) * 100.0, rtp * 100.0, 100.0 * hits / spins, int(spins / maxi(1, triggers)), biggest])
		_ok(float(ex["rtp"]) > 0.94 and float(ex["rtp"]) < 0.965, "%s exact return is 94 to 96.5%% (%.2f%%)" % [th, float(ex["rtp"]) * 100.0])
		# 1.9.x: a buy returns about 98% exactly (it is outside the jackpot, so
		# that is what it pays), never 100%: the house keeps an edge.
		_ok(float(ex["bonus_rtp"]) > 0.97 and float(ex["bonus_rtp"]) < 0.99, "%s bonus buy exact return about 98%% (97 to 99%%: %.2f%%)" % [th, float(ex["bonus_rtp"]) * 100.0])
		_ok(rtp > 0.92 and rtp < 0.98, "%s played return agrees: 92 to 98%% (%.2f%%)" % [th, rtp * 100.0])
		_ok(not over_cap, "%s: no spin pays over %dx the bet" % [th, int(SlotMath.MAX_WIN_X)])
		# Bonus buy: pay the price, play the free spins.
		var bm := SlotMath.new(th, 777)
		# The meter kept through Neon Reef's features swings them far more: more buys.
		var buys := maxi(2000, spins / 75) * (4 if m.tumble else 1)
		var cost := 0.0
		var back := 0.0
		var pr := RandomNumberGenerator.new()
		pr.seed = 5
		for i in range(buys):
			# 1.11.x: 10, 15 or 20 spins, picked as Game.bonus_buy_pick does.
			var u := pr.randf()
			var pick := 0 if u < float(Data.BUY_SPIN_ODDS[0]) else (1 if u < float(Data.BUY_SPIN_ODDS[0]) + float(Data.BUY_SPIN_ODDS[1]) else 2)
			cost += bm.bonus_buy_cost(bet)
			back += _session(bm, bet, true, int(SlotMath.BUY_SPINS[pick]))
		var brtp := back / cost
		print("  %-16s bonus buy (%.1fx) RTP %.2f%%" % [SlotMath.THEMES[th]["name"], bm.bonus_buy_cost_mult(), brtp * 100.0])
		_ok(brtp < 1.0 and brtp > 0.9, "%s bonus buy played pays back under 100%% (%.2f%%)" % [th, brtp * 100.0])
	# 1.11.x: a buy's reels land 3, 4 or 5 scatters (10, 15, 20 spins) and
	# nothing that pays, so nothing is shown that isn't paid.
	for th in SlotMath.THEMES.keys():
		var tm := SlotMath.new(th, 3)
		var t_ok := SlotMath.BUY_SPINS.size() == Data.BUY_SPIN_ODDS.size()
		for i in 300:
			var want := 3 + i % 3
			var tr: Dictionary = tm.trigger_result(0.05, want)
			var cells := PackedInt32Array()
			var sc := 0
			for c in tm.reels:
				for row in tm.rows:
					var sid := SlotMath.SYMBOLS.find(String(tr["grid"][c][row]))
					cells.append(sid)
					sc += 1 if sid == SlotMath.SCATTER else 0
			t_ok = t_ok and sc == want and float(tr["total"]) == 0.0
			if tm.cluster:
				t_ok = t_ok and tm.find_clusters(cells).is_empty()
			else:
				for li in SlotMath.LINES:
					var lc := PackedInt32Array()
					for k in SlotMath.REELS:
						lc.append(cells[k * SlotMath.ROWS + int(SlotMath.PAYLINES[li][k])])
					t_ok = t_ok and tm._pay_cells(lc) == 0.0
		_ok(t_ok, "%s: a bought trigger lands 3 to 5 scatters and nothing that pays" % th)
		# The buy plays for the jackpot (BALANCE.md): its return with the
		# pot's share, at the seed and at the cap. The owner accepts a buy
		# going a little over 100% near the cap (so does a 99% game).
		var ex2: Dictionary = tm.theoretical()
		var at_seed := float(ex2["bonus_rtp"]) * (1.0 - Data.JP_TRIM) + Data.JP_CHANCE * Data.JP_SEED_H / Data.CASINO_MAX_BET_H
		var at_cap := float(ex2["bonus_rtp"]) * (1.0 - Data.JP_TRIM) + Data.JP_CHANCE * Data.JP_CAP_H / Data.CASINO_MAX_BET_H
		print("  %-16s bonus buy %.1fx: %.2f%% before the jackpot, %.2f%% at the seed, %.2f%% at the cap" % [SlotMath.THEMES[th]["name"], tm.bonus_buy_cost_mult(), float(ex2["bonus_rtp"]) * 100.0, at_seed * 100.0, at_cap * 100.0])
		_ok(at_seed < 0.99 and at_cap < 1.05, "%s: a buy with the jackpot pays %.2f%% at the seed (under 99%%), %.2f%% at the cap (under 105%%)" % [th, at_seed * 100.0, at_cap * 100.0])
	# A capped spin really is capped. Forced, never left to luck (50,000 spins
	# could pass without one): a sticky machine full of wilds, and a cluster
	# machine with its meter far past any real one.
	var cm := SlotMath.new("vault", 5)
	var wild := {}
	for ci in SlotMath.REELS * SlotMath.ROWS:
		wild[ci] = 1000
	cm.fs = {"sticky": wild}
	var cr: Dictionary = cm.spin(1.0, true)
	_ok(bool(cr["capped"]) and is_equal_approx(float(cr["total"]), float(cr["total_bet"]) * SlotMath.MAX_WIN_X), "a capped spin pays exactly the cap (%s for a bet of %s)" % [cr["total"], cr["total_bet"]])
	var rm := SlotMath.new("neon", 5)
	var rr := {"wins": []}
	for i in 200:
		rm.fs = {"meter": 1.0e6}
		rr = rm.spin(1.0, true)
		if not (rr["wins"] as Array).is_empty():
			break
	_ok(not (rr["wins"] as Array).is_empty() and bool(rr["capped"]) and is_equal_approx(float(rr["total"]), float(rr["total_bet"]) * SlotMath.MAX_WIN_X), "a capped cluster spin pays exactly the cap")
	# The swing labels (Low, Medium, High) follow the measured spread.
	var words := ["Low", "Medium", "High"]
	var by_spread: Array = spread.keys()
	by_spread.sort_custom(func(a, b): return spread[a] < spread[b])
	var order: Array = by_spread.map(func(th): return String(SlotMath.THEMES[th]["volatility"]))
	_ok(order == words, "swing labels follow the measured spread (%s: %s)" % [str(by_spread), str(order)])
	for th in SlotMath.THEMES.keys():
		_ok(String(SlotMath.THEMES[th]["swings"]).begins_with(String(SlotMath.THEMES[th]["volatility"]) + " swings: "), "%s: its rules line names the same swings" % th)


func _roulette() -> void:
	var checks := [["straight", 17], ["straight", 0], ["split", [17, 20]], ["split", [0, 2]],
		["street", 13], ["corner", [14, 15, 17, 18]], ["six", 25], ["dozen", 1], ["dozen", 3],
		["column", 2], ["red", null], ["black", null], ["odd", null], ["even", null], ["low", null], ["high", null]]
	var all_ok := true
	for c in checks:
		var ret := 0.0
		for n in range(37):
			ret += RouletteMath.payout(c[0], c[1], n)
		ret /= 37.0
		if not is_equal_approx(ret, 36.0 / 37.0):
			all_ok = false
			print("  roulette %s %s returns %.4f" % [c[0], str(c[1]), ret])
	_ok(all_ok, "every roulette bet returns exactly 36/37 (97.30%%) over all 37 numbers")
	_ok(not RouletteMath.valid("split", [3, 4]) and not RouletteMath.valid("corner", [3, 4, 6, 7]) and RouletteMath.valid("split", [3, 6]), "bets that aren't next to each other are refused")
	_ok(RouletteMath.payout("red", null, 0) == 0.0 and RouletteMath.payout("even", null, 0) == 0.0, "zero loses outside bets")
	var w := RouletteMath.WHEEL.duplicate()
	w.sort()
	var full := true
	for n in range(37):
		full = full and w[n] == n
	_ok(full and RouletteMath.RED.size() == 18, "the wheel has each number once and 18 reds")
	var rm := RouletteMath.new(9)
	var bad := false
	for i in range(20000):
		var n := rm.spin()
		bad = bad or n < 0 or n > 36
	_ok(not bad, "spins land on 0 to 36")
	_ok(is_equal_approx(RouletteMath.settle([{"type": "straight", "arg": 7, "amount": 10.0}, {"type": "red", "arg": null, "amount": 5.0}], 7), 370.0), "settle adds up several bets")


func _sicbo() -> void:
	## Sic Bo: every one of the 48 bets, over all 216 rolls, gives back exactly
	## 210 (97.22%) or 208 (96.30%) for each 216 staked (whole numbers, so the
	## edge is exact), and wins as often as the pay table says.
	var bets := SicBoMath.all_bets()
	_ok(bets.size() == 48, "sic bo has 48 bets (%d)" % bets.size())
	var all_ok := true
	var lo := 1e9
	var hi := 0.0
	for b in bets:
		var n := SicBoMath.back_per_216(String(b[0]), b[1])
		lo = minf(lo, n)
		hi = maxf(hi, n)
		print("  sic bo %-10s %-6s wins %3d of 216, pays %3d to 1, returns %.2f%%" % [b[0], str(b[1]) if b[1] != null else "", SicBoMath.ways(String(b[0]), b[1]), SicBoMath.pays(String(b[0]), b[1]), n / 2.16])
		if n != 210 and n != 208:
			all_ok = false
	_ok(all_ok, "every sic bo bet returns exactly 210 or 208 of 216 (97.22%% or 96.30%%), lowest %d, highest %d" % [int(lo), int(hi)])
	var want := {"small": 105, "big": 105, "odd": 105, "even": 105, "pair:1-6": 30, "double:3": 16, "any_triple": 6, "triple:6": 1,
		"total:4": 3, "total:17": 3, "total:5": 6, "total:6": 10, "total:7": 15, "total:8": 21, "total:13": 21, "single:2": 91}
	var ways_ok := true
	for k in want.keys():
		var p := SicBoMath.parse(String(k))
		if SicBoMath.ways(String(p[0]), p[1]) != int(want[k]):
			ways_ok = false
			print("  sic bo %s wins %d ways, the table says %d" % [k, SicBoMath.ways(String(p[0]), p[1]), int(want[k])])
	_ok(ways_ok, "sic bo bets win as often as the pay table says")
	var trip_loses := true
	for f in range(1, 7):
		for kind in ["small", "big", "odd", "even"]:
			trip_loses = trip_loses and SicBoMath.payout(kind, null, [f, f, f]) == 0.0
	_ok(trip_loses, "a triple loses small, big, odd and even")
	_ok(SicBoMath.payout("single", 4, [4, 1, 2]) == 2.0 and SicBoMath.payout("single", 4, [4, 4, 2]) == 3.0 and SicBoMath.payout("single", 4, [4, 4, 4]) == 13.0, "a single number pays 1, 2 or 12 to 1 for one, two or three dice")
	_ok(not SicBoMath.valid("total", 9) and not SicBoMath.valid("total", 12) and not SicBoMath.valid("pair", [3, 3]) and not SicBoMath.valid("pair", [5, 2]) and not SicBoMath.valid("single", 7), "sic bo refuses totals 9 to 12, a pair of one face and faces past 6")
	var keys_ok := true
	for b in bets:
		var p := SicBoMath.parse(SicBoMath.key(String(b[0]), b[1]))
		keys_ok = keys_ok and String(p[0]) == String(b[0]) and str(p[1]) == str(b[1])
	_ok(keys_ok, "sic bo bet keys read back as the same bet")
	_ok(is_equal_approx(SicBoMath.settle([{"type": "total", "arg": 7, "amount": 10.0}, {"type": "small", "arg": null, "amount": 5.0}, {"type": "big", "arg": null, "amount": 5.0}], [1, 2, 4]), 150.0), "sic bo settle adds up several bets")
	# Seeded play: the same seed throws the same dice, every die is 1 to 6,
	# and a long session of small, a total and a pair agrees with the exact sums.
	var a := SicBoMath.new(77)
	var b2 := SicBoMath.new(77)
	var same := true
	var bad := false
	var staked := 0.0
	var back := 0.0
	var faces := [0, 0, 0, 0, 0, 0]
	var play := [{"type": "small", "arg": null, "amount": 1.0}, {"type": "total", "arg": 7, "amount": 1.0}, {"type": "pair", "arg": [2, 5], "amount": 1.0}]
	for i in range(200000):
		var d := a.roll()
		same = same and d == b2.roll()
		for x in d:
			bad = bad or int(x) < 1 or int(x) > 6
			if int(x) >= 1 and int(x) <= 6:
				faces[int(x) - 1] += 1
		staked += 3.0
		back += SicBoMath.settle(play, d)
	var flat := true
	for c in faces:
		flat = flat and absf(float(c) / 600000.0 - 1.0 / 6.0) < 0.005
	_ok(same and not bad and flat, "sic bo: a seed throws the same dice, each 1 to 6, each face about a sixth")
	var played := back / staked
	print("  Sic Bo           played %.2f%% over 200,000 rolls (exact 97.22%%)" % (played * 100.0))
	_ok(played > 0.95 and played < 0.995, "sic bo played return agrees: 95 to 99.5%% (%.2f%%)" % (played * 100.0))
	if Data.CASINO_RETURN.has("sicbo"):
		_ok(absf(float(Data.CASINO_RETURN.get("sicbo", 0.0)) - SicBoMath.best_rtp() * 100.0) < 0.05, "lobby sic bo figure is its best bet's return (%.2f%%)" % (SicBoMath.best_rtp() * 100.0))


func _blackjack(n_hands: int) -> void:
	var bj := BlackjackMath.new(4242)
	var staked := 0.0
	var back := 0.0
	var fresh := true
	var serial := bj.shoe_serial
	for i in range(n_hands):
		bj.deal(1.0)
		if bj.shoe_serial != serial + 1 or bj.cards_left() != BlackjackMath.DECKS * 52 - 4:
			fresh = false
		serial = bj.shoe_serial
		var guard := 0
		while not bj.is_over() and guard < 30:
			guard += 1
			var h: Dictionary = bj.current_hand()
			var move := BlackjackMath.basic_strategy(h["cards"], bj.dealer_up(), bj.can_double(), bj.can_split())
			match move:
				"split":
					bj.split()
				"double":
					bj.double()
				"stand":
					bj.stand()
				_:
					bj.hit()
		var r: Dictionary = bj.result()
		staked += float(r["staked_total"])
		back += float(r["payout_total"])
	var rtp := back / staked
	print("  Blackjack        RTP %.2f%% over %d hands (basic strategy)" % [rtp * 100.0, n_hands])
	_ok(rtp > 0.98 and rtp < 1.0, "blackjack with perfect play pays back 98 to 100%% (%.2f%%)" % (rtp * 100.0))
	_ok(fresh, "every hand starts from a fresh, full shoe (counting cards can't work)")
	# Rules spot checks.
	var v := BlackjackMath.hand_value([{"rank": "A", "suit": "hearts"}, {"rank": "6", "suit": "clubs"}])
	_ok(int(v["total"]) == 17 and bool(v["soft"]), "A+6 is soft 17")
	v = BlackjackMath.hand_value([{"rank": "A", "suit": "hearts"}, {"rank": "A", "suit": "clubs"}, {"rank": "K", "suit": "clubs"}])
	_ok(int(v["total"]) == 12 and not bool(v["soft"]), "A+A+K is hard 12")
	# A natural pays 3 to 2; a split 21 pays even money.
	var t := BlackjackMath.new(1)
	t.dealer = [{"rank": "9", "suit": "hearts"}, {"rank": "7", "suit": "clubs"}]
	t.hands = [{"cards": [{"rank": "A", "suit": "hearts"}, {"rank": "K", "suit": "clubs"}], "bet": 10.0, "done": true, "doubled": false, "split_aces": false, "bust": false, "from_split": false}]
	t.phase = "done"
	_ok(is_equal_approx(float(t.result()["payout_total"]), 25.0), "blackjack pays 3 to 2")
	t.hands[0]["from_split"] = true
	_ok(is_equal_approx(float(t.result()["payout_total"]), 20.0), "21 after a split pays even money")
	# The hint follows the textbook for this table (dealer stands on soft 17).
	var say := func(a: String, b: String, up: String) -> String:
		return BlackjackMath.basic_strategy([{"rank": a, "suit": "hearts"}, {"rank": b, "suit": "clubs"}], {"rank": up, "suit": "spades"})
	_ok(say.call("A", "7", "2") == "stand" and say.call("A", "8", "6") == "stand" and say.call("6", "5", "A") == "hit",
		"hint: stand on soft 18 against 2 and soft 19 against 6, hit 11 against an ace")
	_ok(say.call("A", "7", "3") == "double" and say.call("6", "5", "10") == "double", "hint: still doubles soft 18 against 3 and 11 against 10")


func _tower() -> void:
	## Tower: every cash-out point pays back 95 to 97%, the top prize never
	## passes the smallest win cap over the biggest bet (so the cap never cuts
	## a ladder short), and laid-out towers are fair (bad boxes spread evenly).
	var cap_x := Data.CASINO_MIN_WIN_CAP / Data.CASINO_MIN_BET_CAP
	for m in TowerMath.ORDER:
		var d := TowerMath.mode(m)
		var p := float(int(d["boxes"]) - int(d["bad"])) / float(d["boxes"])
		var worst := 1.0
		var best := 0.0
		for k in range(1, int(d["rows"]) + 1):
			var rtp := pow(p, k) * TowerMath.mult(m, k)
			worst = minf(worst, rtp)
			best = maxf(best, rtp)
		_ok(worst >= 0.95 and best <= 0.9701, "tower %s: every cash-out pays back 95-97%% (%.4f to %.4f)" % [m, worst, best])
		_ok(TowerMath.mult(m, int(d["rows"])) <= cap_x, "tower %s: top prize x%.1f stays under the x%.0f cap" % [m, TowerMath.mult(m, int(d["rows"])), cap_x])
		# Simulated climbs that cash out after one or two rows (low variance).
		var tm := TowerMath.new(7)
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var staked := 0.0
		var paid := 0.0
		var bad_at := {}
		var runs := 120000
		for i in runs:
			var lay := tm.roll_layout(m)
			for b in (lay[0] as Array):
				bad_at[b] = int(bad_at.get(b, 0)) + 1
			var target := 1 + (i % 2)
			var step := 0
			staked += 1.0
			while step < target:
				if not TowerMath.is_safe(lay, step, rng.randi_range(0, int(d["boxes"]) - 1)):
					step = -1
					break
				step += 1
			if step > 0:
				paid += TowerMath.mult(m, step)
		var rtp_sim := paid / staked
		_ok(rtp_sim > 0.94 and rtp_sim < 0.99, "tower %s: simulated climbs pay back %.3f" % [m, rtp_sim])
		var even := true
		for b in int(d["boxes"]):
			var share := float(bad_at.get(b, 0)) / float(runs * int(d["bad"]))
			if absf(share - 1.0 / float(d["boxes"])) > 0.01:
				even = false
		_ok(even, "tower %s: bad boxes are spread evenly" % m)
	var a := TowerMath.new(3).roll_layout("hard")
	var b2 := TowerMath.new(3).roll_layout("hard")
	_ok(a == b2 and a.size() == 4 and (a[0] as Array).size() == 2, "tower: a seeded layout is fixed (a restore can't re-roll it)")


func _celebrations() -> void:
	## Never celebrate a return at or below the stake (a bought feature paying
	## back 15x the base bet on a 100x price is a loss, not a "BIG WIN").
	# Loaded at run time: casino_game.gd uses the Kit autoload, which a
	# -s script can't name when it is compiled.
	var cg: GDScript = load("res://scripts/casino_game.gd")
	var ok := cg != null
	ok = ok and not cg.is_real_win(100.0, 100.0)
	ok = ok and not cg.is_real_win(50.0, 100.0)
	ok = ok and cg.is_real_win(100.5, 100.0)
	var bet := 1.0
	var buy := ForgeMath.BUY_X * bet
	ok = ok and not cg.big_tier(15.0 * bet, buy, bet, 15.0)    # 15x the bet on a 100x price
	ok = ok and not cg.big_tier(buy, buy, bet, 15.0)           # broke even
	ok = ok and cg.big_tier(buy * 1.5, buy, bet, 15.0)         # a real big win
	ok = ok and cg.big_tier(20.0 * bet, bet, bet, 15.0)        # a normal spin's big win
	print(("PASS" if ok else "FAIL") + "  celebrations only when a round returns more than it cost")
	if not ok:
		fails += 1
