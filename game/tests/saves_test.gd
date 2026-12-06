extends SceneTree
## 1.8 saves: save slots (several whole games on one device), the older
## copies Sol keeps by itself (and falls back to), and on a computer the
## backup file kept up to date. Run it twice:
##   godot --headless --path game -s res://tests/saves_test.gd               (phone)
##   godot --headless --path game -s res://tests/saves_test.gd -- --desktop  (PC)

var fails := 0
var g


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


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	g.sim_time = -1.0
	g.restore_guard = true
	_fresh_device()
	await _slots()
	_ring()
	_auto_file()
	_fresh_device()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _fresh_device() -> void:
	## No games, no copies, no slots file: as a new install.
	if g.slot != 1:
		g._use_slot(1)
	g._wipe_dir("user://slots/")
	g._wipe_dir("user://backups/")
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path("user://")):
		if f.begins_with("save") or f in ["slots.json", "autobackup.cfg", "restore_guard.json"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	g._reset_memory()
	g.load_held()


func _rich() -> void:
	g._pc_grant(["stocks", "wallet", "miner"])
	g.cash = 1.0e12
	var n := 0
	for b in Data.BUSINESSES:
		if n >= 3:
			break
		if g.open_business(String(b["id"]), "Sam's " + String(b["name"])):
			n += 1
	g.buy_property(0)
	g.cash = 5.0e11
	g.recalc()
	g.save_game()


func _core() -> String:
	var d: Dictionary = g.to_dict().duplicate(true)
	for k in ["saved_at", "visits", "history", "counters", "daily", "weekly", "monthly", "news", "price_hist", "hist_q", "hist_h", "hist_m",
			"prices", "fair_log", "moods", "trends", "coin_shift", "market", "mine_eff", "channel", "ui", "deal", "deal_wait", "sun_wait", "pc", "calendar", "season"]:
		d.erase(k)
	d.erase("total_earned")   # pennies earned while the test runs
	for pk in d["props"].keys():
		d["props"][pk].erase("held")   # and seconds of keeping
	return JSON.stringify(_round(d), " ", true)


func _round(v):
	## Four figures: the seconds between two loads move cash and wear a hair.
	match typeof(v):
		TYPE_FLOAT:
			return 0.0 if v == 0.0 else snappedf(v, pow(10.0, floor(log(absf(v)) / log(10.0)) - 3.0))
		TYPE_DICTIONARY:
			var o := {}
			for k in v.keys():
				o[k] = _round(v[k])
			return o
		TYPE_ARRAY:
			return (v as Array).map(func(x): return _round(x))
	return v


func _slots() -> void:
	_rich()
	var a_cash: float = g.cash
	var a_start: float = g.started_at
	g.ui["text_size"] = 1.15
	var main = load("res://scenes/main.tscn").instantiate()
	main.quit_fn = func(): pass
	root.add_child(main)
	for i in 4:
		await process_frame
	_ok(g.slot == 1 and g.SAVE_PATH == "user://save.json", "1.8: today's save is game 1, where it always was")
	_ok(g.switch_slot(2) == "" and g.slot == 2 and g.biz.is_empty() and g.cash < 1.0e6 and FileAccess.file_exists("user://slots/2/save.json"),
		"1.8: an empty slot opens as a new game, saved at once in its own folder")
	_ok(float(g._slots_read()["current"]) == 2.0, "1.8: the open game is remembered for next time")
	_ok(is_equal_approx(float(g.ui.get("text_size", 1.0)), 1.15), "1.8: device settings (text size) come along to the other game")
	var a_file = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	_ok(a_file != null and is_equal_approx(float(a_file["cash"]), a_cash) and (a_file["biz"] as Dictionary).size() == 3, "1.8: game 1 was saved as it was before the switch")
	g.cash = 777.0
	g.save_game()
	var b_code: String = g.backup_code()
	_ok(g.switch_slot(1) == "" and is_equal_approx(g.cash, a_cash) and g.biz.size() == 3 and is_equal_approx(g.started_at, a_start), "1.8: back to game 1, all of it")
	var d1 := _core()
	g._reset_memory()
	g.load_game()
	var d2 := _core()
	var diff := ""
	var a1: PackedStringArray = d1.split("\n")
	var a2: PackedStringArray = d2.split("\n")
	for i in mini(a1.size(), a2.size()):
		if a1[i] != a2[i]:
			diff = a1[i].strip_edges() + " / " + a2[i].strip_edges()
			break
	_ok(d1 == d2, "1.8: a game opened by a switch is the same as one loaded fresh (nothing of game 2 left in memory) %s" % diff)
	_ok(g.backup_code() != b_code, "1.8: a backup code is the open game's")
	# One game in one slot: a copy of game 1 in game 2 would be an undo.
	var a_code: String = g.backup_code()
	g.switch_slot(2)
	_ok(not g.restore_code(a_code) and g.restore_error.contains("Game 1") and is_equal_approx(g.cash, 777.0),
		"1.8: game 1's code can't be restored into game 2 (%s)" % g.restore_error)
	# Leaks and redraws: switching back and forth with the game on screen.
	var objs0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	for i in 6:
		g.switch_slot(1 if g.slot == 2 else 2)
		for k in 3:
			await process_frame
	var objs1 := Performance.get_monitor(Performance.OBJECT_COUNT)
	_ok(objs1 - objs0 < 400.0, "1.8: six switches with the game on screen leave no pile of objects (%+d)" % int(objs1 - objs0))
	if g.slot != 2:
		g.switch_slot(2)
	# Per-game files stay per game.
	g.reset_game()
	_ok(FileAccess.file_exists("user://slots/2/save.pre_reset.json") and not FileAccess.file_exists("user://save.pre_reset.json"), "1.8: a reset keeps its copy in its own game's folder")
	g.switch_slot(1)
	_ok(is_equal_approx(g.cash, a_cash), "1.8: a reset in game 2 leaves game 1 alone")
	# Names.
	_ok(g.rename_slot(2, "  Sam\nplays  ") == "Samplays" and g.slot_name(2) == "Samplays" and g.slot_name(3) == "Game 3", "1.8: a game can be renamed (no odd characters)")
	_ok(g.rename_slot(2, "") == "Game 2", "1.8: an empty name goes back to Game 2")
	# A held slot never opens over the game.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://slots/3"))
	var newer := JSON.stringify({"version": 99, "cash": 5.0, "sol_version": "9.9.9"})
	_put("user://slots/3/save.json", newer)
	var why: String = g.switch_slot(3)
	_ok(why.contains("newer") and g.slot == 1 and is_equal_approx(g.cash, a_cash) and not g.save_blocked and FileAccess.get_file_as_string("user://slots/3/save.json") == newer,
		"1.8: a slot from a newer Sol isn't opened; game 1 stays open and the file is untouched (%s)" % why)
	_ok(bool(g.slot_summary(3)["newer"]) and load("res://scripts/saves_page.gd").slot_words(g.slot_summary(3)) == "From a newer Sol", "1.8: the Saves page says so")
	g._wipe_dir("user://slots/3/")
	# Delete and bring back once.
	_ok(not g.delete_slot(1), "1.8: the open game can't be deleted")
	_ok(g.delete_slot(2) and not g.slot_used(2) and g.can_undelete(2) and FileAccess.file_exists("user://slots/deleted-2/save.json"), "1.8: deleting game 2 moves its files aside")
	_ok(g.undelete_slot(2) and g.slot_used(2) and not g.can_undelete(2), "1.8: and it can come back once")
	_ok(g.switch_slot(2) == "" and g.biz.is_empty(), "1.8: the game that came back opens")
	g.switch_slot(1)
	# The Saves page lists every slot.
	var sp = load("res://scripts/saves_page.gd").new()
	main.push(sp, true)
	for k in 3:
		await process_frame
	var rows := 0
	for n in range(1, g.SLOT_MAX + 1):
		if sp.find_child("Slot%d" % n, true, false) != null:
			rows += 1
	_ok(rows == g.SLOT_MAX, "1.8: the Saves page shows %d games" % rows)
	main.queue_free()
	await process_frame


func _ring() -> void:
	_fresh_device()
	_rich()
	g._reset_memory()
	g.load_held()
	var files: Array = g.ring_files()
	_ok(files.size() == 1 and FileAccess.get_file_as_string(String(files[0]["path"])) == FileAccess.get_file_as_string("user://save.json"),
		"1.8: a save that loads clean is kept as an older copy")
	# Pruning: the newest three, plus the newest of each of the last three days.
	var now := int(Time.get_unix_time_from_system())
	var day := 86400
	for t in [now - 60, now - 120, now - 180, now - day - 5, now - day - 50, now - 2 * day, now - 3 * day, now - 9 * day]:
		g._ring_day_at = 0.0
		DirAccess.copy_absolute(ProjectSettings.globalize_path("user://save.json"), ProjectSettings.globalize_path("user://backups/save-%d.json" % t))
	g._ring_prune()
	var left := (g.ring_files() as Array).map(func(f): return int(f["at"]))
	_ok(left.size() <= 6 and not left.has(now - 9 * day) and not left.has(now - day - 50) and left.has(now - day - 5), "1.8: the copies stay few (%d kept)" % left.size())
	# Main and .bak both unreadable: the newest good copy loads, and says so.
	var good_cash: float = g.cash
	_put("user://save.json", "{\"version\": 3")
	_put("user://save.json.bak", "garbage")
	g._reset_memory()
	g.load_held()
	_ok(g.load_notice.contains("Loaded the copy from") and absf(g.cash - good_cash) < good_cash * 0.01 and g.biz.size() == 3,
		"1.8: with main and .bak broken, the newest good copy loads (%s)" % g.load_notice)
	g.save_game()
	_ok(FileAccess.file_exists("user://save.corrupt.json"), "1.8: the broken main was kept aside")
	# Restore an older copy: through the backup checks.
	var list: Array = g.older_copies()
	_ok(not list.is_empty() and float(list[0]["cash"]) > 0.0, "1.8: Settings lists the older copies with their cash (%d)" % list.size())
	g.cash = 1.0e15
	g.restore_guard = false
	_ok(g.restore_copy(String(list[0]["path"])) and g.cash < 1.0e15, "1.8: an older copy can be put back")
	g.restore_guard = true
	g._guard_trade()
	g.save_game()
	_ok(not g.restore_copy(String(list[list.size() - 1]["path"])) and g.restore_error.contains("trade"), "1.8: but never past a trade (%s)" % g.restore_error)


func _auto_file() -> void:
	_fresh_device()
	_rich()
	var dir := ProjectSettings.globalize_path("user://Samdocs")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("Sol backup.txt")
	g.set_auto_backup_file(path)
	if not g.desktop:
		_ok(String(g.auto_backup()["path"]) == "" and not g.auto_backup_now("test"), "1.8: a phone never keeps a backup file (no lasting path)")
		return
	_ok(bool(g.auto_backup()["on"]) and String(g.auto_backup()["path"]) == path, "1.8 PC: a chosen backup file is kept up to date, on by default")
	_ok(g.auto_backup_now("test") and FileAccess.get_file_as_string(path).begins_with("SOL1:") and not FileAccess.file_exists(path + ".tmp"),
		"1.8 PC: it is written whole (through a .tmp, none left)")
	# Every AUTO_BK_EVERY_S of play: due on the next save.
	g.cash = 4.0e11
	g.save_game()
	var before := FileAccess.get_file_as_string(path)
	g._auto_bk_at -= g.AUTO_BK_EVERY_S + 1.0
	g.cash = 3.0e11
	g._dirty = true
	g.save_game()
	_ok(FileAccess.get_file_as_string(path) != before, "1.8 PC: after the interval the next save writes it again")
	var t1 := FileAccess.get_file_as_string(path)
	g.cash = 2.0e11
	g.save_game()
	_ok(FileAccess.get_file_as_string(path) == t1, "1.8 PC: not before")
	g.cash = 1.0e11
	g.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_ok(FileAccess.get_file_as_string(path) != t1, "1.8 PC: and on quit")
	g.restore_guard = false
	var code := FileAccess.get_file_as_string(path)
	g.cash = 5.0
	_ok(g.restore_code(code) and absf(g.cash - 1.0e11) < 1.0e9, "1.8 PC: the file restores the game as it was at quit")
	g.restore_guard = true
	# Never in a code, the log or a problem report.
	var log_text := FileAccess.get_file_as_string(root.get_node("GameLog").FILE) if FileAccess.file_exists(root.get_node("GameLog").FILE) else ""
	_ok(not g.backup_code().contains("Samdocs") and not log_text.contains("Samdocs") and not root.get_node("GameLog").report().contains("Samdocs") and not g.save_json().contains("Samdocs"),
		"1.8 PC: its folder is never in a backup code, the save, the log or a problem report")
	# The folder goes: switched off quietly, with a line in Settings.
	g.set_auto_backup_file(dir.path_join("gone").path_join("Sol backup.txt"))
	_ok(not g.auto_backup_now("test") and not bool(g.auto_backup()["on"]) and String(g.auto_backup()["note"]).contains("off"), "1.8 PC: a folder that is gone turns it off and says so")
	_ok(load("res://scripts/settings_page.gd").auto_words().contains("off"), "1.8 PC: Settings shows that line")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
