extends "res://tests/round15_test.gd"
## Round 16: shown = taken = received, outside the casino. The words on a
## button, the money that goes and what you then have are read apart. Each
## check failed before its fix (or is marked "as before").
##   godot --headless --path game -s res://tests/round16_test.gd               (phone)
##   godot --headless --path game -s res://tests/round16_test.gd -- --desktop  (PC)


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
	_cpu_words()
	await _pip_after()
	_reinvest_whole()
	await _away_buys_what_it_says()
	_compare_new_company()
	_locks_at_limit()
	await _toast_lets_through()
	await _card_at_cap()
	await _spend_smart_cards()
	if kit.desktop:
		await _hold_and_leave()
	await _deal_short_of_cash()
	await _trades_as_said()
	await _units_as_said()
	if kit.desktop:
		await _tap_tip()
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _fresh() -> void:
	g.reset_game()
	_grown()


func _number(t: String) -> float:
	## The first whole number in some words, or -1.
	var r := RegEx.create_from_string("[0-9]+").search(t)
	return float(r.get_string()) if r != null else -1.0


func _cpu_words() -> void:
	## "Edits X% faster": what an edit's own time says before and after.
	_fresh()
	g._pc_grant(["wallet", "miner", "camera", "editor"])
	for cards in [10, 14, 20]:
		for lv in [0, 2]:
			g.miners = {"n": cards, "hash": 3.0e8, "speed": lv}
			g.mine_target = "BTC"
			g.recalc()
			var says: String = g.part_gain_text("cpu")
			if not says.begins_with("Edits"):
				continue
			var s0: float = g.edit_speed()
			g.cash = 1.0e12
			_ok(g.buy_part("cpu"), "processor: bought at level %d" % lv)
			var real: float = (g.edit_speed() / s0 - 1.0) * 100.0
			_ok(absf(_number(says) - real) <= 0.6, "processor: %d cards, level %d: says '%s', edits run %.1f%% faster" % [cards, lv, says, real])


func _pip_after() -> void:
	## Pip's Deposit sheet: its "After" is what the bot then holds.
	for amt in [1000.0, 40000.0, 5.0e6]:
		for strat in [0, 1, 2]:
			for topped in [false, true]:
				_fresh()
				g._pc_grant(["stocks", "wallet", "pip"])
				g.biz["taxi"]["units"] = 20
				g.bot = g.bot_default()
				g.bot["tier"] = 1
				g.bot["seed"] = 5
				g.bot["ups"] = {"strat": 2, "size": 3}
				g.bot["strat"] = strat
				g.recalc()
				if topped:
					g.cash = amt * 0.3
					g.bot_deposit(amt * 0.3)
				g.cash = minf(amt, g.bot_room())
				TradeSheet.open("bot", "", "bot_in")
				await create_timer(0.8).timeout
				var sh: Node = _find(TradeSheet)
				_ok(sh != null, "Pip: the deposit sheet is open")
				if sh == null:
					return
				sh.frac = 1.0
				sh._update()
				var after: String = sh._after.text
				var said: String = sh._go.text
				var c0: float = g.cash
				var trades: int = g.bot["trades"].size()
				sh._update()
				_ok(g.bot["trades"].size() == trades and g.cash == c0, "Pip: looking trades nothing")
				await _finger(sh._go.get_global_rect().get_center())
				_ok(said == "Deposit · " + g.money_short(c0 - g.cash), "Pip: '%s' takes %s" % [said, g.money_short(c0 - g.cash)])
				_ok(after.begins_with("After: %s in the bot" % g.money_short(g.bot_value())), "Pip: '%s', it holds %s (strategy %d%s)" % [after, g.money_short(g.bot_value()), strat, ", topped up" if topped else ""])
				await _hush()


func _reinvest_whole() -> void:
	## Reinvested dividends: all of the payout becomes shares, at the cap too.
	_fresh()
	g.shares = {}
	g._pc_grant(["stocks"])
	g.cash = 1.0e15
	for i in 4:
		g.buy_asset("share", Data.STOCKS[i][0], 5.0e8)
	g.cash = 0.0
	g.div_reinvest = true
	g.recalc()
	_ok(g.dividends_capped(), "reinvest: dividends are at their cap")
	var worth := func() -> float:
		var v := 0.0
		for s in g.shares:
			v += float(g.shares[s]["qty"]) * g.price(s)
		return v
	var w0: float = worth.call()
	var e0 := float(g.counters.get("dividends_earned", 0.0))
	g.div_hour = int(floor(maxf(g.now(), float(g.counters.get("clock_seen", 0.0))) / 3600.0)) - 1
	g._pay_dividends()
	var paid: float = float(g.counters["dividends_earned"]) - e0
	_ok(paid > 1.0 and absf(worth.call() - w0 - paid) < paid * 1e-6 + 0.02 and g.cash < 0.02, "reinvest: %s paid, %s of shares bought, %s left in cash" % [g.money(paid), g.money(worth.call() - w0), g.money(g.cash)])


func _away_buys_what_it_says() -> void:
	## The away card's Buy (it stays after Claim) right after another buy:
	## what its row says, or nothing.
	_fresh()
	g.cash = 1.0e12
	g.away_unseen = true
	g.away_earned = 5000.0
	await _at(0)
	var ep = _find(EarnPage)
	_ok(ep != null and not ep._away_buy_btn.is_visible_in_tree() and ep.away_details().contains("Best buy: "), "away card: one button, the best buy is in Details (%s)" % ep.away_details().replace("\n", " / "))
	await _away_sheet_buy(ep)
	ep._on_away()
	await create_timer(1.2).timeout
	_ok(ep != null and ep._away_buy_btn.is_visible_in_tree() and ep._away_open_id == "", "away card: a Buy is offered")
	if ep == null or not ep._away_buy_btn.is_visible_in_tree():
		return
	ep._away_brief_ms = Time.get_ticks_msec()   # just read, as within a second of any look
	var said := "%s, %s" % [ep._away_buy_l.text, ep._away_buy_sub.text]
	for i in 200:
		var n := AwayBrief.best()
		if n["name"] != ep._away_buy_l.text:
			break
		g.buy_best()
	var b := AwayBrief.best()
	_ok(b["name"] != ep._away_buy_l.text, "away card: another buy is best now (%s, was %s)" % [b["name"], said])
	var c0: float = g.cash
	var had: String = str(g.biz.values().map(func(x): return [x["units"], x["stage"], x.get("ups", {})]))
	await _finger(ep._away_buy_btn.get_global_rect().get_center())
	_ok(had == str(g.biz.values().map(func(x): return [x["units"], x["stage"], x.get("ups", {})])) and g.cash >= c0, "away card: it said %s, so it buys no %s" % [said, b["name"]])
	_ok(ep._away_buy_l.text == String(b["name"]), "away card: it names the new one (%s)" % ep._away_buy_l.text)
	await create_timer(0.8).timeout
	c0 = g.cash
	b = AwayBrief.best()
	await _finger(ep._away_buy_btn.get_global_rect().get_center())
	_ok(c0 - g.cash > float(b["price"]) * 0.99, "away card: tapped again, it buys (as before)")
	await _hush()


func _away_sheet_buy(ep) -> void:
	## Details' Buy (1.13): what the open sheet says, at its price, or nothing.
	var kit = root.get_node("Kit")
	for changed in [true, false]:
		ep._refresh()
		await create_timer(0.3).timeout
		ep._away_details()
		await create_timer(0.8).timeout
		var top: Control = kit._stack.back()["root"]
		var bs: Array = top.find_children("*", "BaseButton", true, false).filter(func(x): return "text" in x and String(x.text).begins_with("Buy  ·  "))
		_ok(bs.size() == 1, "away Details: one Buy with its price")
		if bs.size() != 1:
			kit.close_top()
			return
		var said := String(bs[0].text)
		var name0 := String(AwayBrief.best()["name"])
		if changed:
			for i in 200:
				if String(AwayBrief.best()["name"]) != name0:
					break
				g.buy_best()
			ep._away_brief_ms = -10000   # the card under the sheet reads the new one
			ep._refresh()
			await create_timer(0.8).timeout
		var b := AwayBrief.best()
		var c0: float = g.cash
		var had: String = str(g.biz.values().map(func(x): return [x["units"], x["stage"], x.get("ups", {})]))
		await _finger(bs[0].get_global_rect().get_center())
		await create_timer(0.8).timeout
		if changed:
			_ok(String(b["name"]) != name0 and had == str(g.biz.values().map(func(x): return [x["units"], x["stage"], x.get("ups", {})])) and g.cash >= c0, "away Details left open: it said %s for %s, so it buys no %s" % [said, name0, b["name"]])
		else:
			_ok(said == "Buy  ·  " + g.money_short(float(b["price"])) and absf(c0 - g.cash - float(b["price"])) <= float(b["price"]) * 0.01 and not kit.has_open(), "away Details: %s takes that price once (took %s)" % [said, g.money_short(c0 - g.cash)])


func _compare_new_company() -> void:
	## Compare's "New company. Adds £X an hour at first": what it then earns,
	## the fourth company too (it starts demand).
	var bad := []
	var seen := 0
	for i in 8:
		var id := _three_companies()
		g.house_seed = 1000 + i * 77
		for o in g.compare_options(99):
			if String(o["o"][1]) != "open":
				continue
			seen += 1
			id = String(o["o"][2])
			var says := ComparePage.buy_words(o)
			g.cash = 1.0e12
			g.compare_buy(o["o"])
			var real: float = g.biz_income(id)
			if not says.contains("Adds %s an hour at first" % g.money_short(real)):
				bad.append("%s; earns %s" % [says, g.money_short(real)])
			break
	_ok(seen == 8 and bad.is_empty(), "compare: a new company earns what its card says (%d of %d wrong: %s)" % [bad.size(), seen, str(bad.slice(0, 1))])


func _locks_at_limit() -> void:
	## Tree nodes that lift locked coins, with the locks at the game's limit and
	## well under it: a plain "+25%" is what locks then really pay.
	for full in [true, false]:
		_fresh()
		g._pc_grant(["stocks", "wallet"])
		g.recalc()
		var put: float = g.cap_income() * (200.0 if full else 0.5)
		g.cash = put * 2.0
		g.buy_asset("coin", String(Data.COINS[0][0]), put)
		g.stake(String(Data.COINS[0][0]), 1.0)
		var seen := 0
		var bad := []
		for n in RebirthTree.nodes():
			if (n["fx"] as Dictionary).keys() != ["stake"] or g.node_owned(String(n["id"])):
				continue
			seen += 1
			var says := RebirthTree.describe(n["fx"], g.rb_real(n["fx"]))
			var was: float = g.staking_per_hour()
			g.rebirth["nodes"][String(n["id"])] = true
			g._rb_cache = {}
			g.recalc()
			var real: float = (g.staking_per_hour() / was - 1.0) * 100.0
			var later := says.contains("once they're off their limit")
			var owned := RebirthTree.describe(n["fx"], g.rb_real(n["fx"], true), true)
			if later != (real < 0.05) or later != owned.contains("once they're off their limit"):
				bad.append("%s: '%s', really +%.1f%%, then '%s'" % [n["id"], says, real, owned])
			g.rebirth["nodes"].erase(String(n["id"]))
			g._rb_cache = {}
			g.recalc()
		_ok(seen >= 5 and bad.is_empty(), "tree: %d locked coins nodes %s the limit say what they pay (%d wrong: %s)" % [seen, "at" if full else "under", bad.size(), str(bad.slice(0, 2))])


func _card_at_cap() -> void:
	## At the mining cap a graphics card adds nothing, so it is never on sale
	## (a rounding crumb of a gain sold it); under the cap a card shown adds.
	_fresh()
	g._pc_grant(["stocks", "wallet", "miner"])
	g.set_process(false)
	g.mine_target = "BTC"
	var sold := []
	var idle := []
	var at_cap := 0
	var under := 0
	for cards in [2, 10]:
		for u in range(20, 220):
			g.biz["shop"]["units"] = u
			g.miners = {"n": cards, "hash": 25000.0 * (pow(1.7, cards) - 1.0) / 0.7}
			g.cash = 1.0e9
			g.recalc()
			var v0: float = g.mining_value_per_hour()
			var capped: bool = g.mining_capped() and cards >= g.miner_up_need("cool")
			at_cap += int(capped)
			under += int(not capped)
			if g.part_block_reason("gpu") != "":
				if not capped:
					idle.append([cards, u])
				continue
			g.buy_part("gpu")
			var c1: float = g.cash
			if capped and g.mining_value_per_hour() - v0 < 0.01:
				sold.append("%d cards, %d units: %s taken" % [cards, u, g.money_short(1.0e9 - c1)])
	_ok(at_cap > 50 and sold.is_empty(), "mining cap: no card that adds nothing is sold (%d of %d were: %s)" % [sold.size(), at_cap, str(sold.slice(0, 1))])
	_ok(under > 50 and idle.is_empty(), "mining cap: under it cards sell as before (%d refused of %d)" % [idle.size(), under])
	g.set_process(true)


func _toast_lets_through() -> void:
	## A toast is only a note: a button under any part of it still presses
	## (its red dot, 8 units, took the click after "Sold for £51K").
	_fresh()
	await _at(0)
	await _hush()
	var hits := [0]
	var b := Button.new()
	b.pressed.connect(func(): hits[0] += 1)
	var under := CanvasLayer.new()
	under.layer = kit.layer - 1
	root.add_child(under)
	under.add_child(b)
	for dot in [true, false]:
		kit.toast("Sold for £51K", dot)
		await create_timer(0.9).timeout
		var r: Rect2 = kit._toast.get_global_rect()
		b.position = r.position - Vector2(10, 10)
		b.size = r.size + Vector2(20, 20)
		await create_timer(0.7).timeout
		for at in [Vector2(22, 22), r.size * 0.5]:
			hits[0] = 0
			await _finger(r.position + at)
			_ok(hits[0] == 1, "toast: a button under it presses, %s (%d)" % ["at its red dot" if dot and at.x == 22.0 else "elsewhere", hits[0]])
			await create_timer(0.7).timeout
		kit.clear_passing()
		await create_timer(0.3).timeout
	under.queue_free()
	await _hush()


func _spend_smart_cards() -> void:
	## Spend smart with graphics cards and cooling to buy: "Next press: £X" is
	## what the press takes (it said one card and bought five).
	var many := 0
	var cooled := 0
	for lv in [0, 10, 12]:   # 12: rich companies, mining at its cap, so cooling is next
		for x in [1.5, 8.0, 40.0, 4000.0]:
			for frac in [0.5, 1.0]:
				_fresh()
				g._pc_grant(["stocks", "wallet", "miner"])
				for id in g.biz.keys():
					g.biz[id]["units"] = {0: 60, 10: 600, 12: 2000000}[lv]
				g.miners = {"n": lv, "hash": 25000.0 * (pow(1.7, lv) - 1.0) / 0.7}
				if lv == 12:
					g.miners["hash"] = 1.0e15
				g.mine_target = "BTC"
				g.set_mine_autosell(true)
				g.recalc()
				# Coin locks already earn all they can, so cards are next.
				g.cash = 1.0e30
				g.buy_asset("coin", "BTC", g.stake_room_left() / g.stake_rate("BTC") * 1.2)
				g.stake("BTC", 1.0)
				g.set_smart_spend({"biz": false, "shares": false, "crypto": true, "bank": false, "prop": false, "frac": frac, "set": true})
				g.cash = g.smart_reserve() + maxf(g.part_price("gpu"), g.part_price("cool") if lv == 12 else 0.0) * x / frac
				g.recalc()
				g.set_process(false)
				await _at(0)
				var cards: int = g.rigs_total()
				var kept := str(g.miners)
				var cool0: int = g.miner_up_level("cool")
				var says: String = g.smart_preview_text(frac)
				_ok(str(g.miners) == kept, "Spend smart: looking buys no card")
				var c0: float = g.cash
				var ep = _find(EarnPage)
				var b: Button = ep._dk_spend if kit.desktop else ep._spend
				if b.is_visible_in_tree():
					await _finger(b.get_global_rect().get_center())
				else:
					ep._do_spend()
				var took: float = c0 - g.cash
				cooled += int(g.miner_up_level("cool") > cool0)
				many += int(g.rigs_total() - cards > 1)
				_ok(says.begins_with("Next press: " + (g.money_short(took) if took >= 1.0 else "nothing")), "Spend smart: %d cards, ×%s at %d%%: '%s', %s taken, %d cards bought" % [cards, str(x), int(frac * 100.0), says, g.money_short(took), g.rigs_total() - cards])
				await _hush()
	_ok(many >= 3 and cooled >= 1, "Spend smart: some presses buy several cards (%d) or cooling (%d)" % [many, cooled])
	g.set_process(true)


func _hold_and_leave() -> void:
	## PC: Buy held down goes on buying; the mouse leaving it stops that.
	_fresh()
	await _at(1)
	g.biz["taxi"]["stage"] = 9
	g.cash = 1.0e12
	var page := BusinessDetail.new("taxi")
	main.push(page)
	await create_timer(0.8).timeout
	page.refresh()
	var at: Vector2 = page._buy.get_global_rect().get_center()
	var u0 := int(g.biz["taxi"]["units"])
	_mouse_to(at, 0)
	_press_mouse(at, true)
	await create_timer(1.6).timeout
	var held := int(g.biz["taxi"]["units"])
	_ok(held - u0 >= 2, "hold: Buy held goes on buying (%d, as before)" % (held - u0))
	_mouse_to(Vector2(5, 5), MOUSE_BUTTON_MASK_LEFT)
	await create_timer(0.05).timeout
	held = int(g.biz["taxi"]["units"])
	await create_timer(0.9).timeout
	_ok(int(g.biz["taxi"]["units"]) == held, "hold: with the mouse off it, it stops (%d more)" % (int(g.biz["taxi"]["units"]) - held))
	_press_mouse(Vector2(5, 5), false)
	await create_timer(0.8).timeout
	held = int(g.biz["taxi"]["units"])
	_mouse_to(at, 0)
	await _finger(at)
	_ok(int(g.biz["taxi"]["units"]) == held + 1, "hold: the next click buys one (%d)" % (int(g.biz["taxi"]["units"]) - held))
	await _hush()


func _mouse_to(p: Vector2, mask: int) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	m.button_mask = mask
	root.push_input(m, true)


func _press_mouse(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _deal_short_of_cash() -> void:
	## A Quick deal you can't pay for yet says so and stays; it pays when you can.
	_fresh()
	g.set_process(false)
	var d := {"kind": "order", "id": "taxi", "value": 1.0e6, "title": "Quick deal", "text": "Pay £1M now, get £1.3M in 1 h", "yes": "Pay £1M"}
	g.deal = d
	g.cash = 6.0e5
	await _at(0)
	g.cash = 6.0e5
	main.open_waiting_deal()
	await create_timer(0.8).timeout
	var b: Button = null
	for x in kit._stack.back()["root"].find_children("*", "Button", true, false):
		if String(x.text).begins_with("Pay") or String(x.text).begins_with("Need"):
			b = x
	_ok(b != null and b.text == "Need £400K more" and b.disabled, "deal: short of cash the button says so (%s)" % (b.text if b != null else "none"))
	if b != null:
		await _finger(b.get_global_rect().get_center())
		await create_timer(0.6).timeout
	_ok(g.deal == d and g.cash == 6.0e5 and g.payouts.is_empty(), "deal: a tap then keeps the offer and takes nothing")
	g.cash = 1.0e6
	await create_timer(0.8).timeout
	if is_instance_valid(b):
		_ok(b.text == "Pay · £1M" and not b.disabled, "deal: with the cash in it can be paid (%s)" % b.text)
		await _finger(b.get_global_rect().get_center())
		await process_frame
	_ok(absf(g.cash) < 0.01 and g.payouts.size() == 1 and absf(float(g.payouts[0]["amount"]) - 1.3e6) < 1.0, "deal: £1M taken, £1.3M to come (as before)")
	g.set_process(true)
	await _hush()


func _trades_as_said() -> void:
	## Every trade sheet at 40%, 60% and Max, the price moving under it and a
	## little cash gone just before (as before).
	var stock := String(Data.STOCKS[0][0])
	var coin := String(Data.COINS[0][0])
	for t in [["share", stock, "buy"], ["share", stock, "sell"], ["coin", coin, "buy"], ["coin", coin, "sell"], ["bank", "", "bank_in"], ["bank", "", "bank_out"], ["bank", "", "loan"]]:
		for part in [0.4, 0.6, 1.0]:
			_fresh()
			g._pc_grant(["stocks", "wallet"])
			g.set_process(false)
			g.cash = 3.0e6
			var sym := String(t[1])
			var mode := String(t[2])
			if mode == "sell":
				g.buy_asset(t[0], sym, 1.0e6)
			elif mode == "bank_out":
				g.deposit(1.0e6)
			await _hush()
			TradeSheet.open(t[0], sym, mode)
			await create_timer(0.8).timeout
			var sh: Node = _find(TradeSheet)
			if sh == null:
				_ok(false, "%s: its sheet opens" % mode)
				continue
			sh.frac = part
			g._market_tick(30)
			g.cash -= 1234.0
			sh._update()
			var said := String(sh._go.text).get_slice(" · ", 1)
			var big := String(sh._big.text)
			var c0: float = g.cash
			var had := _held(t[0], sym, mode)
			await _finger(sh._go.get_global_rect().get_center())
			var moved := absf(g.cash - c0)
			var got := absf(_held(t[0], sym, mode) - had)
			if kit.desktop and mode in ["buy", "sell"]:
				# 1.13: a computer's big figure is what you get.
				var get_t: String = ("%s %s" % [InvestPage.qty_short(got), sym]) if mode == "buy" else g.money_short(moved)
				_ok(big == get_t, "%s %s at %d%%: the big figure is what you get ('%s', got %s)" % [t[0], mode, int(part * 100.0), big, get_t])
			if sym != "":
				got *= g.price(sym) * ((1.0 - Data.SELL_SPREAD) if mode == "sell" else 1.0)
			_ok(moved > 1.0 and said == g.money_short(moved) and absf(got - moved) < moved * 1e-6 + 0.02, "%s %s at %d%%: '%s', %s moved, %s to show for it" % [t[0], mode, int(part * 100.0), said, g.money(moved), g.money(got)])
	await _hush()
	g.set_process(true)


func _held(kind: String, sym: String, mode: String) -> float:
	if sym != "":
		var book: Dictionary = g.shares if kind == "share" else g.coins
		return float(book[sym]["qty"]) if book.has(sym) else 0.0
	return g.loan_owed() - _loan_fee() if mode == "loan" else g.savings()


func _loan_fee() -> float:
	## What the bank adds on top of what you borrowed, so far.
	return g.loan_owed() - float(g.loan().get("owed", 0.0))


func _units_as_said() -> void:
	## A company's Buy at x1, x10, x100 and Max with 60% of the way there, and
	## Expand at a supplier's 25% off: units, cash and words (as before).
	for m in [1, 10, 100, 0]:
		_fresh()
		await _at(1)
		g.set_process(false)
		g.biz["taxi"]["stage"] = 5
		g.cash = 1.0e5
		var page := BusinessDetail.new("taxi")
		main.push(page)
		await create_timer(0.8).timeout
		page._mult_i = page.MULTS.find(m) if m > 0 else page.MULTS.size() - 1
		page._mult = page.MULTS[page._mult_i]
		g.cash = 6.0e4   # some went elsewhere a moment ago
		page.refresh()
		var said: String = page._buy.text
		var u0 := int(g.biz["taxi"]["units"])
		var c0: float = g.cash
		if said.begins_with("+") and not said.contains("in ") and not page._buy.disabled and not page._buy.get_meta("blocked", false):
			await _finger(page._buy.get_global_rect().get_center())
			var n := int(g.biz["taxi"]["units"]) - u0
			_ok(n > 0 and said.begins_with("+%d" % n) and said.ends_with(g.money_short(c0 - g.cash)), "units ×%s: '%s', %d bought for %s" % [str(m) if m > 0 else "Max", said, n, g.money_short(c0 - g.cash)])
		else:
			_ok(m == 100 or m == 10, "units ×%s: too dear, and the button says so (%s)" % [str(m), said])
	await _at(1)
	_fresh()
	g.set_process(false)
	g.biz["taxi"]["units"] = g.capacity("taxi")
	var full: float = g.expansion_cost("taxi")
	g.biz["taxi"]["discount"] = 0.75
	g.cash = full
	var ex := BusinessDetail.new("taxi")
	main.push(ex)
	await create_timer(0.8).timeout
	ex.refresh()
	var b: Button = ex._exp_btn if ex._exp_btn.is_visible_in_tree() else ex._d_main   # a PC: the summary's next step
	var up: Node = b.get_parent()
	while up != null:
		if up is ScrollContainer:
			(up as ScrollContainer).ensure_control_visible(b)
		up = up.get_parent()
	await create_timer(0.3).timeout
	_ok(b.is_visible_in_tree(), "expand: its button shows")
	var words: String = b.text
	await _finger(b.get_global_rect().get_center())
	_ok(g.expanding("taxi") and words.ends_with(g.money_short(full - g.cash)) and absf(full - g.cash - full * 0.75) < 0.01, "expand at 25%% off: '%s', %s taken of %s" % [words, g.money_short(full - g.cash), g.money_short(full)])
	g.set_process(true)
	await _hush()


func _tap_tip() -> void:
	## PC: the "a tap" tip against what boosts really do together.
	_fresh()
	await _at(0)
	var ep = _find(EarnPage)
	var tip: String = ep._pertap_tip(g.tap_value())
	g.boost_until = g.now() + 50.0
	g.frenzy_until = g.now() + 50.0
	_ok(is_equal_approx(g.tap_boost_x(), g.BOOST_MULT + Data.FRENZY_MULT) and tip.contains("add up"), "tap tip: ×%s together, and it says they add up" % str(g.tap_boost_x()))
