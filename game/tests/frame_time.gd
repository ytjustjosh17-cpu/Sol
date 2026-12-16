extends SceneTree
## Frame time on the busiest screens, not capped by frame pacing (speed
## pass after 1.11.4; TESTING.md "Speed numbers"). The game runs every frame
## flat out (no frame cap, no vsync, low-processor mode off, so every frame
## is drawn) in a late-game state with the auto clicker on, and each screen
## is timed over FRAMES frames after a settle: the whole frame (wall time
## between frames) and the engine's own process time (scripts, tweens, GUI
## layout; Performance.TIME_PROCESS). Prints mean, p50, p95 and the worst
## frame in ms, and the nodes processing every frame on that screen.
##   xvfb-run -a $G --path . -s res://tests/frame_time.gd [-- --desktop]
## Headless works too (no drawing then: process time only).

const FRAMES := 600
var g
var kit
var main
var desk := false
var _on := false
var _t_proc := 0
var _t_pre := 0
var _procs: Array = []
var _draws: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _setup() -> void:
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
	g._pc_grant(["stocks", "wallet", "miner", "speed", "notes", "camera", "editor", "tube", "mail"])
	load("res://scripts/pc/pc_boot.gd").shown = true
	for st in Data.STOCKS.slice(0, 6):
		g.cash = 1.0e30
		g.buy_asset("share", st[0], 1.0e9)
	for c in Data.COINS.slice(0, 4):
		g.cash = 1.0e30
		g.buy_asset("coin", c[0], 1.0e9)
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true
	g.rebirth["count"] = 3
	g._rb_cache = {}
	g.casino["chips"] = 1.0e9
	g.auto_level = Data.AUTO_LEVELS.size()
	g.cash = 1.0e15
	g.recalc()


func _measure(label: String) -> void:
	for i in 90:
		await process_frame
	var walls: Array = []
	_procs = []
	_draws = []
	_on = true
	var t0 := Time.get_ticks_usec()
	for i in FRAMES:
		await process_frame
		var t1 := Time.get_ticks_usec()
		walls.append(float(t1 - t0) / 1000.0)
		t0 = t1
	_on = false
	var procs := _procs
	var busy := {}
	for n in root.find_children("*", "", true, false):
		if n.is_processing() and n.get_script() != null and (not (n is CanvasItem) or (n as CanvasItem).is_visible_in_tree()):
			var k := String((n.get_script() as Script).resource_path.get_file())
			busy[k] = int(busy.get(k, 0)) + 1
	print("%-22s frame mean %6.2f p50 %6.2f p95 %6.2f max %7.2f | process mean %6.2f p95 %6.2f max %6.2f | draw %6.2f, %d calls | nodes %d | processing %s" % [label,
		_mean(walls), _pct(walls, 0.5), _pct(walls, 0.95), _pct(walls, 1.0), _mean(procs), _pct(procs, 0.95), _pct(procs, 1.0), _mean(_draws), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), str(busy)])


static func _mean(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += float(x)
	return s / maxf(1.0, float(a.size()))


static func _pct(a: Array, p: float) -> float:
	var s := a.duplicate()
	s.sort()
	return float(s[clampi(int(round(p * float(s.size() - 1))), 0, s.size() - 1)])


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = bool(kit.desktop)
	_setup()
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Process time: from the frame's start (process_frame comes before every
	# node's _process) to the moment drawing starts; draw: until it ends.
	process_frame.connect(func(): _t_proc = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func():
		_t_pre = Time.get_ticks_usec()
		if _on and _t_proc > 0:
			_procs.append(float(_t_pre - _t_proc) / 1000.0))
	RenderingServer.frame_post_draw.connect(func():
		if _on and _t_pre > 0:
			_draws.append(float(Time.get_ticks_usec() - _t_pre) / 1000.0))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	print("NOTE  %s, %s" % ["computer" if desk else "phone", str(root.get_visible_rect().size)])
	await _measure("Earn")
	main.show_page(1)
	await _measure("Business")
	if desk:
		main.show_page(main.SEC_PROPERTY)
		await _measure("Property")
		main.show_page(main.SEC_PC)
		await _measure("PC desktop")
		main.show_page(main.SEC_CASINO)
		await _measure("Casino lobby")
		main.page(main.SEC_CASINO)._on_game("neon")
		await _measure("Neon Reef")
	else:
		main.show_page(2)
		await _measure("Invest")
		main.open_pc()
		await _measure("PC desktop")
		main.show_page(0)
		var lobby := Lazy.casino_page()
		main.push(lobby)
		await _measure("Casino lobby")
		main.set("_last_push_ms", -100000)
		lobby.call("_on_game", "neon")
		await _measure("Neon Reef")
	quit(0)
