extends "res://tests/round16b_test.gd"
## Round 18: several messages at once. None is lost, out of date, or hidden
## behind another, and none hides a button.
##   godot --headless --path game -s res://tests/round18c_test.gd               (phone, 320 x 568)
##   godot --headless --path game -s res://tests/round18c_test.gd -- --desktop  (PC, 1280 x 720)


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1280, 720) if kit.desktop else Vector2i(320, 568)
	g.sim_time = -1.0
	g._tz_ms = 1 << 60
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	await _none_lost()
	await _only_the_newest()
	await _claimed_goals()
	await _sun_comes_next()
	await _not_in_a_new_game()
	await _need_notes()
	await _one_after_another()
	await _reborn()
	await _over_a_popup()
	await _in_my_pc()
	await _close_under_a_note()
	await _guide_off_earn()
	await _guide_count()
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _hush() -> void:
	## Nothing showing and nothing waiting.
	while kit.close_top():
		await create_timer(0.3).timeout
	kit.clear_passing()
	await process_frame


func _notes() -> Array:
	var out: Array = []
	if is_instance_valid(kit._toast):
		out.append(String(kit._toast.get_meta("text", "")))
	return out + kit._toast_q.map(func(q): return String(q[0]))


func _none_lost() -> void:
	await _hush()
	var notes := ["Can't save", "Crash paid", "Your editor left", "Badge won", "Camera installed", "Dividends paid", "Update ready"]
	for n in notes:
		kit.toast(n)
	_ok(_notes() == notes, "lost: seven notes at once all get their turn (%s)" % str(_notes()))
	await _hush()


func _only_the_newest() -> void:
	## Quick level ups said "Level 7", "Level 8", then "Level 9", seconds late.
	await _hush()
	await _at(0)
	var earn = main._pages[0]
	g.cash = 1.0e12
	for i in 5:
		earn._on_level_up()
		await create_timer(0.02).timeout
	var said := _notes().filter(func(t): return String(t).begins_with("Level "))
	_ok(g.level >= 4, "newest: (setup) quick level ups go through (level %d)" % g.level)
	_ok(said.size() == 2 and String(said[-1]).begins_with("Level %d " % g.level), "newest: only the last level waits its turn (%s)" % str(said))
	await _hush()
	g.rival_beaten.emit(3)
	g.rival_beaten.emit(4)
	g.rival_beaten.emit(5)
	said = _notes().filter(func(t): return String(t).begins_with("Passed "))
	_ok(said.size() == 2, "newest: a run of rivals passed leaves the last one waiting (%s)" % str(said))
	await _hush()


func _claimed_goals() -> void:
	## "claim it in Goals" came up after the goal was claimed.
	await _hush()
	for i in 3:
		g.add_reward("r18:%d" % i, "goal", "Goal %d" % i, 1000.0)
		g.goal_done.emit("daily", "Goal %d" % i, 1000.0)
	await create_timer(0.3).timeout
	_ok(is_instance_valid(kit._cele_root) and kit._cele_queue.size() == 2, "claimed: (setup) one card shows, two wait")
	g.claim("r18:1")
	await create_timer(3.9).timeout
	var line := _card_text()
	_ok(line.contains("Goal 2"), "claimed: the claimed goal's card is skipped, the other still comes (%s)" % line)
	g.claim("r18:0")
	g.claim("r18:2")
	await _hush()


func _card_text() -> String:
	if not is_instance_valid(kit._cele_root):
		return ""
	return " / ".join(kit._cele_root.find_children("*", "Label", true, false).map(func(l): return l.text))


func _sun_comes_next() -> void:
	## A 15 second Frenzy was announced after every goal card, most of it gone.
	await _hush()
	await _at(0)
	for i in 3:
		kit.celebrate("Goal done", "Goal %d" % i, "£1")
	await create_timer(0.3).timeout
	g.frenzy_until = g.now() + 15.0
	kit.celebrate("Golden sun", "Frenzy", "×7", g.frenzy_active, true)
	_ok(kit._cele_queue.size() == 3 and String(kit._cele_queue[0][0]) == "Golden sun", "sun: its card is next in line")
	var src := FileAccess.get_file_as_string("res://scripts/golden_sun.gd")
	_ok(src.contains("Game.frenzy_active, true)") and src.contains("Game.rush_active, true)"), "sun: a caught sun asks for that")
	g.frenzy_until = 0.0
	await create_timer(3.9).timeout
	var t := _card_text()
	_ok(t.contains("Goal 1"), "sun: a Frenzy that is over is not announced (%s)" % t)
	await _hush()


func _not_in_a_new_game() -> void:
	await _hush()
	kit.toast("Old one")
	kit.toast("Old two")
	await create_timer(1.1).timeout   # (a start is told apart to the second)
	g.reset_game()
	kit.toast("New one")
	await create_timer(3.4).timeout
	_ok(_notes() == ["New one"], "new game: the old game's waiting notes stay with it, the new one's come (%s)" % str(_notes()))
	await _hush()


func _buttons_under(r: Rect2, inside: Node) -> Array:
	return inside.find_children("*", "BaseButton", true, false).filter(func(b):
		return b.is_visible_in_tree() and b.get_global_rect().grow(-2.0).intersects(r)).map(func(b): return String(b.get("text")))


func _over_a_popup() -> void:
	await _hush()
	await _at(0)
	g.cash = 1.0e9
	g.counters["rivals"] = float(Data.RIVALS.size())   # nobody left to pass: no note from outside
	await create_timer(1.2).timeout
	await _hush()
	# One showing when a pop-up opens.
	kit.toast("Dividends paid")
	await create_timer(0.7).timeout
	kit.alert("An offer", "Today only", [{"text": "Take it", "style": "primary"}, {"text": "No thanks", "style": "plain"}])
	await create_timer(0.7).timeout
	var pop: Control = kit._stack[-1]["root"]
	_ok(_notes() == ["Dividends paid"] and kit._toast.get_index() > pop.get_index() and kit._toast.modulate.a > 0.9, "pop-up: a note just said stays readable over a pop-up that opens (%s, order %d over %d)" % [str(_notes()), kit._toast.get_index(), pop.get_index()])
	_ok(_buttons_under(kit._toast.get_global_rect(), pop).is_empty(), "pop-up: and covers none of its buttons")
	await _hush()
	# One said while a tall sheet is up.
	TradeSheet.open("coin", "BTC", "buy")
	await create_timer(0.9).timeout
	_ok(kit.has_open(), "pop-up: (setup) a trade sheet is open")
	kit.toast("Rainy week in the city: shops and taxis earn less", true)
	await create_timer(0.7).timeout
	var hit := _buttons_under(kit._toast.get_global_rect(), kit._stack[-1]["root"])
	_ok(hit.is_empty(), "pop-up: a note over a tall sheet covers none of its buttons (%s)" % str(hit))
	var scr: Rect2 = Rect2(Vector2.ZERO, kit.screen())
	_ok(scr.encloses(kit._toast.get_global_rect()), "pop-up: and is whole on the screen")
	await _hush()


func _in_my_pc() -> void:
	await _hush()
	g._pc_grant(["wallet"])
	if kit.desktop:
		# The first-day guide's slim line lay over the taskbar and its Start: the page now ends above it (1.13).
		g.ui["guide_done"] = false
		g.ui["guide_step"] = 0
		await _at(8)
		Guide.maybe_start(main)
		await create_timer(1.0).timeout
		var gd = null
		for c in root.find_children("*", "", true, false):
			if c is Guide:
				gd = c
		var bar := get_first_node_in_group("pc_taskbar") as Control
		_ok(gd != null and gd._card.is_visible_in_tree() and bar != null and bar.is_visible_in_tree(), "My PC: (setup) the guide's line and the taskbar show")
		if gd != null and bar != null:
			_ok(gd._card.get_global_rect().position.y >= bar.get_global_rect().end.y and gd._card.get_global_rect().end.y <= root.get_visible_rect().end.y, "My PC: the guide's line has a row of its own under the taskbar (line %s, bar %s)" % [gd._card.get_global_rect(), bar.get_global_rect()])
			main.show_page(4)
			await create_timer(0.6).timeout
			_ok(main._pages[4].get_global_rect().end.y <= gd._card.get_global_rect().position.y, "guide on a computer: the page ends above its line")
			gd.queue_free()
		return
	main._last_push_ms = -100000
	main.open_pc("wallet")
	await create_timer(1.6).timeout
	_ok(kit._pc_toast_y() >= 0.0, "My PC: (setup) an app is open")
	kit.toast("Rainy week in the city: shops and taxis earn less", true)
	await create_timer(0.7).timeout
	kit.celebrate("Goal done", "Collect rent", "£1")
	await create_timer(1.0).timeout
	_ok(is_instance_valid(kit._toast) and not is_instance_valid(kit._cele_root), "My PC: a card waits for the note it would cover")
	await create_timer(4.2).timeout
	_ok(is_instance_valid(kit._cele_root), "My PC: then it comes")
	kit.toast("Dividends paid")
	await create_timer(0.7).timeout
	var card: Control = kit._cele_root.find_children("*", "PanelContainer", true, false)[0] if is_instance_valid(kit._cele_root) and not kit._cele_root.find_children("*", "PanelContainer", true, false).is_empty() else null
	if card == null and is_instance_valid(kit._cele_root):
		for l in kit._cele_root.find_children("*", "Label", true, false):
			card = l
	_ok(card != null and not card.get_global_rect().intersects(kit._toast.get_global_rect()), "My PC: a note said during a card is clear of it")
	await _hush()


func _tap_real(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)
		await process_frame
		await process_frame


func _close_under_a_note() -> void:
	## The smallest phone at Extra text: the trade sheet fills the screen, so a
	## two-line note does lie over Close. A tap there still closes it.
	if kit.desktop:
		return
	await _hush()
	main._clear_stack()
	await _at(0)
	var was: float = float(g.ui.get("text_size", 1.0))
	g.ui["text_size"] = 1.3
	root.size = Vector2i(321, 568)
	root.size = Vector2i(320, 568)
	await create_timer(0.8).timeout
	g.cash = 1.0e9
	TradeSheet.open("coin", "BTC", "buy")
	await create_timer(1.0).timeout
	kit.toast("Rainy week in the city: shops and taxis earn less", true)
	await create_timer(0.8).timeout
	var close: Button = null
	for b in root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text == "Close":
			close = b
	_ok(close != null and is_instance_valid(kit._toast), "Extra text: (setup) a trade sheet with Close, and a note")
	if close != null and is_instance_valid(kit._toast):
		var c := close.get_global_rect().get_center()
		_ok(kit._toast.get_global_rect().has_point(c), "Extra text: (setup) the note lies over Close")
		await _tap_real(c)
		await create_timer(0.8).timeout
		_ok(not kit.has_open(), "Extra text: a tap on Close through the note closes the sheet")
	g.ui["text_size"] = was
	root.size = Vector2i(321, 568)
	root.size = Vector2i(320, 568)
	await _hush()


func _guide_at(step: int, firms: Array, cash: float):
	## The first-day guide on this step, with what a player has by then.
	for c in get_nodes_in_group("guide"):
		c.free()
	await _hush()
	main._clear_stack()
	g.reset_game()
	g.taps = 9 if step > 0 else 0
	g.cash = 1.0e9
	if step >= 2:
		g.level = 2
	for id in firms:
		g.open_business(id, "Sam " + id)
		g.biz[id]["units"] = 2 if step >= 4 else 1
	if step >= 9:
		g.buy_pc()
	g.recalc()
	g.cash = cash
	await _at(0)
	g.ui["guide_done"] = false
	g.ui["guide_step"] = step
	Guide.maybe_start(main)
	await create_timer(0.4).timeout
	return get_first_node_in_group("guide")


func _guide_off_earn() -> void:
	## Away from Earn the early steps had no ring on a computer, and on a phone
	## none under a page opened over Earn: words with nothing to tap.
	var home: Control = main.nav_button(0) if kit.desktop else main._nav._buttons[0]
	for it in [[0, [], 0.0], [1, [], 0.0], [1, [], 5000.0], [2, [], 0.0], [7, ["shop", "taxi", "shipping"], 9.0], [8, ["shop"], 9000.0], [9, ["shop"], 9000.0]]:
		var gd = await _guide_at(it[0], it[1], it[2])
		if gd == null or gd._step != it[0]:
			_ok(false, "guide: (setup) step %d is on" % (int(it[0]) + 1))
			continue
		if kit.desktop:
			if int(it[0]) > 2:
				continue   # these ring the sidebar's own Goals and My PC
			main.show_page(1)
		else:
			main._last_push_ms = -100000
			main.push(load("res://scripts/settings_page.gd").new())
		await create_timer(0.9).timeout
		if not gd._card.is_visible_in_tree():
			_ok(not kit.desktop and gd._step_target() == "tower", "guide: step %d waits for the page over Earn to close" % (gd._step + 1))
			continue
		_ok(gd._text.text.begins_with("Back on Earn: ") and gd._ring.size != Vector2.ZERO and gd._ring.grow(2.0).encloses(Rect2(home.get_global_rect().position - gd.global_position, home.size)),
			"guide: step %d away from Earn says so and rings Earn (%s, ring %s)" % [gd._step + 1, gd._text.text, str(gd._ring)])
		await _tap_real(gd._ring.get_center())
		await create_timer(0.9).timeout
		_ok(main._current == 0 and main._stack.is_empty() and gd._ring.size != Vector2.ZERO and gd._step_target() != "tab0", "guide: step %d, that tap goes there and the ring moves on (%s)" % [gd._step + 1, gd._step_target()])


func _guide_count() -> void:
	## Goals open with the third company. Passing that step by read 7/10, 9/10.
	for goals in [false, true]:
		var gd = await _guide_at(6, ["shop", "taxi", "shipping"] if goals else ["shop"], 900.0)
		var was: String = gd._count.text
		main.show_page(3)
		await create_timer(0.6).timeout
		var want := ["Guide · 7/10", "Guide · 8/10"] if goals else ["Guide · 7/9", "Guide · 8/9"]
		_ok([was, gd._count.text] == want, "guide: the count has no gap, Goals %s (%s, %s)" % ["open" if goals else "still shut", was, gd._count.text])
		if goals:
			_ok(String(Guide.STEPS[gd._step][0]) == "goals", "guide: with Goals open their step shows")
			main.show_page(0)
			await create_timer(0.8).timeout
			await _tap_real(gd._ring.get_center())
			await create_timer(1.2).timeout
			_ok(String(Guide.STEPS[gd._step][0]) == "pc", "guide: a tap on its ring opens Goals and the guide moves on")


func _need_notes() -> void:
	## Ten taps on a dear button: only the newest "Need" waits, and a full
	## queue never drops a save that failed.
	await _hush()
	kit.toast("Badge won")
	kit.toast("Can't save. Free some space.")
	for i in 10:
		kit.toast("Need £%d more" % (100 - i))
	_ok(_notes() == ["Badge won", "Can't save. Free some space.", "Need £91 more"], "need: ten taps leave one note waiting (%s)" % str(_notes()))
	for i in 9:
		kit.toast("Note %d" % i)
	_ok(_notes().has("Can't save. Free some space.") and _notes().has("Note 8") and kit._toast_q.size() == 6, "need: a full queue keeps the save warning (%s)" % str(_notes()))
	await _hush()


func _one_after_another() -> void:
	## Pop-ups opened one after another each started the note again: it never
	## left, and held up the rest.
	await _hush()
	await _at(0)
	kit.toast("Dividends paid")
	kit.toast("Next one")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 9000 and _notes().has("Dividends paid"):
		await create_timer(1.2).timeout
		while kit.close_top():
			pass
		await create_timer(0.02).timeout
		kit.alert("Pop-up %d" % (Time.get_ticks_msec() - t0), "Words", [{"text": "Close", "style": "plain"}])
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	_ok(not _notes().has("Dividends paid"), "one after another: a note leaves in time while pop-ups keep opening (%.1f s)" % took)
	await _hush()


func _reborn() -> void:
	## "Level 40" and "Need £5 more" from the last run were read out in the new one.
	await _hush()
	main._clear_stack()
	g.reset_game()
	g.ui["guide_done"] = true
	g.rebirth["count"] = 3
	g.cash = 1.0e13
	g.recalc()
	if kit.desktop:
		main.show_page(main.SEC_REBIRTH)
	else:
		main._last_push_ms = -100000
		main.push(RebirthPage.new())
	await create_timer(0.9).timeout
	var page = root.find_children("*", "", true, false).filter(func(n): return n is RebirthPage)[0]
	await _hush()
	# With the old note showing, or waiting behind another old one.
	for first in [["Level 40 · £3M a tap", "level"], ["Need £5 more", ""]]:
		await _hush()
		kit.toast(first[0], false, first[1])
		kit.toast("Level 41 · £4M a tap", true, "level")
		kit.toast("Dividends paid")
		kit.drop_run_notes()
		_ok(_notes() == ["Dividends paid"], "reborn: with \"%s\" on show, both old notes go (%s)" % [first[0], str(_notes())])
	await _hush()
	kit.toast("Badge won")
	kit.toast("Level 40 · £3M a tap", true, "level")
	kit.toast("Need £5 more")
	kit.toast("Dividends paid")
	page._do_rebirth()
	_ok(g.rebirths() == 4 and not "|".join(_notes()).contains("Level 40") and not "|".join(_notes()).contains("Need") and _notes().has("Dividends paid"), "reborn: the last run's level and Need notes go, the rest stay (%s)" % str(_notes()))
	await create_timer(0.6).timeout
	await _hush()
	main._clear_stack()
	g.reset_game()
