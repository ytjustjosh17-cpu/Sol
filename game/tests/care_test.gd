extends SceneTree
## Upkeep test: the small things around the game. Run it twice, like CI:
##   godot --headless --path game -s res://tests/care_test.gd               (phone)
##   godot --headless --path game -s res://tests/care_test.gd -- --desktop  (PC)
## - The log: start-up time, a "last seen alive" time in the running flag,
##   what an unexpected end says, and user folder names taken out of paths
##   (problem reports are shared; the example user is Sam).
## - Settings: a backup file over 5 MB is refused before it is read; Reset
##   starts the first-time guide again; Licences opens its page.
## - Rivals (phone): a real tap on "Show N richer" rebuilds the list after
##   the tap, not during it (the tap's input walked up from a freed row:
##   "!is_inside_tree" errors, which check_all fails on).
## - A celebration a dialog sends away (it shows again later) leaves no
##   timer behind to fire on its freed card ("Lambda capture was freed",
##   which check_all fails on), and comes back once the dialog closes.
## - Words and sounds: "1 round" (not "1 rounds"); buying a unit plays the
##   buy sound, not just the tap.
## - The problem report (1.8): engine errors grouped ("x30") with the screen
##   showing when each first came, repeated log lines collapsed, emails,
##   links, codes, places and phone numbers scrubbed, a version line our
##   tools parse, under 20 KB, and the "What were you doing?" box.
##   SOL_REPORT_SAMPLE=<file> saves the test's report there, to look at.

var fails := 0
var g
var kit
var main
var desk := false
var sounds: Array = []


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


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _toast_text() -> String:
	## The toast showing and any waiting behind it.
	var t = kit._toast
	return (String(t.get_meta("text", "")) if t != null and is_instance_valid(t) else "") + " " + str(kit._toast_q)


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = kit.desktop
	print("NOTE  Kit.desktop = %s" % desk)
	root.size = Vector2i(1440, 900) if desk else Vector2i(390, 844)
	await process_frame
	await process_frame
	await _log_checks()
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(1.0)
	g.away_unseen = false
	while kit.close_top():
		await _wait(0.3)
	_words()
	await _celebration_aside()
	await _buy_sound()
	await _settings_checks()
	await _report_checks()
	_load_line_checks()
	_medal_floor_checks()
	if not desk:
		await _rivals_toggle()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _log_checks() -> void:
	var gl = root.get_node("GameLog")
	var lines: Array = gl._lines
	_ok(lines.any(func(l): return String(l).contains("Ready in ") and String(l).contains(" ms")), "the log says how long start-up took")
	# Folder names out of paths, on every system.
	var cases := {
		"Saved to C:\\Users\\Sam\\Downloads\\Sol backup.txt": "Saved to C:\\Users\\<user>\\Downloads\\Sol backup.txt",
		"at C:/Users/Sam Smith/AppData/Roaming/Sol/logs/godot.log": "at C:/Users/<user>/AppData/Roaming/Sol/logs/godot.log",
		"d:\\users\\sam\\x": "d:\\users\\<user>\\x",
		"/home/sam/.local/share/Sol/save.json": "/home/<user>/.local/share/Sol/save.json",
		"/Users/sam/Library/Application Support/Sol": "/Users/<user>/Library/Application Support/Sol",
		"Sam has 3 companies and £5M": "Sam has 3 companies and £5M",
	}
	for k in cases:
		var got: String = gl.scrub_paths(k)
		_ok(got == cases[k], "scrubbed: '%s' -> '%s'" % [k, got])
	_ok(gl.scrub_paths(gl.scrub_paths("C:\\Users\\Sam\\x")) == "C:\\Users\\<user>\\x", "scrubbing twice changes nothing more")
	gl.info("test", "Backup written to C:\\Users\\Sam\\Downloads\\Sol backup.txt")
	var rep: String = gl.report()
	_ok(not rep.contains("\\Sam\\") and rep.contains("C:\\Users\\<user>\\Downloads"), "the problem report carries no user folder name")
	# What an unexpected end says.
	var now := 1_800_000_000.0
	var plain: String = gl.unexpected_text(0.0, now)
	_ok(plain.begins_with("The last session ended unexpectedly") and not plain.contains("alive"), "unexpected end with no heartbeat: the plain line")
	var t: String = gl.unexpected_text(now - 125.0 * 60.0, now)
	_ok(t.contains("last seen alive") and t.contains("125 min before this start"), "unexpected end says when it was last seen alive: %s" % t)
	# The heartbeat rewrites the running flag every 5 minutes.
	var f := FileAccess.open(gl.FLAG, FileAccess.WRITE)
	f.store_string("1000")
	f.close()
	gl._alive_timer = gl.ALIVE_EVERY_S - 0.001
	await process_frame
	await process_frame
	var v := float(FileAccess.get_file_as_string(gl.FLAG).strip_edges())
	_ok(absf(v - Time.get_unix_time_from_system()) < 10.0, "the running flag holds a fresh 'last seen alive' time (%d)" % int(v))
	_ok(gl._read_alive() > 1000.0, "the next start reads it back")


func _words() -> void:
	_ok(CasinoStatsPage.rounds_text(1) == "1 round", "casino stats: 1 round")
	_ok(CasinoStatsPage.rounds_text(2) == "2 rounds" and CasinoStatsPage.rounds_text(0) == "0 rounds", "casino stats: 0 and 2 rounds")
	_ok(CasinoStatsPage.rounds_text(1204) == "%s rounds" % g.group(1204), "casino stats: big numbers grouped")


func _buy_sound() -> void:
	var spy = load("res://tests/care_spy.gd").new()
	spy.log_to = sounds
	var old = kit.sfx
	kit.sfx = spy
	var id := String(g.businesses()[0]["id"])
	g.cash = 1.0e9
	g.open_business(id, String(g.businesses()[0]["names"][0]))
	g.cash = 1.0e9
	var u0 := int(g.biz[id]["units"])
	sounds.clear()
	if desk:
		main.show_page(1)
		await _wait(0.5)
		main._pages[1]._d_buy_unit(id)
	else:
		var d := BusinessDetail.new(id)
		main.push(d)
		await _wait(0.6)
		d._on_buy()
	_ok(int(g.biz[id]["units"]) > u0, "a unit was bought")
	_ok(sounds.has("buy") or sounds.has("fanfare"), "buying a unit plays the buy sound (%s)" % str(sounds))
	if not desk:
		main.pop()
	else:
		main.show_page(0)
	await _wait(0.5)
	kit.sfx = old
	spy.free()


func _settings_page() -> Control:
	if desk:
		main.show_page(main.SEC_SETTINGS)
		await _wait(0.6)
		return main._pages[main.SEC_SETTINGS]
	var sp := SettingsPage.new()
	main.push(sp)
	await _wait(0.6)
	return sp


func _close_settings() -> void:
	while kit.close_top():
		await _wait(0.3)
	if desk:
		main.show_page(0)
	else:
		while not main._stack.is_empty():
			main.pop()
			await _wait(0.5)
	await _wait(0.4)


func _settings_checks() -> void:
	var sp = await _settings_page()
	# A file over 5 MB is not a backup: refused before it is read.
	var big := "user://care_big_backup.txt"
	var f := FileAccess.open(big, FileAccess.WRITE)
	var blob := PackedByteArray()
	blob.resize(SettingsPage.BACKUP_MAX_BYTES + 1024)
	blob.fill(65)
	f.store_buffer(blob)
	f.close()
	sp.load_backup_from(big)
	await _wait(0.2)
	_ok(not kit.has_open() and _toast_text().contains("too big"), "a backup file over 5 MB is refused (%s)" % _toast_text())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(big))
	# Licences: its own page.
	var lic: Control = sp.find_child("Licences", true, false)
	_ok(lic != null, "Settings has a Licences row")
	if lic != null:
		(lic as BaseButton).pressed.emit()
		await _wait(0.6)
		_ok(not main._stack.is_empty() and main._stack.back() is LicencesPage, "Licences opens its page")
		main.pop()
		await _wait(0.6)
	await _close_settings()
	# Reset: the guide starts again on the fresh game.
	g.ui["guide_done"] = true
	sp = await _settings_page()
	sp._on_reset()
	await _wait(0.9)   # past Kit.LOSS_GUARD_MS
	var reset_b: BaseButton = null
	for b in kit.find_children("*", "BaseButton", true, false):
		if String(b.get("text")) == "Reset" and (b as Control).is_visible_in_tree():
			reset_b = b
	_ok(reset_b != null, "Reset asks first")
	if reset_b != null:
		reset_b.pressed.emit()
		await _wait(1.0)
		var guide_on: bool = main.get_children().any(func(c): return c is Guide)
		_ok(guide_on, "after Reset the first-time guide starts again")
		_ok(main._current == 0, "after Reset the game shows Earn, where the guide starts")
	await _close_settings()


func _report_checks() -> void:
	var gl = root.get_node("GameLog")
	# Engine errors, grouped: the same error 30 times is one line, "x30",
	# with the engine function, or the script and function it came from.
	g.note_screen("CareCheckPage")
	var txt := ""
	for i in 30:
		txt += "ERROR: Care check shape trouble.\n   at: canvas_item_add_care (servers/rendering/care.cpp:17)\n"
	txt += "SCRIPT ERROR: Invalid access to property 'x' on Sam.\n          at: _draw (res://scripts/care_thing.gd:42)\n"
	txt += "SCRIPT ERROR: Invalid access to property 'x' on Sam.\n          at: _draw (res://scripts/care_thing.gd:42)\n"
	txt += "WARNING: 12-06 16:00:00 ERROR save: Save failed: disk full\n     at: push_warning (core/variant/variant_utility.cpp:1118)\n"
	gl.feed_engine(txt)
	var errs: Array = gl.engine_errors()
	var shape: Dictionary = {}
	var scr: Dictionary = {}
	for e in errs:
		if String(e["msg"]).begins_with("Care check shape"):
			shape = e
		if String(e["msg"]).begins_with("Invalid access"):
			scr = e
	_ok(not shape.is_empty() and int(shape["n"]) == 30, "an engine error 30 times is one group, x30 (%s)" % str(shape.get("n", 0)))
	_ok(String(shape.get("at", "")) == "canvas_item_add_care", "the group names the engine function (%s)" % shape.get("at", ""))
	_ok(String(shape.get("screen", "")).contains("CareCheckPage"), "the group says which screen was showing (%s)" % shape.get("screen", ""))
	_ok(not scr.is_empty() and int(scr["n"]) == 2 and String(scr["at"]) == "care_thing.gd:42 _draw", "a script error names its script, line and function (%s)" % scr.get("at", ""))
	_ok(not errs.any(func(e): return String(e["msg"]).contains("disk full")), "our own ERROR lines are not counted twice as engine warnings")
	# The real hook: errors the engine writes to its log are read back and grouped.
	g.note_screen("CareHookPage")
	for i in 5:
		push_error("Care hook check, made on purpose")
	await _wait(1.3)
	gl.poll_engine_log()
	var hook: Dictionary = {}
	for e in gl.engine_errors():
		if String(e["msg"]).begins_with("Care hook check"):
			hook = e
	_ok(int(hook.get("n", 0)) == 5 and String(hook.get("screen", "")).contains("CareHookPage"), "errors in the engine's own log are read, grouped (x%d) and tagged (%s)" % [int(hook.get("n", 0)), hook.get("screen", "")])
	# Repeated lines collapse; different ones stay.
	var lines: Array = []
	for i in 12:
		lines.append("12-06 16:%02d:54 INFO  perf: fps %d, nodes %d" % [i, 160 - i, 5000 + i])
	lines.append("12-06 16:30:00 INFO  ui: Tab Property")
	var col: Array = gl.collapse(lines)
	_ok(col.size() == 2 and String(col[0]).contains("x12") and String(col[0]).contains("fps 149"), "12 lines that differ only in numbers collapse to one, x12, with the last values (%s)" % (col[0] if not col.is_empty() else ""))
	_ok(String(col.back()).ends_with("Tab Property"), "a different line after them stays")
	# Scrubs: nothing personal.
	var dirty := "Sam wrote to sam.smith@example.com from C:\\Users\\Sam\\x at 51.50740, -0.12780 via https://tiles.example.com/14/8185/5448.pbf with code " + "QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVo0NTY3ODkwYWJjZGVm" + "=="
	var clean: String = gl.scrub(dirty)
	_ok(not clean.contains("@example.com") and clean.contains("<email>"), "emails come out (%s)" % clean)
	_ok(not clean.contains("8185") and clean.contains("https://tiles.example.com/..."), "links keep only their site")
	_ok(not clean.contains("51.5074") and clean.contains("<place>"), "map places come out")
	_ok(not clean.contains("QUJDREVG") and clean.contains("<code>"), "long codes (a backup code) come out")
	_ok(not clean.contains("\\Sam\\"), "folder names still come out")
	var said: String = gl.clean_note("It froze. Call me on 0161 496 0999 or sam@example.com")
	_ok(not said.contains("496") and not said.contains("@") and said.begins_with("It froze."), "the player's note loses phone numbers and emails (%s)" % said)
	# The report: a version line to parse, the note, the errors, under 20 KB.
	var words := ["amber", "brook", "cedar", "dune", "ember", "fjord", "grove", "heath", "inlet", "jetty"]
	for i in 450:
		var w: Array = []
		for k in 45:
			w.append(words[(i * 7 + k * 3 + i / 10) % words.size()])
		gl.info("care", "Long line %d %s" % [i, " ".join(w)])
	var rep: String = gl.report("Opened the Property tab, then it froze")
	if OS.get_environment("SOL_REPORT_SAMPLE") != "":
		var sf := FileAccess.open(OS.get_environment("SOL_REPORT_SAMPLE"), FileAccess.WRITE)
		sf.store_string(rep)
		sf.close()
	var first := rep.get_slice("\n", 0)
	var kv := {}
	for part in first.trim_prefix("=== Sol problem report === ").split("; "):
		if part.contains("="):
			kv[part.get_slice("=", 0)] = part.get_slice("=", 1)
	_ok(first.begins_with("=== Sol problem report === ") and kv.get("format", "") == str(gl.REPORT_FORMAT) and kv.get("version", "") == ProjectSettings.get_setting("application/config/version") and kv.get("build", "") == ("pc" if desk else "phone"), "the first line parses: %s" % first)
	_ok(rep.to_utf8_buffer().size() <= gl.REPORT_MAX, "the report stays under 20 KB with a full log (%d bytes)" % rep.to_utf8_buffer().size())
	_ok(rep.contains("Opened the Property tab, then it froze"), "the report carries what the player was doing")
	_ok(rep.contains("x30 ERROR Care check shape trouble.") and rep.contains("on CareCheckPage"), "the report lists engine errors grouped, with the screen")
	_ok(rep.contains("Save: ") and rep.contains("PC: ") and rep.contains("Market: ") and rep.contains("orphan nodes"), "the report has the save, PC, market and node lines")
	_ok(not rep.contains("@example.com") and not rep.contains("\\Sam\\"), "the report carries no email or folder name")
	_ok(rep.contains("Long line 449") and not rep.contains("Long line 0 "), "trimmed to fit: the newest lines stay, the oldest go")
	# The box in Settings: Report a problem asks first, then copies with the words in.
	var sp = await _settings_page()
	sp._on_report()
	await _wait(0.6)
	var box: Control = null
	for c in kit.find_children("*", "VBoxContainer", true, false):
		if c is SettingsPage.ReportBox:
			box = c
	_ok(box != null and (box as SettingsPage.ReportBox).field.is_visible_in_tree(), "Report a problem shows a 'What were you doing?' box")
	if box != null:
		(box as SettingsPage.ReportBox).field.text = "Sam was buying a flat"
		_ok((box as SettingsPage.ReportBox).note() == "Sam was buying a flat", "the box gives its words to the report")
		var copy_b: BaseButton = null
		for b in kit.find_children("*", "BaseButton", true, false):
			if String(b.get("text")) == "Copy report" and (b as Control).is_visible_in_tree():
				copy_b = b
		_ok(copy_b != null, "the card has a Copy report button")
		if copy_b != null:
			copy_b.pressed.emit()
			await _wait(0.8)
			_ok(gl._lines.any(func(l): return String(l).contains("Problem report copied")), "Copy report copies the report")
	await _close_settings()


func _load_line_checks() -> void:
	## The report's Save line says what the last load read: an old save
	## (1.0's v7) migrated, then the .bak copy when the main file is damaged.
	var gl = root.get_node("GameLog")
	var fd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/save_v7.json"))
	fd["saved_at"] = g.now()
	var f := FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(fd))
	f.close()
	if FileAccess.file_exists(g.SAVE_BAK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(g.SAVE_BAK))
	g.load_game()
	var line: String = gl._load_text(g)
	_ok(line.contains("loaded the main file") and line.contains("migrated from v7 to v%d" % g.SAVE_VERSION) and g.biz.size() == 4, "an old v7 save loads and the report says so: %s" % line)
	g.save_game()
	g.save_game()   # the second save keeps the first as .bak
	f = FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	g.load_game()
	line = gl._load_text(g)
	_ok(line.contains("the backup copy (save.json.bak)") and line.contains("notice: Save damaged"), "a damaged save loads from .bak and the report says so: %s" % line)
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE


func _medal_floor_checks() -> void:
	## A net worth or rival medal pays at least 1% of the worth it asks for,
	## even when the worth came before company income (a coin jump): the
	## owner's "Net worth £10B" paid £500.
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.cash = 2.0e10
	g._check_achievements()
	var w10: Dictionary = g.reward_for("ach:worth_10")
	var r13: Dictionary = g.reward_for("ach:rivals_13")
	_ok(not w10.is_empty() and float(w10["amount"]) >= 0.01 * 1.0e10, "Net worth £10B pays at least 1%% of it (%s)" % g.money(float(w10.get("amount", 0.0))))
	_ok(not r13.is_empty() and float(r13["amount"]) >= Data.MEDAL_FLOOR_SHARE * float(Data.RIVALS[12][2]), "beating 13 rivals pays at least 1%% of the 13th's worth (%s)" % g.money(float(r13.get("amount", 0.0))))
	var t100: Dictionary = g.reward_for("ach:taps_100")
	_ok(t100.is_empty() or float(t100["amount"]) == 500.0, "other medals keep their floor")
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE


func _tap(at: Vector2) -> void:
	## A finger: a touch, which the phone turns into a mouse click (as p2's spam did).
	for down in [true, false]:
		var tt := InputEventScreenTouch.new()
		tt.index = 0
		tt.pressed = down
		tt.position = at
		Input.parse_input_event(tt)


func _rivals_toggle() -> void:
	var rp := RivalsPage.new()
	main.push(rp)
	await _wait(0.7)
	var t: Control = null
	for b in rp.find_children("*", "Row", true, false):
		if String(b.title_l.text).begins_with("Show ") and (b as Control).is_visible_in_tree():
			t = b
			break
	_ok(t != null, "Rivals has a Show richer or Show passed row")
	if t != null:
		var before: String = String(t.title_l.text)
		_tap(t.get_global_rect().get_center())
		await _wait(0.3)
		var after := ""
		for b in rp.find_children("*", "Row", true, false):
			if String(b.title_l.text).begins_with("Hide "):
				after = String(b.title_l.text)
		_ok(after != "", "a tap on '%s' opens the group (%s)" % [before, after])
	main.pop()
	await _wait(0.6)


func _celebration_aside() -> void:
	kit.celebrate("Goal done", "Sam's test goal", "+£1")
	await _wait(0.6)
	kit.sheet("Sam's sheet", "A dialog over the celebration", [{"text": "OK", "style": "primary"}])
	await _wait(0.5)
	kit.close_top()
	await _wait(4.5)   # past the first card's 3.2 s, and the card shown again after the dialog
	_ok(kit._cele_queue.is_empty(), "the celebration came back after the dialog and is done")
	await _wait(3.5)
	_ok(not kit._cele_open, "no celebration left open")
