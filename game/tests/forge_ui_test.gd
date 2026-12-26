extends SceneTree
## Sun Forge page: real taps (with wobble), money settled and saved before the
## grid moves, bets and the ante inside the table limit, Buy free spins
## charged ForgeMath.BUY_X times the bet and paid in full as worked out, 48 px buttons, autoplay stops when
## you leave. Run with touch emulation and its own user folder:
##   printf '[application]\n\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="sol-forge-test"\n\n[input_devices]\n\npointing/emulate_touch_from_mouse=true\n' > override.cfg
##   godot --headless --path . -s res://tests/forge_ui_test.gd ; rm override.cfg
## With a folder as the first argument (and a display, e.g. xvfb-run), it
## also saves screenshots there.

var fails := 0
var out := ""


func _initialize() -> void:
	# Casino rounds deal the same on every run, so a random pick can't fail
	# the suite now and then. --seed=N (after --) tries another deal.
	var sd := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			sd = int(a.get_slice("=", 1))
	CasinoGame.test_seed = sd
	seed(sd)
	print("INFO  casino seed %d" % sd)
	create_timer(480.0).timeout.connect(func():
		print("FAIL  timed out")
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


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
	await process_frame


func _forge() -> GDScript:
	## Loaded at run time: naming the class here would compile it before the
	## autoloads exist.
	return load("res://scripts/forge_page.gd")


func _disk_chips() -> float:
	var t := FileAccess.get_file_as_string("user://save.json")
	var d = JSON.parse_string(t)
	if typeof(d) != TYPE_DICTIONARY:
		return -1.0
	return float(d.get("casino", {}).get("chips", -1.0))


func _shot(name: String) -> void:
	if out == "":
		return
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _small_buttons(page: Control) -> Array:
	var bad: Array = []
	var view := Rect2(Vector2.ZERO, Vector2(390, 844))
	for b in page.find_children("*", "BaseButton", true, false):
		var bb := b as BaseButton
		if not bb.is_visible_in_tree() or bb.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := bb.get_global_rect()
		if not view.intersects(r):
			continue
		if r.size.x < 47.5 or r.size.y < 47.5:
			bad.append("%s %dx%d" % [bb.text if bb.text != "" else bb.name, int(r.size.x), int(r.size.y)])
	return bad


func _settle(sp) -> void:
	var guard := 0
	while sp._busy and guard < 600:
		sp._on_spin_pressed()   # tap to hurry
		await create_timer(0.05).timeout
		guard += 1


func _double_tap(p: Vector2) -> int:
	## Two quick taps on the same spot (about 50 ms apart), as a thumb does.
	## Returns how far apart the two taps landed, in real ms: the game's
	## double-tap guard is real time, so on a loaded machine a gap past it is
	## a second tap, not a double tap, and the check tries again.
	_ev_button(p, true)
	await process_frame
	var t1 := Time.get_ticks_msec()   # before the first release: the guard starts no earlier
	_ev_button(p, false)
	await process_frame
	await process_frame
	_ev_button(p + Vector2(2, 1), true)
	await process_frame
	_ev_button(p + Vector2(2, 1), false)
	var gap := Time.get_ticks_msec() - t1
	await process_frame
	return gap


func _run() -> void:
	if OS.get_cmdline_user_args().size() > 0 and not OS.get_cmdline_user_args()[0].begins_with("--"):
		out = OS.get_cmdline_user_args()[0]   # a folder for pictures (not --seed=N)
	var g = root.get_node("Game")
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g.sim_time = -1.0
	var keep_motion: bool = g.reduce_motion
	g.reduce_motion = false   # a setting, so it survives resets: pin it for this test
	root.size = Vector2i(390, 844)   # the phone's screen in game units (as fit_test)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.6).timeout
	g.streak_unseen = []
	g.away_unseen = false
	g.counters["rivals"] = 10
	var kit = root.get_node("Kit")
	while kit.close_top():
		await create_timer(0.3).timeout
	g.cash = 5.0e8
	g.open_business("shop", "Forge Test")
	g.biz["shop"]["units"] = 20
	g.recalc()
	g.grant_node("u_casino")
	_ok(g.casino_open(), "casino opens")
	_ok(g.buy_chips(4.0e5), "chips bought")
	main.show_page(3)
	await create_timer(0.6).timeout
	main.push(_forge().new("forge"))
	await create_timer(1.2).timeout
	var sp = main._stack.back()
	_ok(sp.get_script() == _forge(), "Sun Forge opens")
	await _shot("forge_idle")
	var bad: Array = _small_buttons(sp)
	_ok(bad.is_empty(), "every button is 48 px or more %s" % str(bad))
	_ok(sp._spin_b.get_global_rect().end.y < 844.0 - 100.0, "Spin sits above the bottom bar without scrolling (%.0f)" % sp._spin_b.get_global_rect().end.y)
	var vw: float = root.get_visible_rect().size.x
	var gr: Rect2 = sp._grid.get_global_rect()
	_ok(gr.position.x >= 0.0 and gr.end.x <= vw + 0.5 and gr.size.x >= sp._grid.CELL * 6.0 + sp._grid.PAD * 2.0, "the 6 x 5 grid fits the screen (%.0f of %.0f px)" % [gr.size.x, vw])
	# The ladder never offers more than the max bet, with or without ante.
	sp._bet_i = sp._ladder.size() - 1
	sp._refresh_bet()
	_ok(sp.stake() <= g.casino_max_bet() + 0.001, "top stake %s within max %s" % [g.money_short(sp.stake()), g.money_short(g.casino_max_bet())])
	sp._step_bet(1)
	_ok(sp.stake() <= g.casino_max_bet() + 0.001, "+ can't pass the table limit")
	sp.set_ante(true)
	_ok(sp.stake() <= g.casino_max_bet() + 0.001, "with the ante on, the stake still stays within the limit")
	sp.set_ante(false)
	sp._bet_i = maxi(0, sp._ladder.size() - 6)
	sp._refresh_bet()
	# Ante: +25% on the stake.
	var b0: float = sp.bet()
	sp.set_ante(true)
	_ok(sp.ante and absf(sp.stake() - sp.bet() * 1.25) < 1e-6 and absf(sp.bet() - b0) < 1e-6, "ante raises the stake by 25%% (%s to %s)" % [g.money_short(b0), g.money_short(sp.stake())])
	# A real tap on Spin with the ante on: the stake goes, the win comes.
	var before: float = g.chips()
	var st: float = sp.stake()
	var prev_last: Dictionary = sp._last
	await _wobble_tap(sp._spin_b.get_global_rect().get_center())
	await process_frame
	_ok(sp._last != prev_last, "a wobbly tap on Spin spins")
	var res: Dictionary = sp._last
	var paid := float(res.get("paid", 0.0))
	_ok(absf(g.chips() - (before - st + paid)) < 0.01, "chips change by exactly -stake + win (%s, %s)" % [g.money_short(st), g.money_short(paid)])
	_ok(bool(res.get("ante", false)) and absf(float(res["stake"]) - st) < 1e-6, "the round was played with the ante")
	await _settle(sp)
	sp.set_ante(false)
	# A fast double tap on SPIN: one spin, one charge, and the tumbles aren't skipped.
	var dt_ok := false
	var dt_gap := 0
	for attempt in 3:
		await create_timer(0.3).timeout
		var dt0: float = g.chips()
		var dt_st: float = sp.stake()
		dt_gap = await _double_tap(sp._spin_b.get_global_rect().get_center())
		var dt_paid := float(sp._last.get("paid", 0.0))
		dt_ok = absf(g.chips() - (dt0 - dt_st + dt_paid)) < 0.01 and sp._busy and not sp._fast
		await _settle(sp)
		if dt_gap < sp.SKIP_HOLD_MS:
			break
	_ok(dt_ok and dt_gap < sp.SKIP_HOLD_MS, "SPIN tapped twice spins once and doesn't skip the tumbles (taps %d ms apart)" % dt_gap)
	# STOP AUTO tapped twice in the gap between autospins: autoplay ends, no extra spin.
	var st_ok := false
	var st_gap := 0
	for attempt in 3:
		await create_timer(0.3).timeout
		sp.auto_on = true   # (as between two autospins)
		sp.auto_left = 5
		sp._update_buttons()
		var st0: float = g.chips()
		var st_last: Dictionary = sp._last
		st_gap = await _double_tap(sp._spin_b.get_global_rect().get_center())
		st_ok = not sp.auto_on and not sp._busy and sp._last == st_last and absf(g.chips() - st0) < 0.01
		if st_gap < CasinoGame.TAP_HOLD_MS:
			break
		await _settle(sp)
	_ok(st_ok and st_gap < CasinoGame.TAP_HOLD_MS, "STOP AUTO tapped twice ends autoplay and spins nothing (taps %d ms apart)" % st_gap)
	# Saved before the grid moves: spin, then read the disk in the same frame.
	var started: bool = sp.spin()
	var busy: bool = sp._busy
	var disk := _disk_chips()
	_ok(started and busy and absf(disk - g.chips()) < 0.01, "the result is saved while the grid still moves (%.2f vs %.2f)" % [disk, g.chips()])
	_ok(float(sp._last.get("paid", 0.0)) <= g.casino_max_back(float(sp._last["stake"])) + 0.01 and float(sp._last["x"]) <= ForgeMath.MAX_WIN_X + 1e-6, "win within the caps")
	await _settle(sp)
	await _win_limit(sp, g)
	# Buy free spins: BUY_X times the bet, the whole feature paid at once.
	# 1.11.x: it plays for the jackpot like a spin of its price (here a
	# forced roll wins, paid when the round ends), its win pays the share,
	# and its spins (15, 20 or 25, sigils to match) are decided at the buy.
	sp._bet_i = maxi(0, sp._ladder.size() - 8)
	sp._refresh_bet()
	var bb: float = sp.bet()
	var c0: float = g.chips()
	var jn0 := int(g.counters.get("jp_n", 0))
	var bn0 := int(g.counters.get("buy_n", 0))
	g.jp_force = 1
	var bought: bool = sp.buy_now()
	var forced_left: int = g.jp_force
	g.jp_force = 0
	var br: Dictionary = sp._last
	_ok(bought and bool(br.get("bought", false)), "buy free spins goes through")
	var bpaid := float(br.get("paid", 0.0))
	_ok(absf(g.chips() - (c0 - bb * ForgeMath.BUY_X + bpaid)) < 0.01, "it costs %sx the bet (%s) and pays the worked-out feature (%s) at once" % [str(ForgeMath.BUY_X), g.money_short(bb * ForgeMath.BUY_X), g.money_short(bpaid)])
	var bn := int(br.get("free_spins", 0))
	var bk := ForgeMath.BUY_SPINS.find(bn)
	_ok(absf(bpaid - minf(float(br["total"]) * (1.0 - Data.JP_TRIM), g.casino_max_back(bb * ForgeMath.BUY_X))) < 0.01 and bk >= 0 and (br["feature"]["spins"] as Array).size() >= bn and int(br["spin"]["sigils"]) == 4 + bk and float(br["sigil_x"]) == float(ForgeMath.SIGIL_PAY[4 + bk]), "the feature has its %d+ spins, %d sigils land and pay, the total pays the jackpot share" % [bn, 4 + bk])
	_ok(int(g.counters.get("buy_n", 0)) == bn0 + 1, "the spins were decided at the buy (counted)")
	_ok(forced_left == 0 and g.jackpot_pending() > 0.0 and int(g.counters.get("jp_n", 0)) == jn0 + 1, "a bought feature rolls for the jackpot like a spin of its price")
	var jp_due: float = g.jackpot_pending()
	# The Bonus pill shows the buy's price at this bet.
	var price_l: Label = sp._buy_b.get_meta("bonus_price")
	_ok(price_l.text == g.money_short(sp.math.buy_cost(sp.bet())), "the Bonus pill shows the price (%s)" % price_l.text)
	_ok(absf(_disk_chips() - g.chips()) < 0.01, "the feature's pay is on disk before it plays")
	_ok(absf(sp._net_k * float(br["total"]) - bpaid) < 0.01, "every amount the forge shows is scaled to what it paid (%.4f)" % sp._net_k)
	if out != "":
		await create_timer(2.6).timeout   # into the free spins
		await _shot("forge_free_spins")
	await _settle(sp)
	await create_timer(0.8).timeout
	_ok(sp.status.win_l.text == g.money_short(bpaid + jp_due) and g.jackpot_pending() <= 0.0, "after free spins the win shown is what the round paid, its jackpot too (%s, paid %s + %s)" % [sp.status.win_l.text, g.money_short(bpaid), g.money_short(jp_due)])
	# 1.11.x: autoplay lands free spins: it stops, the card says what getting
	# there cost, and the feature waits for Start free spins.
	var fsd := -1
	for k in range(1, 30000):
		var fm := ForgeMath.new(k)
		if int(fm.grid_spin("base", false)["sigils"]) >= 4:
			fsd = k
			break
	_ok(fsd > 0, "a seed whose first spin wins free spins (%d)" % fsd)
	if fsd > 0:
		sp._bet_i = maxi(sp._ladder.find(1.0), 0)
		sp._refresh_bet()
		sp.math.rng.seed = fsd
		sp._start_auto(CasinoGame.AUTO_TILL_FREE)
		var t1 := Time.get_ticks_msec()
		while not sp.free_card_up() and Time.get_ticks_msec() - t1 < 20000:
			await create_timer(0.05).timeout
		await create_timer(1.5).timeout
		var card_t := ""
		if sp.free_card_up():
			for l in sp._free_card.find_children("*", "Label", true, false):
				card_t += (l as Label).text + " | "
		_ok(sp.free_card_up() and not sp.auto_on and sp._free_wait and not sp._grid.in_feature() and card_t.begins_with("Free spins!") and card_t.contains("Bet " + g.money_short(sp.stake())), "autoplay stops on free spins, they wait, the card says the cost (%s)" % card_t)
		sp._on_spin_pressed()   # Spin starts them too
		await create_timer(0.3).timeout
		_ok(not sp.free_card_up() and not sp._free_wait, "Spin starts the waiting free spins")
		await _settle(sp)
	# The ante blocks the buy.
	sp.set_ante(true)
	_ok(not sp.buy_now(), "no buying free spins with the ante on")
	sp.set_ante(false)
	# Screenshots of a tumble win with orbs and of a big win banner.
	if out != "":
		var m = ForgeMath.new(31)
		var pick := {}
		for i in range(4000):
			var r: Dictionary = m.base_spin(1.0, false, true)
			if int(r["mult"]) > 0 and (r["spin"]["steps"] as Array).size() >= 3 and float(r["tumble_x"]) >= 1.0:
				pick = r
				break
		sp._grid._big_life = 0.0
		sp._grid._banner_life = 0.0
		sp._grid._labels = []
		if not pick.is_empty():
			var stp: Dictionary = (pick["spin"]["steps"] as Array)[0]
			await sp._grid.drop_in(stp, true)
			sp._grid.show_wins(stp["wins"], g.casino_net(sp.bet()), false)
			sp._head.text = "TUMBLE WIN " + g.money_short(g.casino_net(float(stp["x"]) * sp.bet()))
			await create_timer(0.35).timeout
			await _shot("forge_tumble_win")
			await create_timer(1.4).timeout
		sp._grid.big_win("MEGA WIN", sp.bet() * 42.0, true)
		sp._win_l.text = g.money_short(sp.bet() * 42.0)
		await create_timer(0.2).timeout
		await _shot("forge_big_win")
		await create_timer(2.8).timeout
	# Autoplay stops when the page closes.
	sp._start_auto(25)
	await create_timer(0.3).timeout
	_ok(sp.is_auto(), "autoplay runs")
	main.pop()
	await create_timer(0.5).timeout
	_ok(not sp.is_auto() if is_instance_valid(sp) else true, "autoplay stops when you leave the machine")
	await create_timer(3.0).timeout
	var chips_b: float = g.chips()
	await create_timer(3.0).timeout
	_ok(absf(g.chips() - chips_b) < 0.01, "no more spins after leaving")
	# Less motion: a spin plays out almost at once.
	g.reduce_motion = true
	main.push(_forge().new("forge"))
	await create_timer(1.0).timeout
	var rp = main._stack.back()
	rp._bet_i = 0
	rp._refresh_bet()
	var tries := 0
	var quick := true
	while tries < 6:
		rp.spin()
		var waited := 0
		while rp._busy and waited < 200:
			await process_frame
			waited += 1
		if (rp._last.get("feature", {}) as Dictionary).is_empty() and waited > 150:
			quick = false
		tries += 1
	_ok(quick, "with Less motion a spin ends within a few frames")
	g.reduce_motion = false
	await _settle(rp)
	# The end card of a bought feature totals what was paid, sigils and all.
	g.casino["chips"] = 4.0e5
	rp.refresh()
	rp._bet_i = 0
	rp._refresh_bet()
	_ok(rp.buy_now(), "a buy for the end card")
	await _settle(rp)
	var shown: float = rp._bonus_sum._won if rp._bonus_sum != null else -1.0
	_ok(absf(shown - float(rp._last["paid"])) < 0.01, "the free spins card's total is what the buy paid (%s, paid %s)" % [g.money_short(shown), g.money_short(float(rp._last["paid"]))])
	# Buy bonus stops autoplay: it spun on behind the card and ate the buy.
	rp.auto_on = true
	rp.auto_left = 25
	rp._on_buy()
	_ok(not rp.auto_on, "opening Buy bonus stops autoplay")
	await create_timer(0.3).timeout
	while kit.close_top():
		await create_timer(0.3).timeout
	# A Casino night: the rules sheet names no jackpot.
	g.casino["night"] = 2
	g.casino["night_given"] = 1000.0
	g.casino["chips"] = 1000.0
	rp._show_info()
	await create_timer(0.5).timeout
	var said := ""
	for l in kit.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion():
			said += (l as Label).text + " | "
	_ok(said.contains("Forge sigil") and not said.contains("Jackpot "), "night: Sun Forge's rules name no jackpot")
	_ok(said.contains("A win with an orb is paid times the total."), "the rules say which free spin wins the total multiplies")
	while kit.close_top():
		await create_timer(0.3).timeout
	g.casino["night"] = 0
	# Not enough chips: no spin, nothing taken.
	g.casino["chips"] = 0.0
	rp.refresh()
	var c_none: float = g.chips()
	_ok(not rp.spin() and g.chips() == c_none, "with no chips Spin does nothing")
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.5).timeout
	g.reset_game(true)
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g.reduce_motion = keep_motion
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


class RichForge extends ForgeMath:
	## The machine's own spins, thrown again until one wins at least 3 bets.
	func base_spin(b: float, with_ante := false, record := true) -> Dictionary:
		var r: Dictionary = super.base_spin(b, with_ante, record)
		while float(r["x"]) < 3.0 or int(r["free_spins"]) > 0:
			r = super.base_spin(b, with_ante, record)
		return r


func _win_limit(sp, g) -> void:
	## A win over the limit, forced: it pays the limit and the bet, never more.
	var cap: float = g.casino_max_win()
	var chips0: float = g.chips()
	var math0 = sp.math
	var ladder0: Array = sp._ladder
	var bet_i0: int = sp._bet_i
	g.casino["chips"] = cap * 100.0
	sp.math = RichForge.new()
	sp._ladder = [cap]   # a bet as big as the limit
	sp._bet_i = 0
	var st: float = sp.stake()
	var before: float = g.chips()
	var spun: bool = sp.spin()
	var paid := float(sp._last.get("paid", 0.0))
	_ok(spun and float(sp._last["total"]) * (1.0 - Data.JP_TRIM) > g.casino_max_back(st) and paid <= g.casino_max_back(st) + 0.01, "a forced win over the limit stays within it (bet %s, won %s, paid %s)" % [g.money(st), g.money(float(sp._last["total"])), g.money(paid)])
	_ok(absf(paid - g.casino_max_back(st)) < 0.01 and absf(g.chips() - (before - st + paid)) < 0.01, "it pays the limit with the bet on top, chips exact")
	await _settle(sp)
	sp.math = math0
	# A bet over half your chips is played as paid (the page once rebuilt its
	# bets from the chips left while the stake was taken).
	for have in [1.0e6, 1.5e6]:
		g.casino["chips"] = have
		sp.refresh()
		sp._bet_i = sp._ladder.find(1.0e6)
		sp._last_refresh_ms = -100000   # the stake's own change redraws the page at once
		spun = sp.spin()
		var took: float = have + float(sp._last["paid"]) - g.chips()
		_ok(spun and absf(took - 1.0e6) < 0.01 and absf(float(sp._last["bet"]) - 1.0e6) < 0.01, "a bet of £1M from %s chips is played as paid (took %s, played %s)" % [g.money_short(have), g.money_short(took), g.money_short(float(sp._last["bet"]))])
		await _settle(sp)
	g.casino["chips"] = chips0
	sp._ladder = ladder0
	sp._bet_i = bet_i0
	sp._refresh_bet()
