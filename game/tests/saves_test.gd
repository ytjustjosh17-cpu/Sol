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
	g._tz_ms = 1 << 60   # the time zone isn't read again: a slow run late in the evening lost a day halfway
	_fresh_device()
	await _slots()
	_ring()
	_auto_file()
	_twins()
	_clock_guard()
	_r6_cloud_and_stake()
	_older_copies_here()
	await _older_copies_page()
	_bad_slots()
	await _file_cancel()
	await _old_saves()
	_late_saves()
	_clean_reload()
	_r7_lost_game()
	_r7_copies()
	_r8_saves()
	_r10_clocks()
	_r8_start_over()
	_r12_landfall_cut_off()
	g.test_clock_s = 0.0
	_fresh_device()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _r12_landfall_cut_off() -> void:
	## The app closed a few seconds into a Landfall match, when leaving is
	## free: the time it stayed closed made it "long enough", so rank points went.
	for sec in [5.0, Data.LF_MIN_S + 5.0]:
		_fresh_device()
		_rich()
		var d: Dictionary = g.to_dict()
		d["saved_at"] = g.now() - 600.0
		d["lf"]["rp"] = 40
		d["lf"]["open"] = {"diff": "normal", "seed": 7, "at": g.now() - 600.0 - sec, "full": true, "late": false}
		_put(g.SAVE_PATH, JSON.stringify(d))
		g.load_game()
		_ok(g.lf_open().get("diff", "") == "normal", "landfall: (setup) a match was open when the app closed")
		g.lf_abandon()   # as opening Landfall does
		var want := 40 if sec < Data.LF_MIN_S else 40 - int(Data.LF_RP_LOSS["normal"])
		_ok(int(g.lf["rp"]) == want, "landfall: closed %d s into a match, back 10 minutes later: %d points (%d)" % [int(sec), want, int(g.lf["rp"])])


func _midday() -> void:
	## The game's clock at tomorrow's midday, so a check that moves it a few
	## minutes never crosses midnight (these failed from 23:54 to 00:03).
	var local: float = g.now() + float(g._tz_bias_min) * 60.0
	g.test_clock_s += (floorf(local / 86400.0) + 1.5) * 86400.0 - local


func _r8_start_over() -> void:
	## Start over, then back to a copy made before today's spin: the spin
	## stays used (it came back, to be spun again until the big prize).
	_midday()
	_fresh_device()
	_rich()
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true   # the casino open, so the wheel turns
	g._rb_cache = {}
	g.casino["night"] = 3
	g.casino["wheel_day"] = -1
	g.test_clock_s += 120.0
	g.keep_copy_now()
	var path := String(g.ring_files()[0]["path"])
	var spent: float = g.started_at
	g.test_clock_s += 120.0   # a later minute: rows that read the same are one
	_ok(not g.spin_wheel().is_empty(), "r8: the wheel spins")
	g.test_clock_s += 120.0
	g.reset_game()
	_ok(not g._same_start(g.started_at, spent) and g.restore_copy(path), "r8: Start over, then back to the copy (%s)" % g.restore_error)
	_ok(g._same_start(g.started_at, spent) and not g.wheel_ready(), "r8: today's spin stays used after Start over and back")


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
	g.unlock_all()   # C1: everything open, as in a game past each unlock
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


func _clean_reload() -> void:
	## 1.11.2 (the owner's PC log: "save.json: 1 damaged values put right"
	## at every start since v43, and the same for .bak). A rich game saved
	## and loaded again three times puts nothing right; a repair names what
	## it fixed, so the log says which field.
	_fresh_device()
	_rich()
	g._pc_grant(["stocks", "wallet", "miner", "speed", "notes", "camera", "editor", "tube", "mail", "pip", "landfall"])
	g.casino["chips"] = 1.0e6
	g.ui["casino_last"] = {"crash": [["2.31×", true], ["1.02×", false]], "classic": [1.5, -2.0]}
	# The cause (the parent's timeline: it came back after the Wheel or Sun
	# Forge): the casino's stats per game live in counters.cg, a table in a
	# map of numbers, and every load dropped them as damaged.
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true   # the casino open, so the wheel turns
	g._rb_cache = {}
	g.casino["wheel_day"] = -1
	_ok(not g.spin_wheel().is_empty(), "1.11.2: the daily wheel spins")
	for gid in ["forge", "classic"]:
		g.casino_game = gid
		g._cg_stake(100.0, false)
		g._cg_win(250.0)
	g.casino_game = ""
	for i in 3:
		g.save_game()
		g.save_game()   # the .bak too
		g.load_game()
		var r: Dictionary = g._read_save(g.SAVE_PATH)
		g._reset_state()
		r = g._migrate(r)
		var n: int = g.tidy_save(r)
		_ok(n == 0, "1.11.2: load %d of a rich game puts nothing right (%s)" % [i + 1, ", ".join(g.tidy_fixed)])
		g.load_game()
		_ok(g.load_notice == "", "1.11.2: load %d of a rich game is quiet (%s)" % [i + 1, g.load_notice])
		_ok(float(g.casino_game_stats("forge").get("won", 0.0)) == 250.0 and float(g.casino_game_stats("classic").get("rounds", 0.0)) == 1.0,
			"1.11.2: load %d keeps Sun Forge's and Red Sun Classic's stats (%s)" % [i + 1, str(g.casino_game_stats("forge"))])
	var bad: Dictionary = g.to_dict()
	bad["ui"]["probe"] = null
	bad["bank"]["saved"] = "x"
	bad["counters"]["cg"]["forge"]["won"] = "x"
	g._reset_state()
	bad = g._migrate(bad)
	var fixed: int = g.tidy_save(bad)
	var t: String = g.fixed_text(fixed, g.tidy_fixed)
	_ok(fixed == 3 and t.contains("ui.probe") and t.contains("bank.saved") and t.contains("counters.cg.forge.won") and t.begins_with("3 damaged values"), "1.11.2: a repair names its fields (%s)" % t)
	_ok(g.fixed_text(1, PackedStringArray(["lf.wins"])) == "1 damaged value put right (lf.wins)", "1.11.2: one value reads in the singular")
	g.load_game()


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
	g.casino["night"] = 3   # no Casino night due: its once-a-second tick could land between the two copies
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
	var now := int(Time.get_unix_time_from_system())   # (the copies go by the real clock)
	var day := 86400
	var today := now - now % day
	var noon := today - day / 2   # yesterday's: just after midnight "5 s over a day ago" is another day
	for t in [maxi(now - 60, today), maxi(now - 120, today), maxi(now - 180, today), noon, noon - 45, noon - day, noon - 2 * day, noon - 8 * day]:
		g._ring_day_at = 0.0
		DirAccess.copy_absolute(ProjectSettings.globalize_path("user://save.json"), ProjectSettings.globalize_path("user://backups/save-%d.json" % t))
	g._ring_prune()
	var left := (g.ring_files() as Array).map(func(f): return int(f["at"]))
	_ok(left.size() <= 6 and not left.has(noon - 8 * day) and not left.has(noon - 45) and left.has(noon), "1.8: the copies stay few (%d kept)" % left.size())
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


# ---- 1.8 play test fixes (pt3 B, C, D, G; pt4; pt6) ---------------------------

func _reopen() -> void:
	## Close Sol and open it again (same slot).
	g._reset_memory()
	g.load_held()
	g.advance(1.0)   # a frame: the game sees the clock
	g.save_game()


func _twins() -> void:
	## pt3 B: one game never lives in two slots, deleted ones included.
	_fresh_device()
	_rich()
	var a_start: float = g.started_at
	var code: String = g.backup_code()
	g.switch_slot(2)
	_ok(g.delete_slot(1) and g.can_undelete(1), "pt3 B: game 1 deleted (it can come back)")
	_ok(not g.restore_code(code) and g.restore_error.contains("deleted Game 1") and g.biz.is_empty(),
		"pt3 B: a deleted game's code can't be restored into another slot (%s)" % g.restore_error)
	# A twin made with the guard off (a copied file, an older build): it never
	# comes back, and never opens.
	g.restore_guard = false
	_ok(g.restore_code(code) and is_equal_approx(g.started_at, a_start), "pt3 B: (test) a twin made with the guard off")
	g.restore_guard = true
	_ok(not g.undelete_slot(1) and g.can_undelete(1), "pt3 B: the deleted copy can't come back while the same game is open in game 2")
	g.switch_slot(3)
	_ok(not g.undelete_slot(1), "pt3 B: nor while it is in a slot that isn't open")
	# A new game in game 1's place: the deleted one can't come back now (so it
	# is no one's twin any more).
	_ok(g.switch_slot(1) == "" and not g.can_undelete(1) and g.game_in_other_slot(a_start) == 2,
		"pt3 B: with a new game in its place, the deleted one can't come back and no longer counts")
	# Two slots holding one game (made with the guard off): neither opens from the other.
	g.restore_guard = false
	g.restore_code(code)
	g.restore_guard = true
	g.save_game()
	var why: String = g.switch_slot(2)
	_ok(why.contains("also in Game 1") and g.slot == 1, "pt3 B: a slot holding the same game as another isn't opened (%s)" % why)
	# Deleting one of the two: the other opens, and the deleted one can't come back.
	_ok(g.delete_slot(2) and g.switch_slot(3) == "" and g.switch_slot(1) == "" and not g.undelete_slot(2), "pt3 B: with one of the two deleted, the other opens; the deleted one stays deleted")
	# Two games started a moment apart are two games.
	_ok(not g._same_start(a_start, a_start + 0.5) and g._same_start(a_start, float(JSON.parse_string(JSON.stringify({"s": a_start}))["s"])),
		"pt3 B: a game's start time is exact enough to tell games apart (and survives JSON)")


# ---- r6: an older copy made here can be gone back to -------------------------

const HOUR := 3600.0


func _keep(name: String) -> String:
	## This game now, as a copy file of its own (the ring prunes its own).
	g._last_sig = 0   # hours pass here in milliseconds: never the same save twice
	g.save_game()
	var p := "user://kept-%s.json" % name
	DirAccess.copy_absolute(ProjectSettings.globalize_path("user://save.json"), ProjectSettings.globalize_path(p))
	return p


func _later(hours: float) -> void:
	g.test_clock_s += hours * HOUR
	g.cash += 1.0
	g.save_game()


func _game_for_copies() -> void:
	g.test_clock_s = 0.0
	_fresh_device()
	_rich()
	g._pc_grant(["stocks", "wallet", "miner", "speed", "camera", "editor", "tube", "mail", "pip", "landfall"])
	for nd in RebirthTree.nodes():
		g.rebirth["nodes"][String(nd["id"])] = true   # the casino open
	g._rb_cache = {}
	g.casino["wheel_day"] = -1
	g.started_at -= 5000.0 + float(Time.get_ticks_msec() % 100000)   # a game of its own to the guard
	g.save_game()
	# r8: it is 09:00 here whenever the test runs: from 21:50 the day ended between
	# Landfall's win and its x2, and two checks failed for the clock's sake.
	var utc_min := int(fposmod(g.now(), 86400.0) / 60.0)
	g._tz_bias_min = posmod(9 * 60 - utc_min + 720, 1440) - 720


func _rebirth_round() -> Dictionary:
	## One rebirth and everything that can be collected around it: points, the
	## plan's first go, two steps of the new plan, blueprints, an event day's
	## prize and waiting rewards. Returns the totals.
	g.recalc()
	var pts: int = g.do_rebirth()
	var plan := int(g.twist_offer()[1])
	for i in g.twist_offer():
		if String(Data.RUN_TWISTS[i]["id"]) == "builder":
			plan = i
	var picked: bool = g.pick_twist(plan)
	g.plan_tick()
	var def: Array = Data.PLAN_STEPS.get(String(g.run_twist()["id"]), [])
	if not def.is_empty():
		g.counters["plan_b"] = -1.0e9   # two steps met
		g.plan_tick()
		g.plan_tick()
	g.counters["days_played"] = 5.0
	g.week_tick()
	for i in 3:
		g.counters["w1_b%d" % i] = -1.0e9
	g.week_tick()
	g.week_tick()   # and never twice
	var paid: float = g.claim_all()
	g.save_game()
	return {"pts": pts, "earned": int(g.rebirth["earned"]), "count": g.rebirths(), "free": g.rbp_free(), "plans": JSON.stringify(g.rebirth.get("plans", {})),
		"bp": JSON.stringify(g.rebirth.get("bp", {})), "steps": int(g.counters.get("plan_n", 0.0)), "won": float(g.counters.get("w1_won_0", 0.0)),
		"paid": paid, "cash": g.cash, "picked": picked}


func _undo_gains_nothing() -> void:
	## r8 (the parent session's probe): rebirth, collect, go back to before it and
	## do it all again, twice: never more than the player who did it once.
	_game_for_copies()
	g.rebirth["count"] = 3
	g.rebirth["earned"] = 5000
	g.counters.erase("reb_min")
	for i in Data.RUN_TWISTS.size():
		if String(Data.RUN_TWISTS[i]["id"]) == "deep":
			g.counters["run_twist"] = float(i)
	g.recalc()
	g.cash = g.rebirth_at() * 3.0
	g._check_achievements()   # the medals of this made-up game, as loading a copy counts them
	g.claim_all()
	g.recalc()
	var path := _keep("undo")
	var once := _rebirth_round()
	_ok(int(once["pts"]) > 0 and bool(once["picked"]) and int(once["steps"]) == 2 and float(once["won"]) == 1.0 and float(once["paid"]) > 0.0 and String(once["plans"]).contains("deep"),
		"r8 undo: (setup) points, a plan's first go, steps and an event prize (%s)" % str(once))
	for go in 2:
		_ok(g.restore_copy(path), "r8 undo: (setup) back to before the rebirth (%s)" % g.restore_error)
		var again := _rebirth_round()
		var more: Array = []
		for k in once.keys():
			var a = once[k]
			var b = again[k]
			if (a is String and a != b) or (a is bool and a != b) or ((a is int or a is float) and float(b) > float(a) + absf(float(a)) * 1e-6):
				more.append("%s: %s, was %s" % [k, str(b), str(a)])
		_ok(more.is_empty(), "r8 undo: going back and doing it again (%d) gains nothing %s" % [go + 1, str(more)])


func _refused(path: String, word: String, what: String) -> void:
	var cash: float = g.cash
	var ok: bool = g.restore_copy(path)
	_ok(not ok and g.restore_error.contains(word) and g.restore_error.contains("can't go back past it") and is_equal_approx(g.cash, cash),
		"r6 copies: not past %s (%s)" % [what, g.restore_error])


func _usable(path: String) -> bool:
	return g._refusal(JSON.parse_string(FileAccess.get_file_as_string(path)), false, true) == ""


func _a_week() -> void:
	## A normal week, 4 visits a day: the free wheel, suns, a gift, a property,
	## a loan, a Landfall match. Every copy must be usable an hour later, a day
	## later and after a mistaken rebirth; with a bet a day, those since the bet.
	for bets in [false, true]:
		_game_for_copies()
		var paths: Array = []
		var hour := 0
		var day := 0
		var last_bet := -1
		for v in 28:
			paths.append(_keep("week-%d" % v))
			g.test_clock_s += 600.0
			g.catch_sun()
			if v % 4 == 0:
				g.spin_wheel()
				g.add_reward("t:%d" % v, "goal", "Test", 100.0)
				g.claim_all()
			if v == 5:
				g.find_secret("night")
			if v == 9:
				g.cash += g.prop_price(1)
				g.buy_property(1)
			if v == 13:
				g.take_loan(g.loan_limit())
			if v % 4 == 2 and g.lf_start(String(Data.LF_DIFFS[0])) != 0:
				g.test_clock_s += Data.LF_MIN_S + 5.0
				g.lf_finish(String(Data.LF_DIFFS[0]), 1, false, 4)
			if bets and v % 4 == 3:
				g.casino["chips"] = 1.0e6
				g.casino_stake(1.0)
				last_bet = v
			g.test_clock_s += 3000.0
			hour += 1 if _usable(paths[v]) else 0
			day += 1 if v >= 4 and _usable(paths[v - 4]) else 0
			g.test_clock_s += 5.0 * HOUR
			g.save_game()
		if g.lf_start(String(Data.LF_DIFFS[0])) == 0:
			_ok(false, "r7 week: (setup) a match open at the rebirth")
		g.total_earned = maxf(g.total_earned, g.rebirth_at() * 2.0)
		g.cash = g.rebirth_at() * 2.0
		g.recalc()
		g.pay_loan(g.loan_owed())   # (the clock jumps here: no payment was taken on time)
		g._check_achievements()
		g.recalc()
		var worth0: float = g.net_worth()
		var runs0: int = g.rebirths()
		_ok(g.do_rebirth() > 0, "r7 week: (setup) a rebirth")
		g.catch_sun()
		g.spin_wheel()
		g.save_game()
		var after := paths.filter(func(p): return _usable(p)).size()
		print("      week, %s: usable after 1 h %d of 28, after a day %d of 24, after a rebirth %d of 28" % ["a bet a day" if bets else "no bets", hour, day, after])
		_ok(hour == (21 if bets else 28) and day == (0 if bets else 24) and after == (0 if bets else 28), "r7 week: older copies stay usable, %s" % ("until a bet" if bets else "all of them"))
		var pre: Array = (g.older_copies() as Array).filter(func(c): return int(c["runs"]) == runs0 and absf(float(c["worth"]) - worth0) < worth0 * 0.001)
		_ok(not pre.is_empty() and String(pre[0]["why"]) == "", "r7 week: the copy from just before the rebirth can be used (%s)" % str(pre.map(func(c): return c["why"])))
		if bets:
			g.casino["chips"] = 1.0e6
			g.casino["open"] = true
			g.casino_stake(1.0)
			_ok(not pre.is_empty() and not g.restore_copy(String(pre[0]["path"])), "r7 week: but not past a bet made since (%s)" % g.restore_error)
		elif not pre.is_empty():
			_ok(g.restore_copy(String(pre[0]["path"])) and g.rebirths() == runs0 and g.net_worth() <= worth0 * 1.0001, "r7 week: it undoes the rebirth, with no more than it had (%.6f of it) %s" % [g.net_worth() / worth0, g.restore_error])
	g.test_clock_s = 0.0


func _goes_back(path: String, what: String) -> void:
	## Back to the copy, with its money and no more; a code of the same age isn't.
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	var raw := FileAccess.get_file_as_string(path).to_utf8_buffer()
	var code: String = "SOL1:%d:%s" % [raw.size(), Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))]
	_ok(not g.restore_code(code), "r7 copies: a code from before %s is still refused (%s)" % [what, g.restore_error])
	_ok(g.restore_copy(path) and is_equal_approx(g.cash, float(d["cash"])), "r7 copies: goes back past %s (%s)" % [what, g.restore_error])


func _older_copies_here() -> void:
	var page = load("res://scripts/saves_page.gd")
	_game_for_copies()
	g.cash = 2.0e11
	g.buy_asset("share", String(Data.STOCKS[0][0]), 5.0e10)
	g.buy_asset("coin", "BTC", 5.0e10)
	g.test_clock_s += 60.0
	g.keep_copy_now()
	var code: String = g.backup_code()
	var old_cash: float = g.cash
	var old_at: float = g.now()
	var path := _keep("plain")
	_later(3.0)
	g.cash += 5.0e11   # earned since
	g.prices["BTC"] = float(g.prices["BTC"]) * 1.5
	g.save_game()
	var now_cash: float = g.cash
	_ok(not g.restore_code(code) and g.restore_error.contains("Older than this game"), "r6 copies: a pasted code of the same age is still refused (%s)" % g.restore_error)
	var rows: Array = (g.older_copies() as Array).filter(func(c): return absf(float(c["at"]) - old_at) < 5.0)
	_ok(rows.size() == 1 and String(rows[0]["why"]) == "", "r6 copies: the copy from 3 h ago is offered (%s)" % str(rows.map(func(c): return c["why"])))
	var words: String = page.copy_words(rows[0]) if not rows.is_empty() else ""
	var lost: float = g.net_worth() - float(rows[0]["worth_now"])
	_ok(words.contains("You go back 3 h: %s net worth less." % g.money_short(lost)) and words.contains("kept as a copy"), "r6 copies: the confirm says what goes (%s)" % words)
	var says: float = float(rows[0]["worth_now"])
	_ok(g.restore_copy(String(rows[0]["path"])), "r6 copies: an older copy made here goes back (%s)" % g.restore_error)
	_ok(is_equal_approx(g.cash, old_cash), "r6 copies: the game is the copy's (%s)" % g.money(g.cash))
	_ok(absf(g.net_worth() - says) < says * 0.001, "r6 copies: the worth said is the worth got, at today's prices (%s, %s)" % [g.money(says), g.money(g.net_worth())])
	var back: Array = (g.older_copies() as Array).filter(func(c): return is_equal_approx(float(c["cash"]), now_cash))
	_ok(not back.is_empty() and g.restore_copy(String(back[0]["path"])) and is_equal_approx(g.cash, now_cash),
		"r6 copies: the game left behind is a copy, so going back can be undone (%s)" % g.restore_error)
	_ok(g.restore_copy(path), "r6 copies: and back again (%s)" % g.restore_error)

	# r7: the daily wheel, a golden sun and a secret happen in every visit: an
	# older copy may go back past them (a typed code still can't), with
	# today's spin and suns still used.
	_game_for_copies()
	path = _keep("wheel")
	_later(1.0)
	_ok(not g.spin_wheel().is_empty(), "r6 copies: (setup) the wheel spins")
	_goes_back(path, "a wheel spin")
	_ok(not g.wheel_ready() and g.spin_wheel().is_empty(), "r7 copies: and today's spin stays used")
	_game_for_copies()
	path = _keep("sun")
	_later(1.0)
	g.sun_day = g._today()
	g.sun_count = 2
	g.catch_sun()
	_goes_back(path, "a golden sun")
	_ok(g.sun_count == 2 and g.suns_caught_today() == 1, "r7 copies: and today's suns stay caught (%d came, %d caught)" % [g.sun_count, g.suns_caught_today()])
	_game_for_copies()
	path = _keep("secret")
	_later(1.0)
	g._check_achievements()   # its medals, as a load gives them (they lift income)
	g.recalc()
	var s_cash: float = g.cash - 1.0
	_ok(g.find_secret("night"), "r6 copies: (setup) a secret found")
	var s_live: float = g.cash
	_goes_back(path, "a secret's gift")
	_ok(g.find_secret("night"), "r7 copies: the secret can be found again in the copy's game")
	var s_paid: float = g.secret_paid("night")
	_ok(is_equal_approx(g.cash, s_cash + s_paid) and g.cash <= s_live + g.business_per_hour() / 360.0 + 0.01, "r7 copies: and is paid once in all (%.0f, live had %.0f)" % [g.cash, s_live])
	# A property: a set price and a value that only grows with days held, so
	# going back and buying again is never better than staying.
	_game_for_copies()
	g.cash = 1.0e12
	path = _keep("property")
	_ok(g.buy_property(1), "r7 copies: (setup) a property bought")
	g.props["1"]["held"] = 86400.0 * 3.0
	var stay: float = g.cash + g.sell_property_value(1)
	_goes_back(path, "a property")
	_ok(g.buy_property(1) and g.cash + g.sell_property_value(1) <= stay, "r7 copies: buying it again is never better than staying (%.0f, %.0f)" % [g.cash + g.sell_property_value(1), stay])
	_game_for_copies()
	path = _keep("loan")
	_ok(g.take_loan(g.loan_limit()), "r7 copies: (setup) a loan (%s)" % g.loan_block_reason())
	var heat: float = g.loan_heat()
	_goes_back(path, "a loan")
	_ok(g.loan().is_empty() and g.loan_heat() > heat * 0.99, "r7 copies: the loan and its cash go, its dearer next loan stays")
	_a_week()
	_game_for_copies()
	path = _keep("trade")
	_later(1.0)
	g.buy_asset("coin", "BTC", 1.0e9)
	_refused(path, "trade", "a trade")

	# Landfall: a match and its pay; the x2.
	_game_for_copies()
	path = _keep("lf")
	_later(1.0)
	var diff := String(Data.LF_DIFFS[0])
	_ok(g.lf_start(diff) != 0, "r6 copies: (setup) a match starts")
	g.test_clock_s += Data.LF_MIN_S + 5.0
	var mid := _keep("lf-mid")
	g.test_clock_s += 5.0
	_ok(bool(g.lf_finish(diff, 1, false, 4)["ok"]), "r6 copies: (setup) the match is won and paid")
	var lf0 := JSON.stringify(g.lf)
	_goes_back(path, "a Landfall match")
	_ok(JSON.stringify(g.lf) == lf0, "r7 copies: and today's match and its claims stay had")
	_goes_back(mid, "its claim (a copy from mid-match)")
	_ok(g.lf_open().is_empty() and not bool(g.lf_finish(diff, 1, false, 4)["ok"]), "r7 copies: a match already paid can't be paid again")
	_later(0.1)
	path = _keep("x2")
	_later(0.1)
	_ok(g.lf_boost_start(), "r6 copies: (setup) the x2 starts")
	_goes_back(path, "the x2")
	_ok(not g.lf_boost_have(), "r7 copies: and the x2 stays used")
	_game_for_copies()
	g.casino["chips"] = 1.0e6
	path = _keep("bet")
	_later(0.1)
	_ok(g.casino_stake(1.0), "r7 copies: (setup) a bet")
	_refused(path, "bet", "a bet")

	# A video upload: its views are fixed then.
	_game_for_copies()
	_ok(g.record_video(String(Data.VID_TOPICS[0]), 1, 80), "r6 copies: (setup) a video recorded (%s)" % g.record_block_reason())
	var vid := int((g.recordings as Array).back()["id"])
	_ok(g.edit_video(vid), "r6 copies: (setup) editing (%s)" % g.edit_block_reason(vid))
	g._edit_done(g.video_by_id(vid))
	g.test_clock_s += 60.0
	path = _keep("upload")
	_ok(g.restore_copy(path), "r6 copies: a copy made after the recording goes back (%s)" % g.restore_error)
	path = _keep("upload2")
	_later(1.0)
	_ok(g.upload_video(vid, 0, 0), "r6 copies: (setup) uploaded (%s)" % g.upload_block_reason(vid))
	_refused(path, "upload", "an upload")

	# A deal answered since keeps its answer.
	_game_for_copies()
	var id := String(g.biz.keys()[0])
	g.deal = {"kind": "order", "id": id, "value": 1000.0, "title": "Quick deal", "text": "x", "yes": "Pay"}
	path = _keep("deal")
	_later(1.0)
	_ok(g.accept_deal(), "r6 copies: (setup) the deal taken")
	_ok(g.restore_copy(path) and g.deal.is_empty() and g.payouts.is_empty(), "r6 copies: a deal answered since doesn't come back (%s)" % g.restore_error)

	# A rebirth tapped by mistake can be undone: its points go with it, and
	# the question says so.
	_game_for_copies()
	var rb_n0: int = g.rebirths()
	path = _keep("rebirth")
	_later(1.0)
	g.total_earned = maxf(g.total_earned, g.rebirth_at() * 2.0)
	g.cash = g.rebirth_at() * 2.0
	g.recalc()
	var got_pts: int = g.do_rebirth()
	_ok(got_pts > 0, "r6 copies: (setup) a rebirth")
	g.save_game()
	# The row for the kept file, built as older_copies() builds each row.
	var kd = JSON.parse_string(FileAccess.get_file_as_string(path))
	var cp_rb: Dictionary = {}
	if typeof(kd) == TYPE_DICTIONARY:
		cp_rb = {"path": path, "at": float(kd["saved_at"]), "worth_now": g._copy_worth_now(kd), "runs": g._runs(kd),
			"pts": int(float((kd["rebirth"] as Dictionary).get("earned", 0))), "why": g._refusal(kd, false, true, {})}
	var rb_words: String = load("res://scripts/saves_page.gd").copy_words(cp_rb) if not cp_rb.is_empty() else ""
	_ok(not cp_rb.is_empty() and String(cp_rb["why"]) == "" and rb_words.contains("This undoes your rebirth") and rb_words.contains(g.group(got_pts)), "r6 copies: a copy from before a rebirth can go back, and the question says the rebirth and its points go (%s)" % rb_words)
	_ok(g.restore_copy(path) and g.rebirths() == rb_n0, "r6 copies: going back undoes the rebirth (%d rebirths, was %d) %s" % [g.rebirths(), rb_n0, g.restore_error])

	# r7: a rebirth keeps the run before it as an older copy (so a rebirth
	# tapped by mistake can always be undone to the moment before it).
	_game_for_copies()
	_later(1.0)
	g.total_earned = maxf(g.total_earned, g.rebirth_at() * 2.0)
	g.cash = g.rebirth_at() * 2.0
	g.recalc()
	var cash_pre: float = g.cash
	_ok(g.do_rebirth() > 0, "r7 copies: (setup) a rebirth")
	var pre_copy := false
	for c in g.older_copies():
		if int(c.get("runs", 99)) < g.rebirths() and float(c["cash"]) >= cash_pre * 0.99:
			pre_copy = true
	_ok(pre_copy, "r7 copies: a rebirth keeps the run just before it as an older copy")
	# r7: goals done since a copy from an earlier day start again (their money isn't in the copy).
	_game_for_copies()
	g.daily_tasks()
	path = _keep("goal-day")
	g.test_clock_s += 26.0 * HOUR
	g.daily_tasks()
	var t0: Dictionary = (g.daily["tasks"] as Array)[0]
	t0["done"] = true
	t0["progress"] = float(t0["goal"])
	g.save_game()
	_ok(g.restore_copy(path), "r7 copies: (setup) back a day (%s)" % g.restore_error)
	_ok(not bool((g.daily["tasks"] as Array)[0]["done"]), "r7 copies: a goal done since starts again, so it can be done and paid once")
	# r7: an "Earn" goal set in the poor run after a rebirth is sized again for the run you go back to.
	_game_for_copies()
	g.daily_tasks()
	path = _keep("goal-run")
	g.rebirth["count"] = g.rebirths() + 1
	g.test_clock_s += 26.0 * HOUR
	g.daily_tasks()
	# (£900, not £1: a slow machine earned £1 before the check, and the goal was done.)
	(g.daily["tasks"] as Array)[0] = {"id": "earn", "text": "Earn £900", "goal": 900.0, "progress": 0.0, "done": false}
	g.save_game()
	_ok(g.restore_copy(path), "r7 copies: (setup) back over a rebirth (%s)" % g.restore_error)
	var eg: Dictionary = (g.daily["tasks"] as Array)[0]
	_ok(String(eg.get("id", "")) == "earn" and is_equal_approx(float(eg["goal"]), g._earn_goal(Data.EARN_GOAL_DAILY_H, Data.EARN_GOAL_DAILY_MIN)), "r7 copies: an Earn goal from the run after a rebirth is set again for this run (%s)" % str(eg.get("text", "")))
	_undo_gains_nothing()
	# r7: the time since the copy doesn't build a megaproject stage.
	_game_for_copies()
	var mg_id: String = String(Data.MEGAPROJECTS[0]["id"])
	g.mega[mg_id] = {"stage": 0, "until": g.now() + 12.0 * HOUR}
	path = _keep("mega")
	var left0: float = float(g.mega[mg_id]["until"]) - g.now()
	g.test_clock_s += 48.0 * HOUR
	g.save_game()
	_ok(g.restore_copy(path), "r7 copies: (setup) back two days (%s)" % g.restore_error)
	var left1: float = float((g.mega.get(mg_id, {}) as Dictionary).get("until", 0.0)) - g.now()
	_ok(absf(left1 - left0) < 120.0, "r7 copies: a megaproject stage has the time it had in the copy (%d s, was %d s)" % [int(left1), int(left0)])

	# Goals drawn for a new day stay; so do the Bot Trader, the plan and the dividend hour.
	_game_for_copies()
	g.rebirth["count"] = 2
	g.counters["twist_pick"] = 1.0
	g.counters["run_twist"] = 0.0
	g.counters["run_start"] = g.now()
	g.bot["owned"] = true
	g.bot["cash"] = 1000.0
	g.daily_tasks()
	g.weekly_tasks()
	g.div_hour = 1000
	path = _keep("day")
	g.test_clock_s += 40.0 * 24.0 * HOUR
	g.daily_tasks()
	g.weekly_tasks()
	g.monthly_goals()
	g.counters["twist_pick"] = 0.0
	g.counters.erase("twist_pick")
	g.counters["run_twist"] = 1.0
	g.bot["cash"] = 400.0   # the bot lost since
	g.div_hour = 5000
	var books := [g.daily.duplicate(true), g.weekly.duplicate(true), g.monthly.duplicate(true)]
	g.save_game()
	_ok(g.restore_copy(path), "r6 copies: (setup) back 40 days (%s)" % g.restore_error)
	_ok(int(g.daily["day"]) == int(books[0]["day"]) and int(g.weekly["week"]) == int(books[1]["week"]) and int(g.monthly["month"]) == int(books[2]["month"])
		and g._book_sig(g.daily, "day") == g._book_sig(books[0], "day") and g._book_sig(g.weekly, "week") == g._book_sig(books[1], "week"),
		"r6 copies: today's goals aren't drawn again")
	_ok(is_equal_approx(float(g.bot["cash"]), 400.0), "r6 copies: the Bot Trader's loss since isn't undone (%s)" % str(g.bot["cash"]))
	_ok(int(g.counters.get("run_twist", 0.0)) == 1 and float(g.counters.get("twist_pick", 0.0)) <= 0.0, "r6 copies: the run's plan isn't chosen again")
	_ok(g.div_hour >= 5000, "r6 copies: the dividend hours since aren't paid again (%d)" % g.div_hour)
	g.test_clock_s = 0.0
	_fresh_device()


func _older_copies_page() -> void:
	## A refused copy is greyed and says why on its row.
	_game_for_copies()
	g.keep_copy_now()
	g.test_clock_s += HOUR
	g.total_earned = maxf(g.total_earned, g.rebirth_at() * 2.0)
	g.cash = g.rebirth_at() * 2.0
	g.recalc()
	g.casino["wheel_day"] = -1
	g.casino["chips"] = 1.0e6
	_ok(g.casino_stake(1.0), "r6 copies: (setup) a bet after the copy, for the page")   # it can't be gone back past
	g.save_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var sp = load("res://scripts/saves_page.gd").new()
	main.push(sp, true)
	for k in 3:
		await process_frame
	_ok((sp.find_children("*", "Label", true, false) as Array).any(func(l): return (l as Label).text.contains("None can undo a bet")), "the older copies note is a whole sentence")
	# The newest rows are the game since the rebirth: find the one from before.
	var r = null
	for i in (g.older_copies() as Array).size():
		var row = sp.find_child("Copy%d" % i, true, false)
		if row != null and row.sub_l.text.contains("Before a bet"):
			r = row
	_ok(r != null and r.sub_l.text.contains("can't go back past it") and r.title_l.get_theme_color("font_color") == UI.sub(),
		"r6 copies: a refused row is greyed with its reason (%s)" % (r.sub_l.text if r != null else "no row"))
	if r != null:
		await process_frame
		await process_frame
		var text_h: float = r.title_l.get_combined_minimum_size().y + r.sub_l.get_combined_minimum_size().y
		_ok(r.size.y >= text_h + 20.0, "r7 copies: a refused row keeps room above and below its text (%.0f for %.0f)" % [r.size.y, text_h])
	main.queue_free()
	await process_frame
	g.test_clock_s = 0.0
	# A computer: the hour jumped with the game on screen reads as time away.
	g._desk_away_at = 0.0
	g._desk_seen_at = -1.0
	g._desk_press_at = -1.0
	g._desk_input_at = -1.0
	_fresh_device()


func _clock_guard() -> void:
	## pt3 C, D, G: the restore guard on a clock that moves.
	_fresh_device()
	_rich()
	var day := 86400.0
	# D: a code, the clock set back an hour, a bet: the code is older than the bet.
	var code: String = g.backup_code()
	g.test_clock_s = -3600.0
	g.advance(1.0)
	g._guard_strict()   # what a casino stake does
	_ok(not g.restore_code(code) and g.restore_error.contains("bet"), "pt3 D: a clock set back can't make a bet look older than the code (%s)" % g.restore_error)
	# The same through an older copy (a save file).
	g.test_clock_s = 0.0
	_fresh_device()
	_rich()
	g.save_game()
	var copy := "user://backups/save-%d.json" % int(Time.get_unix_time_from_system() - 5.0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://backups"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("user://save.json"), ProjectSettings.globalize_path(copy))
	g.test_clock_s = -3600.0
	g.advance(1.0)
	g._guard_trade()
	_ok(not g.restore_copy(copy) and g.restore_error.contains("trade"), "pt3 D: nor older than a trade, for an older copy (%s)" % g.restore_error)
	# While the clock is behind: a code from before a bet is refused, one from after it isn't.
	var before: String = g.backup_code()
	g._guard_strict()
	var after: String = g.backup_code()
	_ok(not g.restore_code(before), "pt3 D: with the clock behind, a code from before a bet is refused")
	_ok(g.restore_code(after), "pt3 G: and one made after it works (%s)" % g.restore_error)
	g.test_clock_s = 0.0
	# Far ahead (past the week the clock is trusted for), a code, then back:
	# the pull-back of the clock doesn't let that code past a bet.
	_fresh_device()
	_rich()
	g.test_clock_s = 10.0 * day
	_reopen()
	var far: String = g.backup_code()
	g.test_clock_s = 0.0
	g.advance(1.0)
	g._guard_strict()
	_ok(not g.restore_code(far), "pt3 D: a code made with the clock 10 days ahead is still older than a later bet")
	# G: after a visit with the clock ahead, this game's own new codes work.
	_fresh_device()
	_rich()
	g.started_at -= 1000.0   # the guard knows a game by its start second: not the same one as the new games below
	g.save_game()
	g.test_clock_s = 2.0 * day
	_reopen()
	g.test_clock_s = 0.0
	_reopen()
	g.advance(1.0)
	var mine: String = g.backup_code()
	g.cash = 5.0
	_ok(g.restore_code(mine) and g.cash > 1.0e6, "pt3 G: after a visit with the clock ahead, a code made since isn't 'older than this game' (%s)" % g.restore_error)
	# While the clock is still behind, the guard's time runs on with play:
	# a code from two hours of play ago is older than this game.
	var behind: String = g.backup_code()
	g._gc_up -= 7200.0   # two hours played since (the clock still behind)
	g.cash += 1.0
	g.save_game()
	_ok(g.clock_behind_s() > 0.0 and not g.restore_code(behind) and g.restore_error.contains("Older than this game"),
		"pt3 G: with the clock behind, a code from two hours of play ago is still refused (%s)" % g.restore_error)
	# C: moving the game to a fresh slot keeps its clock record (else the away cap pays again).
	g.test_clock_s = 2.0 * day
	_reopen()
	var seen := float(g.counters.get("clock_seen", 0.0))
	var moved: String = g.backup_code()
	g.test_clock_s = 0.0
	g.switch_slot(2)
	g.delete_slot(1)
	g.switch_slot(3)
	g.switch_slot(1)   # a new game in game 1's place: the deleted copy is gone
	g.switch_slot(2)
	_ok(g.restore_code(moved), "pt3 C: (setup) the game moved to game 2 with its code (%s)" % g.restore_error)
	_ok(float(g.counters.get("clock_seen", 0.0)) >= seen - 60.0 and g.clock_behind_s() > day,
		"pt3 C: the moved game keeps its clock record (behind %d s)" % int(g.clock_behind_s()))
	var c0: float = g.cash
	g.test_clock_s = 2.0 * day
	_reopen()
	_ok(g.cash - c0 < g.away_rate() * 0.1, "pt3 C: so the clock set ahead again pays no second away cap (+%s)" % g.money(g.cash - c0))
	g.test_clock_s = 0.0
	# And the same after Settings > Reset.
	_fresh_device()
	_rich()
	g.started_at -= 1000.0
	g.save_game()
	g.test_clock_s = 2.0 * day
	_reopen()
	var rs: String = g.backup_code()
	g.test_clock_s = 0.0
	g.reset_game()
	_ok(g.restore_code(rs) and g.clock_behind_s() > day, "pt3 C: restored after a reset, the game keeps its clock record too (%s)" % g.restore_error)
	g.test_clock_s = 0.0


func _r6_cloud_and_stake() -> void:
	## r6: the cloud's newer game (another device's play) comes back though
	## its clock is older than this device's last save; a plain older code
	## still doesn't. And a coin lock can't be undone by an older code.
	_fresh_device()
	_rich()
	g.test_clock_s = 0.0
	var code: String = g.backup_code()
	g.test_clock_s = 3600.0
	g.save_game()
	_ok(not g.restore_code(code), "r6: a plain code older than this game's last save is still refused (%s)" % g.restore_error)
	_ok(g.restore_code(code, true), "r6: the cloud's newer game comes back though its clock is older (%s)" % g.restore_error)
	# r6: a restore keeps this device's settings (text size, sound, motion, numbers).
	g.ui["text_size"] = 1.3
	g.ui["vol"] = 0.0
	g.reduce_motion = true
	g.sci = true
	g.ui["sci"] = true
	g.save_game()
	_ok(g.restore_code(code, true) and is_equal_approx(float(g.ui.get("text_size", 1.0)), 1.3) and float(g.ui.get("vol", 1.0)) == 0.0 and g.reduce_motion and g.sci, "r6: a restore keeps this device's text size, sound, motion and numbers (%s)" % g.restore_error)
	g.ui["text_size"] = 1.0
	g.ui.erase("vol")
	g.reduce_motion = false
	g.sci = false
	g.ui["sci"] = false
	g.test_clock_s = 4000.0
	g.buy_asset("coin", "BTC", 1.0e9)
	g.test_clock_s = 4050.0   # after the buy's own mark, so only the lock can refuse
	g.save_game()
	var code2: String = g.backup_code()
	g.test_clock_s = 4100.0
	_ok(g.stake("BTC", 1.0), "r6: coins are locked")
	_ok(not g.restore_code(code2) and not g.restore_code(code2, true), "r6: a code from before the lock can't undo it (%s)" % g.restore_error)
	g.test_clock_s = 0.0
	_fresh_device()


func _bad_slots() -> void:
	## pt4: damaged and old saves.
	_fresh_device()
	_rich()
	var a_cash: float = g.cash
	g._guard_strict()   # a bet in game 1: its mark must outlive the refused switch
	# A slot that can't be read at all is held, never started over.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://slots/3"))
	_put("user://slots/3/save.json", "{\"version\": 35, \"cash\"")
	var s3: Dictionary = g.slot_summary(3)
	_ok(bool(s3.get("damaged", false)) and load("res://scripts/saves_page.gd").slot_words(s3).contains("Damaged"), "pt4: an unopened damaged game says so on Saves")
	var why: String = g.switch_slot(3)
	_ok(why != "" and g.slot == 1 and is_equal_approx(g.cash, a_cash) and FileAccess.get_file_as_string("user://slots/3/save.json") == "{\"version\": 35, \"cash\"",
		"pt4: a game that can't be read isn't opened or saved over (%s)" % why)
	var gk := str(int(g.started_at))
	var gd = JSON.parse_string(FileAccess.get_file_as_string("user://restore_guard.json"))
	_ok(typeof(gd) == TYPE_DICTIONARY and (gd as Dictionary).has(gk + "!"), "pt4: and the device's restore guard stays (game 1's bet mark)")
	# With a good older copy, it opens from that copy and says so.
	var other: Dictionary = JSON.parse_string(g.save_json())
	other["started_at"] = float(other["started_at"]) - 1000.0
	other["cash"] = 4321.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://slots/3/backups"))
	_put("user://slots/3/backups/save-%d.json" % int(Time.get_unix_time_from_system() - 100.0), JSON.stringify(other))
	_ok(g.switch_slot(3) == "" and g.slot == 3 and g.cash >= 4320.99 and g.cash <= 4321.0 + g.business_per_hour() / 6.0 + 1.0 and g.load_notice.contains("copy"),   # a loaded machine: a few seconds' income on top
		"pt4: a damaged game opens from its older copy, with a notice (%s)" % g.load_notice)
	g.switch_slot(1)
	g._wipe_dir("user://slots/3/")
	# A copy kept before an update is the last fallback, and is listed.
	_fresh_device()
	_rich()
	var v34: Dictionary = JSON.parse_string(g.save_json())
	v34["version"] = 34
	v34["cash"] = 9876.0
	(v34 as Dictionary).erase("bot")
	_put("user://save.v34.json", JSON.stringify(v34))
	_ok((g.older_copies() as Array).any(func(c): return String(c["path"]).ends_with("save.v34.json")), "pt4: Saves lists the copy kept before an update")
	_put("user://save.json", "broken")
	_put("user://save.json.bak", "broken")
	g._wipe_dir("user://backups/")
	g._reset_memory()
	g.load_held()
	_ok(g.cash >= 9875.99 and g.cash <= 9876.0 + g.business_per_hour() / 360.0 + 0.01 and g.biz.size() == 3 and g.load_notice.contains("copy"),
		"pt4: with main, .bak and copies broken, the copy kept before an update loads (%s)" % g.load_notice)
	# A save with no version number goes by its fields, not as v1.
	var nov: Dictionary = JSON.parse_string(g.save_json())
	nov.erase("version")
	# (v46 adds no field of its own when no loan runs; its step is safe to run again, so v45 is fine.)
	_ok(g.save_version_of(nov) >= 45, "pt4: a save with no version number is read by its fields (v%d)" % g.save_version_of(nov))
	# Cash: a real minus (loan payments) stays; a damaged one is put right.
	_fresh_device()
	_rich()
	g.cash = -1000.0
	g.save_game()
	_reopen()
	_ok(g.cash < -900.0 and g.load_notice == "", "pt4: a real minus loads as it is (%s)" % g.money(g.cash))
	var neg: Dictionary = JSON.parse_string(g.save_json())
	neg["cash"] = -5.0e30
	_put("user://save.json", JSON.stringify(neg))
	g._reset_memory()
	g.load_held()
	_ok(g.cash >= 0.0 and g.cash < 1.0e6 and g.load_notice.contains("Cash put right") and not g.save_blocked, "pt4: a minus no loan could make is put right, with a notice (%s)" % g.load_notice)
	# The Saves page's worth is the worth when saved, not the Stats chart's last point.
	g.switch_slot(2)
	g.cash = 3.0e9
	g.save_game()
	var w: float = g.net_worth()
	g.switch_slot(1)
	_ok(absf(float(g.slot_summary(2)["worth"]) - w) < w * 0.001, "pt4: Saves shows a game's worth as saved (%s, saved %s)" % [g.money(float(g.slot_summary(2)["worth"])), g.money(w)])
	# Older copies: one row a minute.
	g._wipe_dir("user://backups/")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://backups"))
	var t := int(Time.get_unix_time_from_system()) - 7200
	t -= t % 60
	for k in [5, 20]:
		var cp: Dictionary = JSON.parse_string(g.save_json())
		cp["saved_at"] = float(t + k)
		_put("user://backups/save-%d.json" % (t + k), JSON.stringify(cp))
	var mins := (g.older_copies() as Array).filter(func(c): return int(float(c["at"]) / 60.0) == t / 60)
	_ok(mins.size() == 1, "pt4: two copies from one minute show as one row (%d)" % mins.size())
	# No engine error when the copies folder isn't there yet.
	g._wipe_dir("user://backups/")
	var e0 := _dir_errors()
	var none: Array = g.ring_files()
	var e1 := _dir_errors()
	_ok(none.is_empty() and e1 == e0, "pt4: no copies folder yet: no engine error (%d)" % (e1 - e0))


func _file_cancel() -> void:
	## pt6: loading a backup file and pressing Cancel changes nothing.
	if not g.desktop:
		return
	_fresh_device()
	_rich()
	var dir := ProjectSettings.globalize_path("user://Samdocs")
	DirAccess.make_dir_recursive_absolute(dir)
	var old_file := dir.path_join("Sol backup old.txt")
	var new_file := dir.path_join("Sol backup new.txt")
	var sp = load("res://scripts/settings_page.gd")
	sp.save_backup_to(old_file)
	sp.save_backup_to(new_file)   # (its save brings the old file up to date once more, then this one is kept)
	var old_text := FileAccess.get_file_as_string(old_file)
	var main = load("res://scenes/main.tscn").instantiate()
	main.quit_fn = func(): pass
	root.add_child(main)
	for i in 4:
		await process_frame
	main.show_page(main.SEC_SETTINGS)
	await create_timer(0.6).timeout
	var page = main._pages[main.SEC_SETTINGS]
	page.load_backup_from(old_file)
	await process_frame
	_ok(String(g.auto_backup()["path"]) == new_file, "pt6: reading a backup file doesn't re-point the file kept up to date before Restore")
	_ok(_press("Cancel"), "pt6: (setup) Cancel pressed")
	await create_timer(0.5).timeout
	g.auto_backup_now("quit")
	_ok(String(g.auto_backup()["path"]) == new_file and FileAccess.get_file_as_string(old_file) == old_text, "pt6: after Cancel, quitting leaves the old backup file alone (%s, same %s)" % [String(g.auto_backup()["path"]).get_file(), str(FileAccess.get_file_as_string(old_file) == old_text)])
	g.restore_guard = false
	page.load_backup_from(old_file)
	await process_frame
	var pressed := _press("Restore")
	await create_timer(0.5).timeout
	_ok(pressed and String(g.auto_backup()["path"]) == old_file, "pt6: after Restore, that file is the one kept up to date (%s %s %s)" % [str(pressed), String(g.auto_backup()["path"]).get_file(), g.restore_error])
	g.restore_guard = true
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(old_file)
	DirAccess.remove_absolute(new_file)
	DirAccess.remove_absolute(dir)


func _dir_errors() -> int:
	## Engine errors about a folder that can't be opened, so far.
	var gl := root.get_node("GameLog")
	gl.poll_engine_log()
	var n := 0
	for e in gl.engine_errors():
		if String(e["msg"]).contains("open directory"):
			n += int(e["n"])
	return n


func _press(text: String) -> bool:
	## Presses the button with this text on the top pop-up.
	var stack: Array = root.get_node("Kit")._stack
	if stack.is_empty():
		return false
	for b in (stack.back()["root"] as Node).find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			(b as Button).pressed.emit()
			return true
	return false


func _old_saves() -> void:
	## D4: real saves written by old versions of the game, one per version
	## (tests/fixtures/saves/save_vNN.json, made by running that version).
	## Each must load today with nothing lost, and survive a second round.
	var files: Array = []
	for f in DirAccess.get_files_at("res://tests/fixtures/saves/"):
		if f.begins_with("save_v") and f.ends_with(".json"):
			files.append(f)
	files.sort_custom(func(a, b): return int(String(a).get_slice("_v", 1)) < int(String(b).get_slice("_v", 1)))
	_ok(files.size() >= 10, "old saves: %d fixture files found" % files.size())
	for f in files:
		var ver := int(String(f).get_slice("_v", 1))
		var fd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/" + String(f)))
		var tag := "old v%d save" % ver
		_ok(int(fd.get("version", -1)) == ver, "%s: the file says version %d" % [tag, ver])
		_fresh_device()
		fd["saved_at"] = g.now()   # no time away, so values can be compared
		_put(g.SAVE_PATH, JSON.stringify(fd))
		g.load_game()
		var biz_keys: Array = (fd["biz"] as Dictionary).keys()
		biz_keys.sort()
		var have: Array = g.biz.keys()
		have.sort()
		var cash0 := float(fd["cash"])
		var nprops: int = (fd["props"] as Dictionary).size()
		_ok(g.load_notice == "" and have == biz_keys and not biz_keys.is_empty(), "%s: loads with its %d companies and no notice (%s)" % [tag, biz_keys.size(), g.load_notice])
		_ok(absf(g.cash - cash0) <= cash0 * 0.01, "%s: keeps its cash (%.0f vs %.0f)" % [tag, g.cash, cash0])
		_ok(g.props_owned() == nprops and nprops > 0, "%s: keeps its %d properties" % [tag, nprops])
		_ok(float(g.counters.get("clock_wait", 0.0)) == 0.0 and float(g.counters.get("clock_wait_day", 0.0)) == 0.0 and g._clock_pull_ok(), "%s: no days waited for the clock" % tag)
		_ok(int(g.to_dict()["version"]) == g.SAVE_VERSION, "%s: becomes version %d" % [tag, g.SAVE_VERSION])
		var d2: Dictionary = g.to_dict()
		var cash1: float = g.cash
		_fresh_device()
		d2["saved_at"] = g.now()
		_put(g.SAVE_PATH, JSON.stringify(d2))
		g.load_game()
		var have2: Array = g.biz.keys()
		have2.sort()
		_ok(have2 == biz_keys and absf(g.cash - cash1) <= maxf(1.0, cash1 * 0.001) and g.props_owned() == nprops, "%s: saved and loaded again, the same companies, cash and properties" % tag)
		var main = load("res://scenes/main.tscn").instantiate()
		main.quit_fn = func(): pass
		root.add_child(main)
		for i in 3:
			await process_frame
		for ti in 5:
			main.show_page(ti)
			await process_frame
		_ok(is_instance_valid(main) and g.biz.size() == biz_keys.size(), "%s: every tab opens" % tag)
		var cas_ok := false
		if ver >= 38:
			# The casino on an old save: its lobby, a slot and a table open, a
			# bet and a pay-out land, and a save and load repairs nothing.
			g.grant_node("u_casino")
			g.grant_node("u_tables")
			g.casino["chips"] = 1.0e6
			# The lobby picks each game (as on a phone; on a computer main.push
			# would swap it for the Casino section, so it is held here).
			var cp: Control = load("res://scripts/casino_page.gd").new()
			root.add_child(cp)
			cp.push_page.connect(main.push)
			await create_timer(0.6).timeout
			var rk_ok: bool = is_finite(g.rake_total()) and g.rake_total() >= 0.0 and g.casino_days(7).size() == 7
			for gid in ["classic", "roulette"]:
				cp._open_game(gid, "res://scripts/%s.gd" % ("slots_page" if gid == "classic" else "roulette_page"), "classic" if gid == "classic" else "")
				await create_timer(0.6).timeout
				var bet: float = g.casino_ref_bet()
				rk_ok = rk_ok and g.casino_stake(bet) and g.casino_pay(bet * 2.0) > 0.0
				main.pop()
				await create_timer(0.6).timeout
			cas_ok = rk_ok and cp.is_inside_tree()
			cp.queue_free()
		main.queue_free()
		await process_frame
		if ver >= 38:
			g.casino_game = ""
			var cd: Dictionary = g.to_dict()
			_fresh_device()
			cd["saved_at"] = g.now()
			_put(g.SAVE_PATH, JSON.stringify(cd))
			g.load_game()
			_ok(cas_ok and g.load_notice == "" and float(g.casino_game_stats("classic").get("rounds", 0.0)) == 1.0 and g.rake_total() > 0.0, "%s: the casino opens, plays and saves with no repair (%s)" % [tag, g.load_notice])
	_fresh_device()


func _late_saves() -> void:
	## Round 18: a save from each later version whose format really changed
	## (v43 to v57), written by that version's own code after a rebirth and
	## trimmed (no price history, four videos). fixtures/saves/late_vNN.json:
	## {"save", "seen"}, seen being what that version itself showed.
	var files: Array = []
	for f in DirAccess.get_files_at("res://tests/fixtures/saves/"):
		if f.begins_with("late_v") and f.ends_with(".json"):
			files.append(f)
	_ok(files.size() >= 7, "later old saves: %d fixture files found" % files.size())
	for f in files:
		var ver := int(String(f).get_slice("_v", 1))
		var o: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/" + String(f)))
		var fd: Dictionary = o["save"]
		var seen: Dictionary = o["seen"]
		var tag := "old v%d save" % ver
		if ver == 52:
			fd["lf"]["size"] = "large"   # as if picked in Landfall: small is the default map anyway
		_fresh_device()
		_put(g.SAVE_PATH, JSON.stringify(fd))
		g.test_clock_s = 0.0
		g.test_clock_s = float(fd["saved_at"]) - g.now()   # no time away; its loan, locks and gifts keep their dates
		g.load_game()
		_ok(int(fd["version"]) == ver and g.load_notice == "" and int(g.to_dict()["version"]) == g.SAVE_VERSION, "%s: loads with no notice (%s)" % [tag, g.load_notice])
		var near := func(a: float, b: float) -> bool: return absf(a - b) <= maxf(1.0, absf(b) * 0.001)
		_ok(near.call(g.cash, float(seen["cash"])) and near.call(g.chips(), float(seen["chips"])) and near.call(float(g.bank["saved"]), float(fd["bank"]["saved"])), "%s: cash, chips and savings are what it showed" % tag)
		_ok(float(seen["loan_owed"]) > 0.0 and near.call(g.loan_owed(), float(seen["loan_owed"])), "%s: owes the same on its loan (%.0f, was %.0f)" % [tag, g.loan_owed(), float(seen["loan_owed"])])
		var stages := true
		for id in fd["biz"].keys():
			stages = stages and g.biz.has(id) and int(g.biz[id]["stage"]) == int(fd["biz"][id]["stage"])
		_ok(stages and g.biz.size() == fd["biz"].size() and g.props_owned() == fd["props"].size(), "%s: every company keeps its stage, and every property stays" % tag)
		# The tree: nothing owned is lost, and spare points buy at least as
		# much (v50 put points and prices on a smaller scale).
		var spare := float(seen["tree_spare"])
		if ver < 50:
			spare = ceilf(spare * Data.RBP_TREE_X / float(Data.RBP_SCALE) - 1e-9)
		_ok(g.rebirth["nodes"].keys().size() == fd["rebirth"]["nodes"].size() and g.rebirths() == int(fd["rebirth"]["count"]) and (g.rbp_free() == int(spare) if ver < 50 else g.rbp_free() >= int(spare)), "%s: keeps its %d tree nodes and its %d spare points (%d)" % [tag, fd["rebirth"]["nodes"].size(), int(spare), g.rbp_free()])
		var kept := true
		for r in fd["rewards"]:
			kept = kept and g.rewards.any(func(x): return x["key"] == r["key"] and is_equal_approx(float(x["amount"]), float(r["amount"])))
		for a in fd["achieved"].keys():
			kept = kept and g.achieved.has(a) and (fd["rewards"].any(func(x): return x["key"] == "ach:" + String(a)) or not g.rewards.any(func(x): return x["key"] == "ach:" + String(a)))
		_ok(kept and g.days_played() == int(seen["days"]) and int(g.calendar["day"]) == int(fd["calendar"]["day"]) and int(g.calendar["box"]) == int(fd["calendar"]["box"]), "%s: rewards wait at the same amounts, none comes again, days and today's gift stay" % tag)
		var edits := true
		for i in fd["videos"].size():
			var v0: Dictionary = fd["videos"][i]
			if String(v0["state"]) == "editing" and ver < 49:
				edits = edits and near.call(float(g.videos[i]["left"]), float(v0["left"]) * 0.5)
		_ok(edits and g.videos.size() == fd["videos"].size(), "%s: its videos stay, an edit under way takes the new, shorter time" % tag)
		if ver == 52:
			_ok(str(g.lf["map"]) == "archipelago", "%s: Landfall's map size became its map" % tag)
		var c1: float = g.cash
		var n1: float = g.net_worth()
		var p1: int = g.rbp_free()
		g.save_game()
		g.load_game()
		_ok(g.load_notice == "" and near.call(g.cash, c1) and near.call(g.net_worth(), n1) and g.rbp_free() == p1, "%s: saved and opened again, the same money and points" % tag)
	# Another game with as many tree nodes, but dearer ones: its spare points
	# were worked out from the last game's tree (a save slot, an older copy or
	# a backup code), so they could read below zero, or too many to spend.
	var two: Array = []
	for ver in [53, 54]:
		var o2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/late_v%d.json" % ver))
		_fresh_device()
		_put(g.SAVE_PATH, JSON.stringify(o2["save"]))
		g.test_clock_s = 0.0
		g.test_clock_s = float(o2["save"]["saved_at"]) - g.now()
		g.load_game()
		two.append([g.backup_code(), int(o2["seen"]["tree_spare"]), g.rebirth["nodes"].size()])
	_ok(two[0][2] == two[1][2], "tree points: the two games own as many nodes (%d and %d)" % [two[0][2], two[1][2]])
	for i in [0, 1, 0]:
		var back: bool = g.restore_code(String(two[i][0]))
		_ok(back and g.rbp_free() == two[i][1], "tree points: a backup code brings its own spare points, not the last game's (%d, should be %d)" % [g.rbp_free(), two[i][1]])
	g.test_clock_s = 0.0
	_fresh_device()


func _r7_lost_game() -> void:
	## A browser lost a game and began new ones: its copy is never pushed out
	## by theirs, and it can be put back from Older copies.
	_fresh_device()
	_rich()
	g.total_earned = 9.0e6
	g.cash = 777777.0
	var lost: float = g.started_at
	g.keep_copy_now()
	for k in 7:
		g._reset_state()
		g.started_at = lost + 1000.0 * (k + 1)
		g.total_earned = 50.0 + k
		g.cash = 10.0 + k
		g._last_sig = 0
		g.keep_copy_now()
	var hit := {}
	for c in g.older_copies():
		if roundi(float(c["cash"])) == 777777:
			hit = c
	_ok(not hit.is_empty() and g.ring_files().size() <= 6, "r8: a lost game's copy outlives seven new games (%d copies kept)" % g.ring_files().size())
	_ok(not hit.is_empty() and String(hit["why"]) == "" and g.restore_copy(String(hit["path"])) and roundi(g.cash) >= 777777 and int(g.started_at) == int(lost),
		"r8: and it goes back in (%s)" % g.restore_error)


func _r7_copies() -> void:
	## Round 7: an undo copy is always in the list, a game is never lost to a
	## switch that can't save, and another game's code keeps this one first.
	_fresh_device()
	_rich()
	g.cash = 888888.0
	g.keep_copy_now()
	g.cash = 5000.0
	g.keep_copy_now()
	g.keep_copy_now()
	var cash: Array = g.older_copies().map(func(c): return roundi(float(c["cash"])))
	_ok(888888 in cash and 5000 in cash, "r7: two different copies of one minute both show (%s)" % str(cash))
	_ok(cash.count(5000) == 1, "r7: two that read the same are one row (%s)" % str(cash))
	# The run before a rebirth stays however often Sol is opened that day.
	_fresh_device()
	_rich()
	g.cash = 777777.0
	g.keep_copy_now(true)
	g.rebirth["count"] = 1
	for i in 5:
		g.cash = 100.0 + i
		g.keep_copy_now()
	cash = g.older_copies().map(func(c): return roundi(float(c["cash"])))
	_ok(777777 in cash, "r7: the copy from before a rebirth stays (%s)" % str(cash))
	# Copies dated ahead (the clock was wrong) never push out today's.
	_fresh_device()
	_rich()
	g.save_game()
	g.keep_copy_now()
	for f in g.ring_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(String(f["path"])))
	for i in 3:
		DirAccess.copy_absolute(ProjectSettings.globalize_path(g.SAVE_PATH), ProjectSettings.globalize_path(g.ring_dir() + "save-%d.json" % (int(Time.get_unix_time_from_system()) + 86400 * (30 + i))))
	g.keep_copy_now()
	var near: Array = g.ring_files().filter(func(f): return absf(float(f["at"]) - Time.get_unix_time_from_system()) < 60.0)
	_ok(near.size() == 1, "r7: a copy made now stays beside copies dated ahead (%d)" % near.size())
	# A code from another game: this one joins the older copies first.
	_fresh_device()
	_rich()
	g.started_at += 5000.0
	g.cash = 50.0
	var code: String = g.backup_code()
	g.started_at -= 5000.0
	g.cash = 999999.0
	_ok(g.restore_code(code) and absf(g.cash - 50.0) < 40.0, "r7: another game's code restores (%s)" % g.restore_error)
	var mine: Array = g.older_copies().filter(func(c): return roundi(float(c["cash"])) == 999999)
	_ok(mine.size() == 1 and String(mine[0]["why"]) == "" and g.restore_copy(String(mine[0]["path"])) and is_equal_approx(g.cash, 999999.0), "r7: and the game it replaced comes back from Older copies")
	# No room to save: opening another game would lose this one.
	_fresh_device()
	_rich()
	g.cash = 4321.0
	var tmp := ProjectSettings.globalize_path(g.SAVE_TMP)
	DirAccess.make_dir_recursive_absolute(tmp)
	var why: String = g.switch_slot(2)
	_ok(why.contains("Can't save") and g.slot == 1 and is_equal_approx(g.cash, 4321.0), "r7: a game that can't be saved stays open (%s)" % why)
	DirAccess.remove_absolute(tmp)
	why = g.switch_slot(2) + g.switch_slot(1)
	_ok(why == "" and g.slot == 1 and g.cash >= 4321.0, "r7: with room again the switch works and nothing is lost (%s, %.0f)" % [why, g.cash])


func _sol1(d: Dictionary) -> String:
	var raw := JSON.stringify(d).to_utf8_buffer()
	return g.BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))


func _guard_as(dev: Dictionary, clock_s: float) -> void:
	## Another device: its own guard file and clock.
	g._guard = dev
	g.test_clock_s = clock_s
	g._gc_up = -1.0e12
	g._dict_at = 0.0
	g.counters.erase("clock_seen")


func _r10_clocks() -> void:
	## Two devices, one with a clock three days fast (made-up devices a and b).
	g.restore_guard = true
	var fast := 3.0 * 86400.0
	for ahead in ["a", "b"]:   # the fast one: where the game began, or the other
		_fresh_device()
		_rich()
		var clock := {"a": fast if ahead == "a" else 0.0, "b": fast if ahead == "b" else 0.0}
		var a := {}
		var b := {"x": 0.0}   # (not empty: an empty one is read from the file)
		_guard_as({"x": 0.0}, clock["a"])
		g._guard_strict()   # a bet
		OS.delay_msec(30)
		g.cash = 2.0e11
		var out: String = g.backup_code()
		a = g._guard.duplicate(true)
		_guard_as(b, clock["b"])
		_ok(g.restore_code(out), "clocks, %s fast: the game goes to the other device (%s)" % [ahead, g.restore_error])
		g._guard_strict()   # a bet there too
		OS.delay_msec(30)
		g.cash = 3.0e11
		var back: String = g.backup_code()
		_ok(not g.restore_code(out), "clocks, %s fast: the code from before that bet is refused there" % ahead)
		OS.delay_msec(30)
		g._guard_strict()
		_ok(not g.restore_code(back), "clocks, %s fast: and so is one from before the next bet" % ahead)
		b = g._guard.duplicate(true)
		_guard_as(a, clock["a"])
		_ok(g.restore_code(back) and absf(g.cash - 3.0e11) < 1.0e10, "clocks, %s fast: it can be carried back (%s)" % [ahead, g.restore_error])
		g._guard_strict()
		OS.delay_msec(600)   # (real time passes between devices: the bet made there after that code is older than this one)
		g.cash = 4.0e11
		out = g.backup_code()
		_guard_as(b, clock["b"])
		_ok(g.restore_code(out) and absf(g.cash - 4.0e11) < 1.0e10, "clocks, %s fast: and there again (%s)" % [ahead, g.restore_error])
		# Older copies made here keep this device's own time: not all greyed.
		g._guard_strict()
		OS.delay_msec(1100)
		g.save_game()
		g.keep_copy_now()
		_ok(g.older_copies().any(func(c): return String(c["why"]) == ""), "clocks, %s fast: an older copy made after a bet can be used" % ahead)
	# Its days: goals, the gift and the free spin don't wait three days.
	_fresh_device()
	_rich()
	_guard_as({"x": 0.0}, 0.0)
	var today: int = g._today()
	for n in [1, 3]:
		g.daily["day"] = today + n
		g.calendar["day"] = today + n
		g.casino["wheel_day"] = today + n
		g.sun_day = today + n
		g.streak_day = today + n
		var c: String = g.backup_code()
		_ok(g.restore_code(c), "days: a game %d days ahead comes in (%s)" % [n, g.restore_error])
		var want := today + 1 if n == 1 else today
		_ok(int(g.daily["day"]) == want and int(g.calendar["day"]) == want and int(g.casino["wheel_day"]) == want and g.sun_day == want,
			"days: %d ahead, they are %s (%d, %d, %d, %d)" % [n, "left (a time zone)" if n == 1 else "today's, used", int(g.daily["day"]) - today, int(g.calendar["day"]) - today, int(g.casino["wheel_day"]) - today, g.sun_day - today])
	g.casino["wheel_day"] = today + 3
	g.restore_code(g.backup_code())
	_ok(int(g.casino["wheel_day"]) == today + 3, "days: not again at once (no farming)")
	# Nor by the same code again and again: a lock and an order keep their time.
	var sym := String(Data.COINS[0][0])
	g.buy_asset("coin", sym, 1.0e6)
	g.stake(sym, 1.0)
	g.casino["wheel_day"] = today
	g.coins[sym]["stake_until"] = g.now() + 7200.0
	g.payouts = [{"amount": 100.0, "at": g.now() + 1800.0, "id": "x"}]
	var again: String = g.backup_code()
	var ends: float = g.coins[sym]["stake_until"]
	var due: float = g.payouts[0]["at"]
	for i in 4:
		g.restore_code(again)
	_ok(absf(float(g.coins[sym]["stake_until"]) - ends) < 0.1 and g.payouts.size() == 1 and absf(float(g.payouts[0]["at"]) - due) < 0.1, "days: the same code four times shortens no lock or order")
	# Locked for days past its length, on the fast clock: cut to its length once.
	g.counters.erase("clock_pulls")
	g.casino["wheel_day"] = today + 3
	g.coins[sym]["stake_until"] = g.now() + 4.0 * 86400.0
	g.restore_code(g.backup_code())
	_ok(absf(float(g.coins[sym]["stake_until"]) - g.now() - Data.STAKE_LOCK_H * 3600.0) < 5.0, "days: a lock from a fast clock waits its own length")
	g.test_clock_s = 0.0
	g._guard = {}


func _r8_saves() -> void:
	## Round 8.
	g.restore_guard = true
	# A code with one damaged value loads as restored: the check at load must
	# not pick the old game in .bak and still say "Progress restored".
	_fresh_device()
	_rich()
	g.save_game()
	var d: Dictionary = g._code_dict()
	d["cash"] = 123456.0
	var first: String = d["biz"].keys()[0]
	d["biz"][first]["cond"] = "x"
	var ok: bool = g.restore_code(_sol1(d))
	_ok(ok and absf(g.cash - 123456.0) < 1.0, "r8: a restored code with one bad value is the game you get (%s)" % g.money(g.cash))
	# And never with a part of the game being played: the bad value is a new game's.
	_fresh_device()
	_rich()
	g.save_game()
	d = g._code_dict()
	d["cash"] = 123456.0
	d["biz"] = "x"
	ok = g.restore_code(_sol1(d))
	_ok(not ok or (absf(g.cash - 123456.0) < 1.0 and g.biz.is_empty()), "r8: a bad part of a code is never filled in from the game it replaces (%s, %d companies)" % [ok, g.biz.size()])
	# Any restore keeps the game it replaces as an older copy (not only .bak,
	# which the second save after it replaces).
	_fresh_device()
	_rich()
	g.cash = 5.0e11
	var code: String = g.backup_code()
	g.cash = 314159.0
	g.save_game()
	g.restore_code(code)
	for i in 2:
		g.cash += 1000.0
		g._last_sig = 0
		g.save_game()
	_ok(g.older_copies().any(func(cp): return absf(float(cp["cash"]) - 314159.0) < 1.0), "r8: the game a pasted code replaced stays in Older copies")
	# A full disk leaves part copies: they never push the good ones out.
	_fresh_device()
	_rich()
	g.keep_copy_now()
	var good: String = g.ring_files()[0]["path"]
	var t := int(Time.get_unix_time_from_system())
	for k in 3:
		_put(g.ring_dir() + "save-%d.json" % (t + 2 + k), "{\"version\":57,\"cash\":1")
	g._ring_prune()
	_ok(FileAccess.file_exists(good) and g.ring_files().size() == 1, "r8: part-written copies go, the whole one stays (%d)" % g.ring_files().size())
	# Leaving a held (newer) game keeps the other game's Reduce motion.
	_fresh_device()
	_rich()
	_ok(g.switch_slot(2) == "", "r8: a second game")
	g.reduce_motion = true
	g.save_game()
	_put("user://save.json", JSON.stringify({"version": 999, "cash": 1.0}))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json.bak"))
	g._use_slot(1)
	g._reset_memory()
	g.reduce_motion = false   # as at start: nothing of a held game is read
	g.load_held()
	var held: String = g.save_held
	var why: String = g.switch_slot(2)
	_ok(held == "newer" and why == "" and g.reduce_motion, "r8: opening another game from a held one keeps its settings")
	g.reduce_motion = false
	g.save_game()
	_r8_backup_file()


func _r8_backup_file() -> void:
	## The PC's backup file never takes another game over the one it holds.
	if not g.desktop:
		return
	_fresh_device()
	_rich()
	var dir := ProjectSettings.globalize_path("user://Samdocs")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("Sol backup.txt")
	g.set_auto_backup_file(path)
	g.auto_backup_now("test")
	_ok(absf(float(g.auto_backup()["at"]) - Time.get_unix_time_from_system()) < 5.0, "r10 PC: the time of the last backup is right")
	var kept := FileAccess.get_file_as_string(path)
	# The clock was ahead at the last write, then put right: still written.
	g._auto_bk_at = Time.get_unix_time_from_system() + 86400.0
	g.cash = 2.0e11
	g.save_game()
	_ok(FileAccess.get_file_as_string(path) != kept, "r8 PC: a clock put back doesn't stop the backup file")
	kept = FileAccess.get_file_as_string(path)
	# The save is lost (main and copies damaged): the new game leaves the file alone.
	g._wipe_dir("user://backups/")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json.bak"))
	_put("user://save.json", "{\"vers")
	OS.delay_msec(20)
	g._reset_memory()
	g.load_held()
	g.save_game()
	g.auto_backup_now("quit")
	_ok(FileAccess.get_file_as_string(path) == kept, "r8 PC: after a lost save the new game never writes over the backup file")
	_ok(not bool(g.auto_backup()["on"]) and String(g.auto_backup()["note"]).contains("off"), "r8 PC: and Settings says why")
	# Replacing the file fails after the old one went: the new text is the only
	# backup left, so it stays, and Settings names it.
	g.set_auto_backup_on(true)
	var mv: Callable = g._bk_rename
	g._bk_rename = func(_a, _b): return FAILED
	g.auto_backup_now("test")
	g._bk_rename = mv
	_ok(FileAccess.get_file_as_string(path + ".tmp").begins_with("SOL1:") and String(g.auto_backup()["note"]).contains(".tmp"), "r10 PC: a backup that can't take its place is kept beside it (%s)" % g.auto_backup()["note"])
	DirAccess.remove_absolute(path + ".tmp")
	# Turning it on again is the player's choice: this game is written.
	g.set_auto_backup_on(true)
	_ok(FileAccess.get_file_as_string(path) != kept, "r8 PC: switched on again, it writes this game")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
