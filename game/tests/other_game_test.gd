extends SceneTree
## Round 18: nothing of one game is left in the next. The figures the game
## keeps outside the save (caches, static vars, open pages) are compared: a
## game opened after another one must be the same, to the last figure, as
## that game opened first. Run it twice:
##   godot --headless --path game -s res://tests/other_game_test.gd               (phone)
##   godot --headless --path game -s res://tests/other_game_test.gd -- --desktop  (PC)
## Three games: A and B (old saves, 25 and 354 tree nodes) and N, a new one.
## The clock stands still (sim_time), so every figure must match exactly.

var fails := 0
var g
var kit
var main
var saves := {}
var seen := {}   # game -> what it showed the first time
var figs: Array = []
var _clock := RegEx.create_from_string("^\\d\\d:\\d\\d$")


func _initialize() -> void:
	create_timer(400.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	var t := 0.0
	for n in [["A", 57], ["B", 48]]:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/late_v%d.json" % n[1]))["save"]
		saves[n[0]] = d
		t = maxf(t, float(d["saved_at"]))
	g.sim_time = t
	figs = _figure_names()
	saves["N"] = {}
	_open("A")
	main = load("res://scenes/main.tscn").instantiate()
	main.quit_fn = func(): pass
	root.add_child(main)
	await create_timer(1.0).timeout
	for n in ["A", "B", "A", "N", "B", "N", "A"]:
		_open(n)
		await _look(n)
		await _use()
	await _rebirth()
	await _reset()
	await _bank_still()
	await _open_pages()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _open(n: String) -> void:
	## Opens a game as a switch of game or a restore does (load_held, then the
	## signals the pages listen to).
	for f in [g.SAVE_PATH, g.SAVE_BAK]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	if not saves[n].is_empty():
		var d: Dictionary = saves[n].duplicate(true)
		d["saved_at"] = g.sim_time
		d["reduce_motion"] = true
		var f := FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
	seed(7)
	g._tap_rng.seed = 7
	g._news_rng.seed = 7
	g.load_held()
	g.recalc()
	g.game_reset.emit()
	g.changed.emit()


const ACTS := "^(_|set_|buy|sell|do_|claim|reset|wipe|delete|save|load|restore|spin|start|take|pay|open_s|close|add|remove|clear|auto_backup|write|finish|settle|use|catch|skip|undo|tick|advance|recalc|flush|note|find|try|boost$|tap$|roll|make|keep|end|leave|quit|hire|fire|get_|is_|queue|print|notification|propagate|request|upload|record$|edit|promote|accept|dismiss|decline|deposit|withdraw|repay|swap|stake|unstake|rename|install|uninstall|switch|toggle|collect|cash_out|gift|grant|unlock_all|lock|break|move|backup_code|share|export|import|forget|lf_a|lf_f|lf_s|wheel_reveal|pc_refund_seen|to_dict|spend_smart|smart_spend_now|change|cancel|drop|empty|mark|see|seen|read|send|apply|fill|refresh|now$|copy|ring|crash_auto|rake_claim|quick_record$|last_press$|auto_idle$|lf_boost_start$|service_all$|bonus_buy_pick$|short_code$)"


func _figure_names() -> Array:
	## Every question the game answers with no argument (net_worth(),
	## income_shown_h(), tree_complete() ...), so a new one is covered too.
	var re := RegEx.create_from_string(ACTS)
	var out: Array = []
	for m in g.get_method_list():
		if int(m["flags"]) & METHOD_FLAG_STATIC or not (m["args"] as Array).is_empty() or re.search(String(m["name"])) != null:
			continue
		if int(m["return"]["type"]) in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL, TYPE_STRING, TYPE_ARRAY, TYPE_DICTIONARY]:
			if not out.has(String(m["name"])):
				out.append(String(m["name"]))
	return out


func _figures() -> Dictionary:
	var out := {}
	for f in figs:
		out["%s()" % f] = str(g.call(f))
	for id in g.biz.keys():
		for f in ["biz_income", "expansion_cost", "expansion_seconds", "demand_mult"]:
			out["%s(%s)" % [f, id]] = str(g.call(f, id))
	for s in load("res://scripts/data.gd").STOCKS:
		out["dividend_rate(%s)" % s[0]] = str(g.dividend_rate(s[0]))
	for k in ["income", "tap", "rbp", "start", "all", "rent", "div", "speed"]:
		out["rb(%s)" % k] = str(g.rb(k))
	return out


# The device's own clocks and touches, one frame's work, the market's beat (the
# market is the world, not the save) and what the next step works out again
# before anything reads it. Anything else left over from another game fails.
const DEVICE := ["_screen", "last_tap_at", "_last_buy_at", "_tap_tokens", "_tap_ms", "last_sun", "_guard",
	"_save_soon", "_hist_timer", "_market_timer", "_casino_scan_ms", "_gm_frame", "_sb_frame", "_wear_sig", "_twist_hour",
	"_demand_seen_w", "_jobs_ms", "_pushed_s", "_seen_was", "_goals_was", "_inc_plain", "_inc_x"]


func _memory() -> Dictionary:
	var out := {}
	for p in g.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p["name"]) in DEVICE:
			var v = g.get(p["name"])
			if typeof(v) != TYPE_OBJECT and typeof(v) != TYPE_CALLABLE:
				out[String(p["name"])] = str(v)
	return out


func _texts(n: Node, out: Array) -> Array:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return out
	if (n is Label or n is Button) and String(n.text) != "":
		out.append(String(n.text))
	elif n is RichTextLabel:
		out.append(n.get_parsed_text())
	for c in n.get_children():
		_texts(c, out)
	return out


func _lines(n: Node) -> String:
	var l := _texts(n, []).filter(func(t): return _clock.search(String(t)) == null)   # (the PC's clock is the real one)
	l.sort()   # (icons keep the order they were made in; where they sit is their own)
	return "\n".join(l) + "\n"


func _look(n: String) -> void:
	var now := await _all_shown()
	if not seen.has(n):
		seen[n] = now
		return
	_same(seen[n], now, "game %s after another game" % n, "as when it was opened first")


func _all_shown(slow := 0.6) -> Dictionary:
	## Every figure, what is remembered, and the words on every tab (slow: how
	## long the big figures get to glide; another game's are there at once).
	var now := {"figure": _figures(), "memory": _memory()}
	var words := {}
	for i in main.SEC_LAST + 1:
		if i >= 5 and not kit.desktop or (main.sidebar != null and main.sidebar.is_locked(i)):
			continue
		main.show_page(i)
		await _redraw(slow if i in [0, 1, 4] else 0.6)
		var pg: Control = main.page(i)
		if pg != null:
			words["tab %d" % i] = _lines(pg)
	now["page"] = words
	return now


func _same(was: Dictionary, now: Dictionary, what: String, how: String) -> void:
	for part in now.keys():
		var diff: Array = []
		for k in now[part].keys():
			var a := String(was[part].get(k, "(none)"))
			var b := String(now[part][k])
			if a != b:
				diff.append("%s: %s" % [k, _where(a, b)])
		_ok(diff.is_empty(), "%s: every %s %s %s" % [what, part, how, "" if diff.is_empty() else "(%d differ)\n      " % diff.size() + "\n      ".join(diff)])


func _redraw(t: float) -> void:
	## What play does by itself: Game.changed comes along and the pages catch up.
	for i in 3:
		g.changed.emit()
		await create_timer(t / 3.0).timeout


func _where(a: String, b: String) -> String:
	if a.contains("\n") or b.contains("\n"):
		var x := a.split("\n")
		var y := b.split("\n")
		var only_a: Array = []
		var only_b: Array = []
		for l in x:
			if not y.has(l): only_a.append(l)
		for l in y:
			if not x.has(l): only_b.append(l)
		return "was %s, now %s" % [str(only_a).left(200), str(only_b).left(200)]
	return "was %s, now %s" % [a.left(110), b.left(110)]


func _use() -> void:
	## Plays the open game a little: taps, buys, a sun, a sale, time passing.
	for i in 20:
		g._tap_tokens = 5.0
		g.tap()
	g.cash += 1.0e9
	for id in g.biz.keys():
		g.buy_unit(id)
	g.catch_sun()
	g.wheel_unshown = {"chips": 5.0, "cash": 5.0, "savings": 5.0}   # left with the wheel turning
	g.advance(30.0)
	await create_timer(0.1).timeout


func _rebirth() -> void:
	## A rebirth keeps the app running too: all it shows is what the same game
	## shows once closed and opened again.
	_open("A")
	await _look_quiet()
	await _use()
	_ok(g.do_rebirth() > 0, "game A is reborn")
	await _as_reopened("after a rebirth")


func _reset() -> void:
	## Settings > Reset: nothing of the old game's is shown in the new one.
	_open("B")
	await _look_quiet()
	await _use()
	g.reset_game(true)
	await _as_reopened("after a reset")


func _look_quiet() -> void:
	for i in 5:
		main.show_page(i)
		await _redraw(0.2)


func _as_reopened(what: String) -> void:
	## The game as it is now, and the same one saved and opened: the same
	## numbers and words. (The tabs secret is found first: looking at every
	## tab would pay it in one of the two. A day's goals start as in play.)
	g.find_secret("tour")
	g._ensure_daily()
	g._ensure_weekly()
	g._check_achievements()
	g.flush_changes()
	g.recalc()
	saves["again"] = g.to_dict().duplicate(true)
	var live := await _all_shown(4.0)   # (a rebirth's big figures roll down from the last run's)
	_open("again")
	g._check_achievements()
	var opened := await _all_shown()
	for d in [live, opened]:
		d.erase("memory")
		if kit.desktop:
			d["page"].erase("tab 0")   # (Recent keeps this sitting's lines through a rebirth)
		for k in d["figure"].keys():   # (a save writes 1 as 1.0 and sorts its lists: numbers only)
			if not String(d["figure"][k]).is_valid_float():
				d["figure"].erase(k)
			else:
				var v := float(d["figure"][k])   # (GDScript has no %e or %g: every number read the same)
				d["figure"][k] = "0" if v == 0.0 else "%d %.5f" % [int(signf(v)), log(absf(v))]
	_same(opened, live, what, "as when that game is opened again")


func _bank_still() -> void:
	## With a loan running the loan card stays above the paused banner (the
	## two swapped places at every refresh on a phone).
	if kit.desktop:
		return
	_open("A")
	var p: Control = load("res://scripts/bank_page.gd").new()
	root.add_child(p)
	await _redraw(0.3)
	var at := {}
	for i in 5:
		p.refresh()
		at[p._loan_wrap.get_index() < p._pause_card.get_index()] = true
	_ok(at.keys() == [true], "Bank: the loan card stays above the paused banner through five refreshes")
	p.queue_free()


const PAGES := ["bank_page", "goals_page", "settings_page", "casino_stats_page", "stats_page", "head_office_page", "rivals_page", "start_business_page", "rebirth_page", "news_page", "mergers_page", "licences_page", "compare_page", "achievements_page", "records_page", "mastery_page", "mega_page", "casino_page", "pc/pc_desktop_page"]
const APPS := ["stocks", "wallet", "miner", "speed", "pip", "mail", "landfall", "installer", "editor", "computer", "camera", "tube", "studio", "personalise", "notes"]


func _make() -> Dictionary:
	var out := {}
	for p in PAGES:
		out[p] = load("res://scripts/%s.gd" % p).new()
	for a in (APPS if not kit.desktop else []):   # (on a computer the PC closes its windows: PcShell._close_all)
		if g.app_installed(a) or a in ["installer", "computer", "personalise"]:
			out["app " + a] = load("res://scripts/pc/pc_app_page.gd").new(a)
	for k in out.keys():
		root.add_child(out[k])
	return out


func _open_pages() -> void:
	## Pages open while another game comes in show that game, not the last.
	for pair in [["A", "B"], ["B", "A"]]:
		_open(pair[0])
		var old := _make()
		await create_timer(1.0).timeout
		_open(pair[1])
		var fresh := _make()
		await _redraw(4.5)   # (the smart spend preview is worked out at most every 2 s)
		for k in fresh.keys():
			if not old.has(k) or not is_instance_valid(old[k]):
				continue
			var a := _lines(fresh[k])
			var b := _lines(old[k])
			_ok(a == b, "%s left open from game %s shows game %s %s" % [k, pair[0], pair[1], "" if a == b else "(%s)" % _where(a, b)])
		for d in [old, fresh]:
			for k in d.keys():
				if is_instance_valid(d[k]):
					d[k].queue_free()
		await process_frame
