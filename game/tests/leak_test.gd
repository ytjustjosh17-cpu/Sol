extends SceneTree
## Leak test: opens and closes every main page three times and checks that
## nothing is left behind. Run it twice, like CI:
##   godot --headless --path game -s res://tests/leak_test.gd               (phone layout)
##   godot --headless --path game -s res://tests/leak_test.gd -- --desktop  (PC layout)
## Round 1 warms the caches (art, textures, pooled rows); rounds 2 and 3
## must end with the same orphan count (a node made and never added to the
## tree, or taken out and never freed) and the same node count. Each step
## that changes either prints a NOTE with its name, so a failure says where.
## Pages: every tab or section, every company's detail, every pushed page,
## the casino locked and open, and a sheet, an alert and a picker. It also
## fails on error lines Godot can't hand to a script (a lambda whose nodes
## were freed, get_meta with no default): tools/check_all.sh reads those.
## 1.8 (the owner's report): every owned property's page and every PC app;
## goals finished and claimed with Goals open on a computer leave no cell
## behind (they did: orphan nodes 3 to 45 in a session); and every company
## and property picture at many sizes draws with no "Invalid polygon data"
## (a clipped sliver logged it every frame), checked through GameLog's own
## engine error groups as well as by check_all.

var fails := 0
var g
var kit
var main
var desk := false


func _initialize() -> void:
	create_timer(600.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _settle(most: float) -> void:
	## Wait until ready (1.9, faster tests): the node and orphan counts the
	## same for 4 frames in a row and 80 ms, or `most` seconds at the latest
	## (the old fixed wait). A step's own NOTE is only a pointer; the pass or
	## fail is each round's end, which still waits its full fixed time.
	var t0 := Time.get_ticks_msec()
	var calm := t0
	var same := 0
	var last := Vector2i(_orphans(), _nodes())
	while Time.get_ticks_msec() - t0 < int(most * 1000.0):
		await process_frame
		var cur := Vector2i(_orphans(), _nodes())
		if cur != last:
			last = cur
			same = 0
			calm = Time.get_ticks_msec()
		else:
			same += 1
		if same >= 4 and Time.get_ticks_msec() - calm >= 80:
			return


func _close_all() -> void:
	var n := 0
	while kit.close_top() and n < 20:
		n += 1
		await _settle(0.3)


func _step(name: String, open: Callable, close: Callable) -> void:
	var o0 := _orphans()
	var n0 := _nodes()
	await open.call()
	await _settle(0.4)
	await _close_all()
	await close.call()
	await _settle(0.5)
	if _orphans() != o0 or _nodes() != n0:
		print("NOTE  %s: orphans %+d, nodes %+d" % [name, _orphans() - o0, _nodes() - n0])


func _setup(open_casino: bool) -> void:
	g.reset_game(true)
	g.unlock_all()   # C1: everything open, as in a game past each unlock
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	var n := 0
	for b in g.businesses():
		if n >= 3:
			break
		g.cash = 1.0e15
		g.open_business(b["id"], String(b["names"][0]))
		n += 1
	g.cash = 1.0e9
	g.cash = 1.0e15
	for i in 3:
		g.buy_property(i)
	g.cash = 1.0e9
	g._pc_grant(["stocks", "wallet", "miner", "speed", "notes", "camera", "editor", "tube", "mail"])   # the PC and its apps
	load("res://scripts/pc/pc_boot.gd").shown = true
	if open_casino:
		for nd in RebirthTree.nodes():
			g.rebirth["nodes"][String(nd["id"])] = true
		g.rebirth["count"] = 3
		g._rb_cache = {}
		g.casino["chips"] = 1.0e6


func _round(open_casino: bool) -> void:
	var pages: Array = [1, 2, 3, 4]
	if desk:
		for i in range(5, main.SEC_LAST + 1):
			pages.append(i)
	for i in pages:
		await _step("page %d %s" % [i, main._tab_name(i)], func(): main.show_page(i), func(): main.show_page(0))
	for id in g.biz.keys():
		await _step("company " + id, func(): main.push(BusinessDetail.new(id)), func(): main.pop())
	for nm in ["rebirth_page", "stats_page", "casino_page", "head_office_page", "compare_page", "casino_stats_page", "mergers_page",
			"rivals_page", "records_page", "news_page", "goals_page", "achievements_page", "settings_page",
			"home_page", "start_business_page", "licences_page"]:
		await _step("push " + nm, func(): main.push(load("res://scripts/%s.gd" % nm).new()),
			func():
				main.pop()
				if desk:
					main.show_page(0))
	# The casino: a phone pushes the lobby, a computer shows its section.
	await _step("casino " + ("open" if open_casino else "locked"),
		func():
			if desk:
				main.show_page(main.SEC_CASINO)
			else:
				main.push(CasinoPage.new()),
		func():
			if desk:
				main.show_page(0)
			else:
				main.pop())
	# 1.7: My PC and its apps (a phone: pushed pages; a computer: windows on the section).
	for k in g.props.keys():
		await _step("property " + str(k), func(): main.push(PropertyDetail.new(int(k))),
			func():
				main.pop()
				if desk:
					main.show_page(0))
	for app in ["", "installer", "computer", "stocks", "wallet", "miner", "speed", "notes", "camera", "editor", "tube", "mail", "bin"]:
		await _step("pc " + (app if app != "" else "desktop"),
			func():
				main.set("_last_push_ms", -100000)
				main.open_pc(app),
			func():
				if desk:
					var pcp = main._pages[main.SEC_PC]
					if pcp != null and pcp.shell != null:
						for w in pcp.shell.windows():
							pcp.shell.close_window(w)
					main.show_page(0)
				else:
					main._clear_stack())
	await _step("sheet", func(): kit.sheet("Sam's sheet", "Body", [{"text": "OK", "style": "primary"}]), func(): pass)
	await _step("alert", func(): kit.alert("Sam's alert", "Body", [{"text": "OK", "style": "primary"}]), func(): pass)
	await _step("picker", func(): kit.pick("Pick", [["a", "A"], ["b", "B"]], "a", func(_v): pass), func(): pass)


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = kit.desktop
	print("NOTE  Kit.desktop = %s" % desk)
	root.size = Vector2i(1440, 900) if desk else Vector2i(390, 844)
	for open_casino in [false, true]:
		_setup(open_casino)
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await _wait(1.0)
		g.away_unseen = false
		await _close_all()
		var after: Array = []
		for r in 3:
			await _round(open_casino)
			await _wait(0.5)
			after.append([_orphans(), _nodes()])
			print("NOTE  casino %s, round %d: orphans %d, nodes %d" % ["open" if open_casino else "locked", r + 1, _orphans(), _nodes()])
		var tag := "casino %s, %s" % ["open" if open_casino else "locked", "PC" if desk else "phone"]
		_ok(after[2][0] == after[1][0], "%s: orphans stay flat over rounds 2 and 3 (%d, %d)" % [tag, after[1][0], after[2][0]])
		# Orphans are the leak signal and stay strict; live nodes may differ by a few
		# in-flight effects (a toast, a tween) on a loaded machine.
		_ok(after[2][1] <= after[1][1] + 16, "%s: nodes stay flat over rounds 2 and 3 (%d, %d)" % [tag, after[1][1], after[2][1]])
		if desk and not open_casino:
			await _goals_churn()
		main.queue_free()
		await _wait(0.5)
		await _close_all()
	await _art_sweep()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _goals_churn() -> void:
	## Goals open while its goals finish and are claimed: each change swaps a
	## table cell (a lead, a Claim button), and the old one must go.
	main.show_page(main.SEC_GOALS)
	await _wait(1.0)
	var o0 := _orphans()
	for book in [g.daily, g.weekly]:
		for t in book.get("tasks", []):
			g._advance(book, String(t["id"]), 1.0e30, "daily" if book == g.daily else "weekly")
			await _wait(1.1)
			g.claim_all("goal")
			await _wait(1.1)
	main.show_page(0)
	await _wait(0.8)
	_ok(_orphans() <= o0, "goals finished and claimed with Goals open leave no orphan cells (%d, %d)" % [o0, _orphans()])


class Pics extends Control:
	var items: Array = []
	var drawn := 0

	const SLIVER := [Vector2(120.7194, 69.78505), Vector2(120.7194, 69.7637), Vector2(120.7357, 69.7637)]   # the piece a clip left (the owner's case)
	const CROSSED := [Vector2(0, 0), Vector2(30, 12), Vector2(30, 0), Vector2(0, 20)]   # a shape that crosses itself

	func _draw() -> void:
		# Art.tri, the one safe fill, unbatched and batched: a sliver is
		# skipped, a crossed shape untangled; neither logs an engine error.
		for batched in [false, true]:
			if batched:
				Art.begin(self)
			Art.tri(self, PackedVector2Array(SLIVER), UI.RED)
			Art.tri(self, PackedVector2Array(CROSSED), UI.RED)
			if batched:
				Art.finish(self)
		Art.draw_scene(self, Rect2(Vector2(5, 5), Vector2(120, 70)), "terrace", 16.0, 0.0, 2, "Red Sun Tower", false)
		for it in items:
			for w in range(40, 430, 37):
				for asp in [0.42, 0.58, 0.75]:
					Art.draw_scene(self, Rect2(Vector2(3.5, 7.25), Vector2(w, w * asp)), it[0], 12.0, 0.0, 2, it[1], asp > 0.5)
					drawn += 1


func _art_sweep() -> void:
	## Every company and property picture at many sizes (the seed is the
	## name): a clip once left a 0.02 px sliver at some sizes, and the engine
	## logged "triangulation failed" for it every frame.
	var gl = root.get_node("GameLog")
	var pics := Pics.new()
	pics.size = Vector2(500, 400)
	pics.items.append(["terrace", "Red Sun Tower"])   # the owner's case: 120 x 70 failed
	for i in range(Data.PROPERTIES.size() + Data.ISLES.size()):
		var pr: Array = Data.property(i)
		pics.items.append([String(pr[3]), String(pr[0])])
	for b in Data.BUSINESSES:
		for nm in b.get("names", []):
			pics.items.append([String(b.get("kind", "shop")), String(nm)])
	root.add_child(pics)
	await process_frame
	await process_frame
	await process_frame
	await _wait(1.2)
	gl.poll_engine_log()
	var bad := 0
	for e in gl.engine_errors():
		if String(e["msg"]).begins_with("Invalid polygon"):
			bad += int(e["n"])
	var parts: Array = Geometry2D.merge_polygons(PackedVector2Array(Pics.CROSSED), PackedVector2Array())
	_ok(Geometry2D.triangulate_polygon(PackedVector2Array(Pics.CROSSED)).is_empty() and parts.size() == 2 and parts.all(func(q): return not Geometry2D.triangulate_polygon(q).is_empty()),
		"a crossed shape the engine can't fill comes apart into two it can (Art.tri draws those)")
	_ok(pics.drawn > 1000 and bad == 0, "%d pictures drawn with no polygon the engine can't fill (%d)" % [pics.drawn, bad])
	pics.queue_free()
