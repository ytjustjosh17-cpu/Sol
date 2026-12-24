extends SceneTree
## Speed round 2: every quick path in Game against the plain way it replaced,
## bit for bit.
## - The market (scripts/market_run.gd, tests/market_ref.gd): the same seed
##   gives the same prices, news, moods, charts, highs, alerts, Bot Trader and
##   random numbers left over. Live minutes, a night and weeks away.
## - Income, wear and holding days (tests/income_ref.gd), in 300 random games.
## - Pages that make the rows below the fold a moment later (Page.later): the
##   finished page and its first frame, against the page made all at once.
##   godot --headless --path game -s res://tests/speed_same_test.gd

const KEEP := ["prices", "price_hist", "hist_q", "hist_h", "hist_m", "moods", "trends", "fair_log",
	"coin_shift", "mine_eff", "market", "news", "counters", "bot", "cash", "shares", "coins"]
var g
var ref
var fails := 0
var compared := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
	print(("ok   " if cond else "FAIL ") + what)


func _snap() -> Dictionary:
	var d := {}
	for k in KEEP:
		var v = g.get(k)
		d[k] = v.duplicate(true) if v is Dictionary or v is Array else v
	return d


func _put(d: Dictionary) -> void:
	for k in d:
		var v = d[k]
		g.set(k, v.duplicate(true) if v is Dictionary or v is Array else v)


func _same(what: String, sd: int, quick: Callable, plain: Callable) -> void:
	## Both from the same start and seed; then every record and the next
	## random numbers are compared.
	var start := _snap()
	var out: Array = []
	for f in [quick, plain]:
		_put(start)
		seed(sd)
		g._news_rng.seed = sd
		(f as Callable).call()
		var s := _snap()
		s["rng"] = [randf(), randfn(0.0, 1.0), g._news_rng.randf()]
		out.append(s)
	var bad: Array = []
	for k in out[0]:
		if var_to_bytes(out[0][k]) != var_to_bytes(out[1][k]):
			bad.append(k)
	compared += 1
	_ok(bad.is_empty(), "%s (seed %d)%s" % [what, sd, "" if bad.is_empty() else ": different " + str(bad)])


func _run() -> void:
	g = root.get_node("Game")
	g.set_process(false)
	g.sim_time = 1.7e9
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])
	if "pages" in OS.get_cmdline_user_args():   # only this part, while working on pages
		await _pages()
		print("%d comparisons" % compared)
		print("Failures: %d" % fails)
		quit(1 if fails > 0 else 0)
		return
	ref = load("res://tests/market_ref.gd").new(g)
	var moods_seen := {}
	for sd in [1, 2, 3, 4, 5, 6]:
		g.market_plain = sd == 6   # the robot's plain market too
		for b in g.businesses().slice(0, sd * 2):   # companies lift their sector's shares
			g.cash = 1.0e30
			if not g.biz.has(b["id"]):
				g.open_business(b["id"], String(b["names"][0]))
			g.biz[b["id"]]["stage"] = mini(sd, 4)
		g.mine_eff = {"BTC": 1.5, "SOL": 0.5} if sd % 2 == 0 else {}
		g.bot = g.bot_default()
		if sd in [2, 4]:   # a bot holding coins, with its nets on
			g.bot["tier"] = 1
			g.bot["cash"] = 1.0e6
			g.bot["hold"] = {"BTC": 1.0e6 / float(g.prices["BTC"]), "PEPE": 1.0e6 / float(g.prices["PEPE"])}
			g.bot["day_v"] = 3.0e6
		if sd in [3, 4]:   # alerts that will go off
			for c in ["BTC", "DOGE", "SHIB"]:
				g.market["alerts"].append({"sym": c, "at": float(g.prices[c]) * 1.01, "above": true})
				g.market["alerts"].append({"sym": c, "at": float(g.prices[c]) * 0.98, "above": false})
		_same("one live minute", sd, func(): g._runner().run(1, 1), func(): ref.live(1, false))
		_same("two hours of live minutes", sd, func():
			for i in 120:
				g._runner().run(1, 1)
		, func():
			for i in 120:
				ref.live(1, false))
		_same("a step on its own, not recorded", sd, func(): g._market_tick(15), func(): ref._market_tick(15))
		_same("120 minutes away", sd, func():
			g._quiet = true
			g._runner().run(120, 1, true, g.now())
			g._tick_t = -1.0
			g._quiet = false
		, func():
			g._quiet = true
			ref.live(120, true)
			g._quiet = false)
		for q in [1, 7, 95, 97, 672]:
			g._bot_park_at = g.now() - 900.0 * 40.0 if sd == 4 else -1.0   # past the away cap the bot waits in cash
			_same("%d quarters away" % q, sd, func(): g._catch_up(q, g.now() - 7200.0), func(): ref._catch_up(q, g.now() - 7200.0))
		# The two together, as time away runs them (the quarters leave out the
		# points the minutes push out).
		for qm in [[672, 120], [672, 30], [3, 50], [90, 40], [1, 120]]:
			_same("%d quarters, then %d minutes" % qm, sd, func():
				g._catch_up(qm[0], g.now() - 60.0 * qm[1], qm[1])
				g._quiet = true
				g._runner().run(qm[1], 1, true, g.now())
				g._tick_t = -1.0
				g._quiet = false
			, func():
				ref._catch_up(qm[0], g.now() - 60.0 * qm[1])
				g._quiet = true
				ref.live(qm[1], true)
				g._quiet = false)
		g._bot_park_at = -1.0
		# Time-of-day twists: the average skips the clock only where it can't matter.
		for id in g.biz:
			var n := 96
			var sum := 0.0
			var t0: float = g.now() - 3.0 * 86400.0
			for k in n:
				g._tw_at = t0 + 86400.0 * (float(k) + 0.5) / float(n)
				sum += g.twist_mult(id)
			g._tw_at = -1.0
			if sum / float(n) != g.twist_avg(id, t0, t0 + 86400.0):
				_ok(false, "%s: the twist's average over a day" % id)
		for it in g.news:
			if it.has("mood"):
				moods_seen[it["mood"]] = true
	# An older save: no trends, news effects or walks yet, a share that no
	# longer exists, and prices of nothing.
	g.market_plain = false
	for k in ["moods", "trends", "fair_log", "coin_shift"]:
		g.set(k, {})
	g.moods["OLD"] = 2.0
	g.moods["Tech"] = 0.7
	g.prices["OLD"] = 12.3456789
	g.prices["BTC"] = 0.0
	g.prices["NRV"] = 0.0
	g.price_hist["OLD"] = [1.0, 2.0]
	_same("an old save's market, a week", 9, func(): g._catch_up(672, g.now()), func(): ref._catch_up(672, g.now()))
	_ok(moods_seen.size() >= 3, "moods came and went during the runs (%d kinds)" % moods_seen.size())
	await _balls()
	_income()
	await _pages()
	print("%d comparisons" % compared)
	print("Failures: %d" % fails)
	quit(1 if fails > 0 else 0)


func _random_game(r: RandomNumberGenerator) -> void:
	## Everything income reads, set at random.
	g.reset_game(true)
	g.sim_time = 1.7e9 + r.randf() * 30.0 * 86400.0
	var pick := func(a: Array): return a[r.randi() % a.size()]
	var few := r.randf()
	for b in g.businesses() + Data.FRONTIER + [Data.GAMING]:
		if r.randf() > few:
			continue
		g.cash = 1.0e30
		if not g.open_business(b["id"], String(b["names"][0])) and not g.biz.has(b["id"]):
			continue
		var s: Dictionary = g.biz[b["id"]]
		s["stage"] = r.randi_range(1, Data.MAX_STAGE)
		s["units"] = r.randi_range(1, g.capacity(b["id"]))
		s["mb"] = r.randi_range(0, int(s["units"]))
		s["mp"] = r.randi_range(0, int(s["units"]) - int(s["mb"]))
		s["ups"] = r.randi_range(0, 5)
		s["cond"] = pick.call([0.0, 0.5, 0.75, 1.0, r.randf(), 1.5])
		s["manager"] = r.randf() < 0.5
		s["mgr_off"] = r.randf() < 0.2
		s["night"] = r.randf() < 0.5
		s["restock_at"] = g.sim_time - r.randf() * 2.0e5
		s["tw"] = pick.call(["auto", "snacks", "gadgets", "seasonal", "offices", "market", "festival", "parts", "electronics"])
	for m in Data.MERGERS:
		if r.randf() < 0.4:
			g.mergers[m["id"]] = true
	for sy in Data.SYNERGIES:
		if r.randf() < 0.4:
			g.synergies[sy[0]] = true
	for nd in RebirthTree.nodes():
		if r.randf() < few:
			g.rebirth["nodes"][String(nd["id"])] = true
	g._rb_cache = {}
	g.rebirth["count"] = r.randi_range(0, 4)
	g.counters["run_twist"] = float(r.randi_range(0, Data.RUN_TWISTS.size() - 1))
	g.counters["run_earned"] = pow(10.0, r.randf_range(0.0, 14.0))
	g.mega = {"port": {"stage": 2, "perks": ["biz", "mine"], "until": 0.0}, "sea": {"stage": 3, "perks": ["rent", "biz", "rent"], "until": 0.0}} if r.randf() < 0.5 else {}
	g.home = r.randi_range(0, Data.HOMES.size() - 1)
	g.ibost_until = g.sim_time + 100.0 if r.randf() < 0.3 else 0.0
	for st in Data.STOCKS:
		g.prices[st[0]] = float(st[2]) * r.randf_range(0.3, 3.0)
		if r.randf() < few:
			g.shares[st[0]] = {"qty": pow(10.0, r.randf_range(-1.0, 7.0)), "cost": 1.0, "held": pick.call([0.0, r.randf() * 9.0e5, 1.0e9, 3])}
	for i in g.property_count():
		if r.randf() < few:
			var imps: Array = []
			for k in Data.IMPROVEMENTS.size():
				imps.append(r.randf() < 0.5)
			g.props[str(i)] = {"imps": imps, "held": pick.call([0.0, r.randf() * 2.0e6, 1.0e9, 5])}


func _income() -> void:
	var inc = load("res://tests/income_ref.gd").new(g)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var bad := {}
	var most := 0
	for n in 300:
		_random_game(r)
		seed(n)
		g.recalc()
		most = maxi(most, g.biz.size())
		var b := 0.0
		var plain := 0.0
		for id in g.biz:
			b += inc.biz_income(id)
			plain += inc.biz_income(id, false)
			for x in [true, false]:
				if g.biz_income(id, x) != inc.biz_income(id, x):
					bad["one company"] = n
		var parts: Dictionary = g._income_parts
		if parts["biz"] != g.safe_money(b) or parts["plain"] != g.safe_money(plain):
			bad["companies"] = n
		if parts["div"] != g.safe_money(inc.dividends_per_hour()):
			bad["dividends"] = n
		if parts["rent"] != g.safe_money(inc.rent_per_hour()):
			bad["rent"] = n
		for i in g.property_count():
			if g.prop_rent(i) != inc.prop_rent(i):
				bad["one property"] = n
			if g.prop_value(i) != inc.prop_value(i):
				bad["what a property is worth"] = n
		var quick: Array = g._smart_props(1.0e12)
		var plainly: Array = []
		for i in g.property_count():
			plainly.append_array(inc.smart_prop_opts(i, 1.0e12))
		if var_to_bytes(quick) != var_to_bytes(plainly):
			bad["best property buys"] = n
		for sym in g.shares:
			if g.dividend_rate(sym) != inc.dividend_rate(sym):
				bad["one share"] = n
		# Wear and holding days: a tick, a minute, a day.
		var start := [g.biz.duplicate(true), g.shares.duplicate(true), g.props.duplicate(true)]
		var dt: float = [0.1, 60.0, 86400.0][n % 3]
		inc.wear(dt)
		var want := var_to_bytes([g.biz, g.shares, g.props])
		g.biz = start[0]
		g.shares = start[1]
		g.props = start[2]
		g._wear(dt)
		for sym in g.shares:
			g._hold_on(g.shares[sym], Data.SHARE_HOLD_DAYS * 86400.0, dt)
		for k in g.props:
			g._hold_on(g.props[k], Data.PROP_GROW_DAYS * 86400.0, dt)
		if var_to_bytes([g.biz, g.shares, g.props]) != want:
			bad["wear and days held"] = n
	compared += 300
	_ok(most >= 15, "the random games have many companies (up to %d)" % most)
	for k in ["one company", "companies", "dividends", "rent", "one property", "what a property is worth", "best property buys", "one share", "wear and days held"]:
		_ok(not bad.has(k), "300 random games: %s, the same as the plain sums%s" % [k, " (last wrong: game %d)" % bad[k] if bad.has(k) else ""])


func _balls() -> void:
	## Plinko with a crowd: every ball where, and as see-through, as its own
	## path says (_place remembers it from peg to peg; the crowd is one mesh).
	var pp = load("res://scripts/plinko_page.gd").new()
	root.add_child(pp)
	await process_frame
	var bd = pp.get("_board")
	bd.set_process(false)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var worst := 0.0
	var seen := 0
	for i in 200:
		var path := []
		var slot := 0
		for k in PlinkoMath.ROWS:
			path.append(r.randi() % 2)
			slot += int(path[-1])
		bd.add_ball(path, slot, 0.0, 0.0, i % 9 == 0)
		bd._process(r.randf_range(0.0, 0.03) if i != 120 else 0.4)   # one long stall too
		var g: Dictionary = bd._geo()
		if bd.balls.size() < 20:
			continue
		bd._draw_crowd_fill(g, bd.ball_r(g))
		var k := 0
		for b in bd.balls:
			var step := int(float(b["t"]) / 0.13)
			var rights := 0
			for n in mini(step, b["path"].size()):
				rights += int(b["path"][n])
			if rights != int(b["rights"]):
				worst = INF
			if bd.ball_fade(b) <= 0.0:
				continue
			var at: Vector2 = bd._ball_pos(b, g)
			var c := Color(UI.GOLD if b["gold"] else UI.IVORY, bd.ball_fade(b))
			var bf: PackedFloat32Array = bd._crowd_buf
			for e in [bf[k + 3] - at.x, bf[k + 7] - at.y, bf[k] - bd.ball_r(g), bf[k + 8] - c.r, bf[k + 9] - c.g, bf[k + 10] - c.b, bf[k + 11] - c.a]:
				worst = maxf(worst, absf(e))
			k += 12
			seen += 1
	_ok(worst < 0.001 and seen > 5000, "Plinko: %d balls in a crowd, each where its path puts it (worst %.5f px)" % [seen, worst])
	pp.queue_free()
	await process_frame


# ---- pages made in two goes (Page.later) ------------------------------------

func _picture(n: Node, page: Control, clip: Rect2, out: Array) -> void:
	## Every control that shows inside `clip`: kind, place and words.
	for c in n.get_children():
		if c is Control:
			var k := c as Control
			if not k.visible:
				continue
			var r := k.get_global_rect()
			if r.size.x > 0.0 and r.size.y > 0.0 and clip.intersects(r):
				var txt = k.get("text")
				var at := r.intersection(clip)   # only what shows
				at.position -= page.global_position
				out.append("%s %.1f,%.1f %.1f x %.1f %s" % [k.get_class(), at.position.x, at.position.y, at.size.x, at.size.y, txt if txt is String else ""])
		_picture(c, page, clip, out)


func _land(page: Node) -> void:
	## Figures that count up stop at their value: the clock is not under test.
	for l in page.find_children("*", "CountLabel", true, false):
		l.set_value(l.target, true)


func _pages() -> void:
	g.reset_game(true)
	g.unlock_all()
	for b in g.businesses():
		g.cash = 1.0e30
		g.open_business(b["id"], String(b["names"][0]))
	for i in range(0, g.property_count(), 2):
		g.cash = 1.0e30
		g.buy_property(i)
	g._pc_grant(["stocks", "wallet", "miner"])
	for i in range(0, Data.STOCKS.size(), 3):
		g.cash = 1.0e30
		g.buy_asset("share", Data.STOCKS[i][0], 1.0e6)
	g.recalc()
	var made := {"Business": func(): return Lazy.page(Lazy.BUSINESS_PAGE),
		"Invest, Shares": func():
			g.ui["invest_tab"] = 0
			return Lazy.page(Lazy.INVEST_PAGE),
		"Invest, Property": func():
			g.ui["invest_tab"] = 1
			return Lazy.page(Lazy.INVEST_PAGE),
		"Invest, Crypto": func():
			g.ui["invest_tab"] = 2
			return Lazy.page(Lazy.INVEST_PAGE),
		"Stocks app": func(): return load(Lazy.INVEST_PAGE).new(0),
		"Coins app": func(): return load(Lazy.INVEST_PAGE).new(2)}
	g.reduce_motion = true   # figures don't count up between two snapshots
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true
	g.recalc()
	made["Casino"] = func(): return Lazy.casino_page()
	var pg: Script = load("res://scripts/page.gd")
	for sz in [Vector2(390, 844), Vector2(360, 640), Vector2(844, 390)]:
		for name in made:
			var shots: Array = []   # [first frame, finished] all at once, then in two goes
			var waited := 0
			for once in [true, false]:
				pg.set("all_at_once", once)
				var box := Control.new()
				box.size = sz
				root.add_child(box)
				var page: Control = (made[name] as Callable).call()
				box.add_child(page)
				waited = maxi(waited, (page.get("_later") as Array).size())
				# Hold the later rows back while the first frame is laid out.
				var held := process_frame.is_connected(page._run_later)
				if held:
					process_frame.disconnect(page._run_later)
				await process_frame
				_land(page)
				await process_frame
				var a: Array = []
				_picture(page, page, Rect2(box.global_position, sz), a)
				if held:
					process_frame.connect(page._run_later)
				for i in 200:
					if (page.get("_later") as Array).is_empty() and i > 3:
						break
					await process_frame
				page.refresh()
				await process_frame
				_land(page)
				await process_frame
				var b: Array = []
				_picture(page, page, Rect2(-1e6, -1e6, 2e6, 2e6), b)
				shots.append([a, b])
				box.free()
			pg.set("all_at_once", false)
			compared += 1
			for k in 2:
				for i in mini(shots[0][k].size(), shots[1][k].size()):
					if shots[0][k][i] != shots[1][k][i]:
						print("  at once: %s\n  in two:  %s" % [shots[0][k][i], shots[1][k][i]])
						break
			_ok(shots[0][0] == shots[1][0] and shots[0][0].size() > 10, "%s at %d x %d: the first frame is the same (%d parts, %d rows made later)" % [name, int(sz.x), int(sz.y), shots[0][0].size(), waited])
			_ok(shots[0][1] == shots[1][1], "%s at %d x %d: the finished page is the same (%d parts)" % [name, int(sz.x), int(sz.y), shots[0][1].size()])
