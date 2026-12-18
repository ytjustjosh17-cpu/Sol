extends SceneTree
## Landfall's balance tool (1.11): player bots play many seeded matches and
## it prints win rates and how the matches went. Not a suite (no _test name).
##   $G --headless --path game -s res://tests/landfall_bots.gd -- --n=300 --diff=easy --style=casual
## With no --diff or --style it plays every difficulty and style.
## --seed=N starts the seeds elsewhere (default 1000). --size=small|large picks
## the map (default small; both: --size=small,large).
##
## Columns: win (1st), top2, out (knocked out), early (over before 60 s),
## lead (the steady leader changed at least once after 60 s), still (matches
## that hit the timer with under 2% of the land moving in the last 2 minutes),
## end (average end time), ms (per match).

var Sim: GDScript
var Bot: GDScript


func _initialize() -> void:
	var n := 300
	var diffs := ["easy", "normal", "hard"]
	var styles := ["casual", "cautious", "greedy", "eager", "skilled"]
	var seed0 := 1000
	var trace := false
	var tune := {}
	var sizes := ["small"]
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--n="):
			n = int(s.get_slice("=", 1))
		elif s.begins_with("--diff="):
			diffs = Array(s.get_slice("=", 1).split(","))
		elif s.begins_with("--style="):
			styles = Array(s.get_slice("=", 1).split(","))
		elif s.begins_with("--size="):
			sizes = Array(s.get_slice("=", 1).split(","))
		elif s.begins_with("--seed="):
			seed0 = int(s.get_slice("=", 1))
		elif s.begins_with("--tune="):
			for kv in s.get_slice("=", 1).split(","):
				var v := kv.get_slice(":", 1)
				tune[kv.get_slice(":", 0)] = (v == "true") if v in ["true", "false"] else float(v)
		elif s.begins_with("--trace"):
			trace = true
	Sim = load("res://scripts/pc/landfall/lf_sim.gd")
	Bot = load("res://scripts/pc/landfall/lf_player_bot.gd")
	Sim.set("tune", tune)
	if trace:
		_trace(String(diffs[0]), String(styles[0]), seed0, String(sizes[0]))
		quit(0)
		return
	print("size  diff    style     n    win   top2  out   early lead  still end   ms")
	for sz in sizes:
		for d in diffs:
			for st in styles:
				var r := run(String(d), String(st), n, seed0, String(sz))
				print("%-5s %-7s %-8s %4d  %4.0f%% %4.0f%% %3.0f%%  %3.0f%%  %3.0f%%  %3.0f%%  %4.0fs %4.0f" % [sz, d, st, n,
					r.win * 100.0, r.top2 * 100.0, r.out * 100.0, r.early * 100.0, r.lead * 100.0, r.still * 100.0, r.end, r.ms])
	quit(0)


static func play(Sim_: GDScript, Bot_: GDScript, diff: String, style: String, seed: int, size := "small") -> Dictionary:
	var sim = Sim_.new(seed, diff, -1, size)
	var bot = Bot_.new(style, seed)
	var stable := 0
	var cand := 0
	var run_n := 0
	var changes := 0
	var late_moves := 0
	while not sim.over():
		bot.act(sim)
		sim.step()
		var dirty: PackedInt32Array = sim.take_dirty()
		if sim.tick > sim.match_ticks() - 1200:
			late_moves += dirty.size()
		if sim.tick % 50 == 0 and sim.tick >= 600:
			var ld: int = sim.leader()
			if ld == cand:
				run_n += 1
			else:
				cand = ld
				run_n = 1
			if run_n == 3 and cand != stable:
				if stable != 0:
					changes += 1
				stable = cand
	var res: Dictionary = sim.result()
	res["changes"] = changes
	res["late"] = late_moves
	res["end"] = sim.elapsed()
	res["land"] = sim.land_cells()
	return res


func run(diff: String, style: String, n: int, seed0: int, size := "small") -> Dictionary:
	var win := 0
	var top2 := 0
	var out := 0
	var early := 0
	var lead := 0
	var still := 0
	var timed := 0
	var end_sum := 0.0
	var t0 := Time.get_ticks_usec()
	for k in n:
		var r := play(Sim, Bot, diff, style, seed0 + k, size)
		if int(r.place) == 1 and not bool(r.out):
			win += 1
		if int(r.place) <= 2 and not bool(r.out):
			top2 += 1
		if bool(r.out):
			out += 1
		if float(r.end) < 60.0:
			early += 1
		if int(r.changes) > 0:
			lead += 1
		if String(r.reason) == "time":
			timed += 1
			if int(r.late) < int(r.land) * 0.02:
				still += 1
		end_sum += float(r.end)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	return {"win": float(win) / n, "top2": float(top2) / n, "out": float(out) / n, "early": float(early) / n,
		"lead": float(lead) / n, "still": float(still) / maxf(1.0, timed), "end": end_sum / n, "ms": ms}


## --trace: one match, a line every 10 s (cells/troops/cap per player).
func _trace(diff: String, style: String, seed: int, size := "small") -> void:
	var sim = Sim.new(seed, diff, -1, size)
	var bot = Bot.new(style, seed)
	print("land ", sim.land_cells(), " players ", sim.player_count())
	for p in range(1, sim.player_count() + 1):
		print("  ", p, " ", sim.players[p].name, " ", sim.players[p].kind)
	while not sim.over():
		bot.act(sim)
		sim.step()
		sim.take_dirty()
		for e in sim.events():
			if e.t != "lead":
				print("    t=%.1f %s" % [sim.elapsed(), str(e)])
		if sim.tick % 100 == 0:
			var line := "t=%3d n=%3d " % [int(sim.elapsed()), sim.neutral_left()]
			for p in range(1, sim.player_count() + 1):
				line += "| %d:%3d %4.0f/%4.0f %s%s " % [p, sim.cells(p), sim.troops(p), sim.cap(p), str(sim.attacks_of(p).size()), str(sim.buildings_of(p).values())]
			line += " in1=%.0f hit=%d" % [sim.incoming(1), sim.last_hit_by(1)]
			print(line)
	print(sim.result())
