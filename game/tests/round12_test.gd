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
	page._on_alert()
	await create_timer(0.8).timeout
	var pct := 0.0
	for p in Data.ALERT_STEPS:
		pct = maxf(pct, float(p))
	var at: float = g.alert_price("BTC", pct)
	var b := _alert_row("Over " + g.alert_money(at))
	_ok(b != null, "alerts: the list has Over %s" % g.alert_money(at))
	var was: float = g.prices["BTC"]
	g.prices["BTC"] = was * (1.0 + pct / 100.0 + 0.02)
	if b != null:
		b.pressed.emit()
	await create_timer(0.5).timeout
	_ok((g.market["alerts"] as Array).is_empty(), "alerts: a price passed with the list open isn't set the other way (%s)" % str(g.market["alerts"]))
	_ok(_toasts().contains("already over"), "alerts: and it says why (%s)" % _toasts())
	g.prices["BTC"] = was
	await _close_all()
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
