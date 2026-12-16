extends SceneTree
## Left open for hours (1.10.x, owner: "keep the game open overnight with the
## auto clicker on"). The real main scene runs with the clock sped up
## (Engine.time_scale, the device clock moved in step), the auto clicker at
## its top level with Keep clicking while idle, and on a PC Keep running when
## idle. Every simulated hour it records memory, objects, nodes, frame time,
## save size and log size; then it checks none of them keeps growing, that
## the game never went away, and that the money paid matches income plus the
## auto clicker's own taps (no drift).
##   $G --headless --path . -s res://tests/soak_test.gd [-- --desktop] [-- --hours=12]
## With --switch (speed pass) the player is there and moves between screens
## every few game minutes instead (every tab or section, pushed pages, a
## company, the casino and a game, the PC's apps), the same checks after.

var fails := 0
var g
var kit
const SPEED := 40.0   # game seconds per real second (each frame's delta is at most 1 s anyway)


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _hours() -> float:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--hours="):
			return float(String(a).trim_prefix("--hours="))
	return 3.0


func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else 0


func _run() -> void:
	Engine.max_fps = 0
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	var desk: bool = bool(kit.desktop)
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.reduce_motion = false
	g.unlock_all()
	g.cash = 3000.0
	g.open_business("shop", "Soak Shop")
	g.cash = 5.0e9
	g.auto_level = Data.AUTO_LEVELS.size()   # the top level: the most taps a second
	g.ui["auto_idle"] = true
	g.desk_stay_on = true
	if OS.get_cmdline_user_args().has("--switch"):
		# Something on every screen: companies, the PC's apps, the casino open.
		for b in g.businesses().slice(1, 5):
			g.open_business(b["id"], String(b["names"][0]))
		g._pc_grant(["stocks", "wallet", "miner", "speed", "notes", "camera", "editor", "tube", "mail"])
		load("res://scripts/pc/pc_boot.gd").shown = true
		for nd in RebirthTree.nodes():
			g.rebirth["nodes"][String(nd["id"])] = true
		g.rebirth["count"] = 3
		g._rb_cache = {}
		g.casino["chips"] = 1.0e6
		g.cash = 5.0e9
	g.recalc()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame
	g.note_input()   # the last click before bed
	var hours := _hours()
	var samples: Array = []
	var taps0 := int(g.counters.get("auto_taps", 0))
	var earned0: float = g.total_earned
	var t_game0: float = g.now()
	var real0 := Time.get_ticks_usec()
	var last := real0
	var next_mark := 0.0
	var frames := 0
	var slow_frames := 0
	var worst_ms := 0.0
	var away := false
	var switch := OS.get_cmdline_user_args().has("--switch")
	var next_switch := 0.0
	var step := 0
	Engine.time_scale = SPEED
	while true:
		await process_frame
		var now_us := Time.get_ticks_usec()
		var real_dt := float(now_us - last) / 1e6
		last = now_us
		frames += 1
		# The device clock runs SPEED times faster too (frames see the same time).
		# A stalled frame on a busy CI runner (0.75 s real is 30 game s, DESK_GAP_S)
		# must not look like the PC sleeping: the clock moves at most 0.5 s real a frame.
		g.test_clock_s += minf(real_dt, 0.5) * (SPEED - 1.0)
		var ms := real_dt * 1000.0
		if frames > 60:
			worst_ms = maxf(worst_ms, ms)
			if ms > 50.0:
				slow_frames += 1
		if switch and g.now() - t_game0 >= next_switch:
			g.note_input()   # someone is playing
			_switch(main, desk, step)
			step += 1
			next_switch += SWITCH_S
		if desk and g.desk_away():
			away = true
		var game_h: float = (g.now() - t_game0) / 3600.0
		if game_h >= next_mark:
			g.save_game()
			samples.append({"h": game_h, "mem": OS.get_static_memory_usage(), "obj": Performance.get_monitor(Performance.OBJECT_COUNT),
				"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
				"save": _file_size(g.SAVE_PATH), "log": _file_size(root.get_node("GameLog").FILE), "frames": frames,
				"taps": int(g.counters.get("auto_taps", 0)) - taps0, "hist": g.history.size()})
			var sm: Dictionary = samples[-1]
			print("SOAK h %.1f mem %.1f MB obj %d nodes %d orphans %d save %d KB log %d KB taps %d history %d frames %d" % [sm["h"], float(sm["mem"]) / 1048576.0,
				int(sm["obj"]), int(sm["nodes"]), int(sm["orphans"]), int(sm["save"]) / 1024, int(sm["log"]) / 1024, int(sm["taps"]), int(sm["hist"]), int(sm["frames"])])
			next_mark += 1.0
		if game_h >= hours:
			break
	Engine.time_scale = 1.0
	var real_s := float(Time.get_ticks_usec() - real0) / 1e6
	var game_s: float = g.now() - t_game0
	print("SOAK %.1f game hours in %.0f s real, %d frames, worst frame %.1f ms, %d over 50 ms" % [game_s / 3600.0, real_s, frames, worst_ms, slow_frames])
	_checks(samples, desk, away, game_s, earned0, taps0)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


const SWITCH_S := 60.0   # game seconds between screen changes (1.5 s real): every screen seen within the first 72 minutes
const PUSHED := ["rebirth_page", "stats_page", "goals_page", "achievements_page", "settings_page", "records_page",
	"news_page", "mergers_page", "head_office_page", "rivals_page", "home_page", "bank_page"]


func _switch(main, desk: bool, step: int) -> void:
	## The next screen in a fixed round: a tab or section, then a pushed
	## page, a company, the casino lobby and a game, a PC app.
	var kit_open: bool = kit.has_open()
	if kit_open:
		kit._stack.back()["close"].call()
	main.set("_last_push_ms", -100000)
	main.set("_last_tab_ms", -100000)
	match step % 6:
		0:
			var tabs: Array = [0, 1, 3, 4] + ([5, 7, 9, 11, 12, 13, 14] if desk else [2])
			main.show_page(int(tabs[(step / 6) % tabs.size()]))
		1:
			main.show_page(0)
			main.push(load("res://scripts/%s.gd" % PUSHED[(step / 6) % PUSHED.size()]).new())
		2:
			main.pop()
			var ids: Array = g.biz.keys()
			main.push(load("res://scripts/business_detail.gd").new(String(ids[(step / 6) % ids.size()])))
		3:
			main.pop()
			if desk:
				main.show_page(main.SEC_CASINO)
			else:
				main.push(Lazy.casino_page())
		4:
			var games := ["neon", "classic", "forge", "roulette", "blackjack", "crash"]
			var lobby = main.page(main.SEC_CASINO) if desk else (main._stack.back() if not main._stack.is_empty() else null)
			if lobby != null and lobby.has_method("_on_game"):
				lobby.call("_on_game", games[(step / 6) % games.size()])
		5:
			if desk:
				main.page(main.SEC_CASINO).call("close_game")
			else:
				while not main._stack.is_empty():
					main.pop()
			var apps := ["stocks", "wallet", "miner", "camera", "editor", "tube", "mail", "notes"]
			main.open_pc(apps[(step / 6) % apps.size()])


func _checks(samples: Array, desk: bool, away: bool, game_s: float, earned0: float, taps0: int) -> void:
	# Growth is judged from the second hour (the first loads pictures and fonts).
	var a: Dictionary = samples[mini(1, samples.size() - 1)]
	var b: Dictionary = samples[-1]
	var span := maxf(0.5, float(b["h"]) - float(a["h"]))
	var mem_mb_h := (float(b["mem"]) - float(a["mem"])) / 1048576.0 / span
	_ok(mem_mb_h < 2.0, "memory stays flat (%.2f MB an hour after the first)" % mem_mb_h)
	var obj_h := (float(b["obj"]) - float(a["obj"])) / span
	_ok(obj_h < 200.0, "objects stay flat (%.0f an hour)" % obj_h)
	_ok(float(b["nodes"]) - float(a["nodes"]) < 200.0 and int(b["orphans"]) < 50, "nodes stay flat (%d to %d, %d orphans)" % [int(a["nodes"]), int(b["nodes"]), int(b["orphans"])])
	_ok(int(b["save"]) < 2 * maxi(int(a["save"]), 50000), "the save stays small (%d KB to %d KB)" % [int(a["save"]) / 1024, int(b["save"]) / 1024])
	_ok(int(b["log"]) <= root.get_node("GameLog").MAX_BYTES + 20000, "the log stays under its cap (%d KB)" % (int(b["log"]) / 1024))
	if desk:
		_ok(not away, "a PC with Keep running when idle never went away while open")
	# The auto clicker clicked all night, at the slow idle pace (Data.AUTO_IDLE_RATE).
	var taps := int(g.counters.get("auto_taps", 0)) - taps0
	var want := game_s * Data.AUTO_IDLE_RATE
	_ok(taps >= want * 0.9, "the auto clicker kept clicking while idle (%d taps, at least %d)" % [taps, int(want * 0.9)])
	_ok(taps <= want * 1.1 + Data.AUTO_IDLE_S * float(Data.AUTO_LEVELS[-1][1]), "at its slow idle pace (%d taps in %.1f h)" % [taps, game_s / 3600.0])
	# No drift: what was earned is about income plus the auto taps. Income
	# moves a little (twists, rent), so the check is loose but catches double pay.
	var earned: float = g.total_earned - earned0
	var expect: float = g.income_per_hour * game_s / 3600.0 + float(taps) * g.tap_value() * Data.AUTO_TAP_SHARE
	_ok(is_finite(earned) and earned > expect * 0.6 and earned < expect * 1.6, "money paid matches income and auto taps (%s against about %s)" % [g.money_short(earned), g.money_short(expect)])
	_ok(is_finite(g.cash) and g.cash >= 0.0, "cash is a real number (%s)" % g.money_short(g.cash))
