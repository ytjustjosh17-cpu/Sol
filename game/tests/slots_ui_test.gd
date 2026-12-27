extends SceneTree
## Slots page: real taps (with wobble), money settled and saved before the
## reels stop, bets inside the table limit, 48 px buttons, autospin stops
## when you leave. Run with touch emulation, like scroll_test.gd, and its own
## user folder (it reads the save file, so another run must not share it):
##   printf '[application]\n\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="sol-slots-test"\n\n[input_devices]\n\npointing/emulate_touch_from_mouse=true\n' > override.cfg
##   godot --headless --path . -s res://tests/slots_ui_test.gd ; rm override.cfg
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


func _sheet_text(kit) -> String:
	## Every label's text on the top sheet, one per line ("" with none open).
	var st: Array = kit.get("_stack")
	if st.is_empty():
		return ""
	var parts: Array = []
	for l in (st.back()["root"] as Node).find_children("*", "Label", true, false):
		parts.append((l as Label).text)
	return "\n".join(parts)


func _words(n: Node) -> int:
	## How many labels with words a button shows.
	return n.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree() and (l as Label).text != "").size()


func _slots() -> GDScript:
	## Loaded at run time: naming the class here would compile it before the
	## autoloads exist.
	return load("res://scripts/slots_page.gd")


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
	g.open_business("shop", "Slot Test")
	g.biz["shop"]["units"] = 20
	g.recalc()
	g.grant_node("u_casino")
	_ok(g.casino_open(), "casino opens")
	_ok(g.buy_chips(2.0e5), "chips bought")
	main.show_page(3)
	await create_timer(0.6).timeout
	for th in ["classic", "neon", "vault"]:
		main.push(_slots().new(th))
		await create_timer(1.2).timeout
		var sp = main._stack.back()
		_ok(sp.get_script() == _slots() and sp.theme_id == th, "%s machine opens" % th)
		_ok(sp.total_bet() <= g.casino_max_bet() + 0.001, "%s: starting bet within the limit" % th)
		# The ladder never offers more than the max bet.
		sp._bet_i = sp._ladder.size() - 1
		sp._refresh_bet()
		_ok(sp.total_bet() <= g.casino_max_bet() + 0.001, "%s: top bet %s within max %s" % [th, g.money_short(sp.total_bet()), g.money_short(g.casino_max_bet())])
		sp._step_bet(1)
		_ok(sp.total_bet() <= g.casino_max_bet() + 0.001, "%s: + can't pass the table limit" % th)
		sp._bet_i = maxi(0, sp._ladder.size() - 4)
		sp._refresh_bet()
		var bad: Array = _small_buttons(sp)
		_ok(bad.is_empty(), "%s: every button is 48 px or more %s" % [th, str(bad)])
		_ok(sp._spin_b.get_global_rect().end.y < 844.0 - 100.0, "%s: Spin sits above the bottom bar without scrolling" % th)
		# A real tap on Spin: the bet goes, the win comes, and it's on disk
		# before the reels stop.
		var before: float = g.chips()
		var bet: float = sp.total_bet()
		var prev_last: Dictionary = sp._last
		await _wobble_tap(sp._spin_b.get_global_rect().get_center())
		for k in 10:   # a busy machine can hand the tap over a frame or two late
			await process_frame
			if sp._last != prev_last:
				break
		_ok(sp._last != prev_last, "%s: a wobbly tap on Spin spins" % th)
		var res: Dictionary = sp._last
		var paid := float(res.get("paid", 0.0))
		_ok(absf(g.chips() - (before - bet + paid)) < 0.01, "%s: chips change by exactly -bet + win (%s, %s)" % [th, g.money_short(bet), g.money_short(paid)])
		# Saved before the reels stop: spin, then read the disk in the same frame.
		while sp._busy or sp._free_left > 0:
			await create_timer(0.1).timeout
		var started: bool = sp.spin()
		var spinning: bool = sp._machine._spinning.has(true)
		var disk := _disk_chips()
		var waits := 0
		while disk < 0.0 and waits < 20:   # caught mid-rename (another run may share user://)
			await process_frame
			disk = _disk_chips()
			waits += 1
		_ok(started and spinning and absf(disk - g.chips()) < 0.01, "%s: the result is saved while the reels still spin (%s %s %.2f %.2f)" % [th, started, spinning, disk, g.chips()])
		# A fast double tap on SPIN: one spin, one charge, and the reels keep turning (no slam).
		var dt_ok := false
		var dt_gap := 0
		for attempt in 3:
			while sp._busy or sp._free_left > 0:
				await create_timer(0.1).timeout
			await create_timer(0.3).timeout
			var dt0: float = g.chips()
			var dt_bet: float = sp.total_bet()
			dt_gap = await _double_tap(sp._spin_b.get_global_rect().get_center())
			var dt_paid := float(sp._last.get("paid", 0.0))
			dt_ok = absf(g.chips() - (dt0 - dt_bet + dt_paid)) < 0.01 and sp._machine._spinning.has(true)
			if dt_gap < sp.SLAM_HOLD_MS:
				break
		_ok(dt_ok and dt_gap < sp.SLAM_HOLD_MS, "%s: SPIN tapped twice spins once and doesn't slam the reels (taps %d ms apart)" % [th, dt_gap])
		# STOP tapped twice in the gap between autospins: autospin ends, no extra spin.
		var st_ok := false
		var st_gap := 0
		for attempt in 3:
			while sp._busy or sp._free_left > 0:
				await create_timer(0.1).timeout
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
		_ok(st_ok and st_gap < CasinoGame.TAP_HOLD_MS, "%s: STOP tapped twice ends autospin and spins nothing (taps %d ms apart)" % [th, st_gap])
		_ok(_within(paid, bet) and float(res.get("total", 0.0)) <= bet * SlotMath.MAX_WIN_X + 0.01, "%s: win within the caps (bet %s, paid %s, at most %s)" % [th, g.money(bet), g.money(paid), g.money(g.casino_max_back(bet))])
		if th == "classic" and out != "":
			await _shot("slots_%s_spinning" % th)
		# Find a winning spin for the screenshot / line display.
		var tries := 0
		while tries < 40:
			while sp._busy:
				await create_timer(0.1).timeout
			if float(sp._last.get("paid", 0.0)) > 0.0 and int(sp._last.get("free_spins_awarded", 0)) == 0 and sp._free_left == 0:
				break
			if sp._free_left > 0:
				await create_timer(0.3).timeout
				continue
			sp.spin()
			sp._machine.slam()
			tries += 1
		# The win lines shown add up to what was paid (after the jackpot's share).
		var lw: Dictionary = sp._last
		if float(lw.get("paid", 0.0)) > 0.0 and float(lw.get("total", 0.0)) > 0.0:
			var line_sum := 0.0
			for wn in lw.get("wins", []):
				line_sum += float(sp._machine.line_paid(wn))
			var raw := float(lw.get("scatter_pay", 0.0))
			for wn in lw.get("wins", []):
				raw += float(wn["pay"])
			var scat_paid := float(lw.get("scatter_pay", 0.0)) * float(lw["paid"]) / raw
			_ok(absf(line_sum + scat_paid - float(lw["paid"])) < 0.01, "%s: the win lines add up to the win (%s + %s, paid %s)" % [th, g.money_short(line_sum), g.money_short(scat_paid), g.money_short(float(lw["paid"]))])
		await create_timer(0.3).timeout
		await _shot("slots_%s_win" % th)
		# Slam stop: tapping Spin while the reels move stops them at once.
		while sp._busy or sp._free_left > 0:
			await create_timer(0.1).timeout
		if sp.spin():
			await process_frame
			sp._on_spin_pressed()
			await process_frame
			_ok(not sp._machine._spinning.has(true), "%s: tapping again stops the reels" % th)
		if th == "classic":
			# The same slam with a real tap on the button (above, the handler is
			# called to keep the timing tight). The game's clock runs slow, so
			# the reels are surely still turning when the finger lands.
			while sp._busy or sp._free_left > 0:
				await create_timer(0.1).timeout
			Engine.time_scale = 0.1
			var slam_ok := false
			if sp.spin():
				var sp_c: Vector2 = sp._spin_b.get_global_rect().get_center()
				_ev_button(sp_c, true)
				await process_frame
				_ev_button(sp_c, false)
				await process_frame
				var turning: bool = sp._machine._spinning.has(true)
				slam_ok = not turning
			Engine.time_scale = 1.0
			_ok(slam_ok, "%s: a real tap on Spin while the reels turn stops them" % th)
		while sp._busy or sp._free_left > 0:
			await create_timer(0.1).timeout
		await _shot("slots_%s_idle" % th)
		main.pop()
		await create_timer(0.7).timeout
	# Autospin's stop rules (Data's numbers): small wins play on, free spins
	# or a big win stop it; "Until free spins" waits for a huge win.
	var big_x: float = Data.AUTO_STOP_BIG_X
	var huge_x: float = Data.AUTO_STOP_HUGE_X
	var till: int = CasinoGame.AUTO_TILL_FREE
	_ok(CasinoGame.auto_stop_reason(10, 1.5, false) == "" and CasinoGame.auto_stop_reason(10, big_x - 0.1, false) == "", "autospin plays on through small and normal wins")
	_ok(CasinoGame.auto_stop_reason(10, big_x, false) != "" and CasinoGame.auto_stop_reason(10, 0.0, true) == "free spins", "a count of spins stops on a %d× win or free spins" % int(big_x))
	_ok(CasinoGame.auto_stop_reason(till, big_x, false) == "" and CasinoGame.auto_stop_reason(till, huge_x - 0.1, false) == "", "Until free spins plays on through a %d× win" % int(big_x))
	_ok(CasinoGame.auto_stop_reason(till, huge_x, false) != "" and CasinoGame.auto_stop_reason(till, 0.0, true) == "free spins", "Until free spins stops on free spins or a %d× win" % int(huge_x))
	_ok(CasinoGame.auto_stop_reason(10, 0.0, false, true) == "the jackpot" and CasinoGame.auto_stop_reason(till, 0.0, false, true) == "the jackpot", "autospin always stops on a jackpot")
	_ok(big_x >= 10.0 and huge_x > big_x, "the stop wins are well over the bet (%d×, %d×)" % [int(big_x), int(huge_x)])
	# 1.11.x: no bet limit (your chips), typed bets, the payout cap said
	# under the bet, and the Bonus card's bet sizes.
	var ch0: float = g.chips()
	_ok(g.casino_max_bet() >= ch0 - 0.001 and g.casino_ref_bet() > 0.0, "no bet limit: the most you can bet is your chips (%s)" % g.money_short(ch0))
	var full: float = CasinoGame.full_pay_bet(2.0)
	_ok(CasinoGame.parse_bet("5000", full) == 5000.0 and is_equal_approx(CasinoGame.parse_bet("2.5M", full), 2.5e6) and is_equal_approx(CasinoGame.parse_bet("1t", full), 1.0e12) and CasinoGame.parse_bet("£1,200", full) == 1200.0, "typed bets: 5000, 2.5M, 1t and £1,200 read right")
	_ok(is_equal_approx(CasinoGame.parse_bet("max", full), floorf(minf(full, ch0) * 100.0) / 100.0) and is_equal_approx(CasinoGame.parse_bet("half", full), floorf(ch0 * 50.0) / 100.0) and is_equal_approx(CasinoGame.parse_bet("All", full), floorf(ch0 * 100.0) / 100.0) and CasinoGame.parse_bet("lots", full) == -1.0, "typed bets: max (paid in full), half, all in; nonsense is refused")
	_ok(CasinoGame.bet_problem(-1.0, 1.0) != "" and CasinoGame.bet_problem(ch0 * 2.0, 1.0).contains(g.money_short(ch0)) and CasinoGame.bet_problem(0.5, 1.0) != "" and CasinoGame.bet_problem(ch0 * 0.5, 1.0) == "", "typed bets: a clear line for no amount, too much or too little")
	_ok(CasinoGame.cap_note(CasinoGame.full_pay_bet(50.0) * 1.01, 50.0).contains(g.money_short(g.casino_max_win())) and CasinoGame.cap_note(CasinoGame.full_pay_bet(50.0) * 0.99, 50.0) == "", "the cap note shows only when a big win could pass the round's cap")
	var lad: Array = [1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0, 1.0e4, 1.0e9]
	var st: Array = CasinoGame.bonus_steps(lad, 16.0, 20.0)
	var st_ok: bool = st.size() <= 6 and st.size() >= 2 and st.has(20.0)
	for i in st.size():
		st_ok = st_ok and float(st[i]) * 16.0 <= g.chips() + 0.001 and (i == 0 or float(st[i]) > float(st[i - 1]))
	_ok(st_ok, "the Bonus card offers up to 6 bets you can afford, small to large, yours among them %s" % str(st))
	main.push(_slots().new("neon"))
	await create_timer(1.0).timeout
	var ap = main._stack.back()
	# A bet typed past the old limit goes down (and is a step of the ladder).
	var big: float = g.casino_ref_bet() * 4.0
	if g.chips() >= big:
		ap._bet_i = ap._ladder_at(big)
		ap._refresh_bet()
		_ok(ap.total_bet() > g.casino_ref_bet() and ap.total_bet() <= big + 0.001, "a slot bet can pass the old max bet (%s, old %s)" % [g.money_short(ap.total_bet()), g.money_short(g.casino_ref_bet())])
		var cnote: String = CasinoGame.cap_note(ap.total_bet(), ap.full_pay_x())
		_ok(cnote == "" or (ap._bet._sub.visible and ap._bet._sub.get_theme_color("font_color") == UI.GOLD and ["Capped", "Cap", cnote, cnote.replace("Wins capped at", "Max win")].has(ap._bet._sub.text)), "the cap note sits right under the bet, in gold (%s)" % ap._bet._sub.text)
		ap._bet_i = ap._ladder_at(g.casino_ref_bet() * 0.05)
		ap._refresh_bet()
	var sheet_t: String = CasinoGame.auto_sheet_text(ap.total_bet())
	_ok(sheet_t.contains("%d×" % int(big_x)), "the Autospin sheet names Data's stop win (%s)" % sheet_t)
	# The real page: a round ends with a win of x times the bet (no money moves).
	var cases := [[10, 3.0, 0, true, "a 3× win"], [10, big_x + 1.0, 0, false, "a big win"], [till, big_x + 1.0, 0, true, "a big win, until free spins"], [till, huge_x, 0, false, "a huge win, until free spins"], [10, 0.0, 10, false, "free spins"]]
	for cs in cases:
		var tbx: float = ap.total_bet()
		ap.auto_on = true
		ap.auto_left = int(cs[0])
		ap._busy = true
		ap._last = {"paid": tbx * float(cs[1]), "total": tbx * float(cs[1]), "total_bet": tbx, "free_spins_awarded": int(cs[2]), "wins": []}
		ap._on_stopped()   # decides before its first pause
		var still: bool = ap.auto_on
		ap.stop_auto()
		_ok(still == bool(cs[3]), "autospin %s after %s" % ["plays on" if bool(cs[3]) else "stops", String(cs[4])])
		var gd := 0
		while (ap._busy or ap._free_left > 0) and gd < 400:
			ap._machine.slam()
			await create_timer(0.1).timeout
			gd += 1
	ap._start_auto(25)
	await create_timer(0.3).timeout
	_ok(ap.is_auto(), "autospin runs")
	var chips_a: float = g.chips()
	main.pop()
	await create_timer(0.5).timeout
	_ok(not ap.is_auto() if is_instance_valid(ap) else true, "autospin stops when you leave the machine")
	await create_timer(2.5).timeout
	var chips_b: float = g.chips()
	await create_timer(2.5).timeout
	_ok(absf(g.chips() - chips_b) < 0.01, "no more spins after leaving (%s then %s)" % [g.money_short(chips_a), g.money_short(chips_b)])
	await _auto_checks(main, g)
	# Bonus buy: costs the shown price, gives free spins; free spins cost nothing.
	main.push(_slots().new("classic"))
	await create_timer(1.0).timeout
	var bp = main._stack.back()
	bp._bet_i = 0
	bp._refresh_bet()
	var cost: float = bp.math.bonus_buy_cost(bp.line_bet())
	# 1.9.x: the Bonus pill and card show the real price, the Jackpot card
	# the real pot, chance, least bet and this bet's share (from Game and Data).
	var price_l: Label = bp._bonus_b.get_meta("bonus_price")
	var name_l: Label = bp._bonus_b.get_meta("bonus_name")
	_ok(price_l.is_visible_in_tree() and price_l.text == g.money_short(cost), "the Buy bonus button says the buy's real price (%s)" % price_l.text)
	_ok(name_l.text == "Buy bonus" and absf(name_l.get_global_rect().get_center().y - price_l.get_global_rect().get_center().y) <= 2.0 and _words(bp._bonus_b) == 2, "in one line, with nothing under it (its bet and multiple are on its card)")
	var mult_t: String = CasinoGame._mult_text(bp.math.bonus_buy_cost_mult()) + "× bet"
	bp._on_bonus()
	await create_timer(0.5).timeout
	await _shot("slots_bonus_picker")
	var bt := _sheet_text(kit)
	_ok(bt.contains(CasinoGame.spins_text(SlotMath.BUY_SPINS)) and bt.contains(g.money_short(cost)) and bt.contains(CasinoGame.bonus_sub(bp.total_bet(), bp.math.bonus_buy_cost_mult())) and bt.contains(mult_t) and bt.contains("jackpot"), "the Bonus buy card says the price (big), the spin bet and multiple, the spins and the jackpot rule")
	while kit.close_top():
		await create_timer(0.3).timeout
	# What left the page is one tap away: the line bet in the typed bet.
	bp._bet.type_pressed.emit()
	await create_timer(0.6).timeout
	var et := _sheet_text(kit)
	_ok(et.contains(g.money_short(bp.line_bet()) + " a line"), "the typed bet says what that is a line (%s)" % et.replace("\n", " | "))
	await _shot("slots_bet_entry")
	while kit.close_top():
		await create_timer(0.3).timeout
	bp._bet_i = bp._ladder.size() - 1   # a bet that plays for it: the card says what it would win
	bp._refresh_bet()
	var jb: Control = bp.status.jp_l
	_ok(jb.get_parent().get_parent() == bp._machine and jb.size.y >= 47.5 and bp.status.rk_l.size.y >= 47.5 and not jb.get_global_rect().intersects(bp.status.rk_l.get_global_rect()), "Jackpot and Rakeback are two full buttons on the machine's marquee (%s, %s)" % [jb.size, bp.status.rk_l.size])
	await _wobble_tap(jb.get_global_rect().get_center())
	await create_timer(0.5).timeout
	var jt := _sheet_text(kit)
	_ok(jt.begins_with("Jackpot\n"), "a wobbly tap on the Jackpot line opens the Jackpot card")
	var want := [g.money_short(g.jackpot_pot()), "1 in " + g.group(int(round(1.0 / Data.JP_CHANCE))), g.money_short(g.jackpot_min_bet()) + " or more", g.money_short(g.jackpot_full_bet()),
		g.money_short(g.jackpot_win_for(bp.total_bet())), g.money_short(g.jackpot_seed()), g.money_short(g.jackpot_cap()), "%d%%" % int(round(Data.JP_TRIM * 100.0))]
	var missing: Array = want.filter(func(w): return not jt.contains(String(w)))
	_ok(missing.is_empty(), "the Jackpot card's numbers are Game's and Data's (missing %s)" % str(missing))
	_ok(bp.status.jp_l.text.begins_with("Jackpot " + g.money_short(g.jackpot_pot())), "the status line shows the live pot (%s)" % bp.status.jp_l.text)
	_ok(bp.total_bet() >= g.jackpot_min_bet() and not jt.contains("Too small"), "at the top bet the card says what the bet would win")
	while kit.close_top():
		await create_timer(0.3).timeout
	bp._bet_i = 0
	bp._refresh_bet()
	_ok(CasinoGame.jackpot_rows(g.jackpot_min_bet() * 0.5)[3][1] == "Too small to play", "a bet under the least one is told it can't win the jackpot")
	# 1.11.x: a buy plays for the jackpot like a spin of its price: it rolls
	# (here forced to win) and feeds the pot, its wins pay the share, and
	# the jackpot show plays once the reels land the scatters.
	bp._bet_i = bp._ladder_at(g.casino_ref_bet() * 0.05)
	bp._refresh_bet()
	cost = bp.math.bonus_buy_cost(bp.line_bet())
	var c0: float = g.chips()
	g.casino["pot_h"] = 30.0
	var jn0 := int(g.counters.get("jp_n", 0))
	var bn0 := int(g.counters.get("buy_n", 0))
	var jps0 := int(g.counters.get("jackpots", 0))
	var jp_want: float = g.jackpot_pot() * minf(cost / g.jackpot_full_bet(), 1.0)
	# The lobby names the game (stats and rakeback follow it); the same here.
	var gid0: String = g.casino_game
	g.casino_game = bp.game_id()
	var cg0: Dictionary = g.casino_game_stats(bp.game_id()).duplicate()
	var day0: Array = g.casino_days(1)[0]
	var rk0: float = g.rake_waiting()
	g.jp_force = 1
	var bought: bool = bp.buy_bonus()
	var forced_left: int = g.jp_force
	g.jp_force = 0
	_ok(bought, "bonus buy goes through")
	_ok(cost >= g.jackpot_min_bet() and forced_left == 0 and int(g.counters.get("jp_n", 0)) == jn0 + 1 and g.jackpot_pending() > 0.0, "a bonus buy rolls for the jackpot like a spin of its price")
	_ok(int(g.counters.get("buy_n", 0)) == bn0 + 1 and SlotMath.BUY_SPINS.has(bp._free_n) and int(g.ui.get("slots_free", {}).get("left", 0)) == bp._free_n and int(g.ui["slots_free"].get("n", 0)) == bp._free_n, "its spins (%d) are decided at the buy and saved before the reels move" % bp._free_n)
	_ok(bp._reveal and bp._machine._spinning.has(true) and bp._busy, "the reels spin to land the scatters")
	var land_sc := 0
	for col in bp._machine._land_grid:
		for sy in col:
			land_sc += 1 if String(sy) == "scatter" else 0
	_ok(land_sc == 3 + SlotMath.BUY_SPINS.find(bp._free_n), "%d scatters land for %d spins" % [land_sc, bp._free_n])
	await create_timer(0.2).timeout
	var after_first: float = g.chips()
	_ok(after_first <= c0 - cost + float(bp._free_won) + 0.01 and after_first >= c0 - cost - 0.01, "bonus buy costs %s and free spins take no stake" % g.money_short(cost))
	_ok(g.ui.has("slots_free") or bp._free_left == 0, "free spins left are kept in the save")
	if out != "":
		bp.bonus_intro(bp._machine, "Red Sun Classic · wins pay ×2", 10)
		await create_timer(0.3).timeout
		await _shot("slots_free_banner")
	var guard := 0
	var full_ok := true
	var seen_win := false
	var lr_seen: Dictionary = {}
	while (bp._busy or bp._free_left > 0) and guard < 400:
		var lr: Dictionary = bp._last
		if not is_same(lr, lr_seen) and bool(lr.get("free", false)) and float(lr.get("total", 0.0)) > 0.0:
			lr_seen = lr
			var lr_ok := _free_paid_right(bp, lr, cost)   # read before the wait below
			if not seen_win and out != "" and bp._free_left > 0:
				var gw := 0
				while bp._machine._spinning.has(true) and gw < 100:
					await create_timer(0.1).timeout
					gw += 1
				await create_timer(0.8).timeout
				await _shot("slots_free_total")
			seen_win = true
			full_ok = full_ok and lr_ok
		bp._machine.slam()
		await create_timer(0.1).timeout
		guard += 1
	_ok(full_ok, "bought free spins pay the jackpot share like every spin (a win seen: %s)" % seen_win)
	_ok(g.jackpot_pending() <= 0.0 and int(g.counters.get("jackpots", 0)) == jps0 + 1 and absf(float(bp._free_jp) - jp_want) < jp_want * 0.01 + 0.01, "the buy's jackpot was paid (%s, want %s)" % [g.money_short(bp._free_jp), g.money_short(jp_want)])
	_ok(bp._free_left == 0 and not g.ui.has("slots_free"), "the feature ends and clears its saved count")
	await create_timer(0.8).timeout   # the total's count-up
	var fs_paid: float = g.chips() - (c0 - cost)
	_ok(absf(float(bp._free_won) + float(bp._free_jp) - fs_paid) < 0.01, "the free spins total and the jackpot are what they paid (%s + %s, paid %s)" % [g.money_short(bp._free_won), g.money_short(bp._free_jp), g.money_short(fs_paid)])
	_ok(bp.status.win_l.text == g.money_short(bp._free_won) and bp.status.win_c.text == "Free spins won", "the status row shows the free spins total (%s, %s)" % [bp.status.win_l.text, bp.status.win_c.text])
	# The big "Current total" across the top of the machine ends on the same
	# number, and "This visit" holds the buy as two lines: its price, then
	# one pay-out line for all its free spins (never a line a spin).
	_ok(bp._machine.total.visible and absf(bp._machine.total.shown - float(bp._free_won)) < 0.01, "the current total on the machine is what the spins paid (%s)" % g.money(bp._machine.total.shown))
	var vis: Array = CasinoGame._recent.get(bp.game_id(), [])
	# Stats, the day chart and rakeback agree with the chips: a buy is one
	# round of its price, its spins and jackpot are that round's win.
	var cg1: Dictionary = g.casino_game_stats(bp.game_id())
	var day1: Array = g.casino_days(1)[0]
	_ok(absf(float(cg1.get("bet", 0.0)) - float(cg0.get("bet", 0.0)) - cost) < 0.01 and absf(float(cg1.get("won", 0.0)) - float(cg0.get("won", 0.0)) - fs_paid) < 0.01 and int(cg1.get("rounds", 0)) == int(cg0.get("rounds", 0)) + 1 and int(cg1.get("jackpots", 0)) == int(cg0.get("jackpots", 0)) + 1, "a bought bonus with a jackpot: the game's stats say one round, its price bet and what it paid (%s)" % str(cg1))
	_ok(absf(float(day1[1]) - float(day0[1]) - cost) < 0.01 and absf(float(day1[2]) - float(day0[2]) - fs_paid) < 0.01, "the casino's day chart counts the same bet and win")
	var rk_want: float = g.rake_for(cost, bp.game_id(), true) if g.casino_full() else 0.0
	_ok(absf(g.rake_waiting() - rk0 - rk_want) < 0.001, "rakeback grows by the buy's rate on its price (%s, want %s)" % [g.money(g.rake_waiting() - rk0), g.money(rk_want)])
	g.casino_game = gid0
	_ok(vis.size() >= 2 and (vis[0] as Array).size() > 2 and (vis[1] as Array).size() > 2 and String(vis[0][2]) == "Bonus pay-out" and absf(float(vis[0][1]) - fs_paid) < 0.01 and String(vis[1][2]) == "Bonus" and absf(float(vis[1][1]) + cost) < 0.01, "This visit: a bonus buy is two lines, Bonus and Bonus pay-out (%s)" % str(vis.slice(0, 3)))
	var bs = bp._bonus_sum
	var fxb: float = float(bp._free_won) / bp.math.total_bet(bp._free_line)
	_ok(bs != null and bs.amount == g.money_short(bp._free_won) and bs.xbet.begins_with(("%.1f" % fxb) if fxb < 100.0 else g.group(int(floorf(fxb)))) and bs.tier == (CasinoGame.win_tier(fxb).to_upper() if float(bp._free_won) > cost else ""), "the end of free spins shows the total won, its bets and tier (%s, %s, %s)" % [bs.amount if bs else "", bs.xbet if bs else "", bs.tier if bs else ""])
	_ok(bs != null and bs.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the free spins summary never takes a tap")
	_ok(CasinoGame.win_tier(Data.WIN_TIERS[0][0]) == Data.WIN_TIERS[0][1] and CasinoGame.win_tier(float(Data.WIN_TIERS[Data.WIN_TIERS.size() - 1][0]) - 0.01) == "", "win tiers come from Data")
	if out != "":
		bp.bonus_summary(bp._machine, "Red Sun Classic · free spins", bp.total_bet() * 24.3, bp.total_bet())
		await create_timer(0.4).timeout
		await _shot("slots_free_summary")
	# The paytable shows what a win really pays (after the jackpot's share).
	var five: float = float(bp.math.paytable()["crown"][2]) * bp.line_bet()
	var real_paid: float = g.casino_pay(five)
	var shown: String = bp.pay_text("crown")
	_ok(shown.begins_with("5 " + g.money_short(real_paid) + " "), "the paytable shows the amount really paid (%s, paid %s)" % [shown, g.money_short(real_paid)])
	main.pop()
	await create_timer(0.6).timeout
	# Less motion: the reels show the result at once.
	g.reduce_motion = true
	main.push(_slots().new("classic"))
	await create_timer(1.0).timeout
	var rp = main._stack.back()
	rp._bet_i = 0
	rp._refresh_bet()
	rp.spin()
	_ok(not rp._machine._spinning.has(true), "with Less motion the reels stop at once")
	g.reduce_motion = false
	while rp._busy or rp._free_left > 0:
		rp._machine.slam()
		await create_timer(0.1).timeout
	main.pop()
	await create_timer(0.6).timeout
	await _feature_checks(main, g)
	await _r12_last_free(main, g)
	await _leave_checks(main, g)
	await _win_limit(main, g)
	await _full_bet(main, g)
	# Not enough chips: no spin, nothing taken.
	main.push(_slots().new("vault"))
	await create_timer(1.0).timeout
	var np = main._stack.back()
	g.casino["chips"] = 0.0
	np.refresh()
	var c_none: float = g.chips()
	_ok(not np.spin() and g.chips() == c_none, "with no chips Spin does nothing")
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.5).timeout
	g.reset_game(true)
	g.reduce_motion = keep_motion
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _small_wins(th: String, n: int) -> Callable:
	## A seed check: the next n paid spins have no free spins and no win of
	## Data.AUTO_STOP_BIG_X or more, at least two wins, one of them about
	## the bet back (the owner's v1.11.1 stop came after a 1× win).
	return func(m) -> bool:
		var wins := 0
		var near_one := false
		for i in n:
			var r: Dictionary
			var x := 0.0
			if th == "forge":
				r = m.base_spin(1.0, false, false)
				x = float(r["x"])
				if not (r["feature"] as Dictionary).is_empty():
					return false
			else:
				r = m.spin(0.05, false)
				x = float(r["total"])
				if int(r["free_spins_awarded"]) > 0:
					return false
			if x >= Data.AUTO_STOP_BIG_X:
				return false
			if x > 0.0:
				wins += 1
				near_one = near_one or (x >= 0.6 and x <= 1.6)
		return wins >= 2 and near_one


func _auto_checks(main, g) -> void:
	## 1.11.x (owner's bug): autospin stops only on free spins, a big win,
	## no chips or a tap. Every slot, both modes, real autospin over spins
	## seeded to win small (one about the bet back): it plays on, the bet
	## never changes under it, and a round's refresh doesn't cut the bet.
	var forge_s: GDScript = load("res://scripts/forge_page.gd")
	for th in ["classic", "neon", "vault", "forge"]:
		var rounds := 6
		var sd := -1
		for k in range(1, 6000):
			var mm = ForgeMath.new(k) if th == "forge" else SlotMath.new(th, k)
			if _small_wins(th, rounds).call(mm):
				sd = k
				break
		_ok(sd > 0, "%s: a seed of small wins found (%d)" % [th, sd])
		if sd < 0:
			continue
		for mode in [10, CasinoGame.AUTO_TILL_FREE]:
			if g.chips() < 1.0e7:
				g.buy_chips(1.0e7 - g.chips())
			main.push(forge_s.new() if th == "forge" else _slots().new(th))
			await create_timer(1.0).timeout
			var ap = main._stack.back()
			if th == "forge":
				ap._bet_i = maxi(ap._ladder.find(1.0), 0)
				ap.math.rng.seed = sd
			else:
				ap._bet_i = ap._ladder_at(1.0)
				ap._machine.speed = 20.0
				ap.math.rng.seed = sd
			ap._refresh_bet()
			var b0: float = ap.stake() if th == "forge" else ap.total_bet()
			var r0 := int(g.counters.get("casino_rounds", 0))
			ap._start_auto(mode)
			var t0 := Time.get_ticks_msec()
			var bet_same := true
			while ap.auto_on and int(g.counters.get("casino_rounds", 0)) < r0 + rounds and Time.get_ticks_msec() - t0 < 30000:
				if th == "forge" and ap._busy:
					ap._on_spin_pressed()   # hurry the tumbles (a tap while playing: not a stop)
				await create_timer(0.05).timeout
				bet_same = bet_same and absf((ap.stake() if th == "forge" else ap.total_bet()) - b0) < 1e-6
			var played := int(g.counters.get("casino_rounds", 0)) - r0
			_ok(ap.auto_on and played >= rounds and bet_same, "%s autospin (%s) plays on through %d small wins at the same bet (%d played, on %s)" % [th, "until free spins" if mode < 0 else "10 spins", rounds, played, ap.auto_on])
			ap.stop_auto()
			var gd := 0
			while ap._busy and gd < 300:
				if th != "forge":
					ap._machine.slam()
				else:
					ap._on_spin_pressed()
				await create_timer(0.1).timeout
				gd += 1
			# A round's refresh (the chips down by its stake) keeps your bet.
			if th != "forge" and mode == 10:
				g.casino["chips"] = b0 * 1.5
				ap.refresh()
				var keep: float = ap.total_bet()
				ap.spin()
				ap.refresh()
				_ok(absf(ap.total_bet() - keep) < 1e-6, "%s: a refresh mid-round keeps the bet (%s)" % [th, g.money_short(ap.total_bet())])
				gd = 0
				while (ap._busy or ap._free_left > 0) and gd < 300:
					ap._machine.slam()
					await create_timer(0.1).timeout
					gd += 1
			main.pop()
			await create_timer(0.4).timeout
	# Autospin lands free spins: it stops, a card says what getting there
	# cost, and the spins wait for its button (nothing starts by itself).
	var fsd := -1
	for k in range(1, 20000):
		var mm := SlotMath.new("classic", k)
		var ok := true
		for i in 2:
			ok = ok and int(mm.spin(0.05, false)["free_spins_awarded"]) == 0
		if ok and int(mm.spin(0.05, false)["free_spins_awarded"]) > 0:
			fsd = k
			break
	_ok(fsd > 0, "a seed where the third spin wins free spins (%d)" % fsd)
	if fsd < 0:
		return
	if g.chips() < 1.0e7:
		g.buy_chips(1.0e7 - g.chips())
	main.push(_slots().new("classic"))
	await create_timer(1.0).timeout
	var cp = main._stack.back()
	cp._bet_i = cp._ladder_at(1.0)
	cp._refresh_bet()
	cp._machine.speed = 20.0
	cp.math.rng.seed = fsd
	var c0: float = g.chips()
	cp._start_auto(CasinoGame.AUTO_TILL_FREE)
	var t1 := Time.get_ticks_msec()
	while not cp.free_card_up() and Time.get_ticks_msec() - t1 < 20000:
		await create_timer(0.05).timeout
	var left0: int = cp._free_left
	await create_timer(2.5).timeout
	await _shot("slots_auto_free_card")
	var tb: float = cp.total_bet()
	var won: float = g.chips() - c0 + 3.0 * tb
	var want := CasinoGame.auto_free_lines(3.0 * tb, won)
	var card_t := ""
	if cp.free_card_up():
		for l in cp._free_card.find_children("*", "Label", true, false):
			card_t += (l as Label).text + "\n"
	_ok(cp.free_card_up() and not cp.auto_on and left0 > 0 and cp._free_left == left0 and not cp._busy, "autospin stops on free spins and they wait (%d left)" % cp._free_left)
	_ok(absf(cp.auto_bet - 3.0 * tb) < 0.01 and absf(cp.auto_won - won) < 0.01 and card_t.contains(String(want[1])) and card_t.contains(String(want[2])) and card_t.begins_with("Free spins!"), "the card says what getting there cost (%s)" % card_t.replace("\n", " | "))
	var go_b: Button = null
	for b in cp._free_card.find_children("*", "Button", true, false):
		if (b as Button).has_meta("free_go"):
			go_b = b
	_ok(go_b != null and go_b.size.y >= 48.0 and go_b.text == "Start free spins", "a big Start free spins button")
	if go_b != null:
		go_b.pressed.emit()
		await create_timer(0.3).timeout
		_ok(not cp.free_card_up() and (cp._free_left < left0 or cp._busy), "Start free spins starts them")
	var gd2 := 0
	while (cp._busy or cp._free_left > 0) and gd2 < 400:
		cp._machine.slam()
		await create_timer(0.1).timeout
		gd2 += 1
	main.pop()
	await create_timer(0.4).timeout


func _r12_last_free(main, g) -> void:
	## r12: back at a machine with one free spin waiting, your own tap plays
	## it; the machine's timer then played (and paid) one more.
	g.ui["slots_free"] = {"theme": "classic", "run": g.rebirths(), "left": 1, "line": 100.0, "won": 0.0, "jp": 0.0, "cost": 0.0, "n": 10, "fs": {}}
	main.push(_slots().new("classic"))
	await create_timer(0.3).timeout
	var sp = main._stack.back()
	_ok(sp._free_left == 1 and not sp._busy, "coming back: (setup) one free spin waits")
	sp._clear_free()   # used: a spin that paid nothing is over well before the timer
	sp._last = {}
	var c0: float = g.chips()
	await create_timer(3.0).timeout
	_ok(sp._last.is_empty() and sp._free_left == 0 and g.chips() == c0, "coming back: once it's used, no other plays by itself (%d left)" % sp._free_left)
	main.pop()
	await create_timer(0.6).timeout


func _leave_checks(main, g) -> void:
	## Free spins are never lost or carried where they shouldn't be: leaving
	## mid-spin, another machine's feature, a rebirth, Less motion.
	g.ui.erase("slots_free")
	g.casino["chips"] = 1.0e7
	var open_m := func(t: String):
		main.push(_slots().new(t))
		await create_timer(1.0).timeout
		var sp = main._stack.back()
		sp._bet_i = sp._ladder_at(20.0)
		sp._refresh_bet()
		return sp
	var leave := func():
		main.pop()
		await create_timer(0.7).timeout
	# A paid spin that wins free spins, left while the reels turn.
	var sd := _seed_for("classic", func(m): return int(m.spin(1.0, false)["free_spins_awarded"]) > 0)
	var sp = await open_m.call("classic")
	sp.math.rng.seed = sd
	sp.spin()
	await leave.call()
	sp = await open_m.call("classic")
	_ok(sp._free_left > 0 or sp._busy, "free spins won on a spin you left are still yours (%d left)" % sp._free_left)
	await _settle(sp)
	# A free spin that wins more, left while the reels turn.
	sd = _seed_for("classic", func(m): return int(m.spin(1.0, true)["free_spins_awarded"]) > 0)
	sp._free_left = 3
	sp._free_line = sp.line_bet()
	sp.math.rng.seed = sd
	sp._free_spin()
	await leave.call()
	var rec: Dictionary = g.ui.get("slots_free", {})
	_ok(int(rec.get("left", 0)) == 2 + SlotMath.FREE_SPINS, "extra free spins won on a spin you left are kept (%d)" % int(rec.get("left", 0)))
	# Another machine's free spins don't wipe these.
	sp = await open_m.call("neon")
	sp._bet_i = 0
	sp.buy_bonus()
	await create_timer(0.1).timeout
	await leave.call()
	sp = await open_m.call("classic")
	_ok(sp._free_left == 2 + SlotMath.FREE_SPINS, "free spins wait while another machine plays its own (%d)" % sp._free_left)
	await _settle(sp)
	await leave.call()
	sp = await open_m.call("neon")
	_ok(sp._free_left > 0 or sp._busy, "and the other machine's are still there too")
	await _settle(sp)
	await leave.call()
	# The saved total includes the spin still on the reels.
	sp = await open_m.call("classic")
	sd = _seed_for("classic", func(m):
		var r: Dictionary = m.spin(1.0, true)
		return float(r["total"]) > 0.0 and int(r["free_spins_awarded"]) == 0)
	sp._free_left = 5
	sp._free_line = sp.line_bet()
	sp.math.rng.seed = sd
	var c0: float = g.chips()
	sp._free_spin()
	var saved := float(g.ui.get("slots_free", {}).get("won", 0.0))
	_ok(g.chips() > c0 and absf(saved - (g.chips() - c0)) < 0.01, "the saved free spins total holds the last spin's win (%s of %s)" % [g.money(saved), g.money(g.chips() - c0)])
	# Less motion: free spins don't flash past.
	g.reduce_motion = true
	var left0: int = sp._free_left
	var t0 := Time.get_ticks_msec()
	while sp._free_left == left0 and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	var t1 := Time.get_ticks_msec()
	left0 = sp._free_left
	while sp._free_left == left0 and Time.get_ticks_msec() - t1 < 3000:
		await process_frame
	_ok(Time.get_ticks_msec() - t1 >= 300, "with Less motion free spins keep a readable pace (%d ms apart)" % (Time.get_ticks_msec() - t1))
	g.reduce_motion = false
	await _settle(sp)
	# A rebirth (or a Casino night ending) takes a feature with it, even on a
	# machine still open behind another section (a computer).
	sp._free_left = 4
	sp._free_line = sp.line_bet() * 100.0
	g.ui.erase("slots_free")   # what do_rebirth and night_end do
	var tb: float = sp.total_bet()
	c0 = g.chips()
	sp.spin()
	var paid := float(sp._last.get("paid", 0.0))
	_ok(not bool(sp._last.get("free", false)) and absf(g.chips() - (c0 - tb + paid)) < 0.01, "free spins gone from the save are not played")
	await _settle(sp)
	# Autospin started while a spin turns still plays all its spins.
	sp.math.rng.seed = _seed_for("classic", func(m):
		var r: Dictionary = m.spin(1.0, false)
		return float(r["total"]) == 0.0)
	sp.spin()
	sp._start_auto(10)
	sp._machine.slam()
	while sp._busy:
		await process_frame
	_ok(sp.auto_left == 10, "autospin started mid-spin still has all 10 to play (%d)" % sp.auto_left)
	# The Bonus card ends autospin, so nothing spins behind it.
	sp.auto_on = true
	sp.auto_left = 5
	sp._on_bonus()
	_ok(not sp.auto_on, "opening Bonus buy ends autospin")
	var kit = root.get_node("Kit")
	while kit.close_top():
		await create_timer(0.3).timeout
	sp.stop_auto()
	await _settle(sp)
	await leave.call()
	# A Casino night: no chips left but free spins waiting is not the end.
	g.casino["night"] = 2
	g.casino["chips"] = 0.0
	g.ui["slots_free"] = {"theme": "classic", "left": 3, "line": 1.0, "run": g.rebirths()}
	_ok(g.night_check() == "" and g.night_active(), "a Casino night waits for its free spins")
	var jn: Label = CasinoGame.jackpot_note()
	_ok(jn.text == "No jackpot on the house's chips." and not CasinoGame.bonus_fine_print().contains("jackpot"), "a Casino night's paytable and Bonus card promise no jackpot (%s | %s)" % [jn.text, CasinoGame.bonus_fine_print()])
	jn.free()
	g.casino["night"] = 0
	g.ui.erase("slots_free")
	g.casino["chips"] = 1.0e7


func _seed_for(th: String, want: Callable) -> int:
	## A maths seed whose spins do what a check needs (the page's own maths
	## is reseeded with it, so the real page plays those spins).
	for sd in range(1, 4000):
		if want.call(SlotMath.new(th, sd)):
			return sd
	return -1


func _settle(sp) -> void:
	## Plays out whatever is running (slamming the reels) until the page rests.
	var gd := 0
	while (sp._busy or sp._free_left > 0) and gd < 600:
		sp._machine.slam()
		await create_timer(0.1).timeout
		gd += 1


func _feature_checks(main, g) -> void:
	## 1.11.x: Neon Reef's tumbles and meter, Iron Vault's sticky wilds, and
	## the feature's state kept with the free spins on disk.
	# ---- Neon Reef: a spin with two or more tumbles.
	main.push(_slots().new("neon"))
	await create_timer(1.0).timeout
	var np = main._stack.back()
	np._bet_i = 0
	np._refresh_bet()
	var sd := _seed_for("neon", func(m): var r: Dictionary = m.spin(1.0, false); return (r["steps"] as Array).size() >= 2 and int(r["free_spins_awarded"]) == 0)
	_ok(sd > 0, "neon: a seed with tumbles found (%d)" % sd)
	var m = np._machine
	_ok(m.tumble and m.meter_rect().size.y > 0.0 and Rect2(Vector2.ZERO, m.size).encloses(m.meter_rect()), "neon: the meter sits inside the cabinet (%s in %s)" % [str(m.meter_rect()), str(m.size)])
	np.math.rng.seed = sd
	_ok(np.spin(), "neon: a tumbling spin starts")
	var res: Dictionary = np._last
	var landed_ok := false
	var tum_seen := false
	var fell := false
	var meters: Array = []
	var gd := 0
	while np._busy and gd < 2000:
		if m.tumbling() and not tum_seen:
			tum_seen = true
			landed_ok = m.cells == m._ids_grid(res["landing"]) and is_equal_approx(m.meter, float(res["meter_from"]))
			if out != "":
				await _shot("slots_neon_tumble_show")
		if m._tum_phase == "fall":
			fell = true
		if meters.is_empty() or not is_equal_approx(float(meters.back()), m.meter):
			meters.append(m.meter)
		await process_frame
		gd += 1
	_ok(tum_seen and landed_ok, "neon: the reels land on the landing grid with the meter at %s, then tumble" % SlotsPage.SlotMachine.x_text(float(res["meter_from"])))
	_ok(fell, "neon: the cells above fall into the gaps")
	_ok(m.cells == res["grid"], "neon: after the tumbles the machine shows the final grid")
	_ok(is_equal_approx(m.meter, float(res["meter"])) and float(res["meter"]) >= float(res["meter_from"]) + SlotMath.METER_STEP * 2.0 - 0.001, "neon: the meter ends at the result's %s (from %s)" % [SlotsPage.SlotMachine.x_text(float(res["meter"])), SlotsPage.SlotMachine.x_text(float(res["meter_from"]))])
	_ok(meters.size() >= (res["steps"] as Array).size() + 1, "neon: the meter fills a notch per tumble win (%s)" % str(meters))
	_ok(not m._is_hl(0, 0) or String(m.cells[0][0]) == "scatter", "neon: at rest no tumbled-away group stays lit")
	# Slam: straight to the end state, mid-tumble too.
	for when in ["reels", "tumble"]:
		while np._busy:
			await create_timer(0.1).timeout
		np.math.rng.seed = sd
		np.spin()
		var r2: Dictionary = np._last
		if when == "tumble":
			var w := 0
			while not m.tumbling() and w < 400:
				await process_frame
				w += 1
		else:
			await process_frame
		np._on_spin_pressed()
		_ok(not m.tumbling() and not m._spinning.has(true) and m.cells == r2["grid"] and is_equal_approx(m.meter, float(r2["meter"])), "neon: slam during the %s shows the final grid and %s at once" % [when, SlotsPage.SlotMachine.x_text(float(r2["meter"]))])
	await _settle(np)
	# Less motion: the tumbles swap with no fall, and still end at the result.
	g.reduce_motion = true
	np.math.rng.seed = sd
	np.spin()
	var r3: Dictionary = np._last
	var fell2 := false
	gd = 0
	while np._busy and gd < 2000:
		fell2 = fell2 or (m._tum_phase == "fall" and m._tum_dur > 0.0)
		await process_frame
		gd += 1
	g.reduce_motion = false
	_ok(not fell2 and m.cells == r3["grid"] and is_equal_approx(m.meter, float(r3["meter"])), "neon: with Less motion the tumbles swap without falling")
	main.pop()
	await create_timer(0.6).timeout
	# The meter carries through free spins, and over a restart.
	g.ui["slots_free"] = {"theme": "neon", "left": 2, "line": 1.0, "won": 0.0, "cost": 0.0, "run": g.rebirths(), "fs": {"meter": 3.5}}
	main.push(_slots().new("neon"))
	await create_timer(0.3).timeout
	var rp = main._stack.back()
	_ok(is_equal_approx(float(rp.math.fs["meter"]), 3.5) and is_equal_approx(rp._machine.meter, 3.5), "neon: free spins resumed from a save keep their meter (×3.5)")
	gd = 0
	while rp._last.is_empty() and gd < 100:
		await create_timer(0.1).timeout
		gd += 1
	var fr: Dictionary = rp._last
	_ok(is_equal_approx(float(fr.get("meter_from", 0.0)), 3.5), "neon: the next free spin starts at the saved meter (%s)" % str(fr.get("meter_from", "none")))
	var saved: Dictionary = g.ui.get("slots_free", {})
	_ok(saved.has("fs") and is_equal_approx(float(saved["fs"].get("meter", 0.0)), float(fr["meter"])), "neon: the save keeps the meter after that spin (%s)" % str(saved.get("fs", {})))
	if out != "":
		await _shot("slots_neon_free")
	await _settle(rp)
	_ok(not g.ui.has("slots_free") and is_equal_approx(rp._machine.meter, 1.0), "neon: when the feature ends the meter goes back to ×1")
	main.pop()
	await create_timer(0.6).timeout
	# An old save (no "fs"): a fresh feature.
	g.ui["slots_free"] = {"theme": "neon", "left": 1, "line": 1.0, "won": 0.0, "cost": 0.0, "run": g.rebirths()}
	main.push(_slots().new("neon"))
	await create_timer(0.3).timeout
	var op = main._stack.back()
	_ok(is_equal_approx(float(op.math.fs["meter"]), 1.0) and op._free_left == 1, "neon: free spins from an older save start the meter at ×1")
	await _settle(op)
	main.pop()
	await create_timer(0.6).timeout
	# ---- Iron Vault: a bought feature whose wilds land early and stay.
	main.push(_slots().new("vault"))
	await create_timer(1.0).timeout
	var vp = main._stack.back()
	vp._bet_i = 0
	vp._refresh_bet()
	var vsd := _seed_for("vault", func(mm):
		mm.free_begin()
		for i in 10:
			var rr: Dictionary = mm.spin(1.0, true)
			if not (rr["landed"] as Dictionary).is_empty():
				return i <= 5 and int(rr["free_spins_awarded"]) == 0
		return false)
	_ok(vsd > 0, "vault: a seed with an early wild found (%d)" % vsd)
	vp.math.rng.seed = vsd
	var vm = vp._machine
	var bought: bool = await vp.buy_bonus()
	_ok(bought, "vault: the bonus buy goes through")
	var kept_spinning := true
	var match_ok := true
	var most := 0
	var prev: Dictionary = {}
	var save_ok := false
	var shot_done := false
	gd = 0
	while (vp._busy or vp._free_left > 0) and gd < 3000:
		if vm._spinning.has(true):
			for c in prev:
				kept_spinning = kept_spinning and vm.sticky.has(c) and int(vm.sticky[c]) == int(prev[c])
			if not prev.is_empty() and out != "" and not shot_done:
				shot_done = true
				await _shot("slots_vault_sticky_spinning")
			vm.slam()
		var lr: Dictionary = vp._last
		if lr.has("sticky") and not vm._spinning.has(true) and vp._free_left > 0:
			var sk: Dictionary = lr["sticky"]
			var same: bool = sk.size() == vm.sticky.size()
			for c in sk:
				same = same and vm.sticky.has(int(c)) and int(vm.sticky[int(c)]) == int(sk[c]) and String(vm.cells[int(c) / 3][int(c) % 3]) == "wild"
			match_ok = match_ok and same
			most = maxi(most, sk.size())
			prev = sk.duplicate()
			var fsv: Dictionary = g.ui.get("slots_free", {}).get("fs", {})
			save_ok = save_ok or (not sk.is_empty() and fsv == vp.math.free_state() and (fsv.get("sticky", {}) as Dictionary).size() == sk.size())
		await create_timer(0.05).timeout
		gd += 1
	_ok(most > 0, "vault: wilds landed and stuck in free spins (%d at most)" % most)
	_ok(match_ok, "vault: the machine shows every sticky wild the maths holds, as a wild")
	_ok(kept_spinning, "vault: sticky wilds stay locked while the reels spin again")
	_ok(save_ok, "vault: the save holds the sticky wilds (Game.ui.slots_free.fs)")
	_ok(vm.sticky.is_empty() and not g.ui.has("slots_free"), "vault: the sticky wilds clear when the feature ends")
	var wx := true
	for wn in vp._last.get("wins", []):
		wx = wx and wn.has("x")
	_ok(wx, "vault: every free spin win says the multiplier it paid at")
	main.pop()
	await create_timer(0.6).timeout
	# Resumed from a save: the wild is back on the reels and keeps its ×5.
	g.ui["slots_free"] = {"theme": "vault", "left": 2, "line": 1.0, "won": 0.0, "cost": 0.0, "run": g.rebirths(), "fs": {"sticky": {"7": 5}}}
	main.push(_slots().new("vault"))
	await create_timer(0.3).timeout
	var rv = main._stack.back()
	_ok(int(rv.math.fs["sticky"].get(7, 0)) == 5 and int(rv._machine.sticky.get(7, 0)) == 5 and String(rv._machine.cells[2][1]) == "wild", "vault: free spins resumed from a save keep their sticky wild (×5 on reel 3)")
	if out != "":
		await _shot("slots_vault_resumed")
	gd = 0
	while rv._last.is_empty() and gd < 100:
		await create_timer(0.1).timeout
		gd += 1
	_ok(int((rv._last.get("sticky", {}) as Dictionary).get(7, 0)) == 5, "vault: the next free spin plays with it")
	await _settle(rv)
	_ok(rv._machine.sticky.is_empty() and not g.ui.has("slots_free"), "vault: and it clears at the end")
	# Every machine says how its own free spins pay.
	_ok(rv.math.free_mult_text() != SlotMath.new("classic").free_mult_text() and SlotMath.new("neon").free_mult_text() != SlotMath.new("classic").free_mult_text(), "each machine's free spins rule is its own")
	main.pop()
	await create_timer(0.6).timeout


# ---- the win limit -----------------------------------------------------------

class RichSlots extends SlotMath:
	## The machine's own spins, thrown again until one wins at least `least` bets.
	var least := 0.0
	func spin(bet_per_line: float, free := false) -> Dictionary:
		var r: Dictionary = super.spin(bet_per_line, free)
		while float(r["total"]) < least * total_bet(bet_per_line) or int(r["free_spins_awarded"]) > 0:
			r = super.spin(bet_per_line, free)
		return r


func _within(paid: float, stake: float) -> bool:
	## The limit cuts only the winnings: the stake comes back on top of it.
	return paid <= root.get_node("Game").casino_max_back(stake) + 0.01


func _free_paid_right(bp, lr: Dictionary, cost: float) -> bool:
	## A free spin's stake is its own bet, or what the bought bonus had not won
	## back before it, if that is more (SlotsPage._free_stake). `cost` is that
	## price: the page forgets it as the last spin lands.
	var g = root.get_node("Game")
	var before: float = float(bp._free_won) - float(lr["paid"])
	var stake: float = maxf(bp.math.total_bet(bp._free_line), cost - before)
	return absf(float(lr["paid"]) - minf(float(lr["total"]) * (1.0 - Data.JP_TRIM), g.casino_max_back(stake))) < 0.01


func _win_limit(main, g) -> void:
	## A win over the limit on every machine, forced: it pays the limit and the
	## bet, never more. (Left to luck, this came up once in many runs: 1.12.21.)
	g.reduce_motion = true
	var cap: float = g.casino_max_win()
	var chips0: float = g.chips()
	for th in ["classic", "neon", "vault"]:
		g.casino["chips"] = cap * 1000.0
		g.ui.erase("slots_free")   # free spins an earlier check won would play instead
		main.push(_slots().new(th))
		await create_timer(0.8).timeout
		var sp = main._stack.back()
		var rich := RichSlots.new(th)
		rich.least = 3.0
		sp.math = rich
		sp._ladder = [cap / rich.total_bet(1.0)]   # a bet as big as the limit
		sp._bet_i = 0
		var bet: float = sp.total_bet()
		var before: float = g.chips()
		var spun: bool = sp.spin()
		var paid := float(sp._last.get("paid", 0.0))
		_ok(spun and float(sp._last["total"]) * (1.0 - Data.JP_TRIM) > g.casino_max_back(bet) and _within(paid, bet), "%s: a forced win over the limit stays within it (bet %s, won %s, paid %s)" % [th, g.money(bet), g.money(float(sp._last["total"])), g.money(paid)])
		_ok(absf(paid - g.casino_max_back(bet)) < 0.01 and absf(g.chips() - (before - bet + paid)) < 0.01, "%s: it pays the limit with the bet on top, chips exact" % th)
		while sp._busy or sp._free_left > 0:
			sp._machine.slam()
			await create_timer(0.1).timeout
		if th == "classic":
			await _free_win_limit(sp, g, rich, cap / rich.total_bet(1.0))
		main.pop()
		await create_timer(0.6).timeout
	g.casino["chips"] = chips0
	g.reduce_motion = false


func _free_win_limit(sp, g, rich: RichSlots, line: float) -> void:
	## A bought bonus whose spins all win big: under its price, then past it.
	rich.least = 15.0
	var cost: float = rich.bonus_buy_cost(line)
	_ok(sp.buy_bonus(line), "a bonus is bought at a bet as big as the limit")
	var seen: Dictionary = {}
	var wins := 0
	var cut := 0
	var right := true
	var guard := 0
	while (sp._busy or sp._free_left > 0) and guard < 600:
		var lr: Dictionary = sp._last
		if not is_same(lr, seen) and bool(lr.get("free", false)) and float(lr.get("total", 0.0)) > 0.0:
			seen = lr
			wins += 1
			cut += int(float(lr["paid"]) < float(lr["total"]) * (1.0 - Data.JP_TRIM) - 0.01)
			right = right and _free_paid_right(sp, lr, cost)
		sp._machine.slam()
		await process_frame
		guard += 1
	_ok(right and wins >= 5 and cut > 0, "its free spins pay the limit with their stake on top, never more (%d wins, %d cut)" % [wins, cut])


func _full_bet(main, g) -> void:
	## A bet over half your chips is played as paid. The page rebuilt its bets
	## from the chips left while the stake was taken, so the reels ran at less.
	var chips0: float = g.chips()
	g.reduce_motion = true
	for th in ["classic", "neon", "vault"]:
		for have in [1.0e6, 1.5e6]:   # all of them, and two thirds
			g.ui.erase("slots_free")
			g.casino["chips"] = have
			main.push(_slots().new(th))
			await create_timer(0.8).timeout
			var sp = main._stack.back()
			sp.refresh()
			sp._bet_i = sp._ladder_at(1.0e6)
			sp._last_refresh_ms = -100000   # the stake's own change redraws the page at once
			var bet: float = sp.total_bet()
			var spun: bool = sp.spin()
			var took: float = have + float(sp._last["paid"]) - g.chips()
			_ok(spun and absf(bet - 1.0e6) < 0.01 and absf(took - bet) < 0.01 and absf(float(sp._last["total_bet"]) - bet) < 0.01, "%s: a bet of %s from %s chips is played as paid (took %s, played %s)" % [th, g.money_short(bet), g.money_short(have), g.money_short(took), g.money_short(float(sp._last["total_bet"]))])
			main.pop()
			await create_timer(0.6).timeout
	g.ui.erase("slots_free")
	g.casino["chips"] = chips0
	g.reduce_motion = false
