extends SceneTree
## Fast clicking: an auto clicker at about 1,000 clicks a second on the Earn
## tower, as real input (touches on the phone; mouse clicks and Space on the
## PC). Run it twice:
##   godot --headless --path game -s res://tests/fastclick_test.gd               (phone)
##   godot --headless --path game -s res://tests/fastclick_test.gd -- --desktop  (PC)
## Checks, over a few seconds of clicking:
##   - frames stay inside a loose budget (headless, other suites running);
##   - every click counts towards the combo, but the tower is not redrawn per
##     click, the "+£" numbers, tweens, sparks and sounds stay capped, and the
##     card's nodes, the tree's nodes and the orphans come back to where they
##     were (no leak);
##   - the money paid is what the 7 a second cap allows, and the "+£" numbers
##     and the paid taps add up to the cash gained;
##   - the cash figure (Earn's big number on the phone, the status bar's on
##     the PC) never runs backwards or ahead of the cash while it glides, sits
##     still on its line (no sideways jitter), and equals the cash once idle.

const SECS := 4.0
const CPS := 1000.0
# Wall-clock limits, wide enough for a busy machine (five lanes at once, or
# other helpers): they catch a real stall, not a slow CI minute.
const FRAME_AVG_MS := 50.0     # the game runs at 60 fps: three frames on average is already a bad stutter
const FRAME_MAX_MS := 600.0    # one hitch at most this long
const TWEENS_MAX := 40
const SPARKS_MAX := 200
const REDRAWS_PER_S := 12.0    # the tower card itself (it idles at 2 to 4 a second)
const NODES_SLACK := 400       # the tree may grow by Recent's lines (at most 60) and new goal rows

var fails := 0
var g
var kit
var main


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


func _subtree(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _subtree(ch)
	return c


func _floaters(card) -> int:
	var n := 0
	for c in (card._fx_top as Node).get_children():
		if c is Label and c.has_meta("tap_float") and (c as Label).visible:
			n += 1
	return n


func _cash_label() -> Label:
	## The cash on show while clicking the tower: Earn's own big figure (1.6:
	## on a computer too, where the status bar leaves its cash out on Earn).
	return main._pages[0]._worth


func _income_line() -> Control:
	## Income an hour under the cash (a computer: Earn's rate line).
	return main._pages[0].find_child("RateLine", true, false) as Control


func _cash_text(v: float) -> String:
	return g.cash_text(v)


func _num(t: String) -> float:
	## The figure as a number ("£1,234.56" is 1234.56). Only small sums here.
	var s := ""
	for ch in t:
		if ch in "0123456789.":
			s += ch
	return float(s) if s != "" else 0.0


func _click(p: Vector2, i: int) -> void:
	## One click as a player's device sends it: a touch (the phone turns it
	## into a mouse press, as on a real phone), a mouse click, or on the PC
	## every fourth one Space.
	var at := p + Vector2(i % 5, i % 3)   # an auto clicker's hand is steady, but not perfectly
	if not kit.desktop:
		for down in [true, false]:
			var t := InputEventScreenTouch.new()
			t.index = 0
			t.pressed = down
			t.position = at
			Input.parse_input_event(t)
	elif i % 4 == 3:
		for down in [true, false]:
			var k := InputEventKey.new()
			k.keycode = KEY_SPACE
			k.physical_keycode = KEY_SPACE
			k.pressed = down
			root.push_input(k, true)
	else:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = at
			e.global_position = at
			if down:
				e.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(e, true)


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	Engine.max_fps = 60
	var tag := "PC" if kit.desktop else "phone"
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.ui["tap_buzz"] = true   # the phone's tap buzz on: its calls are capped too
	g.reduce_motion = false   # every effect on
	g.counters["rivals"] = float(Data.RIVALS.size())
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.away_unseen = false
	g.streak_unseen = []
	while kit.close_top():
		await create_timer(0.3).timeout
	main.show_page(0)
	await create_timer(1.0).timeout
	var earn = main._pages[0]
	var card = earn._card
	var p: Vector2 = card.get_global_rect().get_center() + Vector2(0, 40)
	_ok(card.get("_fx_top") != null, "%s: the tower has its own layer for tap effects" % tag)
	if card.get("_fx_top") == null:
		print("Failures: ", fails)
		quit(1)
		return
	# One click first, so the combo counter exists; then a pause longer than
	# the combo's gap, so the run's first click starts a new combo at 1.
	_click(p, 0)
	await create_timer(2.2).timeout

	var nodes0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orph0 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var card0 := _subtree(card)
	var tweens0 := get_processed_tweens().size()
	var cash0: float = g.cash
	var taps0: int = g.taps
	# 1.11.2: a long combo finds "In the zone", which pays a gift; count it
	# apart so this still compares the taps alone.
	var gifts := [0.0]
	g.secret_found.connect(func(_n: String, v: float): gifts[0] += v)
	var paid := [0, 0.0]
	card.tapped.connect(func(v: float, _crit: bool):
		paid[0] += 1
		paid[1] += v)
	var floats := [0, 0.0]
	(card._fx_top as Node).child_entered_tree.connect(func(n: Node):
		if n is Label and n.has_meta("tap_float"):
			floats[0] += 1)
	var redraws := [0]
	card.draw.connect(func(): redraws[0] += 1)
	var lab := _cash_label()
	var lab_x := lab.get_global_rect().position.x
	var inc_x := _income_line().get_global_rect().position.x if kit.desktop else 0.0
	var lab_len := lab.text.length()
	var lab_len0 := lab_len

	var sent := 0
	var frames := 0
	var ft_sum := 0.0
	var ft_max := 0.0
	var max_float := 0
	var max_tw := 0
	var max_card := 0
	var max_sparks := 0
	var sounds := 0
	var fx_prev: int = card._fx_ms
	var back := 0
	var ahead := 0
	var moved := 0
	var last := _num(lab.text)
	var calib0 := _calib_ms()
	var t0 := Time.get_ticks_usec()
	var prev := t0
	while Time.get_ticks_usec() - t0 < int(SECS * 1e6):
		var due := int(float(Time.get_ticks_usec() - t0) / 1e6 * CPS)
		while sent < due:
			_click(p, sent)
			sent += 1
		await process_frame
		frames += 1
		var now := Time.get_ticks_usec()
		var ms := float(now - prev) / 1000.0
		prev = now
		ft_sum += ms
		ft_max = maxf(ft_max, ms)
		max_float = maxi(max_float, _floaters(card))
		max_tw = maxi(max_tw, get_processed_tweens().size())
		max_card = maxi(max_card, _subtree(card))
		if card._fx_front != null:
			max_sparks = maxi(max_sparks, (card._fx_front._sparks as Array).size())
		if card._fx_ms != fx_prev:
			fx_prev = card._fx_ms
			sounds += 1
		var shown := _num(lab.text)
		if shown < last - 0.001:
			back += 1
		if shown > g.cash + 0.006:
			ahead += 1
		last = shown
		# The phone centres its cash: it may step over when it gains a digit,
		# never while the digits count up. A computer's sits at the left edge.
		var lx := lab.get_global_rect().position.x
		# The step can land a frame after the new digit, so the length must
		# have held for two samples.
		if absf(lx - lab_x) > 0.5 and (kit.desktop or (lab.text.length() == lab_len and lab_len == lab_len0)):
			moved += 1
		lab_x = lx if not kit.desktop else lab_x
		lab_len0 = lab_len
		lab_len = lab.text.length()
		if kit.desktop and absf(_income_line().get_global_rect().position.x - inc_x) > 0.5:
			moved += 1
	var secs := float(Time.get_ticks_usec() - t0) / 1e6
	var combo_end: int = card._combo
	await create_timer(2.5).timeout

	var rate := float(sent) / secs
	print("INFO  %s: %d clicks in %.1f s (%.0f a second), %d frames, %d paid taps" % [tag, sent, secs, rate, frames, paid[0]])
	_ok(rate >= CPS * 0.6, "%s: about %d clicks a second went in (%.0f)" % [tag, int(CPS), rate])
	var avg := ft_sum / maxf(1.0, float(frames))
	# The budgets are for a quiet machine. A loaded one (other lanes, other
	# helpers) runs everything slower, so they scale by a fixed CPU loop
	# (about 80 ms when quiet), timed before and after the run, keeping the
	# slower. Never below the budget and never past 1.5 times it (the budgets
	# are already wide), so a real stutter still fails (at load 35 on 4 cores
	# frames stayed near 17 ms).
	var slow := clampf(maxf(calib0, _calib_ms()) / 80.0, 1.0, 1.5)
	_ok(avg <= FRAME_AVG_MS * slow and ft_max <= FRAME_MAX_MS * slow, "%s: frames stay smooth (average %.1f ms, longest %.1f ms; budget %.0f and %.0f ms, machine x%.1f)" % [tag, avg, ft_max, FRAME_AVG_MS * slow, FRAME_MAX_MS * slow, slow])
	_ok(combo_end == sent, "%s: every click counts towards the combo, paid or not (%d of %d)" % [tag, combo_end, sent])
	# Money: the cap, and every paid tap adds up to the cash gained.
	var n_paid: int = g.taps - taps0
	_ok(n_paid == paid[0], "%s: one tapped signal per paid tap (%d, %d)" % [tag, paid[0], n_paid])
	_ok(n_paid <= 7 + int(ceil(7.0 * secs)) + 1 and n_paid >= int(7.0 * secs * 0.85), "%s: paid taps are what 7 a second allows (%d in %.1f s)" % [tag, n_paid, secs])
	var gained: float = g.cash - cash0 - float(gifts[0])
	_ok(absf(gained - float(paid[1])) < 0.01, "%s: the cash gained is the paid taps' sum (%s, %s)" % [tag, g.money_short(gained), g.money_short(paid[1])])
	# What a click shows: capped, coalesced, and gone again afterwards.
	_ok(redraws[0] <= int(REDRAWS_PER_S * secs), "%s: the tower is not redrawn per click (%d redraws in %.1f s)" % [tag, redraws[0], secs])
	_ok(floats[0] >= 1 and floats[0] <= int(secs * 1000.0 / float(card.FLOAT_GAP_MS)) + 2, "%s: at most one \"+£\" number per %d ms (%d)" % [tag, card.FLOAT_GAP_MS, floats[0]])
	_ok(max_float <= card.FLOAT_MAX + 1, "%s: live \"+£\" numbers stay capped (%d)" % [tag, max_float])
	_ok(sounds <= int(secs * 1000.0 / float(card.FX_GAP_MS)) + 2, "%s: tap sounds and buzzes at most one per %d ms (%d)" % [tag, card.FX_GAP_MS, sounds])
	_ok(max_tw <= TWEENS_MAX and max_sparks <= SPARKS_MAX, "%s: tweens and sparks stay bounded (%d tweens, %d sparks)" % [tag, max_tw, max_sparks])
	_ok(max_card <= card0 + 40, "%s: the tower card holds few nodes while clicking (%d, from %d)" % [tag, max_card, card0])
	var card1 := _subtree(card)
	var nodes1 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orph1 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_ok(card1 <= card0, "%s: the tower card is back to its nodes or fewer afterwards (%d, was %d; a passing effect may have been live at the start)" % [tag, card1, card0])
	_ok(orph1 <= orph0, "%s: no orphan nodes (%d, was %d)" % [tag, orph1, orph0])
	_ok(nodes1 <= nodes0 + NODES_SLACK, "%s: the tree does not grow with the clicks (%d nodes, was %d)" % [tag, nodes1, nodes0])
	_ok(get_processed_tweens().size() <= tweens0 + 2, "%s: tweens are back afterwards (%d, was %d)" % [tag, get_processed_tweens().size(), tweens0])
	# The money counter.
	_ok(back == 0 and ahead == 0, "%s: the cash figure never ran backwards or ahead of the cash (%d back, %d ahead)" % [tag, back, ahead])
	_ok(moved == 0, "%s: %s still on the line (%d moves)" % [tag, "the cash figure and its income line hold" if kit.desktop else "the cash figure holds (but for a new digit)", moved])
	_ok(lab.text == _cash_text(g.cash), "%s: idle, the cash figure is the cash (%s, %s)" % [tag, lab.text, _cash_text(g.cash)])
	# An idle second more: still exact, nothing left gliding.
	g.cash += 123.45
	await create_timer(1.2).timeout
	_ok(lab.text == _cash_text(g.cash), "%s: it lands exactly on a new sum too (%s, %s)" % [tag, lab.text, _cash_text(g.cash)])
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _calib_ms() -> float:
	## Time a fixed loop twice and keep the faster run (machine speed right
	## now; the same loop as stress_test).
	var best := INF
	for k in 2:
		var t := Time.get_ticks_msec()
		var x := 0.0
		for i in 2000000:
			x += sqrt(float(i)) * 0.5
		best = minf(best, float(Time.get_ticks_msec() - t) + (0.0 if x > 0.0 else 1.0))
	return best
