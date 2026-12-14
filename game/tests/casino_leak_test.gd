extends SceneTree
## Casino games leave nothing behind (1.11.2, the owner's PC log: nodes 1700
## to 3880 and objects 6333 to 12042 in a session, and 3 orphan nodes, after
## the Casino, Sun Forge and Neon Reef). Every casino game is opened from the
## lobby and closed again, three rounds; Sun Forge and the three reel games
## also spin a few times while open. Round 1 warms the caches (art, sounds,
## textures); after rounds 2 and 3 the orphan count must be back where it
## was, and nodes and objects too (within a few in-flight effects). Each
## game that changes them prints a NOTE with its name, so a failure says where.
## It also checks the app starts with no orphan nodes.
##   godot --headless --path game -s res://tests/casino_leak_test.gd [-- --desktop]

const SPIN_GAMES := ["forge", "classic", "neon", "vault"]
const SPINS := 2
var fails := 0
var g
var kit
var main
var desk := false
var cp: Control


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


func _objects() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_COUNT))


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _setup() -> void:
	g.reset_game(true)
	g.unlock_all()
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true
	g.rebirth["count"] = 3
	g._rb_cache = {}
	g.casino["chips"] = 1.0e7
	g.away_unseen = false


func _game_page() -> Control:
	if desk:
		return cp.hosted_game()
	return main._stack.back() if not main._stack.is_empty() and main._stack.back() != cp else null


func _round(r: int) -> void:
	for gm in cp.GAMES:
		var id := String(gm[0])
		var o0 := _orphans()
		var n0 := _nodes()
		main.set("_last_push_ms", -100000)   # no double-tap guard between steps
		cp._open_game(id, String(gm[3]), String(gm[4]))
		await _wait(0.5)
		var pg := _game_page()
		_ok(pg != null, "round %d: %s opened" % [r, id])
		if pg != null and SPIN_GAMES.has(id) and pg.has_method("spin"):
			for k in SPINS:
				pg.call("spin")
				await _wait(1.3)
		if desk:
			cp.close_game()
		elif _game_page() != null:
			main.pop()
		await _wait(0.6)
		if _orphans() != o0 or _nodes() != n0:
			print("NOTE  round %d, %s: orphans %+d, nodes %+d" % [r, id, _orphans() - o0, _nodes() - n0])
	_ok(is_instance_valid(cp) and cp.is_inside_tree(), "round %d: the lobby is still open" % r)


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = kit.desktop
	Engine.max_fps = 0
	print("NOTE  Kit.desktop = %s" % desk)
	root.size = Vector2i(1920, 1080) if desk else Vector2i(390, 844)
	_setup()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(1.0)
	_ok(_orphans() == 0, "the app starts with no orphan nodes (%d)" % _orphans())
	if desk:
		main.show_page(main.SEC_CASINO)
		cp = main._pages[main.SEC_CASINO]
	else:
		cp = load("res://scripts/casino_page.gd").new()
		main.set("_last_push_ms", -100000)
		main.push(cp)
	await _wait(0.6)
	var counts: Array = []
	for r in 3:
		await _round(r + 1)
		await _wait(0.5)
		counts.append([_orphans(), _nodes(), _objects()])
		print("NOTE  round %d: orphans %d, nodes %d, objects %d" % [r + 1, _orphans(), _nodes(), _objects()])
	var tag := "PC" if desk else "phone"
	_ok(counts[1][0] == counts[0][0] and counts[2][0] == counts[0][0], "%s: orphans back where they were after every round (%d, %d, %d)" % [tag, counts[0][0], counts[1][0], counts[2][0]])
	_ok(counts[2][1] <= counts[0][1] + 8, "%s: nodes back near where they were (%d, %d, %d)" % [tag, counts[0][1], counts[1][1], counts[2][1]])
	_ok(counts[2][2] <= counts[0][2] + 60, "%s: objects back near where they were (%d, %d, %d)" % [tag, counts[0][2], counts[1][2], counts[2][2]])
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)
