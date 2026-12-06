extends SceneTree
## The PC (Helios OS, 1.7): the desktop and its windows, on a phone and on a
## computer.
##   godot --headless --path game -s res://tests/pc_test.gd             (phone; check_all runs it with touch)
##   godot --headless --path game -s res://tests/pc_test.gd -- --desktop (computer)
## Both: the start-up screen shows once a session, is short and a tap skips
## it; the desktop shows the built-in apps; Start lists the installed apps and
## closes like any pop-up; App Installer buys an app, shows it installing and
## its icon lands on the desktop; apps from a later step say Coming soon; My
## Computer picks a part and buys its next level; Speed Test's needle reads
## the speed; nothing pressable sits outside the page.
## Phone: an icon opens the app as its own pushed page, its close goes back,
## and every button is at least 48 units each way.
## Computer: apps open as windows side by side (not on top of each other),
## the title bar drags a window, a press brings one to the front, minimise
## and the taskbar bring it back, Esc closes the front window and then the
## desktop, and an existing Page can be hosted in a window (helper D).
## Scripts are loaded by path: a class name here would compile before the
## autoloads exist.

const MIN_TAP := 48.0
const MIN_CLICK := 28.0
# Every name the PC calls in the 1.7 API contract (API.md). Once the game has
# the PC (PcApi.live()), each must exist.
const API_FNS := ["pc_owned", "app_installed", "app_installing", "app_price", "app_install_secs", "app_block_reason",
	"part_level", "part_max", "part_price", "part_gain_text", "net_level", "net_mbps", "net_price", "pc_heat", "pc_hot",
	"buy_app", "buy_part", "buy_net", "app_install_left_s", "part_block_reason", "net_block_reason", "mining_on", "_pc_grant"]

var fails := 0
var main
var g
var kit
var api
var boot_s
var desk := false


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


func _settle(t := 0.05) -> void:
	await create_timer(t).timeout
	await process_frame


func _mouse(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _click(c: Control) -> void:
	## A real press and release on the control's middle, with a few pixels
	## of finger wobble on a phone (taps in lists fail without it).
	var p := c.get_global_rect().get_center()
	_mouse(p, true)
	await process_frame
	if not desk:
		for d in [Vector2(2, 1), Vector2(3, 3)]:
			_move(p + d, Vector2(1, 1))
			await process_frame
		p += Vector2(3, 3)
	_mouse(p, false)
	await _settle(0.1)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e)
		await process_frame
	await _settle(0.1)


func _push(p: Control) -> void:
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a thumb
	main.push(p)
	await _settle(0.5)


func _top():
	return main._stack[-1] if not main._stack.is_empty() else null


func _buttons_ok(where: String, n: Node, area: Rect2) -> void:
	## Every pressable button showing is big enough and inside `area`.
	var small: Array = []
	var out: Array = []
	var seen := 0
	for c in n.find_children("*", "BaseButton", true, false):
		var b := c as BaseButton
		if not b.is_visible_in_tree() or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := b.get_global_rect()
		var sc := b.get_parent()
		var hidden := false
		while sc != null:
			if sc is ScrollContainer:
				hidden = not (sc as Control).get_global_rect().intersects(r)
				break
			sc = sc.get_parent()
		if hidden:
			continue
		seen += 1
		if minf(r.size.x, r.size.y) < (MIN_CLICK if desk else MIN_TAP) - 0.5:
			small.append("%s %dx%d" % [b.name, int(r.size.x), int(r.size.y)])
		if not area.grow(1.0).encloses(r):
			out.append("%s at %s" % [b.name, r])
	_ok(seen > 0 and small.is_empty(), "%s: every button is at least %d units (%d checked) %s" % [where, int(MIN_CLICK if desk else MIN_TAP), seen, ", ".join(small)])
	_ok(out.is_empty(), "%s: no button outside the page %s" % [where, ", ".join(out)])


func _app_of(id: String):
	## The open app: the window's on a computer, the pushed page's on a phone.
	if desk:
		var pg = _top()
		var w = pg.shell.window_of(id) if pg != null and pg.get("shell") != null else null
		return w.app if w != null else null
	var t = _top()
	return t.app if t != null and t.get("app") != null else null


func _run() -> void:
	Engine.max_fps = 0
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = bool(kit.desktop)
	api = load("res://scripts/pc/pc_api.gd")
	boot_s = load("res://scripts/pc/pc_boot.gd")
	root.size = Vector2i(1440, 900) if desk else Vector2i(390, 844)
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.counters["rivals"] = float(Data.RIVALS.size())
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.6)
	g.cash = 1.0e9
	if not api.live():
		api.stub_reset()
	else:
		g._pc_grant(["wallet", "miner"])   # the PC, and the Miner so the parts can be bought
	while kit.close_top():
		await _settle(0.2)
	print("NOTE  %s, the PC API is %s" % ["computer" if desk else "phone", "live" if api.live() else "stubbed (pc_api.gd STUB)"])
	if api.live():
		var miss: Array = []
		for fn in API_FNS:
			if not g.has_method(fn):
				miss.append(fn)
		_ok(miss.is_empty(), "every PC API function the shell calls exists %s" % ", ".join(miss))
	# ---- start-up ----
	boot_s.shown = false
	var page = load("res://scripts/pc/pc_desktop_page.gd").new()
	page.set_meta("desk_full", true)   # a computer: the desktop covers the section, not the inspector
	await _push(page)
	_ok(_top() == page, "My PC opens")
	var shell = page.shell
	var bs = shell.boot_screen
	_ok(bs != null and is_instance_valid(bs), "the start-up screen shows the first time")
	_ok(boot_s.SECS + 0.15 < 2.0, "the start-up screen is short (%.2f s)" % (boot_s.SECS + 0.15))
	if bs != null and is_instance_valid(bs):
		await _click(bs)
		await _settle(0.4)
		_ok(not is_instance_valid(bs), "a tap skips the start-up screen")
	main.pop()
	await _settle(0.6)
	page = load("res://scripts/pc/pc_desktop_page.gd").new()
	page.set_meta("desk_full", true)
	await _push(page)
	shell = page.shell
	_ok(shell.boot_screen == null, "the start-up screen shows once a session")
	# ---- desktop ----
	for id in ["installer", "computer", "bin"]:
		_ok(shell.icon(id) != null and shell.icon(id).is_visible_in_tree(), "the desktop shows %s" % id)
	_ok(shell.icon("camera") == null, "an app you don't have has no icon")
	var area: Rect2 = page.get_global_rect()
	_buttons_ok("desktop", page, area)
	var sh_r: Rect2 = shell.get_global_rect()
	_ok(Rect2(Vector2.ZERO, Vector2(root.size)).grow(1.0).encloses(sh_r), "the desktop fits the window (%s)" % sh_r)
	_ok(shell.taskbar.get_global_rect().end.y <= sh_r.end.y + 0.5, "the taskbar sits inside the desktop")
	if not desk:
		var nav: Control = main._nav
		_ok(nav == null or shell.taskbar.get_global_rect().end.y <= nav.get_global_rect().position.y + 0.5, "the taskbar sits above the tab bar")
	# ---- Start ----
	await _click(shell.taskbar.start_b)
	_ok(shell.menu != null and is_instance_valid(shell.menu) and kit.has_open(), "Start opens the menu")
	if shell.menu != null and is_instance_valid(shell.menu):
		_ok(shell.menu.rows.size() == shell.desktop_ids().size() + 1, "the menu lists the installed apps and Turn off (%d)" % shell.menu.rows.size())
		_buttons_ok("Start menu", shell.menu.panel, sh_r)
	kit.close_top()
	await _settle(0.2)
	_ok(not kit.has_open(), "the menu closes like any pop-up")
	# ---- App Installer ----
	await _click(shell.icon("installer"))
	await _settle(0.5)
	var inst = _app_of("installer")
	_ok(inst != null, "the App Installer icon opens it (%s)" % ("a window" if desk else "its own page"))
	if not desk and inst != null:
		_ok(_top().get_script().resource_path.ends_with("pc_app_page.gd"), "a phone opens the app as a pushed page")
		_buttons_ok("App Installer", _top(), _top().get_global_rect())
	if inst != null:
		var notes: Dictionary = inst._rows.get("notes", {})
		var cam: Dictionary = inst._rows.get("watch", {})   # 1.7 step 2: videos landed; Market Watch is step 3
		_ok(not cam.is_empty() and not (cam["chip"] as Control).visible and (cam["state"] as Label).text == "Coming soon", "a later step's app says Coming soon")
		_ok(not notes.is_empty() and (notes["chip"] as Control).is_visible_in_tree(), "Notepad has a Buy chip")
		if not notes.is_empty():
			await _click(notes["chip"])
			_ok(api.installing("notes") >= 0.0 or api.installed("notes"), "Buy starts the install")
			if api.installing("notes") >= 0.0:
				await _settle(0.3)
				_ok((notes["bar"] as Control).is_visible_in_tree(), "the install shows its bar")
				_finish_installs()
			await _settle(0.5)
			inst.refresh_app()
			await _settle(0.4)
			_ok(api.installed("notes"), "the install finishes")
			_ok((notes["state"] as Label).text == "Installed", "the row then says Installed")
			_ok(shell.icon("notes") != null, "its icon lands on the desktop")
	if not desk:
		var t = _top()
		if t != null and t.get("frame") != null:
			await _click(t.frame.close_b)
			await _settle(0.6)
			_ok(_top() == page, "the window's close goes back to the desktop")
	# ---- My Computer ----
	await _click(shell.icon("computer"))
	await _settle(0.5)
	var comp = _app_of("computer")
	_ok(comp != null, "My Computer opens")
	if comp != null:
		# A part that can be bought now (live: the graphics card first).
		var part := ""
		for id in api.part_ids():
			if api.part_block_reason(id) == "" and comp.case_art._hits.has(id):
				part = id
				break
		_ok(part != "", "a part can be bought (%s)" % part)
		if part == "":
			part = "cpu"
		var hit: Button = comp.case_art._hits[part]
		await _click(hit)
		_ok(comp.sel == part, "a tap on the %s picks it" % api.part_name(part))
		var lv: int = api.part_level(part)
		await _click(comp.buy_b)
		await _settle(0.3)
		_ok(api.part_level(part) == lv + 1, "Buy adds a level (%d to %d)" % [lv, api.part_level(part)])
		_ok(comp.level_l.text.contains(str(lv + 1)), "the card shows the new level (%s)" % comp.level_l.text)
		if not desk:
			_buttons_ok("My Computer", _top(), _top().get_global_rect())
			main.pop()
			await _settle(0.6)
	# ---- Speed Test ----
	if not api.live():
		api._stub["apps"]["speed"] = true
	else:
		g._pc_grant(["speed"])
	shell._sync_icons()
	await _settle(0.2)
	if shell.icon("speed") != null:
		await _click(shell.icon("speed"))
		await _settle(0.6)
		var sp = _app_of("speed")
		_ok(sp != null and is_equal_approx(sp.dial.mbps, api.net_mbps()) and absf(sp.dial.reading() - api.net_mbps()) < 0.01, "Speed Test reads the internet speed")
		if not desk:
			_buttons_ok("Speed Test", _top(), _top().get_global_rect())
			main.pop()
			await _settle(0.6)
	# The upload window any app can open (VidTube later).
	var tr_s = load("res://scripts/pc/pc_transfer.gd")
	var up = tr_s.App.new("Uploading", "up", func() -> Vector2: return Vector2(0.4, 95.0), "my_first_video.mp4")
	shell.open_window(up)
	await _settle(0.5)
	_ok(up.is_inside_tree() and up.is_visible_in_tree() and up.bar != null and up.bar.pct_l.text == "40%" and up.bar.left_l.text != "", "an upload window opens and shows its progress (%s)" % (up.bar.pct_l.text if up.bar != null else "none"))
	if desk:
		for w in shell.windows():
			if w.app == up:
				shell.close_window(w)
	else:
		_buttons_ok("Upload", _top(), _top().get_global_rect())
		main.pop()
		await _settle(0.6)
	if desk:
		await _desk_windows(page)
	else:
		# Bin, Notepad: open and fit too.
		for id in ["bin", "notes"]:
			if shell.icon(id) != null:
				await _click(shell.icon(id))
				await _settle(0.5)
				_ok(_app_of(id) != null, "%s opens" % id)
				_buttons_ok(id, _top(), _top().get_global_rect())
				main.pop()
				await _settle(0.6)
		main.pop()
		await _settle(0.6)
		_ok(main._stack.is_empty(), "Back leaves the desktop")
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _finish_installs() -> void:
	## Downloads move on paid time (live) or the game clock (stub): jump ahead.
	if api.live():
		g._tick_installs(1.0e6)
	else:
		for it in api._stub["installs"]:
			it["start"] = float(it["start"]) - 1.0e6


func _desk_windows(page) -> void:
	var shell = page.shell
	for w in shell.windows():
		shell.close_window(w)
	await _settle(0.2)
	shell.open_app("installer")
	shell.open_app("computer")
	await _settle(0.3)
	var a = shell.window_of("installer")
	var b = shell.window_of("computer")
	_ok(a != null and b != null, "two apps open as two windows")
	if a == null or b == null:
		return
	var ra := Rect2(a.position, a.size)
	var rb := Rect2(b.position, b.size)
	_ok(not ra.intersects(rb), "they sit side by side, not on top of each other (%s, %s)" % [ra, rb])
	_ok(Rect2(Vector2.ZERO, shell.layer.size).grow(1.0).encloses(rb), "the second window is on the desktop")
	_ok(shell.focused == b and b.active and not a.active, "the newest window is in front")
	_buttons_ok("two windows", page, page.get_global_rect())
	# Drag by the title bar.
	var from: Vector2 = a.get_global_rect().position + Vector2(a.size.x * 0.4, a.bar_rect().get_center().y)
	var at0: Vector2 = a.position
	_mouse(from, true)
	await process_frame
	var p := from
	for i in 6:
		p += Vector2(-10, 12)
		_move(p, Vector2(-10, 12))
		await process_frame
	_mouse(p, false)
	await _settle(0.1)
	_ok(a.position.distance_to(at0 + Vector2(-60, 72)) < 2.0, "the title bar drags the window (%s to %s)" % [at0, a.position])
	_ok(shell.focused == a, "a press on a window brings it to the front")
	# A press inside the other window's well focuses it too.
	await _click(b.app)
	_ok(shell.focused == b and b.get_index() == b.get_parent().get_child_count() - 1, "a click in a window behind brings it to the front")
	# Minimise and back from the taskbar.
	await _click(b.min_b)
	_ok(not b.visible and shell.focused != b, "minimise hides the window")
	var tb: Button = shell.taskbar.window_button(b)
	_ok(tb != null, "the taskbar has a button for it")
	if tb != null:
		await _click(tb)
		_ok(b.visible and shell.focused == b, "its taskbar button brings it back")
	# Esc closes the front window, then the next, then the desktop.
	await _key(KEY_ESCAPE)
	_ok(not is_instance_valid(b) or not shell.windows().has(b), "Esc closes the front window")
	_ok(shell.windows().size() == 1 and shell.focused == a, "the other window comes to the front")
	await _key(KEY_ESCAPE)
	_ok(shell.windows().is_empty(), "Esc closes the last window")
	# Helper D's hosting: an existing Page inside a window.
	var api_s = load("res://scripts/pc/pc_apps.gd")
	var aw_s = load("res://scripts/pc/app_window.gd")
	api_s.register("stocks", func():
		var w = aw_s.new()
		w.host_page(load("res://scripts/page.gd").new("Hosted", true))
		return w)
	if not api.live():
		api._stub["apps"]["stocks"] = true
	else:
		g._pc_grant(["stocks"])
	shell.open_app("stocks")
	await _settle(0.4)
	var sw = shell.window_of("stocks")
	var hp = sw.app.hosted_page() if sw != null else null
	_ok(hp != null and hp.has_meta("hosted") and sw.get_global_rect().encloses(hp.get_global_rect().grow(-1.0)), "an existing Page sits inside a window, marked hosted")
	api_s._extra.erase("stocks")
	await _key(KEY_ESCAPE)
	_ok(shell.windows().is_empty(), "Esc closed the hosted window")
	await _key(KEY_ESCAPE)
	_ok(main._stack.is_empty(), "with no window open, Esc leaves My PC")
