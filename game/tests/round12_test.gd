extends "res://tests/money_pc_test.gd"
## Round 12: business, markets, rebirth and saves. Each check failed before its fix.
##   godot --headless --path game -s res://tests/round12_test.gd               (phone)
##   godot --headless --path game -s res://tests/round12_test.gd -- --desktop  (PC)


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g.reset_game()
	g._pc_grant(["stocks", "wallet", "camera", "editor", "tube", "studio", "mail"])
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	g.unlock_all()
	g.ui["guide_done"] = true
	await _lock_ended_in_sheet()
	await _alert_passed_in_list()
	await _box_follows_button()
	await _double_tap_home()
	await _looking_moves_no_demand()
	await _hire_price_moved()
	await _bulk_never_over()
	await _rebirth_sheet_follows()
	await _double_tap_node()
	_tables_words()
	await _spins_stay_home()
	await _cloud_says_busy()
	await _enter_takes_code()
	await _double_tap_spends()
	await _quick_buys_not_slowed()
	await _term_sheet_follows()
	_order_on_a_fast_clock()
	_specialist_rent_said()
	_rival_goal_after_rebirth()
	await _choose_shows_facts()
	await _cloud_card_follows_game()
	if kit.desktop:
		_two_games_one_file()
	await _file_words()
	_late_home_gain()
	if kit.desktop:
		await _pip_double_click()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _find(cls) -> Node:
	for n in root.find_children("*", "", true, false):
		if is_instance_of(n, cls) and not n.is_queued_for_deletion() and n.is_inside_tree():
			return n
	return null


func _close_all() -> void:
	while kit.close_top():
		await create_timer(0.3).timeout
	await create_timer(0.3).timeout


func _lock_ended_in_sheet() -> void:
	## The lock ends with "Lock more" open: the button turns to Unlock, and the
	## ready coins are never locked again by one tap.
	_rich()
	g.coins = {}
	g.buy_asset("coin", "BTC", 2.0e6)
	g.stake("BTC", 0.5)
	var held: float = g.staked("BTC") + g.holding(g.coins, "BTC")
	TradeSheet.open("coin", "BTC", "lock")
	await create_timer(0.8).timeout
	var ts = _find(TradeSheet)
	_ok(String(ts._go.text).begins_with("Lock · "), "lock sheet: it offers the lock (%s)" % ts._go.text)
	g.coins["BTC"]["stake_until"] = g.now() - 1.0
	g.changed.emit()
	await process_frame
	_ok(String(ts._go.text).begins_with("Unlock · ") and not ts._go.disabled, "lock sheet: the lock ends under it, and the button says Unlock (%s)" % ts._go.text)
	ts._on_go()
	await create_timer(0.8).timeout
	_ok(g.staked("BTC") == 0.0 and absf(g.holding(g.coins, "BTC") - held) < held * 0.01, "lock sheet: one tap frees the ready coins, it locks nothing (%s locked)" % g.staked("BTC"))
	await _close_all()


func _alert_passed_in_list() -> void:
	## The price passes a line of the open list: "Over" is never set as "Under".
	g.market["alerts"] = []
	var page := AssetDetail.new("coin", "BTC")
	main.push(page)
	await create_timer(0.8).timeout
	var pct := 0.0
	for p in Data.ALERT_STEPS:
		pct = maxf(pct, float(p))
	# Read as the list opens: a price tick while it slides in changed the
	# wanted label, not the row (it failed one run in many).
	var at: float = g.alert_price("BTC", pct)
	page._on_alert()
	await create_timer(0.8).timeout
	var b := _alert_row("Over " + g.alert_money(at))
	_ok(b != null, "alerts: the list has Over %s" % g.alert_money(at))
	var was: float = g.prices["BTC"]
	g.prices["BTC"] = was * (1.0 + pct / 100.0 + 0.02)
	if b != null:
		b.pressed.emit()
	await create_timer(0.5).timeout
	_ok((g.market["alerts"] as Array).is_empty(), "alerts: a price passed with the list open isn't set the other way (%s)" % str(g.market["alerts"]))
	_ok(_toasts().contains("already over"), "alerts: and it says why (%s)" % _toasts())
	await _close_all()
	g.prices["BTC"] = was
	at = g.alert_price("BTC", pct)
	page._on_alert()
	await create_timer(0.8).timeout
	b = _alert_row("Over " + g.alert_money(at))
	if b != null:
		b.pressed.emit()
	await create_timer(0.5).timeout
	var al: Array = g.market["alerts"]
	_ok(al.size() == 1 and bool(al[0]["above"]) and absf(float(al[0]["at"]) - at) < at * 1e-9, "alerts: one not passed is set as it reads (%s)" % str(al))
	g.market["alerts"] = []
	await _close_all()
	main.pop()
	await create_timer(0.7).timeout


func _alert_row(t: String) -> Button:
	for b in kit._stack.back()["root"].find_children("*", "Button", true, false):
		if String(b.text).contains(t) or _has_text(b, t) or String(b.get("title") if b.get("title") != null else "").contains(t):
			return b
	return null


func _box_follows_button() -> void:
	## A computer opens Buy with its amount chosen: cash that grows moves the
	## box with the button. An amount you typed stays yours.
	g.cash = 1000.0
	TradeSheet.open("coin", "BTC", "buy")
	await create_timer(0.8).timeout
	var ts = _find(TradeSheet)
	if not kit.desktop:
		ts.show_field()
		await create_timer(0.3).timeout
	ts._field.grab_focus()
	ts._field.select_all()
	g.cash = 5000.0
	g.changed.emit()
	await process_frame
	_ok(absf(TradeSheet.typed_amount(ts._field.text) - ts._amount) < 0.01 and ts._field.get_selected_text() == ts._field.text, "buy sheet: the untouched box shows what the button spends (%s, %s)" % [ts._field.text, ts._go.text])
	ts._field.text = "25"
	ts._on_typed("25")
	g.cash = 9000.0
	g.changed.emit()
	await process_frame
	_ok(ts._field.text == "25" and absf(ts._amount - 25.0) < 0.01, "buy sheet: a typed amount stays as typed (%s)" % ts._field.text)
	await _close_all()


func _double_tap_home() -> void:
	## A slow double tap on a home for sale must not also press Buy.
	if kit.desktop:
		return   # a computer opens the home's page beside the list, no pop-up
	g.props = {}
	g.cash = 1.0e6
	main.show_page(2)
	await create_timer(0.8).timeout
	var ip = _find(InvestPage)
	ip._property(0)
	var label: String = "Buy · " + g.money_short(g.prop_price(0))
	await _press_at(label, 450)
	_ok(g.props_owned() == 0, "homes: a slow double tap on a row buys nothing (%d)" % g.props_owned())
	await _press_at(label, 800)
	_ok(g.props_owned() == 1, "homes: a real tap on Buy does (%d)" % g.props_owned())
	await _close_all()


func _three_companies() -> String:
	## Three companies, no demand yet; returns the fourth's id.
	g.reset_game()
	g._pc_grant(["stocks", "wallet"])
	g.cash = 1.0e9
	g.ui["guide_done"] = true
	for b in Data.BUSINESSES.slice(0, 3):
		if not g.biz.has(b["id"]):
			g.open_business(b["id"], "")
	for id in g.biz.keys():
		if not id in [Data.BUSINESSES[0]["id"], Data.BUSINESSES[1]["id"], Data.BUSINESSES[2]["id"]]:
			g.biz.erase(id)
	g._demand = {}
	g._demand_w = -1
	g.recalc()
	return String(Data.BUSINESSES[3]["id"])


func _looking_moves_no_demand() -> void:
	## New company's "£X /h" is a look: no company's demand changes, and the
	## company opened then pays that, after a restart too.
	var bad := []
	var kept := []
	var shown := []
	for i in 8:
		var id := _three_companies()
		g.house_seed = 1000 + i * 77
		var was: String = JSON.stringify(g.biz)
		var says: float = g.open_income_preview(id)
		if JSON.stringify(g.biz) != was:
			bad.append(i)
		g.open_business(id, "")
		if absf(g.biz_income(id) - says) > says * 1e-6:
			shown.append([says, g.biz_income(id)])
		g._demand = {}   # as after a restart: read back from the companies
		g._demand_w = -1
		if absf(g.biz_income(id) - says) > says * 1e-6:
			kept.append([says, g.biz_income(id)])
	_ok(bad.is_empty(), "demand: looking at a new company changes no company (%s of 8 did)" % bad.size())
	_ok(shown.is_empty(), "demand: opened, it pays what the look said (%s)" % str(shown))
	_ok(kept.is_empty(), "demand: and after a restart (%s)" % str(kept))


func _hire_price_moved() -> void:
	## An expansion finishes with "Hire a manager?" open: the price shown is
	## the price paid, or nothing is.
	_three_companies()
	var id := String(Data.BUSINESSES[1]["id"])
	var page := BusinessDetail.new(id)
	main.push(page)
	await create_timer(0.8).timeout
	page._on_hire()
	var mc: float = g.manager_cost(id)
	g.biz[id]["stage"] = int(g.biz[id]["stage"]) + 1
	var c0: float = g.cash
	await _press_at("Hire · " + g.money_short(mc), 800)
	_ok(not g.has_manager(id) and g.cash >= c0, "manager: a price that grew under the sheet isn't charged (%s said, %.0f gone)" % [g.money_short(mc), c0 - g.cash])
	_ok(_toasts().contains(g.money_short(g.manager_cost(id))), "manager: it says the new price (%s)" % _toasts())
	await _close_all()
	page._on_hire()
	await _press_at("Hire · " + g.money_short(g.manager_cost(id)), 800)
	_ok(g.has_manager(id), "manager: asked again, the new price hires one")
	await _close_all()
	main.pop()
	await create_timer(0.7).timeout


func _bulk_never_over() -> void:
	## More's "Fill all · £X" and "Expand N · £X" spend X at most, however much
	## cash comes in while the list is open.
	_three_companies()
	var bp = null
	main.show_page(1)
	await create_timer(0.8).timeout
	bp = _find(BusinessPage)
	_ok(bp != null, "bulk buys: the Business page is there")
	if bp == null:
		return
	for what in ["Fill all", "Expand"]:
		if what == "Expand":
			for id in g.biz.keys():
				g.biz[id]["units"] = g.capacity(id)
		g.cash = INF
		for id in g.biz.keys():
			g.cash = minf(g.cash, (g.unit_price(id) if what == "Fill all" else g.expansion_cost(id)) * 1.5)
		var plan: Array = bp._fill_plan() if what == "Fill all" else bp._expand_plan()
		_ok(int(plan[0]) > 0, "%s: there is one to buy" % what)
		if kit.desktop:
			bp._d_on_more()
		else:
			bp._on_more()
		await create_timer(0.8).timeout
		g.cash = 1.0e9
		var b: Button = null
		for x in root.find_children("*", "Button", true, false):
			if x.is_visible_in_tree() and String(x.text).begins_with(what) and String(x.text).contains(g.money_short(float(plan[1]))):
				b = x
		_ok(b != null, "%s: its row says %s" % [what, g.money_short(float(plan[1]))])
		var c0: float = g.cash
		if b != null:
			b.pressed.emit()
			await create_timer(0.6).timeout
		_ok(c0 - g.cash > 0.0 and c0 - g.cash <= float(plan[1]) * 1.0001, "%s: it spends no more than it said (%.0f, %.0f said)" % [what, c0 - g.cash, plan[1]])
		await _close_all()


func _rebirth_ready() -> RebirthPage:
	g.reset_game()
	g.ui["guide_done"] = true
	g.rebirth["count"] = 3
	g.cash = 1.0e13
	g.counters["run_twist"] = 0.0
	g.recalc()
	if kit.desktop:
		main.show_page(main.SEC_REBIRTH)
	else:
		main.push(RebirthPage.new())
	await create_timer(0.9).timeout
	return _find(RebirthPage)


func _rebirth_sheet_follows() -> void:
	## The points fall with "Rebirth for N points?" open (Race's days end, a
	## price drops): the sheet follows, and never pays fewer than it says.
	var page := await _rebirth_ready()
	var n0: int = g.rebirth_pending()
	page._confirm()
	await create_timer(0.8).timeout
	var r: Control = kit._stack.back()["root"]
	g.changed.emit()   # prices moved while it opened: the sheet follows, so read the figure again
	await process_frame
	n0 = g.rebirth_pending()
	_ok(_button(r, "Rebirth · +" + RebirthPage.pts(n0)) != null, "rebirth sheet: it says %d" % n0)
	g.cash = 2.0e12
	g.changed.emit()
	await process_frame
	var n1: int = g.rebirth_pending()
	_ok(n1 < n0 and _button(r, "Rebirth · +" + RebirthPage.pts(n1)) != null and _has_text(r, "Rebirth for %s?" % RebirthPage.pts(n1)), "rebirth sheet: the points fell, title and button follow (%d to %d)" % [n0, n1])
	g.cash = 1.0e12   # and between two paints
	var b := _button(r, "Rebirth · +" + RebirthPage.pts(n1))
	if b == null:
		b = _button(r, "Rebirth · +" + RebirthPage.pts(n0))
	var runs: int = g.rebirths()
	b.pressed.emit()
	await create_timer(0.6).timeout
	_ok(g.rebirths() == runs and g.cash >= 1.0e12, "rebirth sheet: fewer than the button says resets nothing (%s)" % _toasts())
	await _close_all()
	n1 = g.rebirth_pending()
	page._confirm()
	await _press_at("Rebirth · +" + RebirthPage.pts(n1), 800)
	_ok(g.rebirths() == runs + 1, "rebirth sheet: a true figure still rebirths")
	await create_timer(1.2).timeout
	await _close_all()
	if not kit.desktop:
		main.pop()
	await create_timer(0.7).timeout


func _double_tap_node() -> void:
	## A slow double tap on a map node must not also press Buy: points spent
	## on nodes stay spent.
	if kit.desktop:
		return   # a computer shows the node in the panel beside the map
	var page := await _rebirth_ready()
	g.rebirth["earned"] = 1.0e4
	g.recalc()
	var id := ""
	for n in RebirthTree.nodes():
		if String(n["id"]) != "core" and g.node_open(String(n["id"])) and not g.node_owned(String(n["id"])) and g.rbp_free() >= int(n["cost"]):
			id = String(n["id"])
			break
	_ok(id != "", "tree: a node is there to buy (%d points)" % g.rbp_free())
	if id != "":
		page._on_node(id)
		var label := "Buy · %d points" % int(RebirthTree.node(id)["cost"])
		await _press_at(label, 500)
		_ok(not g.node_owned(id), "tree: a slow double tap on a node buys nothing")
		await _press_at(label, 800)
		_ok(g.node_owned(id), "tree: a real tap on Buy does")
	await _close_all()
	main.pop()
	await create_timer(0.7).timeout


func _tables_words() -> void:
	## High tables says how many games it opens.
	var n := 0
	for x in CasinoPage.GAMES:
		n += 1 if x[5] == "tables" else 0
	var says := RebirthTree.describe({"u_tables": 1.0})
	_ok(says.contains("Opens %d more" % n), "tree: High tables names all it opens (%d: %s)" % [n, says])


func _spins_stay_home() -> void:
	## Free spins and rounds in play are the game's that paid for them: a code
	## for another game never brings them along, and sending says they stay.
	g.reset_game()
	g.cash = 5.0e6
	var other: String = g.backup_code()
	await create_timer(0.1).timeout
	g.reset_game()
	g.started_at += 5000.0
	var spins := {"theme": "classic", "left": 10, "line": 500.0, "run": 0}
	g.ui["slots_free"] = spins.duplicate()
	g.ui["tower_round"] = {"stake": 1000.0, "over": false}
	_ok(_stays() != "", "moving a game: it says free spins stay here")
	var mine: String = g.backup_code()
	_ok(g.restore_code(mine) and g.ui.has("slots_free"), "restore: this game's own code keeps its waiting spins (%s)" % g.restore_error)
	_ok(g.restore_code(other), "restore: another game's code works (%s)" % g.restore_error)
	_ok(not g.ui.has("slots_free") and not g.ui.has("tower_round"), "restore: the other game gets no free spins or Tower climb (%s)" % str(g.ui.get("slots_free")))
	_ok(_stays() == "", "moving a game: nothing in play, nothing said")


func _cloud_says_busy() -> void:
	## A tap on a cloud button while the cloud is answering says so.
	var cs = CloudSync.me
	if cs == null:
		cs = CloudSync.new()
		root.add_child(cs)
	var fake := FakeCloud.new()
	cs.add_child(fake)
	cs._net = fake
	fake._kind = "save"
	for what in [["Save now", SavesPage.save_sheet], ["Restore from cloud", SavesPage.code_sheet], ["a typed move code", MoveDevice.take.bind("MNPQR-STVWX")]]:
		kit.drop_stale_toasts()
		kit._toast_q.clear()
		await create_timer(0.2).timeout
		(what[1] as Callable).call()
		_ok(_toasts().contains("cloud is still busy"), "cloud busy: %s says so (%s)" % [what[0], _toasts()])
		await create_timer(3.0).timeout
	fake._kind = ""
	await _close_all()


func _enter_takes_code() -> void:
	## Get a game here: the keyboard's Enter is Continue.
	MoveDevice.get_sheet()
	await create_timer(0.8).timeout
	var box := kit._stack.back()["root"].find_child("MoveBox", true, false) as LineEdit
	box.text = "nonsense"
	box.text_submitted.emit(box.text)
	await create_timer(0.8).timeout
	_ok(_has_text(kit._stack.back()["root"] if not kit._stack.is_empty() else root, "Code not found"), "get a game: Enter takes the code")
	await _close_all()


func _double_tap_spends() -> void:
	## Any pop-up button with a price waits out a slow double tap.
	g.reset_game()
	g.cash = 1.0e9
	var got := []
	BotPage._buy_sheet("Starter", "A bot.", 1.0e6, func():
		got.append(1)
		return true)
	await _press_at("Buy · " + g.money_short(1.0e6), 450)
	_ok(got.is_empty(), "Pip: a slow double tap on a bot buys nothing")
	await _press_at("Buy · " + g.money_short(1.0e6), 800)
	_ok(got.size() == 1, "Pip: a real tap on Buy does")
	await _close_all()
	for x in [["Buy · £1M", true], ["Hire · £18K", true], ["Open · £5K", true], ["Upgrade · £2M", true], ["Move for £2M", true], ["Buy · 3 points", true], ["Open", false], ["Close", false], ["Start", false]]:
		_ok(kit.has_method("spends") and kit.spends(x[0]) == x[1], "pop-ups: %s %s" % [x[0], "waits longer" if x[1] else "opens as before"])


func _finger(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await process_frame


func _quick_buy(title: String, got: Array, same_spot: bool, ms: int) -> void:
	## Real presses: a tap opens a Buy pop-up, a second one lands on its
	## button this long after. same_spot: the first tap was there too.
	await _finger(Vector2(5, 5))
	BotPage._buy_sheet(title, "A bot.", 1.0e6, func():
		got.append(title)
		return true)
	var r: Control = kit._stack.back()["root"]
	var b := _button(r, "Buy · " + g.money_short(1.0e6))
	while Time.get_ticks_msec() - int(r.get_meta("opened_ms")) < ms:
		await process_frame
	var at := b.get_global_rect().get_center()
	if same_spot:
		r.set_meta("opened_at", at + Vector2(6, -5))   # where the tap that opened it was
	await _finger(at)
	await process_frame


func _quick_buys_not_slowed() -> void:
	## The longer wait is for a double tap only: a finger that moves to Buy is
	## as quick as ever (OPEN_GUARD_MS), one buy after another.
	g.cash = 1.0e9
	var got := []
	var t0 := Time.get_ticks_msec()
	for i in 5:
		await _quick_buy("Quick %d" % i, got, false, 380)
		await create_timer(0.3).timeout
	_ok(got.size() == 5, "quick buys: five in a row, each pressed 0.38 s after its pop-up opened, all count (%d, %d ms)" % [got.size(), Time.get_ticks_msec() - t0])
	await _close_all()
	got.clear()
	await _quick_buy("Same spot", got, true, 450)
	_ok(got.is_empty(), "quick buys: a double tap's second tap, on the same spot, still buys nothing")
	# The pop-up stays open and its price moves: no new wait.
	await create_timer(0.6).timeout
	var r: Control = kit._stack.back()["root"] if not kit._stack.is_empty() else null
	_ok(r != null, "quick buys: the pop-up is still open")
	if r != null:
		var b := _button(r, "Buy · " + g.money_short(1.0e6))
		b.text = "Buy · " + g.money_short(1.1e6)
		g.cash += 5.0
		g.changed.emit()
		await _finger(b.get_global_rect().get_center())
		await process_frame
	_ok(got.size() == 1, "quick buys: a price that has just changed in an open pop-up starts no new wait (%d)" % got.size())
	await _close_all()


func _term_sheet_follows() -> void:
	## Cash falls with the term sheet open: Lock says what it will lock.
	g.reset_game()
	g.unlock_all()
	g.cash = 1.0e6
	var days := int(Data.TERMS[0][0])
	var bp = BankPage.new()
	bp._open_term_sheet(days, float(Data.TERMS[0][1]))
	await create_timer(0.8).timeout
	g.cash = 500.0
	g.changed.emit()
	await process_frame
	var r: Control = kit._stack.back()["root"]
	var b := _button(r, "Lock " + g.money_short(500.0))
	_ok(b != null, "term sheet: the button follows the cash there is")
	if b != null:
		var had: float = g.terms_total()
		b.pressed.emit()
		await create_timer(0.4).timeout
		_ok(absf(g.terms_total() - had - 500.0) < 0.01, "term sheet: and locks that (%.0f)" % (g.terms_total() - had))
	await _close_all()
	# A term that ends with "Break this term?" open: said, not silent.
	g.cash = 1.0e6
	g.open_term(days, 1000.0)
	var i: int = g.terms().size() - 1
	bp._on_break(i)
	await create_timer(0.8).timeout
	g.bank["terms"][i]["ends"] = g.now() - 1.0
	g.bank["terms"][i]["start"] = g.now() - 86400.0 * days - 1.0
	kit._toast_q.clear()
	await _press_at("Break", 800)
	_ok(_toasts().contains("has ended"), "break sheet: a term that ended meanwhile says so (%s)" % _toasts())
	await _close_all()
	bp.free()


func _order_on_a_fast_clock() -> void:
	## An order deal taken with the phone's clock ahead: put right, it pays
	## within its hour, once.
	g.reset_game()
	g.cash = 1000.0
	g.payouts = [{"amount": 130.0, "at": g.now() + 26.0 * 3600.0, "id": "shop"}, {"amount": 70.0, "at": g.now() + 600.0, "id": "shop"}]
	g._pay_out()
	_ok(g.payouts.size() == 2 and g.cash == 1000.0, "order deal: nothing is paid early")
	_ok(float(g.payouts[0]["at"]) - g.now() <= g.ORDER_PAY_S + 1.0, "order deal: never waits longer than its hour (%.0f s)" % (float(g.payouts[0]["at"]) - g.now()))
	_ok(float(g.payouts[1]["at"]) - g.now() <= 600.0, "order deal: one on time keeps its time")
	g.payouts = []


func _specialist_rent_said() -> void:
	## Specialist moves rent too (homes lease to companies): Property says so.
	for i in Data.RUN_TWISTS.size():
		if String(Data.RUN_TWISTS[i]["id"]) == "deep":
			g.counters["run_twist"] = float(i)
	g.recalc()
	_ok(g.plan_note("rent").contains("rent follows"), "Specialist: Property says rent follows the companies (%s)" % g.plan_note("rent"))
	_ok(g.plan_note("biz").contains("stage 5"), "Specialist: Business keeps its own rule")
	g.counters["run_twist"] = 0.0
	g.recalc()


func _rival_goal_after_rebirth() -> void:
	## Day 6 asks for a rival: a first rebirth that day swaps it for a goal
	## that can still be done today; one already met stays met.
	for met in [false, true]:
		g.reset_game(true)
		g.unlock_all()
		g.cash = 1.2e8
		g.recalc()
		g._check_rivals()   # as the game does every second
		g.counters["days_played"] = 6.0
		g.week_tick()
		var goals0: Array = g.week_event()["goals"]
		_ok(String(goals0[0][0]) == "rivals", "day 6: it asks for a rival (%s)" % goals0[0][0])
		if met:
			g.counters["w1_b0"] = float(g.rivals_beaten() - 1)
		_ok(g.do_rebirth() > 0, "day 6: a rebirth")
		var now_g: String = String(g.week_event()["goals"][0][0])
		if met:
			_ok(now_g == "rivals" and g.week_have(0) >= 1.0, "day 6: a rival already passed stays passed (%s)" % now_g)
		else:
			_ok(now_g != "rivals" and g.week_have(0) == 0.0, "day 6: the rival goal is swapped, from nothing (%s)" % now_g)


func _choose_shows_facts() -> void:
	## Which game to keep, a phone held sideways: both games' figures are in
	## view above the buttons.
	if kit.desktop:
		return
	root.size = Vector2i(844, 390)
	await create_timer(0.8).timeout
	CloudSync.set_link("ABCDEFGHJK", false, 1)
	CloudSync._set_conflict({"n": 9, "play": 360000.0, "worth": 1.23e15, "rb": 2, "at": 0})
	g.cash = 1.2e8
	SavesPage.choose_sheet()
	await create_timer(1.0).timeout
	var r: Control = kit._stack.back()["root"]
	var seen := -1.0
	var need := 0.0
	for l in r.find_children("*", "Label", true, false):
		var t := String(l.text)
		var at := t.find("The cloud: ")
		if at < 0:
			continue
		# Its figures end where the next paragraph starts.
		var end := t.find("\n", at) - 1
		need = l.global_position.y + l.get_character_bounds(end).end.y
		var sc = l.get_parent()
		while sc != null and not sc is ScrollContainer:
			sc = sc.get_parent()
		seen = sc.get_global_rect().end.y if sc != null else 9999.0
	_ok(seen > 0.0 and need <= seen, "which game to keep: the cloud's figures are in view held sideways (to %d of %d)" % [need, seen])
	await _close_all()
	CloudSync.forget()
	root.size = Vector2i(390, 844)
	await create_timer(0.8).timeout


func _cloud_card_follows_game() -> void:
	## Saves open, another game opened from it: its Cloud card is that game's.
	CloudSync.set_link("ABCDEFGHJK", false, 1)
	var page := SavesPage.new()
	main.push(page)
	await create_timer(0.9).timeout
	_ok(_has_part(page, "ABCDE"), "saves: game 1's code shows on its card")
	_ok(g.switch_slot(2) == "", "saves: game 2 opens")
	await create_timer(0.5).timeout
	_ok(not _has_part(page, "ABCDE"), "saves: game 2 doesn't show game 1's code")
	g.switch_slot(1)
	await create_timer(0.5).timeout
	_ok(_has_part(page, "ABCDE"), "saves: back in game 1, its code is back")
	CloudSync.forget()
	if not kit.desktop:
		main.pop()
	await create_timer(0.7).timeout


func _has_part(n: Node, t: String) -> bool:
	for l in n.find_children("*", "", true, false):
		if (l is Label or l is Button) and not l.is_queued_for_deletion() and String(l.text).contains(t):
			return true
	return false


func _two_games_one_file() -> void:
	## PC: two games saved to one backup file. The last one saved there keeps
	## it; opening the other never writes over it, and says why.
	var n1 := SettingsPage.backup_name()
	var path := ProjectSettings.globalize_path("user://r12_backup.txt")
	g.set_auto_backup_file(path)
	g.auto_backup_now("test")
	g.switch_slot(2)
	_ok(SettingsPage.backup_name() != n1, "backup file: game 2's has its own name (%s)" % SettingsPage.backup_name())
	g.set_auto_backup_file(path)
	_ok(g.auto_backup_now("test"), "backup file: game 2 is written")
	g.switch_slot(1)   # (game 2 may write its file once more as it closes)
	g.auto_backup_now("test")
	var parts := FileAccess.get_file_as_string(path).strip_edges().trim_prefix(g.BACKUP_PREFIX).split(":")
	var d = JSON.parse_string(Marshalls.base64_to_raw(parts[1]).decompress(int(parts[0]), FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var whose: float = float(d.get("started_at", 0.0)) if d is Dictionary else -1.0
	_ok(whose > 0.0 and absf(whose - g.started_at) > 0.01, "backup file: opening game 1 doesn't write over game 2's file")
	_ok(not bool(g.auto_backup()["on"]) and String(g.auto_backup()["note"]).contains("Game 2 uses that file"), "backup file: and says so (%s)" % g.auto_backup()["note"])
	DirAccess.remove_absolute(path)


func _until(done: Callable) -> void:
	## A pop-up closes first and does its job just after: up to 3 seconds.
	for i in 60:
		if done.call():
			return
		await create_timer(0.05).timeout


func _file_words() -> void:
	## The browser's Load a file: both kinds of backup code are taken, and a
	## file that isn't one, is empty or is damaged always says so.
	g.reset_game()
	g.cash = 777.0
	var worth: float = g.cash
	for x in [["", "isn't a Sol game"], ["hello", "isn't a Sol game"], ["ABCDE-FGHJK", "isn't a Sol game"]]:
		kit.drop_stale_toasts()
		kit._toast_q.clear()
		SavesPage._file_loaded(x[0])
		_ok(_toasts().contains(x[1]) and kit._stack.is_empty(), "load a file: '%s' is refused out loud (%s)" % [x[0], _toasts()])
		await create_timer(0.3).timeout
	# A double click on either row does its job once (one file, one picker).
	var pg = load("res://scripts/saves_page.gd").new()
	root.add_child(pg)
	await create_timer(0.5).timeout
	pg._file_rows()
	var asked: int = kit.toasts_asked
	var sv = pg.find_child("FileSave", true, false)
	sv.pressed.emit()
	sv.pressed.emit()
	_ok(kit.toasts_asked == asked + 1, "save to a file: a double click saves one file (%d)" % (kit.toasts_asked - asked))
	var ld = pg.find_child("FileLoad", true, false)
	ld.pressed.emit()
	_ok(ld.has_meta("once_ms"), "load a file: a double click opens one picker")
	pg.queue_free()
	var long: String = g.backup_code()
	kit._toast_q.clear()
	SavesPage._file_loaded(long.left(long.length() - 40))
	await _press_at("Load", 800)
	await _until(func(): return _toasts().contains("damaged") or _toasts().contains("typo"))
	_ok(_toasts().contains("damaged") and g.cash == worth, "load a file: a cut one is called damaged, not a typo (%s)" % _toasts())
	await _close_all()
	var short_c: String = g.short_code()
	g.cash = 5.0
	SavesPage._file_loaded(short_c + "\r\n")
	await _press_at("Load", 800)
	await _until(func(): return g.cash != 5.0)
	_ok(absf(g.cash - worth) < 1.0, "load a file: a short (S2) code in a file loads too (%.0f)" % g.cash)
	await _close_all()


func _late_home_gain() -> void:
	## An upgrade too small to move the short figures says what it adds.
	var t := BusinessPage.change_text(6.15e9, 6.15e9 + 24500.0)
	_ok(t.begins_with("+£24.5K") and not t.contains("→"), "late home: the row says the gain (%s)" % t)
	t = BusinessPage.change_text(6.15e9 + 24500.0, 6.15e9)
	_ok(t.begins_with("−£24.5K"), "late home: and a loss as one (%s)" % t)
	_ok(BusinessPage.change_text(100.0, 145.0).begins_with("£100 → £145"), "late home: a step you can see reads as before")


func _pip_double_click() -> void:
	## PC, real mouse: a double click on a Pip card opens its pop-up and buys
	## nothing, fast or slow, wherever the card is.
	g.reset_game()
	g.unlock_all()
	g.cash = 1.0e13
	g._pc_grant(["stocks", "wallet", "pip"])
	main.open_pc("pip")
	await create_timer(2.0).timeout
	for step in [["Bot_1", false], ["Up_net", true], ["Strat_1", true]]:
		if step[1] and not g.bot_owned():
			g.buy_bot()
			g.changed.emit()
			await create_timer(0.6).timeout
		var card := root.find_child(step[0], true, false) as Control
		_ok(card != null and card.is_visible_in_tree(), "Pip: %s is there" % step[0])
		if card == null:
			continue
		var n := card.get_parent()
		while n != null and not n is ScrollContainer:
			n = n.get_parent()
		if n != null:
			(n as ScrollContainer).ensure_control_visible(card)
			await create_timer(0.5).timeout
		for gap in [0.08, 0.2, 0.42, 0.55]:
			var c0: float = g.cash
			var at := card.get_global_rect().get_center()
			await _finger(at)
			await create_timer(gap).timeout
			await _finger(at)
			await create_timer(0.4).timeout
			_ok(absf(g.cash - c0) < 1.0e5, "Pip: %s, a double click %.2f s apart buys nothing" % [step[0], gap])
			await _close_all()
			await create_timer(0.6).timeout


func _stays() -> String:
	var md: Object = load("res://scripts/move_device.gd")
	return String(md.call("_stays")) if (md as Script).get_script_method_list().any(func(m): return m["name"] == "_stays") else "?"
