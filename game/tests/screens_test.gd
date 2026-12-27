extends SceneTree
## Round 7: layout, touch, mouse and focus bugs, each with the steps that
## showed it. Real events, both designs:
##   godot --headless --path game -s res://tests/screens_test.gd
##   godot --headless --path game -s res://tests/screens_test.gd -- --desktop

var fails := 0
var main
var g
var kit
var desk := false


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _settle(t := 0.05) -> void:
	for i in 3:
		await process_frame
	await create_timer(t).timeout
	await process_frame


func _page(p: String) -> GDScript:
	return load("res://scripts/%s.gd" % p)


func _key(k: Key, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		e.shift_pressed = shift
		if k >= KEY_0 and k <= KEY_9:
			e.unicode = int(k)
		root.push_input(e, true)
		await process_frame
	await _settle(0.02)


func _mouse(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _move(pos: Vector2, rel: Vector2, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e, true)


func _tap(p: Vector2) -> void:
	_mouse(p, true)
	await process_frame
	if not desk:
		for d in [Vector2(2, 1), Vector2(3, 3)]:
			_move(p + d, Vector2(1, 1))
			await process_frame
	_mouse(p, false)
	await process_frame


func _section(i: int) -> void:
	while kit.close_top():
		await _settle(0.3)
	main._clear_stack()
	main.show_page(i)
	await _settle(0.6)


func _run() -> void:
	Engine.max_fps = 0
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = bool(kit.desktop)
	root.size = Vector2i(1440, 900) if desk else Vector2i(390, 844)
	g.reset_game(true)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.8)
	_setup()
	await _settle(0.3)
	# Earn's Next row shortens a step with no price too, never "...".
	var ep = load("res://scripts/earn_page.gd")
	var long := "Buy a unit for Hatch & Ladle in under a minute"
	var fits := func(room: float) -> String: return ep.price_kept(long, room, func(t: String) -> float: return float(t.length()))
	_ok(fits.call(60.0) == long and fits.call(42.0) == "Unit for Hatch & Ladle in under a minute" and fits.call(24.0) == "Unit for Hatch & Ladle", "Next: a step with no price drops words, not its end (%s)" % fits.call(24.0))
	if desk:
		await _lost_release()
		await _desk_words()
		await _pc_fades()
		await _rebirth_title()
		await _small_window()
		await _keyboard()
		await _second_press()
		await _sold_company()
	else:
		await _narrow()
		await _tight()
		await _split_more()
		await _extra_text()
		await _rows()
		await _turned()
		await _roulette()
		await _words_and_sliders()
		await _slow_push()
		await _double_tap()
		await _sideways_card()
		await _sold_company()
	await _r12_away_double()
	await _r12_away_buy_double()
	await _r12_reset_sun()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _setup() -> void:
	g.reset_game(true)
	g.sim_time = -1.0
	g.reduce_motion = true
	g.ui["guide_done"] = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.away_unseen = false
	g.counters["rivals"] = float(Data.RIVALS.size())
	g.unlock_all()
	g.cash = 5.0e8
	g.open_business("shop", "Screen Test")
	g.biz["shop"]["units"] = 20
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(1.0e6)
	g.deposit(1.0e6)
	g._pc_grant(["camera", "editor", "tube", "studio", "mail", "stocks", "wallet", "notes"])
	g.recalc()


# ---- a computer: a section key pressed in the middle of a drag ------------------

func _lost_release() -> void:
	## The page hides under the pressed mouse, so its release never reaches it.
	## Back there, moving the mouse with no button must drag nothing.
	await _section(main.SEC_PC)
	var sh = main._pages[main.SEC_PC].shell
	if sh.boot_screen != null and is_instance_valid(sh.boot_screen):
		sh.boot_screen.queue_free()
	sh.open_app("notes")
	await _settle(0.5)
	var w = sh.window_of("notes")
	w.set_max(false)
	w.position = Vector2(200, 120)
	w.size = Vector2(500, 380)
	await _settle(0.1)
	for how in ["title bar", "right edge", "size grip"]:
		var r: Rect2 = w.get_global_rect()
		var p: Vector2 = r.position + w.bar_rect().get_center() - Vector2(60, 0)
		if how == "right edge":
			p = r.position + Vector2(r.size.x - 2.0, r.size.y * 0.5)
		elif how == "size grip":
			p = w.grip.get_global_rect().get_center()
		_mouse(p, true)
		await process_frame
		for i in 3:
			p += Vector2(8, 0)
			_move(p, Vector2(8, 0))
			await process_frame
		_ok(Rect2(w.get_global_rect()) != r, "window, %s: the drag moves it" % how)
		main.set("_last_tab_ms", -100000)
		await _key(KEY_1)
		await _settle(0.5)
		_ok(main._current == 0, "window, %s: 1 opens Earn mid-drag" % how)
		_mouse(p, false)
		await _section(main.SEC_PC)
		var was: Rect2 = w.get_global_rect()
		p = was.get_center() if how == "title bar" else (w.grip.get_global_rect().get_center() if how == "size grip" else was.position + Vector2(was.size.x - 2.0, was.size.y * 0.5))
		for i in 4:
			_move(p, Vector2(12, 6), false)
			await process_frame
			p += Vector2(12, 6) if how == "title bar" else Vector2(-2, 0)
		_ok(w.get_global_rect() == was, "window, %s: back on My PC it doesn't follow the mouse (%s, was %s)" % [how, w.get_global_rect(), was])
		_mouse(p, true)
		_mouse(p, false)
		await process_frame
	sh.close_window(w)
	await _settle(0.3)
	var ic = null
	for b in sh.find_children("*", "Button", true, false):
		if b.get("id") != null and b.get("dragging") != null and b.is_visible_in_tree():
			ic = b
			break
	_ok(ic != null, "an icon to drag")
	if ic != null:
		var q: Vector2 = ic.get_global_rect().get_center()
		_mouse(q, true)
		await process_frame
		for i in 3:
			q += Vector2(10, 4)
			_move(q, Vector2(10, 4))
			await process_frame
		_ok(ic.dragging, "the icon is picked up")
		main.set("_last_tab_ms", -100000)
		await _key(KEY_1)
		await _settle(0.5)
		_mouse(q, false)
		await _section(main.SEC_PC)
		_move(ic.get_global_rect().get_center(), Vector2(1, 1), false)
		await process_frame
		_ok(not ic.dragging and ic.modulate.a > 0.99, "back on My PC the icon is put down")
	# A slider in Settings: it keeps the value it showed.
	var bar = _page("settings_page").DeskSlider.new(0.0, 1.0, 0.05, 0.2) if "DeskSlider" in _page("settings_page").get_script_constant_map() else null
	if bar != null:
		var got: Array = []
		bar.committed.connect(func(v): got.append(v))
		main.add_child(bar)
		bar.position = Vector2(500, 300)
		bar.size = Vector2(200, 28)
		await _settle(0.1)
		var s: Vector2 = bar.get_global_rect().get_center()
		_mouse(s, true)
		_move(s + Vector2(20, 0), Vector2(20, 0))
		await process_frame
		bar.hide()
		await process_frame
		_mouse(s, false)
		bar.show()
		await _settle(0.1)
		var v: float = bar.value
		_move(s - Vector2(60, 0), Vector2(-60, 0), false)
		await process_frame
		_ok(bar.value == v and got.size() == 1, "a slider left mid-drag stays put and is applied once (%s, %s)" % [bar.value, got])
		bar.queue_free()
	else:
		_ok(false, "Settings has its slider")


# ---- a phone: a fold's cover (280 dp, laid out 320 wide) ------------------------

func _narrow() -> void:
	kit.set_dp_scale(1.0)
	root.size = Vector2i(280, 653)
	await _settle(0.4)
	_ok(kit.narrow(), "a fold's cover is narrow")
	g.buy_asset("coin", "XRP", 1.0e6)
	for mode in ["buy", "sell", "lock", "convert"]:
		_page("trade_sheet").open("coin", "XRP", mode)
		await _settle(0.6)
		var it: Dictionary = kit._stack.back()
		var panel: Rect2 = (it["panel"] as Control).get_global_rect()
		var worst := 0.0
		var who := ""
		for b in (it["panel"] as Control).find_children("*", "BaseButton", true, false):
			if (b as Control).is_visible_in_tree():
				var r: Rect2 = (b as Control).get_global_rect()
				var over: float = r.end.x - (panel.end.x - (r.position.x - panel.position.x if r.size.x > panel.size.x * 0.5 else 12.0))
				if over > worst:
					worst = over
					who = "%s %s" % [b.get("text"), r]
		_ok(worst < 1.5, "%s sheet: as much room right as left (%.1f over %s in %s)" % [mode, worst, who, panel])
		kit.close_top()
		await _settle(0.4)
	# A row whose words take three lines keeps air above and below.
	var row = _page("row").new()
	main.add_child(row)
	row.set_texts("A title", "A second line long enough to need two lines or more here, whatever the width it gets")
	row.size = Vector2(240, 56)
	row.wrap_sub()
	await _settle(0.2)
	var text_h: float = row._m.get_combined_minimum_size().y
	_ok(row.size.y >= text_h + 12.0 and text_h > 50.0, "a three line row has room round its words (%d for %d)" % [int(row.size.y), int(text_h)])
	row.queue_free()
	_ok(_page("plinko_page").slot_num(0.6, 19.0) == ".6" and _page("plinko_page").slot_num(0.6, 26.0) == "0.6" and _page("plinko_page").slot_num(1.1, 19.0) == "1.1", "Plinko's narrow slots drop the leading 0")
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)
	var bd = _page("business_detail").new("shop")
	main._last_push_ms = -100000
	main.push(bd)
	await _settle(0.7)
	_ok(bd._up_change.text == load("res://scripts/business_detail.gd").up_fact("shop", g.biz_up_next("shop")) and bd._up_change.get_line_count() == 1, "the next upgrade is its name and one line (%s)" % bd._up_change.text.c_escape())
	main.pop()
	await _settle(0.5)
	# 1.13: Items' bonus is one row; a coin's page has "You own" before Lock; Mergers says why on the button.
	var ip = _page("items_page").new()
	main._last_push_ms = -100000
	main.push(ip)
	await _settle(0.4)
	var ib = ip.find_child("ItemsBonus", true, false)
	_ok(ib is Row and ib.is_visible_in_tree() and ib.size.y < 100.0, "Items: the bonus is one row")
	main.pop()
	await _settle(0.4)
	g.buy_asset("coin", "BTC", minf(g.cash * 0.1, 1.0e6))
	var ad = _page("asset_detail").new("coin", "BTC")
	main._last_push_ms = -100000
	main.push(ad)
	await _settle(0.4)
	_ok(g.holding(g.coins, "BTC") > 0.0 and ad._own_card.is_visible_in_tree() and ad._own_card.get_global_rect().end.y <= ad._lock_row.get_global_rect().position.y, "a coin's page: You own comes before Lock")
	main.pop()
	await _settle(0.4)
	# A tablet's company cards: a big picture, 15 px words, nothing on top of anything.
	root.size = Vector2i(820, 1180)
	await _settle(0.6)
	main.show_page(1)
	await _settle(0.6)
	var clear: bool = main._pages[1]._cards.size() > 0
	for id in main._pages[1]._cards:
		var bc = main._pages[1]._cards[id]
		bc._status.text = "Expanding · 19:59:59"
		bc._hint.text = "Earning more"
		var hint_w: float = bc._hint.get_minimum_size().x
		clear = clear and bc.size.y >= 200.0 and bc._scene.size.y > 100.0 and bc._status.position.x + bc._status.get_minimum_size().x + 8.0 <= bc._hint.position.x + bc._hint.size.x - hint_w
		clear = clear and bc._scene.get_rect().end.y <= bc._name.position.y and bc._status.get_rect().end.y <= bc._track.position.y
		bc.refresh()
	# Compare says the same words as the cards.
	var sides: Array = _page("compare_page").demand_sides()
	var said := "Earning more: %s\nEarning less: %s" % [sides[0], sides[1]]
	var on_cards := true
	for id in main._pages[1]._cards:
		var hw: String = main._pages[1]._cards[id]._hint.text
		if hw.begins_with("Earning "):
			var line := ""
			for part in said.split("\n"):
				line = part if part.begins_with(hw + ": ") else line
			on_cards = on_cards and line.contains(String(g.biz[id]["name"]))
	_ok(on_cards and not said.contains("demand") and not said.contains("Quiet"), "Compare and the cards say Earning more or less alike (%s)" % said.c_escape())
	_ok(clear, "a tablet's company cards are big and nothing overlaps (%d cards)" % main._pages[1]._cards.size())
	# The smallest phone, Extra text: the hint never sits on "Expanding".
	root.size = Vector2i(320, 568)
	g.ui["text_size"] = 1.3
	kit._sync_orientation()
	await _settle(0.6)
	var apart := true
	for id in main._pages[1]._cards:
		var bc = main._pages[1]._cards[id]
		bc.refresh()
		if bc._hint.text != "" and bc._income.position.y < 30.0:
			apart = apart and bc._status.position.x + bc._status.get_minimum_size().x + 4.0 <= bc._hint.position.x + bc._hint.size.x - bc._hint.get_minimum_size().x
	_ok(apart, "320 wide with Extra text: a card's status and hint never touch")
	g.ui["text_size"] = 1.0
	kit._sync_orientation()
	var hp = _page("home_page").new()
	main._last_push_ms = -100000
	main.push(hp)
	await _settle(0.5)
	var more_h: float = _page("items_page").gain_h(Data.HOME_BONUS)
	_ok(not hp._next.visible or hp._next.text.contains(g.money_short(more_h)), "the home's page says what the next one adds (%s)" % hp._next.text)
	main.pop()
	await _settle(0.4)
	var mp = _page("mergers_page").new()
	main._last_push_ms = -100000
	main.push(mp)
	await _settle(0.5)
	var greyed := 0
	for e in mp._cards:
		var mb: Button = e[4]
		if not g.merger_ready(e[0]) and not g.mergers.has(String(e[0]["id"])):
			greyed += 1 if mb.text == "Meet every need first" and mb.has_meta("why") and String((mb.get_meta("why") as Callable).call()) != "" else -100
	_ok(greyed > 0, "Mergers: a greyed button says why itself, a tap names the need (%d)" % greyed)
	main.pop()
	await _settle(0.4)
	root.size = Vector2i(390, 844)
	await _settle(0.6)


func _tight() -> void:
	## A split screen (360 x 400 dp) and the smallest phone held sideways (640 x 360).
	kit.set_dp_scale(1.0)
	root.size = Vector2i(360, 400)
	await _section(0)
	var earn = main._pages[0]
	var foot: float = earn._strip.get_global_rect().end.y
	var bar: float = main._nav.get_global_rect().position.y
	_ok(foot <= bar + 0.5, "split screen: Earn's three actions end above the tab bar (%d, bar at %d)" % [int(foot), int(bar)])
	_ok(earn._card.visible and earn._card.size.y >= 40.0, "split screen: the tower still shows to tap (%d high)" % int(earn._card.size.y))
	var pl = _page("plinko_page").new()
	main._last_push_ms = -100000
	main.push(pl)
	await _settle(0.8)
	_ok(pl._board.size.y >= 150.0, "split screen: Plinko has its board (%d high)" % int(pl._board.size.y))
	var got = false
	for i in 40:
		if pl._go.get_global_rect().end.y <= bar:
			got = true
			break
		var sc: Node = pl._go.get_parent()
		while sc != null and not (sc is ScrollContainer):
			sc = sc.get_parent()
		if sc == null:
			break
		(sc as ScrollContainer).scroll_vertical += 20
		await process_frame
	_ok(got, "split screen: Plinko's Drop can be reached")
	main.pop()
	await _settle(0.5)
	var li = _page("pc/minigames/lighting").new()
	var parts: Array = li._split(Rect2(0, 0, 306, 130))
	_ok((parts[0] as Rect2).size.y >= 80.0 and (parts[0] as Rect2).size.x >= 72.0, "split screen: Lighting shows the look to match (%s)" % parts[0])
	li.free()
	root.size = Vector2i(640, 360)
	g.biz["shop"]["cond"] = 0.2
	g.biz["shop"]["svc"] = true
	await _section(0)
	earn._refresh()
	earn._layout()
	await _settle(0.1)
	_ok(earn._service.visible, "sideways: Service shows (a worn company)")
	var hits: Array = [earn._tasks, earn._spend, earn._pc_btn].filter(func(b): return b.visible and b.get_global_rect().intersects(earn._service.get_global_rect()))
	_ok(hits.is_empty(), "sideways: Service doesn't cover Goals, Spend or My PC")
	earn._level_btn.set_state("Level up", "£286K · 5 min", 0.4, false)
	var tl: Label = earn._level_btn._title
	_ok(tl.get_theme_font("font").get_string_size(tl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tl.get_theme_font_size("font_size")).x <= tl.size.x, "sideways: \"Level up\" is whole beside a long price")
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)


func _split_more() -> void:
	## r8: Buy and Sell pinned above Close, My PC's Buy reachable, the Start
	## menu that shows it goes on, and no fade over a title at rest.
	kit.set_dp_scale(1.0)
	g.buy_asset("coin", "BTC", 1.0e6)
	for sz in [Vector2i(360, 400), Vector2i(600, 400)]:
		root.size = sz
		await _settle(0.4)
		for mode in ["buy", "sell", "lock", "convert"]:
			_page("trade_sheet").open("coin", "BTC", mode)
			await _settle(0.6)
			var panel: Control = kit._stack.back()["panel"]
			var go: Control = panel.find_child("TradeGo", true, false)
			var r: Rect2 = go.get_global_rect() if go != null else Rect2()
			var shown := go != null and go.is_visible_in_tree() and panel.get_global_rect().encloses(r) and root.get_visible_rect().encloses(r)
			var sc: Node = go
			while sc != null and not (sc is ScrollContainer):
				sc = sc.get_parent()
			if sc != null:
				shown = shown and (sc as Control).get_global_rect().grow(1.0).encloses(r)
			if mode == "buy" and sz.x == 360:
				# Turned to a full phone and back: one button, still in the sheet.
				root.size = Vector2i(844, 390)
				await _settle(0.4)
				_ok(go.is_visible_in_tree() and root.get_visible_rect().encloses(go.get_global_rect()), "a pinned Buy is still on screen after a turn (%s)" % go.get_global_rect())
				root.size = sz
				await _settle(0.4)
				_ok(go.is_inside_tree() and panel.is_ancestor_of(go), "and in the sheet after turning back")
			_ok(shown, "%s sheet at %s: its button shows without a scroll (%s in %s)" % [mode, sz, r, panel.get_global_rect()])
			kit.close_top()
			await _settle(0.4)
	# The least table heights never make a small phone's casino page scroll.
	root.size = Vector2i(320, 568)
	await _settle(0.4)
	for nm in ["roulette", "sicbo", "blackjack", "race"]:
		var cg = _page(nm + "_page").new()
		main._last_push_ms = -100000
		main.push(cg)
		await _settle(0.8)
		var need: float = (cg.scroll.get_child(0) as Control).get_combined_minimum_size().y
		var room: float = cg.size.y - cg.scroll.offset_top
		_ok(cg.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "320 x 568: %s fits without a scroll (%d of %d, table %d)" % [nm, int(need), int(room), int(cg.short_board().size.y)])
		main.pop()
		await _settle(0.5)
	var had: Dictionary = g.pc.duplicate(true)
	g.pc = g.pc_default()
	root.size = Vector2i(600, 400)
	await _settle(0.4)
	var pc = _page("pc/pc_desktop_page").new()
	main._last_push_ms = -100000
	main.push(pc)
	await _settle(0.8)
	_ok(pc.buy_b != null, "split screen: My PC's buy screen opens")
	if pc.buy_b != null:
		pc.scroll.scroll_vertical = 9999
		await _settle(0.1)
		var end: float = pc.buy_b.get_global_rect().end.y
		_ok(end <= main._nav.get_global_rect().position.y + 0.5, "split screen: My PC's Buy can be reached (%d, bar at %d)" % [int(end), int(main._nav.get_global_rect().position.y)])
	main.pop()
	await _settle(0.5)
	g.pc = had
	g.pc_changed.emit()
	for sz in [Vector2i(640, 360), Vector2i(600, 400), Vector2i(360, 400)]:
		root.size = sz
		await _settle(0.4)
		pc = _page("pc/pc_desktop_page").new()
		main._last_push_ms = -100000
		main.push(pc)
		await _settle(0.8)
		if pc.shell != null:
			pc.shell.toggle_menu()
			await _settle(0.4)
			var list: ScrollContainer = pc.shell.find_child("Scroll", true, false)
			_ok(list != null, "%s: the Start menu scrolls" % sz)
			if list != null:
				var row: float = (list.get_child(0).get_child(0) as Control).size.y
				var part := fposmod(list.size.y, row) / row
				_ok(part > 0.3 and part < 0.7 and list.size.y > row, "%s: the Start menu's last row is cut in half, so it reads as a list (%.2f rows)" % [sz, list.size.y / row])
		main.pop()
		await _settle(0.5)
	# r9: two rows of My PC's icons keep their names; Perfect take's rings are whole.
	root.size = Vector2i(600, 400)
	await _settle(0.4)
	pc = _page("pc/pc_desktop_page").new()
	main._last_push_ms = -100000
	main.push(pc)
	await _settle(0.8)
	var low := 0.0
	for ic in pc.shell.icons.find_children("Icon_*", "", true, false):
		if ic.position.y < pc.shell.icon_cell().y * 1.5:   # the first two rows; more scroll
			low = maxf(low, (ic.name_l as Label).get_global_rect().position.y + 16.0)
	_ok(low > 0.0 and low <= pc.shell.icon_scroll.get_global_rect().end.y, "split screen: every PC icon shows its name (%d of %d)" % [int(low), int(pc.shell.icon_scroll.get_global_rect().end.y)])
	main.pop()
	await _settle(0.5)
	var pt = _page("pc/minigames/perfect_take").new()
	var bar_r: Rect2 = pt._layout_parts(Rect2(0, 0, 540, 90))[1]
	_ok(bar_r.position.y - 16.0 >= 9.0 and bar_r.end.y <= 90.0, "split screen: Perfect take's rings sit whole over its bar (%s)" % bar_r)
	pt.free()
	await _goal_cards()
	await _service_price()
	await _buy_in_view()
	# Races: a lane's number disc (23 across) never sits on the next lane's.
	var tr = _page("race_page").TrackBack
	_ok(23.0 * tr.num_scale(16.0) <= 16.0 and tr.num_scale(40.0) == 1.0, "races: thin lanes get smaller number discs (%.2f at 16)" % tr.num_scale(16.0))
	root.size = Vector2i(1280, 800)
	await _section(3)
	var fade: Control = main.get_node("TopFade")
	_ok(not fade.visible, "a wide tablet: nothing greys the Casino's title at rest")
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)


func _buy_in_view() -> void:
	## r11: a coin's or share's page opens with Buy and Sell above the tab
	## bar: its chart gives up height where the screen is short.
	for c in [[360, 640, 1.0], [360, 640, 1.15], [360, 640, 1.3], [420, 700, 1.0], [420, 700, 1.15], [640, 800, 1.3], [673, 841, 1.0], [673, 841, 1.3], [802, 802, 1.3], [393, 873, 1.0]]:
		g.ui["text_size"] = c[2]
		root.size = Vector2i(c[0], c[1])
		await _settle(0.4)
		for kd in [["coin", "BTC"], ["share", String(Data.STOCKS[0][0])]]:
			var p = _page("asset_detail").new(kd[0], kd[1])
			main._last_push_ms = -100000
			main.push(p)
			await _settle(0.8)
			var foot: float = p._sell.get_global_rect().end.y
			var bar: float = main._nav.get_global_rect().position.y
			_ok(foot <= bar - 11.0 and p._chart.size.y >= 88.0, "%s page at %d x %d, text %.2f: Buy and Sell show above the tab bar (%d of %d, chart %d)" % [kd[0], c[0], c[1], c[2], int(foot), int(bar), int(p._chart.size.y)])
			if c[0] == 393:
				_ok(absf(p._chart.size.y - 180.0) < 1.0, "and a roomy phone keeps the full chart (%d)" % int(p._chart.size.y))
			main.pop()
			await _settle(0.4)
	g.ui["text_size"] = 1.0


func _service_price() -> void:
	## r10: Service on Earn spends money, so its price always shows.
	if g.biz.is_empty():
		g.open_business("taxi", "Taxi Co")
	var id := String(g.biz.keys()[0])
	var keep: Dictionary = g.biz[id].duplicate(true)
	for t in [1.0, 1.3]:
		g.ui["text_size"] = t
		for sz in [Vector2i(320, 568), Vector2i(280, 653), Vector2i(360, 640), Vector2i(360, 400), Vector2i(600, 400), Vector2i(640, 360), Vector2i(568, 320)]:
			root.size = sz
			g.biz[id]["svc"] = true
			g.biz[id]["cond"] = 0.3
			main.show_page(1)
			await _settle(0.3)
			main.show_page(0)
			await _settle(0.8)
			var ep = main._pages[0]
			g.biz[id]["cond"] = 0.3
			ep._refresh()
			var b: Button = ep._service
			var price: String = g.money_short(g.service_all_cost())
			var inner: float = b.size.x - b.get_theme_stylebox("normal").get_minimum_size().x
			_ok(b.visible and price in b.text and ep._text_w(b, b.text) <= inner + 0.5 and b.get_minimum_size().y <= b.size.y + 0.5,
				"Earn at %d x %d, text %.1f: Service shows its whole price ('%s', %d of %d)" % [sz.x, sz.y, t, b.text.replace("\n", " / "), int(ep._text_w(b, b.text)), int(inner)])
			for other in [ep._tasks, ep._spend, ep._pc_btn]:
				if (other as Control).is_visible_in_tree():
					_ok(not (other as Control).get_global_rect().intersects(b.get_global_rect()), "and it sits clear of %s" % other.name)
	g.biz[id] = keep
	g.recalc()
	g.ui["text_size"] = 1.0


func _rebirth_title() -> void:
	## r10: Next opens a company beside Rebirth; with points to spend its
	## title was cut to "REBI" (1366 wide, Extra text).
	var rb: Dictionary = g.rebirth.duplicate(true)
	g.rebirth["earned"] = g.rbp_spent() + 172
	g.rebirth["count"] = 3
	g._rb_cache = {}
	var cash_was: float = g.cash
	g.cash = 3.0e10   # a rebirth is ready
	g.recalc()
	if g.biz.is_empty():
		g.open_business("taxi", "Taxi Co")
	for t in [1.0, 1.3]:
		kit.set_text_scale(t)
		for sz in [Vector2i(1366, 768), Vector2i(1024, 640)]:
			root.size = sz
			main.tab_request(main.SEC_REBIRTH)
			await _settle(0.8)
			main._last_push_ms = -100000
			main.push(_page("business_detail").new(String(g.biz.keys()[0])), true)
			await _settle(1.0)
			var rp = main._pages[main.SEC_REBIRTH]
			var l: Label = rp._title_label
			var need: float = l.get_theme_font("font").get_string_size(l.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			var least := l.size.x
			for spare in [4, 12, 40, 172, 900, 4000]:   # each a button of another width
				g.rebirth["earned"] = g.rbp_spent() + spare
				g._rb_cache = {}
				for i in 3:   # it was whole on one refresh and cut on the next
					rp.refresh()
					await _settle(0.05)
					least = minf(least, l.size.x)
			_ok(rp._spend.visible and least >= need, "Rebirth beside a company at %d x %d, text %.1f: the title is whole (%d for %d, '%s')" % [sz.x, sz.y, t, int(least), int(need), rp._spend.text + ", " + rp._go.text])
			main._clear_stack()
			await _settle(0.4)
	kit.set_text_scale(1.0)
	g.rebirth = rb
	g.cash = cash_was
	g._rb_cache = {}


func _r12_mid_game() -> void:
	main._clear_stack()
	g.reset_game(true)
	g.unlock_all()
	g.ui["guide_done"] = true
	g.cash = 1.0e5
	for id in ["shop", "shipping", "taxi"]:
		g.open_business(id, "Sam's " + id)
		g.biz[id]["units"] = 2
	g.cash = 1.0e5
	g.recalc()


func _r12_away_double() -> void:
	## r12: the away card closes under a double tap on its button: the second
	## tap bought the PC or a company unit.
	for sz in ([Vector2i(1440, 900), Vector2i(1280, 720)] if desk else [Vector2i(390, 844), Vector2i(360, 640), Vector2i(844, 390)]):
		for mode in ["Claim", "Got it", "Claim, slowly", "Got it, slowly"]:
			while kit.close_top():
				await _settle(0.3)
			root.size = sz
			_r12_mid_game()
			main.show_page(1)
			await _settle(0.3)
			g.apply_offline(7200.0)
			if mode.begins_with("Got it"):
				g.claim_all()
			main.show_page(0)
			g.flush_changes()
			await _settle(1.6)
			var e = main._pages[0]
			var p: Vector2 = e._away_btn.get_global_rect().get_center()
			var firms := str(g.biz.values().map(func(x): return [x["units"], x["stage"]]))
			var c0: float = g.cash
			var on: bool = e._away_btn.is_visible_in_tree()
			await _tap(p)
			await create_timer(0.5 if mode.ends_with("slowly") else 0.12).timeout
			await _tap(p)
			await _settle(0.8)
			_ok(on and not g.away_unseen and not g.pc_owned() and g.cash >= c0 and str(g.biz.values().map(func(x): return [x["units"], x["stage"]])) == firms and main._stack.is_empty() and main._current == 0,
				"away card at %d x %d: a double tap on %s buys and opens nothing (PC %s, spent £%d)" % [sz.x, sz.y, mode, g.pc_owned(), int(maxf(0.0, c0 - g.cash))])


func _r12_away_buy_double() -> void:
	## r12: Buy on the away card, left alone after Claim, goes once used: the
	## second tap of a double tap opened the company that slid under it.
	for sz in ([Vector2i(1440, 900), Vector2i(1280, 720)] if desk else [Vector2i(390, 844), Vector2i(360, 640), Vector2i(844, 390)]):
		for gap in [0.3]:   # (at 0.12 s and on other sizes the same)
			while kit.close_top():
				await _settle(0.3)
			root.size = sz
			_r12_mid_game()
			main.show_page(1)
			await _settle(0.3)
			g.apply_offline(7200.0)
			main.show_page(0)
			g.flush_changes()
			await _settle(1.6)
			var e = main._pages[0]
			await _tap(e._away_btn.get_global_rect().get_center())   # Claim, then read the card
			await _settle(1.5)
			g.cash = float(preload("res://scripts/away_brief.gd").best().get("price", 0.0)) + 600.0   # this buy and a PC, not a second
			await _settle(1.2)
			var b: Button = e._away_buy_btn
			var on: bool = b.is_visible_in_tree() and b.text == "Buy"
			var p: Vector2 = b.get_global_rect().get_center()
			var c0: float = g.cash
			await _tap(p)
			var c1: float = g.cash
			await create_timer(gap).timeout
			await _tap(p)
			await _settle(0.8)
			_ok(on and c1 < c0 and g.cash >= c1 and not g.pc_owned() and main._stack.is_empty() and main._current == 0 and kit._stack.is_empty(),
				"away card at %d x %d: a double tap on Buy (%.2f s) buys once and opens nothing (%s, pages %d)" % [sz.x, sz.y, gap, b.text, main._stack.size()])


func _r12_reset_sun() -> void:
	## r12: Reset: a sun that was waiting stays behind with the old game.
	_r12_mid_game()
	main._clear_stack()
	main.show_page(0)
	await _settle(0.6)
	var suns := func() -> int: return main._pages[0].find_child("TowerCard", true, false).get_children().filter(func(c): return c.has_method("_catch") and not c.is_queued_for_deletion()).size()
	var suns0: int = suns.call()
	main._sun_pending = true
	g.reset_game()
	main._show_sun()
	_ok(suns0 == 0 and main._current == 0 and main._stack.is_empty() and suns.call() == 0 and not main._sun_pending, "a waiting golden sun doesn't follow you into a new game")


func _goal_cards() -> void:
	## r9: a goal whose words wrap grows its row, and the card grows with it
	## (seen cut once in a picture on a busy machine; never again, so this only guards it).
	g.ui["text_size"] = 1.3
	root.size = Vector2i(280, 653)
	await _settle(0.4)
	var keep: float = float(g.counters.get("run_twist", 0.0))
	g.counters["days_played"] = 10.0
	g.week_tick()
	var gp = _page("goals_page").new()
	main._last_push_ms = -100000
	main.push(gp)
	await _settle(0.8)
	var cut := ""
	var seen := 0
	for i in 8:
		# The three goals it was seen with, a new count each time so the rows are made again.
		var day: Array = []
		for q in [["level", "Level up"], ["deal", "Take a deal"], ["service", "Service a company"]]:
			day.append({"id": q[0], "text": q[1], "goal": 20.0, "progress": float(i), "done": false, "claimed": false})
		g.daily["tasks"] = day
		g.counters["days_played"] = 10.0 if i % 2 == 0 else 1.0
		g.counters["run_twist"] = 6.0 if i % 2 == 1 else 0.0
		g.plan_tick()
		gp.refresh()
		await _settle(1.1)
		for r in gp.find_children("*", "Button", true, false):
			if not (r is Control) or r.get_node_or_null("How") == null or not r.is_visible_in_tree():
				continue
			seen += 1
			var how: Label = r.get_node("How")
			var card: Control = r.get_parent()
			while card != null and not (card is PanelContainer):
				card = card.get_parent()
			if how.get_global_rect().end.y > r.get_global_rect().end.y or (card != null and r.get_global_rect().end.y > card.get_global_rect().end.y + 1.0):
				cut += "%d: %s. " % [i, how.text]
	_ok(seen >= 8 and cut == "", "a fold's cover at Extra text: every goal is whole in its card (%d looked at) %s" % [seen, cut])
	main.pop()
	await _settle(0.5)
	g.counters["run_twist"] = keep
	g.ui["text_size"] = 1.0


func _fade_col(f: TextureRect, top: bool) -> Color:
	var gr: Gradient = (f.texture as GradientTexture2D).gradient if f.texture != null else null
	return Color(gr.get_color(0 if top else 1), 1.0) if gr != null else Color(0, 0, 0, 0)


func _pc_fades() -> void:
	## r12: every My PC app, scrolled: a page's fades sit on the scroll's own
	## edges in the window's colour (the top one stayed 56 px down, a dark bar
	## across the list). A section's page keeps its fade under the header.
	g.cash = 1.0e12
	g._pc_grant(Data.PC_APPS.map(func(x): return String(x["id"])))
	load("res://scripts/pc/pc_boot.gd").shown = true
	for s in Data.STOCKS:
		g.buy_asset("share", s[0], 1.0e6)
	for c in Data.COINS:
		g.buy_asset("coin", c[0], 1.0e6)
	var seen := {}
	for a in Data.PC_APPS:
		var id := String(a["id"])
		main.open_pc(id)
		await _settle(0.6)
		var shell: Node = main.find_child("PcShell", true, false)
		if shell == null or shell._wins.is_empty():
			_ok(false, "My PC opens %s in a window" % id)
			continue
		var w: Control = shell._wins.back()
		w.set_max(false)
		w.size = Vector2(maxf(w.size.x, 700.0), 420.0)
		await _settle(0.4)
		for f in w.find_children("Page*Fade", "TextureRect", true, false):
			var top: bool = f.name == "PageTopFade"
			var sc: ScrollContainer = f.get_parent().scroll
			var bar := sc.get_v_scroll_bar()
			sc.scroll_vertical = 100 if top else 40
			await _settle(0.2)
			_ok(f.visible, "%s: the %s fade shows once scrolled (%d of %d)" % [id, "top" if top else "bottom", int(bar.value), int(bar.max_value)])
			var fr: Rect2 = f.get_global_rect()
			var sr := sc.get_global_rect()
			var off := (fr.position.y - sr.position.y) if top else (fr.end.y - sr.end.y)
			_ok(absf(off) < 1.0, "%s: the %s fade sits on the list's edge (%d off)" % [id, "top" if top else "bottom", int(off)])
			_ok(_fade_col(f, top).is_equal_approx(UI.PANEL), "%s: the %s fade is the window's colour (%s)" % [id, "top" if top else "bottom", _fade_col(f, top).to_html(false)])
			seen["%s %s" % [id, top]] = true
		shell.close_window(w)
		await _settle(0.2)
	for k in ["stocks true", "stocks false", "wallet true", "wallet false"]:
		_ok(seen.has(k), "both market windows were checked, top and bottom (%s)" % k)
	# Outside My PC nothing moves: the Bank's fade is under its header.
	g.unlock_all()
	main.show_page(11)
	await _settle(0.6)
	var bank = main._pages[11]
	var bf: TextureRect = bank.get_node("PageTopFade")
	bank.body.custom_minimum_size.y = bank.scroll.size.y + 300.0   # 1.13: the Bank fits this window; a longer one scrolls
	await _settle(0.2)
	bank.scroll.scroll_vertical = 60
	await _settle(0.2)
	_ok(absf(bf.offset_top - bank.scroll.offset_top) < 0.5 and bank.scroll.offset_top > 40.0, "the Bank's fade stays under its header (%d)" % int(bf.offset_top))
	_ok(bf.visible and _fade_col(bf, true).is_equal_approx(UI.BG), "and keeps the page's colour")
	main.show_page(0)
	await _settle(0.3)


func _desk_words() -> void:
	## r8: the event card says Click on a computer.
	var days: float = g.counters.get("days_played", 0.0)
	g.counters["days_played"] = 6.0   # "Tap 200 times", "Finish 1 goal (Goals tab)"
	var card = _page("city_event_card").new()
	main.add_child(card)
	await _settle(0.2)
	var seen := 0
	var clicks := 0
	for l in card.find_children("*", "Label", true, false):
		seen += 1
		if (l as Label).text.begins_with("Click "):
			clicks += 1
		_ok(not (l as Label).text.begins_with("Tap ") and not "Goals tab" in (l as Label).text, "the event card has no phone words on a computer (%s)" % l.text)
	_ok(clicks == 1, "the event card says Click (%d of %d lines)" % [clicks, seen])
	g.counters["days_played"] = days
	card.queue_free()


func _snap(_n: String) -> void:
	pass   # a picture script overrides this


func _extra_text() -> void:
	## Settings > Text size at Extra: a phone sideways and split screens.
	kit.set_dp_scale(1.0)
	g.ui["text_size"] = 1.3
	root.size = Vector2i(915, 412)
	await _section(3)
	var vp = _page("video_poker_page").new()
	main._last_push_ms = -100000
	main.push(vp)
	await _settle(0.8)
	var scr: float = kit.screen().x
	var over: Array = vp.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and b.get_global_rect().end.x > scr + 0.5)
	_ok(vp.beside and over.is_empty(), "Extra text sideways: video poker's buttons are all on the screen (%d over %d)" % [over.size(), int(scr)])
	await _snap("vp")
	main.pop()
	await _settle(0.5)
	await _wheel_fits("sideways")
	await _camera("sideways")
	root.size = Vector2i(600, 400)
	await _section(0)
	await _wheel_fits("split screen")
	await _camera("split screen")
	# The away card says the whole sentence.
	var earn = main._pages[0]
	var l: Label = earn._away_body
	_ok(l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, "the away card's words wrap, never cut")
	g.ui["text_size"] = 1.0
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)


func _rows() -> void:
	## Selling a company takes its row off the list; a locked Casino says why in full.
	await _section(1)
	g.cash = 1.0e12
	g.open_business("taxi", "To Sell")
	var bp = main._pages[1]
	bp.refresh()
	await _settle(0.3)
	var had: bool = bp._cards.has("taxi")
	g.sell_business("taxi")
	bp.refresh()
	await _settle(0.2)
	_ok(had and not bp._cards.has("taxi") and bp._cards.has("shop"), "a sold company's row goes from the list")
	_ok(_page("pc/pc_miner").payback_text().find("-") < 0, "Crypto Miner's payback is never a negative time")
	var had_nodes: Array = [g.rebirth.get("nodes", {}).duplicate(true)]
	g.rebirth["nodes"] = {}
	g._rb_cache = {}
	kit.set_dp_scale(1.0)
	root.size = Vector2i(320, 640)
	await _section(3)
	var it = main._pages[3]
	it.refresh()
	await _settle(0.3)
	var l: Label = it._casino_row.sub_l
	_ok(not l.clip_text and l.get_visible_line_count() == l.get_line_count(), "a locked Casino says its whole reason (%s)" % l.text)
	g.rebirth["nodes"] = had_nodes[0]
	g._rb_cache = {}
	g.recalc()
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)


func _turned() -> void:
	## Upright, sideways and upright again: a page still scrolls to its end,
	## and an open sheet's words stay inside it.
	kit.set_dp_scale(1.0)
	for id in ["records_page", "head_office_page"]:
		root.size = Vector2i(412, 915)
		await _section(4)
		main._last_push_ms = -100000
		var pg = _page(id).new()
		main.push(pg)
		await _settle(0.8)
		root.size = Vector2i(915, 412)
		await _settle(0.6)
		root.size = Vector2i(412, 915)
		await _settle(0.8)
		var need: float = pg._margin.get_combined_minimum_size().y - pg.scroll.size.y
		var sb: VScrollBar = pg.scroll.get_v_scroll_bar()
		_ok(need < 1.0 or sb.max_value - sb.page >= need - 2.0, "%s turned and back scrolls to its end (%d of %d)" % [id, int(sb.max_value - sb.page), int(need)])
		main.pop()
		await _settle(0.5)
	var box := PanelContainer.new()
	var l := Label.new()
	l.text = "Some words in a box inside the sheet, long enough to wrap"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = kit.sheet_width() - 40.0 - 24.0
	box.add_child(l)
	kit.sheet("Turned", "Words", [{"text": "Close"}], true, box)
	await _settle(0.5)
	root.size = Vector2i(280, 653)
	await _settle(0.6)
	var it: Dictionary = kit._stack.back()
	var panel: Rect2 = (it["panel"] as Control).get_global_rect()
	_ok(box.get_global_rect().end.x <= panel.end.x + 0.5 and panel.end.x <= kit.screen().x, "a sheet's words fit it after a fold (%d, %d)" % [int(box.get_global_rect().end.x), int(panel.end.x)])
	while kit.close_top():
		await _settle(0.4)
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)


func _roulette() -> void:
	## A square fold: every number shows, with no scroll and full size cells.
	kit.set_dp_scale(1.0)
	root.size = Vector2i(802, 802)
	await _section(3)
	var rp = _page("roulette_page").new()
	main._last_push_ms = -100000
	main.push(rp)
	await _settle(0.8)
	var last: Rect2 = (rp._cells["straight:36"] as Control).get_global_rect()
	var felt: Rect2 = rp._mat_scroll.get_global_rect()
	_ok(last.end.y <= felt.end.y + 1.0 and last.size.y >= 44.0, "a square fold: roulette shows 36 without a scroll (%d, felt ends %d, %d high)" % [int(last.end.y), int(felt.end.y), int(last.size.y)])
	await _snap("roulette")
	main.pop()
	await _settle(0.5)
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)


func _wheel_fits(where: String) -> void:
	g.casino["wheel_day"] = -1
	var ws = _page("wheel_sheet")
	ws.open()
	await _settle(0.6)
	var sheet = root.find_children("*", "Control", true, false).filter(func(c): return is_instance_of(c, ws))[0]
	sheet._spin()
	await _settle(0.6)
	var it: Dictionary = kit._stack.back()
	var panel: Rect2 = (it["panel"] as Control).get_global_rect()
	_ok(sheet._btn.get_global_rect().end.x <= panel.end.x - 8.0 and sheet._where.get_global_rect().end.x <= panel.end.x, "%s, Extra text: the wheel's prize stays on its card (%d, card ends %d)" % [where, int(sheet._btn.get_global_rect().end.x), int(panel.end.x)])
	await _snap("wheel_" + where)
	while kit.close_top():
		await _settle(0.4)


func _camera(where: String) -> void:
	main._clear_stack()
	main.open_pc("camera")
	await _settle(0.9)
	var app = main._stack.back().app
	var view: float = app.scroll.get_global_rect().size.y
	_ok(view >= 100.0 and (app.bar.get_parent() == app.content or view >= app.LOW_LIST), "%s, Extra text: Camera has room to pick a topic (%d high)" % [where, int(view)])
	await _snap("cam_" + where)
	app.scroll.ensure_control_visible(app.rec_b)
	await _settle(0.1)
	var rr: Rect2 = app.rec_b.get_global_rect()
	_ok(app.scroll.get_global_rect().grow(1.0).encloses(rr) or app.bar.get_parent() != app.content, "%s: and Record can be reached" % where)
	for id in ["beat", "focus"]:
		if app.game != null and is_instance_valid(app.game):
			app.game.queue_free()
		app.game = null
		if app.stage != null and is_instance_valid(app.stage):
			app.stage.queue_free()
		app.stage = null
		app.taking = false
		await process_frame
		app.held_first = ""
		app.keep_first = id
		app._start_take()
		await _settle(0.3)
		_ok(app.game != null, "%s: the %s game starts" % [where, id])
		if app.game == null:
			continue
		app.game.manual = true
		app.game.reduced = true
		while app.game.t < 6.0 and app.game.state != 4:
			app.game.advance(1.0 / 30.0)
		var st: Rect2 = app.game.stage_rect
		if id == "beat":
			var parts: Array = app.game._parts(Rect2(Vector2.ZERO, st.size))
			var mon: Rect2 = parts[0]
			var tl: Rect2 = parts[1]
			_ok(mon.size.y >= 50.0 and Rect2(Vector2.ZERO, st.size).grow(1.0).encloses(tl) and not mon.intersects(tl), "%s: Cut on the beat shows its picture and its clips (%s, %s in %s)" % [where, mon.size, tl, st.size])
		else:
			_ok(st.size.y >= 60.0 and app.game.ctrl_rect.size.y >= 48.0, "%s: Focus pull shows the thing to focus on (%s)" % [where, st.size])
		await _snap("take_%s_%s" % [id, where])
	main._clear_stack()
	await _settle(0.4)


func _words_and_sliders() -> void:
	# A long toast shows all the lines it says it has.
	for w in [390, 320]:
		kit.set_dp_scale(1.0)
		root.size = Vector2i(w, 640)
		await _settle(0.3)
		for t in ["Passed Sam Okonkwo and four more, you are now ranked 12th in the city", "This one is long enough that it needs three whole lines on a small phone, and every one of its lines has to be there to read, right here"]:
			kit.clear_passing()
			await _settle(0.1)
			kit.toast(t)
			await _settle(0.2)
			var l: Label = kit._toast.find_children("*", "Label", true, false)[0]
			_ok(l.get_visible_line_count() == mini(3, l.get_line_count()), "a toast at %d shows its %d lines (%d)" % [w, l.get_line_count(), l.get_visible_line_count()])
	kit.clear_passing()
	# A swipe up that begins on a sheet's money slider scrolls the sheet.
	root.size = Vector2i(360, 400)
	await _settle(0.3)
	g.buy_asset("coin", "XRP", 1.0e6)
	_page("trade_sheet").open("coin", "XRP", "buy")
	await _settle(0.6)
	var panel: Control = kit._stack.back()["panel"]
	var bars: Array = panel.find_children("*", "Control", true, false).filter(func(c): return c is TradeSheet.AmountSlider)
	_ok(bars.size() == 1, "the Buy sheet has its slider")
	if bars.size() == 1:
		var bar = bars[0]
		var sc: Node = bar.get_parent()
		while sc != null and not (sc is ScrollContainer):
			sc = sc.get_parent()
		if sc != null:
			(sc as ScrollContainer).ensure_control_visible(bar)
			await _settle(0.1)
		var before: float = bar.value
		var y0: int = (sc as ScrollContainer).scroll_vertical if sc != null else 0
		var r: Rect2 = bar.get_global_rect()
		var at := Vector2(r.position.x + r.size.x * 0.85, r.get_center().y)
		_mouse(at, true)
		await process_frame
		var way := -1.0 if y0 < 40 else 1.0
		for i in 9:
			_move(at + Vector2(1, way * 10.0 * (i + 1)), Vector2(0, way * 10.0))
			await process_frame
		_mouse(at + Vector2(1, way * 90.0), false)
		await _settle(0.1)
		_ok(is_equal_approx(bar.value, before), "a swipe that began on the slider leaves the amount (%.2f, %.2f)" % [before, bar.value])
		_ok(sc != null and absi((sc as ScrollContainer).scroll_vertical - y0) >= 20, "and scrolls the sheet")
		if sc != null:
			(sc as ScrollContainer).ensure_control_visible(bar)
			await _settle(0.1)
		r = bar.get_global_rect()
		await _tap(Vector2(r.position.x + r.size.x * 0.5, r.get_center().y))
		_ok(absf(bar.value - 0.5) < 0.03, "a tap on it still sets the amount (%.2f)" % bar.value)
	while kit.close_top():
		await _settle(0.4)
	kit.set_dp_scale(0.0)
	root.size = Vector2i(390, 844)
	await _settle(0.4)


func _slow_push() -> void:
	## A second page pushed while the first still slides (a slow phone): the
	## tab page under both must still be hidden, not show through at the side.
	g.reduce_motion = false
	await _section(4)
	var tab: Control = main._pages[4]
	main._last_push_ms = -100000
	main.push(_page("settings_page").new())
	await _settle(0.12)
	main._last_push_ms = -100000
	main.push(_page("saves_page").new())
	await _settle(1.0)
	var shown: Array = [tab, main._stack[0], main._stack[1]].filter(func(p): return (p as Control).visible)
	_ok(main._stack.size() == 2 and shown == [main._stack[1]], "two quick pushes leave only the top page showing (%d)" % shown.size())
	main.pop()
	await _settle(0.6)
	_ok(main._stack[0].visible and not tab.visible, "Back shows the first page alone")
	main.pop()
	await _settle(0.6)
	_ok(tab.visible and absf(tab.position.x) < 0.5 and tab.modulate.a > 0.99, "and Back again the tab, in place")
	g.reduce_motion = true


func _double_tap() -> void:
	## A quick double tap on a company row opens its page; the second tap used
	## to land on the page and buy a unit ("+1").
	await _section(1)
	g.biz["shop"]["units"] = 1
	g.recalc()
	var bd = _page("business_detail").new("shop")
	main._last_push_ms = -100000
	main.push(bd)
	await _settle(0.9)
	var buy: BaseButton = null
	for b in bd.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and String(b.get("text")).begins_with("+1"):
			buy = b
	_ok(buy != null, "the company page has its +1")
	if buy == null:
		return
	var at: Vector2 = buy.get_global_rect().get_center()
	main.pop()
	await _settle(0.8)
	# The page opened by a tap on that spot: the tap's own events, then the push.
	for gap in [0.12, 0.25]:
		bd = _page("business_detail").new("shop")
		main._last_push_ms = -100000
		var n: int = int(g.biz["shop"]["units"])
		_opened_by(at)
		main.push(bd)
		await create_timer(gap).timeout
		await _tap(at + Vector2(10, 8))
		await _settle(0.8)
		_ok(int(g.biz["shop"]["units"]) == n and not kit.has_open(), "a tap %d ms after the page opened buys nothing" % int(gap * 1000.0))
		_ok(main._stack.size() == 1, "and the page is open")
		if gap > 0.2:
			await _tap(at)
			await _settle(0.3)
			_ok(int(g.biz["shop"]["units"]) == n + 1, "a tap once it is there buys one")
		main.pop()
		await _settle(0.8)
	# A quick player: opened by a tap somewhere else, the first tap on the page works at once.
	bd = _page("business_detail").new("shop")
	main._last_push_ms = -100000
	var n0: int = int(g.biz["shop"]["units"])
	_opened_by(at + Vector2(0, -160))
	main.push(bd)
	await create_timer(0.15).timeout
	_ok(is_instance_valid(bd) and main._stack == [bd], "the page opened")
	var live: BaseButton = null
	for b in bd.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and String(b.get("text")).begins_with("+1"):
			live = b
	_ok(live != null, "and its +1 shows already")
	if live != null:
		await _tap(live.get_global_rect().get_center())
	await _settle(0.8)
	_ok(int(g.biz["shop"]["units"]) == n0 + 1, "a quick tap elsewhere, 150 ms after the page opened, works (%d, %d)" % [n0, int(g.biz["shop"]["units"])])
	main._clear_stack()
	await _settle(0.8)
	# The real thing: a company's row in the list, tapped twice.
	var card: Control = main._pages[1]._cards["shop"]
	var c := card.get_global_rect().get_center()
	n0 = int(g.biz["shop"]["units"])
	main._last_push_ms = -100000
	await _tap(c)
	_ok(main._stack.size() == 1, "a tap on the row opens its page")
	await create_timer(0.12).timeout
	await _tap(c)
	await _settle(0.8)
	_ok(main._stack.size() == 1 and int(g.biz["shop"]["units"]) == n0 and not kit.has_open(), "and the second tap there does nothing more")
	main._clear_stack()
	await _settle(0.5)


func _sideways_card() -> void:
	## Turned sideways with the Buy a PC card up, Earn laid itself out for ever
	## at some sizes (844x390): no frame ran again. The count cuts such a loop
	## short here, so old code fails and never hangs the suite.
	# A new player with the guide on, one company and too little for a PC.
	main.queue_free()
	await _settle(0.3)
	root.size = Vector2i(390, 844)
	kit.set_dp_scale(0.0)
	g.reset_game(true)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.8)
	g.taps = 30
	g.level = 2
	g.cash = 3000.0
	g._mark()
	await _settle(0.4)
	g.open_business("shop", "Shoppy")
	await _settle(0.8)
	g.cash = 101.0
	g._mark()
	await _settle(0.4)
	var e = main._pages[0]
	var card: Control = e._pc_card
	_ok(card.is_visible_in_tree(), "a new player with a company sees the Buy a PC card")
	var state := {"n": 0, "loops": []}
	var count := func():
		state["n"] += 1
		if state["n"] == 60:
			state["loops"].append(root.size)
			e._pc_want = false
			card.visible = false
	card.minimum_size_changed.connect(count)
	var shown := 0
	var sizes := 0
	for h in [360, 390, 393, 412]:
		for w in range(640, 961):
			state["n"] = 0
			g.cash = 101.0   # (the price on the card stays the same)
			root.size = Vector2i(w, h)
			await process_frame
			sizes += 1
			shown += int(card.is_visible_in_tree())
		if not state["loops"].is_empty():
			break
	card.minimum_size_changed.disconnect(count)
	_ok(state["loops"].is_empty(), "Earn sideways with the PC card settles at every size (%d sizes, looped at %s)" % [sizes, str(state["loops"].slice(0, 5))])
	_ok(shown == sizes, "and the card shows at each (%d of %d)" % [shown, sizes])
	root.size = Vector2i(390, 844)
	await _settle(0.3)


func _opened_by(spot: Vector2) -> void:
	## As if a tap there opens the next page pushed.
	kit._press_pos = spot
	kit._press_ms = Time.get_ticks_msec()


func _second_press() -> void:
	## A computer: the page a click or Enter opened ignores the same spot or
	## the same key for a moment, and nothing else.
	await _section(main.SEC_CASINO)
	for how in ["click", "enter"]:
		for same in [true, false]:
			await _settle(0.5)
			var pg = _page("settings_page").new()
			var hits := [0]
			var spot := Vector2(700, 500)
			if how == "click":
				_mouse(spot, true)
				_mouse(spot, false)
			else:
				await _key(KEY_ENTER)
			main._last_push_ms = -100000
			main._content.add_child(pg)
			kit.page_opened(pg)
			var b := Button.new()
			b.pressed.connect(func(): hits[0] += 1)
			b.focus_mode = Control.FOCUS_ALL
			pg.add_child(b)
			b.size = Vector2(60, 30)
			b.global_position = (spot if same else spot + Vector2(200, 0)) - Vector2(30, 15)
			await create_timer(0.15).timeout
			if how == "click":
				var at := b.get_global_rect().get_center()
				_mouse(at, true)
				await process_frame
				_mouse(at, false)
			else:
				b.grab_focus()
				await _key(KEY_ENTER if same else KEY_KP_ENTER)
			await _settle(0.1)
			_ok(hits[0] == (0 if same else 1), "%s, then the %s: %s" % [how, "same again" if same else "other one", "nothing" if same else "works at once"])
			pg.free()


# ---- a computer: the smallest window (1024 x 640) with the inspector open --------

func _small_window() -> void:
	root.size = Vector2i(1024, 640)
	await _settle(0.4)
	await _section(3)
	main._last_push_ms = -100000
	main.push(_page("items_page").CollectionPage.new(String(Data.COLLECTIONS[0]["id"])))
	await _settle(0.7)
	_ok(kit.pane_open, "the inspector is open at 1024")
	var it = main._pages[3]
	var end: float = main._pane.get_global_rect().position.x
	var out: Array = []
	for b in it.body.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and b.get_global_rect().end.x > end + 0.5:
			out.append("%s %d" % [b.name, int(b.get_global_rect().end.x)])
	_ok(out.is_empty(), "Items fits beside it: no button under the inspector at %d (%s)" % [int(end), ", ".join(out)])
	await _section(main.SEC_PC)
	var sh = main._pages[main.SEC_PC].shell
	sh.open_app("stocks")
	await _settle(0.5)
	main._last_push_ms = -100000
	main.push(_page("asset_detail").new("share", String(Data.STOCKS[0][0])))
	await _settle(0.8)
	for id in ["stocks", "wallet"]:
		if id == "wallet":
			sh.open_app(id)
			await _settle(0.6)
		var w = sh.window_of(id)
		var mk = w.find_children("*", "Control", true, false).filter(func(c): return c is DeskMarket)
		_ok(mk.size() == 1, "%s shows its market" % id)
		if mk.size() == 1:
			var need: float = mk[0].body.get_combined_minimum_size().x
			_ok(need <= mk[0]._content_w() + 0.5, "%s beside the inspector: as wide as its window (%d in %d)" % [id, int(need), int(mk[0]._content_w())])
	main._clear_stack()
	# At 1093 x 614 (a 1366 laptop at 125%): whole titles and names.
	root.size = Vector2i(1093, 614)
	await _section(4)
	main._last_push_ms = -100000
	main.push(_page("saves_page").new())
	await _settle(0.8)
	var pt: Label = main._pages[4]._title_label
	_ok(pt.get_visible_line_count() > 0 and pt.size.x >= pt.get_theme_font("font").get_string_size(pt.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt.get_theme_font_size("font_size")).x, "Profile keeps its title beside Saves (%d wide)" % int(pt.size.x))
	main._clear_stack()
	root.size = Vector2i(1024, 640)
	g.rewards = []   # with something to claim, its own panel says so and Next steps aside (1.13)
	g.away_unseen = false
	await _section(0)
	var nx = main.find_children("*", "Control", true, false).filter(func(c): return c.has_method("set_new") and c.is_visible_in_tree())
	_ok(nx.size() == 1, "Earn's Next card")
	if nx.size() == 1:
		var t := "Cash sitting idle? The Bank pays interest on every pound you leave in it, all day."
		# Earn redraws this card with its own words now and then, and a card with
		# no width yet can't tell it needs two lines (a slow machine met one of
		# them here). Like the page's own redraw, say it again until it shows.
		for i in 60:
			if nx[0].text_l.text == t and nx[0].text_l.size.y >= 30.0:
				break
			nx[0].set_step(t, "", true, false)
			nx[0].set_new(true, t)
			await process_frame
		_ok(nx[0].text_l.text == t, "the New card holds the test's words")
		_ok(nx[0].text_l.size.y >= 30.0, "a two line New card shows its words (%d high)" % int(nx[0].text_l.size.y))
	root.size = Vector2i(1440, 900)
	await _settle(0.3)
	# A right-click menu goes when the window changes size under it.
	var cm = _page("context_menu").open(Vector2(1300, 700), [{"text": "One", "call": func(): pass}])
	await _settle(0.3)
	_ok(kit.has_open(), "a menu is open")
	root.size = Vector2i(1024, 640)
	await _settle(0.5)
	_ok(not kit.has_open() and not is_instance_valid(cm), "a resize closes it")
	root.size = Vector2i(1093, 614)
	await _settle(0.3)
	# Landfall, maximised and back: its words stay above the Profile button.
	await _section(main.SEC_PC)
	g._pc_grant(["landfall"])
	sh.open_app("landfall")
	await _settle(0.8)
	var lw = sh.window_of("landfall")
	_ok(lw != null, "Landfall opens")
	if lw != null:
		lw.position = Vector2(10, 10)
		lw.size = lw.min_size()
		await _settle(0.4)
		lw.set_max(true)
		await _settle(0.5)
		lw.set_max(false)
		await _settle(0.8)
		var hl: Rect2 = lw.app.hero_l.get_global_rect()
		var pb: Rect2 = lw.app.profile_b.get_global_rect()
		_ok(hl.end.y <= pb.position.y + 0.5, "Landfall restored: its words end above Profile (%d, %d)" % [int(hl.end.y), int(pb.position.y)])
	root.size = Vector2i(1440, 900)
	await _settle(0.3)


# ---- a computer: the keyboard only -----------------------------------------------

func _focus() -> Control:
	return root.gui_get_focus_owner()


func _keyboard() -> void:
	## A dialog opened from a dialog keeps the keyboard: the page behind took
	## it back when the first one had faded, and Enter pressed a button there.
	g.reduce_motion = false
	await _section(1)
	await _key(KEY_TAB)
	var on_page := _focus()
	_ok(on_page != null, "Tab focuses something on the page")
	if on_page == null:
		return
	kit.sheet("First", "One", [{"text": "Next", "default": true, "call": func(): kit.alert("Second", "Two", [{"text": "Keep", "default": true}, {"text": "Delete"}])}, {"text": "Cancel"}])
	await _settle(0.5)
	_ok(_focus() != null and kit._stack.back()["root"].is_ancestor_of(_focus()), "the first dialog has the keyboard")
	await _key(KEY_ENTER)
	await _settle(1.0)
	_ok(kit._stack.size() == 1 and _focus() != null and kit._stack.back()["root"].is_ancestor_of(_focus()), "the second dialog keeps the keyboard once the first is gone (%s)" % _focus())
	await _key(KEY_TAB)
	_ok(kit.has_open() and kit._stack.back()["root"].is_ancestor_of(_focus()), "and Tab stays in it")
	while kit.close_top():
		await _settle(0.6)
	await _settle(0.4)
	_ok(_focus() == on_page, "both closed: the page's button has the focus back")
	# A menu gives the keyboard back too.
	_page("context_menu").open(Vector2(600, 400), [{"text": "One", "call": func(): pass}])
	await _settle(0.3)
	kit.close_top()
	await _settle(0.2)
	_ok(_focus() == on_page, "a closed menu gives the focus back (%s)" % _focus())
	# The focused button goes (Claim): the next Tab carries on near it.
	var b1 := Button.new()
	var b2 := Button.new()
	for b in [b1, b2]:
		main._pages[1].add_child(b)
		b.size = Vector2(80, 30)
	b1.position = Vector2(300, 700)
	b2.position = Vector2(300, 740)
	b1.focus_mode = Control.FOCUS_ALL
	b2.focus_mode = Control.FOCUS_ALL
	b1.grab_focus()
	await _settle(0.1)
	b1.free()
	await _settle(0.1)
	await _key(KEY_TAB)
	_ok(_focus() == b2, "the focused button gone, Tab goes to the one beside it (%s)" % _focus())
	b2.free()
	# My PC: focus moving into a window behind brings that window to the front.
	await _section(main.SEC_PC)
	var sh = main._pages[main.SEC_PC].shell
	for id in ["stocks", "wallet"]:
		sh.open_app(id)
		await _settle(0.4)
	var back = sh.window_of("stocks")
	var front = sh.window_of("wallet")
	back.position = Vector2(0, 0)
	front.position = Vector2(200, 60)
	back.size = back.min_size()
	front.size = front.min_size()
	sh.focus_window(front)
	await _key(KEY_TAB)
	await _settle(0.1)
	var inside: Array = back.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and b.focus_mode == Control.FOCUS_ALL and not b.disabled)
	_ok(not inside.is_empty(), "the window behind has buttons Tab can reach")
	if not inside.is_empty():
		inside[0].grab_focus()
		await _settle(0.1)
		_ok(sh.focused == back, "the keyboard in a window behind brings it to the front")
	g.reduce_motion = true


func _sold_company() -> void:
	## A company's page open while the company goes: sold, or an older game
	## without it put back. Every button on it is pressed at once (before the
	## page's own half-second look), then the page has closed itself. A script
	## error here fails the suite in check_all.sh.
	for how in ["sold", "restored"]:
		g.reset_game(true)
		_setup()
		g.cash = 1.0e12
		g.unlock_all()
		var code: String = g.backup_code()
		if not g.biz.has("shop"):
			g.open_business("shop", "Sam's Shop")
		main._clear_stack()
		await _settle(0.5)
		var bd = _page("business_detail").new("shop")
		main._last_push_ms = -100000
		main.push(bd)
		await _settle(0.7)
		if how == "sold":
			g.sell_business("shop")
		else:
			g.biz.erase("shop")   # as an older copy leaves it; the page is told nothing
		var n := 0
		for b in bd.find_children("*", "BaseButton", true, false):
			if is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled:
				var nm: String = (String(b.get("text")) + " " + b.tooltip_text).to_lower()
				if "back" in nm or "close" in nm:
					continue   # the page has to close itself
				b.pressed.emit()
				n += 1
		for f in ["_units_info", "_expand_info", "_upgrade_info", "_condition_info", "_on_sell", "_on_hire", "_on_buy", "_on_hold", "_on_expand", "_on_upgrade", "_on_service", "_on_model", "_on_twist"]:
			bd.call(f)
		await _settle(1.2)
		_ok(n > 3 and not main._stack.has(bd), "a company %s with its page open: every button is safe and the page closes (%d pressed)" % [how, n])
		while kit.close_top():
			await _settle(0.3)
		main._clear_stack()
		await _settle(0.4)
		if how == "restored" and code != "":
			g.open_business("shop", "Sam's Shop")
			bd = _page("business_detail").new("shop")
			main._last_push_ms = -100000
			main.push(bd)
			await _settle(0.6)
			var back: bool = g.restore_code(code)
			await _settle(1.2)
			_ok(not back or g.biz.has("shop") or not is_instance_valid(bd) or not main._stack.has(bd), "an older game put back closes the page too (%s)" % ("restored" if back else String(g.restore_error)))
