extends "res://tests/pacing_sim.gd"
## Fun probe: the pacing robot, watched. It plays exactly as pacing_sim.gd
## (same seed, same calls, same results) and only reads the game to print
## one "FUN {json}" line per visit and a "FUNEND {json}" summary.
##   SIM_REBIRTH=rate godot --headless --path game -s res://tests/fun_probe.gd -- 60
## tools/fun_score.py runs it and turns the lines into the measured half of
## the fun score (docs/FUN_SCORE.md). Nothing here may change the game: it
## connects to signals, reads state and calls read-only helpers.

var fp_pending := {}          # beats seen since the last flush: kind -> count
var fp_visit := {}            # the open visit's record
var fp_seen := {}             # first-ever keys: key -> day first seen
var fp_new_days: Array = []   # day of every first-ever key, in order
var fp_play := 0.0            # play seconds so far
var fp_steps0 := 0
var fp_last_t := 0.0
var fp_earned0 := 0.0
var fp_src := {"companies": 0.0, "dividends": 0.0, "rent": 0.0, "mining": 0.0, "videos": 0.0, "landfall": 0.0, "casino": 0.0}
var fp_vid0 := 0.0
var fp_lf0 := 0.0
var fp_gam0 := 0.0
var fp_hab0 := 0
var fp_sun0 := 0
var fp_goals := 0
var fp_visits := 0


func _run() -> void:
	var game = root.get_node("Game")
	game.goal_done.connect(func(scope, _t, _r): _fp_beat("goal_" + String(scope)); fp_goals += 1)
	game.goal_done.connect(func(scope, t, _r): if String(scope) == "plan": _fp_new("plan:" + String(t)))   # a plan's step the first time it is done
	game.rival_beaten.connect(func(i): _fp_beat("rival"); _fp_new("rival:%d" % int(i)))
	game.expansion_done.connect(func(id, st): _fp_beat("expansion"); _fp_new("stage:%s:%d" % [id, int(st)]))
	game.unlock_opened.connect(func(id): _fp_beat("unlock"); _fp_new("unlock:" + String(id)))
	game.secret_found.connect(func(n, _p): _fp_beat("secret"); _fp_new("secret:" + String(n)))
	await super._run()
	_fp_end()


func _fp_day() -> float:
	return (g.sim_time - g.started_at) / 86400.0 if g != null else 0.0


func _fp_beat(kind: String) -> void:
	fp_pending[kind] = int(fp_pending.get(kind, 0)) + 1


func _fp_new(key: String) -> void:
	if fp_seen.has(key):
		return
	var d := _fp_day()
	fp_seen[key] = d
	fp_new_days.append(d)
	_fp_beat("first")


func _fp_scan() -> void:
	## First-ever things the signals don't cover, and per-run beats.
	var before := fp_new_days.size()
	for id in g.biz.keys():
		_fp_new("biz:" + String(id))
	for id in g.mergers.keys():
		_fp_new("merger:" + String(id))
	for id in g.props.keys():
		_fp_new("prop:" + String(id))
	for id in g.items.keys():
		_fp_new("item:" + String(id))
	for id in g.synergies.keys():
		_fp_new("synergy:" + String(id))
	for id in g.upgrades.keys():
		_fp_new("office:" + String(id))
	for id in g.achieved.keys():
		_fp_new("ach:" + String(id))
	for id in (g.rebirth.get("nodes", {}) as Dictionary).keys():
		_fp_new("node:" + String(id))
	if "mega" in g:
		for k in (g.get("mega") as Dictionary).keys():
			var m = g.get("mega")[k]
			if m is Dictionary:
				_fp_new("mega:%s:%d" % [String(k), int(m.get("stage", 0))])
	var _n := fp_new_days.size() - before


func _fp_sources() -> void:
	## Splits what was earned since the last look by where it came from.
	var e: float = g.total_earned - fp_earned0
	var vid: float = g.video_earned() if videos_on else 0.0
	var lf: float = float(lf_log["pay"]) + float(lf_log["bonus"])
	var dv := maxf(0.0, vid - fp_vid0)
	var dl := maxf(0.0, lf - fp_lf0)
	var dg := maxf(0.0, gamble_net - fp_gam0)
	fp_vid0 = vid
	fp_lf0 = lf
	fp_gam0 = gamble_net
	fp_earned0 = g.total_earned
	if e <= 0.0:
		return
	fp_src["videos"] += dv
	fp_src["landfall"] += dl
	fp_src["casino"] += dg
	var rest := maxf(0.0, e - dv - dl - dg)
	var p: Dictionary = g._income_parts
	var rb := float(p.get("biz", 0.0))
	var rd := float(p.get("div", 0.0))
	var rr := float(p.get("rent", 0.0))
	var rm: float = g.mining_value_per_hour()
	var tot := rb + rd + rr + rm
	if tot <= 0.0:
		fp_src["companies"] += rest
		return
	fp_src["companies"] += rest * rb / tot
	fp_src["dividends"] += rest * rd / tot
	fp_src["rent"] += rest * rr / tot
	fp_src["mining"] += rest * rm / tot


func _fp_habits() -> int:
	var n := 0
	for k in habit_log.keys():
		n += int(habit_log[k])
	return n + int(vid_log["claimed"]) + int(lf_log["matches"])


func _fp_choice() -> Array:
	## [options within 20% of the best payback, options in all]: distinct
	## companies or office buys affordable now or within an hour of income.
	var lim: float = g.cash + maxf(0.0, g.income_per_hour)
	var opts: Array = g._smart_options(lim)
	var best := INF
	for o in opts:
		best = minf(best, float(o[0]))
	var near := {}
	var all := {}
	for o in opts:
		var key := "%s:%s" % [String(o[1]), String(o[2])]
		all[key] = true
		if is_finite(best) and float(o[0]) <= best * 1.2:
			near[key] = true
	return [near.size(), all.size()]


func _fp_two_ways() -> bool:
	## Next would show two directions now, rewards aside (Game._next_pair).
	var rw: Array = g.rewards
	g.rewards = []
	var on: bool = g._work_out_next_step().has("pair")
	g.rewards = rw
	return on


func _session(visit_s: float) -> void:
	if g.started_at > 0.0 and fp_earned0 == 0.0:
		fp_earned0 = g.total_earned
		fp_last_t = g.sim_time
	_fp_scan()   # things that finished while away are seen on this visit
	var ch := _fp_choice()
	var away_h: float = (g.sim_time - fp_last_t) / 3600.0 if fp_visits > 0 else 0.0
	fp_visit = {"day": snappedf(_fp_day(), 0.001), "run": run, "play_min": snappedf(fp_play / 60.0, 0.01), "len_min": snappedf(visit_s / 60.0, 0.01),
		"near": ch[0], "opts": ch[1], "two": _fp_two_ways(), "away_h": snappedf(away_h, 0.01), "inc_h": g.income_per_hour,
		"away_earned": g.total_earned - fp_earned0 if fp_visits > 0 else 0.0}
	fp_steps0 = _steps()
	fp_hab0 = _fp_habits()
	fp_sun0 = g.sun_count
	fp_goals = 0
	var pend := fp_pending.duplicate()
	fp_pending = {}
	super._session(visit_s)
	fp_visit["two_end"] = _fp_two_ways()
	fp_pending.merge(pend)
	fp_play += visit_s
	fp_visits += 1


func _milestones() -> void:
	super._milestones()
	if fp_visit.is_empty():
		return
	_fp_scan()
	_fp_sources()
	var beats := 0
	for k in fp_pending.keys():
		beats += int(fp_pending[k])
	fp_visit["beats"] = beats
	fp_visit["first"] = int(fp_pending.get("first", 0))
	fp_visit["kinds"] = fp_pending.duplicate()
	fp_visit["steps"] = maxi(0, _steps() - fp_steps0)
	fp_visit["chores"] = maxi(0, _fp_habits() - fp_hab0) + maxi(0, g.sun_count - fp_sun0) + fp_goals
	fp_visit["day_end"] = snappedf(_fp_day(), 0.001)
	fp_visit["run_end"] = run
	print("FUN " + JSON.stringify(fp_visit))
	fp_visit = {}
	fp_pending = {}
	fp_last_t = g.sim_time


func _fp_end() -> void:
	print("FUNEND " + JSON.stringify({"src": fp_src, "first_keys": fp_seen.size(), "last_first_day": fp_new_days.back() if not fp_new_days.is_empty() else 0.0,
		"first_days": fp_new_days, "seen": fp_seen, "visits": fp_visits, "play_h": fp_play / 3600.0, "rebirths": g.rebirths(), "tree": g.tree_owned_count(),
		"completion": g.completion(), "habits": habit_log, "lf": lf_log}))
