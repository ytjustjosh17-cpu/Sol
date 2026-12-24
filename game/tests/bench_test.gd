extends SceneTree
## Speed bench: how long each main part of the game takes, in ms (median of
## several runs, fixed seed). docs/PERFORMANCE.md has the tables.
##   xvfb-run -a $G --path . -s res://tests/bench_test.gd [-- --quick] [-- --json=PATH]
## --only=state,casino,landfall,pages,live,draw runs just those parts.
## Headless works too (page frames then have no drawing). tools/bench.sh runs
## this plus the cold start, the pacing robot and the web pack size.
## Every line is "BENCH <key> <ms>" (parsed by tools/bench.sh).
## "-- check" (tools/check_all.sh): a quick bench, proof that each sped-up
## path gives the same result as the slow one, and very loose limits (a
## regression of several times, never a slow CI runner) on what was sped up.

const SEED := 1234
var g
var kit
var main
var quick := false
var json_out := ""
var results := {}   # key -> ms
var runs := 7
var check := false
var fails := 0
var only: PackedStringArray = []   # --only=: the parts to run (all when empty)
var cold := false   # --cold: no warm-up, first opens compile on the spot (before 1.11.12)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--quick":
			quick = true
		elif a == "check":
			check = true
			quick = true
		elif a == "--cold":
			cold = true
		elif a.begins_with("--json="):
			json_out = a.substr(7)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	if quick:
		runs = 3
	_run.call_deferred()


static func median(a: Array) -> float:
	var s := a.duplicate()
	s.sort()
	return float(s[s.size() / 2]) if not s.is_empty() else 0.0


func _note(key: String, ms: float) -> void:
	results[key] = ms
	print("BENCH %-28s %10.3f" % [key, ms])


func _time(key: String, n: int, f: Callable, prep := Callable()) -> void:
	## Median wall time of f() over n runs; prep() runs before each, untimed.
	var all: Array = []
	for i in n:
		if prep.is_valid():
			prep.call()
		var t0 := Time.get_ticks_usec()
		f.call()
		all.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	_note(key, median(all))


# ---- game states ------------------------------------------------------------

func _early() -> void:
	seed(SEED)
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.cash = 500.0
	g.recalc()


func _mid() -> void:
	seed(SEED)
	g.reset_game(true)
	g.ui["guide_done"] = true
	var bs: Array = g.businesses()
	for b in bs.slice(0, 6):
		g.cash = 1.0e18
		g.open_business(b["id"], String(b["names"][0]))
		g.biz[b["id"]]["units"] = mini(40, g.capacity(b["id"]))
	for i in mini(3, g.property_count()):
		g.cash = 1.0e18
		g.buy_property(i)
	for st in Data.STOCKS.slice(0, 3):
		g.cash = 1.0e18
		g.buy_asset("share", st[0], 1.0e6)
	g.cash = 1.0e9
	g.recalc()


func _late() -> void:
	## As tests/frame_time.gd: every company, property, the PC, shares, coins,
	## the whole rebirth tree, mining on.
	seed(SEED)
	g.reset_game(true)
	g.unlock_all()
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	g.streak_day = g._today()
	g.streak_unseen = []
	for b in g.businesses():
		g.cash = 1.0e30
		g.open_business(b["id"], String(b["names"][0]))
		g.biz[b["id"]]["stage"] = 4
		g.biz[b["id"]]["units"] = g.capacity(b["id"])
	for i in g.property_count():
		g.cash = 1.0e30
		g.buy_property(i)
	g._pc_grant(["stocks", "wallet", "miner", "speed", "notes", "camera", "editor", "tube", "mail", "landfall"])
	load("res://scripts/pc/pc_boot.gd").shown = true
	for st in Data.STOCKS:
		g.cash = 1.0e30
		g.buy_asset("share", st[0], 1.0e9)
	for c in Data.COINS:
		g.cash = 1.0e30
		g.buy_asset("coin", c[0], 1.0e9)
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true
	g.rebirth["count"] = 3
	g._rb_cache = {}
	g.casino["chips"] = 1.0e12
	g.auto_level = Data.AUTO_LEVELS.size()
	g.cash = 1.0e15
	g.recalc()


# ---- sections ---------------------------------------------------------------

func _bench_state() -> void:
	var states := {"early": _early, "mid": _mid, "late": _late}
	for k in states:
		(states[k] as Callable).call()
		# The slow tick: one advance() of 0.1 s, the live game's step.
		_time("tick_%s" % k, runs, func():
			for i in 10:
				g.advance(0.1)
		)
		results["tick_%s" % k] /= 10.0
		print("BENCH %-28s %10.3f  (per 0.1 s tick)" % ["tick_%s" % k, results["tick_%s" % k]])
		# A market minute (the per-minute price step) on top.
		_time("market_minute_%s" % k, runs, func(): g.advance(60.0))
		# Save: build the text, then the whole save_game (write + checks).
		_time("save_json_%s" % k, runs, func(): g.save_json())
		_time("save_game_%s" % k, runs, func():
			g._last_sig = 0
			g.save_game())
		_note("save_kb_%s" % k, float(g.save_json().length()) / 1024.0)
		_time("load_game_%s" % k, runs, func(): g.load_game())
		# Away catch-up: 8 hours (the income cap) and a week (markets run).
		g.save_game()
		var back := func():
			g.load_game()
			seed(SEED)
		_time("away_8h_%s" % k, maxi(3, runs / 2), func(): g.apply_offline(8.0 * 3600.0), back)
		_time("away_7d_%s" % k, maxi(3, runs / 2), func(): g.apply_offline(7.0 * 86400.0), back)
		g.load_game()


func _page_frame() -> float:
	## Process time of the next frame (layout, refresh), in ms.
	var a: Array = await _frames(1)
	return float(a[0]) if not a.is_empty() else 0.0


func _bench_page(key: String, make: Callable) -> void:
	## Building a page: new() and add to the tree (its _ready builds it), then
	## the first frame after (layout). The first build also compiles the script
	## (reported as page_first_*); the median is of the rebuilds.
	var holder: Control = main.get("_content") if main.get("_content") != null else root
	var all: Array = []
	var frames: Array = []
	for i in runs + 1:
		var t0 := Time.get_ticks_usec()
		var p: Control = make.call()
		holder.add_child(p)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		var fr: float = await _page_frame()
		if i == 0:
			_note("page_first_" + key, ms)
		else:
			all.append(ms)
			frames.append(fr)
		p.queue_free()
		await process_frame
	_note("page_" + key, median(all))
	_note("page_frame_" + key, median(frames))


func _wants(part: String) -> bool:
	return only.is_empty() or part in only


func _bench_pages() -> void:
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	process_frame.connect(func(): _t_proc = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func():
		if _on and _t_proc > 0:
			_procs.append(float(Time.get_ticks_usec() - _t_proc) / 1000.0))
	_late()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame
	if not cold:
		# The game's warm-up (Lazy.warm, on in the real game): its whole time
		# and the worst frame while it runs (the player keeps playing).
		var t0 := Time.get_ticks_usec()
		Lazy.warm(self, 0.0)
		var fr: Array = []
		_procs = []
		_on = true
		while not Lazy.warm_done():
			await process_frame
		_on = false
		_note("warm_total", float(Time.get_ticks_usec() - t0) / 1000.0)
		var worst := 0.0
		for x in _procs:
			worst = maxf(worst, float(x))
		_note("warm_worst_frame", worst)
	if _wants("pages"):
		await _bench_page("earn", func(): return load("res://scripts/earn_page.gd").new())
		await _bench_page("business", func(): return load("res://scripts/business_page.gd").new())
		await _bench_page("invest", func(): return Lazy.page(Lazy.INVEST_PAGE))
		await _bench_page("items", func(): return Lazy.page(Lazy.ITEMS_PAGE))
		await _bench_page("profile", func(): return Lazy.page(Lazy.PROFILE_PAGE))
		await _bench_page("rebirth", func(): return Lazy.page(Lazy.REBIRTH_PAGE))
		await _bench_page("casino", func(): return Lazy.casino_page())
		await _bench_page("pc_desktop", func(): return Lazy.pc_desktop())
		for app in ["stocks", "miner", "landfall", "tube"]:
			await _bench_page("pc_" + app, func(): return _app_page(app))
		var games := {"slots": ["res://scripts/slots_page.gd", "classic"], "forge": ["res://scripts/forge_page.gd", "forge"],
			"plinko": ["res://scripts/plinko_page.gd", ""], "roulette": ["res://scripts/roulette_page.gd", ""],
			"blackjack": ["res://scripts/blackjack_page.gd", ""]}
		for k in games:
			var path: String = games[k][0]
			var arg: String = games[k][1]
			await _bench_page("game_" + k, func(): return load(path).new(arg) if arg != "" else load(path).new())
	if _wants("draw"):
		await _bench_draw()
	if _wants("live"):
		await _bench_scroll()
		await _bench_live()
		await _bench_plinko()


static func p99(a: Array) -> float:
	var s := a.duplicate()
	s.sort()
	return float(s[mini(s.size() - 1, int(ceil(s.size() * 0.99)) - 1)]) if not s.is_empty() else 0.0


func _bench_draw() -> void:
	## What each screen costs to show: nodes, and draw calls, items and
	## primitives in one drawn frame (the renderer's own counts, the same on
	## any machine), memory, and the slowest frames (p99 of the process time)
	## while the tab opens and while it scrolls.
	var screens := {"earn": 0, "business": 1, "invest": 2, "items": 3, "profile": 4}
	for k in screens:
		# Opening: the frames from the tap on, a few visits.
		var opening: Array = []
		for v in runs:
			main.show_page(0 if int(screens[k]) != 0 else 1)
			for i in 25:
				await process_frame
			_procs = []
			_on = true
			main.show_page(int(screens[k]))
			for i in 25:
				await process_frame
			_on = false
			opening.append_array(_procs)
		_note("open_p99_" + k, p99(opening))
		_draw_info(k, main.page(int(screens[k])))
		var sc: ScrollContainer = null
		for n in (main.page(int(screens[k])) as Node).find_children("*", "ScrollContainer", true, false):
			if (n as Control).is_visible_in_tree() and (n as ScrollContainer).get_v_scroll_bar().max_value > (n as Control).size.y:
				sc = n
				break
		if sc != null:
			var fr: Array = await _frames(150, func(i): sc.scroll_vertical = (i * 23) % 3000)
			_note("scroll_%s" % k, median(fr))
			_note("scroll_p99_%s" % k, p99(fr))
			sc.scroll_vertical = 0
	main.show_page(0)
	for i in 25:
		await process_frame
	var pages := {"rebirth": func(): return Lazy.page(Lazy.REBIRTH_PAGE), "casino": func(): return Lazy.casino_page(),
		"pc_desktop": func(): return Lazy.pc_desktop(), "pc_stocks": func(): return _app_page("stocks"),
		"roulette": func(): return load("res://scripts/roulette_page.gd").new(), "slots": func(): return load("res://scripts/slots_page.gd").new("classic")}
	for k in pages:
		var pg: Control = (pages[k] as Callable).call()
		main._last_push_ms = -1000   # the double-tap guard: a quick bench is no double tap
		main.push(pg, true)
		for i in 40:
			await process_frame
		_draw_info(k, pg)
		main.pop()
		for i in 25:
			await process_frame
	_note("memory_mb", Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	_note("nodes_all", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _draw_info(k: String, pg: Node) -> void:
	RenderingServer.force_draw(false)
	_note("draw_calls_" + k, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_note("draw_items_" + k, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	_note("draw_prims_" + k, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_note("nodes_" + k, float(pg.find_children("*", "", true, false).size()) + 1.0)


func _app_page(app: String) -> Control:
	return Lazy.pc_app(app)


var _t_proc := 0
var _procs: Array = []
var _on := false


func _frames(n: int, each := Callable()) -> Array:
	## Process time (scripts, layout: from the frame's start to drawing) of n
	## frames, uncapped. Drawing is left out: under xvfb it is software GL.
	_procs = []
	_on = true
	for i in n:
		if each.is_valid():
			each.call(i)
		await process_frame
	await process_frame
	_on = false
	return _procs.duplicate()


func _bench_scroll() -> void:
	## The longest list (Business with every company), scrolled a few pixels
	## each frame: median frame time.
	main.show_page(1)
	for i in 20:
		await process_frame
	var sc: ScrollContainer = null
	for n in (main.page(1) as Node).find_children("*", "ScrollContainer", true, false):
		if (n as Control).is_visible_in_tree():
			sc = n
			break
	if sc == null:
		_note("scroll_frame_business", -1.0)
		return
	var fr: Array = await _frames(120, func(i): sc.scroll_vertical = (i * 7) % 4000)
	_note("scroll_frame_business", median(fr))


func _bench_live() -> void:
	## A live frame on Earn and Business, late game (includes Game._process).
	main.show_page(0)
	for i in 20:
		await process_frame
	_note("frame_earn_late", median(await _frames(120)))
	main.show_page(1)
	for i in 20:
		await process_frame
	_note("frame_business_late", median(await _frames(120)))
	main.show_page(0)


func _bench_plinko() -> void:
	## Plinko with the board full (300 balls in the air): frame time.
	var pg: Control = load("res://scripts/plinko_page.gd").new()
	main.get("_content").add_child(pg)
	await process_frame
	var board = pg.get("_board")
	var pm = pg.get("_pm")
	for i in 300:
		var d: Dictionary = pm.drop()
		board.add_ball(d["path"], int(d["slot"]), 1.0, 1.0, false)
	_note("plinko_300_frame", median(await _frames(60)))
	pg.queue_free()
	await process_frame


func _bench_casino_math() -> void:
	var n := 2000
	var sm = load("res://scripts/casino/slot_math.gd").new("classic", SEED)
	_time("round_slots", runs, func():
		for i in n:
			sm.spin(1.0))
	var fm = load("res://scripts/casino/forge_math.gd").new(SEED)
	_time("round_forge", runs, func():
		for i in n / 4:
			fm.base_spin(1.0, false, false))
	var pm = load("res://scripts/casino/plinko_math.gd").new(SEED)
	_time("round_plinko", runs, func():
		for i in n:
			pm.drop())
	var rm = load("res://scripts/casino/roulette_math.gd").new(SEED)
	var bets := [{"type": "red", "arg": null, "amount": 1.0}, {"type": "straight", "arg": 17, "amount": 1.0}]
	_time("round_roulette", runs, func():
		for i in n:
			rm.spin()
			rm.settle(bets, i % 37))
	var bj = load("res://scripts/casino/blackjack_math.gd").new(SEED)
	_time("round_blackjack", runs, func():
		for i in n:
			bj.deal(1.0)
			while not bj.is_over() and bj.can_hit() and int(bj.hand_value(bj.current_hand()["cards"])["total"]) < 17:
				bj.hit()
			if not bj.is_over():
				bj.stand())
	for k in ["round_slots", "round_plinko", "round_roulette", "round_blackjack"]:
		results[k] = results[k] / float(n) * 1000.0
		print("BENCH %-28s %10.3f  (us a round)" % [k, results[k]])
	results["round_forge"] = results["round_forge"] / float(n / 4) * 1000.0
	print("BENCH %-28s %10.3f  (us a round)" % ["round_forge", results["round_forge"]])


func _bench_landfall() -> void:
	var lf = load("res://scripts/pc/landfall/lf_sim.gd")
	for size in ["small", "large"]:
		var all: Array = []
		for r in runs:
			var s = lf.new(SEED + r, "normal", -1, size)
			var t0 := Time.get_ticks_usec()
			for i in 300:
				s.step()
			all.append(float(Time.get_ticks_usec() - t0) / 1000.0 / 300.0)
		_note("landfall_step_%s" % size, median(all))


# ---- check: same results, loose limits ---------------------------------------

# Very loose (several times today's numbers on a busy 4-core CI lane): they
# catch the speed-up being lost, not a slow machine. ms.
const LIMITS := {"load_game_late": 60.0, "page_first_invest": 400.0, "page_first_pc_desktop": 250.0,
	"page_first_game_roulette": 150.0, "page_first_game_blackjack": 150.0}


func _ok(cond: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		fails += 1


func _same_load(label: String, text: String) -> void:
	## The fast load path (no walks for a clean text, number lists skipped by
	## tidy_save) gives exactly what the full walks give.
	var path := "user://bench_same.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_ok(g._read_save(path).is_empty(), "%s: a text that isn't a save reads as nothing" % label)
		return
	var fast: Dictionary = g._read_save(path)
	var clean: bool = g._read_clean
	var full = g._finite(parsed)
	_ok(JSON.stringify(fast) == JSON.stringify(full), "%s: read the same as the full walk (clean %s)" % [label, str(clean)])
	var d1: Dictionary = g._migrate(fast.duplicate(true))
	var d2: Dictionary = g._migrate((full as Dictionary).duplicate(true))
	g._tidy_fast = true
	var n1: int = g.tidy_save(d1)
	var p1: PackedStringArray = g.tidy_fixed.duplicate()
	g._tidy_fast = false
	var n2: int = g.tidy_save(d2)
	var p2: PackedStringArray = g.tidy_fixed.duplicate()
	g._tidy_fast = true
	_ok(n1 == n2 and p1 == p2 and JSON.stringify(d1) == JSON.stringify(d2), "%s: tidy_save puts right the same (%d)" % [label, n1])
	if clean:
		_ok(g.save_problem(d1, true) == g.save_problem(d2, false), "%s: save_problem the same (\"%s\")" % [label, g.save_problem(d2, false)])


func _check_same() -> void:
	var texts := {}
	for f in DirAccess.get_files_at("res://tests/fixtures/saves"):
		if f.ends_with(".json"):
			texts[f] = FileAccess.get_file_as_string("res://tests/fixtures/saves/" + f)
	texts["save_v7.json"] = FileAccess.get_file_as_string("res://tests/fixtures/save_v7.json")
	texts["save_bad_shapes.json"] = FileAccess.get_file_as_string("res://tests/fixtures/save_bad_shapes.json")
	_early()
	texts["early"] = g.save_json()
	_late()
	var late: String = g.save_json()
	texts["late"] = late
	# Damaged on purpose: huge numbers (inf, past the 1e60 limit), and lists
	# with a gap, a word or a record among the prices.
	texts["late, 1e999"] = late.replace("\"cash\":", "\"cash\":1e999,\"x_cash\":")
	texts["late, 5e70"] = late.replace("\"cash\":", "\"cash\":5e70,\"x_cash\":")
	texts["late, 70 digits"] = late.replace("\"cash\":", "\"cash\":" + "9".repeat(70) + ",\"x_cash\":")
	var d: Dictionary = JSON.parse_string(late)
	for k in ["price_hist", "hist_q", "hist_h"]:
		var sym: String = (d[k] as Dictionary).keys()[0]
		d[k][sym][1] = null
		d[k][sym][2] = "x"
		d[k][sym][3] = {"a": 1}
	texts["late, bad lists"] = JSON.stringify(d)
	var d3: Dictionary = JSON.parse_string(late)
	d3["visits"] = [1.0, 2.0, 3.0]   # numbers where records go
	d3["rewards"] = [1.0]
	texts["late, numbers for records"] = JSON.stringify(d3)
	for k in texts:
		_same_load(String(k), String(texts[k]))
	_ok(not g._big_num.search(texts["late, 5e70"]) == null and g._big_num.search(late) == null, "the big-number check: 5e70 seen, a real late save clean")
	# The whole load: the same game with the fast path on and off.
	_late()
	g.save_game()
	g.sim_time = g.now()   # a still clock: both loads see the same moment
	g._tidy_fast = true
	seed(SEED)
	g.load_game()
	var a: Dictionary = g.to_dict()
	g._tidy_fast = false
	seed(SEED)
	g.load_game()
	var b: Dictionary = g.to_dict()
	g._tidy_fast = true
	g.sim_time = -1.0
	var diff: Array = []
	for k in a:
		if JSON.stringify(a[k]) != JSON.stringify(b.get(k)):
			diff.append(k)
	print("  differs: %s" % str(diff))
	_ok(diff.is_empty(), "a late game loads the same with the fast path on and off")
	_ok(not Lazy.warm_wanted(), "no warm-up in a test run (only the real game, with threads)")


func _check_warm() -> void:
	var all := true
	for p in Lazy.WARM:
		var sc = load(String(p))
		if sc == null or not (sc as Script).can_instantiate():
			all = false
			print("  not ready: %s" % p)
	_ok(all, "after the warm-up every page in Lazy.WARM is compiled (%d)" % Lazy.WARM.size())


func _check_limits() -> void:
	for k in LIMITS:
		var v := float(results.get(k, -1.0))
		_ok(v >= 0.0 and v < float(LIMITS[k]), "%s %.1f ms (limit %.0f)" % [k, v, float(LIMITS[k])])


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	var t0 := Time.get_ticks_msec()
	if check:
		_check_same()
	if _wants("state"):
		_bench_state()
	if _wants("casino"):
		_bench_casino_math()
	if _wants("landfall"):
		_bench_landfall()
	if _wants("pages") or _wants("live") or _wants("draw"):
		await _bench_pages()
	print("NOTE  bench took %.1f s" % (float(Time.get_ticks_msec() - t0) / 1000.0))
	if check:
		_check_warm()
		_check_limits()
		print("Failures: %d" % fails)
	if json_out != "":
		var f := FileAccess.open(json_out, FileAccess.WRITE)
		f.store_string(JSON.stringify(results, "\t"))
	quit(1 if fails > 0 else 0)
