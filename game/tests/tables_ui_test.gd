extends SceneTree
## Roulette, blackjack and Sic Bo, played with real (wobbly) taps:
##   printf '[input_devices]\n\npointing/emulate_touch_from_mouse=true\n' > override.cfg
##   $G --headless --path . -s res://tests/tables_ui_test.gd [-- <screenshot folder>]
##   rm override.cfg
## Checks money is exact, every stake is saved before the animation ends,
## the table limit holds, and leaving mid-hand settles the hand. On the felt:
## chips stack where they are tapped, the typed total puts its amount on the
## table, and "No more bets" shows before the result, never eating a tap.

var fails := 0
var checked_n := 0
var out := ""
var main
var g


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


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
	await create_timer(0.3).timeout


func _tap(c: Control) -> void:
	await _wobble_tap(c.get_global_rect().get_center())


func _shot(name: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await create_timer(0.5).timeout
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _saved_chips() -> float:
	var d = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	if typeof(d) != TYPE_DICTIONARY or not d.has("casino"):
		return -1.0
	return float(d["casino"].get("chips", -1.0))


func _won() -> float:
	return float(g.counters.get("casino_won", 0.0))


func _check_targets(root_c: Control, list_out: Array) -> void:
	if root_c == null:
		return
	var list: Array = root_c.find_children("*", "BaseButton", true, false)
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
			list_out.append("%s %dx%d [%s]" % [bb.name, int(r.size.x), int(r.size.y), bb.text])


func _run() -> void:
	if OS.get_cmdline_user_args().size() > 0 and not OS.get_cmdline_user_args()[0].begins_with("--"):
		out = OS.get_cmdline_user_args()[0]   # a folder for pictures (not --seed=N)
	g = root.get_node("Game")
	root.size = Vector2i(390, 844)   # the phone's screen in game units (as fit_test)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.8).timeout
	# Set everything after the game has loaded, so nothing from the save file
	# (settings such as Less motion included) leaks in.
	g.reset_game(true)
	g.reduce_motion = false
	g.counters["rivals"] = 10
	g.cash = 5.0e6
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	_ok(g.tables_open(), "casino and tables open")
	g.buy_chips(2.0e6)
	g.streak_unseen = []
	g.away_unseen = false
	var kit = root.get_node("Kit")
	while kit.close_top():
		await create_timer(0.3).timeout
	main.show_page(3)
	await create_timer(0.6).timeout
	await _roulette(kit)
	await _roulette_felt(kit)
	await _blackjack(kit)
	await _blackjack_felt(kit)
	await _sicbo(kit)
	await _table_edges(kit)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _show_cell(rp, key: String) -> Button:
	rp.show_bet(key)   # the tab that holds it
	await process_frame
	var b: Button = rp._cells[key]
	var sc: ScrollContainer = rp._mat_scroll
	sc.scroll_vertical = int(maxf(0.0, b.position.y - 40.0))
	await process_frame
	await process_frame
	return b


func _roulette(kit) -> void:
	main.push(load("res://scripts/roulette_page.gd").new())
	await create_timer(1.2).timeout
	var rp = main._stack.back()
	_ok(rp.get_script().resource_path.ends_with("roulette_page.gd"), "roulette opens")
	var chip: float = rp._chip
	var c17: Button = await _show_cell(rp, "straight:17")
	await _tap(c17)
	var cred: Button = await _show_cell(rp, "red")
	await _tap(cred)
	_ok(rp._bets.has("straight:17") and rp._bets.has("red") and absf(rp._table_total() - chip * 2.0) < 0.01, "wobbly taps put a chip on 17 and on Red (%s)" % str(rp._bets.keys()))
	# Each tab fits its felt: no scrolling, so no wobbly taps.
	var sc: ScrollContainer = rp._mat_scroll
	var fits := true
	for key in ["straight:17", "red"]:
		rp.show_bet(key)
		await process_frame
		await process_frame
		fits = fits and rp._mat.size.y <= sc.size.y + 1.0 and not sc.get_v_scroll_bar().visible
	_ok(fits, "both roulette tabs fit with no scrolling (mat %d, felt %d)" % [int(rp._mat.size.y), int(sc.size.y)])
	# Wave 4: turned sideways and back, the number mat keeps its cells (a larger
	# old minimum clamped the new size, so cells overlapped and stayed broken).
	rp.show_bet("straight:17")
	await process_frame
	var w17: float = rp._cells["straight:17"].size.x
	root.size = Vector2i(844, 390)
	await create_timer(0.6).timeout
	root.size = Vector2i(390, 844)
	await create_timer(0.6).timeout
	_ok(absf(rp._cells["straight:17"].size.x - w17) < 1.0, "roulette: after turning sideways and back the cells are their size again (%.1f, was %.1f)" % [rp._cells["straight:17"].size.x, w17])
	_ok(rp._tabs._buttons[0].text.find(g.money_short(chip)) >= 0 and rp._tabs._buttons[1].text.find(g.money_short(chip)) >= 0, "each tab shows the chips on it (%s | %s)" % [rp._tabs._buttons[0].text, rp._tabs._buttons[1].text])
	# A drag on the mat places nothing.
	sc.scroll_vertical = 0
	await process_frame
	var n_bets: int = rp._bets.size()
	var p0: Vector2 = sc.get_global_rect().get_center() + Vector2(0, 40)
	_ev_button(p0, true)
	await process_frame
	for k in range(1, 10):
		_ev_move(p0 - Vector2(0, k * 12), Vector2(0, -12))
		await process_frame
	_ev_button(p0 - Vector2(0, 108), false)
	await create_timer(0.4).timeout
	_ok(rp._bets.size() == n_bets and absf(rp._table_total() - chip * 2.0) < 0.01, "dragging on the mat places no chip")
	# The table limit holds, however many chips you tap.
	var mx: float = g.casino_max_bet()
	for i in 60:
		rp._place("straight:5", "straight", 5)
	_ok(rp._table_total() <= mx + 0.001, "the table never goes over the limit (%s of %s)" % [g.money(rp._table_total()), g.money(mx)])
	# Undo and Clear with real taps (a covered or unwired button fails here).
	var n_undo: int = rp._bets.size()
	var t_undo: float = rp._table_total()
	await _tap(rp._undo_b)
	_ok(rp._table_total() < t_undo - 0.001 or rp._bets.size() < n_undo, "roulette: a real tap on Undo takes the last chip back (%s, was %s)" % [g.money(rp._table_total()), g.money(t_undo)])
	await _tap(rp._clear_b)
	_ok(rp._bets.is_empty() and rp._table_total() < 0.001, "roulette: a real tap on Clear empties the table")
	await process_frame
	await _tap(await _show_cell(rp, "straight:17"))
	await _tap(await _show_cell(rp, "red"))
	await _tap(await _show_cell(rp, "dozen:2"))
	sc.scroll_vertical = 0
	await process_frame
	await _shot("40_roulette_bets")
	var small: Array = []
	checked_n = 0
	_check_targets(rp, small)
	_ok(small.is_empty() and checked_n > 20, "every roulette button is at least 48 px (%d checked) %s" % [checked_n, str(small.slice(0, 6))])
	# Spin: the stake and the result are saved before the ball settles.
	var before: float = g.chips()
	var won0 := _won()
	var total: float = rp._table_total()
	# Read the file in the same frame as the press: the ball is still rolling.
	rp._spin_b.pressed.emit()
	var file_now := _saved_chips()
	var spinning: bool = rp._spinning
	var paid := _won() - won0
	var status_t: String = rp._status.text
	var saved_ok: bool = absf(file_now - (before - total + paid)) < 0.01
	_ok(spinning and saved_ok, "stake and result are saved before the ball settles (file %.2f)" % file_now)
	_ok(rp.is_busy(), "roulette: busy while the ball runs (the rail waits)")
	_ok(status_t.find(g.money(before - total)) >= 0, "the chips shown wait for the ball (%s vs %s)" % [status_t.replace("\n", " "), g.money(before - total)])
	await create_timer(2.0).timeout
	await _shot("40b_roulette_spin")   # the wheel over the mat
	await create_timer(3.4).timeout
	_ok(not rp._spinning and rp._history.size() == 1, "the ball settles and the number joins the history")
	_ok(absf(g.chips() - (before - total + paid)) < 0.01, "chips are exactly before - stake + paid (%s, paid %s)" % [g.money(g.chips()), g.money(paid)])
	await _shot("41_roulette_result")
	# Rebet puts the same bets back; Less motion spins at once.
	await _tap(rp._again_b)
	_ok(absf(rp._table_total() - total) < 0.01, "Rebet puts the last bets back")
	g.reduce_motion = true
	var b2: float = g.chips()
	var w2 := _won()
	rp._on_spin()
	await process_frame
	_ok(not rp._spinning and absf(g.chips() - (b2 - total + (_won() - w2))) < 0.01, "with Less motion the result shows at once")
	# The Spin button itself, with a real tap (above it is pressed from code,
	# to read the save in the same frame).
	await _tap(rp._again_b)
	var b3: float = g.chips()
	var w3 := _won()
	var h3: int = rp._history.size()
	await _tap(rp._spin_b)
	_ok(rp._history.size() == h3 + 1 and absf(g.chips() - (b3 - total + (_won() - w3))) < 0.01, "roulette: a real tap on Spin spins once, chips exact")
	g.reduce_motion = false
	main.pop()
	await create_timer(0.6).timeout


func _play_by_strategy(bp) -> void:
	## Plays the hand on the table with basic strategy, through the buttons.
	var guard := 0
	while bp._bj.phase == "player" and guard < 12:
		guard += 1
		var h: Dictionary = bp._bj.current_hand()
		# As the game's own hint: only a move the chips can still pay for (a
		# double after a split was refused, and the hand waited for ever).
		var can_pay: bool = float(h["bet"]) <= g.chips() + 0.001
		var mv := BlackjackMath.basic_strategy(h["cards"], bp._bj.dealer_up(), can_pay and bp._bj.can_double(), can_pay and bp._bj.can_split())
		var b: Button = {"hit": bp._hit_b, "stand": bp._stand_b, "double": bp._double_b, "split": bp._split_b}[mv]
		bp._hold_until = 0   # deliberate moves, not a double tap
		b.pressed.emit()
		await process_frame


func _blackjack(kit) -> void:
	main.show_page(3)
	await create_timer(0.4).timeout
	main.push(load("res://scripts/blackjack_page.gd").new())
	await create_timer(1.2).timeout
	var bp = main._stack.back()
	_ok(bp.get_script().resource_path.ends_with("blackjack_page.gd"), "blackjack opens")
	# Bet with a real tap on a chip, then deal with a real tap.
	var bet0: float = bp._bet
	var chip_b: Control = bp._chip_row.get_child(0)
	await _tap(chip_b)
	_ok(bp._bet > bet0, "tapping a chip adds to the bet")
	var before: float = g.chips()
	var won0 := _won()
	bp._bj = FixedCards.new(["10", "7", "6", "10"])   # 16 against a 7: a hand to play, never over at the deal
	bp._deal_b.pressed.emit()
	var deal_file := _saved_chips()
	var bet: float = bp._staked
	var deal_saved: bool = absf(deal_file - (before - bet + (_won() - won0))) < 0.01
	_ok(bet > 0.0 and deal_saved, "the bet is taken and saved at the deal")
	await create_timer(1.0).timeout
	await _shot("42_blackjack_hand")
	var small: Array = []
	checked_n = 0
	_check_targets(bp, small)
	_ok(bp._bj.phase == "player" and small.is_empty() and checked_n >= 5, "every blackjack button is at least 48 px (%d checked) %s" % [checked_n, str(small.slice(0, 6))])
	# One real tap on the strategy's move, then the rest by strategy.
	var h: Dictionary = bp._bj.current_hand()
	var mv := BlackjackMath.basic_strategy(h["cards"], bp._bj.dealer_up(), bp._bj.can_double(), bp._bj.can_split())
	await _tap({"hit": bp._hit_b, "stand": bp._stand_b, "double": bp._double_b, "split": bp._split_b}[mv])
	await _play_by_strategy(bp)
	await create_timer(2.0).timeout
	_ok(bp._bj.is_over() and bp._settled, "the hand plays out through the buttons")
	_ok(absf(g.chips() - (before - bp._staked + bp._paid)) < 0.01, "money is exact: before - stakes + payout (staked %s, paid %s)" % [g.money(bp._staked), g.money(bp._paid)])
	await create_timer(3.0).timeout   # let any toast leave the picture
	await _shot("43_blackjack_result")
	# Many hands by strategy (Less motion, quick): money exact every hand, and
	# doubles and splits charge their extra stake at the tap.
	g.reduce_motion = true
	var doubles := 0
	var splits := 0
	var exact := true
	var extra_ok := true
	for i in 400:
		if doubles > 0 and splits > 0 and i > 60:
			break
		while bp._revealing:   # Deal waits for the last hand's cards
			await process_frame
		var b0: float = g.chips()
		bp._on_deal()
		var s0: float = g.chips()
		var guard := 0
		while bp._bj.phase == "player" and guard < 12:
			guard += 1
			var hh: Dictionary = bp._bj.current_hand()
			var m := BlackjackMath.basic_strategy(hh["cards"], bp._bj.dealer_up(), bp._bj.can_double(), bp._bj.can_split())
			var c_before: float = g.chips()
			var hand_bet := float(hh["bet"])
			var was_last: bool = bp._bj.hands.size() == 1 or bp._bj.active == bp._bj.hands.size() - 1
			bp._hold_until = 0   # these are deliberate moves, not a double tap
			match m:
				"double":
					bp._double_b.pressed.emit()
					doubles += 1
					# Unless the double ended the hand (then the payout lands too).
					if not bp._bj.is_over() and absf(c_before - g.chips() - hand_bet) > 0.01:
						extra_ok = false
				"split":
					bp._split_b.pressed.emit()
					splits += 1
					if not bp._bj.is_over() and absf(c_before - g.chips() - hand_bet) > 0.01:
						extra_ok = false
				"hit":
					bp._hit_b.pressed.emit()
				_:
					bp._stand_b.pressed.emit()
			var _unused = was_last
		await process_frame
		if absf(g.chips() - (b0 - bp._staked + bp._paid)) > 0.01 or (s0 > b0 and not bp._bj.is_over()):
			if exact:
				print("  first mismatch: before %.2f after %.2f staked %.2f paid %.2f phase %s over %s" % [b0, g.chips(), bp._staked, bp._paid, bp._bj.phase, bp._settled])
			exact = false
	_ok(exact, "money exact over many hands")
	_ok(doubles > 0 and splits > 0 and extra_ok, "doubles (%d) and splits (%d) take their extra stake at the tap" % [doubles, splits])
	# Leaving mid-hand stands on what's left and pays it out.
	var left := false
	for i in 40:
		while bp._revealing:
			await process_frame
		var bl: float = g.chips()
		bp._on_deal()
		if bp._bj.phase != "player":
			continue
		var bj_obj = bp._bj
		var after_deal: float = g.chips()
		var w0 := _won()
		main.pop()
		await create_timer(0.8).timeout
		var res: Dictionary = bj_obj.result()
		var expect: float = minf(float(res["payout_total"]), g.casino_max_back(float(res["staked_total"])))   # blackjack is outside the jackpot: paid in full
		_ok(bj_obj.is_over() and absf(_won() - w0 - expect) < 0.01 and absf(g.chips() - (after_deal + expect)) < 0.01 and after_deal < bl, "leaving mid-hand stands and pays it out (%s)" % g.money(expect))
		left = true
		break
	_ok(left, "found a hand to leave in the middle of")
	await _bj_win_limit()
	g.reduce_motion = false
	await _double_taps_bj()
	await _double_taps_roulette()


func _double_tap(c: Control) -> int:
	## Two quick taps on the same spot (about 50 ms apart), as a thumb does.
	## Returns how far apart they landed in real ms: the game's double-tap
	## guard is real time, so on a loaded machine a gap past it is a second
	## tap, not a double tap, and the check tries again.
	var p := c.get_global_rect().get_center()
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


func _bets() -> float:
	return float(g.counters.get("casino_bet", 0.0))


func _double_taps_bj() -> void:
	## Deal twice deals one hand (no Hit or Stand on it); Stand twice ends the
	## hand without dealing the next one (Deal sits under the same thumb).
	main.push(load("res://scripts/blackjack_page.gd").new())
	await create_timer(1.0).timeout
	var bp = main._stack.back()
	var dealt := false
	var stood := false
	var gap := 0
	for i in 30:
		while bp._revealing:
			await process_frame
		while bp._bj.phase == "player":   # a hand left from a try that came too slow
			bp._hold_until = 0
			bp._stand_b.pressed.emit()
			await process_frame
		await create_timer(0.4).timeout
		var b0 := _bets()
		gap = await _double_tap(bp._deal_b)
		if bp._bj.phase != "player" or gap >= CasinoGame.TAP_HOLD_MS:
			continue
		var n0: int = (bp._bj.hands[0]["cards"] as Array).size()
		dealt = n0 == 2 and absf(_bets() - b0 - bp._bet) < 0.01
		await create_timer(0.5).timeout
		var b1 := _bets()
		gap = await _double_tap(bp._stand_b)
		await create_timer(0.2).timeout
		stood = bp._bj.phase != "player" and absf(_bets() - b1) < 0.01
		if gap >= CasinoGame.TAP_HOLD_MS:
			continue
		break
	_ok(dealt and gap < CasinoGame.TAP_HOLD_MS, "blackjack: Deal tapped twice deals one hand and plays no move on it")
	_ok(stood and gap < CasinoGame.TAP_HOLD_MS, "blackjack: Stand tapped twice ends the hand and deals no new one (taps %d ms apart)" % gap)
	main.pop()
	await create_timer(0.8).timeout


func _double_taps_roulette() -> void:
	## Rebet becomes ×2 under the finger: a double tap only rebets.
	var rp = load("res://scripts/roulette_page.gd").new()
	main.push(rp)
	await create_timer(1.0).timeout
	rp._place("red", "red", null)
	var total: float = rp._table_total()
	g.reduce_motion = true
	rp._on_spin()
	g.reduce_motion = false
	await create_timer(0.5).timeout
	var gap := 0
	for attempt in 3:
		gap = await _double_tap(rp._again_b)
		if gap < CasinoGame.TAP_HOLD_MS:
			break
		rp._on_clear()   # too slow to be a double tap: clear and try again
		await create_timer(0.5).timeout
	_ok(absf(rp._table_total() - total) < 0.01 and gap < CasinoGame.TAP_HOLD_MS, "roulette: Rebet tapped twice puts the bets back once (%s, not %s; taps %d ms apart)" % [g.money(rp._table_total()), g.money(total * 2.0), gap])
	main.pop()
	await create_timer(0.6).timeout


func _sicbo(_kit) -> void:
	## Sic Bo on a phone: wobbly taps place chips, each tab fits with no
	## scrolling, every button is a thumb, and the roll is saved before the
	## dice show.
	main.show_page(3)
	await create_timer(0.4).timeout
	main.push(load("res://scripts/sicbo_page.gd").new())
	await create_timer(1.2).timeout
	var sp = main._stack.back()
	_ok(sp.get_script().resource_path.ends_with("sicbo_page.gd"), "sic bo opens")
	var chip: float = sp._chip
	await _tap(await _show_cell(sp, "small"))
	await _tap(await _show_cell(sp, "total:7"))
	_ok(sp._bets.has("small") and sp._bets.has("total:7") and absf(sp._table_total() - chip * 2.0) < 0.01, "sic bo: wobbly taps put a chip on Small and on 7 (%s)" % str(sp._bets.keys()))
	var sc: ScrollContainer = sp._mat_scroll
	var fits := true
	for t in sp.TAB_NAMES.size():
		sp._tabs.select(t)
		sp._layout()
		await process_frame
		await process_frame
		fits = fits and sp._mat.custom_minimum_size.y <= sc.size.y + 1.0
	_ok(fits, "sic bo: every tab fits with no scrolling (mat %d, felt %d)" % [int(sp._mat.custom_minimum_size.y), int(sc.size.y)])
	var small: Array = []
	checked_n = 0
	_check_targets(sp, small)
	_ok(small.is_empty() and checked_n > 10, "every sic bo button is at least 48 px (%d checked) %s" % [checked_n, str(small.slice(0, 6))])
	# Small, Big and any triple: one of them wins every roll, so the chips
	# left on the felt always have something to show.
	sp._place("big", "big", null)
	sp._place("any_triple", "any_triple", null)
	var before: float = g.chips()
	var won0 := _won()
	var total: float = sp._table_total()
	sp._roll_b.pressed.emit()
	var file_now := _saved_chips()
	var paid := _won() - won0
	_ok(sp._rolling and absf(file_now - (before - total + paid)) < 0.01, "sic bo: stake and result are saved before the dice show (file %.2f)" % file_now)
	_ok(sp.is_busy(), "sic bo: busy while the dice roll (the rail waits)")
	await create_timer(3.0).timeout
	_ok(not sp._rolling and absf(g.chips() - (before - total + paid)) < 0.01, "sic bo: chips are exactly before - stake + paid (%s, paid %s)" % [g.money(g.chips()), g.money(paid)])
	var shown := 0.0
	for k in sp._paid.keys():
		shown += float(sp._paid[k])
	_ok(paid > 0.0 and absf(shown - paid) < 0.01, "sic bo: the winning chips show what was paid (%s, paid %s)" % [g.money(shown), g.money(paid)])
	_ok(not sp.is_busy(), "sic bo: not busy once the dice rest and the chips have moved")
	await _shot("42_sicbo_result")
	await _tap(sp._again_b)
	_ok(absf(sp._table_total() - total) < 0.01, "sic bo: Rebet puts the last bets back")
	# The Roll button itself, with a real tap (above it is pressed from code,
	# to read the save in the same frame).
	var rb0 := _bets()
	await _tap(sp._roll_b)
	_ok(absf(_bets() - rb0 - total) < 0.01, "sic bo: a real tap on Roll rolls, the stake taken once")
	await create_timer(3.0).timeout
	main.pop()
	await create_timer(0.6).timeout


# ---- chips on the felt: the typed total, stacks, the croupier's calls ----------

func _type_bet(kit, pill: Control, amount: float) -> bool:
	## A real tap on the total beside the chips, then the amount typed into
	## "Your bet" and sent. False when no box opened.
	await _tap(pill)
	await create_timer(0.4).timeout
	var field: LineEdit = null
	for f in root.find_children("*", "LineEdit", true, false):
		if (f as LineEdit).is_visible_in_tree():
			field = f
	if field == null:
		return false
	field.text = str(int(amount))
	field.text_submitted.emit(field.text)
	await create_timer(0.5).timeout
	while kit.close_top():
		await create_timer(0.3).timeout
	return true


func _cell_under(rp, p: Vector2) -> String:
	for k in rp._cells.keys():
		var b: Button = rp._cells[k]
		if b.is_visible_in_tree() and b.get_global_rect().grow(-4.0).has_point(p):
			return String(k)
	return ""


func _roulette_felt(kit) -> void:
	main.show_page(3)
	await create_timer(0.4).timeout
	var rp = load("res://scripts/roulette_page.gd").new()
	main.push(rp)
	var called := ""
	for k in 12:   # (the old "Place your bets" came up half a second after the table)
		await create_timer(0.15).timeout
		called += rp._banner.showing()
	_ok(called == "", "roulette: no words over the felt as the table opens (%s)" % called)
	g.reduce_motion = false
	var chip: float = rp._chip
	# Stacks: four real taps on 17 make a stack four chips high; more taps
	# stop at the stack's height and add a count, the total stays exact.
	var c17: Button = await _show_cell(rp, "straight:17")
	for i in 4:
		await _tap(c17)
	await create_timer(0.5).timeout   # the last chip has landed
	var m17 = rp._marks["straight:17"]
	_ok(int(rp._bets["straight:17"]["n"]) == 4 and m17.n == 4 and m17.visible and absf(m17.amount - chip * 4.0) < 0.01, "roulette: four taps on 17 stack four chips (%d, shows %s)" % [m17.n, g.money(m17.amount)])
	_ok(absf(rp._table_total() - chip * 4.0) < 0.01 and rp._total_b._val.text == g.money_short(chip * 4.0), "roulette: the total beside the chips says what is on the table (%s)" % rp._total_b._val.text)
	var cred: Button = await _show_cell(rp, "red")
	await _tap(cred)
	c17 = await _show_cell(rp, "straight:17")
	for i in 3:
		await _tap(c17)
	await create_timer(0.5).timeout
	_ok(m17.n == 7 and absf(m17.amount - chip * 7.0) < 0.01 and absf(rp._table_total() - chip * 8.0) < 0.01, "roulette: seven chips on 17 and one on Red, the total exact (%s)" % g.money(rp._table_total()))
	var rise_5: float = rp.stack_rise(m17.r, 5)
	_ok(is_equal_approx(rp.stack_rise(m17.r, 7), rise_5) and rp.stack_rise(m17.r, 4) < rise_5, "roulette: a stack grows to %d chips high, then a count" % rp.STACK_MAX)
	await _tap(rp._undo_b)
	await create_timer(0.4).timeout
	_ok(m17.n == 6 and absf(rp._table_total() - chip * 7.0) < 0.01, "roulette: Undo takes one chip off the stack")
	# The typed total: the amount goes on the spot used last, as one stack.
	var typed := floorf(minf(g.casino_max_bet(), g.chips()) * 0.3 / 10.0) * 10.0
	var on_red: float = rp._bets["red"]["amount"]
	var opened: bool = await _type_bet(kit, rp._total_b, typed)
	await create_timer(0.5).timeout
	_ok(opened, "roulette: a tap on the total opens Your bet")
	_ok(absf(float(rp._bets["straight:17"]["amount"]) - typed) < 0.01 and absf(rp._table_total() - (typed + on_red)) < 0.01, "roulette: the typed amount goes on 17, the spot used last (%s on 17, %s in all)" % [g.money(float(rp._bets["straight:17"]["amount"])), g.money(rp._table_total())])
	_ok(m17.visible and absf(m17.amount - typed) < 0.01 and m17.n == rp.chip_count(typed, 0) and m17.n <= rp.STACK_MAX, "roulette: the typed bet stands as one stack of chips (%d high)" % m17.n)
	await _tap(rp._clear_b)
	cred = await _show_cell(rp, "red")
	await _tap(cred)
	await _type_bet(kit, rp._total_b, typed)
	_ok(absf(rp._table_total() - typed) < 0.01, "roulette: typed on an otherwise empty table, the table holds exactly that (%s)" % g.money(rp._table_total()))
	# The calls: "No more bets" across the felt once the spin starts, never
	# taking a tap, and gone when the result shows.
	var won0 := _won()
	var before: float = g.chips()
	var stake: float = rp._table_total()
	var h0: int = rp._history.size()
	await _tap(rp._spin_b)
	var b = rp._banner
	_ok(rp._spinning and b.visible and b.text == "No more bets" and b.mouse_filter == Control.MOUSE_FILTER_IGNORE and rp._history.size() == h0, "roulette: No more bets across the felt before the result")
	var w := 0
	while rp._spinning and w < 80:
		await create_timer(0.1).timeout
		w += 1
	_ok(not rp._spinning and rp._history.size() == h0 + 1 and b.showing() != "No more bets", "roulette: the result shows and No more bets is gone")
	_ok(absf(g.chips() - (before - stake + (_won() - won0))) < 0.01, "roulette: a typed bet pays like any other (chips exact)")
	# Then the felt is clear: nothing is said twice, and a chip lands at once.
	for k in 24:   # (the old second banner came 2.6 s after the result)
		await create_timer(0.15).timeout
		if b.showing() != "" and b.showing() != "No more bets":
			break
	_ok(not b.visible and b.showing() == "", "roulette: no words over the numbers once the result has shown (%s)" % b.showing())
	var at: Vector2 = b.get_global_rect().get_center()
	var key := ""
	for d in [Vector2.ZERO, Vector2(24, 0), Vector2(24, 12), Vector2(-24, -12)]:   # (the middle can fall between two cells)
		key = _cell_under(rp, at + d)
		if key != "":
			at += d
			break
	_ok(key != "", "roulette: a number sits where the banner was")
	if key != "":
		await _wobble_tap(at)
		_ok(rp._bets.has(key), "roulette: a tap there places a chip on %s" % key)
	await _shot("44_roulette_stacks")
	main.pop()
	await create_timer(0.6).timeout


func _table_edges(kit) -> void:
	## The chip tables at their edges: a full strip of numbers never widens the
	## page, an All in typed across spots spins, a table past the round's cap
	## says so before the spin.
	main.show_page(3)
	await create_timer(0.4).timeout
	var rp = load("res://scripts/roulette_page.gd").new()
	main.push(rp)
	await create_timer(1.2).timeout
	rp._history = [22, 0, 36, 17, 29, 8]
	rp._draw_history()
	rp._win_l.text = "22 black, some back and more"
	await process_frame
	await process_frame
	var shown := 0
	for p in rp._hist_box.get_children():
		if not p.is_queued_for_deletion() and p.visible:
			shown += 1
	var strip: Rect2 = rp._hist_box.get_global_rect()
	_ok(rp._top.get_combined_minimum_size().x < 270.0 and shown >= 1 and shown < 6 and strip.end.x <= rp._top.get_global_rect().end.x + 0.5 and strip.position.x >= rp._win_l.get_global_rect().end.x, "roulette: a long result and a full strip fit a narrow page (min %d, %d numbers)" % [int(rp._top.get_combined_minimum_size().x), shown])
	# All in, typed across spots, with chips so big a float sum rounds past them.
	var keep: float = g.chips()
	g.casino["chips"] = 1597485303878784.25
	for i in 40:   # deals until the sum of the stacks lands a hair over
		rp._bets = {}
		for j in 3:
			rp._typed("straight:%d" % (j + 1), floorf(g.chips() * (0.07 + 0.013 * i + 0.01 * j) * 25.0) / 100.0)
		rp._typed("red", g.chips())
		if rp._table_total() > g.chips() + 0.001:
			break
	var over: float = rp._table_total() - g.chips()
	g.reduce_motion = true
	var rounds: int = int(g.counters.get("casino_rounds", 0))
	await create_timer(0.7).timeout
	rp._on_spin()
	_ok(over > 0.001 and int(g.counters.get("casino_rounds", 0)) == rounds + 1, "roulette: an All in across spots spins (sum %s over, by float)" % str(over))
	# A table whose best win is past the cap says so, once.
	g.casino["chips"] = g.casino_max_win() * 4.0
	rp._bets = {}
	rp._said_cap = false
	var asked: int = kit.toasts_asked
	rp._place("straight:5", "straight", 5)
	var quiet_asked: int = kit.toasts_asked - asked
	rp._typed("red", g.casino_max_win() * 2.0)
	var capped_asked: int = kit.toasts_asked - asked - quiet_asked
	_ok(quiet_asked == 0 and capped_asked == 2 and rp._said_cap, "roulette: a table past the cap says so before the spin (%d, %d)" % [quiet_asked, capped_asked])
	g.reduce_motion = false
	main.pop()
	await create_timer(0.6).timeout
	var sp = load("res://scripts/sicbo_page.gd").new()
	main.push(sp)
	await create_timer(1.2).timeout
	sp._said_cap = false
	asked = kit.toasts_asked
	g.casino["chips"] = g.casino_max_win() * 4.0
	sp._bets = {"small": {"type": "small", "arg": null, "amount": g.casino_max_win() * 2.0}}
	sp._update_marks()
	_ok(sp._said_cap and kit.toasts_asked == asked + 1, "sic bo: a table past the cap says so before the roll")
	sp._bets = {}
	g.casino["chips"] = keep
	main.pop()
	await create_timer(0.6).timeout


func _blackjack_felt(kit) -> void:
	main.show_page(3)
	await create_timer(0.4).timeout
	var bp = load("res://scripts/blackjack_page.gd").new()
	main.push(bp)
	var called := ""
	for k in 12:   # (the old "Place your bets" came up half a second after the table)
		await create_timer(0.15).timeout
		called += bp._table.banner.showing()
	_ok(called == "", "blackjack: no words over the felt as the table opens (%s)" % called)
	g.reduce_motion = false
	await _tap(bp._clear_b)
	var v: float = bp._denoms[1]
	var cb: Control = bp._chip_row.get_child(1)
	for i in 3:
		await _tap(cb)
	await create_timer(0.5).timeout
	_ok(absf(bp._bet - v * 3.0) < 0.01 and bp._bet_n == 3 and bp._table.bet_n == 3 and bp._table.stack_n() == 3, "blackjack: three chips tapped stand three high in the bet circle (%d)" % bp._table.stack_n())
	_ok(bp._total_b._val.text == g.money_short(v * 3.0), "blackjack: the bet beside the chips reads %s" % bp._total_b._val.text)
	var typed := floorf(minf(g.casino_max_bet(), g.chips()) * 0.4 / 10.0) * 10.0
	var opened: bool = await _type_bet(kit, bp._total_b, typed)
	await create_timer(0.5).timeout
	_ok(opened and absf(bp._bet - typed) < 0.01 and absf(bp._table.bet_amount - typed) < 0.01 and bp._table.stack_n() == load("res://scripts/roulette_page.gd").chip_count(typed, 0), "blackjack: the typed bet goes on the spot as a stack (%s, %d chips)" % [g.money(bp._bet), bp._table.stack_n()])
	var before: float = g.chips()
	var won0 := _won()
	await _tap(bp._deal_b)
	var b = bp._table.banner
	_ok(b.visible and b.text == "No more bets" and b.mouse_filter == Control.MOUSE_FILTER_IGNORE and absf(bp._staked - typed) < 0.01, "blackjack: No more bets across the felt at the deal, the typed bet staked")
	await create_timer(0.6).timeout
	await _play_by_strategy(bp)
	var w := 0
	while (bp._revealing or bp._bj.phase == "player") and w < 60:
		await create_timer(0.1).timeout
		w += 1
	_ok(bp._settled and not bp._revealing and b.showing() != "No more bets", "blackjack: the result shows and No more bets is gone")
	_ok(absf(g.chips() - (before - bp._staked + (_won() - won0))) < 0.01, "blackjack: money exact with a typed bet")
	for k in 20:   # (the old second banner came 2.6 s after the result: nothing covers the felt now)
		await create_timer(0.15).timeout
		if b.showing() != "" and b.showing() != "No more bets":
			break
	_ok(b.showing() == "" and b.mouse_filter == Control.MOUSE_FILTER_IGNORE, "blackjack: no words over the felt after the result (%s)" % b.showing())
	await _shot("45_blackjack_stack")
	main.pop()
	await create_timer(0.6).timeout


class FixedCards extends BlackjackMath:
	## A real shoe whose first cards are chosen: you, dealer, you, dealer.
	var first: Array = []
	func _init(ranks: Array = []) -> void:
		super._init()
		first = ranks
	func _draw() -> Dictionary:
		if first.is_empty():
			return super._draw()
		var r := String(first.pop_front())
		for i in shoe.size():
			if String(shoe[i]["rank"]) == r:
				return shoe.pop_at(i)
		return super._draw()


func _bj_win_limit() -> void:
	## 20 against 17 at three times the limit, left in the middle and stood on:
	## both ways it pays the limit with the bet on top, never more.
	var cap: float = g.casino_max_win()
	var chips0: float = g.chips()
	for leave in [true, false]:
		main.push(load("res://scripts/blackjack_page.gd").new())
		await create_timer(0.8).timeout
		var bp = main._stack.back()
		g.casino["chips"] = cap * 50.0
		bp._bj = FixedCards.new(["10", "10", "K", "7"])
		bp._bet = cap * 3.0
		var before: float = g.chips()
		bp._on_deal()
		var bj_obj = bp._bj
		var on: bool = bj_obj.phase == "player" and absf(before - g.chips() - cap * 3.0) < 0.01
		if leave:
			main.pop()
		else:
			bp._hold_until = 0
			bp._stand_b.pressed.emit()
		await create_timer(0.8).timeout
		var due := float(bj_obj.result()["payout_total"])
		var paid: float = g.chips() - (before - cap * 3.0)
		_ok(on and due > g.casino_max_back(cap * 3.0) and absf(paid - g.casino_max_back(cap * 3.0)) < 0.01, "blackjack: a forced win over the limit, %s, pays the limit with the bet on top (won %s, paid %s)" % ["left mid-hand" if leave else "stood on", g.money(due), g.money(paid)])
		if not leave:
			while bp._revealing:
				await process_frame
			main.pop()
			await create_timer(0.6).timeout
	g.casino["chips"] = chips0
