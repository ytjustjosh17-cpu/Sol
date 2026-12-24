extends SceneTree
## Small sizes (1.11.2, the owner's PC log: about 48 "Invalid polygon data,
## triangulation failed" lines at start, the Earn screen first). The real
## main scene starts at tiny and zero window sizes (as a window can be for a
## frame before the first layout, or when shrunk to nothing), then every tab
## or section, the casino lobby and every casino game are drawn at each size.
## Fails on any polygon the engine can't fill, read back through GameLog's own
## engine error groups (tools/check_all.sh reads the same lines from the log).
##   godot --headless --path game -s res://tests/small_draw_test.gd [-- --desktop]

const SIZES := [Vector2i(0, 0), Vector2i(1, 1), Vector2i(6, 4), Vector2i(48, 32), Vector2i(160, 90), Vector2i(320, 200), Vector2i(1920, 1080)]
var fails := 0
var g
var kit
var gl
var main
var desk := false
var drawn := 0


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


func _frames(n: int) -> void:
	for i in n:
		await process_frame
	drawn += 1


func _polygon_errors() -> int:
	gl.poll_engine_log()
	var bad := 0
	for e in gl.engine_errors():
		if String(e["msg"]).begins_with("Invalid polygon"):
			bad += int(e["n"])
	return bad


func _setup() -> void:
	g.reset_game(true)
	g.unlock_all()
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	g.cash = 1.0e15
	# A late game, like the owner's: every company and every property, so
	# the Earn city and the pictures draw everything they can.
	for b in g.businesses():
		g.open_business(b["id"], String(b["names"][0]))
	for i in g.property_count():
		g.buy_property(i)
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true
	g.rebirth["count"] = 3
	g._rb_cache = {}
	g.casino["chips"] = 1.0e6
	g.cash = 1.0e9
	g.away_unseen = false


func _casino() -> Control:
	## The lobby: a computer's Casino section, a phone's pushed page.
	if desk:
		main.show_page(main.SEC_CASINO)
		return main._pages[main.SEC_CASINO]
	var cp: Control = load("res://scripts/casino_page.gd").new()
	main.set("_last_push_ms", -100000)   # no double-tap guard between steps
	main.push(cp)
	return cp


func _games(cp: Control) -> void:
	for gm in cp.GAMES:
		main.set("_last_push_ms", -100000)
		cp._open_game(String(gm[0]), String(gm[3]), String(gm[4]))
		await _frames(3)
		if desk:
			cp.close_game()
		elif main._stack.back() != cp:
			main.pop()
		await _frames(2)
	_ok(is_instance_valid(cp) and cp.is_inside_tree(), "the casino lobby is still open after every game")


func _at(sz: Vector2i, games: bool) -> void:
	root.size = sz
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)   # the first layout happens at this size
	await _frames(4)
	await kit.close_top()
	var pages: Array = [0, 1, 2, 3, 4]
	if desk:
		pages = range(0, main.SEC_LAST + 1)
	for i in pages:
		main.show_page(i)
		await _frames(3)
	main.show_page(0)
	await _frames(2)
	# R2: the tower's eras (lit floors, a far block, stars) draw at every size.
	var tc: Node = main._pages[0]._card
	var era0: int = tc.era
	for e in [1, 2, 3]:
		tc.era = e
		tc.queue_redraw()
		await _frames(2)
	_ok(tc.ERAS.size() == 3 and tc._era_now() >= 0, "tower eras: three steps below the first wealth tier up to ten million")
	tc.era = era0
	tc.queue_redraw()
	await _frames(1)
	var cp := _casino()
	await _frames(3)
	if games:
		await _games(cp)
	if not desk and main._stack.back() == cp:
		main.pop()
	# Grow from nothing to a real window, then shrink back (a drag or a fold).
	for s in [Vector2i(1280, 720) if desk else Vector2i(390, 844), sz, Vector2i(1, 1), sz]:
		root.size = s
		await _frames(3)
	main.queue_free()
	await _frames(2)


func _games_at(sz: Vector2i) -> bool:
	return sz.x <= 1 or sz.x == 160 or sz.x == 1920


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	gl = root.get_node("GameLog")
	desk = kit.desktop
	Engine.max_fps = 0
	print("NOTE  Kit.desktop = %s" % desk)
	_setup()
	# Start-up (1.11.2): the casino and the PC's pages compile the first time
	# they open, never at start (every script a starting page names compiles
	# before the first frame; they were a third of the 4 to 6 s start). This
	# suite names none of them, so nothing but the app could have loaded them.
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(6)
	for path in [Lazy.CASINO_PAGE, Lazy.CASINO_GAME, Lazy.PC_DESKTOP, Lazy.PC_APP_PAGE, "res://scripts/forge_page.gd", "res://scripts/slots_page.gd", "res://scripts/pc/apps/pc_pip.gd"]:
		_ok(not ResourceLoader.has_cached(path), "%s is not compiled at start" % path.get_file())
	# The speed pass: Invest, Items and Profile are made when first opened,
	# and the pages only they (or a tap) open compile with them.
	for path in [Lazy.INVEST_PAGE, Lazy.ITEMS_PAGE, Lazy.PROFILE_PAGE, Lazy.SETTINGS_PAGE, Lazy.BANK_PAGE, Lazy.ACHIEVEMENTS_PAGE, Lazy.STATS_PAGE, Lazy.REBIRTH_PAGE, Lazy.ASSET_DETAIL, Lazy.SAVES_PAGE, Lazy.STATS_CHART]:
		_ok(not ResourceLoader.has_cached(path), "%s is not compiled at start" % path.get_file())
	_ok(main._pages[1] == null and main._pages[2] == null and main._pages[3] == null and main._pages[4] == null, "only Earn is made before it opens")
	# Speed round 2: Business and all it opens, and on a phone the computer's frame.
	for path in [Lazy.BUSINESS_PAGE, Lazy.BUSINESS_DETAIL, Lazy.START_BUSINESS_PAGE, Lazy.HEAD_OFFICE_PAGE, Lazy.SMART_SPEND_FORM, Lazy.SAVE_BLOCKED_PAGE] + ([] if desk else [Lazy.GOALS_PAGE, Lazy.DESK_SIDEBAR, Lazy.DESK_TOP_BAR, Lazy.DESK_KEYS, Lazy.EARN_DESK]):
		_ok(not ResourceLoader.has_cached(path), "%s is not compiled at start" % path.get_file())
	for i in ([0, 1, 4] if desk else [0, 1, 2, 4]):
		main.show_page(i)
		await _frames(2)
	_ok(not ResourceLoader.has_cached(Lazy.CASINO_GAME), "Earn, Business, Invest and Profile open without the casino")
	main.show_page(3)
	await _frames(4)
	if desk:
		# A computer's Casino card shows only for a free Casino night, so Items
		# opens without the casino until then.
		_ok(not ResourceLoader.has_cached(Lazy.CASINO_PAGE), "Items on a computer opens without the casino")
		main.page(3)._dk_casino.visible = true
		await _frames(4)
	_ok(ResourceLoader.has_cached(Lazy.CASINO_PAGE), "Items shows the casino's picture once it is on screen")
	main.queue_free()
	await _frames(2)
	var before := _polygon_errors()
	for sz in SIZES:
		# Every game at the two smallest and one middle size (the rest only
		# the pages, so the suite stays quick).
		await _at(sz, _games_at(sz))
		var now := _polygon_errors()
		_ok(now == before, "%dx%d: every page%s drawn with no polygon the engine can't fill (%d)" % [sz.x, sz.y, " and casino game" if _games_at(sz) else "", now - before])
		before = now
	_ok(drawn > 100, "screens drawn (%d)" % drawn)
	await _long_toast()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _long_toast() -> void:
	## F1/F2: a very long toast wraps inside the screen (at most 3 lines) and,
	## on a phone, sits at the foot clear of the top title and cash area.
	root.size = Vector2i(1280, 720) if desk else Vector2i(320, 640)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(4)
	kit.clear_passing()
	var txt := "t doesn't look like a code. It has 10 letters and numbers, a Sol backup code is much longer than that, so check the whole code was copied and try again."
	kit.toast(txt)
	await _frames(6)
	var pill: Control = kit._toast
	_ok(pill != null and is_instance_valid(pill), "a long toast shows")
	if pill != null and is_instance_valid(pill):
		var scr: Vector2 = kit.screen()
		var r := pill.get_global_rect()
		_ok(r.size.x <= scr.x - 31.0, "long toast is narrower than the screen less gutters (%d of %d)" % [r.size.x, scr.x])
		var lab: Label
		for c in pill.get_children():
			if c is Label:
				lab = c
		_ok(lab != null and lab.autowrap_mode != TextServer.AUTOWRAP_OFF and lab.max_lines_visible == 3, "long toast wraps to at most 3 lines")
		# r5: what is drawn, not only the settings (round 3's check read
		# autowrap and max_lines, which were right while the label was 1 px
		# tall and drew nothing): lines shown, the label's real box holds them
		# and sits inside the pill, and its first words are on screen.
		var shown_n: int = lab.get_visible_line_count() if lab != null else 0
		var lr: Rect2 = lab.get_global_rect() if lab != null else Rect2()
		var pr: Rect2 = pill.get_global_rect()
		_ok(lab != null and shown_n == mini(3, lab.get_line_count()) and shown_n >= 2 and lr.size.y >= float(shown_n) * lab.get_line_height() - 1.0 and pr.grow(1.0).encloses(lr) and lr.size.x >= 100.0,
			"r5: a long toast draws its lines inside the pill, never an empty pill (%d lines shown, label %s, pill %s)" % [shown_n, str(lr), str(pr)])
		await create_timer(0.7).timeout
		r = pill.get_global_rect()
		_ok(r.position.x >= 0.0 and r.end.x <= scr.x, "long toast is inside the screen sideways")
		_ok(r.end.y <= scr.y, "long toast is inside the screen downwards")
		if not desk:
			_ok(r.position.y > scr.y * 0.5, "phone toast sits low, clear of the title and the cash (y %d of %d)" % [r.position.y, scr.y])
	# r7: a two-line toast shows both lines (the last one was always lost).
	kit.clear_passing()
	kit.toast("Level up needs £724 more · under a minute" if not desk else "Level up needs £724 more, which is a little under a minute away at what you earn now")
	await _frames(6)
	var lab2: Label
	for c in kit._toast.get_children():
		if c is Label:
			lab2 = c
	_ok(lab2 != null and lab2.get_line_count() == 2 and lab2.get_visible_line_count() == 2, "r7: a two-line toast shows both lines (%d of %d)" % [lab2.get_visible_line_count(), lab2.get_line_count()])
	kit.clear_passing()
	if not desk:
		# r7: the guide's slim line off Earn shows every word, on a 320 wide phone too.
		var gm = root.get_node("Game")
		gm.reset_game(true)
		gm.level = 3
		gm.cash = 0.0
		var gd = load("res://scripts/guide.gd").new()
		gd.main = main
		gd._step = 2
		main.add_child(gd)
		main.show_page(1)
		await _frames(8)
		var cut := ""
		var said: Array = []
		gd.set_process(false)   # it moves on by itself when a step is already done
		var tl: Label = gd._text
		for line in ["Back on Earn: tap to £2.9K, then open a company", "Save £500 for a PC: shares and crypto live on it", "Open App Installer to finish (Notepad is free)", "Back on Earn: open My PC, then App Installer: Notepad is free"]:
			tl.text = line
			for k in 3:
				gd._place_slim()
				await _frames(1)
			said.append(tl.get_line_count())
			if gd._slim and (tl.get_visible_line_count() < tl.get_line_count() or (tl.autowrap_mode == TextServer.AUTOWRAP_OFF and tl.get_theme_font("font").get_string_size(tl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tl.get_theme_font_size("font_size")).x > tl.size.x)):
				cut += tl.text + " | "
		_ok(gd._slim and cut == "", "r7: the guide's slim line is never cut (lines %s) %s" % [str(said), cut])
		gd._step = gd.STEPS.size() - 1
		_ok(gd._step_target() == "tab0", "r7: the last step points back to Earn from another tab (%s)" % gd._step_target())
		gd.queue_free()
	if not desk:
		# F3: the browser's Back reaches the game as the phone's back request.
		main.show_page(0)
		await _frames(2)
		main._back_armed = false
		kit.back_pressed()
		_ok(main._back_armed, "Kit.back_pressed() is the phone's back: on Earn it arms 'Swipe again to exit'")
		kit.clear_passing()
	main.queue_free()
	await _frames(2)
