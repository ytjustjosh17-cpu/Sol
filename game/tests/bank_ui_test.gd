extends SceneTree
## Bank and company-upgrade screens, through the UI, upright and sideways:
## the next-upgrade card buys a step; a fixed term opens from its sheet, one
## breaks early, and an ended one is collected from "To claim".
## A fast double tap on a one-shot button (term Lock, a trade sheet's confirm,
## Pay it all) acts once.
##   godot --headless --path game -s res://tests/bank_ui_test.gd

var fails := 0
var main
var g
var kit


func _initialize() -> void:
	create_timer(480.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _past_guard() -> void:
	## Past a sheet's first moment by the real clock, as its button counts it
	## (a timer counts frames and can end a little early).
	var from := Time.get_ticks_msec()
	await create_timer(0.5).timeout
	while Time.get_ticks_msec() - from <= TradeSheet.GO_GUARD_MS:
		await process_frame


func _term_double_tap() -> void:
	## Round 3: a fast second tap on a term row landed on the sheet's Lock and
	## locked the whole cap. Lock now waits out the sheet's first moment.
	while g.terms().size() > 0:
		g.break_term(0)
	var bp = load("res://scripts/bank_page.gd").new()
	main.push(bp)
	await create_timer(0.6).timeout
	var n0: int = g.terms().size()
	bp._open_term_sheet(7, 1.0)
	await process_frame
	var lock := _button(kit._stack.back()["root"], "Lock") if not kit._stack.is_empty() else null
	_ok(lock != null, "term sheet: its Lock button is found")
	if lock != null:
		lock.pressed.emit()
	await create_timer(0.2).timeout
	_ok(g.terms().size() == n0, "term sheet: a tap in its first moment (a double tap on the row) locks nothing")
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.4).timeout


func _lock_says_locked() -> void:
	## Cash spent while the term sheet is open (a manager, Smart spend): the
	## toast says what was really locked, not the button's old figure.
	while g.terms().size() > 0:
		g.break_term(0)
	var cash0: float = g.cash
	g.cash = 800.0
	var bp = load("res://scripts/bank_page.gd").new()
	main.push(bp)
	await create_timer(0.6).timeout
	bp._open_term_sheet(1, 0.30)
	await _past_guard()
	var lock := _button(kit._stack.back()["root"], "Lock")
	g.cash = 300.0
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.queue_free()
	kit._toast = null
	if lock != null:
		lock.pressed.emit()
	await create_timer(0.3).timeout
	var said := ""
	if kit._toast != null and is_instance_valid(kit._toast):
		for l in kit._toast.find_children("*", "Label", true, false):
			said += (l as Label).text
	_ok(absf(g.terms_total() - 300.0) < 0.01 and said.contains("Locked %s " % g.money_short(300.0)), "term sheet: the toast says what was locked (%s, locked %s)" % [said, g.money_short(g.terms_total())])
	while g.terms().size() > 0:
		g.break_term(0)
	g.cash = cash0
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.4).timeout


func _loan_on_top() -> void:
	## While a loan runs its card is above the savings block (not under the
	## greyed deposit and terms); with no loan it stays under savings.
	g.cash = 1.0e9
	while not g.loan().is_empty():
		g.pay_loan(g.loan_owed())
	var bp = load("res://scripts/bank_page.gd").new()
	main.push(bp)
	await create_timer(0.6).timeout
	bp.refresh()
	await process_frame
	var lw: Control = bp._loan_wrap
	var sw: Control = bp._sav_wrap if bp._sav_wrap != null else bp.find_child("SavingsPanel", true, false)
	_ok(lw != null and sw != null, "loan on top: the loan card and the savings block are found")
	if lw != null and sw != null:
		_ok(lw.get_parent() != sw.get_parent() or lw.get_index() > sw.get_index(), "loan on top: with no loan the Borrow card sits under savings")
		if g.loan().is_empty():
			g.take_loan(minf(1000.0, g.loan_limit()))
		bp.refresh()
		await process_frame
		await process_frame
		var above: bool = lw.global_position.y < sw.global_position.y or (lw.get_parent() == sw.get_parent() and lw.get_index() < sw.get_index())
		_ok(not g.loan().is_empty() and above and lw.is_visible_in_tree(), "loan on top: with a loan the loan card is above the savings block (y %.0f vs %.0f)" % [lw.global_position.y, sw.global_position.y])
		g.cash = 1.0e9
		g.pay_loan(g.loan_owed())
	main.pop()
	await create_timer(0.4).timeout


func _button(root_c: Node, prefix: String) -> Button:
	for n in root_c.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with(prefix):
			return b
	return null


func _tap(c: Control) -> void:
	## A real tap in the middle of a control (press, a frame, release): a
	## button that is covered or not wired up does nothing.
	var p := c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await process_frame
	await process_frame


func _on_screen(c: Control, land: bool) -> bool:
	var r := c.get_global_rect()
	var v := root.get_visible_rect()
	return r.position.x >= (84.0 if land else 0.0) - 1.0 and r.end.x <= v.size.x + 1.0


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(390, 844)
	g.reset_game(true)
	g.unlock_all()   # C1: everything open, as in a game past each unlock
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.cash = 1.0e9
	g.open_business("shop", "Test Shop")
	g.biz["shop"]["stage"] = 4
	g.biz["shop"]["units"] = 20
	g.recalc()
	while kit.close_top():
		await create_timer(0.3).timeout

	for land in [false, true]:
		root.size = Vector2i(844, 390) if land else Vector2i(390, 844)
		await create_timer(0.5).timeout
		var tag := "landscape" if land else "portrait"
		# ---- company upgrade path ----
		var bd = load("res://scripts/business_detail.gd").new("shop")
		main.push(bd)
		await create_timer(0.8).timeout
		var lvl0: int = g.biz_up_level("shop")
		_ok(lvl0 < 5 and bd._up_name.text == String(g.biz_up_next("shop")["name"]) and bd._up_name.text != "", "%s: next-upgrade card names the step (%s)" % [tag, bd._up_name.text])
		# a3 H2: one fact on the card (what it adds, the game's own number); before and after sit in its sheet.
		var up_more: float = g.biz_income_after_up("shop") - g.biz_income("shop")
		var up_add: String = load("res://scripts/business_detail.gd").up_fact("shop", g.biz_up_next("shop"))
		_ok((up_add.begins_with("+%s /h" % g.money_short(up_more)) or up_add.begins_with("Opens at stage")) and not up_add.contains("back"), "%s: that one line is what it adds, the number the game pays (%s)" % [tag, up_add])
		_ok(bd._up_change.text == up_add and bd.find_child("UpgradeInfo", true, false) != null, "%s: card shows what the upgrade adds (%s)" % [tag, bd._up_change.text])
		# One buy, one payback: +1 just before a milestone says what Compare says.
		var shop_was: Dictionary = (g.biz["shop"] as Dictionary).duplicate(true)
		g.biz["shop"]["stage"] = 5
		g.biz["shop"]["units"] = 23
		g.recalc()
		bd.refresh()
		var bpg = load("res://scripts/business_page.gd")
		var said := ""
		for d in g.compare_options(60):
			if String(d["o"][1]) == "unit" and String(d["o"][2]) == "shop" and d.has("run_n"):
				said = "back in " + bpg.payback_text(float(d["hours"]), 1.0)
		# 1.13: the card says what one more adds; the payback is in its "i" sheet, Compare's own figure.
		_ok(bd._buy_n() <= 1 and bd._unit_note.text.begins_with("Adds +") and not bd._unit_note.text.contains("back"), "%s: the +1 line is one fact (%s)" % [tag, bd._unit_note.text])
		bd._units_info()
		await create_timer(0.4).timeout
		var fact_rows: Array = root.find_children("FactRows", "", true, false)
		var facts := ""
		if not fact_rows.is_empty():
			for l in fact_rows.back().find_children("*", "Label", true, false):
				facts += (l as Label).text.replace("\u00a0", " ") + "|"
		_ok(said != "" and facts.contains("|" + said.trim_prefix("back ")), "%s: its sheet has the payback, Compare's figure (%s in %s)" % [tag, said, facts])
		kit.close_top()
		await create_timer(0.4).timeout
		g.biz["shop"] = shop_was
		g.recalc()
		bd.refresh()
		bd.scroll.ensure_control_visible(bd._up_btn)
		await create_timer(0.3).timeout
		_ok(_on_screen(bd._up_btn, land), "%s: upgrade button fits the screen" % tag)
		await _tap(bd._up_btn)   # a real tap: a covered or unwired button fails
		await create_timer(0.3).timeout
		_ok(g.biz_up_level("shop") == lvl0 + 1, "%s: tapping Upgrade buys the step" % tag)
		main.pop()
		await create_timer(0.6).timeout
		# ---- fixed terms ----
		var bp = load("res://scripts/bank_page.gd").new()
		main.push(bp)
		await create_timer(0.8).timeout
		var n0: int = g.terms().size()
		bp._open_term_sheet(7, 0.20)
		await _past_guard()
		var sheet: Node = kit._stack.back()["root"]
		var go := _button(sheet, "Lock")
		_ok(go != null and _on_screen(go, false), "%s: term sheet shows its Lock button" % tag)
		var shut := _button(sheet, "Close")
		_ok(go != null and shut != null and shut.get_global_rect().position.y >= go.get_global_rect().end.y, "%s: Lock is whole above Close" % tag)
		var half := _button(sheet, "50%")
		if half != null:
			half.pressed.emit()
		var cash0: float = g.cash
		if go != null:
			go.pressed.emit()
			go.pressed.emit()   # a double tap while the sheet slides away
		await create_timer(0.5).timeout
		_ok(g.terms().size() == n0 + 1 and g.cash < cash0, "%s: Lock opens a term and takes the cash" % tag)
		_ok(g.terms().size() == n0 + 1, "%s: a double tap on Lock opens one term (%d)" % [tag, g.terms().size() - n0])
		_ok(bp._run_card.visible, "%s: running terms are listed" % tag)
		# A second one, then break it from its row's confirm.
		bp._open_term_sheet(1, 0.025)
		await _past_guard()
		var go2 := _button(kit._stack.back()["root"], "Lock")
		if go2 != null:
			await _tap(go2)   # a real tap this time (the first Lock is pressed twice from code)
		await create_timer(0.5).timeout
		var before_break: float = g.cash
		var n1: int = g.terms().size()
		bp._on_break(n1 - 1)
		await create_timer(0.9).timeout   # past Kit.LOSS_GUARD_MS
		var brk := _button(kit._stack.back()["root"], "Break")
		_ok(brk != null, "%s: breaking early asks first" % tag)
		if brk != null:
			await _tap(brk)
		await create_timer(0.5).timeout
		_ok(g.terms().size() == n1 - 1 and g.cash > before_break, "%s: Break early returns cash" % tag)
		while kit.close_top():
			await create_timer(0.3).timeout
		main.pop()
		await create_timer(0.6).timeout

	# ---- an ended term is collected from "To claim" on the Bank page ----
	root.size = Vector2i(390, 844)
	await create_timer(0.4).timeout
	g.sim_time = g.now() + 8.0 * 86400.0
	g._tick_terms()
	g.recalc()
	var bp2 = load("res://scripts/bank_page.gd").new()
	main.push(bp2)
	await create_timer(0.8).timeout
	var waiting := 0
	for r in g.rewards:
		if String(r.get("kind", "")) == "term":
			waiting += 1
	_ok(waiting >= 2 and g.terms().is_empty(), "ended terms wait to be claimed (%d)" % waiting)
	var cl: Node = bp2.body.find_children("*", "ClaimList", true, false)[0] if not bp2.body.find_children("*", "ClaimList", true, false).is_empty() else null
	_ok(cl != null and cl.visible, "the Bank page shows them under To claim")
	var c0: float = g.cash
	g.claim_all("term")
	await create_timer(0.5).timeout
	_ok(g.cash > c0, "collecting an ended term pays out")
	main.pop()
	await create_timer(0.4).timeout
	await _shown_is_paid()
	await _auto_switch()
	await _toast_stays()
	await _term_double_tap()
	await _lock_says_locked()
	await _loan_on_top()
	await _card_term_and_paused()
	g.sim_time = -1.0
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _shown_is_paid() -> void:
	## Rates on the Bank and lock screens are what the game really pays.
	var bp_s = load("res://scripts/bank_page.gd")
	var ad_s = load("res://scripts/asset_detail.gd")
	g.cash = 1.0e9
	g.recalc()
	# Savings past the full-rate line: the label shows what an hour really pays.
	var full: float = bp_s.full_rate_up_to()
	g.deposit(maxf(1.0, full * 3.0 - g.savings()))
	var bp = bp_s.new()
	main.push(bp)
	await create_timer(0.8).timeout
	var s0: float = g.savings()
	g._accrue(60.0)
	var paid_h: float = (g.savings() - s0) * 60.0
	bp.refresh()
	_ok(absf(paid_h - g.savings_per_hour()) <= maxf(0.01, paid_h * 1e-6) and bp._rate.text == "Earns %s /h" % g.money_short(g.savings_per_hour()), "savings label is the interest paid (%s, paid %.2f/h)" % [bp._rate.text, paid_h])
	_ok(bp._full.text.contains(g.money_short(full)) and absf(bp_s.saved_earns(full) - full * Data.BANK_RATE_H) <= full * 1e-9 and absf(bp_s.saved_earns(full * 2.0) - bp_s.saved_earns(full)) <= full * 1e-9, "full rate holds up to the line shown, and no more above it (%s)" % bp._full.text)
	# The deposit sheet says what the savings will earn afterwards.
	load("res://scripts/trade_sheet.gd").open("bank", "", "bank_in")
	await create_timer(0.6).timeout
	var ts = null
	for n in kit.find_children("*", "TradeSheet", true, false):
		ts = n
	_ok(ts != null and ts._sub.text.contains(g.money_short(bp_s.saved_earns(g.savings() + ts._amount))), "deposit sheet shows the real interest after (%s)" % (ts._sub.text if ts else "none"))
	if ts != null:
		# A double tap on Deposit saves once, and leaves what's under the sheet alone.
		var sv0: float = g.savings()
		var amt: float = ts._amount
		var under: int = kit._stack.size() - 1
		ts._go.pressed.emit()
		ts._go.pressed.emit()
		await create_timer(0.6).timeout
		_ok(absf(g.savings() - sv0 - amt) <= maxf(0.01, amt * 1e-9) and kit._stack.size() == under, "a double tap on Deposit saves once (%s, %s)" % [g.money_short(g.savings() - sv0), g.money_short(amt)])
	while kit.close_top():
		await create_timer(0.3).timeout
	# Pay back, tapped twice fast: one sheet; its button twice pays off once and doesn't open Borrow.
	g.cash = 1.0e9
	if g.loan().is_empty():
		g.take_loan(minf(1000.0, g.loan_limit()))
	bp.refresh()
	var had_loan: bool = not g.loan().is_empty()
	bp._loan_btn.pressed.emit()
	bp._loan_btn.pressed.emit()
	await create_timer(0.6).timeout
	# 1.11.x: Pay back opens one sheet (any amount, All first), never two.
	var pay_sheets: Array = kit.find_children("*", "TradeSheet", true, false).filter(func(n): return String(n.mode) == "loan_pay")
	_ok(had_loan and kit._stack.size() == 1 and pay_sheets.size() == 1, "a double tap on Pay back opens one Pay back sheet (sheets %d)" % kit._stack.size())
	if pay_sheets.size() == 1:
		pay_sheets[0]._go.pressed.emit()
		pay_sheets[0]._go.pressed.emit()
	await create_timer(0.6).timeout
	_ok(had_loan and g.loan().is_empty() and kit._stack.is_empty(), "a double tap on Pay back's button pays off once and closes (sheets %d)" % kit._stack.size())
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.4).timeout
	# Locks: a small one at the full rate, then a big one past the limit. The
	# % a day shown is the % a day paid.
	for spec in [["XRP", 100.0, false], ["PEPE", 5.0e8, true]]:
		var sym: String = spec[0]
		g.buy_asset("coin", sym, float(spec[1]))
		var pre: Dictionary = ad_s.lock_after(sym, g.holding(g.coins, sym))   # the lock sheet's preview
		g.stake(sym, 1.0)
		var la: Dictionary = ad_s.lock_after(sym, 0.0)
		_ok(absf(float(pre["day"]) - float(la["day"])) <= float(la["day"]) * 1e-6, "%s lock: the sheet's preview is the rate once locked" % sym)
		var st0: float = g.staked(sym)
		g._accrue(60.0)
		var paid_day: float = (g.staked(sym) - st0) / st0 * 60.0 * 24.0 * 100.0
		_ok(absf(float(la["day"]) - paid_day) <= paid_day * 1e-4 and bool(la["capped"]) == bool(spec[2]), "%s lock: shown %.5f%% a day, paid %.5f%% (past the limit: %s)" % [sym, float(la["day"]), paid_day, la["capped"]])
	# Terms side by side: the "a week" figure is what a week of them pays,
	# each renewed with all it paid back, small locks and full ones.
	if not g.loan().is_empty():
		g.cash = 1.0e12
		g.repay_loan(1.0e12)
	g.bank["terms"] = []
	g.claim_all("term")
	var cash_was: float = g.cash
	var clock_was: float = g.sim_time   # this suite holds the clock: put it back as it was
	var seen_was := float(g.counters.get("clock_seen", 0.0))
	g.sim_time = g.now()
	for full_lock in [false, true]:
		for tr in Data.TERMS:
			var days := int(tr[0])
			var cap: float = g.term_cap()
			var amt: float = cap if full_lock else cap / 100.0
			var says: String = bp_s.week_text(amt, float(tr[1]), days, cap)
			var got: float = amt
			for i in int(7.0 / float(days)):
				g.cash = minf(got, cap)
				var kept: float = got - g.cash
				g.open_term(days, g.cash)
				g.sim_time += float(days) * 86400.0 + 1.0
				g._tick_terms()
				g.claim_all("term")
				got = kept + g.cash
			_ok(says.ends_with(" if you lock again") == (days < 7), "a %d-day term's week says you lock it again yourself: %s" % [days, says])
			_ok(says.trim_suffix(" if you lock again") == "+%d%% a week" % int(round((got / amt - 1.0) * 100.0)), "a %d-day term's week (%s): %s, paid +%.1f%%" % [days, "full" if full_lock else "small", says, (got / amt - 1.0) * 100.0])
	g.sim_time = clock_was
	g.counters["clock_seen"] = seen_was
	g.cash = 1.0e6
	# "if you lock again" is what happens: an ended term is only a reward to
	# claim, never a new term; a full week's one needs no such words.
	var t_rate: float = float(Data.TERMS[0][1])
	_ok(bp_s.week_text(1.0e6, t_rate, 1, 1.0e6).ends_with(" if you lock again") and not bp_s.week_text(1.0e6, 2.4, 7, 1.0e6).contains("again"), "a short term's week says you lock it again")
	var terms_n: int = g.terms().size()
	g.bank["terms"].append({"amount": 100.0, "rate": t_rate, "days": 1, "start": g.now() - 90000.0, "ends": g.now() - 3600.0, "id": 777})
	g._tick_terms()
	var due: Array = g.rewards.filter(func(r): return String(r.get("kind", "")) == "term")
	_ok(g.terms().size() == terms_n and not due.is_empty(), "an ended term waits to be claimed and starts no new one")
	g.rewards = g.rewards.filter(func(r): return not due.has(r))
	# The smallest phone with Extra text: every row's words show whole.
	var size0: Vector2i = root.size
	root.size = Vector2i(320, 568)
	g.ui["text_size"] = 1.3
	kit._sync_orientation()
	await create_timer(0.6).timeout
	var bp3 = bp_s.new()
	main.push(bp3)
	await create_timer(0.6).timeout
	bp3 = main._stack.back()   # (a size change may have made the page again)
	bp3.refresh()
	await create_timer(0.2).timeout
	var whole := true
	for it in bp3._opt_rows:
		var sl: Label = it[0].sub_l
		whole = whole and sl.get_visible_line_count() >= sl.get_line_count() and sl.size.y + 0.5 >= sl.get_minimum_size().y and it[0].get_global_rect().end.x <= root.get_visible_rect().size.x and it[0].get_global_rect().grow(0.5).encloses(sl.get_global_rect())
	_ok(whole and bp3._opt_rows.size() == 3, "320 wide with Extra text: the terms' words show whole")
	main.pop()
	g.ui["text_size"] = 1.0
	kit._sync_orientation()
	root.size = size0
	await create_timer(0.6).timeout
	# On a fold's cover (280 wide) the term sheet's row and Lock stay inside its card.
	var size_was: Vector2i = root.size
	root.size = Vector2i(280, 653)
	await create_timer(0.4).timeout
	var bpg = bp_s.new()
	main.push(bpg)
	await create_timer(0.6).timeout
	bpg._open_term_sheet(int(Data.TERMS[1][0]), float(Data.TERMS[1][1]))
	await create_timer(0.5).timeout
	var tkit = root.get_node("Kit")
	var lock_b := _button(tkit._stack.back()["root"], "Lock")
	var mx_b := _button(tkit._stack.back()["root"], "Max")
	var out_w: float = root.get_visible_rect().size.x
	_ok(lock_b != null and mx_b != null and mx_b.get_global_rect().end.x <= out_w - 24.0 and lock_b.get_global_rect().end.x <= out_w - 24.0, "a fold's cover: Max and Lock keep a margin (%d and %d of %d)" % [int(mx_b.get_global_rect().end.x), int(lock_b.get_global_rect().end.x), int(out_w)])
	tkit.close_top()
	root.size = size_was
	await create_timer(0.5).timeout
	main.pop()
	await create_timer(0.5).timeout
	# The casino company: no half line before the last edge has a result.
	g.cash = 1.0e12
	if not g.biz.has("gaming"):
		g.rebirth["nodes"]["u_casino"] = true
		g._rb_cache = {}
		g.open_business("gaming", "Casino")
	var ed = load("res://scripts/business_detail.gd").new("gaming")
	main.push(ed)
	await create_timer(0.6).timeout
	ed.refresh()
	_ok(g.biz.has("gaming") and not g.house_compare()["ready"] and ed._tw_note.text.begins_with(ed.EDGE_WORDS) and ed._tw_note.text.contains("visitors an hour") and not ed._tw_note.text.contains("earned"), "House edge says nothing of the last edge until it knows (%s)" % ed._tw_note.text.replace("\n", " / "))
	main.pop()
	await create_timer(0.4).timeout
	g.biz.erase("gaming")
	g.rebirth["nodes"].erase("u_casino")
	g._rb_cache = {}
	g.cash = cash_was
	g.recalc()
	# A share's % a day on its row is its dividend at today's price.
	g.buy_asset("share", "NRV", 1000.0)
	var q: float = g.holding(g.shares, "NRV")
	_ok(absf(q * g.price("NRV") * ad_s.div_pct_day("NRV") / 2400.0 - q * g.dividend_rate("NRV")) <= 1e-6 * maxf(1.0, q * g.dividend_rate("NRV")), "a share's % a day matches its dividend")


func _auto_switch() -> void:
	## Phone: the Auto deposit switch on the Bank page sets the saved field,
	## and the line under it is the game's own status.
	var bp = load("res://scripts/bank_page.gd").new()
	main.push(bp)
	await create_timer(0.8).timeout
	var sw = bp.find_child("AutoDepositSwitch", true, false)
	_ok(sw is Switch and (sw as Control).is_visible_in_tree(), "phone: the Bank page has the auto deposit switch")
	_ok(bp._auto_l.text == bp.AUTO_LINE, "phone: off, it says what it does (%s)" % bp._auto_l.text)
	if sw is Switch:
		var was: bool = g.auto_deposit
		(sw as Switch).pressed.emit()
		await create_timer(0.2).timeout
		var saved = JSON.parse_string(JSON.stringify(g.to_dict()))
		_ok(g.auto_deposit == (not was) and bool(saved["auto_deposit"]) == (not was), "phone: tapping the switch sets the saved auto deposit field")
		bp.refresh()
		_ok(bp._auto_l.text == bp.auto_text(g.auto_deposit_status()), "phone: the line under it reads the game's status (%s)" % bp._auto_l.text)
		if g.auto_deposit:
			await _auto_live(bp)
		(sw as Switch).pressed.emit()
		await create_timer(0.2).timeout
		_ok(g.auto_deposit == was, "phone: tapping again turns it back")
	main.pop()
	await create_timer(0.4).timeout


func _auto_live(bp) -> void:
	## Auto deposit on: income goes to savings as it is earned; the cash
	## figure stays still, with the bank icon in its pill; the Savings figure
	## moves live; a tap's "+£" carries the bank icon; full savings fall back
	## to cash and the icon goes.
	g.withdraw(g.savings())
	g.flush_changes()   # (this test runs on the game's own clock: time moves by advance())
	await create_timer(0.3).timeout
	_ok(g.banking() and main._cash_bank.visible and main.cash_pill.visible, "phone: the cash pill shows the bank icon while earnings go to the bank")
	_ok(main._cash_l.offset_left > 0.0 and main._cash_l.get_global_rect().position.x >= main._cash_bank.get_global_rect().end.x - 22.0, "phone: the cash figure moves over for the icon")
	var c0: float = g.cash
	var t0: String = main._cash_l.text
	var s0: float = g.savings()
	var shown0: String = bp._saved.text
	g.advance(5.0)
	g.flush_changes()
	await create_timer(0.3).timeout
	_ok(g.cash == c0 and main._cash_l.text == t0 and g.savings() > s0, "phone: cash stays still (%s) while income goes to savings (+%s)" % [t0, g.money_short(g.savings() - s0)])
	_ok(bp._saved.text != shown0 and bp._saved.text == g.money(g.savings()), "phone: the Savings figure updates live (%s)" % bp._saved.text)
	# A tap's rising number shows the bank icon when the tap went to the bank.
	var card = main._pages[0].find_child("TowerCard", true, false)
	if card != null:
		g.reduce_motion = false
		card._crit_ms = -100000
		card._spawn_float(Vector2(100, 200), 50.0, true)
		card._spawn_float(Vector2(100, 260), 50.0, false)
		var with_icon := 0
		var without := 0
		for f in card._fx_top.get_children():
			if f is Label and f.has_meta("tap_float"):
				if f.find_child("Bank", false, false) != null:
					with_icon += 1
				else:
					without += 1
		g.reduce_motion = true
		_ok(with_icon == 1 and without >= 1, "phone: a banked tap's +£ shows the bank icon, a cash tap's does not")
	# Savings past the full-rate line: earnings still go to the bank, the icon stays.
	g.bank["saved"] = float(g.savings_rate_now()["full_rate_up_to"]) * 2.0
	var c1: float = g.cash
	var s1: float = g.savings()
	g.advance(5.0)
	g.flush_changes()
	await create_timer(0.3).timeout
	_ok(absf(g.cash - c1) < 0.01 and g.savings() > s1 and main._cash_bank.visible, "phone: full savings still bank every pound, the icon stays (%s)" % bp._auto_l.text)
	g.withdraw(g.savings())


func _toast_stays() -> void:
	## A toast stays fully shown for its whole time, then leaves (a parallel
	## tween once slid it out during the wait, after about 0.7 s).
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.queue_free()
	kit._toast = null
	var text := "Saved to the bank"
	var hold: float = kit.toast_time(text)
	kit.toast(text)
	var pill: Control = kit._toast
	# Timed on the game's own clock (the frame times its tweens run on), not
	# the wall clock: on a loaded machine the two drift apart and the check
	# failed though the toast was right.
	var s := 0.0
	var low := 1.0
	var gone_at := -1.0
	while s < hold + 3.0:
		await process_frame
		s += root.get_process_delta_time()
		if not is_instance_valid(pill):
			gone_at = s
			break
		if s >= 0.5 and s <= hold:
			low = minf(low, pill.modulate.a)
	_ok(low >= 0.99, "a toast stays fully shown from 0.5 s to its %.1f s (lowest %.2f)" % [hold, low])
	_ok(gone_at >= hold and gone_at <= hold + 1.5, "then it leaves (gone after %.1f s)" % gone_at)   # game clock: the 0.7 s way out and a frame


func _card_term_and_paused() -> void:
	## Borrow opens on the term the card names; a paused term says so.
	while kit.close_top():
		await create_timer(0.3).timeout
	g.sim_time = -1.0
	g.reset_game(true)
	g.unlock_all()
	g.cash = 2.0e4
	g.open_business("shop", "Test Shop")
	g.cash = 0.0
	g.recalc()
	var bt: int = g.loan_best_term(g.loan_limit())
	var bp = load("res://scripts/bank_page.gd").new()
	main.push(bp)
	await create_timer(0.8).timeout
	bp._on_loan()
	await create_timer(0.3).timeout
	var segs: Array = root.find_children("LoanTerms", "", true, false)
	var want: int = bt if bt >= 0 else Data.LOAN_TERM_DEFAULT
	_ok(not segs.is_empty() and segs.back().index == want, "Borrow opens on the card's term (%d, card %d)" % [segs.back().index if not segs.is_empty() else -1, want])
	_ok(want != Data.LOAN_TERM_DEFAULT, "(the card names a term other than the usual one: %d)" % want)
	var how: Array = kit.find_children("HowLoans", "", true, false)
	if not how.is_empty():
		(how.back() as Button).pressed.emit()
	await create_timer(0.5).timeout
	var rule := false
	for l in kit.find_children("*", "Label", true, false):
		rule = rule or ((l as Label).is_visible_in_tree() and (l as Label).text.contains(bp.loan_rule_text()))
	_ok(not how.is_empty() and rule, "How loans work opens the loan rules")
	while kit.close_top():
		await create_timer(0.3).timeout
	g.take_loan(g.loan_limit(), 0)
	bp.refresh()
	await process_frame
	var row = bp._opt_rows[0][0]
	# 1.13: the banner says paused, once; nothing under it repeats it, and a tap on a term says why.
	var said := 0
	for l in bp.find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree() and (l as Label).text.to_lower().contains("paused"):
			said += 1
	_ok(not g.loan().is_empty() and bp._pause_card.is_visible_in_tree() and said == 1, "a loan runs: Bank says paused once (%d times)" % said)
	_ok(row.sub_l.text.begins_with("Back ") and row.modulate.a < 1.0 and bp.auto_text({"on": true, "why": "Paused", "moved": 0.0}) == "Earnings go to cash", "a term keeps its own words, greyed (%s), and Auto deposit says where earnings go" % row.sub_l.text)
	main.pop()
	await create_timer(0.4).timeout
