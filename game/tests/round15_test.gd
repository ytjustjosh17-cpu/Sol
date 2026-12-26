extends "res://tests/round14_test.gd"
## Round 15: what comes late or out of order: a cloud answer, a finished
## download, a queued card, a casino table left open under another game. Each
## check failed before its fix (or is marked "as before").
##   godot --headless --path game -s res://tests/round15_test.gd               (phone)
##   godot --headless --path game -s res://tests/round15_test.gd -- --desktop  (PC)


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
	await _cloud_words_wait()
	await _update_waits()
	await _nothing_saved_holds()
	await _cards_stay_home()
	await _keep_which()
	await _climb_paid_once()
	if kit.desktop:
		await _files_ask_about_match()
	_miner_over_midnight()
	await _weather_turns()
	await _one_point()
	_clock_back_while_shut()
	_far_zone_and_back()
	_unpaid_rounds_go()
	_spin_once_in_any_slot()
	_there_and_back()
	_honest_clocks()
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _said() -> String:
	return str(kit._toast_q) + (String(kit._toast.get_meta("text", "")) if kit._toast != null and is_instance_valid(kit._toast) else "")


func _hush() -> void:
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.queue_free()
	kit._toast = null
	while kit.close_top():
		await create_timer(0.3).timeout


func _at(sec: int) -> void:
	await _hush()
	main.set("_last_push_ms", -100000)
	main._clear_stack()
	main.show_page(sec)
	await create_timer(0.8).timeout


func _cloud_words_wait() -> void:
	## Save to cloud answers up to 20 s later: its sheet covered Cash out in a
	## Crash round begun meanwhile.
	_wipe_slots()
	var cs = CloudSync.me
	var was = cs._net
	var fake = Cloud.FakeCloud.new()
	cs.add_child(fake)
	cs._net = fake
	fake.finished.connect(cs._on_finished)
	Cloud.FakeCloud.held = {}
	_casino_game()
	CloudSync.forget()
	var old := "ABCDEFGHJK"
	for what in ["saved", "newer", "both", "failed", "load failed"]:
		for moves in [false, true]:
			await _at(4)
			fake.wait = 0.0
			match what:
				"newer":
					CloudSync.set_link(old, true, 1)
					Cloud.FakeCloud.held = {old: {"data": g.backup_code(), "n": 5, "id": "x"}}
				"both":
					Cloud.FakeCloud.held = {old: {"data": g.backup_code(), "n": 5, "id": "x"}}
					CloudSync.set_link(old, true, 5)
					SavesPage._no_cloud_sheet("bet or promotion")
					await create_timer(0.8).timeout
				_:
					CloudSync.forget()
					Cloud.FakeCloud.held = {}
			fake.wait = 2.5
			if what == "both":
				_press_btn("Keep both")
				await create_timer(0.4).timeout
			elif what == "load failed":
				cs._net = LateNo.new()
				cs.add_child(cs._net)
				cs._net.finished.connect(cs._on_finished)
				SavesPage._cloud_fetch(old)
			else:
				fake.lose = what == "failed"
				SavesPage.save_sheet()
			kit._toast_q.clear()
			var pg = null
			if moves:
				var lob = await _lobby()
				pg = await _table(lob, "crash")
				pg._cm = FixedCrash.new()
				pg._bet.value = 1000.0
				pg._on_go()
				pg._round["crash"] = 1.0e6
			var said := ""
			for i in 35:
				await create_timer(0.1).timeout
				said += _said()
			var up: bool = not kit._stack.is_empty()
			if moves:
				var want: String = {"saved": "Your code is in Saves", "newer": "Choose which to keep in Saves", "both": "The cloud's game: ABCDE-FGHJK", "failed": "Can't reach the cloud", "load failed": "Can't reach the cloud"}[what]
				_ok(pg._running and not up and said.contains(want), "cloud, %s: nothing opens over a Crash round, and a line says so" % what)
				pg._cash_out()
			else:
				_ok(up, "cloud, %s: still on the page, its sheet opens as before" % what)
			if cs._net != fake:
				cs._net.queue_free()
				cs._net = fake
	await _at(4)
	cs._net = was
	fake.queue_free()
	Cloud.FakeCloud.held = {}
	CloudSync.forget()


class LateNo extends CloudSave:
	## A cloud that can't be reached, and takes its time to say so.
	func busy() -> bool:
		return _kind != ""

	func download(_code: String) -> bool:
		_kind = "load"
		_no()
		return true

	func _no() -> void:
		await get_tree().create_timer(2.5).timeout
		_kind = ""
		reply = {}
		finished.emit(false, "Can't reach the cloud right now. Nothing changed.")


func _update_waits() -> void:
	## Update clicked, then a round or a match begun while it downloads: the
	## restart (a phone: the installer) came down on it as the file landed.
	_wipe_slots()
	_casino_game()
	g._pc_grant(["landfall"])
	var up = root.get_node("Updater")
	var dir := ProjectSettings.globalize_path("user://round15_update")
	DirAccess.make_dir_recursive_absolute(dir)
	var quits := [0]
	up.exe_path_override = dir.path_join("Sol.exe")
	up.spawn_fn = func(_p: String, _a: PackedStringArray) -> int: return 1234
	up.quit_fn = func(): quits[0] += 1
	up._self_ok = 1
	up.latest_version = "9.9.9"
	up._tag = "v9.9.9"
	var blob := PackedByteArray()
	blob.resize(up.MIN_EXE_BYTES + 10)
	for what in ["a Crash round", "a Landfall match", "nothing"]:
		await _at(0)
		up._handed_over = false
		up._in_place = kit.desktop
		up.saved_path = dir.path_join("Sol.exe.new")
		up._part = up.saved_path + ".part"
		var path: String = up._part if kit.desktop else up.APK_PATH
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(blob)
		f.close()
		up._want_sha = FileAccess.get_sha256(path)
		up.state = up.State.DOWNLOADING
		up.start_update()   # the click
		var pg = null
		var app = null
		if what == "a Crash round":
			pg = await _table(await _lobby(), "crash")
			pg._cm = FixedCrash.new()
			pg._bet.value = 1000.0
			pg._on_go()
			pg._round["crash"] = 1.0e6
		elif what == "a Landfall match":
			app = await _landfall()
		kit._toast_q.clear()
		quits[0] = 0
		up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
		# (Here the phone's installer can't open: trying shows as FAILED.)
		var went: bool = quits[0] > 0 or up.state == up.State.FAILED
		if what == "nothing":
			_ok(went, "update: with nothing on, it goes ahead as before")
			continue
		_ok(not went and up.state == up.State.READY and _said().contains("Finish your"), "update: a download that ends in %s waits, and says so (%s)" % [what, up.State.keys()[up.state]])
		up.start_update()
		_ok(quits[0] == 0 and up.state == up.State.READY, "update: and a click during %s waits too" % what)
		if pg != null:
			pg._cash_out()
		if app != null:
			app.leave_match()
			await create_timer(1.0).timeout
	# A Tower climb is in the save: it holds nothing back.
	up._handed_over = false
	up._in_place = true
	g.ui["tower_round"] = {"stake": 5.0, "step": 1, "over": false, "mode": "easy", "layout": []}
	_ok(up.has_method("must_wait") and not up.must_wait(), "update: a waiting Tower climb doesn't hold it back")
	g.ui.erase("tower_round")
	up.state = up.State.IDLE
	up.latest_version = ""
	up._tag = ""
	up._handed_over = false
	up.exe_path_override = ""
	for x in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(x))
	DirAccess.remove_absolute(dir)
	for x in [up.APK_PATH, up.APK_META]:   # left behind, the next suite's 9.9.9 looked downloaded already
		DirAccess.remove_absolute(ProjectSettings.globalize_path(x))
	await _at(0)


func _waits() -> bool:
	return root.get_node("Updater").must_wait()


func _nothing_saved_holds() -> void:
	## "Finish your round first" is only ever about something open now: what a
	## kill, an old version or another game left in a save holds no update.
	var up = root.get_node("Updater")
	up._in_place = kit.desktop
	var lost := {}   # what was on -> the save a kill leaves then
	_wipe_slots()
	_casino_game()
	g._pc_grant(["landfall", "camera"])
	for gid in ["crash", "tower", "blackjack", "classic"]:
		var lob = await _lobby()
		var pg = await _table(lob, gid)
		match gid:
			"crash":
				pg._cm = FixedCrash.new()
				pg._on_go()
				pg._round["crash"] = 1.0e6
			"tower":
				pg._on_go()
			"blackjack":
				for i in 20:   # (a natural ends at once)
					pg._hold_until = 0
					if pg._bj.phase == "player":
						break
					pg._on_deal()
					await create_timer(1.5).timeout
			"classic":
				pg.buy_bonus(1000.0)
				await create_timer(0.5).timeout
		await create_timer(1.1).timeout   # (the same save again within a second is skipped)
		g.save_game()
		lost[gid] = FileAccess.get_file_as_string(g.SAVE_PATH)
		if gid in ["crash", "blackjack"]:
			_ok(_waits(), "update: %s in play: it waits" % gid)
		if gid == "crash":
			pg._cash_out()
			await create_timer(0.5).timeout
			_ok(not _waits(), "update: crash cashed out, still at the table: free")
			pg._hold_until = 0
			pg._on_go()
			pg._round["crash"] = 1.0e6
		_leave(lob)
		await create_timer(1.0).timeout
		_ok(not _waits(), "update: %s, its page gone: free" % gid)
	await _at(0)
	var d: Dictionary = JSON.parse_string(lost["crash"])
	_ok(d["ui"].has("crash_round"), "update: (setup) a kill mid-climb leaves the round in the save")
	d["casino"]["night"] = 2
	d["casino"]["night_given"] = 1.0e5
	lost["a Casino night"] = JSON.stringify(d)
	d = JSON.parse_string(lost["crash"])
	d["ui"]["crash_round"] = "old"
	d["ui"]["tower_round"] = 7
	lost["odd rounds from another version"] = JSON.stringify(d)
	# My PC: a match paused, its box up, over, and its window closed or put away.
	g.lf_set_tutorial_seen()
	var app = await _landfall()
	await create_timer(1.1).timeout
	g.save_game()
	lost["a Landfall match"] = FileAccess.get_file_as_string(g.SAVE_PATH)
	_ok(not (JSON.parse_string(lost["a Landfall match"])["lf"]["open"] as Dictionary).is_empty(), "update: (setup) a kill mid-match leaves the match in the save")
	app.sim.paused = true
	_ok(_waits(), "update: a paused match on screen still waits (a restart would lose it)")
	app.ask_before_going()
	app.leave_match()
	await create_timer(1.0).timeout
	_ok(not _waits(), "update: ...and leaving it frees the update")
	await _at(0)
	app = await _landfall()
	app.finish()
	await create_timer(0.3).timeout
	_ok(app.phase == "end" and not _waits(), "update: a finished match, its card up: free")
	await _at(0)
	app = await _landfall()
	await _at(0)   # gone from My PC by a tab, no Leave
	_ok(is_instance_valid(app) and app.phase == "play" and app.is_inside_tree() or not _waits(), "update: a match whose page is gone: free")
	if is_instance_valid(app) and app.is_inside_tree() and app.phase == "play":
		print("NOTE  the match is kept open behind the other page")
		app.leave_match()
		await create_timer(1.0).timeout
		_ok(not _waits(), "update: and closing it frees the update")
	# A recording.
	main.open_pc("camera")
	await create_timer(1.0).timeout
	var cam = null
	for n in main.find_children("*", "", true, false):
		if n is AppWindow and n.is_visible_in_tree() and String((n.get_script() as Script).resource_path).ends_with("pc_camera.gd"):
			cam = n
	cam._start_take()
	for i in 80:
		await create_timer(0.1).timeout
		if cam.game != null and cam.game.playing():
			break
	_ok(cam.game != null and cam.game.playing() and _waits(), "update: a recording: it waits")
	await create_timer(1.1).timeout
	g.save_game()
	lost["a recording"] = FileAccess.get_file_as_string(g.SAVE_PATH)
	cam.close_requested.emit()
	await create_timer(1.0).timeout
	_ok(not _waits(), "update: its window closed: free")
	await _at(0)
	# Each of those saves opened as another game, which settles nothing by itself.
	var n := 0
	for what in lost.keys():
		n += 1
		d = JSON.parse_string(lost[what])
		d["started_at"] = float(d["started_at"]) - 100000.0 * n
		var dir := ProjectSettings.globalize_path(g.slot_dir_of(2))
		DirAccess.make_dir_recursive_absolute(dir)
		var f := FileAccess.open(g.slot_dir_of(2) + "save.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
		var why: String = g.switch_slot(2)
		await create_timer(0.3).timeout
		_ok(why == "" and absf(g.started_at - float(d["started_at"])) < 1.0 and not _waits(), "update: a save left with %s holds nothing back (%s)" % [what, why])
		_wipe_slots()
	up._in_place = false
	await _at(0)


func _cards_stay_home() -> void:
	## A goal done behind a sheet waits for it to close; another game opened
	## from that sheet showed the first one's card.
	_wipe_slots()
	g.reset_game()
	_grown()
	await _at(4)
	kit.clear_passing()
	for other in [false, true]:
		kit.sheet("Sam's game", "", [{"text": "Close", "style": "plain"}])
		kit.celebrate("Goal done", "Sam's goal · claim it in Goals", "£5")
		await create_timer(0.6).timeout
		if other:
			g.switch_slot(2)
			_grown()
		kit.close_top()
		await create_timer(1.2).timeout
		var shown: bool = kit._cele_root != null and is_instance_valid(kit._cele_root) and kit._cele_root.find_children("*", "Label", true, false).any(func(l): return l.text.contains("Sam's goal"))
		_ok(shown != other, "goal card: %s" % ("not shown over another game" if other else "shows once the sheet has closed, as before"))
		_ok(not other or not kit._cele_open, "goal card: and the next one can show")
		kit.clear_passing()
	# A run plan's choice left open in one game, missed long ago in another.
	main._was_picking = true
	g.counters["twist_pick"] = 1.0
	g.counters["run_twist"] = 0.0
	g.test_clock_s += 30.0 * 86400.0   # long ago
	_ok(g.plan_missed(), "plan: (setup) this game's choice closed a while ago")
	main._was_picking = true   # (the other game's was open)
	g.game_reset.emit()
	_hush_now()
	main._told_missed()
	_ok(not _said().contains(Data.PLAN_MISSED), "plan: another game's open choice doesn't say this one has just closed")
	await create_timer(0.3).timeout


func _hush_now() -> void:
	kit._toast_q.clear()
	if kit._toast != null and is_instance_valid(kit._toast):
		kit._toast.queue_free()
	kit._toast = null


func _keep_which() -> void:
	## "Which game to keep?", Use the cloud's game: answered while you wait it
	## opens; answered once you are at a table it stays where it is (round 14).
	_wipe_slots()
	var cs = CloudSync.me
	var was = cs._net
	var fake = Cloud.FakeCloud.new()
	cs.add_child(fake)
	cs._net = fake
	fake.finished.connect(cs._on_finished)
	var old := "ABCDEFGHJK"
	_casino_game()
	g.taps = 777
	var cloud: String = g.backup_code()
	for moves in [true, false]:
		g.taps = 500
		await _at(4)
		Cloud.FakeCloud.held = {old: {"data": cloud, "n": 9, "id": "x"}}
		CloudSync.set_link(old, true, 1)
		CloudSync._set_conflict({"n": 9, "play": 100.0, "worth": 5.0, "rb": 0, "at": 0})
		fake.wait = 2.5
		SavesPage.choose_sheet()
		await create_timer(0.8).timeout
		_press_btn("Use the cloud's game")
		await create_timer(0.4).timeout
		kit._toast_q.clear()
		if moves:
			await _table(await _lobby(), "classic")
		var said := ""
		for i in 35:
			await create_timer(0.1).timeout
			said += _said()
		if moves:
			_ok(int(g.taps) == 500 and said.contains("Try again from Saves") and not CloudSync.conflict().is_empty(), "keep which: answered at a table, this game stays and the choice stays open")
		else:
			_ok(int(g.taps) == 777 and CloudSync.conflict().is_empty() and CloudSync.seen() == 9, "keep which: still on the page, the cloud's game opens (%d taps, %s)" % [int(g.taps), said.right(60)])
	await _at(4)
	cs._net = was
	fake.queue_free()
	Cloud.FakeCloud.held = {}
	CloudSync.forget()


func _climb_paid_once() -> void:
	## A Tower climb cashed out: a copy from just before it is no second go.
	_wipe_slots()
	g.test_clock_s = 0.0
	g.restore_guard = true
	_casino_game()
	g.started_at -= 5000.0
	if g._desk_away_at > 0.0:
		g.desk_come_back()   # (PC: that clock also read as time away, and an away save keeps the time you left)
	g._gc_up = -1.0e12   # an earlier check moved the clock on: a guard still ahead refuses every copy
	g._dict_at = 0.0
	g.counters.erase("clock_seen")
	g.save_game()
	var lob = await _lobby()
	var pg = await _table(lob, "tower")
	g.note_input()
	pg._bet.value = 1.0e5
	pg._bet._chose()
	pg._on_go()
	var r: Dictionary = g.ui["tower_round"]
	for b in 5:
		if not (r["layout"][0] as Array).has(b):
			pg._on_pick(b)
			break
	await create_timer(1.1).timeout   # (the same save again within a second is skipped)
	g.save_game()
	var kept := "user://kept-climb.json"
	DirAccess.copy_absolute(ProjectSettings.globalize_path(g.SAVE_PATH), ProjectSettings.globalize_path(kept))
	OS.delay_msec(30)
	_leave(lob)
	await create_timer(0.8).timeout
	_ok(g.restore_copy(kept) and g.ui.has("tower_round"), "tower: (setup) with the climb still waiting, the copy opens (%s)" % g.restore_error)
	lob = await _lobby()
	pg = await _table(lob, "tower")
	var c0: float = g.chips()
	pg._hold_until = 0
	pg._on_go()
	var paid: float = g.chips() - c0
	_ok(paid > 1.0e5 and not g.ui.has("tower_round") and not _disk()["ui"].has("tower_round"), "tower: (setup) cashed out for %d, and the save says so" % int(paid))
	_leave(lob)
	await create_timer(0.8).timeout
	_ok(not g.restore_copy(kept) and g.restore_error.contains("bet"), "tower: a copy from before the cash-out is refused (%s)" % g.restore_error)
	g.reset_game()
	_ok(not g.restore_copy(kept) and g.restore_error.contains("bet"), "tower: after a reset too (%s)" % g.restore_error)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(kept))
	g.restore_guard = false


func _files_ask_about_match() -> void:
	## PC: a game loaded from a file, or a code pasted in Settings, asks about
	## a match in play first (round 14).
	_wipe_slots()
	g.reset_game()
	_grown()
	g._pc_grant(["landfall"])
	g.save_game()
	var code: String = g.backup_code()
	g.taps = 501
	var app = await _landfall()
	var st = load("res://scripts/settings_page.gd").new()
	var ways := {
		"a file": ["Load", func(): SavesPage._file_loaded(code)],
		"a code in Settings": ["Restore", func(): st._ask_restore(code, "")],
		"the cloud's game": ["Use the cloud's game", func():
			CloudSync.set_link("ABCDEFGHJK", true, 1)
			CloudSync._set_conflict({"n": 9})
			SavesPage.choose_sheet()],
	}
	for what in ways.keys():
		(ways[what][1] as Callable).call()
		await create_timer(1.0).timeout
		_press_btn(String(ways[what][0]))
		await create_timer(0.8).timeout
		_ok(is_instance_valid(app) and app.leave_box.visible and int(g.taps) == 501 and not g.lf_open().is_empty(), "landfall: %s asks \"Leave match?\" first" % what)
		if not is_instance_valid(app):
			break   # (the other game opened)
		app.keep_playing()
		while kit.close_top():
			await create_timer(0.3).timeout
	st.free()
	CloudSync.forget()
	if is_instance_valid(app):
		app.leave_match()
	await create_timer(1.0).timeout


func _miner_over_midnight() -> void:
	## The same hours mined, over midnight or not, away and in play.
	_pc_game()
	g.market_plain = true
	for i in 3:
		g.buy_miner()
	g.set_mine_target("ETH")
	g.recalc()
	var bias: float = g._tz_bias_min * 60.0
	var got := {}
	for how in ["away", "in play"]:
		for from in [15.0, 23.0]:
			g.test_clock_s += fposmod(from * 3600.0 - (g.now() + bias), 86400.0)
			g.note_input()
			g.counters.erase("clock_seen")
			g._last_now = g.now()
			var h0 := float(g.counters.get("mined_value", 0.0))
			var per_h: float = g.mining_value_per_hour()
			if how == "away":
				g.test_clock_s += 2.0 * 3600.0
				g.apply_offline(2.0 * 3600.0)
			else:
				for i in 120:
					g.test_clock_s += 60.0
					g.advance(60.0)
			got[from] = (float(g.counters.get("mined_value", 0.0)) - h0) / (per_h * 2.0)
		_ok(absf(got[15.0] - 1.0) < 0.05 and absf(got[23.0] - got[15.0]) < 0.01, "miner, %s: two hours pay the same over midnight (%.3f and %.3f of what it says)" % [how, got[15.0], got[23.0]])
	g.market_plain = false


func _weather_turns() -> void:
	## The weather turns with a page open: the scene follows, with no reopening.
	await _at(0)
	var layer = main._pages[0].find_children("*", "", true, false).filter(func(n): return n is SkyTime.Layer)
	_ok(not layer.is_empty(), "weather: (setup) Earn has its sky")
	for calm in [false, true]:
		g.reduce_motion = calm
		for k in (["fog", "clear", "rain"] if calm else ["rain", "fog", "clear", "rain"]):   # each one a change
			SkyTime.force_weather = k
			for l in layer:
				l._check = 0.0   # (it looks every 30 s)
			var drew := [0]
			var see := func(): drew[0] += 1
			layer[0].draw.connect(see)
			await create_timer(0.3).timeout
			layer[0].draw.disconnect(see)
			_ok(layer[0]._kind == k and drew[0] > 0, "weather: %s shows by itself%s" % [k, " with Less motion" if calm else ""])
	g.reduce_motion = false
	SkyTime.force_weather = ""


func _one_point() -> void:
	## Round 16: one point left to spend read "1 points".
	var rp: RebirthPage = await _rebirth_ready()
	var said := func() -> String: return (rp._d_pts if kit.desktop else rp._rbp).text
	g.rebirth["earned"] = g.rbp_spent() + 1
	rp.refresh()
	_ok(g.rbp_free() == 1 and said.call() == "1 point", "one point left says \"1 point\" (%s)" % said.call())
	g.rebirth["earned"] = g.rbp_spent() + 2
	rp.refresh()
	_ok(said.call() == "2 points", "and two say \"2 points\" (%s)" % said.call())
	await _close_all()


func _clock_back_while_shut() -> void:
	## Round 16: the clock set back while Sol was shut (or the PC's game was
	## away) gave every boost its full length again, as often as you liked. It
	## takes them back with it, as it does in play (BALANCE.md, rule 15).
	var keep: float = g.test_clock_s
	var was_desk: bool = g.desktop
	for how in ["shut", "PC away"]:
		g._desk_away_at = 0.0   # (an earlier check may have left the PC's game away)
		g.reset_game()
		g.test_clock_s = keep
		g.desktop = was_desk or how == "PC away"
		g.cash = 1.0e6
		g.open_business("shop", "Shop")
		g._pc_grant(["landfall"])
		g.lf["b_day"] = g._today()
		g.lf["b_used"] = false
		_ok(g.start_ibost() and g.lf_boost_start(), "clock back, %s: both x2 start" % how)
		g.rush_until = g.now() + 600.0
		g.frenzy_until = g.now() + 600.0
		g.boost_until = g.now() + 60.0
		g.boost_ready_at = g.boost_until + g.BOOST_COOLDOWN_S
		g.lf["open"] = {"at": g.now() - 5.0, "diff": "hard", "seed": 1, "full": true}
		g.test_clock_s += 300.0
		g._last_now = g.now()
		if how == "shut":
			g.save_game()
			g.test_clock_s -= 300.0
			g._last_now = 0.0   # a new start of the app
			g.load_game()
		else:
			g.desk_go_away()
			g.test_clock_s -= 300.0
			g.desk_come_back()
		g._process(0.01)
		var left := [g.ibost_left(), g.lf_boost_left(), g.rush_until - g.now(), g.frenzy_until - g.now(), g.ibost_cooldown_left()]
		var want := [g.IBOOST_LEN_S - 300.0, Data.LF_BOOST_S - 300.0, 300.0, 300.0, g.IBOOST_LEN_S + g.IBOOST_COOLDOWN_S - 300.0]
		for i in left.size():
			_ok(absf(left[i] - want[i]) < 3.0, "clock back, %s: the 5 minutes played stay used (%s: %.0f s left, %.0f due)" % [how, ["x2", "Landfall x2", "Rush", "Frenzy", "x2 wait"][i], left[i], want[i]])
		_ok(not g.boost_active(), "clock back, %s: a x3 that ran out stays out" % how)
		var age: float = g.now() - float((g.lf.get("open", {}) as Dictionary).get("at", 0.0))
		_ok(absf(age - 305.0) < 3.0, "clock back, %s: the open match keeps its age (%.0f s)" % [how, age])
	g.desktop = was_desk
	g.lf["open"] = {}
	g.test_clock_s = keep
	g._last_now = 0.0
	g.reset_game()


func _far_zone_and_back() -> void:
	## Round 16: from the first time zone (UTC+14) to the last (UTC-12) and a
	## reopen, today came round again: its free spin, gift and goals too.
	var keep: float = g.test_clock_s
	var bias: int = g._tz_bias_min
	g.reset_game()
	g.test_clock_s = keep + fposmod(11.0 * 3600.0 - (Time.get_unix_time_from_system() + keep), 86400.0)   # 11:00 UTC
	g._tz_bias_min = 14 * 60
	var day: int = g._today()
	g.casino["wheel_day"] = day
	g.streak_day = day
	g.sun_day = day
	g._last_now = 0.0
	g.save_game()
	g._tz_bias_min = -12 * 60
	g.load_game()
	_ok(g._today() == day - 2, "far zones: two dates apart at 11:00 UTC")
	g._tz_bias_min = 14 * 60
	_ok(int(g.casino["wheel_day"]) == day and g.streak_day == day and g.sun_day == day, "far zones: there and back leaves today's gifts used (spin %d, streak %d, suns %d days early)" % [day - int(g.casino["wheel_day"]), day - g.streak_day, day - g.sun_day])
	# A real fast clock's days (a week ahead) still come back.
	g.streak_day = day + 7
	g.save_game()
	g.load_game()
	_ok(g.streak_day <= day, "far zones: a fast clock's days still come back to today")
	g._tz_bias_min = bias
	g.test_clock_s = keep
	g._last_now = 0.0
	g.reset_game()


func _late_code(d: Dictionary) -> String:
	## A code of `d` made just now, as the other device's Save to cloud does.
	d["saved_at"] = g._guard_tick()
	return SaveCode.encode(d)


func _began_earlier() -> void:
	## The game here began 5000 s ago. An earlier check pins the clock to one
	## time of day, so a run before this one in the same folder may have had a
	## game of this very second: its bet mark (kept by that second) goes.
	g.started_at -= 5000.0
	var id := str(int(g.started_at))
	g._guard_load()
	for k in g._guard.keys():
		if g._guard_game(String(k)) == id:
			g._guard.erase(k)


func _unpaid_rounds_go() -> void:
	## Round 16: a climb or free spins bought here stayed in play when the other
	## device's game, whose chips never paid for them, took over: both at once.
	_wipe_slots()
	g._desk_away_at = 0.0
	g.restore_guard = true
	var spins := {"theme": "classic", "left": 10, "line": 500.0, "won": 0.0, "cost": 4.0e5, "run": 0, "n": 10}
	var climb := {"mode": "normal", "stake": 4.0e5, "layout": [[0], [1], [2]], "step": 0, "picks": [], "over": false}
	for from in ["another device", "one with an older Sol", "one with a tiny bet in play"]:
		for rk in ["slots_free", "tower_round"]:
			_casino_game()
			_began_earlier()
			g._gc_up = -1.0e12   # (earlier checks moved the clock on: a guard still ahead refuses every copy)
			g._dict_at = 0.0
			g.save_game()
			var there: Dictionary = g._code_dict()   # the other device has the game too, and plays no bet
			if from == "one with an older Sol":
				(there["ui"] as Dictionary).erase("paid")
			elif from == "one with a tiny bet in play":
				var tiny: Dictionary = (spins if rk == "slots_free" else climb).duplicate(true)
				tiny["cost" if rk == "slots_free" else "stake"] = 10.0
				there["ui"]["paid"] = g._round_ids(tiny)
				_ok(g._round_ids(tiny) != g._round_ids(spins if rk == "slots_free" else climb), "two devices: a tiny bet and a big one have different stamps")
			g.ui[rk] = (spins if rk == "slots_free" else climb).duplicate(true)
			_ok(g.casino_stake(4.0e5), "two devices: (setup) %s paid for" % rk)
			g.save_game()
			OS.delay_msec(20)
			var mine: String = g.backup_code()
			_ok(g.restore_code(mine) and g.ui.has(rk) and absf(g.chips() - 6.0e5) < 1.0, "two devices: this game's own code keeps %s (%s)" % [rk, g.restore_error])
			OS.delay_msec(1100)   # (older copies are named by the second)
			_ok(g.restore_code(_late_code(there)) and absf(g.chips() - 1.0e6) < 1.0, "two devices: the game from %s comes back with its chips (%s)" % [from, g.restore_error])
			_ok(not g.ui.has(rk), "two devices: from %s, %s it never paid for goes" % [from, rk])
			var stamp: String = g._round_ids(spins if rk == "slots_free" else climb)[0]
			_ok(not (g._code_dict()["ui"].get("paid", []) as Array).has(stamp), "two devices: nor does its next code say it did")
			var back := false
			var why := ""
			for c in g.older_copies():
				why += String(c["why"]) + "; "
				var cd = JSON.parse_string(FileAccess.get_file_as_string(String(c["path"])))
				if String(c["why"]) == "" and (cd["ui"] as Dictionary).has(rk):
					back = g.restore_copy(String(c["path"]))
					break
			_ok(back and g.ui.has(rk) and absf(g.chips() - 6.0e5) < 1.0, "two devices: the game left is an older copy, with its %s and the chips it left (%s)" % [rk, why])
	g.reset_game()


func _spin_once_in_any_slot() -> void:
	## Round 16: today's free spin came again when the game went to another of
	## the three saved games by a code, spun there, and back from a copy here.
	_wipe_slots()
	_casino_game()
	_began_earlier()
	var at: float = g.started_at
	g.save_game()
	var code: String = g.short_code()
	OS.delay_msec(1100)
	g.reset_game()
	_ok(g.switch_slot(2) == "" and g.restore_code(code), "three games: (setup) the game moves to the second (%s)" % g.restore_error)
	_ok(g.wheel_ready() and not g.spin_wheel(false).is_empty() and not g.wheel_ready(), "three games: (setup) today's spin is had there")
	OS.delay_msec(1100)
	g.save_game()   # (a save within a second of the last is skipped)
	g.reset_game()
	_ok(g.switch_slot(1) == "" and g.restore_copy(String(_copy_of(at).get("path", ""))), "three games: (setup) an older copy brings it back here (%s)" % g.restore_error)
	_ok(not g.wheel_ready(), "three games: today's spin stays had")
	# And the game that spun, deleted (it waits in the bin): still had.
	_casino_game()
	_began_earlier()
	at = g.started_at
	g.save_game()
	code = g.short_code()
	OS.delay_msec(1100)
	g.reset_game()
	_ok(g.switch_slot(2) == "" and g.restore_code(code) and not g.spin_wheel(false).is_empty(), "three games: (setup) moved and spun again, another game (%s)" % g.restore_error)
	OS.delay_msec(1100)
	g.save_game()
	g.reset_game()
	_ok(g.switch_slot(1) == "" and g.delete_slot(2) and g.restore_copy(String(_copy_of(at).get("path", ""))), "three games: (setup) that place deleted, and back from the copy here (%s)" % g.restore_error)
	_ok(not g.wheel_ready(), "three games: today's spin stays had with the other game in the bin")
	_wipe_slots()
	g.reset_game()


func _there_and_back() -> void:
	## Round 16: a player who moves to another device mid-climb or mid free
	## spins, plays there and comes back finds the round still in play.
	_wipe_slots()
	g._desk_away_at = 0.0
	g.restore_guard = true
	var spins := {"theme": "classic", "left": 10, "line": 500.0, "won": 0.0, "cost": 4.0e5, "run": 0, "n": 10}
	var climb := {"mode": "normal", "stake": 4.0e5, "layout": [[0], [1], [2]], "step": 0, "picks": [], "over": false}
	for rk in ["slots_free", "tower_round"]:
		var rec: Dictionary = spins if rk == "slots_free" else climb
		_casino_game()
		_began_earlier()
		g._gc_up = -1.0e12
		g._dict_at = 0.0
		g.save_game()
		g.ui[rk] = rec.duplicate(true)
		_ok(g.casino_stake(4.0e5), "there and back: (setup) %s paid for" % rk)
		var sent: String = g.short_code()
		var here := FileAccess.get_file_as_string(g.GUARD_PATH)
		# The other device: it never had the round, only its price.
		g.ui.erase(rk)
		g._guard = {}
		_ok(g.restore_code(sent) and not g.ui.has(rk), "there and back: (setup) the other device has the game, %s stays behind (%s)" % [rk, g.restore_error])
		g.casino_game = "roulette"
		_ok(g.casino_stake(1.0e4), "there and back: (setup) and a bet is made there")
		g.save_game()
		g.load_game()   # closed and opened again there
		var home: String = g.short_code()
		# Back on the first, where the round still waits.
		g._guard = JSON.parse_string(here)
		g.ui.erase("paid")
		g.ui[rk] = rec.duplicate(true)
		_ok(g.restore_code(home) and g.ui.has(rk) and absf(g.chips() - 5.9e5) < 1.0, "there and back: %s is still in play, beside the chips left (%s)" % [rk, g.restore_error])
		_ok(not g.ui.has("paid"), "there and back: the save itself holds nothing extra by then")
		# Odd values in a code: no error, and never a free round.
		for odd in [null, 7, "x", {"a": 1}, [1, null, {}, "far too long to be one", "zzzzzz"]]:
			OS.delay_msec(20)
			var d: Dictionary = g._code_dict()
			d["counters"]["casino_bet"] = 0.0
			d["ui"]["paid"] = odd
			g.counters["casino_bet"] = 1.0e6   # (more bet here than the code says)
			g.ui[rk] = rec.duplicate(true)
			_ok(g.restore_code(_late_code(d)) and not g.ui.has(rk), "there and back: an odd note (%s) loads, and brings no round" % str(odd))
		g.ui.erase("paid")
	# Two machines' spins wait, and only one was paid for by the game that comes.
	for paid in ["classic", "neon"]:
		var neon := {"theme": "neon", "left": 7, "line": 900.0, "won": 0.0, "cost": 2.0e5, "run": 0, "n": 7}
		g.ui["slots_free"] = spins.duplicate(true)
		g.ui["slots_free"]["held"] = {"neon": neon}
		OS.delay_msec(20)
		var d2: Dictionary = g._code_dict()
		d2["ui"]["paid"] = g._round_ids(spins if paid == "classic" else neon)
		_ok(g.restore_code(_late_code(d2)), "there and back: (setup) a game that paid for one machine's spins (%s)" % g.restore_error)
		var f: Dictionary = g.ui.get("slots_free", {})
		_ok(String(f.get("theme", "")) == paid and int(f.get("left", 0)) == (10 if paid == "classic" else 7) and not f.has("held"), "there and back: %s keeps its spins, the other machine's go" % paid)
	g.ui.erase("slots_free")
	# Short codes stay short: nothing in play, and the most there can be.
	var plain: Dictionary = g._code_dict()
	(plain["ui"] as Dictionary).erase("paid")
	var was := SaveCode.encode(plain).length()
	var none := SaveCode.encode(g._code_dict()).length()
	var full: Dictionary = plain.duplicate(true)
	full["ui"]["paid"] = []
	for i in g.PAID_MAX:
		full["ui"]["paid"].append("%06x" % (str(i).hash() & 0xffffff))
	var most := SaveCode.encode(full).length()
	_ok(none - was <= 20 and most - was <= 80, "short codes: %d letters before, %d with nothing in play, %d at the very most" % [was, none, most])
	g.reset_game()


func _honest_clocks() -> void:
	## Round 16: no honest change of clock shortens a boost: what is left is
	## never less than what the real time gone by leaves.
	var keep: float = g.test_clock_s
	var bias: int = g._tz_bias_min
	# [what, seconds really gone by, how far the clock is put, minutes the zone moves]
	for c in [["a flight west", 600.0, 0.0, -480], ["a flight east", 600.0, 0.0, 780], ["summer time ends", 600.0, 0.0, -60],
			["the clock put back 2 minutes", 30.0, -120.0, 0], ["the clock put back 2 minutes, later", 600.0, -120.0, 0], ["an hour's sleep", 3600.0, 0.0, 0]]:
		for how in ["shut", "PC away"]:
			g._desk_away_at = 0.0
			g.reset_game()
			g.test_clock_s = keep
			var was_desk: bool = g.desktop
			g.desktop = was_desk or how == "PC away"
			g.cash = 1.0e6
			g.open_business("shop", "Shop")
			_ok(g.start_ibost(), "honest clock: (setup) x2 on")
			g.rush_until = g.now() + 900.0
			g._last_now = g.now()
			if how == "shut":
				g.save_game()
			else:
				g.desk_go_away()
			g.test_clock_s += float(c[1]) + float(c[2])
			g._tz_bias_min = bias + int(c[3])
			if how == "shut":
				g._last_now = 0.0
				g.load_game()
			else:
				g.desk_come_back()
			g._process(0.01)
			var due: float = g.IBOOST_LEN_S - float(c[1])
			_ok(g.ibost_left() > due - 3.0, "honest clock: %s (%s): the x2 has %.0f s left, %.0f due" % [c[0], how, g.ibost_left(), due])
			_ok(g.rush_until - g.now() > 900.0 - float(c[1]) - 3.0, "honest clock: %s (%s): nor is a Rush shorter" % [c[0], how])
			g.desktop = was_desk
			g._tz_bias_min = bias
	g._desk_away_at = 0.0
	g.test_clock_s = keep
	g._last_now = 0.0
	g.reset_game()
