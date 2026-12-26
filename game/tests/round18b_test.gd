extends "res://tests/round17b_test.gd"
## Round 18: the game with its settings changed: every setting is kept through
## a restart, a restore, a new game, a reset and a rebirth; big text and
## scientific numbers never push a page past the screen or cut its words.
##   godot --headless --path game -s res://tests/round18b_test.gd               (phone)
##   godot --headless --path game -s res://tests/round18b_test.gd -- --desktop  (PC)

const SETS := {"tap_buzz": true, "sci": true, "news_quiet": true, "keep_awake": true, "rotate": false, "vol": 0.0, "vol_fx": 0.25,
	"vol_ui": 0.0, "text_size": 1.15, "cas_mute": true, "auto_fx_off": true, "auto_idle": true}


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g.reduce_motion = false
	g._tz_ms = 1 << 60
	_wipe_slots()
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	_settings_kept()
	if kit.desktop:
		await _homes_fit()
		await _tall_window_keeps_the_keys()
	else:
		await _chips_after_a_turn()
		await _long_numbers_fit()
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _plain_settings() -> void:
	## Back to how a new player has them.
	for k in SETS:
		g.ui.erase(k)
	g.sci = false
	g.reduce_motion = false
	g.vibrate = true


func _change_all() -> void:
	for k in SETS:
		g.ui[k] = SETS[k]
	g.sci = true
	g.reduce_motion = true
	g.vibrate = false


func _kept(when: String) -> void:
	var lost: Array = []
	for k in SETS:
		if str(g.ui.get(k, "none")) != str(SETS[k]):
			lost.append(k)
	if not g.sci:
		lost.append("scientific numbers in use")
	if not g.reduce_motion:
		lost.append("Less motion")
	if g.vibrate:
		lost.append("Buzz")
	_ok(lost.is_empty(), "settings: all 14 kept after %s %s" % [when, str(lost)])


func _settings_kept() -> void:
	_grown()
	g.started_at -= 5000.0
	var plain: String = g.backup_code()
	_change_all()
	g.save_game()
	_plain_settings()
	g.load_game()
	_kept("a restart")
	g.restore_code(plain)
	_kept("a restore of a code from before")
	g.save_game()
	g.switch_slot(2)
	_kept("a new game in another slot")
	g.switch_slot(1)
	_kept("the way back")
	g.reset_game()
	_kept("a reset")
	_grown()
	_change_all()
	g.rebirth["count"] = 3
	g.cash = 1.0e13
	g.counters["run_twist"] = 0.0
	g.recalc()
	var n: int = g.rebirths()
	g.do_rebirth()
	_ok(g.rebirths() == n + 1, "settings: (setup) a real rebirth")
	_kept("a rebirth")
	_plain_settings()
	g.save_game()


func _past_the_edge(page: Control) -> float:
	## How far the page's widest visible button runs past the screen.
	var edge := root.get_visible_rect().end.x
	var worst := 0.0
	for b in page.find_children("*", "BaseButton", true, false):
		var hidden: bool = not b.is_visible_in_tree()
		var up: Node = b.get_parent()
		while up != null and up != page and not hidden:
			hidden = up is ScrollContainer and up.get_parent() != page   # a mat that scrolls by itself
			up = up.get_parent()
		if not hidden:
			worst = maxf(worst, b.get_global_rect().end.x - edge)
	return worst


func _chips_after_a_turn() -> void:
	## Extra text: a chip table opened sideways and turned upright kept its
	## wide chips, so the whole page was 40 units wider than the phone.
	_casino_game()
	g.casino["chips"] = 1.0e6
	g.ui["text_size"] = 1.3
	for file in ["roulette_page", "sicbo_page"]:
		root.size = Vector2i(844, 390)
		await create_timer(0.8).timeout
		var page = load("res://scripts/%s.gd" % file).new()
		main.push(page)
		await create_timer(1.0).timeout
		root.size = Vector2i(390, 844)
		await create_timer(1.0).timeout
		var over := _past_the_edge(page)
		_ok(over <= 1.0, "%s: opened sideways at Extra text, it fits upright (%d past the edge)" % [file, int(over)])
		var least := 99.0
		for c in page._chip_row.get_children():
			least = minf(least, (c as Control).size.x)
		_ok(least >= 36.0, "%s: its chips are still big enough to tap (%d)" % [file, int(least)])
		main.pop()
		await create_timer(0.8).timeout
	g.ui.erase("text_size")
	root.size = Vector2i(360, 780)
	await create_timer(0.3).timeout
	root.size = Vector2i(390, 844)
	await create_timer(0.6).timeout


func _cut(l: Label) -> float:
	## How much wider the words are than their label.
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x - l.size.x


func _long_numbers_fit() -> void:
	_casino_game()
	g.sci = true
	g.casino["chips"] = 9.87654e12
	root.size = Vector2i(844, 390)
	await create_timer(0.8).timeout
	var lob = await _lobby()
	lob.refresh()
	await create_timer(0.3).timeout
	_ok(_cut(lob._chips) <= 1.5, "sideways: the casino's chips show whole in scientific numbers ('%s', %d too wide)" % [lob._chips.text, int(_cut(lob._chips))])
	_leave(lob)
	await create_timer(0.8).timeout
	root.size = Vector2i(320, 568)
	await create_timer(0.8).timeout
	g.casino["chips"] = 9.99e17
	g.casino.erase("wheel_at")
	await _at(3)
	main._pages[3].refresh()
	await create_timer(0.3).timeout
	var l: Label = main._pages[3]._casino_row.sub_l
	_ok(l.text == "Free spin ready", "(setup) the free spin waits ('%s')" % l.text)
	_ok(_cut(l) <= 1.5, "a small phone: 'Free spin ready' shows whole beside the chips (%d too wide)" % int(_cut(l)))
	g.sci = false
	root.size = Vector2i(390, 844)
	await create_timer(0.6).timeout


func _homes_fit() -> void:
	## A home's card needs more room than was counted: at some window widths
	## the row ran past the edge.
	_grown()
	g.cash = 1.0e15
	for i in Data.PROPERTIES.size():
		g.buy_property(i)
	await create_timer(0.8).timeout   # the sidebar opens its sections on its next refresh
	main.show_page(main.SEC_PROPERTY)
	await create_timer(0.8).timeout
	var pg: DeskProperty = null
	for n in root.find_children("*", "Control", true, false):
		if n is DeskProperty and n.is_visible_in_tree():
			pg = n
	_ok(pg != null, "homes: (setup) the Property section shows")
	if pg == null:
		return
	pg._tabs.index = 1
	pg.refresh()
	var bad: Array = []
	for w in range(1440, 1840, 20):
		root.size = Vector2i(w, 900)
		await create_timer(0.1).timeout
		var over := pg.scroll.get_global_rect().end.x - root.get_visible_rect().size.x
		if over > 1.0:
			bad.append("%d: %d" % [w, int(over)])
	_ok(pg._cards.size() >= 6, "homes: (setup) %d cards" % pg._cards.size())
	_ok(bad.is_empty(), "homes: the cards fit the window at every width %s" % str(bad))
	root.size = Vector2i(1440, 900)
	await create_timer(0.5).timeout


func _tall_window_keeps_the_keys() -> void:
	## A pop-up taller than the window is rebuilt with a scroll; the keyboard's
	## place in it was dropped, so nothing was lit and typing went nowhere.
	for shrink in [false, true]:
		while kit.close_top():
			await create_timer(0.5).timeout
		root.size = Vector2i(1440, 900) if shrink else Vector2i(1024, 640)
		await create_timer(0.5).timeout
		DeskKeys.open_sheet()
		await create_timer(0.7).timeout
		if shrink:
			root.size = Vector2i(1024, 640)
			await create_timer(0.7).timeout
		var top: Control = kit._stack.back()["root"]
		var scrolls: bool = kit._stack.back()["col"].get_parent() is ScrollContainer
		_ok(scrolls, "keys: (setup) the window is too tall and scrolls")
		var f := root.gui_get_focus_owner()
		_ok(f != null and top.is_ancestor_of(f), "keys: %s, a tall window has the keyboard" % ("the game's window made smaller" if shrink else "opened in a small game window"))
	kit.close_top()
	root.size = Vector2i(1440, 900)
	await create_timer(0.6).timeout
