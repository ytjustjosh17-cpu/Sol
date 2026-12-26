extends "res://tests/round17b_test.gd"
## Round 18: the game with its settings changed: every setting is kept through
## a restart, a restore, a new game, a reset and a rebirth; big text and
## scientific numbers never push a page past the screen or cut its words.
##   godot --headless --path game -s res://tests/round18b_test.gd               (phone)
##   godot --headless --path game -s res://tests/round18b_test.gd -- --desktop  (PC)

const SETS := {"tap_buzz": true, "sci": true, "news_quiet": true, "keep_awake": true, "rotate": false, "vol": 0.0, "vol_fx": 0.25,
	"vol_ui": 0.0, "text_size": 1.15, "cas_mute": true, "auto_fx_off": true, "auto_idle": true}


func _initialize() -> void:
	# Real seconds: the casino rounds run the game's clock 8 times as fast.
	create_timer(300.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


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
	await _news_quiet()
	await _clicker_idle()
	await _same_money_calm()
	if kit.desktop:
		await _homes_fit()
		await _tall_window_keeps_the_keys()
		await _taskbar_at_big_text()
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


func _news_quiet() -> void:
	## News pop-ups off: news on a share you own says nothing; on, it does.
	_grown()
	g.unlock_all()
	var sym := String(Data.STOCKS[0][0])
	g._pc_grant(["stocks"])
	g.buy_asset("share", sym, 1.0e6)
	_ok(g.shares.has(sym), "(setup) a share is owned")
	for quiet in [true, false]:
		await _hush()
		g.ui["news_quiet"] = quiet
		g.market_news.emit({"text": "Test news", "sym": sym, "pct": 5.0})
		await create_timer(0.2).timeout
		_ok(_said().contains("Test news") != quiet, "news pop-ups %s: news on your share %s" % ["off" if quiet else "on", "stays quiet" if quiet else "is said"])
	g.ui.erase("news_quiet")
	await _hush()


func _clicker_idle() -> void:
	## Keep clicking while idle: off, the auto clicker stops 2 minutes after
	## your last tap; on, it carries on at the slow pace and no faster.
	g.auto_level = 5
	var got := {}
	for on in [true, false]:
		g.ui["auto_idle"] = on
		g.last_tap_at = g.now() - Data.AUTO_IDLE_S - 60.0
		var n := 0
		for i in 100:
			n += g.auto_tick(1.0)
		got[on] = n
	_ok(got[false] == 0, "auto clicker: off while idle, it stops (%d taps)" % got[false])
	_ok(got[true] > 0 and got[true] <= int(100.0 * Data.AUTO_IDLE_RATE) + 1, "auto clicker: on while idle, only the slow pace (%d taps in 100 s)" % got[true])
	g.ui.erase("auto_idle")
	g.auto_level = 0


const PAGES := {"forge": "forge", "crash": "crash", "plinko": "plinko", "races": "race", "tower": "tower", "poker": "video_poker",
	"blackjack": "blackjack", "roulette": "roulette", "sicbo": "sicbo"}
const ROUNDS := 5


func _same_money_calm() -> void:
	## Less motion: the same dice give the same money in every casino game.
	_casino_game()
	g.casino["jp_salt"] = 12345
	for gm in load("res://scripts/casino_page.gd").GAMES:
		var id := String(gm[0])
		var runs: Array = []
		for calm in [false, true]:
			runs.append(await _seeded_rounds(id, calm))
		_ok(runs[0].size() == ROUNDS and runs[0] == runs[1], "%s: %d rounds pay the same with Less motion %s" % [id, ROUNDS, "" if runs[0] == runs[1] else str(runs)])
	g.reduce_motion = false
	g.ui.erase("casino_quick")


func _seeded_rounds(id: String, calm: bool) -> Array:
	g.reduce_motion = calm
	g.ui["casino_quick"] = true
	for k in ["slots_free", "tower_round", "crash_round"]:
		g.ui.erase(k)
	g.casino["chips"] = 1.0e6
	g.casino["jp_due"] = 0.0
	g.counters["jp_n"] = 0.0
	var pg = load("res://scripts/%s_page.gd" % PAGES[id]).new() if PAGES.has(id) else load("res://scripts/slots_page.gd").new(id)
	main.push(pg)
	await create_timer(0.8).timeout
	g.casino_game = pg.game_id()
	if id == "crash":
		pg._target_i = 1   # cash out at 1.2x, so a climb is short
	Engine.time_scale = 8.0
	var out: Array = []
	for n in ROUNDS:
		for nm in ["math", "_rm", "_cm", "_pm", "_bj", "_math", "_tm"]:
			var m = pg.get(nm)
			if m is Object and "rng" in m:
				m.rng.seed = 7000 + n
		if id == "races":
			pg._rm.new_form()
			pg._pick = 0
		if id in ["crash", "plinko", "races", "tower", "poker"]:
			pg._bet.value = 1000.0   # the opening bet follows your income
		var had: float = g.chips()
		_seeded_round(pg, id)
		for i in 4000:
			if g.ui.has("slots_free") and not pg.is_busy():
				pg._hold_until = 0
				pg.spin()
			elif not pg.is_busy():
				break
			await process_frame
		await process_frame
		out.append(snappedf(g.chips() - had, 0.01))
	Engine.time_scale = 1.0
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.4).timeout
	return out


func _seeded_round(pg, id: String) -> void:
	pg._hold_until = 0
	match id:
		"plinko":
			pg._on_drop()
		"blackjack":
			pg._on_deal()
			for i in 4:
				pg._hold_until = 0
				if pg._bj.phase == "player":
					pg._stand_b.pressed.emit()
		"roulette":
			pg._on_clear()
			pg._place("red", "red", null)
			pg._on_spin()
		"sicbo":
			pg._on_clear()
			pg._place("small", "small", null)
			pg._on_roll()
		"crash", "races":
			pg._on_go()
		"poker":
			pg._on_go()
			pg._hold_until = 0
			pg._on_go()
		"tower":
			pg._on_go()
			pg._hold_until = 0
			pg._on_pick(0)
			pg._hold_until = 0
			if g.ui.has("tower_round"):
				pg._on_go()
		_:
			pg.spin()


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


func _taskbar_at_big_text() -> void:
	## Every app open at the biggest text: the last buttons ran under the clock.
	var ids: Array = []
	for a in Data.PC_APPS:
		if int(a.get("step", 1)) <= Data.PC_STEP:
			ids.append(String(a["id"]))
	g._pc_grant(ids)
	load("res://scripts/pc/pc_boot.gd").shown = true
	var was: float = kit.text_scale()
	kit.set_text_scale(1.5)
	await create_timer(0.8).timeout
	main.open_pc()
	await create_timer(1.2).timeout
	var sh = main._pages[main.SEC_PC].shell
	for id in ids:
		sh.open_app(id)
		await create_timer(0.15).timeout
	await create_timer(0.7).timeout
	var last: Rect2 = sh.taskbar.window_button(sh.windows().back()).get_global_rect()
	_ok(sh.windows().size() >= 16 and last.end.x <= sh.taskbar._tray.global_position.x, "taskbar: %d open apps at the biggest text stay clear of the clock (%d of %d)" % [sh.windows().size(), int(last.end.x), int(sh.taskbar._tray.global_position.x)])
	_ok(last.size.x >= 28.0, "taskbar: each button is still big enough to click (%d)" % int(last.size.x))
	for w in sh.windows().duplicate():
		sh.close_window(w)
	kit.set_text_scale(was)
	await create_timer(0.8).timeout
