extends "res://tests/round15_test.gd"
## Round 16: a double click on a right-click menu, in My PC's Start menu or on
## one of its icons, a Landfall lost to a side, and golden suns and offers
## tapped twice or as they go. The suns and offers are "as before"; the rest
## failed before their fix.
##   godot --headless --path game -s res://tests/round16b_test.gd               (phone)
##   godot --headless --path game -s res://tests/round16b_test.gd -- --desktop  (PC)


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g._tz_ms = 1 << 60
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	await _sun_twice()
	await _offer_twice()
	if kit.desktop:
		await _menu_twice()
		await _pc_twice()
	await _lost_to_a_side()
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _press_spot(p: Vector2, bt := MOUSE_BUTTON_LEFT, dbl := false) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = bt
		e.pressed = down
		e.double_click = dbl and down
		root.push_input(e, true)
		await process_frame


func _twice(p: Vector2) -> void:
	await _press_spot(p)
	await create_timer(0.12).timeout
	await _press_spot(p, MOUSE_BUTTON_LEFT, true)
	await create_timer(0.7).timeout


func _sun() -> GoldenSun:
	var card = main._pages[0].find_child("TowerCard", true, false)
	card.spawn_sun()
	for c in card.get_children():
		if c is GoldenSun and not c.is_queued_for_deletion() and not c._caught:
			return c
	return null


func _caught_n() -> float:
	return float(g.counters.get("suns", 0.0))


func _sun_twice() -> void:
	## As before: one sun is one prize, tapped twice or on its last frame, and none once it is gone.
	g.reset_game()
	_grown()
	await _at(0)
	var s := _sun()
	s._t = Data.SUN_STAY_S * 0.5
	await create_timer(0.1).timeout
	var n := _caught_n()
	var taps: int = g.taps
	await _twice(s.get_global_rect().get_center())
	_ok(_caught_n() == n + 1.0, "sun: tapped twice, caught once (%d)" % int(_caught_n() - n))
	_ok(g.taps == taps, "sun: nor does the second tap reach the tower (%d)" % (g.taps - taps))
	s = _sun()
	s._t = Data.SUN_STAY_S * 0.97
	await process_frame
	s._catch()
	s._t = Data.SUN_STAY_S * 2.0
	await process_frame
	if is_instance_valid(s):
		s._catch()
	_ok(_caught_n() == n + 2.0, "sun: caught as it fades, once (%d)" % int(_caught_n() - n))
	await create_timer(0.7).timeout
	s = _sun()
	s._t = Data.SUN_STAY_S * 2.0
	await process_frame
	await process_frame
	_ok(not is_instance_valid(s) and _caught_n() == n + 2.0, "sun: gone when its time is up")
	await _hush()


func _offer_twice() -> void:
	## As before: an offer's button tapped twice takes it once.
	g.reset_game()
	_grown()
	g.cash = 1.0e9
	await _at(0)
	g.deal = {"kind": "order", "id": "taxi", "value": 1000.0, "title": "Quick deal", "text": "Sam's cabs", "yes": "Pay it"}
	main.open_waiting_deal()
	await create_timer(0.8).timeout
	var yes: Button = null
	for b in kit.find_children("*", "Button", true, false):
		if b.text.begins_with("Pay") and b.is_visible_in_tree():
			yes = b
	_ok(yes != null, "offer: (setup) its sheet is up")
	if yes == null:
		return
	var p0: int = g.payouts.size()
	await _twice(yes.get_global_rect().get_center())
	_ok(g.payouts.size() == p0 + 1 and g.deal.is_empty(), "offer: tapped twice, taken once (%d)" % (g.payouts.size() - p0))
	await _hush()


func _menu_twice() -> void:
	## A double click on a right-click menu's line: its second click went
	## through to the row under the menu and opened that company.
	g.reset_game()
	_grown()
	await _at(1)
	for line in ["Buy 1 unit", "Service"]:
		for b in g.biz:
			g.biz[b]["cond"] = 0.5
		var table: DeskTable = main._pages[1].find_children("*", "DeskTable", true, false).filter(func(t): return t.is_visible_in_tree())[0]
		var row: Control = table._rows_box.get_child(0)
		await _press_spot(row.get_global_rect().position + Vector2(60, 10), MOUSE_BUTTON_RIGHT)
		await create_timer(0.7).timeout
		var item: Button = null
		for b in kit.find_children("*", "Button", true, false):
			if b.text.begins_with(line) and b.is_visible_in_tree() and not b.disabled:
				item = b
		_ok(item != null, "menu: (setup) %s is offered" % line)
		if item == null:
			await _hush()
			continue
		var at := item.get_global_rect().get_center()
		var units := _units()
		await _press_spot(at)
		_ok(not kit.has_open() and (not is_instance_valid(item) or not item.is_visible_in_tree()), "menu: %s: gone at the first click" % line)
		await create_timer(0.12).timeout
		await _press_spot(at, MOUSE_BUTTON_LEFT, true)
		await create_timer(0.7).timeout
		_ok(_units() == units + (1 if line == "Buy 1 unit" else 0), "menu: %s: a double click does it once (%d)" % [line, _units() - units])
		_ok(not kit.pane_open and main._stack.is_empty(), "menu: %s: its second click opens nothing under the menu" % line)
		await _at(1)
	# Its place is free again a moment later: a click there opens the row.
	var t2: DeskTable = main._pages[1].find_children("*", "DeskTable", true, false).filter(func(t): return t.is_visible_in_tree())[0]
	await _press_spot((t2._rows_box.get_child(1) as Control).get_global_rect().get_center())
	await create_timer(0.8).timeout
	_ok(kit.pane_open or not main._stack.is_empty(), "menu: later clicks there work as ever")
	await _at(0)


func _open_apps(sh) -> Array:
	return sh.windows().map(func(w): return w.app.app_id)


func _pc_twice() -> void:
	## My PC: a double click in the Start menu opened the app and one behind
	## the line; on an icon it also pressed what was in the new window.
	_wipe_slots()
	_pc_game()
	load("res://scripts/pc/pc_boot.gd").set("shown", true)
	await _at(main.SEC_PC)
	var sh = main._pages[main.SEC_PC].shell
	for id in ["speed", "camera", "tube"]:
		sh.toggle_menu()
		await create_timer(0.7).timeout
		var line: Control = sh.menu.rows.filter(func(b): return b.id == id)[0]
		await _twice(line.get_global_rect().get_center())
		_ok(_open_apps(sh) == [id], "Start: a double click on %s opens it alone (%s)" % [id, _open_apps(sh)])
		for w in sh.windows():
			sh.request_close(w)
		await create_timer(0.7).timeout
	for id in ["stocks", "wallet"]:
		main._clear_stack()
		await create_timer(0.7).timeout
		await _twice((sh._icon_btns[id] as Control).get_global_rect().get_center())
		_ok(_open_apps(sh) == [id] and main._stack.is_empty(), "icons: a double click on %s opens it and presses nothing inside (%s, %d pages)" % [id, _open_apps(sh), main._stack.size()])
		for w in sh.windows():
			sh.request_close(w)
		await create_timer(0.7).timeout
	main._clear_stack()
	g.test_clock_s = 0.0


func _units() -> int:
	var n := 0
	for b in g.biz:
		n += int(g.biz[b]["units"])
	return n


func _lost_to_a_side() -> void:
	## A Landfall lost to two rivals together said one of them took the map alone.
	_wipe_slots()
	g.reset_game()
	_grown()
	g._pc_grant(["landfall"])
	for joined in [true, false]:
		while not kit.desktop and not main._stack.is_empty():
			main.pop()
			await create_timer(0.7).timeout
		var app = await _landfall()
		if app.sim == null or app.finished:
			_ok(false, "landfall: (setup) a match runs")
			return
		var sim = app.sim
		for c in sim.owner.size():   # rivals 2 and 3 hold everything but your start
			if sim.owner[c] == 0:
				sim._set_owner(c, 2 if c % 2 == 0 or not joined else 3)
		if joined:
			sim._ally[2] = 3
			sim._ally[3] = 2
		sim._check_end()
		app.finish()
		await create_timer(0.7).timeout
		var side: bool = "'s side took " in app.reason_l.text
		_ok(sim.over() and side == joined, "landfall: lost to %s: \"%s\"" % ["two rivals together" if joined else "one rival", app.reason_l.text])
		app.go_home()
		await create_timer(0.7).timeout
