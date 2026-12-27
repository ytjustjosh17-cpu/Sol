extends SceneTree
## Checks that dragging on a list row scrolls and does not tap it, and that a tap still works.

var fails := 0
var checked_n := 0


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	create_timer(400.0).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _ev_button(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _ev_move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _wobble_tap(p: Vector2) -> void:
	_ev_button(p, true)
	await process_frame
	for d in [Vector2(2, 1), Vector2(4, 3), Vector2(3, 5)]:
		_ev_move(p + d, Vector2(1, 1))
		await process_frame
	_ev_button(p + Vector2(3, 5), false)
	await create_timer(0.7).timeout


func _run() -> void:
	var g = root.get_node("Game")
	g.reset_game()
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	# 1.7: Shares live in the Stocks app on the PC: its page, hosted in the app's window.
	main.open_pc("stocks")
	await create_timer(0.8).timeout
	var inv = main._stack.back().app.hosted_page()
	_ok(inv is InvestPage and inv.only == 0, "the Stocks app opens the Shares page")
	var row: Control = inv._share_rows["QLM"]
	var taps := [0]
	row.pressed.connect(func(): taps[0] += 1)
	_ok(inv.scroll.scroll_vertical == 0, "starts at the top")
	# 1.8: the Bot Trader's card (1.9: the Open Pip link) sits above the market: start with the row
	# near the top of the window, so a 300 px drag has room to scroll.
	inv.scroll.scroll_vertical = maxi(0, int(row.global_position.y - inv.scroll.global_position.y) - 40)
	await create_timer(0.3).timeout
	var s0: int = inv.scroll.scroll_vertical
	var start := row.get_global_rect().get_center()
	# Drag up by 300 px starting on the row.
	_ev_button(start, true)
	await process_frame
	var p := start
	for i in 15:
		p += Vector2(0, -20)
		_ev_move(p, Vector2(0, -20))
		await process_frame
	_ev_button(p, false)
	await create_timer(0.3).timeout
	_ok(inv.scroll.scroll_vertical > s0 + 100, "dragging on a row scrolls (%d px)" % (inv.scroll.scroll_vertical - s0))
	_ok(taps[0] == 0, "dragging does not tap the row")
	_ok(not row.disabled, "row usable again after the drag")
	# A plain tap still works.
	await create_timer(1.0).timeout
	inv.scroll.scroll_vertical = s0
	await create_timer(0.3).timeout
	var c := row.get_global_rect().get_center()
	_ev_button(c, true)
	await process_frame
	_ev_button(c, false)
	await create_timer(0.2).timeout
	_ok(taps[0] == 1, "a tap still presses the row")
	# On a share page, an up/down drag on the chart scrolls; a sideways drag reads prices.
	await create_timer(0.6).timeout  # pushes within 450 ms are ignored on purpose (spam guard)
	g.cash = maxf(g.cash, 1.0e6)
	g.buy_asset("share", "NRV", 1.0e5)   # owning some makes the page long enough to scroll
	var pg = load("res://scripts/asset_detail.gd").new("share", "NRV")
	main.push(pg)
	await create_timer(0.8).timeout
	# The page is short now; add room below so there is something to scroll.
	var room_pad := Control.new()
	room_pad.custom_minimum_size = Vector2(0, 700)
	pg.body.add_child(room_pad)
	await create_timer(0.2).timeout
	var ch: Control = pg._chart
	var cs: Vector2 = ch.get_global_rect().get_center()
	_ev_button(cs, true)
	await process_frame
	var q := cs
	for i in 12:
		q += Vector2(0, -20)
		_ev_move(q, Vector2(0, -20))
		await process_frame
	_ev_button(q, false)
	await create_timer(0.3).timeout
	var room: float = pg.scroll.get_v_scroll_bar().max_value - pg.scroll.size.y   # how far this page can scroll
	_ok(room > 20.0 and pg.scroll.scroll_vertical >= minf(60.0, room - 2.0), "dragging up on the chart scrolls (%d of %d px)" % [pg.scroll.scroll_vertical, int(room)])
	pg.scroll.scroll_vertical = 0
	await create_timer(0.5).timeout
	cs = ch.get_global_rect().get_center()
	var seen := [false]
	ch.scrub.connect(func(price: float, _i: int, _n: int):
		if price > 0.0:
			seen[0] = true)
	_ev_button(cs, true)
	await process_frame
	q = cs
	for i in 8:
		q += Vector2(-15, 0)
		_ev_move(q, Vector2(-15, 0))
		await process_frame
	_ok(seen[0] and pg._scrubbing, "sideways drag reads old prices")
	_ok(pg.scroll.scroll_vertical == 0, "sideways drag does not scroll")
	_ev_button(q, false)
	await create_timer(0.2).timeout
	_ok(not pg._scrubbing, "price returns after letting go")
	# A still press, held a moment (a few px of wobble), reads the price too.
	cs = ch.get_global_rect().get_center()
	_ev_button(cs, true)
	await process_frame
	_ev_move(cs + Vector2(3, 2), Vector2(3, 2))
	await create_timer(0.5).timeout
	_ok(pg._scrubbing and pg.scroll.scroll_vertical == 0, "press and hold on the chart reads a price")
	_ev_button(cs + Vector2(3, 2), false)
	await create_timer(0.2).timeout
	_ok(not pg._scrubbing, "the held price goes on letting go")
	# A real finger wobbles a few pixels on a tap. That must still count as a tap
	# (this was broken on the phone: buttons on pages did nothing).
	main.pop()
	await create_timer(0.6).timeout
	main.show_page(1)
	await create_timer(0.6).timeout
	var newb: Button = null
	# No companies yet, so the tab shows one "Open a company" row.
	for n in main._pages[1].find_children("*", "Row", true, false):
		if n.title_l.text == "Open a company" and n.is_visible_in_tree():
			newb = n
	await _wobble_tap(newb.get_global_rect().get_center())
	_ok(main._stack.size() == 1, "wobbly tap on Open a company opens the page")
	var sb = main._stack[-1] if main._stack.size() > 0 else null
	if sb:
		var back: Button = main.back_btn
		_ok(back.visible and back.get_global_rect().position.x > 300.0, "back button sits bottom right")
		await _wobble_tap(back.get_global_rect().get_center())
		_ok(main._stack.size() == 0 and not back.visible, "wobbly tap on the back button goes back")
		# A fast double tap on Back: the second tap lands where Profile slides
		# in once Back has gone, and must not open it.
		await _wobble_tap(newb.get_global_rect().get_center())
		var bc := back.get_global_rect().get_center()
		for k in 2:
			_ev_button(bc, true)
			await process_frame
			_ev_button(bc, false)
			await process_frame
		await create_timer(0.7).timeout
		_ok(main._stack.size() == 0 and main._current == 1, "a fast double tap on Back goes back once and stays on Business (tab %d)" % main._current)
		# A page pushed and popped within a frame or two, again and again,
		# by code and by Back: no crash, nothing left on the stack.
		for gap in [0, 1, 2, 0, 1, 2]:
			main.set("_last_push_ms", -100000)
			main.push(StartBusinessPage.new())
			for f in gap:
				await process_frame
			if gap == 1:
				_ev_button(back.get_global_rect().get_center(), true)
				_ev_button(back.get_global_rect().get_center(), false)
			else:
				main.pop()
			await process_frame
			main.pop()
			for f in 3:
				await process_frame
		await create_timer(0.7).timeout
		_ok(main._stack.is_empty() and main._current == 1, "pushing and popping a page within a frame or two, six times, leaves the tab as it was")
	# Items tab: wobbly tap on Move, then on the sheet's Move button.
	g.counters["rivals"] = float(Data.RIVALS.size())  # no "rival beaten" pop-ups mid-test
	g.cash = 1.0e6
	g.recalc()
	main.show_page(3)
	await create_timer(0.8).timeout
	var items = main.page(3)
	items.refresh()
	await process_frame
	await _wobble_tap(items._move.get_global_rect().get_center())
	var kit = root.get_node("Kit")
	var sheet_btn: Button = null
	for n in kit.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and String(n.text).begins_with("Move for"):
			sheet_btn = n
	_ok(sheet_btn != null, "wobbly tap on Move opens the sheet")
	if sheet_btn:
		await _wobble_tap(sheet_btn.get_global_rect().get_center())
	_ok(g.home == 1, "wobbly tap on the sheet button moves home")
	# Collection: a quick double tap on an item buys it once and does not offer to sell.
	g.cash = 1.0e6
	await create_timer(0.6).timeout
	var cp = load("res://scripts/items_page.gd").CollectionPage.new("watches")
	main.push(cp)
	await create_timer(0.8).timeout
	var ip: Vector2 = cp._rows[0].get_global_rect().get_center()
	for k in 2:
		_ev_button(ip, true)
		await process_frame
		_ev_button(ip, false)
		await create_timer(0.1).timeout
	await create_timer(0.3).timeout
	var sell_btn := false
	for n in kit.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and String(n.text) == "Sell":
			sell_btn = true
	_ok(g.item_owned("watches", 0), "tapping an item buys it")
	_ok(not sell_btn, "a quick second tap does not offer to sell")
	main.pop()
	await create_timer(0.6).timeout
	# Earn: the goal card opens a tab.
	main.show_page(0)
	await create_timer(0.8).timeout
	var earn = main._pages[0]
	# Tapping the round Level-up button must not also tap the tower.
	g.cash = 0.0
	var lv_pressed := [0]
	earn._level_btn.pressed.connect(func(): lv_pressed[0] += 1)
	var taps0: int = g.taps
	var lp: Vector2 = earn._level_btn.get_global_rect().get_center()
	_ev_button(lp, true)
	await process_frame
	_ev_button(lp, false)
	await create_timer(0.3).timeout
	_ok(lv_pressed[0] == 1, "tapping Level up presses it")
	_ok(g.taps == taps0, "tapping Level up is not a tower tap")
	var tp: Vector2 = earn._card.get_global_rect().position + Vector2(earn._card.size.x * 0.6, earn._card.size.y * 0.4)
	_ev_button(tp, true)
	await process_frame
	_ev_button(tp, false)
	await create_timer(0.3).timeout
	_ok(g.taps == taps0 + 1, "tapping the tower still earns")
	_ok(earn.get("_goal") == null, "the Earn screen has no next-goal card (owner removed it)")
	# Hold +1 on a company to keep buying outlets.
	g.cash = 1.0e9
	g.open_business("shop", "Hold Test")
	main.show_page(1)
	await create_timer(0.8).timeout
	main.push(load("res://scripts/business_detail.gd").new("shop"))
	await create_timer(0.9).timeout
	var bd = main._stack.back()
	var u0: int = int(g.biz["shop"]["units"])
	var bp: Vector2 = bd._buy.get_global_rect().get_center()
	_ev_button(bp, true)
	await create_timer(1.5).timeout
	_ev_button(bp, false)
	await create_timer(0.3).timeout
	var bought: int = int(g.biz["shop"]["units"]) - u0
	_ok(bought >= 3 and bought <= 4, "holding +1 keeps buying (%d bought)" % bought)
	# Golden sun: it appears on Earn and a tap on it pays out.
	main.show_page(0)
	await create_timer(0.8).timeout
	var sun_card = main._pages[0].find_child("TowerCard", true, false)
	sun_card.spawn_sun()
	await create_timer(1.5).timeout
	var sun: Control = null
	for sun_ch in sun_card.get_children():
		if sun_ch.has_method("_catch"):
			sun = sun_ch
	var found := sun != null
	var suns_s: int = int(g.counters.get("suns", 0))
	var taps_s: int = g.taps
	if found:
		await _wobble_tap(sun.get_global_rect().get_center())
	_ok(found and int(g.counters.get("suns", 0)) > suns_s and g.taps == taps_s, "tapping a golden sun catches it and isn't a tower tap")
	# Trade sheet: dragging the slider (with wobble) changes the amount, and
	# the Sell button sells that much.
	g.cash = maxf(g.cash, 1.0e6)
	g.buy_asset("coin", "DOGE", 1.0e5)
	main.show_page(2)
	await create_timer(0.5).timeout
	TradeSheet.open("coin", "DOGE", "sell")
	await create_timer(0.8).timeout
	var ts = null
	for n in root.get_node("Kit").find_children("*", "TradeSheet", true, false):
		ts = n
	var q0: float = g.holding(g.coins, "DOGE")
	var ts_found: bool = ts != null
	if ts:
		var sr: Rect2 = ts._slider.get_global_rect()
		var from_p := Vector2(sr.position.x + sr.size.x * 0.5, sr.get_center().y)
		_ev_button(from_p, true)
		await process_frame
		var to_p := Vector2(sr.position.x + sr.size.x * 0.27, sr.get_center().y + 3.0)
		_ev_move(to_p, to_p - from_p)
		await process_frame
		_ev_button(to_p, false)
		await create_timer(0.2).timeout
		await _wobble_tap(ts._go.get_global_rect().get_center())
		await create_timer(0.5).timeout
	var sold: float = 1.0 - g.holding(g.coins, "DOGE") / maxf(q0, 1e-9)
	_ok(ts_found and sold > 0.15 and sold < 0.35, "dragging the slider to about a quarter sells about a quarter (%.2f)" % sold)
	# Typing an amount: a tap selects the old amount, typing £500 buys £500
	# even while cash keeps arriving.
	g.cash = 10000.0
	TradeSheet.open("coin", "DOGE", "buy")
	await create_timer(0.8).timeout
	var tb = null
	for n in root.get_node("Kit").find_children("*", "TradeSheet", true, false):
		if n.mode == "buy":
			tb = n
	var tb_found: bool = tb != null
	var spent := 0.0
	if tb:
		_ok(tb._field.select_all_on_focus, "the amount box selects its old amount on tap")
		await _wobble_tap(tb._type_btn.get_global_rect().get_center())
		_ok(tb._field.visible and tb._field.has_focus(), "tapping Type an amount opens the box")
		tb._field.text = "500"
		tb._field.text_changed.emit("500")
		g.cash += 2000.0
		g.changed.emit()
		await process_frame
		_ok(tb._field.text == "500", "live updates don't rewrite the box while typing")
		tb._field.release_focus()
		var c0: float = g.cash
		tb._confirm()
		spent = c0 - g.cash
		await create_timer(0.5).timeout
	_ok(tb_found and absf(spent - 500.0) < 0.01, "typing £500 buys exactly £500 (%.2f)" % spent)
	# Lock uses the same sheet: Max locks everything free.
	TradeSheet.open("coin", "DOGE", "lock")
	await create_timer(0.8).timeout
	var tl = null
	for n in root.get_node("Kit").find_children("*", "TradeSheet", true, false):
		if n.mode == "lock":
			tl = n
	var free0: float = g.holding(g.coins, "DOGE")
	var tl_found: bool = tl != null
	if tl:
		tl._confirm()
		await create_timer(0.5).timeout
	_ok(tl_found and g.holding(g.coins, "DOGE") < 1e-6 and absf(g.staked("DOGE") - free0) < free0 * 1e-4, "Lock sheet locks the amount shown (%s, free %.3f, staked %.3f of %.3f)" % [tl_found, g.holding(g.coins, "DOGE"), g.staked("DOGE"), free0])
	# First-time guide: starts for a new player, lets the tower be tapped,
	# moves on when the player does the thing, and Skip ends it.
	var gd_taps: int = g.taps
	var gd_biz: Dictionary = g.biz.duplicate(true)
	g.taps = 0
	g.biz = {}
	g.ui["guide_done"] = false
	g.ui["guide_step"] = 0
	main.show_page(0)
	await create_timer(0.5).timeout
	Guide.maybe_start(main)
	await create_timer(0.5).timeout
	var gd = main.find_children("*", "Guide", false, false)
	_ok(gd.size() == 1, "the guide starts for a new player")
	var gd_card: Control = main._pages[0]._card
	for k in 6:
		await _wobble_tap(gd_card.get_global_rect().get_center() + Vector2(k * 3, 0))
	await create_timer(0.3).timeout
	_ok(g.taps >= 5 and int(g.ui.get("guide_step", 0)) == 1, "taps go through the guide and it moves on (%d taps, step %d)" % [g.taps, int(g.ui.get("guide_step", 0))])
	var gd_skip: Button = null
	if gd.size() == 1:
		for bb in gd[0].find_children("*", "Button", true, false):
			gd_skip = bb
	_ok(gd_skip != null and gd_skip.size.y >= 48.0, "Skip is easy to tap")
	if gd_skip:
		await _wobble_tap(gd_skip.get_global_rect().get_center())
	await create_timer(0.6).timeout
	_ok(bool(g.ui.get("guide_done", false)) and main.find_children("*", "Guide", false, false).is_empty(), "Skip ends the guide")
	Guide.maybe_start(main)
	await process_frame
	_ok(main.find_children("*", "Guide", false, false).is_empty(), "a finished guide doesn't come back")
	g.taps = gd_taps
	g.biz = gd_biz
	g.recalc()
	# Dots: only for a reward waiting, round, and opening the tab clears it.
	g.rewards = []
	g.ui["dots_seen"] = {}
	main.show_page(1)
	await create_timer(0.5).timeout
	main._update_badges()
	_ok(not main._nav._badges[1].visible and not main._nav._badges[2].visible, "no dots for things you can merely afford")
	g.add_reward("test_goal", "goal", "Test goal", 10.0)
	main._update_badges()
	_ok(main._nav._badges[0].visible, "a reward to claim shows a dot on Earn")
	_ok(main._nav._badges[0] is Panel, "the dot is round (a rounded panel, not a square)")
	main.show_page(0)
	await create_timer(0.5).timeout
	main._update_badges()
	main.show_page(1)
	await create_timer(0.5).timeout
	main._update_badges()
	_ok(not main._nav._badges[0].visible, "opening Earn clears its dot until something new arrives")
	g.add_reward("test_goal2", "goal", "Test goal 2", 10.0)
	main._update_badges()
	_ok(main._nav._badges[0].visible, "a new reward brings the dot back")
	g.rewards = []
	main._update_badges()
	main.show_page(0)
	await create_timer(0.5).timeout
	# The RBP tree: a wobbly tap on a node opens it; a drag moves the map and
	# opens nothing.
	g.rebirth = {"count": 1, "earned": 50, "nodes": {}}
	g._rb_cache = {}
	main.show_page(4)
	await create_timer(0.5).timeout
	main.push(RebirthPage.new())
	await create_timer(1.2).timeout
	var tr_rp = main._stack.back()
	var tr_tv = tr_rp._view
	var tr_gate: Vector2 = tr_tv.global_position + tr_tv.to_screen(RebirthTree.node("emp_g"))
	await _wobble_tap(tr_gate)
	var tr_kit = root.get_node("Kit")
	var tr_opened_title := ""
	if tr_kit.has_open():
		tr_opened_title = tr_kit._stack.back().get("title", "")
	_ok(tr_opened_title == "Empire gate", "a wobbly tap on a tree node opens it (%s)" % tr_opened_title)
	while tr_kit.close_top():
		await create_timer(0.3).timeout
	await create_timer(0.4).timeout
	var tr_pan0: Vector2 = tr_tv.pan
	var tr_c0: Vector2 = tr_tv.global_position + tr_tv.size * 0.5 + Vector2(40, 60)
	_ev_button(tr_c0, true)
	await process_frame
	for k in range(1, 9):
		_ev_move(tr_c0 + Vector2(k * 10, k * 6), Vector2(10, 6))
		await process_frame
	_ev_button(tr_c0 + Vector2(80, 48), false)
	await create_timer(0.6).timeout
	_ok(tr_tv.pan.distance_to(tr_pan0) > 60.0 and not tr_kit.has_open(), "dragging moves the tree and opens nothing")
	# The +, - and centre buttons: a tap there never opens the node behind.
	var tr_bad := 0
	for tr_b in tr_tv._btns.get_children():
		var tr_bc: Vector2 = (tr_b as Control).get_global_rect().get_center()
		tr_tv.pan = (tr_bc - tr_tv.global_position) - tr_tv.size * 0.5 - Vector2(float(RebirthTree.node("emp_g")["x"]), float(RebirthTree.node("emp_g")["y"])) * tr_tv.zoom
		tr_tv.queue_redraw()
		await create_timer(0.2).timeout
		await _wobble_tap(tr_bc)
		await create_timer(0.5).timeout
		if tr_kit.has_open():
			tr_bad += 1
			while tr_kit.close_top():
				await create_timer(0.3).timeout
	_ok(tr_bad == 0, "the tree's zoom and centre buttons never open the node behind them (%d did)" % tr_bad)
	g.rebirth = {"count": 0, "earned": 0, "nodes": {}}
	g._rb_cache = {}
	main.pop()
	await create_timer(0.5).timeout
	# Tap targets: every visible button on every tab and main detail page is
	# at least 44 px each way (mobile rule). Lists the offenders.
	var small: Array = []
	checked_n = 0
	var screens: Array = []
	for ti in 5:
		main.show_page(ti)
		await create_timer(0.6).timeout
		_check_targets(main._pages[ti], small)
	for path in ["res://scripts/business_detail.gd", "res://scripts/start_business_page.gd", "res://scripts/settings_page.gd", "res://scripts/goals_page.gd", "res://scripts/rebirth_page.gd", "res://scripts/stats_page.gd"]:
		main.show_page(1)
		await create_timer(0.3).timeout
		var pg2 = load(path).new("shop") if path.ends_with("business_detail.gd") else load(path).new()
		main.push(pg2)
		await create_timer(0.8).timeout
		_check_targets(main._stack.back() if not main._stack.is_empty() else null, small)
		main.pop()
		await create_timer(0.5).timeout
	_check_targets(main.back_btn, small)
	_ok(small.is_empty(), "every button is at least 48 px (%d checked) %s" % [checked_n, ", ".join(small.slice(0, 8))])
	_ok(checked_n > 40, "the size check saw the buttons")
	# Landscape (1.2): the phone held sideways. Earn's actions and the rebirth
	# tree stay fully on screen, and the tower still pays on a tap.
	root.size = Vector2i(844, 390)
	await create_timer(0.6).timeout
	_ok(root.get_node("Kit").landscape, "a wide window switches to landscape")
	main.show_page(0)
	await create_timer(0.6).timeout
	var ls_vr := root.get_visible_rect()
	var ls_ep = main._pages[0]
	_ok(ls_vr.encloses(ls_ep._strip.get_global_rect()), "landscape: the Earn actions are fully on screen")
	var ls_c0: float = g.cash
	await _wobble_tap(ls_ep._card.get_global_rect().get_center())
	_ok(g.cash > ls_c0, "landscape: a tap on the tower earns money")
	main.push(load("res://scripts/rebirth_page.gd").new())
	await create_timer(1.0).timeout
	_ok(ls_vr.encloses(main._stack.back()._view.get_global_rect()), "landscape: the rebirth tree is fully on screen")
	main.pop()
	await create_timer(0.5).timeout
	root.size = Vector2i(390, 844)
	await create_timer(0.5).timeout
	# Batch 3 design wins: before -> after text, podium and pinned row, invest
	# totals and the property filter. Presentation only: no money moves.
	_ok(BusinessPage.change_text(100.0, 145.0) == "£100 → £145 /h (+45%)", "before -> after text reads '£100 → £145 /h (+45%)'")
	if not g.biz.is_empty():
		var bid: String = g.biz.keys()[0]
		var b3_u0 := int(g.biz[bid]["units"])
		var c_keep: float = g.cash
		var after_inc: float = BusinessPage.unit_gain(bid, 1)
		_ok(after_inc >= g.biz_income(bid) and int(g.biz[bid]["units"]) == b3_u0 and g.cash == c_keep, "a unit's before -> after leaves the game unchanged")
	var rp = RivalsPage.new()
	main.push(rp)
	await create_timer(0.8).timeout
	_ok(rp._me != null and rp._me.is_visible_in_tree() and rp._me.get_global_rect().end.y < 844.0 - 92.0, "rivals: opens on you and the people around you, no scrolling")
	rp._top_open = true
	rp.refresh()
	await create_timer(0.3).timeout
	var top3 := 0
	for tn in rp._list.find_children("*", "Row", true, false):
		if (tn as Row).title_l.text in rp._sorted(g.net_worth()).slice(0, 3).map(func(x): return String(x["name"])):
			top3 += 1
	_ok(top3 == 3, "rivals: the top three are in the list under Show richer (%d)" % top3)
	main.pop()
	await create_timer(0.5).timeout
	# Round 3: at 360x640 the pinned "You" row never lies over the rival just above
	# you, and the guide's slim line never lies over the pin.
	root.size = Vector2i(360, 640)
	await create_timer(0.5).timeout
	g.ui["guide_done"] = false
	g.ui["guide_step"] = 5
	g.ui["guide_replay"] = true
	var rgd := Guide.new()
	rgd.main = main
	main.add_child(rgd)
	var rp2 = RivalsPage.new()
	main.push(rp2)
	await create_timer(0.9).timeout
	_ok(not rp2._pin.visible, "rivals: no pinned row while your own is on screen, as the page opens")
	rp2._top_open = true   # the whole list: now your own row starts out of sight
	rp2.refresh()
	await create_timer(0.3).timeout
	var bad_over := 0
	var bad_guide := 0
	var shown_n := 0
	var vmax := int(rp2.scroll.get_v_scroll_bar().max_value)
	for v in range(0, vmax + 1, 24):
		rp2.scroll.scroll_vertical = v
		await create_timer(0.03).timeout
		rp2._place_pin()
		if rp2._pin.visible:
			shown_n += 1
			var pr2: Rect2 = rp2._pin.get_global_rect()
			var gcr: Rect2 = rgd._card.get_global_rect()
			if rgd._card.visible and gcr.size.y > 0.0 and gcr.intersects(pr2):
				bad_guide += 1
			var idx: int = rp2._me.get_index()
			if idx > 0:
				var above: Control = rp2._me.get_parent().get_child(idx - 1)
				var ar: Rect2 = above.get_global_rect()
				var vr: Rect2 = rp2.scroll.get_global_rect()
				if ar.intersects(pr2) and ar.intersects(vr):
					bad_over += 1
	_ok(shown_n > 0 and bad_over == 0, "rivals: the pinned You row never covers the rival above you (%d of %d scroll steps)" % [bad_over, shown_n])
	_ok(bad_guide == 0, "rivals: the guide line never lies over the pinned row (%d of %d)" % [bad_guide, shown_n])
	rgd.queue_free()
	g.ui["guide_done"] = true
	main.pop()
	root.size = Vector2i(390, 844)
	await create_timer(0.6).timeout
	main.show_page(2)
	await create_timer(0.4).timeout
	var ivp = main.page(2)
	ivp._seg.select(1, true)
	await create_timer(0.4).timeout
	ivp.set_prop_filter(2)
	await create_timer(0.4).timeout
	var only_locked := true
	for pi in ivp._prop_rows.keys():
		if ivp._prop_rows[pi].get_parent() == ivp._all_props and g.cash >= g.prop_price(int(pi)):
			only_locked = false
	_ok(ivp._prop_filter == 2 and only_locked, "property filter 'Locked' lists only homes you can't afford yet")
	ivp.set_prop_filter(0)
	ivp._seg.select(0, true)
	await create_timer(0.3).timeout
	# 1.3: opening and closing trade sheets leaves no stray nodes behind (each
	# portrait open used to leak its landscape columns).
	g.buy_asset("coin", "XRP", 1000.0)
	await create_timer(0.3).timeout
	var orph0 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for tm in [["coin", "XRP", "buy"], ["coin", "XRP", "convert"], ["coin", "XRP", "sell"]]:
		TradeSheet.open(tm[0], tm[1], tm[2])
		await create_timer(0.3).timeout
		root.get_node("Kit").close_top()
		await create_timer(0.5).timeout
	var orph1 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_ok(orph1 <= orph0, "trade sheets leave no orphan nodes (%d -> %d)" % [orph0, orph1])
	# Batch 3 screens A: season card, medals, profile rank/showcase/days.
	var gp3 = load("res://scripts/goals_page.gd").new()
	main.push(gp3)
	await create_timer(0.6).timeout
	_ok(gp3._season_bar != null and gp3._season_bar.is_visible_in_tree() and gp3._season_bar._icons.size() == Data.SEASON.size(), "goals: season bar shows a marker per milestone")
	main.pop()
	await create_timer(0.6).timeout
	var ap3 = load("res://scripts/achievements_page.gd").new()
	main.push(ap3)
	await create_timer(0.6).timeout
	_ok(ap3._rows.size() == g.medal_groups().size() and ap3._rows.size() < g.achievements().size(), "achievements: one medal row per kind (%d medals for %d achievements)" % [ap3._rows.size(), g.achievements().size()])
	main.pop()
	await create_timer(0.6).timeout
	main.show_page(4)
	await create_timer(0.5).timeout
	var pp3 = main.page(4)
	_ok(pp3._rank_l.text == String(g.rank_title()["title"]) and pp3._show_box.get_child_count() == Data.SHOWCASE_MAX and pp3._days_row.title_l.text == "Days played", "profile: rank title, four showcase slots and days played")
	await _company_double_taps(g, main)
	await _casino_edge(g, main)
	await _title_row(g, main)
	await _top_strip(g, main)
	await _sheet_drag(g, main)
	await _guide_on_pages(g, main)
	await _guide_rings(g, main)
	await _capped_miner(g, main)
	await _double_tap_checks(main, g)
	await _bot_taps(g, main)
	await _unlock_taps(g, main)
	await _hunt_c(g, main)
	await _night_taps(g, main)
	await _move_taps(g, main)
	await _small_extra(g, main)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _bot_taps(g, main) -> void:
	## 1.8: the Bot Trader (1.9: in Pip, its own app): a fast double tap on
	## Get Starter buys one bot; Deposit and Withdraw open one sheet each and
	## move nothing; a wobbly tap on Deposit still opens it. The Shares page's
	## Open Pip link opens one page.
	await _settle(main)
	g.cash = 1.0e9
	g._pc_grant(["stocks", "pip"])
	main.set("_last_push_ms", -100000)
	main.open_pc("stocks")
	await create_timer(0.8).timeout
	var inv = main._stack.back().app.hosted_page()
	var link = inv._pip_link
	await _bring(inv.scroll, link)
	var n0: int = main._stack.size()
	await double_tap(link.get_global_rect().get_center())
	_ok(main._stack.size() == n0 + 1 and main._stack.back() is PcAppPage and main._stack.back().app is PcPip,
		"pip: a double tap on Open Pip opens one Pip page (%d pages)" % (main._stack.size() - n0))
	await _settle(main)
	main.set("_last_push_ms", -100000)
	main.open_pc("pip")
	await create_timer(0.8).timeout
	var pip = main._stack.back().app
	await _bring(pip.scroll, pip._get)
	var price: float = g.bot_price()
	await double_tap(pip._get.get_global_rect().get_center())
	var sheets: Array = []
	for it in root.get_node("Kit")._stack:
		sheets.append(String(it.get("title", "")))
	_ok(g.bot_tier() == 1 and g.bot_price() > price and not sheets.has("Deposit to the bot"), "bot: a double tap on Get Starter buys one bot and opens nothing under the finger (tier %d, open: %s)" % [g.bot_tier(), sheets])
	await _settle(main)
	main.set("_last_push_ms", -100000)
	main.open_pc("pip")
	await create_timer(0.8).timeout
	pip = main._stack.back().app
	pip.refresh_app()
	await create_timer(0.3).timeout
	var d0: float = float(g.bot["dep"])
	await _sheet_double_tap(pip, pip._in, "the bot's Deposit", func(): return float(g.bot["dep"]) == d0)
	await _sheet_double_tap(pip, pip._in, "the bot's Deposit", func(): return float(g.bot["dep"]) == d0, false)
	g.bot_deposit(1.0e6)
	pip.refresh_app()
	await create_timer(0.3).timeout
	var w0: float = float(g.bot["wd"])
	await _sheet_double_tap(pip, pip._out, "the bot's Withdraw", func(): return float(g.bot["wd"]) == w0)
	# A strategy card: a double tap opens one buy card and buys nothing.
	var lv: int = g.bot_up_level("strat")
	await _sheet_double_tap(pip, pip._strat_cards[1], "Pip's Balanced card", func(): return g.bot_up_level("strat") == lv)
	await _settle(main)


func _unlock_taps(g, main) -> void:
	## C1 (1.9): a fast double tap on Earn's New line opens one Bank page
	## and the line goes; a wobbly tap on the Next unlock chip is a tap on
	## the tower (the chip never takes it).
	# Start on a clear Earn: a card or page left by the step before (Pip's)
	# swallowed the taps now and then (1.9).
	var kit = root.get_node("Kit")
	var nk := 0
	while kit.close_top() and nk < 10:
		nk += 1
		await create_timer(0.3).timeout
	main._clear_stack()
	main.show_page(0)
	await _settle(main)
	var earn_p: Control = main._pages[0]
	var tw := 0
	while not earn_p.is_visible_in_tree() and tw < 30:   # wait until Earn is really on screen (a CI flake)
		tw += 1
		await create_timer(0.1).timeout
	g.unlocks = g.unlocks_default()
	for other in ["pc", "property", "goals"]:   # only the Bank is new (net worth had opened Property too)
		g.unlocks["open"][other] = true
		g.unlocks["seen"][other] = true
	g.unlocks["open"]["bank"] = true   # just opened, not looked at yet
	g.rewards.clear()   # a reward to claim would come first in the row
	var earn = main._pages[0]
	earn._refresh()
	await create_timer(0.3).timeout
	main.set("_last_push_ms", -100000)
	var n0: int = main._stack.size()
	_ok(earn._next.visible and earn._next_target == "unlock:bank", "unlock: Earn's Next row shows the Bank's New line (%s)" % earn._next_l.text)
	await double_tap(earn._next.get_global_rect().get_center())
	if main._stack.size() == n0:
		# Nothing opened: on a loaded machine the taps can land before the row
		# settles (a CI flake in 1.9). Try again once; two pages still fail.
		var hov = root.gui_get_hovered_control()
		print("NOTE  unlock: the double tap opened nothing, trying again (row %s at %s, earn shown %s, stack %d, hovered %s, sheet %s, away %s, target %s)" % [earn._next.visible, str(earn._next.get_global_rect()), earn.is_visible_in_tree(), main._stack.size(), str(hov.name) + " " + str(hov.get_path()) if hov != null else "none", str(root.get_node("Kit").get("pane_open")), str(earn._away.visible), earn._next_target])
		await create_timer(0.5).timeout
		main.set("_last_push_ms", -100000)
		await double_tap(earn._next.get_global_rect().get_center())
	_ok(main._stack.size() == n0 + 1 and main._stack.back() is BankPage and not g.unlock_is_new("bank"),
		"unlock: a double tap on the New line opens one Bank page and it is seen (%d pages)" % (main._stack.size() - n0))
	await _settle(main)
	# The chip itself (a rich test game is past every threshold, so it is
	# shown by hand here; smoke _c1 checks when it shows).
	earn._unl_l.text = "Next: Property at %s" % g.unlock_need_text("property")
	earn._unl_box.visible = true
	await process_frame
	var cp: Vector2 = earn._unl_box.get_global_rect().get_center()
	var shown: bool = earn._unl_box.is_visible_in_tree()
	var t0: int = g.taps
	var n1: int = main._stack.size()
	await _wobble_tap(cp)
	await create_timer(0.3).timeout
	_ok(shown and g.taps > t0 and main._stack.size() == n1, "unlock: a tap on the Next unlock chip taps the tower (%d taps)" % (g.taps - t0))
	g.unlock_all()
	await _settle(main)


func _kit_button(kit, words: String) -> Button:
	for n in kit.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and String(n.text) == words:
			return n
	return null


func _move_taps(g, main) -> void:
	## Saves (1.13; Move to another device from 1.12): a wobbly tap on Profile's
	## row opens the one page; Get a game here takes a pasted code and asks before replacing;
	## Cancel keeps the game.
	var kit = root.get_node("Kit")
	await _settle(main)
	main.show_page(4)
	await create_timer(0.6).timeout
	var row: Control = main.page(4).find_child("Saves", true, false)
	_ok(row != null and row.is_visible_in_tree() and main.page(4).find_child("MoveRow", true, false) == null, "saves: Profile has one row for saving and moving, Saves")
	if row == null:
		return
	await _bring(main.page(4).scroll, row)
	await double_tap(row.get_global_rect().get_center())
	await create_timer(0.5).timeout
	_ok(main._stack.size() == 1 and main._stack.back() is SavesPage, "saves: a double tap on the row opens one page (%d)" % main._stack.size())
	if main._stack.is_empty():
		return
	var sv = main._stack.back()
	var code: String = g.short_code()
	var cash0: float = g.cash
	var get_b: Control = sv.find_child("CloudRestore", true, false)
	var bk: Control = sv.find_child("BackupCode", true, false)
	_ok(get_b != null and bk != null and get_b.global_position.y < sv.find_child("Slot1", true, false).global_position.y, "saves: another device comes first (a game from elsewhere, a backup code), then the games")
	await _wobble_tap(bk.get_global_rect().get_center())
	await create_timer(0.5).timeout
	var copy_b: Button = _kit_button(kit, "Copy code")
	_ok(copy_b != null and (bk as Row).sub_l.text != "Last backup: today", "saves: Backup code opens the code; opening it alone is no backup (%s)" % (bk as Row).sub_l.text)
	if copy_b != null:
		copy_b.pressed.emit()
	await create_timer(0.5).timeout
	_ok((bk as Row).sub_l.text == "Last backup: today", "saves: copying the code is the backup, and its row says when (%s)" % (bk as Row).sub_l.text)
	kit.close_top()
	await create_timer(0.5).timeout
	if get_b == null:
		await _settle(main)
		return
	await _wobble_tap(get_b.get_global_rect().get_center())
	await create_timer(0.5).timeout
	var box: LineEdit = kit.find_child("MoveBox", true, false)
	_ok(box != null and box.is_visible_in_tree(), "move: Get a game here shows a box for the code")
	if box != null:
		box.text = "  " + MoveDevice.link(code) + "\n"
		var cont := _kit_button(kit, "Continue")
		if cont:
			await _wobble_tap(cont.get_global_rect().get_center())
			await create_timer(0.5).timeout
		var cancel := _kit_button(kit, "Cancel")
		var asked := _kit_button(kit, "Replace") != null
		if cancel:
			await _wobble_tap(cancel.get_global_rect().get_center())
			await create_timer(0.5).timeout
		_ok(asked and is_equal_approx(g.cash, cash0), "move: a pasted link asks before it replaces the game, and Cancel keeps it")
	await _settle(main)


func _hunt_c(g, main) -> void:
	## Hunt C: the away card's loan words and limit, the briefing's wait, the
	## Level and Boost tiles' words, the Rush claim line and the guide's rings.
	await _settle(main)
	main.show_page(0)
	await create_timer(0.4).timeout
	var earn = main._pages[0]
	# C1: a loan that took pay is said, first, and the body gives the net
	_ok(EarnPage.away_body(40.0e6, 0.0, 8.0e6).contains("earned") and EarnPage.away_body(40.0e6, 0.0, 8.0e6).contains("to your loan") and not EarnPage.away_body(40.0e6, 0.0, 8.0e6).contains("in your cash"),
		"away card: with a loan the body says the net, not 'in your cash' (%s)" % EarnPage.away_body(40.0e6, 0.0, 8.0e6))
	_ok(EarnPage.away_body(1000.0, 0.0, 0.0).ends_with("in your cash"), "away card: no loan, the same words as before")
	_ok(EarnPage.away_body(167.0e3, 0.0, 194.9e3).contains(g.money_short(194.9e3)), "away card: a loan payment bigger than the pay shows in full (%s)" % EarnPage.away_body(167.0e3, 0.0, 194.9e3))
	var notes: String = earn._away_notes_lines({"parts": {"loan_repaid": 100.0, "videos": 50.0, "dividends": 10.0, "mined": 5.0, "interest": 3.0}}, 2)
	_ok(notes.split("\n")[0].contains("Loan repaid"), "away card: Loan repaid is the first note (%s)" % notes.replace("\n", " / "))
	# C3: the briefing's wait is part of its key
	var b1 := {"name": "Shop", "what": "One more", "price": 5000.0, "can": false, "wait": "5 min"}
	var b2 := b1.duplicate()
	b2["wait"] = "4 min"
	_ok(AwayBrief.key([], b1) != AwayBrief.key([], b2), "away brief: a changed wait changes the key, so the row is rewritten")
	# C9: a Rush claim row says what the Earn chip says
	# A long reward name wraps on a narrow phone, never "..."; a short one keeps the usual height.
	if not root.get_node("Kit").desktop:
		var cl2 := ClaimList.new()
		var hold := Control.new()
		root.add_child(hold)
		var rows2: Array = []
		for t2 in ["Refit the corner shop done", "Tap 50"]:
			var r2: Control = cl2._row({"key": "x", "kind": "job", "title": t2, "amount": 1.0e6})
			hold.add_child(r2)
			r2.size = Vector2(225 if rows2.is_empty() else 360, 0)
			rows2.append(r2)
		for f2 in 6:
			await process_frame
		var tl: Label = rows2[0].title_l
		_ok(tl.get_line_count() > 1 and tl.get_visible_line_count() == tl.get_line_count() and tl.size.y > 20.0 and rows2[0].size.y > rows2[1].size.y,
			"claim row: a long name wraps and the row grows (%d lines, %d high, a short one %d)" % [tl.get_line_count(), rows2[0].size.y, rows2[1].size.y])
		_ok(absf(rows2[1].custom_minimum_size.y - root.get_node("Kit").row_h(true)) < 8.0, "claim row: a short name keeps the usual height (%d, usual %d)" % [rows2[1].custom_minimum_size.y, root.get_node("Kit").row_h(true)])
		hold.queue_free()
		cl2.free()
	_ok(ClaimList.boost_text("rush").begins_with("×2 companies, rent"), "claim row: Rush says companies and rent (%s)" % ClaimList.boost_text("rush"))
	# C10: the goal lines say Tap on a phone
	_ok(not Data.goal_how("boost").contains("Press") and not Data.goal_how("expand").contains("Press") and not Data.goal_how("level").contains("Press"), "goal lines: Tap, not Press, on a phone")
	# C5 / C6: the tiles
	var keep_taps: int = g.taps
	g.taps = 5
	earn._tick()
	_ok(String(earn._level_btn._full).begins_with("Level up"), "level tile: says Level up, not the next level's number (%s)" % earn._level_btn._full)
	if g.boost_ready() and not g.boost_active():
		_ok(String(earn._boost_btn._full_v) == "Tap first", "boost tile: before 20 taps it says to tap the tower (%s)" % earn._boost_btn._full_v)
		g.taps = 25
		earn._tick()
		_ok(String(earn._boost_btn._full_v) == "Ready", "boost tile: ready says Ready (%s)" % earn._boost_btn._full_v)
	g.taps = keep_taps
	# C7: Claim shuts the card and the tower ignores touches for the same moment
	g.rewards = []
	g.add_reward("hc_away", "goal", "Away test", 10.0)
	g.away_unseen = true
	var keep_mf: int = earn._card.mouse_filter
	earn._on_away()
	_ok(earn._card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "away card: the tower ignores touches just after Claim")
	await create_timer(0.7).timeout
	_ok(earn._card.mouse_filter == keep_mf, "away card: and takes them again after")
	g.rewards = []
	# r6: a long main line (with a loan repaid) gets the card's width: Got
	# it goes under, and every word is drawn (it was cut "· £121K t…").
	var aw_vis: bool = earn._away.visible
	var parts0: Dictionary = g.away_parts.duplicate(true)
	var unseen0: bool = g.away_unseen
	g.rewards = []
	var earned0: float = g.away_earned
	var secs0: float = g.away_seconds
	g.away_parts = {"loan_repaid": 1.21e5}
	g.away_earned = 2.1e5
	g.away_seconds = 9.0 * 3600.0
	g.away_unseen = true
	earn._away_brief_ms = -10000
	earn._refresh()
	earn._layout()
	await create_timer(0.4).timeout
	var ab: Label = earn._away_body
	var abw: float = ab.get_theme_font("font").get_string_size(ab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, ab.get_theme_font_size("font_size")).x
	_ok(not earn._away.visible or ab.text == "" or abw <= ab.size.x + 1.0, "away card: the main line with a loan is drawn in full (%s: %d of %d wide)" % [ab.text, int(abw), int(ab.size.x)])
	g.away_parts = parts0
	g.away_earned = earned0
	g.away_seconds = secs0
	g.away_unseen = unseen0
	earn._away.visible = aw_vis
	# C8: the guide's ring for Buy a PC off Earn, and its words in My PC
	var gd := Guide.new()
	gd.main = main
	gd._step = 8
	main.show_page(1)
	await create_timer(0.3).timeout
	_ok(gd._step_target() == "tab0", "guide: step 9 off Earn points at the Earn tab (%s)" % gd._step_target())
	gd._step = 9
	_ok(gd._step_text() != "" and not gd._installer_open(), "guide: step 10 has words and the installer is not open")
	gd.free()
	# Round 3: the last step never waits on a price; it names the free Notepad.
	var keep_cash: float = g.cash
	g.cash = 0.0
	var gd2 := Guide.new()
	gd2.main = main
	gd2._step = 9
	_ok(gd2._step_text().contains("Notepad"), "guide: step 10 with no cash says Notepad is free (%s)" % gd2._step_text())
	gd2.free()
	g.cash = keep_cash
	# Round 3: on a company page of a small screen the +1 is scrolled above the guide line.
	if not g.biz.is_empty():
		root.size = Vector2i(360, 640)
		await create_timer(0.5).timeout
		g.ui["guide_done"] = false
		g.ui["guide_step"] = 3
		g.ui["guide_replay"] = true
		var bk0: Dictionary = g.biz.duplicate(true)
		for bid in g.biz.keys():
			g.biz[bid]["units"] = 1   # the "buy units" step only runs while no company has two
			g.biz[bid]["stage"] = 1
		var gd3 := Guide.new()
		gd3.main = main
		main.add_child(gd3)
		main.push(BusinessDetail.new(String(g.biz.keys()[0])))
		await create_timer(1.2).timeout
		var buy: Control = (main._stack.back() as BusinessDetail)._buy
		var line: Rect2 = gd3._card.get_global_rect()
		_ok(buy.get_global_rect().end.y <= line.position.y + 1.0 and buy.get_global_rect().position.y >= 0.0, "guide: the +1 is not under the guide line on a company page at 360x640 (buy %s, line %s)" % [buy.get_global_rect(), line])
		_ok(gd3._step == 3 and gd3._ring.size != Vector2.ZERO, "guide: the +1 step is on and rings the button (step %d, ring %s)" % [gd3._step, gd3._ring])
		g.biz = bk0
		gd3.queue_free()
		main.pop()
		g.ui["guide_done"] = true
		root.size = Vector2i(390, 844)
		await create_timer(0.5).timeout
	# Round 3: Profile's Money list has a Loan row (a minus) and its shares add up to 100.
	var sh: Array = ProfilePage.shares([50.0, 30.0, 20.0 / 3.0 * 2.0, 1.0, 0.0, 0.0, 0.0])
	var sh_sum := 0
	for x in sh:
		sh_sum += int(x)
	_ok(sh_sum == 100, "profile: the money shares add up to 100 (%s = %d)" % [str(sh), sh_sum])
	if not root.get_node("Kit").desktop:
		var had_loan: bool = not g.loan().is_empty()
		if not had_loan:
			g.cash = maxf(g.cash, 1.0e6)
			g.take_loan(minf(1000.0, g.loan_limit()))
		main.show_page(4)
		await create_timer(0.6).timeout
		var pp = main.page(4)
		pp.refresh()
		await create_timer(0.2).timeout
		var ll: Control = pp.find_child("LoanLine", true, false)
		_ok(ll != null and ll.is_visible_in_tree() and not g.loan().is_empty(), "profile: with a loan the Money list has a Loan row")
		if ll != null:
			var lv: Label = ll.get_child(2)
			_ok(lv.text.begins_with("-") and lv.get_theme_color("font_color") == UI.DOWN, "profile: the Loan row is a minus in the token colour (%s)" % lv.text)
		var pct_sum := 0
		for m in pp._money:
			pct_sum += int(String((m[3] as Label).text).trim_suffix("%"))
		_ok(pct_sum <= 100, "profile: the shares shown add up to at most 100 (%d)" % pct_sum)
	main.show_page(0)
	await create_timer(0.3).timeout


func _within(rc: Node) -> String:
	## The first button or label past the screen's right edge, else "".
	var w := root.get_visible_rect().size.x
	for c in rc.find_children("*", "Control", true, false):
		if (c is Button or c is Label) and (c as Control).is_visible_in_tree() and (c as Control).get_global_rect().end.x > w + 1.0:
			return "%s ends at %.0f of %.0f" % [c.get("text"), (c as Control).get_global_rect().end.x, w]
	return ""


func _small_extra(g, main) -> void:
	## 320 x 568 at Extra text (the 1.12.x testers' phone).
	var kit = root.get_node("Kit")
	await _settle(main)
	var ts = g.ui.get("text_size", 1.0)
	var size0 := root.size
	g.ui["text_size"] = 1.3
	root.size = Vector2i(320, 568)
	await create_timer(0.7).timeout
	# A pick row never cuts its name to fit its value.
	kit.pick("Where to?", [["a", "Markets", null, "12 nodes · income +100%"], ["b", "Empire", null, "3"]], null, func(_v): pass)
	await create_timer(0.7).timeout
	var cut: Array = []
	for b in kit._stack.back()["root"].find_children("*", "Button", true, false):
		var bt := b as Button
		if not ["Markets", "Empire"].has(bt.text):
			continue
		var sb := bt.get_theme_stylebox("normal")
		if bt.get_theme_font("font").get_string_size(bt.text, HORIZONTAL_ALIGNMENT_LEFT, -1, bt.get_theme_font_size("font_size")).x > bt.size.x - sb.get_margin(SIDE_LEFT) - sb.get_margin(SIDE_RIGHT) + 0.5:
			cut.append(bt.text)
	_ok(cut.is_empty(), "small: pick rows show every name in full (%s)" % str(cut))
	await _settle(main)
	# The wheel's result doesn't push Close off the screen.
	g.casino["wheel_day"] = 0
	WheelSheet.open()
	await create_timer(0.7).timeout
	var sheet = kit._stack.back()
	var wheel: Array = sheet["panel"].find_children("*", "", true, false).filter(func(x): return x is WheelSheet)
	wheel[0]._spin()
	await create_timer(0.9).timeout
	var bottom := 0.0
	for b in sheet["panel"].find_children("*", "Button", true, false):
		if (b as Button).text == "Close":
			bottom = (b as Button).get_global_rect().end.y
	_ok(bottom > 0.0 and bottom <= root.get_visible_rect().size.y, "small: after a spin Close stays on screen (ends at %.0f)" % bottom)
	await _settle(main)
	# The away card leaves Level up, Boost and Auto taps above the tab bar.
	g.cash = 4.0e7
	g.buy_asset("coin", "XRP", 6.0e4)
	g.stake("XRP", 1.0)
	g.take_loan(g.loan_limit() * 0.5)
	g.apply_offline(26.0 * 3600.0)
	await _settle(main)
	main.show_page(0)
	await create_timer(0.9).timeout
	var earn = main._pages[0]
	var nav_top: float = main._nav.get_global_rect().position.y
	var tray: float = earn._auto_btn.get_global_rect().end.y
	_ok(earn._away.visible and tray <= nav_top + 1.0, "small: the away card leaves the tray above the tab bar (ends %.0f, bar %.0f)" % [tray, nav_top])
	# Its details sheet has every line, and the away limit keeps its minutes.
	var det: Button = earn._away_more_b
	_ok(det.is_visible_in_tree() and det.size.y >= 47.0 and det.size.x >= 47.0, "small: the away card has a Details target (%s)" % det.size)
	_ok([earn._away_title, earn._away_body, det, earn._away_btn].all(func(x): return x.is_visible_in_tree()) and not earn._away_buy_btn.is_visible_in_tree(), "small: its face is the time, the money and one button")
	await double_tap(det.get_global_rect().get_center())
	await create_timer(0.5).timeout
	_ok(kit._stack.size() == 1 and _says_all(kit._stack.back()["root"]).contains("the away limit") and g.away_unseen, "small: Details opens one sheet with the away limit (%d)" % kit._stack.size())
	await _settle(main)
	_ok(earn._away_more.contains("Locked coins") or not g.away_parts.get("staking", 0.0) >= 1.0, "small: the away details list every line (%s)" % earn._away_more.replace("\n", " / "))
	_ok(earn.cap_words(10.25) == "10h 15m" and earn.cap_line(10.25).contains("10h 15m"), "away limit: 10.25 h reads 10h 15m (%s)" % earn.cap_words(10.25))
	g.away_unseen = false
	earn._refresh()
	# Sorting by "Pays most" keeps the Stocks window inside the screen.
	g.ui["sort"] = "pays"
	var app = PcAppPage.new("stocks")
	main.push(app)
	await create_timer(1.2).timeout
	_ok(_within(app) == "", "small: Stocks sorted by Pays most stays on screen (%s)" % _within(app))
	g.ui["sort"] = ""
	await _settle(main)
	# A mined coin's page too.
	g.buy_miner()
	g.buy_asset("coin", "AVAX", 1.0e4)
	g.set_mine_target("AVAX")
	var coin = AssetDetail.new("coin", "AVAX")
	main.push(coin)
	await create_timer(1.0).timeout
	_ok(_within(coin) == "", "small: a mined coin's page stays on screen (%s)" % _within(coin))
	_ok(InvestPage.swing_text("SOL").begins_with("Swings ") and AssetDetail.info_line("coin", "SOL").contains("Swings about "), "coins: one wording for the daily swing (%s)" % AssetDetail.info_line("coin", "SOL"))
	await _settle(main)
	g.ui["text_size"] = ts
	root.size = size0
	await create_timer(0.5).timeout


func _press_in(kit, text: String) -> void:
	if kit.has_open():
		for b in kit._stack.back()["root"].find_children("*", "Button", true, false):
			if (b as Button).text == text:
				(b as Button).pressed.emit()
				return


func _night_taps(g, main) -> void:
	## C5: a fast double tap on Earn's Casino night line opens one casino and
	## takes the pile once; leaving ends the night and pays back at most it.
	await _settle(main)
	var rb0: int = int(g.rebirth.get("count", 0))
	g.rebirth["count"] = 0
	g.casino["night"] = 1
	g.casino["chips"] = 0.0
	g.rewards.clear()
	var earn = main._pages[0]
	main.show_page(0)
	earn._refresh()
	await create_timer(0.3).timeout
	main.set("_last_push_ms", -100000)
	var n0: int = main._stack.size()
	var cash0: float = g.cash
	_ok(earn._next.visible and earn._next_target == "night", "night: Earn's Next row offers the Casino night (%s)" % earn._next_l.text)
	await double_tap(earn._next.get_global_rect().get_center())
	await create_timer(0.4).timeout
	_ok(main._stack.size() == n0 + 1 and main._stack.back() is CasinoPage and g.night_active() and g.chips() == g.night_given() and g.night_given() > 0.0,
		"night: a double tap opens one casino and takes the pile once (%d pages, chips %s)" % [main._stack.size() - n0, g.money_short(g.chips())])
	var pg = main._stack.back()
	pg.refresh()
	_ok(not pg._wallet_btns.visible and pg._night_l.visible and pg._night_l.get_global_rect().size.y >= 14.0, "night: the lobby shows the Casino night line and no Buy or Cash out")
	var kit = root.get_node("Kit")
	main._on_back()
	await create_timer(0.7).timeout
	_ok(kit.has_open() and g.night_active() and main._stack.back() == pg, "night: Back asks before ending the night")
	_press_in(kit, "Stay")
	await create_timer(0.7).timeout
	_ok(g.night_active() and main._stack.back() == pg, "night: Stay keeps the night going")
	main.set("_last_tab_ms", -100000)
	main.tab_request(0)
	await create_timer(0.7).timeout
	_ok(kit.has_open() and g.night_active() and main._stack.back() == pg, "night: another tab asks before ending the night too")
	_press_in(kit, "Stay")
	await create_timer(0.7).timeout
	_ok(g.night_active() and main._stack.back() == pg, "night: Stay on the tab question keeps the night going")
	main.back_btn.pressed.emit()
	await create_timer(0.7).timeout
	_press_in(kit, "Leave")
	await create_timer(0.9).timeout
	_ok(not g.night_active() and g.night_state() != 2 and g.chips() == 0.0 and g.cash - cash0 >= g.night_given() - 0.01 and g.cash - cash0 < g.night_given() * 1.5, "night: leaving ends it and pays back the pile (%s)" % g.money_short(g.cash - cash0))
	g.rebirth["count"] = rb0
	g.casino["night"] = 3
	await _settle(main)


func _capped_miner(g, main) -> void:
	## a3 M7: while a new graphics card would add nothing, My Computer's Buy
	## only says why (it once took the money). 1.7: the card is a part.
	await _settle(main)
	g.cash = 1.0e15
	if g.rigs_total() == 0:
		g.buy_asset("coin", "BTC", 1000.0)
		g.buy_miner()
	var keep_hash = g.miners.get("hash", 0.0)
	var keep_cool = g.miners.get("cool", 0)
	g.miners["hash"] = 1.0e30   # far past the cap: the next card adds nothing
	g.miners["cool"] = g.miner_up_max("cool")   # cooling done: now a card adds nothing at all
	main.set("_last_push_ms", -100000)
	main.open_pc("computer")
	await create_timer(0.8).timeout
	var comp = main._stack.back().app if not main._stack.is_empty() else null
	_ok(comp is PcComputer, "My Computer opens as its own page")
	if comp is PcComputer:
		comp.pick("gpu")
		await create_timer(0.3).timeout
		var n0: int = g.rigs_total()
		_ok(g.part_block_reason("gpu") != "", "capped card: the game refuses it (%s)" % g.part_block_reason("gpu"))
		await _wobble_tap(comp.buy_b.get_global_rect().get_center())
		_ok(g.rigs_total() == n0, "capped card: a tap buys nothing (%d -> %d)" % [n0, g.rigs_total()])
	g.miners["hash"] = keep_hash
	g.miners["cool"] = keep_cool
	await _settle(main)


func _guide_on_pages(g, main) -> void:
	## a3 M5/M6: the guide stays (slim) on a company page and rings its buy
	## button; while it runs, Earn holds its next-step line.
	await _settle(main)
	var keep_biz: Dictionary = g.biz.duplicate(true)
	g.biz = {}
	g.open_business("shop", "Guide Test")
	g.biz["shop"]["units"] = 1
	g.biz["shop"]["stage"] = 1
	var keep_done = g.ui.get("guide_done", true)
	g.ui["guide_done"] = false
	g.ui["guide_step"] = 3   # "Buy units, expand when full"
	var gd := Guide.new()
	gd.main = main
	main.add_child(gd)
	await create_timer(0.5).timeout
	main._pages[0].refresh()
	await create_timer(0.2).timeout
	_ok(not main._pages[0]._next.visible, "guide: Earn's next-step line waits while the guide talks")
	main.show_page(1)
	await create_timer(0.4).timeout
	var bd = BusinessDetail.new("shop")
	main.push(bd)
	await create_timer(0.9).timeout
	var buy_r: Rect2 = Rect2(bd._buy.get_global_rect().position - gd.global_position, bd._buy.size)
	var bdp: Page = main._stack.back()
	var foot: Control = main.get_node("BottomFade").get_node_or_null("GuideFoot")
	_ok(foot != null and foot.is_visible_in_tree() and foot.get_global_rect().position.y <= gd._card.get_global_rect().position.y and bdp.foot_room > 0, "guide: rows end above its line on a phone (solid from %s, line at %s, room %d)" % [foot.get_global_rect().position.y if foot != null else -1.0, gd._card.get_global_rect().position.y, bdp.foot_room])
	_ok(gd._card.visible and gd._slim and gd._ring.size != Vector2.ZERO and gd._ring.grow(2.0).encloses(buy_r), "guide: on the company page it stays and rings +1 (card %s slim %s ring %s buy %s step %d)" % [gd._card.visible, gd._slim, str(gd._ring), str(buy_r), gd._step])
	main.pop()
	await create_timer(0.5).timeout
	gd.finish()
	await create_timer(0.5).timeout
	g.ui["guide_done"] = keep_done
	g.biz = keep_biz
	g.recalc()


func _guide_rings(g, main) -> void:
	## 1.6: in the pick list the guide rings the cheapest company you can
	## open; short of a unit's price it says how much to tap for and rings
	## the tower (Earn) or the Earn tab.
	await _settle(main)
	var keep_biz: Dictionary = g.biz.duplicate(true)
	var keep_cash: float = g.cash
	var keep_done = g.ui.get("guide_done", true)
	g.biz = {}
	g.cash = 1.0e6
	g.recalc()
	g.ui["guide_done"] = false
	g.ui["guide_step"] = 2   # "Open your first company"
	var gd := Guide.new()
	gd.main = main
	main.add_child(gd)
	main.show_page(1)
	await create_timer(0.4).timeout
	var sp := StartBusinessPage.new()
	main.push(sp)
	await create_timer(0.9).timeout
	var pick := Guide._cheapest_pick()
	var tile: Control = sp._tiles[pick][0] if pick != "" and sp._tiles.has(pick) else null
	var tr := Rect2(tile.get_global_rect().position - gd.global_position, tile.size) if tile != null else Rect2()
	_ok(tile != null and gd._ring.size != Vector2.ZERO and gd._ring.grow(2.0).intersects(tr) and gd._ring.get_center().distance_to(tr.get_center()) < 4.0,
		"guide: in the pick list it rings the cheapest company (%s, ring %s)" % [pick, str(gd._ring)])
	main.pop()
	await create_timer(0.5).timeout
	g.open_business("shop", "Guide Test")
	g.biz["shop"]["units"] = 1
	g.biz["shop"]["stage"] = 1
	g.cash = 0.0
	g.recalc()
	gd._step = 3
	gd._show_step()
	main.show_page(0)
	await create_timer(0.6).timeout
	var unit: float = Guide._first_unit_cost()
	var tower: Rect2 = Rect2(main._pages[0]._card.get_global_rect().position - gd.global_position, main._pages[0]._card.size)
	_ok(gd._text.text == "Tap to %s, then buy units" % g.money_short(unit) and gd._ring.size != Vector2.ZERO and tower.encloses(gd._ring),
		"guide: short of a unit it says \"%s\" and rings the tower" % gd._text.text)
	# A page pushed over Earn hides the tower: no ring floats over that page.
	main.push(BusinessDetail.new("shop"))
	await create_timer(0.6).timeout
	_ok(gd._ring.size == Vector2.ZERO and not gd._card.visible, "guide: a page over Earn hides the tower's ring and card (ring %s, card %s)" % [str(gd._ring), gd._card.visible])
	main.pop()
	await create_timer(0.6).timeout
	_ok(gd._ring.size != Vector2.ZERO and gd._card.visible, "guide: back on Earn the ring and card are there again")
	# r5: from another tab the step says where to go and rings Earn's tab.
	main.show_page(1)
	await create_timer(0.6).timeout
	_ok(gd._text.text.begins_with("Back on Earn: ") and gd._ring.size != Vector2.ZERO and gd._card.visible, "guide: from another tab a tap step says Back on Earn and rings its tab (%s)" % gd._text.text)
	gd._step = 0
	gd._show_step()
	await create_timer(0.3).timeout
	_ok(gd._code.text == "Cloud code?" and gd._code.tap_rect().size.y >= 48.0 and gd._code._has_point(Vector2(4.0, gd._code.size.y * 0.5 + 23.0)), "guide: Cloud code? takes a tap 48 high (%s)" % gd._code.tap_rect())
	_ok(not gd._code.visible, "guide: off Earn the slim line has no Cloud code? button")
	main.show_page(0)
	await create_timer(0.6).timeout
	_ok(gd._code.visible == gd.offers_code(), "guide: back on Earn Cloud code? shows again when offered")
	gd.finish()
	await create_timer(0.5).timeout
	g.ui["guide_done"] = keep_done
	g.biz = keep_biz
	g.cash = keep_cash
	g.recalc()


func _says_all(n: Node) -> String:
	return " | ".join(n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text))


func _title_row(g, main) -> void:
	## 1.13: a page's title stands beside the cash pill, never under it. A
	## long name, or cash grown too wide, puts it back on a row of its own.
	await _settle(main)
	var cash0: float = g.cash
	g.cash = 4.2e6
	for i in [1, 2, 3, 4]:
		main.show_page(i)
		await create_timer(0.6).timeout
		var p: Page = main._pages[i]
		var t: Rect2 = p._title_label.get_global_rect()
		var pill: Rect2 = main.cash_pill.get_global_rect()
		var right: float = t.position.x + p._band_need(p._title_label.get_theme_font_size("font_size"))
		_ok(p.title_in_band() and absf(t.get_center().y - pill.get_center().y) <= 4.0 and right + 12.0 <= pill.position.x, "%s: the title shares the cash's row (title %s to %d, pill %s)" % [p.title, t, int(right), pill])
	var p4: Page = main._pages[4]
	p4.set_title("A Very Long Company Name Indeed")
	await create_timer(0.3).timeout
	_ok(not p4.title_in_band() and p4._title_label.get_global_rect().position.y >= main.cash_pill.get_global_rect().end.y, "a long title keeps a row of its own under the pill")
	p4.set_title("Profile")
	await create_timer(0.3).timeout
	g.cash = 9.99e303
	g.sci = true
	g.flush_changes()
	await create_timer(0.6).timeout
	var over: float = p4._title_label.get_global_rect().position.x + p4._band_need(p4._title_label.get_theme_font_size("font_size"))
	_ok(not p4.title_in_band() or over <= main.cash_pill.get_global_rect().position.x, "cash grown wide never runs into the title (to %d, pill from %d)" % [int(over), int(main.cash_pill.get_global_rect().position.x)])
	g.sci = false
	g.cash = cash0
	g.flush_changes()
	await _settle(main)


func _sheet_drag(g, main) -> void:
	## A card caught while it still slides stops under the finger; dragged,
	## held still and let go it springs back; a flick closes it.
	var kit = root.get_node("Kit")
	await _settle(main)
	g.reduce_motion = false
	var sheet: Control = kit.sheet("Drag me", "A card to drag about.", [{"text": "Done", "style": "primary"}])
	while kit._stack.is_empty() or kit._stack.back()["panel"].modulate.a <= 0.0:
		await process_frame
	var pn: Control = kit._stack.back()["panel"]
	var rest: float = kit._stack.back()["geo"]["rest"]
	var at := pn.get_global_rect().position + Vector2(pn.size.x * 0.5, 40.0)
	_ev_button(at, true)
	await process_frame
	var y0 := pn.position.y
	for i in 8:
		await process_frame
	var still := absf(pn.position.y - y0) < 0.5
	_ev_move(at + Vector2(0, 40), Vector2(0, 40))
	await process_frame
	var followed := absf(pn.position.y - (y0 + 40.0)) < 1.5
	_ok(still and followed, "a card caught as it opens stops under the finger and follows it (rest %.0f, caught %.0f, after 40: %.0f)" % [rest, y0, pn.position.y])
	await create_timer(0.2).timeout
	_ev_button(at + Vector2(0, 40), false)
	await create_timer(0.6).timeout
	_ok(is_instance_valid(sheet) and kit.has_open() and absf(pn.position.y - rest) < 1.0, "a card dragged, held still and let go springs back to its place")
	if not kit.has_open():
		return
	_ev_button(at, true)
	for i in 4:
		await process_frame
		_ev_move(at + Vector2(0, 25.0 * (i + 1)), Vector2(0, 25))
	_ev_button(at + Vector2(0, 100), false)
	await create_timer(0.5).timeout
	_ok(not kit.has_open() and not is_instance_valid(sheet), "a card flicked down closes")
	while kit.close_top():
		await create_timer(0.3).timeout


func _top_strip(g, main) -> void:
	## a3 M9: once a page scrolls, a solid strip with its name sits under the
	## cash pill, so the pill never covers a control and the page is named.
	await _settle(main)
	main.show_page(1)
	await create_timer(0.4).timeout
	var bd = BusinessDetail.new("shop")
	main.push(bd)
	await create_timer(0.8).timeout
	var strip: Control = main.get_node_or_null("TopStrip")
	_ok(strip != null and not strip.visible, "top strip: hidden while the page title shows")
	bd.scroll.scroll_vertical = 400
	await create_timer(0.3).timeout
	var pill: Rect2 = main.cash_pill.get_global_rect()
	var ok: bool = strip != null and strip.visible and strip.get_global_rect().encloses(pill) and strip.mouse_filter == Control.MOUSE_FILTER_STOP
	var lbl: Label = strip.find_child("TopStripTitle", true, false) if strip != null else null
	_ok(ok and lbl != null and lbl.text == bd.title and lbl.get_global_rect().end.x <= pill.position.x, "top strip: scrolled, a solid strip names the page (%s) and holds the cash pill" % (lbl.text if lbl != null else "-"))
	bd.scroll.scroll_vertical = 0
	await create_timer(0.3).timeout
	_ok(strip != null and not strip.visible, "top strip: gone again at the top")
	# a3 H2: each block shows one fact; a wobbly tap on it opens the rest.
	var kit = root.get_node("Kit")
	for nm in ["UnitsInfo", "ExpandInfo", "UpgradeInfo", "ConditionInfo"]:
		var blk: Control = bd.find_child(nm, true, false)
		if blk == null or not blk.is_visible_in_tree():
			_ok(nm == "ConditionInfo" and blk != null, "company: %s block is there" % nm)
			continue
		await _bring(bd.scroll, blk)
		await _wobble_tap(blk.get_global_rect().get_center())
		_ok(kit.has_open(), "company: a tap on the %s block opens its details" % nm)
		while kit.has_open():
			kit._stack.back()["close"].call()
			await create_timer(0.4).timeout
	main.pop()
	await create_timer(0.5).timeout


func _double_tap(p: Vector2) -> void:
	## Two quick taps on one spot (a frame apart, well under 100 ms).
	for k in 2:
		_ev_button(p, true)
		await process_frame
		_ev_button(p, false)
		await process_frame
	await create_timer(0.6).timeout


func _company_double_taps(g, main) -> void:
	## One-shot buttons on a company act once on a fast double tap.
	g.cash = 1.0e15
	for bid in ["shop", "shipping"]:
		if not g.biz.has(bid):
			g.open_business(bid, "Test " + bid)
		g.biz[bid]["stage"] = 6   # upgrades open by stage
	main.show_page(1)
	await create_timer(0.4).timeout
	var bd = BusinessDetail.new("shop")
	main.push(bd)
	await create_timer(0.8).timeout
	bd.scroll.ensure_control_visible(bd._up_btn)
	await create_timer(0.3).timeout
	# Bring it to the middle of the screen: "visible" in the scroll can still
	# be under the floating tab bar, where a finger can't reach it.
	bd.scroll.scroll_vertical += int(bd._up_btn.get_global_rect().get_center().y - root.get_visible_rect().size.y * 0.5)
	await create_timer(0.3).timeout
	var lv0: int = g.biz_up_level("shop")
	await _double_tap(bd._up_btn.get_global_rect().get_center())
	_ok(g.biz_up_level("shop") == lv0 + 1, "company: a double tap on the upgrade buys one, not two (%d -> %d)" % [lv0, g.biz_up_level("shop")])
	main.pop()
	await create_timer(0.5).timeout
	# Contracts: the row (with its chevron) opens a confirm; nothing starts on the tap.
	g.biz["shipping"].erase("job")
	var sd = BusinessDetail.new("shipping")
	main.push(sd)
	await create_timer(0.8).timeout
	var jrow: Control = sd._job_box.get_child(0) if sd._job_box.get_child_count() > 0 else null
	_ok(jrow != null, "company: contract offers show")
	if jrow != null:
		# Mid-screen, clear of the floating tab bar.
		sd.scroll.scroll_vertical += int(jrow.get_global_rect().get_center().y - 400.0)
		await create_timer(0.3).timeout
		# One tap here: its small card floats right under the row, so a double
		# tap can press Start until Kit.sheet waits a moment after opening.
		await _sheet_double_tap(sd, jrow, "a contract", func(): return g.job("shipping").is_empty())
	main.pop()
	await create_timer(0.5).timeout
	# Merge: one merger per double tap, and the next one (which opens in its
	# place) isn't folded shut by the second tap.
	for need in [["dealer", 3], ["factory", 3]]:
		if not g.biz.has(need[0]):
			g.open_business(need[0], "Test " + need[0])
		g.biz[need[0]]["stage"] = need[1]
	g.mergers.erase("retail")
	var mp = MergersPage.new()
	main.push(mp)
	await create_timer(0.8).timeout
	var mbtn: Button = mp._cards[0][4]
	mp.scroll.scroll_vertical += int(mbtn.get_global_rect().get_center().y - 400.0)
	await create_timer(0.3).timeout
	var mc0: float = g.cash
	await _double_tap(mbtn.get_global_rect().get_center())
	_ok(g.mergers.has("retail") and absf(mc0 - g.cash - 6.0e6) < 1.0e5 and (mp._cards[1][2] as Control).visible, "mergers: a double tap merges once and the next merger stays open")
	main.pop()
	await create_timer(0.5).timeout
	# Things that open a confirm card: the second tap of a double tap must not
	# press the card's button (it floats where the tap was).
	var sb = StartBusinessPage.new()
	main.push(sb)
	await create_timer(0.8).timeout
	for b in g.businesses():
		if not g.owns(b["id"]):
			var oid: String = b["id"]
			await _sheet_double_tap(sb, sb._tiles[oid][0], "a company to open", func(): return not g.owns(oid))
			break
	main.pop()
	await create_timer(0.5).timeout
	var ho = HeadOfficePage.new()
	main.push(ho)
	await create_timer(0.8).timeout
	g.upgrades.erase("deals")
	await _sheet_double_tap(ho, ho._rows["deals"], "a head office upgrade", func(): return not g.has_up("deals"))
	main.pop()
	await create_timer(0.5).timeout
	# 1.12.x: Compare's rows open a card; a double tap buys nothing.
	var cmp = ComparePage.new()
	main.push(cmp)
	await create_timer(0.8).timeout
	_ok(cmp._rows.size() > 0, "compare: rows to tap (%d)" % cmp._rows.size())
	if cmp._rows.size() > 0:
		var owned := func() -> String:   # cash ticks up on its own: compare what is owned
			var t := ""
			for id in g.biz.keys():
				t += "%s:%d:%d:%d," % [id, int(g.biz[id]["units"]), int(g.biz[id]["stage"]), int(g.biz[id].get("ups", 0))]
			return "%s|%s|%s|%s" % [t, str(g.props.keys()), str(g.synergies.keys()), str(g.upgrades.keys())]
		var o0: String = owned.call()
		await _sheet_double_tap(cmp, cmp._rows[0], "a Compare row", func(): return owned.call() == o0)
		await _wobble_tap(cmp._rows[0].get_global_rect().get_center())
		var kit2 = root.get_node("Kit")
		_ok(kit2._stack.size() == 1, "compare: a wobbly tap opens the card")
		kit2.close_top()
		await create_timer(0.5).timeout
	main.pop()
	await create_timer(0.5).timeout
	g.rebirth["earned"] = int(g.rebirth.get("earned", 0)) + 100000
	var rp4 = RebirthPage.new()
	main.push(rp4)
	await create_timer(1.0).timeout
	var tv = rp4._view
	var spot := Vector2.INF
	var nid := ""
	# The highest open node on the map: the card that opens sits at the
	# bottom, so under a slow machine (two frames past Kit.OPEN_GUARD_MS)
	# the second tap can't land on its Buy button.
	for n in RebirthTree.nodes():
		var at: Vector2 = tv.get_global_rect().position + tv.to_screen(n)
		if g.node_open(String(n["id"])) and tv.get_global_rect().grow(-60.0).has_point(at) and not tv._on_buttons(at - tv.get_global_rect().position) and at.y < spot.y:
			spot = at
			nid = String(n["id"])
	_ok(nid != "", "rebirth: a node to buy is on the map")
	if nid != "":
		var rb0: int = g.rbp_free()
		var kit = root.get_node("Kit")
		var t0 := Time.get_ticks_msec()
		var t1 := t0
		for k in 2:
			if k == 1:
				t1 = Time.get_ticks_msec()
			_ev_button(spot, true)
			await process_frame
			_ev_button(spot, false)
			await process_frame
		await create_timer(0.6).timeout
		# The open guard covers a second tap within Kit.OPEN_GUARD_MS. A busy
		# machine can space the two taps wider; then the second is a real tap
		# of its own (it may press Buy, as a person's slow second tap would),
		# so the check only holds for a true double tap.
		var quick: bool = t1 - t0 < kit.OPEN_GUARD_MS - 50
		_ok(not quick or (g.rbp_free() == rb0 and not g.node_owned(nid) and kit._stack.size() == 1), "rebirth: a double tap on a node opens its card and buys nothing (%d ms apart)" % (t1 - t0))
		kit.close_top()
		await create_timer(0.5).timeout
	main.pop()
	await create_timer(0.5).timeout
	# The whole tree owned: Rebirth still opens (never a dead end, a6 #2) and
	# the page says the points are kept as spare points.
	var tc_keep: Dictionary = g.rebirth.duplicate(true)
	var tc_cash: float = g.cash
	for tn in RebirthTree.nodes():
		if String(tn["id"]) != "core":
			g.rebirth["nodes"][String(tn["id"])] = true
	g.rebirth["earned"] = g.rbp_spent() + 400
	g._rb_cache = {}
	g.cash = maxf(g.cash, g.rebirth_at() * 1000.0)
	g.recalc()
	var rp5 = RebirthPage.new()
	main.push(rp5)
	await create_timer(1.0).timeout
	rp5.refresh()
	var tc_pend: int = g.rebirth_pending()
	_ok(g.tree_complete() and tc_pend > 0 and not bool(rp5._go.get_meta("blocked", true)) and rp5._go.text.contains(g.points_short(tc_pend)),
		"rebirth: with the whole tree owned the button still offers +%d (%s)" % [tc_pend, rp5._go.text])
	_ok(rp5._wait.visible and rp5._wait.text.contains("Mastery") and rp5._sub.text == "Tree complete" and rp5._rbp.text.contains("spare") and rp5._spend.visible and rp5._spend.text.contains("Mastery"),
		"rebirth: the page says spare points buy Mastery, and its button opens it (%s)" % rp5._wait.text)
	main.pop()
	await create_timer(0.5).timeout
	g.rebirth = tc_keep
	g._rb_cache = {}
	g.cash = tc_cash
	g.recalc()


func _sheet_double_tap(page, c: Control, what: String, unchanged: Callable, twice := true) -> void:
	## Double tap c (moved mid-screen, clear of the tab bar): one card opens
	## and nothing is bought or started.
	page.scroll.scroll_vertical += int(c.get_global_rect().get_center().y - 400.0)
	await create_timer(0.3).timeout
	var kit = root.get_node("Kit")
	if twice:
		await _double_tap(c.get_global_rect().get_center())
	else:
		await _wobble_tap(c.get_global_rect().get_center())
	_ok(bool(unchanged.call()) and kit._stack.size() == 1, "%s on %s opens one card and does nothing yet (%d open)" % ["double tap" if twice else "tap", what, kit._stack.size()])
	kit.close_top()
	await create_timer(0.5).timeout
func double_tap(p: Vector2, gap := 0.04) -> void:
	## Shared helper: two quick real taps on one spot (a finger tapping twice
	## about 40 ms apart). Waits until any opening motion has settled.
	for k in 2:
		_ev_button(p, true)
		await process_frame
		_ev_button(p + Vector2(2, 1), false)
		if k == 0:
			await create_timer(gap).timeout
	await create_timer(0.7).timeout


func _bring(sc: ScrollContainer, c: Control) -> void:
	## Scrolls so c sits in the middle of the screen, clear of the tab bar.
	sc.scroll_vertical = maxi(0, sc.scroll_vertical + int(c.get_global_rect().get_center().y - 360.0))
	await create_timer(0.3).timeout


func _settle(main) -> void:
	## Closes every sheet and page, back on Earn.
	var kit = root.get_node("Kit")
	while kit.has_open():
		kit._stack.back()["close"].call()
		if kit.has_open():
			kit._stack.pop_back()["root"].queue_free()   # a sheet that can't be dismissed
	await create_timer(0.4).timeout
	main.show_page(0)
	await create_timer(0.6).timeout


func _double_tap_checks(main, g) -> void:
	## One-shot buttons: a quick double tap does the thing once (one page,
	## one sheet, one claim), never twice and never the thing underneath.
	var kit = root.get_node("Kit")
	await _settle(main)
	var earn = main._pages[0]
	# Earn > Goals: one page.
	await double_tap(earn._tasks.get_global_rect().get_center())
	_ok(main._stack.size() == 1, "double tap on Goals opens one page (%d)" % main._stack.size())
	await _settle(main)
	# Earn > Spend, not set up yet: one settings sheet, nothing spent.
	g.cash = 1.0e6
	if g.biz.is_empty():
		g.open_business("shop", "Tap Test")
	g.smart_spend = g.smart_defaults()
	await create_timer(0.3).timeout
	var c_pre: float = g.cash
	await double_tap(earn._spend.get_global_rect().get_center())
	_ok(kit._stack.size() == 1 and String(kit._stack.back().get("title", "")) == "Spend smart" and g.cash >= c_pre, "smart spend: the first press opens its settings once and spends nothing (%d)" % kit._stack.size())
	# Its switches and amount take wobbly taps; Save keeps them.
	var form = kit.find_child("SmartSpendForm", true, false)
	var form_ok: bool = form != null
	if form_ok:
		# On the switch itself (not the row's name): it once flipped twice there.
		await _wobble_tap(form.switch_of("shares").get_global_rect().get_center())
		await _wobble_tap(form.seg.button(0).get_global_rect().get_center())
		form_ok = form.switch_of("shares").on and float(form.value["frac"]) == 0.25 and not g.smart_spend_set()
	_ok(form_ok, "smart spend sheet: a wobbly tap flips Shares and picks A quarter (not saved yet)")
	var save_b: Button = null
	for n in kit.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and String(n.text) == "Save":
			save_b = n
	var save_found := save_b != null
	if save_b:
		await double_tap(save_b.get_global_rect().get_center())
	await create_timer(0.4).timeout
	_ok(save_found and g.smart_spend_set() and bool(g.smart_spend["shares"]) and float(g.smart_spend["frac"]) == 0.25 and not kit.has_open() and g.cash >= c_pre,
		"smart spend sheet: Save keeps the settings, closes, and spends nothing")
	# Set up: a press spends at once with no pop-up; the toast says what.
	await create_timer(3.5).timeout   # the "Saved" toast goes
	var c1: float = g.cash
	await _wobble_tap(earn._spend.get_global_rect().get_center())
	var spent: float = c1 - g.cash
	# Toasts queue: an hourly "Dividends paid" can land first, so read the queue too.
	var tl: String = String(kit._toast.get_meta("text", "")) if kit._toast != null and is_instance_valid(kit._toast) else ""
	for q in kit._toast_q:
		if String(q[0]).begins_with("Spent "):
			tl = String(q[0])
	_ok(spent > 0.0 and spent <= c1 * 0.25 + 0.01 and not kit.has_open(), "smart spend: a press spends at once, at most a quarter, no pop-up (%s)" % g.money_short(spent))
	_ok(tl.begins_with("Spent %s: " % g.money_short(spent)), "smart spend: the toast says what left cash (%s)" % tl)
	# Hold Spend: the settings open, nothing is spent.
	var c2: float = g.cash
	var hp: Vector2 = earn._spend.get_global_rect().get_center()
	_ev_button(hp, true)
	await create_timer(0.8).timeout
	_ev_button(hp, false)
	await create_timer(0.5).timeout
	_ok(kit.has_open() and String(kit._stack.back().get("title", "")) == "Spend smart" and g.cash >= c2, "smart spend: holding Spend opens its settings and spends nothing")
	await _settle(main)
	# After a hold, the next tap spends again.
	var c3: float = g.cash
	await _wobble_tap(earn._spend.get_global_rect().get_center())
	_ok(g.cash < c3 and not kit.has_open(), "smart spend: after a hold the next tap spends again")
	await _settle(main)
	# Settings > Smart spend: wobbly taps flip a switch and save at once.
	var ssp = load("res://scripts/settings_page.gd").new()
	main.push(ssp)
	await create_timer(0.6).timeout
	var sform = ssp._smart
	var cr0: bool = bool(g.smart_spend["crypto"])
	if sform != null:
		await _bring(ssp.scroll, sform.row_of("crypto"))
		await _wobble_tap(sform.switch_of("crypto").get_global_rect().get_center())   # the switch itself
	_ok(sform != null and bool(g.smart_spend["crypto"]) != cr0 and sform.switch_of("crypto").on == bool(g.smart_spend["crypto"]), "settings: a wobbly tap on Smart spend > Crypto flips and saves it")
	if sform != null:
		await _bring(ssp.scroll, sform.seg)
		await _wobble_tap(sform.seg.button(2).get_global_rect().get_center())
	_ok(sform != null and float(g.smart_spend["frac"]) == 1.0, "settings: Smart spend > All saves at once")
	await _settle(main)
	# Tabs: a double tap on Business switches once and lets the fade finish.
	# The game's clock runs at a quarter speed here, so a slow frame on a
	# loaded machine can't finish the fade by itself; and the two taps must
	# land inside the tab's real-time debounce (else it is a fresh tap: try
	# again, at most 3 times).
	var nav_b: Button = main._nav._buttons[1]
	var np: Vector2 = nav_b.get_global_rect().get_center()
	var fade_a := 1.0
	var gap_ms := -1
	for attempt in 3:
		main.show_page(0)
		await create_timer(0.6).timeout
		Engine.time_scale = 0.25
		_ev_button(np, true)
		await process_frame
		_ev_button(np, false)
		var tap1 := Time.get_ticks_msec()
		await process_frame
		await process_frame
		_ev_button(np, true)
		await process_frame
		_ev_button(np, false)
		gap_ms = Time.get_ticks_msec() - tap1
		await process_frame
		fade_a = main._pages[1].modulate.a
		Engine.time_scale = 1.0
		if gap_ms < main.TAB_DEBOUNCE_MS:
			break
	_ok(main._current == 1 and fade_a < 0.99 and gap_ms < main.TAB_DEBOUNCE_MS, "double tap on a tab doesn't cut its fade short (alpha %.2f, taps %d ms apart)" % [fade_a, gap_ms])
	await create_timer(0.5).timeout
	await _settle(main)
	# A pushed row (Profile > Settings): one page.
	main.show_page(4)
	await create_timer(0.6).timeout
	var set_row: Control = null
	for n in main.page(4).find_children("*", "Row", true, false):
		if n.title_l.text == "Settings" and n.is_visible_in_tree():
			set_row = n
	var set_row_found := set_row != null
	if set_row:
		await _bring(main.page(4).scroll, set_row)
		await double_tap(set_row.get_global_rect().get_center())
	_ok(set_row_found and main._stack.size() == 1, "double tap on a row opens one page (%d)" % main._stack.size())
	# Settings > Reset game: one alert.
	var sp = main._stack.back() if not main._stack.is_empty() else null
	var reset_row: Control = null
	if sp:
		for n in sp.find_children("*", "Row", true, false):
			if n.title_l.text == "Reset game":
				reset_row = n
	var reset_row_found := reset_row != null
	if reset_row:
		await _bring(sp.scroll, reset_row)
		await double_tap(reset_row.get_global_rect().get_center())
	_ok(reset_row_found and kit._stack.size() == 1, "double tap on Reset game opens one alert (%d)" % kit._stack.size())
	# The alert's Keep: closes it, and the second tap doesn't land on Reset game again.
	var keep: Button = null
	for n in kit.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and String(n.text) == "Keep":
			keep = n
	var taps_keep: int = g.taps
	var keep_found := keep != null
	if keep:
		await double_tap(keep.get_global_rect().get_center())
	_ok(keep_found and not kit.has_open() and g.taps == taps_keep, "double tap on an alert button closes it once (open %d)" % kit._stack.size())
	await _settle(main)
	# Claim: a double tap on a To claim row claims that one reward only.
	g.rewards = []
	for k in 3:
		g.add_reward("dt_goal_%d" % k, "goal", "Double tap %d" % k, 10.0)
	g.flush_changes()
	var gp = load("res://scripts/goals_page.gd").new()
	main.push(gp)
	await create_timer(0.9).timeout
	var claim_row: Control = null
	for n in gp.find_children("*", "Row", true, false):
		if n.title_l.text == "Double tap 0" and n.is_visible_in_tree():
			claim_row = n
	var claim_row_found := claim_row != null
	if claim_row:
		await double_tap(claim_row.get_global_rect().get_center())
	_ok(claim_row_found and g.rewards.size() == 2, "double tap on a Claim row claims one reward (%d left)" % g.rewards.size())
	# Claim all, then the second tap: nothing else happens.
	var all_b: Button = null
	for n in gp.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and String(n.text).begins_with("Claim all"):
			all_b = n
	var stack_n: int = main._stack.size()
	var all_b_found := all_b != null
	if all_b:
		await double_tap(all_b.get_global_rect().get_center())
	# (Only the three set up here: play may earn a reward of its own meanwhile, and it is named.)
	var left_dt: Array = g.rewards.filter(func(r): return String(r["key"]).begins_with("dt_goal_"))
	_ok(all_b_found and left_dt.is_empty() and main._stack.size() == stack_n and not kit.has_open(), "double tap on Claim all claims them and opens nothing (still waiting %s, found %s, %d left, %d pages, sheet %s)" % [str(g.rewards.map(func(r): return r["key"])), all_b_found, g.rewards.size(), main._stack.size(), kit.has_open()])
	await _settle(main)
	# Away card: Claim takes the money once; the second tap opens nothing.
	g.rewards = []
	g.add_reward("dt_away", "goal", "Away test", 10.0)
	g.away_unseen = true
	g.flush_changes()
	await create_timer(0.6).timeout
	earn._refresh()
	await create_timer(0.3).timeout
	var ab: Button = earn._away_btn
	var away_ok: bool = ab.is_visible_in_tree()
	# A slow machine (a loaded CI runner) can still be laying the card out:
	# tap only once the button has held its place for a second of real time
	# (its briefing rows can come a refresh later).
	var last_r := ab.get_global_rect()
	var since := Time.get_ticks_msec()
	for i in 600:
		if Time.get_ticks_msec() - since >= 1000:
			break
		await process_frame
		if ab.get_global_rect() != last_r:
			last_r = ab.get_global_rect()
			since = Time.get_ticks_msec()
	if away_ok:
		await double_tap(ab.get_global_rect().get_center())
	# The test's own reward is what must go: a daily goal can finish while the
	# test runs (a loaded runner: the earning ticks on) and add one of its own.
	var left: int = g.rewards.filter(func(r): return String(r.get("key", "")) == "dt_away").size()
	_ok(away_ok and left == 0 and not g.away_unseen and main._stack.is_empty() and not kit.has_open(), "double tap on the Away card's Claim claims once and opens nothing (%d pages, sheet %s, seen %s, %d left)" % [main._stack.size(), kit.has_open(), away_ok, left])
	await _settle(main)
	# C6: the kept Buy (after Claim): a double tap buys once and opens nothing.
	g.rewards = []
	g.away_unseen = false
	earn._away_kept = true
	var cash_b: float = g.cash
	g.cash = maxf(g.cash, 1.0e12)
	g.flush_changes()
	earn._away_buy_key = ""
	earn._away_brief_ms = -10000
	earn._refresh()
	await create_timer(0.3).timeout
	var buy_b: Button = earn._away_buy_btn
	var buy_ok: bool = buy_b.is_visible_in_tree() and buy_b.size.y >= 47.0
	var inv_b := 0.0
	for id in g.biz.keys():
		inv_b += float(g.biz[id]["invested"])
	var price_b: float = float(g.best_buy()[3]) if not g.best_buy().is_empty() else 0.0
	if buy_ok:
		await double_tap(buy_b.get_global_rect().get_center())
	var inv_a := 0.0
	for id in g.biz.keys():
		inv_a += float(g.biz[id]["invested"])
	_ok(buy_ok and price_b > 0.0 and absf(inv_a - inv_b - price_b) < price_b * 0.001 + 0.01 and main._stack.is_empty() and not kit.has_open(), "double tap on the briefing's Buy buys once (paid %s of %s, %d pages, sheet %s)" % [g.money_short(inv_a - inv_b), g.money_short(price_b), main._stack.size(), kit.has_open()])
	# R2: Claim keeps the Buy offer (alone) until it is used; one tap buys it.
	g.rewards = []
	g.away_unseen = true
	g.cash = maxf(g.cash, 1.0e12)
	g.flush_changes()
	earn._away_buy_key = ""
	earn._away_brief_ms = -10000
	earn._refresh()
	await create_timer(0.3).timeout
	var kb: Dictionary = AwayBrief.best()
	earn._on_away()
	await create_timer(0.6).timeout
	var kept_ok: bool = not kb.is_empty() and bool(kb["can"]) and earn._away.visible and earn._away_buy_btn.is_visible_in_tree() and not earn._away_btn.is_visible_in_tree()
	_ok(kept_ok, "away card: after Claim the Buy offer stays as a small card (kb %s, card %s)" % [str(kb.get("name", "-")), earn._away.visible])
	if kept_ok:
		var inv_k := 0.0
		for id in g.biz.keys():
			inv_k += float(g.biz[id]["invested"])
		await _wobble_tap(earn._away_buy_btn.get_global_rect().get_center())
		await create_timer(0.6).timeout
		var inv_k2 := 0.0
		for id in g.biz.keys():
			inv_k2 += float(g.biz[id]["invested"])
		_ok(inv_k2 > inv_k and not earn._away.visible, "away card: the kept Buy buys with one tap and the card goes")
	# R2: cash covers a new company and the best buy is not one: the card says so
	var cash_s: float = g.cash
	g.cash = 1.0e15
	var nc: Dictionary = AwayBrief.next_company()
	var sg: Dictionary = AwayBrief.suggest({"kind": "unit"})
	_ok(nc.is_empty() or (not sg.is_empty() and float(sg["price"]) == float(nc["price"]) and AwayBrief.suggest({"kind": "open"}).is_empty() and AwayBrief.key([], {}, sg) != AwayBrief.key([], {}, {})), "away brief: a covered new company is suggested unless the best buy is that company")
	g.cash = cash_b
	g.away_unseen = false
	g.flush_changes()
	await _settle(main)
	# A pop-up's buttons ignore the second tap of the double tap that opened
	# it (the button can slide in under the finger), then work as normal.
	var fired := [0]
	kit.sheet("Guard test", "", [{"text": "Do it", "call": func(): fired[0] += 1}])
	kit.sheet("Guard test", "", [{"text": "Do it", "call": func(): fired[0] += 100}])
	_ok(kit._stack.size() == 1, "asking for the same sheet twice opens one")
	await process_frame
	await process_frame
	var do_b: Button = null
	for n in kit.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and String(n.text) == "Do it":
			do_b = n
	var do_found := do_b != null
	if do_b:
		var dp: Vector2 = do_b.get_global_rect().get_center()
		_ev_button(dp, true)
		await process_frame
		_ev_button(dp, false)
		await process_frame
		_ok(fired[0] == 0 and kit.has_open(), "a sheet button doesn't fire in the moment the sheet opens")
		await create_timer(0.5).timeout
		await double_tap(do_b.get_global_rect().get_center())
	_ok(do_found and fired[0] == 1 and not kit.has_open(), "a double tap on a sheet button fires it once (%d)" % fired[0])
	# A sheet opened from a button: the second tap of the double tap can't
	# press the sheet's main button (Items > Move used to move home at once).
	g.cash = 1.0e12
	main.show_page(3)
	await create_timer(0.8).timeout
	var items_p = main.page(3)
	items_p.refresh()
	await process_frame
	var home0: int = g.home
	await double_tap(items_p._move.get_global_rect().get_center())
	_ok(g.home == home0 and kit._stack.size() == 1, "double tap on Move opens its sheet and doesn't move (home %d -> %d, %d open)" % [home0, g.home, kit._stack.size()])
	await _settle(main)
	kit.alert("Guard alert", "", [{"text": "OK", "style": "primary"}])
	kit.alert("Guard alert", "", [{"text": "OK", "style": "primary"}])
	_ok(kit._stack.size() == 1, "asking for the same alert twice opens one")
	await _settle(main)


func _check_targets(root_c: Control, out: Array) -> void:
	if root_c == null:
		return
	var list: Array = root_c.find_children("*", "BaseButton", true, false)
	if root_c is BaseButton:
		list.append(root_c)
	var view := Rect2(Vector2.ZERO, Vector2(390, 844))
	for b in list:
		var bb := b as BaseButton
		if not bb.is_visible_in_tree() or bb.disabled or bb.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := bb.get_global_rect()
		if not view.intersects(r):
			continue
		checked_n += 1
		if r.size.x < 47.5 or r.size.y < 47.5:
			var lbl := ""
			for l in bb.find_children("*", "Label", true, false):
				lbl += (l as Label).text + " "
			out.append("%s/%s %dx%d [%s%s]" % [root_c.name, bb.name, int(r.size.x), int(r.size.y), bb.text, lbl.strip_edges()])


static func _texts(n: Node, out: Array) -> void:
	## Every label, button and tooltip text under n.
	if n is Label:
		out.append(String((n as Label).text))
	if n is Button:
		out.append(String((n as Button).text))
	if n is Control and String((n as Control).tooltip_text) != "":
		out.append(String((n as Control).tooltip_text))
	for c in n.get_children():
		_texts(c, out)


func _casino_edge(g, main) -> void:
	## The Casino company's house edge: wobbly taps on - and + step the
	## draft, Set makes it live, the lock holds, and the page never shows
	## or hints the sweet spot.
	await _settle(main)
	g.grant_node("u_casino")
	g.cash = 1.0e12
	g.biz.erase("gaming")
	g.open_business("gaming", "Test Casino")
	g.house_seed = 77
	var sweet := int(round(g.house_sweet() * 100.0))
	g.biz["gaming"]["edge"] = 1 if sweet > 20 else 30   # well away from it
	g.biz["gaming"]["ea"] = 0.0
	g.recalc()
	main.show_page(1)
	await create_timer(0.4).timeout
	var bd = BusinessDetail.new("gaming")
	main.push(bd)
	await create_timer(0.8).timeout
	var up: Control = bd.find_child("EdgeUp", true, false)
	var down: Control = bd.find_child("EdgeDown", true, false)
	_ok(up != null and down != null and bd._edge_l != null, "casino: the house edge stepper shows")
	if up == null:
		main.pop()
		return
	await _bring(bd.scroll, bd._edge_l)
	var e0: int = g.house_edge()
	var step := 1 if e0 < 20 else -1
	var btn: Control = up if step > 0 else down
	await _wobble_tap(btn.get_global_rect().get_center())
	await _wobble_tap(btn.get_global_rect().get_center())
	_ok(bd._edge_l.text == "%d%%" % (e0 + 2 * step) and g.house_edge() == e0 and bd._edge_set.visible, "casino: two wobbly taps step the draft 2%%, nothing changes yet (%s)" % bd._edge_l.text)
	await _bring(bd.scroll, bd._edge_set)
	await _wobble_tap(bd._edge_set.get_global_rect().get_center())
	_ok(g.house_edge() == e0 + 2 * step and g.edge_lock_left() > 0.0 and not bd._edge_set.visible, "casino: a wobbly tap on Set makes it live and locks it (%d%%)" % g.house_edge())
	await _bring(bd.scroll, bd._edge_l)
	await _wobble_tap(btn.get_global_rect().get_center())
	_ok(bd._edge_l.text == "%d%%" % g.house_edge() and not bd._edge_set.visible, "casino: while locked a tap only says when")
	# No word or number on the page points at the sweet spot.
	await create_timer(0.6).timeout
	var texts: Array = []
	_texts(bd, texts)
	var leak := ""
	for t in texts:
		var low := String(t).to_lower()
		for w in ["sweet", "best edge", "optimal", "ideal", "peak", "%d%%" % sweet]:
			if low.contains(w):
				leak = String(t)
	_ok(leak == "", "casino: no text hints the sweet spot (%s)" % leak)
	main.pop()
	await create_timer(0.5).timeout
	g.biz.erase("gaming")
	g.rebirth["nodes"].erase("u_casino")
	g._rb_cache = {}
	g.recalc()
