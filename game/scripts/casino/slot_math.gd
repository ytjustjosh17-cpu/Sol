class_name SlotMath
extends RefCounted
## The maths of one slot machine, no pictures: 5 reels of 3 rows, 20 fixed
## paylines, weighted reel strips, a wild and a scatter. 3 or more scatters
## anywhere give 10 free spins (they can trigger again), and free spins pay
## double. Every result is worked out here before anything moves on screen.
##
## Three made-up machines with different swings (volatility). Their return
## to player was worked out exactly from the strips and checked by
## tests/casino_test.gd:
##   classic  "Red Sun Classic"  low swings     95.8%
##   neon     "Neon Reef"        medium swings  95.5%
##   vault    "Iron Vault"       high swings    95.7%
##
## Neon Reef (1.11.x) is a bigger machine: 8 reels of 6 rows with cluster
## pays instead of lines. Each cell is drawn on its own (weights below), and
## 5 or more of one symbol touching side by side pay (the wild joins any
## group). Winning groups tumble away and a meter grows with each tumble win
## (see METER_STEP); in free spins the meter is kept for the whole feature.
## Its return can't be summed exactly like a line game: it was measured
## (cluster pays scaled so it stays 95.52%, as before the tumbles) and the
## free spin chance worked out exactly; casino_test plays it.
##
## Iron Vault (1.11.x): free spins have sticky multiplier wilds instead of a
## flat x2, tuned so a feature is worth what it was (measured, see "sticky").

const SYMBOLS := ["sun", "crown", "bar", "seven", "bell", "cherry", "lemon", "wild", "scatter"]
const WILD := 7
const SCATTER := 8
const LINES := 20
const ROWS := 3
const REELS := 5
const FREE_SPINS := 10        # given by 3 or more scatters
## A bonus buy's spins (1.11.x): usually the first, sometimes more
## (Data.BUY_SPIN_ODDS, decided at the buy); 3, 4 or 5 scatters land to match.
const BUY_SPINS := [10, 15, 20]
const FREE_MULT := 2.0        # free spins pay double
const MAX_WIN_X := 500.0      # no single spin pays more than 500 x the total bet
const CLUSTER_MIN := 5        # a cluster machine pays groups of this many or more
## A cluster's pay grows with its size: index 0 is 5 cells, the last 15 or more.
const CLUSTER_GROW := [1.0, 1.5, 2.2, 3.0, 4.0, 5.5, 7.5, 10.0, 15.0, 25.0, 50.0]
## Tumbles (a machine with "tumble": true, Neon Reef since 1.11.x): winning
## groups vanish, the cells above fall and new ones drop in (never a
## scatter), and it repeats while groups form. Every tumble win fills the
## meter: the next win in the same spin pays METER_STEP more (x1, x1.5, x2 ...),
## up to METER_MAX. A paid spin starts at x1; in free spins the meter is kept
## for the whole feature.
const METER_STEP := 0.5
const METER_MAX := 20.0
## Sticky multiplier wilds (a machine with "sticky", Iron Vault since
## 1.11.x): in free spins each wild that lands carries one of STICKY_X and
## stays where it landed for the rest of the feature. A line win is times the
## sum of the multipliers on the wilds it uses (free spins pay no flat x2 then).
const STICKY_X := [2, 3, 5]

## Paylines: the row (0 top, 1 middle, 2 bottom) on each of the 5 reels.
const PAYLINES := [
	[1, 1, 1, 1, 1], [0, 0, 0, 0, 0], [2, 2, 2, 2, 2], [0, 1, 2, 1, 0],
	[2, 1, 0, 1, 2], [0, 0, 1, 2, 2], [2, 2, 1, 0, 0], [1, 0, 0, 0, 1],
	[1, 2, 2, 2, 1], [1, 0, 1, 2, 1], [1, 2, 1, 0, 1], [0, 1, 1, 1, 0],
	[2, 1, 1, 1, 2], [0, 1, 0, 1, 0], [2, 1, 2, 1, 2], [1, 1, 0, 1, 1],
	[1, 1, 2, 1, 1], [0, 0, 2, 0, 0], [2, 2, 0, 2, 2], [0, 2, 2, 2, 0],
]

## Per machine: name, a short line, how many of each symbol sit on each reel
## (in SYMBOLS order), what 3, 4 and 5 in a row pay (times the line bet),
## what 3, 4 and 5 scatters pay (times the total bet) and the bonus buy
## price (times the total bet). 1.11.x: a buy gives 10, 15 or 20 spins
## (BUY_SPINS), so the prices went up to keep each buy's return about 98%
## (theoretical()["bonus_rtp"]); the buy also plays for the jackpot like a
## spin of its price and its wins pay the jackpot share (BALANCE.md).
const THEMES := {
	"classic": {
		"name": "Red Sun Classic", "volatility": "Low",
		"swings": "Low swings: of the three machines, wins of 50× your bet are rarest here.",
		"blurb": "Lots of small wins. Steady.",
		"reels": [
			[2, 3, 4, 5, 7, 10, 12, 2, 2], [2, 3, 4, 5, 7, 10, 12, 2, 2], [2, 3, 4, 5, 7, 10, 12, 2, 2],
			[2, 3, 4, 5, 7, 10, 12, 2, 2], [2, 3, 4, 5, 7, 10, 12, 2, 2],
		],
		"pay": {
			"sun": [40, 150, 600], "wild": [40, 150, 600], "crown": [25, 80, 300], "bar": [15, 50, 150],
			"seven": [12, 40, 120], "bell": [11, 32, 100], "cherry": [5, 16, 45], "lemon": [3, 10, 30],
		},
		"scatter_pay": [2, 10, 50],
		"bonus_buy": 18.8,
	},
	"neon": {
		"name": "Neon Reef", "volatility": "High",
		"swings": "High swings: the most wins of 50× your bet, but the fewest spins that pay.",
		"blurb": "A big 8 x 6 reef. Clusters of 5 or more pay.",
		# 8 reels of 6 rows, cluster pays (1.11.x; was 5 x 3 with 20 lines).
		"grid": [8, 6],
		# Each cell's chance, in SYMBOLS order (sun ... lemon, wild, scatter).
		"weights": [4.0, 5.0, 6.0, 7.0, 9.0, 10.0, 9.6, 1.0, 0.64],
		# A cluster of 5, times the total bet; bigger ones times CLUSTER_GROW.
		# The wild alone pays as the sun.
		"cluster": {
			"sun": 2.6722, "wild": 2.6722, "crown": 1.4037, "bar": 0.8628, "seven": 0.6632,
			"bell": 0.4379, "cherry": 0.2737, "lemon": 0.1597,
		},
		"scatter_pay": [2, 12, 60],
		"bonus_buy": 23.8,
		"tumble": true,
		# Measured (cluster pays) and exact (scatters, free spin chance).
		# 1.11.x tumbles: line is the cluster pays with tumbles and the meter
		# (3.2M spins on 8 seeds), session a feature with the meter kept (640,000).
		"maths": {"rtp": 0.95546, "line": 0.4733, "scatter": 0.08540, "trigger": 0.021116, "session": 18.79},
		# A bought feature of 15 and 20 spins (the meter kept longer grows
		# more): 40,000 features each on 4 seeds, 35.57 and 57.10 bets.
		"buy_sessions": [18.79, 35.57, 57.10],
	},
	"vault": {
		"name": "Iron Vault", "volatility": "Medium",
		"swings": "Medium swings: the most spins that pay, and some wins of 50× your bet.",
		"blurb": "Most spins pay something, with a big hit now and then.",
		"reels": [
			[1, 2, 3, 5, 7, 10, 12, 0, 2], [1, 2, 3, 5, 7, 10, 12, 3, 2], [1, 2, 3, 5, 7, 10, 12, 3, 2],
			[1, 2, 3, 5, 7, 10, 12, 3, 2], [1, 2, 3, 5, 7, 10, 12, 0, 2],
		],
		"pay": {
			"sun": [100, 500, 2500], "wild": [100, 500, 2500], "crown": [50, 200, 800], "bar": [25, 80, 300],
			"seven": [12, 40, 120], "bell": [6, 20, 60], "cherry": [3, 10, 30], "lemon": [2, 6, 20],
		},
		"scatter_pay": [3, 15, 80],
		"bonus_buy": 19.4,
		# Free spins: wilds on reels 2 to 4 of the free spin strips (the paid
		# reels keep their own), and how often each of STICKY_X comes.
		# Tuned (1.11.x) so the feature is worth what the old x2 spins were
		# (15.85 bets): 240,000 features on 4 seeds averaged 15.848 (give or
		# take 0.04), the session figure theoretical() uses.
		"sticky": {"wilds": [0, 0, 2, 0, 0], "weights": [81.0, 12.0, 7.0], "session": 15.848},
		# A bought feature of 15 and 20 spins (more sticky wilds build up):
		# 80,000 features each on 4 seeds, 28.18 and 41.96 bets.
		"buy_sessions": [15.848, 28.18, 41.96],
	},
}

var theme_id := "classic"
var rng := RandomNumberGenerator.new()
var reels := REELS              # this machine's reels (columns) and rows
var rows := ROWS
var cluster := false            # cluster pays on a bigger grid (Neon Reef)
var _cum := PackedFloat32Array()  # a cluster machine: each symbol's running chance
var strips: Array = []          # 5 PackedInt32Array reel strips
var _pay: Array = []            # [symbol][count - 3] -> times line bet
var _scatter_pay: Array = []
var _lines := PackedInt32Array()  # flattened cell index (reel * 3 + row) per line
var tumble := false             # cluster tumbles with a meter (Neon Reef)
var sticky := false             # sticky multiplier wilds in free spins (Iron Vault)
var free_strips: Array = []     # a sticky machine's free spin reel strips
var _sticky_cum: Array = []     # running weights of STICKY_X
## The free spins feature in play: {"meter": x} (tumbles) or {"sticky":
## {cell: x}} (sticky wilds). A paid spin that wins free spins starts a fresh
## one; a page that keeps spins over a restart saves and restores it.
var fs := {}


func _init(theme := "classic", rng_seed := -1) -> void:
	theme_id = theme if THEMES.has(theme) else "classic"
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var t: Dictionary = THEMES[theme_id]
	for v in t["scatter_pay"]:
		_scatter_pay.append(float(v))
	tumble = bool(t.get("tumble", false))
	sticky = t.has("sticky")
	if t.has("grid"):
		cluster = true
		reels = int(t["grid"][0])
		rows = int(t["grid"][1])
		var tot := 0.0
		for w in t["weights"]:
			tot += float(w)
		var run := 0.0
		for w in t["weights"]:
			run += float(w) / tot
			_cum.append(run)
		for s in SYMBOLS:
			_pay.append([float(t["cluster"].get(s, 0.0))])
		free_begin()
		return
	for s in SYMBOLS:
		var p: Array = t["pay"].get(s, [0, 0, 0])
		_pay.append([float(p[0]), float(p[1]), float(p[2])])
	for line in PAYLINES:
		for r in range(REELS):
			_lines.append(r * ROWS + int(line[r]))
	for r in range(REELS):
		strips.append(_build_strip(t["reels"][r], 1000 + r))
	if sticky:
		var sk: Dictionary = t["sticky"]
		for r in range(REELS):
			var cnt: Array = (t["reels"][r] as Array).duplicate()
			cnt[WILD] = int(sk["wilds"][r])
			free_strips.append(_build_strip(cnt, 2000 + r))
		var run := 0.0
		for w in sk["weights"]:
			run += float(w)
			_sticky_cum.append(run)
	free_begin()


func free_begin() -> void:
	## A fresh free spins feature: the meter back to x1, no sticky wilds.
	fs = {"meter": 1.0} if tumble else ({"sticky": {}} if sticky else {})


func free_state() -> Dictionary:
	## What a page saves with the spins left (JSON safe: cell keys as text).
	var out := fs.duplicate(true)
	if out.has("sticky"):
		var d := {}
		for k in out["sticky"]:
			d[str(k)] = int(out["sticky"][k])
		out["sticky"] = d
	return out


func set_free_state(d: Dictionary) -> void:
	## Back from a save (cells come back as text or floats from JSON).
	free_begin()
	if tumble:
		fs["meter"] = clampf(float(d.get("meter", 1.0)), 1.0, METER_MAX)
	elif sticky:
		var sk: Dictionary = d.get("sticky", {})
		for k in sk:
			var c := int(str(k))
			if c >= 0 and c < REELS * ROWS:
				fs["sticky"][c] = int(sk[k]) if STICKY_X.has(int(sk[k])) else int(STICKY_X[0])


func free_mult_text() -> String:
	## How free spins pay, for the intro, the Bonus card and the rules.
	if tumble:
		return "The meter keeps growing"
	if sticky:
		return "Wilds stick with ×%d to ×%d" % [int(STICKY_X[0]), int(STICKY_X[STICKY_X.size() - 1])]
	return "Wins pay ×%d" % int(FREE_MULT)


func total_bet(bet_per_line: float) -> float:
	return bet_per_line * LINES


func bonus_buy_cost_mult() -> float:
	## Price of 10 free spins, in total bets.
	return float(THEMES[theme_id]["bonus_buy"])


func bonus_buy_cost(bet_per_line: float) -> float:
	return bonus_buy_cost_mult() * total_bet(bet_per_line)


func trigger_result(bet_per_line: float, scatters: int) -> Dictionary:
	## What the reels land on when free spins are bought: this many scatters
	## and nothing that pays (no two neighbours alike on a cluster machine;
	## the first two reels share no symbol on a line machine), so nothing is
	## shown that isn't paid. Looks only: its own random, the maths' stream
	## is left alone.
	var r := RandomNumberGenerator.new()
	r.randomize()
	var n := reels * rows
	var cells := PackedInt32Array()
	cells.resize(n)
	var pool := [0, 1, 2, 3, 4, 5, 6]   # sun ... lemon: never a wild or a scatter
	var first: Array = pool.slice(0, 3) if r.randf() < 0.5 else pool.slice(4, 7)
	for c in range(reels):
		for row in range(rows):
			var i := c * rows + row
			var opts: Array = pool.duplicate()
			if cluster:
				if c > 0:
					opts.erase(cells[i - rows])
				if row > 0:
					opts.erase(cells[i - 1])
			elif c == 0:
				opts = first
			elif c == 1:
				opts = pool.filter(func(v): return not first.has(v))
			cells[i] = int(opts[r.randi_range(0, opts.size() - 1)])
	# The scatters: on different reels, at random rows.
	var cols: Array = range(reels)
	cols.shuffle()
	for k in range(mini(scatters, reels)):
		cells[int(cols[k]) * rows + r.randi_range(0, rows - 1)] = SCATTER
	var grid: Array = []
	for c in range(reels):
		var col: Array = []
		for row in range(rows):
			col.append(SYMBOLS[cells[c * rows + row]])
		grid.append(col)
	return {"grid": grid, "stops": [], "wins": [], "scatter": scatters, "scatter_pay": 0.0,
		"free_spins_awarded": 0, "total": 0.0, "capped": false, "total_bet": total_bet(bet_per_line),
		"free": false, "steps": [], "calm": true, "reveal": true}


func paytable() -> Dictionary:
	## {symbol: [3, 4, 5 in a row, times the line bet]} plus "scatter" (times
	## the total bet), for the paytable sheet.
	## A cluster machine: {symbol: [5, 8, 12, 15+ cells, times the total bet]}.
	var t: Dictionary = THEMES[theme_id]
	if cluster:
		var outc := {}
		for s in t["cluster"]:
			var b := float(t["cluster"][s])
			outc[s] = [b * CLUSTER_GROW[0], b * CLUSTER_GROW[3], b * CLUSTER_GROW[7], b * CLUSTER_GROW[10]]
		outc["scatter"] = (t["scatter_pay"] as Array).duplicate()
		return outc
	var out: Dictionary = (t["pay"] as Dictionary).duplicate(true)
	out["scatter"] = (t["scatter_pay"] as Array).duplicate()
	return out


func cluster_pay(sym: String, n: int) -> float:
	## What a cluster of n of sym pays, times the total bet (0 under CLUSTER_MIN).
	if not cluster or n < CLUSTER_MIN:
		return 0.0
	var i := SYMBOLS.find(sym)
	if i < 0 or i == SCATTER:
		return 0.0
	return float(_pay[i][0]) * float(CLUSTER_GROW[mini(n, CLUSTER_MIN + CLUSTER_GROW.size() - 1) - CLUSTER_MIN])


func theoretical() -> Dictionary:
	## The exact maths of this machine, worked out from the reel strips:
	## {rtp, line, scatter, trigger (chance of free spins per spin),
	## session (what a free-spin round pays, in total bets), bonus_rtp}.
	if cluster:
		var mt: Dictionary = THEMES[theme_id]["maths"]
		var outm := mt.duplicate()
		outm["buy_session"] = buy_session(float(mt["session"]))
		outm["bonus_rtp"] = float(outm["buy_session"]) / bonus_buy_cost_mult()
		return outm
	var probs: Array = []   # per reel: [[symbol, chance], ...]
	for r in range(REELS):
		var strip: PackedInt32Array = strips[r]
		var counts := {}
		for s in strip:
			counts[s] = int(counts.get(s, 0)) + 1
		var pr: Array = []
		for s in counts.keys():
			pr.append([int(s), float(counts[s]) / float(strip.size())])
		probs.append(pr)
	var line_ev := 0.0
	var cells := PackedInt32Array([0, 0, 0, 0, 0])
	var idx := [0, 0, 0, 0, 0]
	var sizes: Array = probs.map(func(p): return (p as Array).size())
	while true:
		var p := 1.0
		for r in range(REELS):
			var e: Array = probs[r][idx[r]]
			cells[r] = int(e[0])
			p *= float(e[1])
		line_ev += p * _pay_cells(cells)
		var k := REELS - 1
		while k >= 0:
			idx[k] += 1
			if idx[k] < sizes[k]:
				break
			idx[k] = 0
			k -= 1
		if k < 0:
			break
	# Scatters: strips never show two on one reel, so each reel shows one
	# with chance 3 x its share.
	var dist := [1.0]
	for r in range(REELS):
		var q := 0.0
		for e in probs[r]:
			if int(e[0]) == SCATTER:
				q = minf(1.0, 3.0 * float(e[1]))
		var nd: Array = []
		nd.resize(dist.size() + 1)
		nd.fill(0.0)
		for k2 in range(dist.size()):
			nd[k2] += dist[k2] * (1.0 - q)
			nd[k2 + 1] += dist[k2] * q
		dist = nd
	var sc_ev := 0.0
	var trig := 0.0
	for k3 in range(3, 6):
		sc_ev += dist[k3] * _scatter_pay[k3 - 3]
		trig += dist[k3]
	var v := line_ev + sc_ev
	var session := float(FREE_SPINS) * FREE_MULT * v / (1.0 - float(FREE_SPINS) * trig)
	if sticky:
		session = float(THEMES[theme_id]["sticky"]["session"])   # measured: sticky wilds build up over the feature
	var bs := buy_session(session)
	return {"rtp": v + trig * session, "line": line_ev, "scatter": sc_ev, "trigger": trig,
		"session": session, "buy_session": bs, "bonus_rtp": bs / bonus_buy_cost_mult()}


func buy_session(session10: float) -> float:
	## What a bought feature pays on average, in total bets, over its spin
	## counts (BUY_SPINS at Data.BUY_SPIN_ODDS). x2 spins pay in proportion to
	## their count; the meter and sticky wilds were measured ("buy_sessions").
	var per: Array = THEMES[theme_id].get("buy_sessions", [])
	var out := 0.0
	for i in BUY_SPINS.size():
		var v := session10 * float(BUY_SPINS[i]) / float(FREE_SPINS)
		if i < per.size():
			v = float(per[i])
		out += float(Data.BUY_SPIN_ODDS[i]) * v
	return out


func _pay_cells(c: PackedInt32Array) -> float:
	## Line pay (times the line bet) for 5 symbols, left to right.
	var best := 0.0
	var w := 0
	while w < REELS and c[w] == WILD:
		w += 1
	if w >= 3:
		best = _pay[WILD][w - 3]
	if w == REELS:
		return best
	var sym := c[w]
	if sym == SCATTER:
		return best
	var n := w + 1
	while n < REELS and (c[n] == sym or c[n] == WILD):
		n += 1
	if n >= 3:
		best = maxf(best, _pay[sym][n - 3])
	return best


func spin(bet_per_line: float, free := false) -> Dictionary:
	## One spin. Returns {grid: [reel][row] symbol ids, stops: [5], wins:
	## [{line, symbol, count, pay}], scatter: n, scatter_pay, free_spins_awarded,
	## total (money paid, already capped), capped: bool, total_bet, free}.
	## A cluster machine's wins are {cells: [reel * rows + row, ...], symbol,
	## count, pay, line: -1}.
	if cluster:
		return _spin_cluster(bet_per_line, free)
	var cells := PackedInt32Array()
	cells.resize(REELS * ROWS)
	var stops: Array = []
	var scat := 0
	var stick := sticky and free
	var use: Array = free_strips if stick else strips
	var landed := {}   # a sticky machine: wilds new this spin, cell -> x
	for r in range(REELS):
		var strip: PackedInt32Array = use[r]
		var n := strip.size()
		var stop := rng.randi_range(0, n - 1)
		stops.append(stop)
		for row in range(ROWS):
			var s := strip[(stop + row) % n]
			var ci := r * ROWS + row
			if stick and fs["sticky"].has(ci):
				s = WILD   # a sticky wild covers whatever the reel brings
			elif stick and s == WILD:
				landed[ci] = _sticky_x()
			cells[ci] = s
			if s == SCATTER:
				scat += 1
	if stick:
		for ci in landed:
			fs["sticky"][ci] = landed[ci]
	var mult := FREE_MULT if free and not stick else 1.0
	var wins: Array = []
	var total := 0.0
	for li in range(LINES):
		var base := li * REELS
		var res := _line(cells, base)
		if res.x > 0.0:
			var lm := mult
			if stick:
				# The wilds this win uses: their multipliers add up.
				var wx := 0
				for k in range(int(res.z)):
					var ci2 := _lines[base + k]
					if cells[ci2] == WILD:
						wx += int(fs["sticky"].get(ci2, 0))
				lm = float(maxi(wx, 1))
			var pay := res.x * bet_per_line * lm
			total += pay
			wins.append({"line": li, "symbol": SYMBOLS[int(res.y)], "count": int(res.z), "pay": pay, "x": lm})
	var tb := total_bet(bet_per_line)
	var sp := 0.0
	var awarded := 0
	if scat >= 3:
		sp = _scatter_pay[mini(scat, 5) - 3] * tb * mult
		total += sp
		awarded = FREE_SPINS
		if not free:
			free_begin()
	var capped := false
	if total > MAX_WIN_X * tb:
		total = MAX_WIN_X * tb
		capped = true
	var grid: Array = []
	for r in range(REELS):
		var col: Array = []
		for row in range(ROWS):
			col.append(SYMBOLS[cells[r * ROWS + row]])
		grid.append(col)
	var out := {"grid": grid, "stops": stops, "wins": wins, "scatter": scat, "scatter_pay": sp,
		"free_spins_awarded": awarded, "total": total, "capped": capped, "total_bet": tb, "free": free}
	if stick:
		out["sticky"] = (fs["sticky"] as Dictionary).duplicate()   # every sticky wild now, cell -> x
		out["landed"] = landed                                       # the ones new this spin
	return out


func _sticky_x() -> int:
	var u := rng.randf() * float(_sticky_cum[_sticky_cum.size() - 1])
	for i in range(_sticky_cum.size()):
		if u < float(_sticky_cum[i]):
			return int(STICKY_X[i])
	return int(STICKY_X[STICKY_X.size() - 1])


func _rand_cell() -> int:
	var u := rng.randf()
	for i in range(_cum.size()):
		if u < _cum[i]:
			return i
	return _cum.size() - 1


func _rand_drop() -> int:
	## A cell that drops in after a tumble: never a scatter (scatters count
	## only where the spin lands, so the free spin chance stays exact).
	while true:
		var c := _rand_cell()
		if c != SCATTER:
			return c
	return 0


func _spin_cluster(bet_per_line: float, free: bool) -> Dictionary:
	var n := reels * rows
	var cells := PackedInt32Array()
	cells.resize(n)
	var scat := 0
	for i in range(n):
		var s := _rand_cell()
		cells[i] = s
		if s == SCATTER:
			scat += 1
	var tb := total_bet(bet_per_line)
	var mult := FREE_MULT if free and not tumble else 1.0
	var total := 0.0
	var wins: Array = []
	# Tumbles: steps [{cells, wins (indices into wins), x (the meter it paid at)}].
	var steps: Array = []
	var landing := cells.duplicate()   # where the spin lands, before any tumble
	var meter := float(fs.get("meter", 1.0)) if (tumble and free) else 1.0
	var start_meter := meter
	while true:
		var sw := find_clusters(cells)
		if sw.is_empty():
			break
		var step := {"cells": cells.duplicate(), "wins": [], "x": meter if tumble else mult}
		var gone := PackedByteArray()
		gone.resize(n)
		for wn in sw:
			var pay := cluster_pay(String(wn["symbol"]), int(wn["count"])) * tb * (meter if tumble else mult)
			wn["pay"] = pay
			wn["x"] = meter if tumble else mult
			wn["step"] = steps.size()
			total += pay
			step["wins"].append(wins.size())
			wins.append(wn)
			for c in wn["cells"]:
				gone[int(c)] = 1
		steps.append(step)
		if not tumble:
			break
		meter = minf(meter + METER_STEP, METER_MAX)
		# Each reel: what didn't win falls to the bottom, new cells drop in on top.
		for r in range(reels):
			var keep: Array = []
			for row in range(rows):
				var i := r * rows + row
				if not gone[i]:
					keep.append(cells[i])
			var need := rows - keep.size()
			for row in range(rows):
				cells[r * rows + row] = _rand_drop() if row < need else int(keep[row - need])
	if tumble and free:
		fs["meter"] = meter
	var sp := 0.0
	var awarded := 0
	if scat >= 3:
		sp = _scatter_pay[mini(scat, 5) - 3] * tb * mult
		total += sp
		awarded = FREE_SPINS
		if not free:
			free_begin()
	var capped := false
	if total > MAX_WIN_X * tb:
		total = MAX_WIN_X * tb
		capped = true
	var grid: Array = []
	for r in range(reels):
		var col: Array = []
		for row in range(rows):
			col.append(SYMBOLS[cells[r * rows + row]])
		grid.append(col)
	return {"grid": grid, "stops": [], "wins": wins, "scatter": scat, "scatter_pay": sp,
		"free_spins_awarded": awarded, "total": total, "capped": capped, "total_bet": tb, "free": free,
		"steps": steps, "landing": landing, "meter_from": start_meter, "meter": meter}


func find_clusters(cells: PackedInt32Array) -> Array:
	## Every paying group: CLUSTER_MIN or more of one symbol touching side by
	## side (the wild joins any group, so one wild can serve two). A group of
	## wilds alone pays as wilds. Cells are reel * rows + row.
	var out: Array = []
	var n := reels * rows
	var count := PackedInt32Array()
	count.resize(SYMBOLS.size())
	for c in cells:
		count[c] += 1
	var seen := PackedByteArray()
	seen.resize(n)
	var stack := PackedInt32Array()
	stack.resize(n)
	for s in range(SYMBOLS.size()):
		if s == SCATTER or count[s] == 0 or count[s] + (count[WILD] if s != WILD else 0) < CLUSTER_MIN:
			continue   # too few of it (and wilds) to make a group
		seen.fill(0)
		for start in range(n):
			if seen[start] or cells[start] != s:
				continue
			# Flood fill over s and wild from a real s (wild-only groups: s == WILD).
			var group: Array = []
			var top := 0
			stack[0] = start
			top = 1
			seen[start] = 1
			while top > 0:
				top -= 1
				var c: int = stack[top]
				group.append(c)
				var row := c % rows
				var nb: Array = []
				if c >= rows:
					nb.append(c - rows)
				if c + rows < n:
					nb.append(c + rows)
				if row > 0:
					nb.append(c - 1)
				if row < rows - 1:
					nb.append(c + 1)
				for nc in nb:
					if not seen[nc] and (cells[nc] == s or cells[nc] == WILD):
						seen[nc] = 1
						stack[top] = nc
						top += 1
			if group.size() >= CLUSTER_MIN:
				group.sort()
				out.append({"cells": group, "symbol": SYMBOLS[s], "count": group.size(), "pay": 0.0, "line": -1})
	return out


func _line(cells: PackedInt32Array, base: int) -> Vector3:
	## Best pay on one line: (pay in line bets, symbol, count). Pays left to
	## right, 3 or more in a row; wild stands in for anything but the scatter.
	var best := 0.0
	var best_sym := -1
	var best_n := 0
	# A run of wilds alone pays as wilds.
	var w := 0
	while w < REELS and cells[_lines[base + w]] == WILD:
		w += 1
	if w >= 3:
		best = _pay[WILD][w - 3]
		best_sym = WILD
		best_n = w
	if w == REELS:
		return Vector3(best, best_sym, best_n)
	var sym := cells[_lines[base + w]]
	if sym == SCATTER:
		return Vector3(best, best_sym, best_n)
	var n := w + 1
	while n < REELS:
		var c := cells[_lines[base + n]]
		if c != sym and c != WILD:
			break
		n += 1
	if n >= 3:
		var p: float = _pay[sym][n - 3]
		if p > best:
			best = p
			best_sym = sym
			best_n = n
	return Vector3(best, best_sym, best_n)


func _build_strip(counts: Array, strip_seed: int) -> PackedInt32Array:
	## A fixed reel strip (same every time): symbols mixed with a fixed seed,
	## scatters spread out so a reel never shows two at once.
	var r := RandomNumberGenerator.new()
	r.seed = strip_seed + theme_id.hash()
	var others: Array = []
	var n_scat := 0
	for i in range(counts.size()):
		if i == SCATTER:
			n_scat = int(counts[i])
		else:
			for k in range(int(counts[i])):
				others.append(i)
	# Fisher-Yates with the fixed seed.
	for i in range(others.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var tmp = others[i]
		others[i] = others[j]
		others[j] = tmp
	var total := others.size() + n_scat
	var out := PackedInt32Array()
	out.resize(total)
	out.fill(-1)
	for k in range(n_scat):
		out[int(floor(float(k) * float(total) / float(n_scat)))] = SCATTER
	var oi := 0
	for i in range(total):
		if out[i] == -1:
			out[i] = others[oi]
			oi += 1
	return out
