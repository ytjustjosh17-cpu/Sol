extends Node
## Small, bounded logging system.
## - Keeps the last 400 lines in memory and writes to user://logs/game.log
## - Rotates at 200 KB and keeps one old file, so logs never grow without limit
## - Every minute records speed, memory, node counts and save size to spot leaks
##   (and keeps those numbers, so the report shows how they moved)
## - Reads the engine's own log (user://logs/godot.log) once a second and
##   groups its errors: "x30", with the screen showing when each first came
## - "Report a problem" puts everything useful on the clipboard, under 20 KB,
##   with folder names, emails, links, codes and places taken out
## - Says how long start-up took, and keeps a "last seen alive" time in the
##   running flag (every 5 minutes), so a session that ended unexpectedly
##   says whether it stopped at once or long after (a PC asleep or shut down)

const DIR := "user://logs"
const FILE := "user://logs/game.log"
const OLD := "user://logs/game.old.log"
const FLAG := "user://logs/running.flag"
const ENGINE_LOG := "user://logs/godot.log"
const MAX_BYTES := 200000
const MEMORY_LINES := 400
const PERF_EVERY_S := 60.0
const ALIVE_EVERY_S := 300.0   # the running flag's "last seen alive" time
const REPORT_FORMAT := 2       # the first line's "format=N": bump when the layout changes
const REPORT_MAX := 20000      # bytes (UTF-8): the report is trimmed to fit
const REPORT_LOG_LINES := 200  # game log lines in the report (before collapsing)
const NOTE_MAX := 600          # characters of "What were you doing?"
const ENGINE_GROUPS_MAX := 40  # different engine errors kept (more are only counted)
const ENGINE_READ_MAX := 65536 # bytes of the engine log read at once (a flood skips ahead)
const PERF_KEEP := 240         # minute samples kept (4 hours)
const FPS_SETTLE_S := 20.0     # start-up frames don't count for the worst frame rate

var _lines: Array = []
var _file: FileAccess
var _flush_timer := 0.0
var _perf_timer := 0.0
var _slow_frames := 0
var _start_ms := 0
var _alive_timer := 0.0
var _sec_timer := 0.0
# The engine log: how far it has been read, an error line waiting for its
# "at:" line, and the groups ({kind, msg, at, n, first, screen}) in order.
var _eng_off := 0
var _eng_hold := ""
var _eng_groups := {}
var _eng_order: Array = []
var _eng_other := 0
# Frame rate and the minute samples ({min, fps, nodes, orph, objs, mem}).
var _fps_worst := -1
var _fps_worst_min := 0
var _fps_worst_where := ""
var _perf_hist: Array = []
# What the last load read: the file and the version it was made by.
var _load_file := ""
var _load_from := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_ms = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_open()
	# No phone model in the log: the problem report is shared, so it carries only
	# the version, the Android version and the screen (privacy, 1.3).
	info("app", "Started v%s (%s), screen %s, %d CPU cores, %s" % [
		ProjectSettings.get_setting("application/config/version", "?"), os_text(),
		str(DisplayServer.screen_get_size()), OS.get_processor_count(), ram_text()])
	if FileAccess.file_exists(FLAG):
		warn("app", unexpected_text(_read_alive(), Time.get_unix_time_from_system()))
	_set_flag(true)
	_log_startup()


func _log_startup() -> void:
	## Start-up time: from the engine starting to the first frames drawn
	## (most of it is the engine loading, not the game).
	await get_tree().process_frame
	await get_tree().process_frame
	info("app", "Ready in %d ms" % Time.get_ticks_msec())


static func unexpected_text(last_alive: float, now: float) -> String:
	## What the log says when the last session never closed cleanly.
	var s := "The last session ended unexpectedly (closed by the system or a crash)"
	if last_alive <= 0.0 or now < last_alive:
		return s
	var t := Time.get_datetime_dict_from_unix_time(int(last_alive))
	return s + "; last seen alive %02d-%02d %02d:%02d UTC, %d min before this start" % [
		t["month"], t["day"], t["hour"], t["minute"], int((now - last_alive) / 60.0)]


func _read_alive() -> float:
	var f := FileAccess.open(FLAG, FileAccess.READ)
	if f == null:
		return 0.0
	var v := f.get_as_text().strip_edges()
	f.close()
	return float(v) if v.is_valid_float() else 0.0


func _open() -> void:
	var path := ProjectSettings.globalize_path(FILE)
	if FileAccess.file_exists(FILE):
		var f := FileAccess.open(FILE, FileAccess.READ)
		var big := f != null and f.get_length() > MAX_BYTES
		if f:
			f.close()
		if big:
			_rotate()
	if FileAccess.file_exists(FILE):
		_file = FileAccess.open(FILE, FileAccess.READ_WRITE)
		if _file:
			_file.seek_end()
	else:
		_file = FileAccess.open(FILE, FileAccess.WRITE)
	if _file == null:
		push_warning("Log file unavailable: %s" % path)


func _rotate() -> void:
	if _file:
		_file.close()
		_file = null
	var cur := ProjectSettings.globalize_path(FILE)
	var old := ProjectSettings.globalize_path(OLD)
	if FileAccess.file_exists(OLD):
		DirAccess.remove_absolute(old)
	DirAccess.rename_absolute(cur, old)


func _set_flag(on: bool) -> void:
	if on:
		var f := FileAccess.open(FLAG, FileAccess.WRITE)
		if f:
			f.store_string(str(Time.get_unix_time_from_system()))
			f.close()
	elif FileAccess.file_exists(FLAG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FLAG))


func _write(level: String, area: String, msg: String) -> void:
	var t := Time.get_datetime_dict_from_system()
	var line := "%02d-%02d %02d:%02d:%02d %s %s: %s" % [t["month"], t["day"], t["hour"], t["minute"], t["second"], level, area, scrub_map(scrub_paths(msg))]
	_lines.append(line)
	while _lines.size() > MEMORY_LINES:
		_lines.pop_front()
	if _file:
		_file.store_line(line)
		if _file.get_position() > MAX_BYTES:
			_rotate()
			_open()
	if level == "ERROR":
		push_warning(line)


func info(area: String, msg: String) -> void:
	_write("INFO ", area, msg)


func warn(area: String, msg: String) -> void:
	_write("WARN ", area, msg)


func error(area: String, msg: String) -> void:
	_write("ERROR", area, msg)


func note_load(file: String, made_by: int) -> void:
	## The save being loaded (save.json or its .bak) and the version that
	## wrote it, before it is brought up to date (the report says "migrated").
	_load_file = file
	_load_from = made_by
	info("save", "Reading %s (v%d)" % [file, made_by])


func _process(delta: float) -> void:
	if delta > 0.1:
		_slow_frames += 1
	_flush_timer += delta
	if _flush_timer >= 2.0 and _file:
		_flush_timer = 0.0
		_file.flush()
	_alive_timer += delta
	if _alive_timer >= ALIVE_EVERY_S:
		_alive_timer = 0.0
		if FileAccess.file_exists(FLAG):
			_set_flag(true)   # last seen alive now (one tiny file, rewritten)
	_sec_timer += delta
	if _sec_timer >= 1.0:
		_sec_timer = 0.0
		_fps_tick()
		poll_engine_log(false)
	_perf_timer += delta
	if _perf_timer >= PERF_EVERY_S:
		_perf_timer = 0.0
		info("perf", perf_line())
		_perf_sample()
		if _slow_frames > 30:
			warn("perf", "%d slow frames in the last minute" % _slow_frames)
		_slow_frames = 0


func _up_s() -> float:
	return (Time.get_ticks_msec() - _start_ms) / 1000.0


func _fps_tick() -> void:
	## The session's worst frame rate, and where it was, once the start-up
	## frames are past (and not while the app sits in the background).
	if _up_s() < FPS_SETTLE_S or not get_window().has_focus():
		return   # start-up, or in the background (a PC may slow an unfocused window)
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		return
	var f := int(Engine.get_frames_per_second())
	if f <= 0:
		return
	if _fps_worst < 0 or f < _fps_worst:
		_fps_worst = f
		_fps_worst_min = int(_up_s() / 60.0)
		_fps_worst_where = where()


func _perf_sample() -> void:
	var used := OS.get_static_memory_usage()
	_perf_hist.append({"min": int(_up_s() / 60.0), "fps": int(Engine.get_frames_per_second()),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orph": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objs": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "mem": used})
	while _perf_hist.size() > PERF_KEEP:
		_perf_hist.remove_at(1)   # the first (a minute in, the game built) stays: growth is measured from it


static func os_text() -> String:
	var v := OS.get_version()
	if v == "" and OS.has_method("get_version_alias"):
		v = OS.call("get_version_alias")
	return "%s %s" % [OS.get_name(), v if v != "" else "(version hidden)"]


static func ram_text() -> String:
	var m := OS.get_memory_info()
	var phys := int(m.get("physical", -1))
	var avail := int(m.get("available", -1))
	# Windows reports "available" as memory plus the page file, which can be
	# more than the memory there is: fall back to "free" and never show more
	# free than the total.
	if avail < 0 or (phys > 0 and avail > phys):
		avail = int(m.get("free", -1))
	if avail < 0 or phys <= 0:
		return "RAM unknown"
	return "RAM free %s of %s" % [bytes(mini(avail, phys)), bytes(phys)]


func perf_line() -> String:
	var used := OS.get_static_memory_usage()
	var mem := ("game memory %.1f MB" % (used / 1048576.0)) if used > 0 else ram_text()
	return "fps %d, %s, nodes %d, orphan nodes %d, objects %d, save %s, logs %s" % [
		Engine.get_frames_per_second(),
		mem,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		bytes(file_size("user://save.json")), bytes(logs_size())]


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			info("app", "Paused (sent to background)")
			_set_flag(false)
			if _file:
				_file.flush()
		NOTIFICATION_APPLICATION_RESUMED:
			info("app", "Resumed")
			_set_flag(true)
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_PREDELETE:
			_set_flag(false)
			if _file:
				_file.flush()


# ---- storage -------------------------------------------------------------

static func file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


static func dir_size(path: String) -> int:
	var total := 0
	var d := DirAccess.open(path)
	if d == null:
		return 0
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		var full := path.path_join(name)
		if d.current_is_dir():
			if name != "." and name != "..":
				total += dir_size(full)
		else:
			total += file_size(full)
		name = d.get_next()
	d.list_dir_end()
	return total


func logs_size() -> int:
	return dir_size(DIR)


func storage_used() -> int:
	return dir_size("user://")


static func bytes(n: int) -> String:
	if n < 1024:
		return "%d B" % n
	if n < 1048576:
		return "%.1f KB" % (n / 1024.0)
	return "%.1f MB" % (n / 1048576.0)


# ---- engine errors -------------------------------------------------------

func where() -> String:
	## The screen on show: the page (its kind, never its title) and, with the
	## PC open, its app windows (the focused one first).
	var s := ""
	var g = get_node_or_null("/root/Game")
	if g != null:
		s = String(g._screen)
	var apps: Array = []
	for w in get_tree().root.find_children("Window_*", "Control", true, false):
		var c := w as Control
		if c != null and c.is_visible_in_tree():
			var id := String(c.name).trim_prefix("Window_")
			if "active" in c and bool(c.get("active")):
				apps.push_front(id)
			else:
				apps.append(id)
	if not apps.is_empty():
		s += (", " if s != "" else "") + "app %s" % ", ".join(apps.slice(0, 3))
	return s if s != "" else "?"


# The once-a-second poll opens the log only when its time stamp moved (one
# stat instead of a stat, an open and a read), and anyway every ENGINE_FORCE_S.
const ENGINE_FORCE_S := 10
var _eng_mtime := -1    # the log's time stamp at the last read (-1: no log then)
var _eng_read_s := 0    # when (unix seconds) it was last read


func poll_engine_log(force := true) -> void:
	## Reads what the engine has added to its log since last time. The
	## once-a-second timer passes force = false: a log whose time stamp is
	## the same as at the last read, and older than that read, has nothing
	## new (a write would have moved it). Reports and tests always read.
	var now_s := int(Time.get_unix_time_from_system())
	if not force and _eng_mtime >= 0 and now_s - _eng_read_s < ENGINE_FORCE_S:
		var m := int(FileAccess.get_modified_time(ENGINE_LOG))
		if m == _eng_mtime and m < _eng_read_s:
			return
	if not FileAccess.file_exists(ENGINE_LOG):
		_eng_mtime = -1
		return
	_eng_mtime = int(FileAccess.get_modified_time(ENGINE_LOG))   # before the read: a write during it moves the stamp again
	_eng_read_s = now_s
	var f := FileAccess.open(ENGINE_LOG, FileAccess.READ)
	if f == null:
		return
	var n := f.get_length()
	if n < _eng_off:
		_eng_off = 0   # a new file (rotated)
	if n > _eng_off:
		var from := maxi(_eng_off, n - ENGINE_READ_MAX)
		f.seek(from)
		var buf := f.get_buffer(n - from)
		# Only whole lines: the rest is read next time.
		var last := buf.rfind(10)
		if last >= 0:
			feed_engine(buf.slice(0, last + 1).get_string_from_utf8())
			_eng_off = from + last + 1
	f.close()


func feed_engine(text: String) -> void:
	## Groups engine log lines: an "ERROR:", "SCRIPT ERROR:" or "WARNING:"
	## line, then its "at:" line (which script or engine function).
	for raw in text.split("\n"):
		var line := String(raw).strip_edges(false, true)
		var st := line.strip_edges()
		if st.begins_with("at:"):
			if _eng_hold != "":
				_eng_add(_eng_hold, st.substr(3).strip_edges())
				_eng_hold = ""
			continue
		if _eng_kind(line) != "":
			if _eng_hold != "":
				_eng_add(_eng_hold, "")
			_eng_hold = line


func _eng_flush() -> void:
	if _eng_hold != "":
		_eng_add(_eng_hold, "")
		_eng_hold = ""


static func _eng_kind(line: String) -> String:
	for k in ["SCRIPT ERROR", "USER SCRIPT ERROR", "USER ERROR", "ERROR", "USER WARNING", "WARNING"]:
		if line.begins_with(k + ": "):
			return k
	return ""


static var _own_re: RegEx


static func _eng_at(at: String) -> String:
	## "_draw (res://scripts/pc/pc_miner.gd:120)" -> "pc_miner.gd:120 _draw";
	## an engine function keeps its name only ("canvas_item_add_polygon").
	var fn := at.get_slice(" (", 0).strip_edges()
	var src := at.get_slice(" (", 1).trim_suffix(")") if at.contains(" (") else ""
	if src.begins_with("res://"):
		return "%s %s" % [src.get_file(), fn]
	if fn in ["push_error", "push_warning"]:
		return "from a script"
	return fn


func _eng_add(line: String, at: String) -> void:
	var kind := _eng_kind(line)
	var msg := line.substr(kind.length() + 2).strip_edges()
	if _own_re == null:
		_own_re = RegEx.create_from_string("^\\d\\d-\\d\\d \\d\\d:\\d\\d:\\d\\d (ERROR|WARN |INFO )")
	if _own_re.search(msg) != null:
		return   # our own ERROR lines, sent on by push_warning: already in the game log
	var key := "%s|%s|%s" % [kind, msg, at]   # the raw line: a flood costs no scrubbing
	if _eng_groups.has(key):
		_eng_groups[key]["n"] = int(_eng_groups[key]["n"]) + 1
		return
	if _eng_order.size() >= ENGINE_GROUPS_MAX:
		_eng_other += 1
		return
	var t := Time.get_datetime_dict_from_system()
	_eng_groups[key] = {"kind": kind.trim_prefix("USER "), "msg": scrub(msg).left(240), "at": scrub(_eng_at(at)), "n": 1,
		"first": "%02d:%02d:%02d" % [t["hour"], t["minute"], t["second"]],
		"up": int(_up_s() / 60.0), "screen": where()}
	_eng_order.append(key)


func engine_errors() -> Array:
	## The groups, oldest first: {kind, msg, at, n, first, up, screen}.
	_eng_flush()
	var out: Array = []
	for k in _eng_order:
		out.append(_eng_groups[k])
	return out


func engine_error_lines() -> Array:
	var out: Array = []
	for e in engine_errors():
		var d: Dictionary = e
		out.append("x%d %s %s%s · first %s (min %d) on %s" % [int(d["n"]), String(d["kind"]), String(d["msg"]),
			(" · " + String(d["at"])) if String(d["at"]) != "" else "", String(d["first"]), int(d["up"]), String(d["screen"])])
	if _eng_other > 0:
		out.append("x%d more, of other kinds" % _eng_other)
	return out


# ---- report --------------------------------------------------------------

static func collapse(lines: Array) -> Array:
	## Runs of lines that differ only in their numbers become one line: the
	## first, then "x12, last: ..." (the time and level aside), so a burst of
	## the same message leaves room for the useful ones.
	var out: Array = []
	var re := RegEx.create_from_string("\\d+")
	var i := 0
	while i < lines.size():
		var first := String(lines[i])
		var key := re.sub(_body(first), "#", true)
		var j := i + 1
		while j < lines.size() and re.sub(_body(String(lines[j])), "#", true) == key:
			j += 1
		var n := j - i
		if n == 1:
			out.append(first)
		else:
			var last := String(lines[j - 1])
			out.append("%s  [x%d to %s: %s]" % [first, n, last.substr(6, 8), _body(last).get_slice(": ", 1) if _body(last).contains(": ") else _body(last)])
		i = j
	return out


static func _body(line: String) -> String:
	## A log line without its date and time ("MM-DD HH:MM:SS ").
	return line.substr(15) if line.length() > 15 and line[2] == "-" and line[5] == " " else line


func _build() -> String:
	return "pc" if get_node_or_null("/root/Kit") != null and bool(get_node("/root/Kit").desktop) else "phone"


func _screen_text() -> String:
	var win := get_tree().root.size
	return "Screen %s, window %dx%d, scale %.2f, %d dpi, %d CPU cores" % [
		"%dx%d" % [DisplayServer.screen_get_size().x, DisplayServer.screen_get_size().y], win.x, win.y,
		DisplayServer.screen_get_scale(), DisplayServer.screen_get_dpi(), OS.get_processor_count()]


func _growth_text() -> String:
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orph := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	if _perf_hist.is_empty():
		return "Nodes %d, orphan nodes %d, objects %d" % [nodes, orph, objs]
	var f: Dictionary = _perf_hist[0]
	return "Nodes %d (%+d since min 1), orphan nodes %d (%+d), objects %d (%+d)" % [
		nodes, nodes - int(f["nodes"]), orph, orph - int(f["orph"]), objs, objs - int(f["objs"])]


func _speed_text() -> String:
	var used := OS.get_static_memory_usage()
	var s := "Up %d min · fps %d now" % [int(_up_s() / 60.0), Engine.get_frames_per_second()]
	if _fps_worst >= 0:
		s += ", worst %d (min %d, %s)" % [_fps_worst, _fps_worst_min, _fps_worst_where]
	s += " · " + (("game memory %.1f MB" % (used / 1048576.0)) if used > 0 else "game memory unknown")
	return s + " · " + ram_text()


func _load_text(g) -> String:
	var s := "Save: "
	if _load_file == "":
		s += "none loaded (new game)"
	else:
		s += "loaded %s" % ("the main file" if _load_file == "save.json" else "the backup copy (%s)" % _load_file)
		var now_v := int(g.SAVE_VERSION) if g != null else 0
		s += (", migrated from v%d to v%d" % [_load_from, now_v]) if _load_from < now_v else ", v%d, no migration" % _load_from
	if g != null:
		var sl = g.get("slot")   # save slots (1.8): the number only, never its name
		if sl != null:
			s += " · slot %d" % int(sl)
		var note := String(g.load_notice)
		s += " · notice: %s" % (note if note != "" else "none")
		if bool(g.save_blocked):
			s += " · saving blocked"
	return s


func _pc_text(g) -> String:
	if not bool(g.pc_owned()):
		return "PC: not owned"
	var apps: Array = []
	for a in Data.PC_APPS:
		var id := String(a["id"])
		if not bool(a["builtin"]) and bool(g.app_installed(id)):
			apps.append(id)
	var ch: Dictionary = g.channel
	var live := 0
	for v in g.videos:
		if String((v as Dictionary).get("state", "")) == "live":
			live += 1
	# Counts only: the channel's name and video titles are the player's own words.
	return "PC: owned, apps %s · Channel: %d uploaded (%d live), %s views, %s subscribers, pays %s/h" % [
		", ".join(apps) if not apps.is_empty() else "none", int(ch.get("uploaded", 0)), live,
		g.group(int(float(ch.get("views", 0.0)))), g.group(int(float(ch.get("subs", 0.0)))), g.money(g.video_pay_per_hour())]


func _perf_rows() -> Array:
	## The minute samples, at most 16 rows: the first, the worst frame rate
	## and the latest ones.
	var rows: Array = []
	if _perf_hist.is_empty():
		return rows
	var pick := {0: true}
	var worst := 0
	for i in range(_perf_hist.size()):
		if int(_perf_hist[i]["fps"]) < int(_perf_hist[worst]["fps"]) and int(_perf_hist[i]["min"]) > 0:
			worst = i
	pick[worst] = true
	for i in range(maxi(0, _perf_hist.size() - 14), _perf_hist.size()):
		pick[i] = true
	var keys := pick.keys()
	keys.sort()
	for i in keys:
		var d: Dictionary = _perf_hist[i]
		rows.append("min %d: fps %d, nodes %d, orphans %d, objects %d%s" % [int(d["min"]), int(d["fps"]), int(d["nodes"]), int(d["orph"]), int(d["objs"]),
			(", memory %.1f MB" % (int(d["mem"]) / 1048576.0)) if int(d["mem"]) > 0 else ""])
	return rows


func report(note := "") -> String:
	## The problem report: what we need to find a bug, nothing personal, and
	## at most REPORT_MAX bytes (the oldest log lines go first).
	_eng_flush()
	poll_engine_log()
	_eng_flush()
	var g = get_node_or_null("/root/Game")
	var head: Array = []
	var ver := String(ProjectSettings.get_setting("application/config/version", "?"))
	# One line our tools parse: "=== Sol problem report === " then "key=value; ...".
	head.append("=== Sol problem report === format=%d; version=%s; build=%s; os=%s; save=v%d" % [REPORT_FORMAT, ver, _build(), os_text(), int(g.SAVE_VERSION) if g != null else 0])
	head.append(_screen_text())
	head.append(_speed_text())
	head.append(_growth_text())
	head.append("Storage used %s (save %s, logs %s)" % [bytes(storage_used()), bytes(file_size("user://save.json")), bytes(logs_size())])
	head.append(_load_text(g))
	if g != null:
		head.append("Game: level %d, cash %s, net worth %s, income %s/h, %d companies, %d properties, %.1f%% complete" % [
			g.level, g.money(g.cash), g.money(g.net_worth()), g.money(g.income_per_hour), g.biz.size(), g.props.size(), g.completion() * 100.0])
		head.append(_pc_text(g))
		head.append("Market: %s for %d min, fear and greed %d" % [g.mood_name(), int(g.mood_age_s() / 60.0), int(g.market_mood())])
		head.append_array(String(g.play_summary()).split("\n"))
	head.append("Showing: %s" % where())
	head.append("")
	head.append("--- what the player was doing ---")
	var said := clean_note(note)
	head.append(said if said != "" else "(not filled in)")
	head.append("")
	head.append("--- engine errors (grouped, oldest first) ---")
	var eng := engine_error_lines()
	head.append_array(eng if not eng.is_empty() else ["none"])
	head.append("")
	head.append("--- speed and memory (each minute) ---")
	head.append_array(_perf_rows())
	head.append("")
	head.append("--- game log (newest last, repeats collapsed) ---")
	var body: Array = []
	for l in _lines.slice(maxi(0, _lines.size() - REPORT_LOG_LINES)):
		if not String(l).contains(" perf: fps "):   # those are in the table above
			body.append(l)
	body = collapse(body)
	var out := scrub("\n".join(head + body))
	# Under the size cap: drop the oldest log lines, then cut what is left.
	while out.to_utf8_buffer().size() > REPORT_MAX and body.size() > 1:
		body = body.slice(maxi(1, body.size() / 8))
		out = scrub("\n".join(head + ["(older lines left out to keep this short)"] + body))
	if out.to_utf8_buffer().size() > REPORT_MAX:
		out = out.to_utf8_buffer().slice(0, REPORT_MAX - 4).get_string_from_utf8() + "\n..."
	return out


func clean_note(note: String) -> String:
	## The player's own words, scrubbed like the rest, plus phone numbers.
	var s := note.strip_edges().left(NOTE_MAX)
	if s == "":
		return ""
	var phone := RegEx.create_from_string("\\+?\\d[\\d \\-().]{6,}\\d")
	return phone.sub(scrub(s), "<number>", true)


static var _path_res: Array = []
static var _more_res: Array = []
static var _map_res: Array = []    # places: map tile paths, lat and lon (kept from the 1.8 town map)
static var _name_res: Array = []   # the computer's user and device names, made once


static func scrub_paths(text: String) -> String:
	## Takes the user's folder name out of paths (C:/Users/Sam/... or with
	## backslashes -> C:/Users/<user>/..., /home/sam/... -> /home/<user>/...): the
	## report is shared, and the name is often a real name.
	if _path_res.is_empty():
		_path_res = [
			RegEx.create_from_string("(?i)([a-z]:[\\\\/]+(?:users|documents and settings)[\\\\/]+)(?!<user>)[^\\\\/\\r\\n\"':]+"),
			RegEx.create_from_string("(?i)(/(?:home|users)/)(?!<user>)[^/\\s\"':]+"),
		]
	var out := text
	for re in _path_res:
		out = (re as RegEx).sub(out, "$1<user>", true)
	return out


static func scrub(text: String) -> String:
	## Everything the report must never carry: folder names (scrub_paths),
	## emails, links past their site, long codes (a backup code), map
	## places (latitude, longitude) and the computer's user and device names.
	if _more_res.is_empty():
		_more_res = [
			[RegEx.create_from_string("[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}"), "<email>"],
			[RegEx.create_from_string("(?i)\\b((?:https?|wss?)://[^/\\s\"']+)[^\\s\"']*"), "$1/..."],
			[RegEx.create_from_string("[A-Za-z0-9+/_\\-]{40,}={0,2}"), "<code>"],
			[RegEx.create_from_string("-?\\d{1,3}\\.\\d{3,}\\s*,\\s*-?\\d{1,3}\\.\\d{3,}"), "<place>"],
		]
		for env in ["USERNAME", "USER", "LOGNAME", "COMPUTERNAME", "HOSTNAME"]:
			var w := OS.get_environment(env).strip_edges()
			if w.length() >= 3 and not w.to_lower() in ["root", "user", "admin", "android", "shell", "localhost", "sol"]:
				var re := RegEx.create_from_string("(?i)(?<![A-Za-z0-9])" + _re_escape(w) + "(?![A-Za-z0-9])")
				if re != null:
					_name_res.append(re)
	var out := scrub_map(scrub_paths(text))
	for pair in _more_res:
		out = (pair[0] as RegEx).sub(out, String(pair[1]), true)
	for re in _name_res:
		out = (re as RegEx).sub(out, "<user>", true)
	return out


static func scrub_map(text: String) -> String:
	## Places never reach the log or a report, whatever wrote the line (kept
	## from the 1.8 town map as a cheap guard): map tile paths (/13/4096/2722.pbf becomes /z/x/y),
	## the map folder's area files (area_x_y), search and place values in a
	## link (q=, lat=, lon=, bbox= ...) and a latitude or longitude written out.
	if _map_res.is_empty():
		_map_res = [
			[RegEx.create_from_string("(/?)\\b\\d{1,2}/\\d{1,8}/\\d{1,8}\\b(\\.(?:pbf|mvt|png|webp|json))?"), "$1z/x/y$2"],
			[RegEx.create_from_string("(?i)\\barea_\\d+_\\d+"), "area_x_y"],
			[RegEx.create_from_string("(?i)([?&](?:q|query|text|lat|lon|lng|bbox|location_bias_scale|zoom|layer|lang|limit)=)[^&\\s\"'#]*"), "$1..."],
			[RegEx.create_from_string("(?i)(\"(?:lat|lon|lng|latitude|longitude|q|query)\"\\s*:\\s*)(\"[^\"]*\"|-?[\\d.eE+\\-]+)"), "$1<place>"],
			[RegEx.create_from_string("(?i)\\b(lat|lon|lng|latitude|longitude)(\\s*[:=]?\\s*)-?\\d+(?:\\.\\d+)?"), "$1$2<place>"],
		]
	var out := text
	for pair in _map_res:
		out = (pair[0] as RegEx).sub(out, String(pair[1]), true)
	return out


static func _re_escape(s: String) -> String:
	var out := ""
	for c in s:
		out += ("\\" + c) if "\\^$.|?*+()[]{}-/".contains(c) else c
	return out


func copy_report(note := "") -> int:
	if _file:
		_file.flush()
	var r := report(note)
	DisplayServer.clipboard_set(r)
	var n := r.to_utf8_buffer().size()
	info("log", "Problem report copied (%s)" % bytes(n))
	return n
