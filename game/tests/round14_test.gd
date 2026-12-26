extends "res://tests/round12_test.gd"
## Round 14: time away, dates, copies and My PC apps in use. Each check failed
## before its fix.
##   godot --headless --path game -s res://tests/round14_test.gd               (phone)
##   godot --headless --path game -s res://tests/round14_test.gd -- --desktop  (PC)


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g._tz_ms = 1 << 60   # the time zone stays as a check sets it
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	if kit.desktop:
		await _sleep_is_time_away()
		_idle_hours_count()
		await _strip_follows()
	_half_hour_zone()
	await _merger_picture()
	await _pc_changes_kept()
	await _icons_keep_cells()
	await _studio_promote()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _holder() -> void:
	## Companies and shares, half an hour to the next dividend.
	g.reset_game()
	g.test_clock_s = 0.0
	g.unlock_all()
	g.ui["guide_done"] = true
	g.cash = 1.0e13
	for b in ["shop", "food", "taxi"]:
		g.open_business(b, "Rich " + b)
		g.biz[b]["units"] = 5
	g._pc_grant(["stocks", "wallet"])
	g.cash = 1.0e10
	for i in 3:
		g.buy_asset("share", String(Data.STOCKS[i][0]), 2.0e6)
	g.cash = 1.0e6
	g.auto_deposit = 0.0
	g.recalc()
	g.test_clock_s = 1800.0 - fposmod(g.now(), 3600.0)
	g.counters.erase("clock_seen")
	g.div_hour = int(floorf(g.now() / 3600.0))
	g.note_input()
	g._desk_seen_at = g.now()
	g._last_now = g.now()


func _divs() -> float:
	return float(g.counters.get("dividends_earned", 0.0))


func _sleep_is_time_away() -> void:
	## The PC sleeps with Sol open: nothing is paid until you're back, and then
	## for the away cap, not for the whole sleep.
	_holder()
	await create_timer(0.4).timeout
	var cap := int(ceilf(g.offline_cap_h()))
	var d0 := _divs()
	var per_h: float = g.dividends_per_hour()
	var mid := String(Data.MEGAPROJECTS[0]["id"])
	g.mega[mid] = {"stage": 0, "until": g.now() + float(cap + 4) * 3600.0, "perks": [], "next": "biz"}
	_ok(not g.desk_away() and per_h > 0.0, "sleep: (setup) at the PC, shares pay")
	g._slow_dt = 0.05   # a frame not paid yet, as at 60 a second
	g.test_clock_s += float(cap + 12) * 3600.0
	await create_timer(0.4).timeout
	_ok(g.desk_away() and is_equal_approx(_divs(), d0), "sleep: awake again, nothing paid before you're back (£%.0f)" % (_divs() - d0))
	g.test_clock_s += 5.0 * 3600.0
	await create_timer(0.3).timeout
	g.desk_come_back()
	var h := (_divs() - d0) / per_h
	_ok(absf(h - cap) < 0.6, "sleep: back, %d hours of dividends (%.1f)" % [cap, h])
	_ok(int(g.mega[mid]["stage"]) == 0 and float(g.mega[mid]["until"]) > g.now(), "sleep: a megaproject builds for the paid time only")
	g.mega.erase(mid)


func _idle_hours_count() -> void:
	## Hours of dividends paid live while nobody was there use up the cap, as
	## the companies' pay does.
	_holder()
	var cap := int(ceilf(g.offline_cap_h()))
	for live in [0, 3, cap]:
		g.div_hour = int(floorf(g.now() / 3600.0)) - (cap + 4)
		var d0 := _divs()
		var per_h: float = g.dividends_per_hour()
		g.apply_offline(float(cap + 4) * 3600.0, float(live) * 3600.0)
		var h := (_divs() - d0) / per_h
		_ok(absf(h - (cap - live)) < 0.6, "idle: %d h of dividends already paid live, %d more (%.1f)" % [live, cap - live, h])


func _strip_follows() -> void:
	## Business: the strip's best next step shows on Mergers and Head office
	## too, and its button kept the price it had on Companies.
	main.show_page(1)
	await create_timer(0.8).timeout
	var bp = main._pages[1]
	for v in [1, 2]:
		_holder()
		g.cash = 5.0e6
		bp._d_show(0)
		g.flush_changes()
		bp._d_show(v)
		await create_timer(0.8).timeout
		var id: String = bp._d_next_id
		g.biz[id]["units"] = 1   # units to buy, each dearer than the last
		g.recalc()
		g.flush_changes()
		await create_timer(0.8).timeout
		for i in 3:
			var said: String = bp._d_next_btn.text
			var c0: float = g.cash
			var nb: Dictionary = bp.next_buy(bp._d_next_id)
			_ok(said.ends_with(g.money_short(float(nb["cost"]))) and bp._d_next_btn.is_visible_in_tree(), "best next step, tab %d, buy %d: '%s' is what it costs (£%.0f)" % [v, i + 1, said, float(nb["cost"])])
			bp._d_next_btn.pressed.emit()
			g.flush_changes()
			await create_timer(0.8).timeout
			_ok(c0 - g.cash > float(nb["cost"]) * 0.5, "and it buys (£%.0f)" % (c0 - g.cash))
	bp._d_show(0)


func _half_hour_zone() -> void:
	## India (+5:30): away over a UTC hour that isn't a local one, with the
	## companies' x2 on, dividends at their limit paid half.
	var bias: int = g._tz_bias_min
	_holder()
	g._tz_bias_min = 330
	for b in g.biz:
		g.biz[b]["stage"] = 8
		g.biz[b]["units"] = g.capacity(b)
	g.cash = 1.0e14
	for i in 8:
		g.buy_asset("share", String(Data.STOCKS[i][0]), 1.0e12)
	g.ibost_until = g.now() + 3.0 * 3600.0
	g.recalc()
	g._twist_clock()
	var per_h: float = g.dividends_per_hour()
	_ok(g.ibost_active() and is_equal_approx(per_h, Data.DIV_CAP * g.cap_biz_h()), "half hour zone: (setup) the x2 on, dividends at their limit")
	var d0 := _divs()
	g.test_clock_s += 1500.0 + 600.0   # 30 minutes to the hour: 5 past it
	g._twist_hour = int(floor(g._local_now() / 3600.0))   # the local hour hasn't turned
	g.apply_offline(2100.0)
	_ok(absf((_divs() - d0) / per_h - 1.0) < 0.02, "half hour zone: the hour pays what it said (£%.0f of £%.0f)" % [_divs() - d0, per_h])
	g._tz_bias_min = bias
	g.ibost_until = 0.0


func _merger_picture() -> void:
	## Mergers open over a rebirth: the picture still showed the old run's
	## companies as owned.
	_holder()
	var mp = load("res://scripts/mergers_page.gd").new()
	main.add_child(mp)
	await create_timer(0.4).timeout
	mp.refresh()
	var pic := func() -> String:
		var h = mp._dv._hero if mp._dv != null else mp._hero
		return str(h.muted) if mp._dv != null else str(h._kinds)
	var id := String(Data.MERGERS[0]["needs"][0][1])
	if mp._dv == null:
		id = String(mp._hero_kinds(mp._current_open())[0][1])
	if g.biz.has(id):
		g.biz.erase(id)
	mp.refresh()
	var off: String = pic.call()
	g.cash = 1.0e13
	g.open_business(id, "Sam's " + id)
	mp.refresh()
	_ok(g.biz.has(id) and pic.call() != off, "mergers: the picture shows a company once you own it (%s)" % id)
	mp.queue_free()
	await create_timer(0.2).timeout


func _pc_game() -> void:
	g.reset_game()
	g.test_clock_s = 0.0
	g.unlock_all()
	g.ui["guide_done"] = true
	g._pc_grant(["stocks", "wallet", "miner", "speed", "camera", "editor", "tube", "mail", "pip", "studio"])
	g.open_business("taxi", "Sam's cabs")
	g.cash = 1.0e12
	g.recalc()
	g.note_input()


func _pc_changes_kept() -> void:
	## My PC: a new coin to mine, a card, moved icons and window sizes waited up
	## to 30 s for a save: closed hard before it, they were lost.
	_pc_game()
	var st = load("res://scripts/pc/pc_style.gd")
	var does := {
		"another coin to mine": func(): g.set_mine_target("ETH"),
		"a graphics card": func(): g.buy_miner(),
		"icons moved": func(): st.set_icon_cells({"bin": Vector2i(1, 1)}),
		"icons tidied": func(): st.tidy_icons(),
		"a window's size": func(): st.set_win_size("miner", Vector2(500, 400)),
		"a window made full": func(): st.set_win_max("miner", true),
	}
	for what in does.keys():
		g.save_game()
		g._save_soon = false
		(does[what] as Callable).call()
		_ok(g._save_soon, "My PC: %s is saved within a second" % what)
	# Auto-sell says where the money goes.
	g.mine_autosell = false
	for bank in [false, true]:
		g.auto_deposit = bank
		var w = load("res://scripts/pc/pc_miner.gd").new()
		root.add_child(w)
		await create_timer(0.3).timeout
		kit._toast_q.clear()
		kit.drop_stale_toasts()
		if w.autosell != null:
			w.autosell.toggled_on.emit(true)
		var place := "the bank" if g.banking() else "cash"
		var said := str(kit._toast_q) + (String(kit._toast.get_meta("text", "")) if kit._toast != null and is_instance_valid(kit._toast) else "")
		_ok(g.banking() == bank and said.contains("straight to " + place), "Miner: Auto-sell says it goes to %s" % place)
		w.queue_free()
		g.mine_autosell = false
	g.auto_deposit = false


func _icons_keep_cells() -> void:
	## Moving one icon forgot the cell of an app not on the desktop now, and of
	## one whose cell a shorter desktop doesn't have.
	_pc_game()
	var st = load("res://scripts/pc/pc_style.gd")
	var shell = load("res://scripts/pc/pc_shell.gd").new()
	root.add_child(shell)
	shell.size = Vector2(1200, 800) if kit.desktop else Vector2(390, 700)
	await create_timer(0.8).timeout
	var grid: Vector2i = shell.icon_grid()
	var ids: Array = shell._shown_ids.duplicate()
	var low := Vector2i(1, grid.y - 1)
	var a := String(ids[1])
	var b := String(ids[0])
	st.set_icon_cells({a: low, "gone_app": Vector2i(2, 3)})
	shell._place_icons()
	_ok(shell.icon_cell_of(a) == low, "icons: (setup) %s low on the desktop %s" % [a, str(low)])
	var h: float = shell.icon_scroll.size.y
	shell.set_anchors_preset(Control.PRESET_TOP_LEFT)
	shell.size.y -= shell.icon_cell().y * 2.0 + 10.0
	await create_timer(0.5).timeout
	var short: Vector2i = shell.icon_grid()
	shell._place_icons()
	var parked: Vector2i = shell.icon_cell_of(a)
	_ok(short.y < grid.y and shell.icon_scroll.size.y < h and parked != low, "icons: (setup) a shorter desktop parks it (%s, %s)" % [str(short), str(parked)])
	var icon = shell.icon(b)
	var to := Vector2i(mini(5, short.x - 1), short.y - 1)   # a free one
	icon.position = shell.cell_pos(to)
	shell._drop_icon(icon)
	_ok(shell.icon_cell_of(b) == to and shell.icon_cell_of(a) == parked, "icons: another moved, it stays put (%s)" % str(shell.icon_cell_of(a)))
	shell.size.y += shell.icon_cell().y * 2.0 + 10.0
	await create_timer(0.5).timeout
	shell._place_icons()
	_ok(shell.icon_cell_of(a) == low and shell.icon_cell_of(b) == to, "icons: full size again, each is where it was put (%s)" % str(shell.icon_cell_of(a)))
	_ok(st.icon_cells().get("gone_app", Vector2i.ZERO) == Vector2i(2, 3), "icons: an app not installed now keeps its place")
	shell.queue_free()
	st.tidy_icons()
	await create_timer(0.3).timeout


func _studio_promote() -> void:
	## Studio's Promote opened on a video whose promotion had ended (each gets
	## one), and listed the 8 newest without a word on the rest.
	_pc_game()
	g.channel["subs"] = 50000.0
	g.channel["uploaded"] = 9
	g.pc["parts"]["storage"] = 5
	g.pc["net"] = 4
	for i in 3:
		_upload()
	var newest := int(g.videos[-1]["id"])
	_ok(g.promote(newest, 0), "studio: (setup) the newest promoted (%s)" % g.promo_block_reason(newest, 0))
	g._run_videos(90000.0)
	var st = load("res://scripts/pc/apps/pc_studio.gd").new()
	root.add_child(st)
	await create_timer(0.3).timeout
	st.show_tab(2)
	await create_timer(0.3).timeout
	_ok(not g._promo_on(g.video_by_id(newest)) and st.pr_vid != newest and g.promo_block_reason(st.pr_vid, 0) == "", "studio: Promote opens on a video you can promote (%s)" % g.promo_block_reason(st.pr_vid, 0))
	for i in 9:
		_upload()
	st.refresh_app()
	await create_timer(0.3).timeout
	var live: int = st._live().size()
	var rows: int = st.find_children("PickVid_*", "", true, false).filter(func(x): return x.is_visible_in_tree()).size()
	var says: bool = st.find_children("*", "Label", true, false).any(func(l): return l.is_visible_in_tree() and l.text == "And %d older." % (live - rows))
	_ok(live > rows and rows > 0 and says, "studio: %d live, %d listed, and it says so" % [live, rows])
	st.queue_free()


func _upload() -> void:
	g.channel["day_n"] = 0
	g.record_video("tech", 1, 80)
	g.edit_video(int(g.recordings[-1].id))
	g._run_videos(20000.0)
	g.upload_video(int(g.videos[-1]["id"]), 0, 0)
	g._run_videos(3000.0)
