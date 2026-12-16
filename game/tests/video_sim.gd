extends SceneTree
## Video views and pay, seeded (1.11.4; BALANCE.md "1.11.4: videos").
##   godot --headless --path . -s res://tests/video_sim.gd
## For each channel size (0, 100, 1,000, 5,000 and 50,000 subscribers) it
## makes SIM_N edited videos (seeded topics, lengths and qualities 50 to 90),
## picks the upload screen's best reach (Game.best_reach) and reads what the
## game would fix: views (the middle x the video's seeded luck x its viral
## roll, as upload_video does) and pay (Game.views_pay of those views, no
## soft limit: a first upload of the day with no other video money). It
## prints the median and the 90th percentile of views and of pay (hours of
## reward income), then checks: equal views pay the same at every size;
## 5,000 subscribers beat 1,000 for the same video, and for most pairs of
## random videos; pay never passes the cap. No starter boost (a channel past
## its first 20 uploads).

const SUBS := [0.0, 100.0, 1000.0, 5000.0, 50000.0]
const SIM_N := 400
var fails := 0
var g


func _initialize() -> void:
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


static func _pct(a: Array, p: float) -> float:
	var s := a.duplicate()
	s.sort()
	return float(s[clampi(int(floor(p * float(s.size() - 1))), 0, s.size() - 1)])


func _video(id: int, rng: RandomNumberGenerator) -> Dictionary:
	var topic := String(Data.VID_TOPICS[rng.randi() % Data.VID_TOPICS.size()])
	var v := {"id": id, "topic": topic, "len": 1 + rng.randi() % 3, "rec_q": 0, "q": rng.randi_range(50, 90),
		"state": "edited", "title_i": 0, "thumb_i": 0, "title": "", "trend": false, "viral": false, "sponsor": 0}
	for k in g.VID_NUMS:
		v[k] = 1.0 if k in ["vx", "sb", "lk"] else 0.0
	v["rec_q"] = int(v["q"])
	return v


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	g.reset_game(true)
	g.started_at = 1.7e9   # a fixed game, so every seeded roll is the same each run
	g.cash = 1.0e6
	g.open_business("shop", "Sam's Shop")   # some income, so pay reads in hours of it
	g.recalc()
	g.channel["boost_n"] = Data.VID_START_BOOST.size()   # past the starter boost
	var inc: float = maxf(1.0, g.reward_income())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var vids: Array = []
	for i in SIM_N:
		vids.append(_video(900000 + i, rng))
	g.videos = vids
	var views_at := {}
	print("subs      views p50   views p90   pay p50 (h)   pay p90 (h)   viral")
	for s in SUBS:
		g.channel["subs"] = s
		var vs: Array = []
		var ps: Array = []
		var vir := 0
		for v in vids:
			var id := int(v["id"])
			var b: Array = g.best_reach(id)
			var pre: Dictionary = g.upload_preview(id, int(b[0]), int(b[1]))
			var vx: float = g._viral_x(id, float(pre["viral"]))
			if vx > 1.0:
				vir += 1
			var pot: float = float(pre["views"]) * g.video_luck(id) * vx
			vs.append(pot)
			ps.append(g.views_pay(pot, int(v["len"]), 1.0) / inc)
		views_at[s] = vs
		print("%-9s %-11s %-11s %-13s %-13s %d%%" % [g.group(int(s)), g.group(int(_pct(vs, 0.5))), g.group(int(_pct(vs, 0.9))),
			"%.3f" % _pct(ps, 0.5), "%.3f" % _pct(ps, 0.9), int(round(100.0 * float(vir) / float(SIM_N)))])
	# Equal views, equal pay, whatever the subscribers.
	var same := true
	var p0 := {}
	for s in SUBS:
		g.channel["subs"] = s
		p0[s] = g.views_pay(5000.0, 2, 1.0)
	for s in SUBS:
		same = same and absf(float(p0[s]) - float(p0[0.0])) < 0.01
	_ok(same, "equal views pay the same at every channel size (5,000 Normal views pay %s)" % g.money_short(float(p0[0.0])))
	# 5,000 subscribers beat 1,000: always for the same video, and usually for random pairs.
	var a: Array = views_at[1000.0]
	var b2: Array = views_at[5000.0]
	var same_vid := true
	for i in SIM_N:
		same_vid = same_vid and float(b2[i]) > float(a[i])
	var wins := 0
	for i in SIM_N:
		if float(b2[i]) > float(a[(i * 7 + 3) % SIM_N]):
			wins += 1
	_ok(same_vid, "the same video gets more views at 5,000 subscribers than at 1,000")
	_ok(float(wins) / float(SIM_N) >= 0.6, "5,000 subscribers usually beat 1,000 for random videos (%d%%)" % int(round(100.0 * float(wins) / float(SIM_N))))
	var cap := true
	for v in vids:
		var rr := float(Data.VID_LENGTHS[int(v["len"]) - 1]["rpm"])
		var bv := 10.0 * Data.VID_PAY_CAP_H / Data.VID_RPM_H * 1000.0   # raw 10 times the length's cap
		var okc: bool = g.views_pay(bv, int(v["len"]), 1.0) <= inc * Data.VID_PAY_CAP_H * rr * (1.0 + Data.VID_PAY_TAIL * log(11.0)) + 0.01
		cap = cap and okc
	_ok(cap, "past the bend pay grows slowly: 10 times the cap's views pay under %.2f x the cap" % (1.0 + Data.VID_PAY_TAIL * log(11.0)))
	# Effort still pays at 50,000 subscribers: Long over Short, quality 90 over 50 (same video id, so the same luck).
	g.channel["subs"] = 50000.0
	var vt: Dictionary = vids[0]
	var row := []
	for ln in [1, 3]:
		for q in [50, 90]:
			vt["len"] = ln
			vt["q"] = q
			var pr: Dictionary = g.upload_preview(int(vt["id"]), 0, 1)
			row.append(g.views_pay(float(pr["views"]), ln, 1.0) / inc)
	print("50,000 subs, pay (h): Short q50 %.2f, Short q90 %.2f, Long q50 %.2f, Long q90 %.2f" % row)
	_ok(float(row[3]) > float(row[2]) and float(row[2]) > float(row[1]) and float(row[1]) > float(row[0]), "at 50,000 subscribers a Long beats a Short and better quality pays more")
	g.videos = []
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)
