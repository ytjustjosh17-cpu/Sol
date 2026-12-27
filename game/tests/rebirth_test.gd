extends SceneTree
## The rebirth tree (1.4: 600+ upgrades) and its map.
##   godot --headless --path . -s res://tests/rebirth_test.gd
## Tree: the 1.2 nodes are unchanged (fixtures/rebirth_tree_v12.json: id,
## kind, price, effect, place; links may only gain), every node is reachable,
## no node is cheaper than the node it is reached from, effects are whole
## percents, capped stats stay at their caps, nodes keep apart and no two
## links cross. Map: states follow the save, hit tests, search, minimap,
## zoom at the pointer, the whole tree fits, off-screen tiles are hidden.

var fails := 0
var g


func _initialize() -> void:
	create_timer(170.0).timeout.connect(func():
		print("FAIL  timed out")
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	_tree()
	await _map()
	await _fixes_d()
	_words_match()
	_cap_words()
	await _plan_words()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# a1 M13 (1.5.x): three keystones trimmed so each stat adds up to its cap.
const M13_TRIMS := {"soul_a6": {"rbp": 0.11}, "time_b6": {"speed": 0.14}, "start_b6": {"level": 8.0}}


func _tree() -> void:
	var ns: Array = RebirthTree.nodes()
	_ok(ns.size() - 1 >= 600, "the tree has 600+ upgrades (%d)" % (ns.size() - 1))
	var ids := {}
	var names := {}
	var total := 0
	for n in ns:
		ids[String(n["id"])] = true
		total += int(n["cost"])
	_ok(ids.size() == ns.size(), "node ids are unique")
	# Old nodes: saves store ids, and RBP left is earned minus the prices of
	# owned nodes, so an old node's place never moves and its price never goes
	# up (1.5.x, owner: the whole tree in 2 to 3 months, so prices came down;
	# what was paid over the new price comes back as free RBP). Its effect
	# never moves either, but for 1.5.x's three trims to the caps (a1 M13).
	var old: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/rebirth_tree_v12.json"))
	var changed: Array = []
	for o in old:
		var n := RebirthTree.node(String(o["id"]))
		var fx_ok: bool = JSON.stringify(n.get("fx", {})) == JSON.stringify(o["fx"]) or (M13_TRIMS.has(String(o["id"])) and JSON.stringify(n.get("fx", {})) == JSON.stringify(M13_TRIMS[String(o["id"])]))
		if n.is_empty() or String(n["kind"]) != String(o["kind"]) or int(n["cost"]) > int(o["cost"]) * 10 \
				or not fx_ok \
				or absf(float(n["x"]) - float(o["x"])) > 0.1 or absf(float(n["y"]) - float(o["y"])) > 0.1:
			changed.append(String(o["id"]))
			continue
		for l in o["links"]:
			if not (n["links"] as Array).has(String(l)):
				changed.append(String(o["id"]) + " lost " + String(l))
	_ok(old.size() == 230 and changed.is_empty(), "the 230 nodes of 1.2 keep id, kind, effect, place and links, and never cost more %s" % str(changed.slice(0, 5)))
	# New names: none repeats (the old generic ones may).
	var dup: Array = []
	var old_ids := {}
	for o in old:
		old_ids[String(o["id"])] = true
	for n in ns:
		if old_ids.has(String(n["id"])):
			continue
		var nm := String(n["name"])
		if names.has(nm):
			dup.append(nm)
		names[nm] = true
	_ok(dup.is_empty(), "every new node has its own name %s" % str(dup.slice(0, 5)))
	# Cheapest path from the centre: every node reachable, and none cheaper
	# (per small node) than the node it is reached from.
	var best := {"core": 0}
	var par := {}
	var todo := ["core"]
	while not todo.is_empty():
		todo.sort_custom(func(a, b): return int(best[a]) < int(best[b]))
		var cur: String = todo.pop_front()
		for l in RebirthTree.node(cur)["links"]:
			var c: int = int(best[cur]) + int(RebirthTree.node(String(l))["cost"])
			if not best.has(l) or c < int(best[l]):
				best[l] = c
				par[l] = cur
				todo.append(String(l))
	_ok(best.size() == ns.size(), "every node can be reached from Sol (%d of %d)" % [best.size(), ns.size()])
	var mult := {"small": 1.0, "notable": 2.0, "key": 4.0}
	var cheap: Array = []
	for n in ns:
		var id := String(n["id"])
		if old_ids.has(id) or not par.has(id) or int(n["cost"]) >= Data.RBP_NODE_MAX:   # at the ceiling every kind costs the same
			continue
		var pn := RebirthTree.node(String(par[id]))
		if not mult.has(String(pn["kind"])):
			continue
		if float(n["cost"]) / float(mult[n["kind"]]) + 0.5 < float(pn["cost"]) / float(mult[pn["kind"]]):
			cheap.append(id)
	_ok(cheap.is_empty(), "no new node is cheaper than the node it hangs from %s" % str(cheap.slice(0, 5)))
	# 1.5.x (owner): the whole tree in weeks, not days, for the pacing robot
	# (1.11.x square-root points: prices x RBP_TREE_X, about 29,000 in all;
	# 1.12 owner: dearer further out, x RBP_DEPTH_G a step, about 274,000 with the ceiling:
	# half the tree in about two months of play, the whole of it a long goal).
	# The climb with distance stops at Data.RBP_NODE_MAX; a dearer node bought
	# before gives the difference back, and the rebirth target stays put.
	var top := 0
	var uncapped := 0
	for n in RebirthTree.nodes():
		top = maxi(top, int(n["cost"]))
		uncapped += maxi(1 if int(n["cost"]) > 0 else 0, roundi(float(n["base_cost"]) * Data.RBP_TREE_X * pow(Data.RBP_DEPTH_G, maxf(0.0, float(n.get("depth", 1)) - 1.0)))) if int(n["cost"]) > 0 else 0
	_ok(top == Data.RBP_NODE_MAX and RebirthTree.depth_price(10.0, 5) > RebirthTree.depth_price(10.0, 4), "prices climb with distance, up to %d" % top)
	var keep_r: Dictionary = g.rebirth.duplicate(true)
	for n in RebirthTree.nodes():
		g.rebirth["nodes"][String(n["id"])] = true
	g.rebirth["mastery"] = {}
	g.rebirth["earned"] = uncapped   # exactly what the whole tree cost before
	g._rb_cache = {}
	_ok(uncapped > total and g.rbp_free() == uncapped - total and int(g.rebirth["earned"]) == uncapped, "a tree bought at the old prices has %d points back" % (uncapped - total))
	g.rebirth = keep_r
	g._rb_cache = {}
	_ok(total > 200000 and total < 400000, "the whole tree is a long goal: half in about two months (%d RBP)" % total)
	# Effects: whole percents (describe() shows whole percents), and the
	# capped stats gain nothing new.
	var tot := {}
	var bad_fx: Array = []
	for n in ns:
		for k in (n["fx"] as Dictionary).keys():
			var v := float(n["fx"][k])
			tot[k] = float(tot.get(k, 0.0)) + v
			if not old_ids.has(String(n["id"])) and k in ["income", "rent", "div", "all", "mine", "stake", "tap", "crit", "deals"] and absf(v * 100.0 - round(v * 100.0)) > 0.001:
				bad_fx.append(String(n["id"]))
			if not old_ids.has(String(n["id"])) and k in ["start", "level", "speed", "rbp", "sun", "casino", "critx", "mgr0"]:
				bad_fx.append(String(n["id"]) + " " + String(k))
	_ok(bad_fx.is_empty(), "new effects are whole percents and skip the capped stats %s" % str(bad_fx.slice(0, 5)))
	_ok(float(tot.get("deals", 0.0)) <= 0.5001 and float(tot.get("away", 0.0)) <= 15.0 and float(tot.get("start", 0.0)) == 20.0,
		"deals stop at their 50%% cap, away at +15 h, start unchanged (%.2f, %.2f, %.1f)" % [tot.get("deals", 0.0), tot.get("away", 0.0), tot.get("start", 0.0)])
	_ok(1.0 + float(tot["income"]) + float(tot["all"]) < 14.0, "a full tree multiplies company income by under 14 (%.2f)" % (1.0 + float(tot["income"]) + float(tot["all"])))
	# Geometry: nodes keep apart, links never cross or run through a node.
	var close := 0
	for i in ns.size():
		var a := Vector2(float(ns[i]["x"]), float(ns[i]["y"]))
		for j in range(i + 1, ns.size()):
			if a.distance_to(Vector2(float(ns[j]["x"]), float(ns[j]["y"]))) < 70.0:
				close += 1
	_ok(close == 0, "nodes sit at least 70 tree pixels apart (%d too close)" % close)
	var segs: Array = []
	var seen := {}
	for n in ns:
		for l in n["links"]:
			var key := String(n["id"]) + "|" + String(l) if String(n["id"]) < String(l) else String(l) + "|" + String(n["id"])
			if not seen.has(key):
				seen[key] = true
				var m := RebirthTree.node(String(l))
				segs.append([Vector2(float(n["x"]), float(n["y"])), Vector2(float(m["x"]), float(m["y"]))])
	var cross := 0
	for i in segs.size():
		for j in range(i + 1, segs.size()):
			var p1: Vector2 = segs[i][0]
			var p2: Vector2 = segs[i][1]
			var q1: Vector2 = segs[j][0]
			var q2: Vector2 = segs[j][1]
			if p1 == q1 or p1 == q2 or p2 == q1 or p2 == q2:
				continue
			if Geometry2D.segment_intersects_segment(p1, p2, q1, q2) != null:
				cross += 1
	_ok(cross == 0, "no two links cross (%d links, %d crossings)" % [segs.size(), cross])
	# A long wait still can't buy the whole tree in one rebirth. 1.5.x: the
	# robot that never rebirths has £1.33Qi on day 150 (five months, twice
	# the time the tree takes by rebirthing); that gives under a third of it.
	# (£1e27, the old example, is millions of times past any real run.)
	_ok(g.rbp_for(1.33e21) < total / 3, "five months without a rebirth (£1.33Qi) gives under a third of the tree (%d of %d)" % [g.rbp_for(1.33e21), total])


func _map() -> void:
	var keep: Dictionary = g.rebirth.duplicate(true)
	g.rebirth = {"count": 3, "earned": 500, "nodes": {"emp_g": true, "emp_t1": true}}
	g._rb_cache = {}
	var tv = load("res://scripts/rebirth_map.gd").new(true)
	root.add_child(tv)
	tv.size = Vector2(1600, 1000)
	for i in 3:
		await process_frame
	var in_tiles := 0
	var links_in_tiles := 0
	for k in tv._tile_nodes.keys():
		in_tiles += (tv._tile_nodes[k] as Array).size()
	for k in tv._tile_links.keys():
		links_in_tiles += (tv._tile_links[k] as Array).size()
	_ok(in_tiles == RebirthTree.nodes().size() and links_in_tiles == tv._links.size() and tv._links.size() > 700, "every node and link is in a map tile (%d nodes, %d links)" % [in_tiles, links_in_tiles])
	_ok(tv._state("emp_t1") == 2 and tv._state("emp_t2") == 1 and tv._state("hand_g") == 1 and tv._state("emp_x1") == -1, "node states follow the save")
	g.rebirth["nodes"]["emp_t2"] = true
	tv.queue_redraw()
	await process_frame
	await process_frame
	_ok(tv._state("emp_t2") == 2 and tv._state("emp_t3") == 1, "a bought node shows at once (the state cache follows the save)")
	# Hit test: the point on a node finds it, at three zooms.
	var hits := 0
	for z in [0.3, 0.62, 1.4]:
		tv.zoom = z
		tv.pan = -Vector2(float(RebirthTree.node("est_r6")["x"]), float(RebirthTree.node("est_r6")["y"])) * z
		await process_frame
		if tv._node_at(tv.to_screen(RebirthTree.node("est_r6"))) == "est_r6":
			hits += 1
	_ok(hits == 3, "a click on a node finds it at every zoom (%d of 3)" % hits)
	# Off-screen tiles are hidden; zoomed out to fit, the whole tree is on screen.
	var shown := 0
	for t in tv._link_tiles + tv._node_tiles:
		if t.visible:
			shown += 1
	_ok(shown < (tv._link_tiles.size() + tv._node_tiles.size()) / 2, "zoomed in, most of the map's tiles are hidden (%d of %d shown)" % [shown, tv._link_tiles.size() + tv._node_tiles.size()])
	tv.zoom = tv.fit_zoom()
	tv.pan = Vector2.ZERO
	await process_frame
	var out := 0
	for n in RebirthTree.nodes():
		if not Rect2(Vector2.ZERO, tv.size).has_point(tv.to_screen(n)):
			out += 1
	_ok(out == 0, "Fit shows every node (%d outside)" % out)
	# Wheel zoom keeps the point under the pointer still.
	tv.zoom = 0.62
	tv.pan = Vector2(40, -30)
	var at := Vector2(1100, 300)
	var tree_pt: Vector2 = (at - tv.size * 0.5 - tv.pan) / tv.zoom
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP
	e.pressed = true
	e.position = at
	tv._gui_input(e)
	var after: Vector2 = tv.size * 0.5 + tv.pan + tree_pt * tv.zoom
	_ok(tv.zoom > 0.62 and after.distance_to(at) < 0.5, "the wheel zooms about the pointer (moved %.2f px)" % after.distance_to(at))
	# Search: a name finds its node first; an effect word finds nodes too.
	var m: Array = tv.matches("rent review")
	_ok(not m.is_empty() and m[0] == "est_h3", "search finds a node by its name (%s)" % str(m.slice(0, 2)))
	var mf: Array = tv.matches("mining")
	_ok(mf.size() >= 3, "search finds nodes by what they give (%d)" % mf.size())
	var picked := [""]
	tv.node_tapped.connect(func(id): picked[0] = id)
	tv._go_to("est_h3")
	await create_timer(0.5).timeout
	var c: Vector2 = tv.to_screen(RebirthTree.node("est_h3"))
	_ok(picked[0] == "est_h3" and tv.selected == "est_h3" and c.distance_to(tv.size * 0.5) < 2.0, "going to a match centres it and picks it (%.1f px off)" % c.distance_to(tv.size * 0.5))
	# Minimap: a click centres the map on that spot.
	var mr: Array = tv._mini_rect()
	var target := RebirthTree.node("dig_d4")
	var mp: Vector2 = tv._mini.position + mr[1] + Vector2(float(target["x"]), float(target["y"])) * float(mr[0])
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = mp
	tv._gui_input(mb)
	mb = mb.duplicate()
	mb.pressed = false
	tv._gui_input(mb)
	await process_frame
	_ok(tv.to_screen(target).distance_to(tv.size * 0.5) < 3.0, "a click on the minimap moves the map there")
	# Hover: the card draws without errors.
	var mm := InputEventMouseMotion.new()
	mm.position = tv.to_screen(target)
	tv._gui_input(mm)
	await process_frame
	_ok(tv._hover_id == "dig_d4", "hovering a node picks it for the card")
	# Colour: every state the map draws is in the key, drawn from the same
	# look; red is the centre's alone; a locked rim can be seen.
	var drawn := {}
	for s in tv._st:
		drawn[int(s)] = true
	var keyed := {}
	for it in tv.get_script().Legend.ITEMS:
		keyed[int(it[1])] = true
	var missing: Array = []
	for s in [2, 1, 0, -1]:
		if not keyed.has(s):
			missing.append(s)
	_ok(missing.is_empty() and drawn.size() >= 3, "the key lists every node state the map draws (missing %s, drawn %s)" % [str(missing), str(drawn.keys())])
	var red := false
	for s in [2, 1, 0, -1]:
		for col in tv.look(s):
			if (col as Color).is_equal_approx(load("res://scripts/ui.gd").RED):
				red = true
	for pair in [[2, 2], [2, 1], [2, 0], [0, -1]]:
		if (tv.link_look(pair[0], pair[1])[0] as Color).r > 0.9 and (tv.link_look(pair[0], pair[1])[0] as Color).g < 0.3:
			red = true
	_ok(not red, "red is the centre's alone: no node state or path is red")
	var lk: Color = tv.look(-1)[1]
	_ok(absf(lk.get_luminance() - load("res://scripts/ui.gd").WINDOW.get_luminance()) > 0.15, "a locked node's rim stands out from the map (%.2f vs %.2f)" % [lk.get_luminance(), load("res://scripts/ui.gd").WINDOW.get_luminance()])
	# The legend fits a 320-wide phone map (two rows when it must).
	tv.desk = false
	tv.size = Vector2(288, 500)
	var lr: Rect2 = tv._legend_rect()
	_ok(lr.end.x <= 288.0 - 8.0 and lr.position.y >= 0.0, "the phone key fits a 288 px map (%s)" % str(lr))
	tv.desk = true
	tv.size = Vector2(1600, 1000)
	# The side panel's rows add up to the total (branches plus the links and unlocks).
	var page_script = load("res://scripts/rebirth_page.gd")
	var sum := 0
	for br in RebirthTree.BRANCHES:
		for n in RebirthTree.nodes():
			if String(n["branch"]) == String(br[0]):
				sum += 1
	for r in page_script.link_rows():
		sum += int(String(r["cells"]["own"]).split("/")[1].strip_edges())
	_ok(sum == RebirthTree.nodes().size() - 1, "the branch rows add up to the whole tree (%d of %d)" % [sum, RebirthTree.nodes().size() - 1])
	# The forecast's words: points now and at a round net worth later, read from the game (C2).
	var keep_cash: float = g.cash
	g.cash = g.rebirth_min() * 3.0
	g.recalc()
	var pend: int = g.rebirth_pending()
	var fc: Dictionary = g.rebirth_forecast()
	var line: String = page_script.forecast_line()
	_ok(pend > 0 and int(fc["now"]) == pend and int(fc["later"]) == g.rbp_for(float(fc["at"]) - g.run_start_worth()) and int(fc["later"]) > pend
		and line == "Now: %s pts · Wait to %s: %s pts (+%d%%)" % [g.group(pend), g.money_short(float(fc["at"])), g.group(int(fc["later"])), int(fc["pct"])],
		"waiting is worded as the points paid later, read from the game (%s)" % line)
	g.cash = keep_cash
	var D0 = load("res://scripts/data.gd")
	var lost: String = page_script.lost_text()
	_ok(lost.contains("savings") and lost.contains("loan") and lost.contains("locked"), "the Lost list says what happens to savings, a loan and locked coins")
	_ok(String(page_script.channel_line()).contains("brand-deal pay"), "1.8: the sheet says unclaimed brand-deal pay goes")
	var kept: String = page_script.kept_text()
	var paid: String = page_script.paid_text()
	# One label per saved field, so the lists can't drift from the game's.
	var rl: Dictionary = page_script.RESET_LABELS
	var kl: Dictionary = page_script.KEEP_LABELS
	var miss: Array = []
	for k in g.REBIRTH_RESET:
		if not rl.has(k) or kl.has(k):
			miss.append(k)
		elif String(rl[k]) != "":
			_ok(lost.contains(String(rl[k])) and not kept.contains(String(rl[k])), "the rebirth sheet lists %s (%s) as lost" % [rl[k], k])
	for k in g.REBIRTH_KEEP:
		if not kl.has(k) or rl.has(k):
			miss.append(k)
		elif String(kl[k]) != "":
			_ok(kept.contains(String(kl[k])), "the rebirth sheet lists %s (%s) as kept" % [kl[k], k])
	for k in rl.keys() + kl.keys():
		if not (k in g.REBIRTH_RESET or k in g.REBIRTH_KEEP):
			miss.append(k)
	_ok(miss.is_empty() and rl.size() + kl.size() == g.REBIRTH_RESET.size() + g.REBIRTH_KEEP.size(), "every REBIRTH_RESET and REBIRTH_KEEP key has exactly one label on the page %s" % str(miss))
	for w in ["cash", "companies", "megaprojects", "partners", "the Bot Trader", "your home", "Away time steps", "head office", "property", "shares", "coins", "miners", "casino chips", "items", "level", "auto clicker"]:
		_ok(lost.contains(w) and not kept.contains(w), "the rebirth sheet lists %s as lost" % w)
	for w in ["tree", "points", "achievements", "goals", "settings"]:
		_ok(kept.contains(w) and not lost.contains(w) and String(page_script.KEEP_SHORT).to_lower().contains(w), "the rebirth sheet and the short Keep row list %s as kept" % w)
	# Waiting money is paid first (do_rebirth), never said to be lost.
	_ok(paid.contains("rewards to claim") and paid.contains("order deals") and paid.contains("rakeback") and paid.contains("Bot Trader") and paid.contains("jackpot") and not lost.contains("rewards") and not lost.contains("rakeback"),
		"the sheet says waiting rewards, order deals, the bot's balance and rakeback are paid first (%s)" % paid)
	var full: String = page_script.full_list()
	_ok(full.contains(lost) and full.contains(paid) and full.contains(kept) and full.contains(page_script.good_detail()) and page_script.good_detail().contains("first %d rebirths" % D0.REBIRTH_BONUS.size()),
		"Details holds the whole list and the Good time rule, its count read from Data")
	# 1.13: the sheet itself is short lists, one thing a line, and drops none of it.
	var lines_said: Array = []
	var dbox: Control = page_script.details_blocks()
	for l in dbox.find_children("*", "Label", true, false):
		lines_said.append((l as Label).text)
	dbox.free()
	var gone: Array = []
	for w in page_script._labels(g.REBIRTH_RESET, rl) + page_script._labels(g.REBIRTH_KEEP, kl) + page_script.PAID_FIRST + ["casino chips", "any loan (cleared)"]:
		if not lines_said.has(page_script._first_up(String(w))):
			gone.append(w)
	_ok(gone.is_empty(), "every thing lost, kept or paid first has its own line in Details %s" % str(gone))
	_ok(lines_said.any(func(t): return t.contains("%d%% less" % roundi((1.0 - D0.BLUEPRINT_X) * 100.0))) and lines_said.any(func(t): return t.contains("%d%% quicker" % roundi((1.0 - D0.BLUEPRINT_T) * 100.0))) and lines_said.any(func(t): return t.contains("first go adds %d%%" % roundi(D0.PLAN_FIRST_PTS * 100.0))),
		"Details says what building again costs and what a plan's first go adds, from Data")
	_ok(lines_said.all(func(t): return String(t).length() <= 90), "no line of it is a paragraph")
	_ok(page_script.gift_line().contains(str(Data.REBIRTH_GIFT)), "r5: the confirm says the new run's first companies come open (%s)" % page_script.gift_line())
	_ok(String(page_script.LOSE_SHORT).begins_with("Everything you own") and String(page_script.GOOD_HOW).length() < 60, "the short Lose row and the Good time line stay short")
	var lk_box: Control = page_script.lose_keep()
	_ok(lk_box.find_child("FullList", true, false) != null, "the full list is one tap away on the confirm")
	lk_box.free()
	# 1.7 (V3): what a channel keeps and loses, with the game's own shares.
	var D = load("res://scripts/data.gd")
	var cl: String = page_script.channel_line()
	var sub_pct := "%d%%" % roundi(D.VID_REBIRTH_SUBS * 100.0)
	var sk_pct := "%d%%" % roundi(D.VID_REBIRTH_SKILL * 100.0)
	_ok(cl.contains(sub_pct + " of its subscribers") and cl.contains(sk_pct + " of its editing skill") and cl.contains("pay still to come") and cl.contains("recordings"), "the full list says what a channel keeps and loses (%s)" % cl)
	_ok(String(page_script.full_list()).contains(cl), "and it is in Details")
	var ch_keep: Dictionary = (g.channel as Dictionary).duplicate(true)
	g.channel["subs"] = 1234.0
	var lk2: Control = page_script.lose_keep()
	var row_txt := ""
	for l in lk2.find_children("*", "Label", true, false):
		row_txt += (l as Label).text + "|"
	_ok(row_txt.contains("Keeps " + sub_pct + " of subscribers") and row_txt.contains(sk_pct + " of editing skill"), "with a channel the confirm has a Channel row (%s)" % row_txt)
	lk2.free()
	g.channel = ch_keep
	# The shares the text names are the ones the rebirth applies.
	var ch2: Dictionary = (g.channel as Dictionary).duplicate(true)
	var vids2: Array = (g.videos as Array).duplicate(true)
	var recs2: Array = (g.recordings as Array).duplicate(true)
	g.channel["subs"] = 1000.0
	g._videos_rebirth()
	_ok(absf(float(g.channel["subs"]) - floor(1000.0 * D.VID_REBIRTH_SUBS)) < 0.01, "a rebirth keeps the share of subscribers the text says")
	g.channel = ch2
	g.videos = vids2
	g.recordings = recs2
	# a6 #14: what a rebirth's points would buy, bought for real in that order.
	var keep_nodes: Dictionary = (g.rebirth["nodes"] as Dictionary).duplicate()
	var keep_earned := int(g.rebirth.get("earned", 0))
	g.rebirth["nodes"] = {}
	g.rebirth["earned"] = 0
	g._rb_cache = {}
	var plan: Array = page_script.buy_plan(400)
	var line40: String = page_script.buys_line(400)
	_ok(plan.size() > 1 and line40.contains(" nodes, including ") and not line40.contains("like "), "the rebirth line names one of the nodes it counts (%s)" % line40)
	g.rebirth["earned"] = 400
	var bought := 0
	for nid in plan:
		if g.buy_node(String(nid)):
			bought += 1
	var more := false   # nothing cheaper was left open after the plan
	for n in RebirthTree.nodes():
		if g.node_open(String(n["id"])) and int(n["cost"]) <= g.rbp_free():
			more = true
	_ok(not plan.is_empty() and bought == plan.size() and not more, "400 points: the preview's %d nodes all buy, and nothing more fits (%s)" % [plan.size(), line40])
	# 1.10 B2: Spend points buys the same plan in one call, with the same rules.
	g.rebirth["nodes"] = {}
	g.rebirth["earned"] = 400
	g._rb_cache = {}
	var plan0: Array = page_script.buy_plan(0)
	var label: String = page_script.spend_text(plan0)
	var got: int = g.buy_nodes(plan0 + ["no_such_node", "core"])
	var cost := 0
	for nid in plan0:
		cost += int(RebirthTree.node(String(nid))["cost"])
	_ok(got == plan.size() and plan0 == plan and g.rbp_free() == 400 - cost and label == "Spend %s points · %d nodes" % [g.group(cost), plan.size()], "Spend points: %d nodes in one tap, the label's cost is the cost (%s)" % [got, label])
	_ok(g.buy_nodes(plan0) == 0 and page_script.buy_plan(0).is_empty(), "Spend points twice buys nothing more")
	# The wait line says how long, at today's income.
	var keep_inc: float = g.income_per_hour
	g.income_per_hour = 1.0e9
	_ok(page_script.wait_text(g.net_worth() + 4.8e10) == ", within 2d" or page_script.wait_text(g.net_worth() + 4.8e10).begins_with(", within 2d"), "the wait line says how long (%s)" % page_script.wait_text(g.net_worth() + 4.8e10))
	_ok(page_script.wait_text(g.net_worth() + 1.0e13) == "", "no time shown past 30 days")
	g.income_per_hour = keep_inc
	# Spend by branch: only that branch's nodes, each buys, and the gain shown is the gain.
	for b in RebirthTree.BRANCHES:
		g.rebirth["nodes"] = {}
		g.rebirth["earned"] = 400
		g._rb_cache = {}
		var bid := String(b[0])
		var bplan: Array = page_script.buy_plan(0, bid)
		var only := true
		for nid in bplan:
			only = only and String(RebirthTree.node(String(nid))["branch"]) == bid
		var fx: Dictionary = page_script.plan_fx(bplan)
		var before := {}
		for k in fx.keys():
			before[k] = g.rb(String(k))
		var bgot: int = g.buy_nodes(bplan)
		var same := true
		for k in fx.keys():
			same = same and absf(g.rb(String(k)) - float(before[k]) - float(fx[k])) < 1.0e-6
		_ok(only and bgot == bplan.size() and bgot > 0 and same and g.rbp_free() >= 0, "Spend in %s: %s, as shown" % [String(b[1]), page_script.branch_gain(bid, bplan)])
	# Shown = paid: every figure in the sheet, against what the game pays before
	# and after buying, from an empty tree, a part-owned one and with Mastery.
	if not g.biz.has("shop"):
		g.cash = 1.0e6
		g.open_business("shop", "Shop")
	g.biz["shop"].erase("manager")   # a leftover save may have one: the tree's "no cut" node would add 11% more, which its own line says
	g.shares = {}   # and shares near their limit: they'd rightly pay less than the tree's own gain (their limit has its own check below)
	g.recalc()
	for start in [0, 300, 3000]:
		if start == 300:   # from here on with two cheap homes: most of their rent is leases, which the tree doesn't lift
			g.unlock_all()
			g.props = {}   # (a leftover save may own some)
			g.cash = 1.0e12
			g.buy_property(0)
			g.buy_property(1)
			g.recalc()
			_ok(g.props_owned() == 2 and g.rent_per_hour() > 0.0, "two homes for the rent figures")
		for b in RebirthTree.BRANCHES:
			g.rebirth["nodes"] = {}
			g.rebirth["earned"] = start
			g._rb_cache = {}
			if start > 0:
				g.buy_nodes(page_script.buy_plan(0))
			g.rebirth["earned"] = int(g.rebirth["earned"]) + 1500
			g.recalc()
			var bid := String(b[0])
			var bplan: Array = page_script.buy_plan(0, bid)
			if bplan.is_empty():
				continue
			var fx: Dictionary = page_script.plan_fx(bplan)
			var real: Dictionary = g.rb_real(fx)
			var text: String = page_script.branch_gain(bid, bplan)
			var was := _paid_now()
			g.buy_nodes(bplan)
			g.recalc()
			var now_p := _paid_now()
			var off := []
			for k in was.keys():
				if not real.has(k):
					continue
				var got_x: float = now_p[k] / was[k] - 1.0
				if k == "speed":
					got_x = 1.0 - now_p[k] / was[k]
				if absf(got_x - float(real[k])) > 1.0e-6:
					off.append([k, got_x, real[k]])
			if real.has("level") and int(real["level"]) != g.start_level():
				off.append(["level", g.start_level(), real["level"]])
			if real.has("start") and absf(float(real["start"]) - RebirthTree.start_cash(g.rb("start"))) > 0.01:
				off.append(["start", real["start"]])
			var main_k := String((b[3] as Dictionary).keys()[0])
			var word := ""
			if main_k == "start":
				word = g.money_short(RebirthTree.start_cash(g.rb("start")))
			elif was.has(main_k):
				word = "+" + RebirthTree.pct(now_p[main_k] / was[main_k] - 1.0)
			_ok(off.is_empty() and (word == "" or text.contains(word)), "shown = paid, %s with %d points spent before: %s %s" % [String(b[1]), start, text, str(off)])
			# Owned nodes say what they add today: without them the pay drops by just that.
			var mine: Dictionary = g.rb_real(fx, true)
			var bad := []
			for k in was.keys():
				if mine.has(k) and absf(float(mine[k]) - float(real[k])) > 1.0e-6:
					bad.append(k)
			_ok(bad.is_empty(), "%s: once owned they show the same gain %s" % [String(b[1]), str(bad)])
	# Every branch at its limit still fits the "Where do the points go?" rows, big text too.
	var Kt = root.get_node("Kit")
	var worst_v := ""
	for b in RebirthTree.BRANCHES:
		var gk := String((b[3] as Dictionary).keys()[0])
		if page_script.GAIN_WORDS.has(gk):
			var wv: String = (String(RebirthTree.HELD[gk][0]) if RebirthTree.HELD.has(gk) else String(page_script.GAIN_WORDS[gk]) % "2,940%")
			for rw in [232.0, 302.0]:
				var brow: Button = Kt.list_row(String(b[1]), wv, null, false, rw)
				brow.size = Vector2(rw, brow.custom_minimum_size.y)
				root.add_child(brow)
				await process_frame
				await process_frame
				var vl: Label = brow.get_node("Value")
				var name_w: float = brow.get_theme_font("font").get_string_size(brow.text, HORIZONTAL_ALIGNMENT_LEFT, -1, brow.get_theme_font_size("font_size")).x
				var val_w: float = vl.get_theme_font("font").get_string_size(wv, HORIZONTAL_ALIGNMENT_LEFT, -1, vl.get_theme_font_size("font_size")).x
				if vl.get_visible_line_count() < vl.get_line_count() or (vl.clip_text and vl.size.x + 0.5 < vl.get_theme_font("font").get_string_size(wv, HORIZONTAL_ALIGNMENT_LEFT, -1, vl.get_theme_font_size("font_size")).x) or not (vl.position.y >= 20.0 or name_w + val_w + 16.0 <= rw):   # under the name, or beside it with a gap
					worst_v = "%s at %d (%s, %d of %d lines, needs %.1f, clip %s)" % [wv, rw, str(vl.get_rect()), vl.get_visible_line_count(), vl.get_line_count(), vl.get_theme_font("font").get_string_size(wv, HORIZONTAL_ALIGNMENT_LEFT, -1, vl.get_theme_font_size("font_size")).x, vl.clip_text]
				brow.queue_free()
	_ok(worst_v == "", "branch rows show the whole gain, at a limit too %s" % worst_v)
	_ok(RebirthTree.describe({"mine": 0.08}, {"mine": 0.08, "mine_full": true}) == "Mining +8% once it's off its limit" and RebirthTree.describe({"mine": 0.08}, {"mine": 0.08}) == "Mining +8%", "a gain held by a limit says when it pays")
	# The one that was wrong: +222% on the tree is +149% paid.
	g.rebirth["nodes"] = {}
	g._rb_cache = {}
	_ok(RebirthTree.describe({"tap": 2.22}, g.rb_real({"tap": 2.22})) == "Taps +149%", "taps past +100%% show the square root (%s)" % RebirthTree.describe({"tap": 2.22}, g.rb_real({"tap": 2.22})))
	_ok(RebirthTree.describe({"level": 19.0}, g.rb_real({"level": 19.0})) == "Start runs at level %d from your next rebirth" % g.start_level_at(19.0) and g.start_level_at(19.0) < 20, "a start level past the soft limit shows the real one")
	# Mastery ranks: the next rank's gain is what the rank adds.
	var all_ids := {}
	for n in RebirthTree.nodes():
		if String(n["id"]) != "core":
			all_ids[String(n["id"])] = 1
	g.rebirth["nodes"] = all_ids
	g._rb_cache = {}
	g.rebirth["earned"] = g.rbp_spent() + 100000
	g.props = {}   # a rank is said on its own stat: rent before the leases beside it
	g.recalc()
	for tr in Data.MASTERY:
		var k := String(tr[2])
		var kk := "income" if k == "all" else k
		var said := MasteryPage.row_sub(String(tr[0]))
		var w0: float = _paid_now()[kk]
		var bm: bool = g.buy_mastery(String(tr[0]))
		g.recalc()
		var gain := RebirthTree.pct(_paid_now()[kk] / w0 - 1.0)
		_ok(bm and said.contains("+" + gain), "Mastery %s: %s, paid +%s" % [String(tr[1]), said, gain])
		for extra in 4:
			g.buy_mastery(String(tr[0]))
		g.recalc()
		var gain5 := RebirthTree.pct(_paid_now()[kk] / w0 - 1.0)
		_ok(MasteryPage.row_sub(String(tr[0])).contains("+" + gain5), "Mastery %s, five ranks: %s, paid +%s" % [String(tr[1]), MasteryPage.row_sub(String(tr[0])), gain5])
	g.rebirth.erase("mastery")
	g.rebirth["nodes"] = keep_nodes
	g.rebirth["earned"] = keep_earned
	g._rb_cache = {}
	g.recalc()
	# The phone's zoom buttons cover no node at the start view, at any size.
	if not kit_desktop():
		var hidden := []
		for sz in [Vector2(256, 320), Vector2(280, 420), Vector2(320, 400), Vector2(349, 420), Vector2(349, 560), Vector2(400, 620), Vector2(560, 240), Vector2(760, 900)]:
			var mp2 := RebirthMap.new(false)
			root.add_child(mp2)
			mp2.size = sz
			await process_frame
			await process_frame
			mp2.pan = mp2.home_pan   # (it may open on what can be bought, below)
			for n in RebirthTree.nodes():
				var at2: Vector2 = mp2.to_screen(n)
				if mp2._btns.get_rect().grow(10.0 * mp2.zoom).has_point(at2):
					hidden.append([sz, n["id"]])
			mp2.queue_free()
		_ok(hidden.is_empty(), "no node sits under the zoom buttons at the start view %s" % str(hidden.slice(0, 6)))
		# The tree opens on what can be bought: the start view for a new
		# tree, the edge of a grown one, never a screen of owned nodes.
		var was_nodes = g.rebirth["nodes"]
		var was_earned = g.rebirth["earned"]
		var by_r: Array = RebirthTree.nodes().filter(func(n): return String(n["id"]) != String(RebirthTree.nodes()[0]["id"]))
		by_r.sort_custom(func(a, b): return Vector2(float(a["x"]), float(a["y"])).length() < Vector2(float(b["x"]), float(b["y"])).length())
		for grown in [0, 200]:
			var own := {}
			var own_cost := 0
			for n in by_r.slice(0, grown):
				own[String(n["id"])] = 1
				own_cost += int(n["cost"])
			g.rebirth["nodes"] = own
			g.rebirth["earned"] = own_cost + (20 if grown == 0 else 1500)
			g._rb_cache = {}
			g.recalc()
			var mp3 := RebirthMap.new(false)
			root.add_child(mp3)
			mp3.size = Vector2(349, 420)
			await process_frame
			await process_frame
			var opened: Vector2 = mp3.pan
			var seen := [0, 0]   # nodes that can be bought in view: as it opens, and at the start view
			for v in 2:
				mp3.pan = opened if v == 0 else mp3.home_pan
				for n in RebirthTree.nodes():
					if mp3._state(String(n["id"])) == 1 and Rect2(Vector2.ZERO, mp3.size).grow(-20.0).has_point(mp3.to_screen(n)):
						seen[v] += 1
			if grown == 0:
				_ok(opened.is_equal_approx(mp3.home_pan) and seen[0] >= 3, "a new tree opens at the start view (%d to buy in view)" % seen[0])
			else:
				_ok(seen[0] >= 1 and seen[0] > seen[1], "a tree with %d nodes opens on what can be bought (%d in view, %d at the start view)" % [grown, seen[0], seen[1]])
			mp3.queue_free()
		g.rebirth["nodes"] = was_nodes
		g.rebirth["earned"] = was_earned
		g._rb_cache = {}
		g.recalc()
	tv.queue_free()
	g.rebirth = keep
	g._rb_cache = {}


# ---- owner D's fixes (pages) ----------------------------------------------------
func _fixes_d() -> void:
	var BusinessPage = load("res://scripts/business_page.gd")
	var HeadOfficePage = load("res://scripts/head_office_page.gd")
	var ProfilePage = load("res://scripts/profile_page.gd")
	var PcMiner = load("res://scripts/pc/pc_miner.gd")
	var BankPage = load("res://scripts/bank_page.gd")
	var RebirthPage = load("res://scripts/rebirth_page.gd")
	g.reset_game(true)
	# D1: Fill all's quote is what fill_all takes, with Budget and Premium units too.
	g.unlock_all()
	g.cash = 1.0e12
	var ids: Array = []
	for b in Data.BUSINESSES.slice(0, 3):
		ids.append(String(b["id"]))
	for id in ids:
		g.open_business(id, Data.business(id)["names"][0])
		g.biz[id]["stage"] = 2
		g.biz[id]["units"] = 1
	g.biz[ids[0]]["model"] = 0   # Budget x0.55
	g.biz[ids[1]]["model"] = 2   # Premium x1.8
	g.recalc()
	g.cash = g.unit_price(ids[0]) * 9.5
	var bp = BusinessPage.new()
	var plan: Array = bp._fill_plan()
	var cash0: float = g.cash
	var got: int = g.fill_all()
	_ok(int(plan[0]) > 1 and int(plan[0]) == got and absf(cash0 - g.cash - float(plan[1])) < 0.01,
		"D1: Fill all's quote (%d units, %s) is what fill_all took (%d, %s)" % [int(plan[0]), g.money_short(float(plan[1])), got, g.money_short(cash0 - g.cash)])
	bp.free()
	# D2: the desktop table's guard is per row and action.
	var holder := Node.new()
	_ok(BusinessPage.once_key(holder, "expand_a") and not BusinessPage.once_key(holder, "expand_a") and BusinessPage.once_key(holder, "expand_b"),
		"D2: a quick second click on another row is not dropped, on the same one it is")
	holder.free()
	# D4: Better managers is not for sale (and not picked) once the tree's managers are free.
	var loyal := ""
	for n in RebirthTree.nodes():
		if float((n.get("fx", {}) as Dictionary).get("mgr0", 0.0)) > 0.0:
			loyal = String(n["id"])
	g.rebirth["nodes"] = {loyal: true}
	g._rb_cache = {}
	_ok(loyal != "" and g.manager_cut() == 0.0 and HeadOfficePage.moot("mgr"), "D4: with free managers, Better managers is marked not needed")
	g.rebirth["nodes"] = {}
	g._rb_cache = {}
	_ok(not HeadOfficePage.moot("mgr"), "D4: otherwise it sells as before")
	# D6: the money breakdown has a Bank row and its colour.
	var has_bank := false
	for p in ProfilePage.PARTS:
		has_bank = has_bank or String(p[0]) == "bank"
	_ok(has_bank and ProfilePage.MoneyBar.COLS.size() >= ProfilePage.PARTS.size(), "D6: the money breakdown lists the Bank")
	# D7: Auto-sell's line shows the game's own fee.
	var was: bool = g.mine_autosell
	g.mine_autosell = true
	_ok(PcMiner.autosell_text(Data.SELL_SPREAD * 100.0).contains("0.5% fee"), "D7: Auto-sell says 0.5%% (%s)" % PcMiner.autosell_text(Data.SELL_SPREAD * 100.0))
	g.mine_autosell = was
	# D9: the Good time sentence, the points word, the paid-first list and the unspent point.
	g.rebirth["count"] = 0
	_ok(RebirthPage.good_how() == RebirthPage.GOOD_YOUNG and not RebirthPage.good_how().contains("won't give you more"), "D9: a young tree's Good time does not say waiting pays nothing")
	g.rebirth["count"] = Data.REBIRTH_BONUS.size()
	_ok(RebirthPage.good_how() == RebirthPage.GOOD_HOW, "D9: later the old sentence stands")
	g.rebirth["count"] = 0
	var hr: Array = RebirthPage.help_rows()
	var fc: Dictionary = g.rebirth_forecast()
	_ok(hr.size() == 3 and (int(fc["now"]) <= 0 or (String(hr[0][1]) == RebirthPage.pts(int(fc["now"])) and String(hr[1][1]).begins_with(RebirthPage.pts(int(fc["later"]))) and String(hr[2][1]).begins_with("Yes: ") == g.rebirth_good_time())), "the ? sheet's three rows are the forecast (%s)" % str(hr))
	_ok(RebirthPage.pts(1) == "1 point" and RebirthPage.pts(47) == "47 points", "D9: 1 point, 47 points")
	_ok(RebirthPage.PAID_FIRST.has("running jobs"), "D9: running jobs are listed as paid first")
	g.rebirth["nodes"] = {}
	g.rebirth["earned"] = 1
	g._rb_cache = {}
	_ok(RebirthPage.buys_line(400).begins_with("With 400 + 1 unspent"), "D9: the unspent point is said apart (%s)" % RebirthPage.buys_line(400))
	g.rebirth["earned"] = 0
	g._rb_cache = {}
	# D9: the twist sheet ignores a second tap of the double tap that opened it.
	var kit = root.get_node("Kit")
	var hit := [0]
	var sh: Control = kit.sheet("Twist test", "", [{"text": "Crypto boom", "style": "secondary", "call": func(): hit[0] += 1}, {"text": "Calm", "style": "plain"}])
	RebirthPage.hold_taps(sh)
	await create_timer(0.5).timeout
	var btn: Button = null
	for n in sh.find_children("*", "Button", true, false):
		if (n as Button).text == "Crypto boom":
			btn = n
	var tapped := func():
		var pt := btn.get_global_rect().get_center()
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = pt
			e.global_position = pt
			root.push_input(e, true)
			await process_frame
	await tapped.call()
	await create_timer(0.1).timeout
	_ok(btn != null and hit[0] == 0, "D9: a tap 0.5 s after the twist sheet opened picks nothing")
	await create_timer(0.6).timeout
	await tapped.call()
	await create_timer(0.1).timeout
	_ok(hit[0] == 1, "D9: later taps work")
	while kit.close_top():
		await create_timer(0.3).timeout
	# Wave 4: the "Spend N points?" confirm opens under the branch row's finger too.
	g.rebirth["earned"] = 600
	g._rb_cache = {}
	var rpw = RebirthPage.new()
	root.add_child(rpw)
	await create_timer(0.3).timeout
	rpw._spend_confirm("")
	await process_frame
	var top_sh: Control = kit._stack.back()["root"] if not kit._stack.is_empty() else null
	_ok(top_sh != null and bool(top_sh.get_meta("taps_held", false)), "wave 4: the spend confirm ignores the second tap of a double tap (Buy is held)")
	while kit.close_top():
		await create_timer(0.3).timeout
	rpw.queue_free()
	g.rebirth["earned"] = 0
	g._rb_cache = {}
	while kit.close_top():
		await create_timer(0.3).timeout


func kit_desktop() -> bool:
	return bool(root.get_node("Kit").desktop)


func _paid_now() -> Dictionary:
	## What the game itself pays for each stat now (no text, no rb_real).
	var g = root.get_node("Game")
	return {"tap": g.tap_tree_x(), "income": g.biz_income("shop"), "rent": g.rent_per_hour() if g.rent_per_hour() > 0.0 else (1.0 + g.rb("rent") + g.rb("all")) * g.mastery_x("rent"),
		"div": (1.0 + g.rb("div") + g.rb("all")) * g.mastery_x("div"), "mine": 1.0 + g.rb("mine"), "stake": 1.0 + g.rb("stake"),
		"rbp": 1.0 + minf(0.5, g.rb("rbp")), "speed": 1.0 - minf(0.5, g.rb("speed"))}


func _words_match() -> void:
	## Head start levels and tap gains are the ones really given; suns, hours.
	var RebirthPage = load("res://scripts/rebirth_page.gd")
	g.reset_game(true)
	g.unlock_all()
	var hand: Array = []
	var lv_nodes: Array = []
	for n in RebirthTree.nodes():
		if (n.get("fx", {}) as Dictionary).has("tap"):
			hand.append(String(n["id"]))
		if (n.get("fx", {}) as Dictionary).has("level"):
			lv_nodes.append(String(n["id"]))
	var worst := ""
	for k in 40:
		g.rebirth["nodes"] = {}
		for i in k:
			g.rebirth["nodes"][hand[i]] = true
		g._rb_cache = {}
		var t0: float = g.tap_value()
		var fx: Dictionary = RebirthTree.node(hand[k])["fx"]
		var said: String = RebirthTree.describe({"tap": fx["tap"]}, g.rb_real({"tap": fx["tap"]}))
		var sheet: String = RebirthPage.branch_gain("hand", [hand[k]])
		g.rebirth["nodes"][hand[k]] = true
		g._rb_cache = {}
		var real := RebirthTree.pct(float(g.tap_value()) / t0 - 1.0)
		if said != "Taps +%s" % real or sheet != "Taps +%s" % real:
			worst = "%s: %s / %s, real +%s" % [hand[k], said, sheet, real]
	_ok(worst == "", "tap words are what a tap gains %s" % worst)
	g.rebirth["nodes"] = {}
	g._rb_cache = {}
	var all_fx: Dictionary = RebirthPage.plan_fx(lv_nodes)
	var whole: String = RebirthTree.describe(all_fx, g.rb_real(all_fx))
	for id in lv_nodes:
		g.rebirth["nodes"][id] = true
	g._rb_cache = {}
	_ok(g.start_level() > 1 and whole.contains("at level %d from your next rebirth" % g.start_level()), "a Head start confirm names the real level, and when (%s)" % whole)
	_ok(RebirthTree.describe({"sun": 2.0}) == "+2 golden suns a day", "two suns are said as two")
	# Away hours keep their quarter hours.
	var HeadOfficePage = load("res://scripts/head_office_page.gd")
	_ok(HeadOfficePage.hrs(10.25) == "10h 15m" and HeadOfficePage.hrs(8.0) == ("8h" if kit_desktop() else "8 h") and HeadOfficePage.away_step({"hours_now": 10.25, "next_hours": 11.25}) == "+" + HeadOfficePage.hrs(1.0), "away hours show minutes (%s)" % HeadOfficePage.hrs(10.25))
	g.rebirth["nodes"] = {}
	g._rb_cache = {}


func _cap_words() -> void:
	## r7: a node that takes dividends, mining or locked coins to the game's
	## limit says what it really pays, just under, near and over the limit.
	g.reset_game(true)
	g.unlock_all()
	g.cash = 1.0e13
	for b in Data.BUSINESSES.slice(0, 8):
		g.open_business(String(b["id"]), "Test")
	g.demand_hold = true
	g.recalc()
	var sym := String(Data.STOCKS[0][0])
	var coin := String(Data.COINS[0][0])
	for k in ["div", "stake", "mine"]:
		var pick := {}
		for n in RebirthTree.nodes():
			if (n["fx"] as Dictionary).has(k) and (n["fx"] as Dictionary).size() == 1:
				pick = n
		for u in [0.5, 0.95, 1.5]:
			g.rebirth["nodes"] = {}
			g._rb_cache = {}
			g.shares = {}
			g.coins = {}
			g.miners = {}
			var hold := func(): pass   # what must stay put between the two readings
			var paid: Callable
			match k:
				"div":
					g.shares[sym] = {"qty": 1.0, "cost": 1.0}
					g.recalc()
					g._sb_seen = {}
					g.shares[sym]["qty"] = u / float(g._share_bonus_parts()["use"])
					paid = func(): return g.dividends_per_hour()
					if u != 0.95:
						g._sb_seen = {}
						_ok(g.dividends_capped() == (u > 1.0) and load("res://scripts/mastery_page.gd").row_sub("div").contains("at its limit now") == (u > 1.0), "r7: Mastery's Dividends row says it is at its limit only when it is (%s)" % str(u))
				"stake":
					g.coins[coin] = {"qty": 0.0, "staked": 1.0, "cost": 1.0}
					g.recalc()
					g.coins[coin]["staked"] = u * maxf(g.cap_income(), 200.0) * Data.STAKE_CAP / g._stake_raw()
					paid = func(): return g._stake_raw() * g._stake_scale()
				"mine":
					g.pc = {"owned": true, "apps": {"miner": 1}}
					g.miners = {"n": 10, "hash": 1.0e9}
					g.mine_target = coin
					g.recalc()
					var co: float = g._mine_boosted() / (u * g.mine_cap())   # the company income that puts mining at u of its limit
					hold = func(): g._income_parts["biz"] = co
					paid = func(): return g._mine_boosted() * g._mine_scale()
			hold.call()
			g._sb_seen = {}
			var p0: float = paid.call()
			var said: Dictionary = g.rb_real(pick["fx"])
			g.rebirth["nodes"][String(pick["id"])] = true
			g._rb_cache = {}
			g._sb_seen = {}
			hold.call()
			var p1: float = paid.call()
			var back: Dictionary = g.rb_real(pick["fx"], true)
			var real := p1 / maxf(1e-12, p0) - 1.0
			var shown := 0.0 if said.has(k + "_full") else float(said[k])
			var own := 0.0 if back.has(k + "_full") else float(back[k])
			_ok(p0 > 0.0 and absf(shown - real) < 0.005 and absf(own - real) < 0.005, "r7: %s at %s of its limit: a node says +%.1f%% (owned +%.1f%%), pays +%.1f%%" % [k, str(u), shown * 100.0, own * 100.0, real * 100.0])
	g.demand_hold = false
	g.reset_game(true)


func _plan_words() -> void:
	## Run plans: warned before the choice closes, said after, counted in "?".
	var RebirthPage = load("res://scripts/rebirth_page.gd")
	var GoalsPage = load("res://scripts/goals_page.gd")
	g.reset_game(true)
	g.unlock_all()
	g.rebirth["count"] = 1
	g.counters["twist_pick"] = 1.0
	g.counters["run_started"] = g.now() - 900.0
	g.counters["run_twist"] = 0.0
	g.recalc()
	_ok(g.twist_picking() and RebirthPage.twist_line().contains("within 45m, before your 4th company. After that it is Calm") and RebirthPage.plan_short() == "", "the plan choice says when it closes (%s)" % RebirthPage.twist_line())
	g.counters["run_started"] = g.now() - Data.RUN_TWIST_PICK_S - 5.0
	_ok(not g.twist_picking() and RebirthPage.plan_short() == RebirthPage.PLAN_MISSED, "a choice that closed by itself says so")
	g.counters.erase("twist_pick")
	_ok(RebirthPage.plan_short() == "", "a Calm run you chose says nothing")
	# A plan says its rule on the pages it changes, and nowhere else.
	var D = load("res://scripts/data.gd")
	var off := []
	for i in D.RUN_TWISTS.size():
		g.counters["run_twist"] = float(i)
		var id := String(D.RUN_TWISTS[i]["id"])
		for page in ["biz", "rent", "mine", "office"]:
			var note: String = g.plan_note(page)
			var want: bool = page in (D.PLAN_PAGES.get(id, []) as Array)
			if (note != "") != want or (want and note != "%s: %s" % [D.RUN_TWISTS[i]["name"], D.RUN_TWISTS[i].get(page + "_line", D.RUN_TWISTS[i]["line"])]):
				off.append([id, page, note])
	_ok(off.is_empty() and g.plan_note("nowhere") == "", "each plan's rule is said on the pages it changes %s" % str(off))
	# Hands off pays up to 24 hours: an Away time step that adds nothing isn't sold.
	g.counters["run_twist"] = 0.0
	var plain: Dictionary = g.away_steps()
	_ok(float(plain["next_hours"]) == float(plain["hours_now"]) + 1.0 and float(plain["next_price"]) > 0.0, "a Calm run sells one more hour away")
	for i in D.RUN_TWISTS.size():
		if String(D.RUN_TWISTS[i]["id"]) == "away":
			g.counters["run_twist"] = float(i)
	g.cash = 1.0e9
	var held: Dictionary = g.away_steps()
	_ok(float(held["hours_now"]) == 24.0 and float(held["next_price"]) == 0.0 and int(held["level"]) == int(held["max"]) and not g.buy_away_step() and g.cash == 1.0e9, "Hands off sells no hour that adds nothing")
	g.counters["run_twist"] = 0.0
	# Every open node is in the plan, however many points there are.
	g.rebirth["nodes"] = {}
	g.rebirth["earned"] = 90000000
	g._rb_cache = {}
	var t0 := Time.get_ticks_msec()
	var all_plan: Array = RebirthPage.buy_plan(0)
	var took := Time.get_ticks_msec() - t0
	var n_all: int = RebirthTree.nodes().size() - (1 if g.node_owned("core") else 0)
	_ok(all_plan.size() > 200 and all_plan.size() == n_all and took < 1000, "Spend all has no hidden limit (%d of %d nodes, %d ms)" % [all_plan.size(), n_all, took])
	g.rebirth["earned"] = 0
	g._rb_cache = {}
	# Compare (phones): one line a branch, only what can be bought, and a tap never buys.
	_ok(RebirthPage.next_nodes().is_empty(), "no points: nothing to compare")
	g.rebirth["earned"] = 191
	g._rb_cache = {}
	var nx: Array = RebirthPage.next_nodes()
	var seen_b := {}
	var bad_n := ""
	for n in nx:
		if seen_b.has(n["branch"]) or not g.node_open(String(n["id"])) or g.node_owned(String(n["id"])) or int(n["cost"]) > g.rbp_free():
			bad_n = String(n["id"])
		seen_b[n["branch"]] = true
	_ok(nx.size() >= 8 and bad_n == "", "Compare: one node a branch, each one you can buy (%d) %s" % [nx.size(), bad_n])
	if not kit_desktop():
		var kc = root.get_node("Kit")
		var cp = RebirthPage.new()
		root.add_child(cp)
		for i in 4:
			await process_frame
		_ok(cp._next.visible and cp._spend.visible and absf(cp._next.global_position.y - cp._spend.global_position.y) < 1.0, "Compare sits beside Spend, so the map keeps its height")
		cp.next_sheet()
		await create_timer(0.6).timeout
		var lines := 0
		var cut := ""
		for b in root.find_children("*", "Button", true, false):
			if b.get_node_or_null("Value") != null and (b as Button).is_visible_in_tree():
				lines += 1
				var f: Font = b.get_theme_font("font")
				var fz: int = b.get_theme_font_size("font_size")
				var sb: StyleBox = b.get_theme_stylebox("normal")
				var room: float = b.size.x - sb.content_margin_left - sb.content_margin_right
				if f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fz).x > room + 0.5 and (b.autowrap_mode == TextServer.AUTOWRAP_OFF or f.get_multiline_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, room, fz).y > b.size.y - sb.content_margin_bottom):
					cut = b.text
		_ok(lines == nx.size() and cut == "", "Compare shows every line whole (%d) %s" % [lines, cut])
		var owned_n: int = (g.rebirth["nodes"] as Dictionary).size()
		kc.close_top()
		await create_timer(0.6).timeout
		cp._on_node(String(nx[0]["id"]))
		await create_timer(0.4).timeout
		_ok(kc.has_open() and (g.rebirth["nodes"] as Dictionary).size() == owned_n, "a line opens the node's sheet and buys nothing")
		kc.close_top()
		await create_timer(0.6).timeout
		g.rebirth["earned"] = 0
		g._rb_cache = {}
		cp.refresh()
		_ok(not cp._next.visible and not cp._btns.visible, "nothing to buy: no Compare, no gap")
		cp.queue_free()
		await process_frame
	g.rebirth["earned"] = 0
	g._rb_cache = {}
	# The rebirth sheet names the megaproject it would cut short.
	_ok(RebirthPage.lose_short() == RebirthPage.LOSE_SHORT, "nothing said about megaprojects without one")
	g.mega = {String(D.MEGAPROJECTS[0]["id"]): {"stage": 1, "perks": ["income"], "until": 0.0, "paid": 1.0}}
	_ok(RebirthPage.lose_short().ends_with("%s too: stage 2 of %d, unfinished." % [D.MEGAPROJECTS[0]["name"], D.MEGA_STAGES]), "the rebirth sheet names the unfinished megaproject (%s)" % RebirthPage.lose_short())
	g.mega = {}
	# A one-day event sits above Today on its day, and below once won.
	if not kit_desktop():
		var keep_ev: Dictionary = g.counters.duplicate()
		for dp in [10.0, 11.0]:
			g.counters["days_played"] = dp
			g.week_tick()
			var gp = GoalsPage.new()
			root.add_child(gp)
			await process_frame
			gp.refresh()
			var above: bool = gp._event_card.get_index() < gp._day_title.get_parent().get_parent().get_index()
			_ok(above == (not g.week_event().is_empty()), "goals: day %d, the event is %s Today" % [int(dp), "above" if above else "below"])
			gp.queue_free()
		g.counters = keep_ev
	# The forecast before a rebirth opens counts the plan's extra.
	g.counters["run_twist"] = 2.0
	g.cash = 0.0
	g.recalc()
	var least: float = g.rebirth_min()
	var paid: int = g.with_bonus(g.with_twist(g.rbp_for(least)), least)
	var line: String = RebirthPage.forecast_line("points")
	_ok(g.rebirth_pending() == 0 and paid > g.rbp_for(least) and line.contains("%s points" % g.group(paid)) and line.contains(RebirthPage.twist_line()), "the forecast counts the plan (%s)" % line.replace("\n", " / "))
	_ok(RebirthPage.plan_now().contains(String(Data.RUN_TWISTS[2]["line"])), "the plan's effect is on the page")
	g.cash = least * 3.0
	g.recalc()
	_ok(RebirthPage.forecast_line("points").begins_with("Now: ") and not RebirthPage.forecast_line("points").contains(" pts"), "the ? sheet says points")
	_ok(not RebirthPage.blueprint_line().contains("stage") and RebirthPage.blueprint_line().contains("%d%% less" % roundi((1.0 - Data.BLUEPRINT_X) * 100.0)), "blueprints: no cap, the real discount")
	# Goals: one time wording, hints that fit.
	_ok(GoalsPage.left_text(3.0 * 86400.0 + 15.0 * 3600.0) == "3d 15h left", "goals: 3d 15h left")
	_ok(not GoalsPage.note_text(5.0, 100.0, true).contains("each") and GoalsPage.note_text(5.0, 100.0, false).contains("each"), "goals: a finished list offers no more")
	g.open_business("shop", "Test Shop")
	g.cash = 1.0e9
	g.open_business("shop", "Test Shop")
	g.deal = {}
	_ok(not GoalsPage.how_for("units").contains("Open a company") and not GoalsPage.how_for("deal").contains("Tap"), "goal hints fit: %s / %s" % [GoalsPage.how_for("units"), GoalsPage.how_for("deal")])
	g.reset_game(true)
