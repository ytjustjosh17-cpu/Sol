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
## 1.8 part 6 (make the PC yours, _style): Personalise buys a wallpaper at
## the price its chip shows, once per double tap, and never without the
## cash; free ones and the taskbar accent just apply; the choices survive
## save and load, a backup code and a rebirth; icons move (a phone: long
## press, then drag; a computer: drag), snap to a free cell, never overlap,
## a wobbly tap still opens and Tidy icons puts them back. A computer's
## windows resize from edges and the grip, never below their least size nor
## off the desktop, maximise on a double-click and back, are remembered,
## and every app still fits at its least size.
## Scripts are loaded by path: a class name here would compile before the
## autoloads exist.

const MIN_TAP := 48.0
const MIN_CLICK := 28.0
# Every name the PC calls in the 1.7 API contract (API.md): each must exist.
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
	create_timer(420.0).timeout.connect(func():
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


func _tap_once(p: Vector2) -> void:
	## One quick tap: press, a few pixels of wobble on a phone, release.
	_mouse(p, true)
	await process_frame
	if not desk:
		_move(p + Vector2(2, 1), Vector2(2, 1))
		await process_frame
		p += Vector2(2, 1)
	_mouse(p, false)


func _double_tap(a: Control, gap_ms: int, b: Control = null) -> int:
	## Two taps `gap_ms` apart (real time): the first on `a`, the second on
	## `b` (what slid under the finger) or the same spot. Returns the real gap
	## between the two releases (a slow frame can stretch it past the guard).
	var p := a.get_global_rect().get_center()
	await _tap_once(p)
	var t1 := Time.get_ticks_msec()
	await create_timer(maxf(0.0, float(gap_ms) - 8.0) / 1000.0).timeout
	var q := p if b == null or not is_instance_valid(b) or not b.is_visible_in_tree() else b.get_global_rect().get_center()
	await _tap_once(q)
	var gap := Time.get_ticks_msec() - t1
	await _settle(0.6)
	return gap


const DT_GAPS := [80, 200]
const ONCE_MS := 500   # BusinessPage.ONCE_MS


func _double_taps() -> void:
	## A fast double tap (80 and 200 ms, with wobble) on every one-shot
	## spend on the PC acts once: Speed Test, My Computer, App Installer, and
	## a coin's Buy and Sell (the trade sheet's button slides in under the
	## finger). A try whose taps landed further apart than the guard (a slow
	## machine) is tried again, up to 3 times.
	await _home()
	g.cash = 1.0e12
	g._pc_grant(["speed", "camera", "wallet"])
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		var lv0: int = g.net_level()
		for attempt in 3:
			lv0 = g.net_level()
			g.pc["net"] = 0
			lv0 = 0
			var app = await _open("speed")
			if app == null:
				break
			app.refresh_app()
			await _settle(0.1)
			real = await _double_tap(app.buy_b, gap)
			ok = g.net_level() == lv0 + 1
			if real < ONCE_MS:
				break
		_ok(ok, "Speed Test: a double tap %d ms apart buys one level (gap %d ms, level %d)" % [gap, real, g.net_level()])
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.pc["parts"]["storage"] = 0
			var app = await _open("computer")
			if app == null:
				break
			app.pick("storage")
			await _settle(0.1)
			real = await _double_tap(app.buy_b, gap)
			ok = g.part_level("storage") == 1
			if real < ONCE_MS:
				break
		_ok(ok, "My Computer: a double tap %d ms apart buys one level (gap %d ms, level %d)" % [gap, real, g.part_level("storage")])
	for i in DT_GAPS.size():
		var gap: int = DT_GAPS[i]
		var id: String = ["stocks", "editor"][i]
		var ok := false
		var real := 0
		for attempt in 3:
			g.pc["apps"].erase(id)
			g.pc["installs"] = []
			var c0: float = g.cash
			var app = await _open("installer")
			if app == null:
				break
			var chip: Control = app._rows[id]["chip"]
			app.scroll.ensure_control_visible(chip)
			await _settle(0.2)
			real = await _double_tap(chip, gap)
			var busy := 0
			for a in Data.PC_APPS:
				if g.app_installing(String(a["id"])) >= 0.0:
					busy += 1
			ok = busy == 1 and g.app_installing(id) >= 0.0 and absf((c0 - g.cash) - g.app_price(id)) < 0.01 + g.app_price(id) * 1e-9
			if real < ONCE_MS:
				break
		_ok(ok, "App Installer: a double tap %d ms apart buys one app (gap %d ms)" % [gap, real])
	g.pc["installs"] = []
	# A coin's Buy and Sell: the second tap lands on the sheet's trade button.
	g.buy_asset("coin", "BTC", 5000.0)
	for mode in ["buy", "sell"]:
		for gap in DT_GAPS:
			var ok := false
			var real := 0
			var opened := false
			for attempt in 3:
				await _home()
				main.set("_last_push_ms", -100000)
				main.push(load("res://scripts/asset_detail.gd").new("coin", "BTC"))
				await _settle(0.6)
				var ad = _top()
				var btn: Control = null
				if mode == "sell":
					btn = ad._sell
				elif desk:
					btn = ad._dk_buy
				else:
					for b in ad.find_children("*", "Button", true, false):
						if (b as Button).is_visible_in_tree() and (b as Button).text.begins_with("Buy" if mode == "buy" else "Sell"):
							btn = b
							break
				if btn == null:
					break
				var c0: float = g.cash
				var q0: float = g.holding(g.coins, "BTC")
				# The first tap opens the sheet; the second lands on its button.
				var p := btn.get_global_rect().get_center()
				await _tap_once(p)
				var t1 := Time.get_ticks_msec()
				await create_timer(maxf(0.0, float(gap) - 8.0) / 1000.0).timeout
				var ts = null
				for n in kit.find_children("*", "TradeSheet", true, false):
					ts = n
				opened = ts != null
				await _tap_once(ts._go.get_global_rect().get_center() if ts != null else p)
				real = Time.get_ticks_msec() - t1
				await _settle(0.3)
				ok = opened and absf(g.cash - c0) < 0.01 and absf(g.holding(g.coins, "BTC") - q0) <= q0 * 1e-9 and kit.has_open()
				if real < 500:
					break
			_ok(ok, "a coin's %s: a double tap %d ms apart opens the sheet and trades nothing (gap %d ms)" % [mode.capitalize(), gap, real])
	# Once the guard has passed, the sheet's button trades.
	await _home()
	main.set("_last_push_ms", -100000)
	main.push(load("res://scripts/asset_detail.gd").new("coin", "BTC"))
	await _settle(0.6)
	var adx = _top()
	await _tap_once(adx._sell.get_global_rect().get_center())
	await _settle(0.8)
	var tsx = null
	for n in kit.find_children("*", "TradeSheet", true, false):
		tsx = n
	var q1: float = g.holding(g.coins, "BTC")
	var found := tsx != null
	if found:
		await _tap_once(tsx._go.get_global_rect().get_center())
		await _settle(0.6)
	_ok(found and g.holding(g.coins, "BTC") < q1, "and a tap after the guard sells")
	await _home()


func _lines() -> void:
	## Words the play-tester found wrong: the Miner's cap states the real cap
	## (the floor early on), a download's time left is UI.dur like the rest,
	## App Installer never sends you to App Installer, a slow download says
	## a faster line is cheap (the game's price) and takes you there, and
	## the crypto mood says how long it has run, not a countdown.
	var UIs = load("res://scripts/ui.gd")
	var mn = load("res://scripts/pc/pc_miner.gd")
	var ct: String = mn.cap_text()
	_ok(ct.contains(UIs.per_h(g._mine_cap_value())), "the Miner's cap line states the cap paid (%s)" % ct)
	var tr = load("res://scripts/pc/pc_transfer.gd")
	_ok(tr.left_text(5400.0) == "Time left: " + UIs.dur(5400.0) and tr.left_text(90.0) == "Time left: " + UIs.dur(90.0), "time left reads like every other time (%s)" % tr.left_text(5400.0))
	await _home()
	g.cash = 1.0e9
	g.pc["net"] = 0
	g.pc["apps"].erase("speed")
	g.pc["apps"].erase("camera")
	g.pc["installs"] = []
	g.buy_app("camera")
	var ins = await _open("installer")
	if ins != null:
		ins.refresh_app()
		await _settle(0.1)
		_ok(not ins.net_l.text.contains("App Installer"), "App Installer's own line never says \"in App Installer\" (%s)" % ins.net_l.text)
		_ok(ins.nudge.is_visible_in_tree() and ins.nudge_l.text.contains(g.money_short(g.net_price())) and ins.nudge_b.text == "Show", "a slow download says the next line's price, and Show (%s)" % ins.nudge_l.text)
		await _click(ins.nudge_b)
		await _settle(0.8)
		var row: Control = ins._rows["speed"]["box"]
		_ok(ins.scroll.get_global_rect().grow(1.0).encloses(row.get_global_rect()), "Show scrolls to Speed Test's row")
	g.pc["apps"]["speed"] = true
	ins = await _open("installer")
	if ins != null:
		ins.refresh_app()
		await _settle(0.1)
		_ok(ins.nudge_l.text.contains("in Speed Test") and ins.nudge_b.text == "Open", "with Speed Test: Open (%s)" % ins.nudge_l.text)
		main.set("_last_push_ms", -100000)
		await _click(ins.nudge_b)
		await _settle(0.8)
		_ok(_is(_top_app(), "pc/pc_speed_test.gd"), "Open opens Speed Test")
	g.pc["installs"] = []
	g.pc["apps"]["camera"] = true
	g.market["mood"] = "bull"
	g.market["since"] = g.now() - 29.0 * 3600.0
	var ip = load("res://scripts/invest_page.gd")
	_ok(ip.mood_line().begins_with(g.mood_name() + " for "), "the mood says how long it has run (%s)" % ip.mood_line())
	await _toasts()
	await _news()
	await _home()


func _toast_texts() -> Array:
	var out: Array = []
	var t = kit.get("_toast")
	if t != null and is_instance_valid(t):
		out.append(String(t.get_meta("text", "")))
	for q in kit.get("_toast_q"):
		out.append(String(q[0]))
	return out


func _news() -> void:
	## A download or an upload that finishes says so in a quiet toast, and
	## My PC (Earn's glyph on a phone, the sidebar on a computer) and the
	## app's icon carry a dot until the app is opened. After a cold start
	## the away card says what finished while the game was shut.
	var news = load("res://scripts/pc/pc_news.gd")
	await _home()
	kit.clear_passing()
	g.cash = 1.0e9
	g.pc["installs"] = []
	g.pc["apps"].erase("camera")
	g.ui["pc_opened"] = news._installed_ids()
	_ok(not news.has_new(), "nothing new to start with")
	g.buy_app("camera")
	g._tick_installs(1.0e7)
	await _settle(0.2)
	_ok(g.app_installed("camera") and _toast_texts().has("Camera installed"), "a finished download says so in a toast %s" % str(_toast_texts()))
	_ok(news.has_new() and news.is_new("camera"), "and My PC is marked until Camera opens")
	main._update_badges()
	main._pages[0].refresh()
	await _settle(0.2)
	if desk:
		_ok(main.sidebar._dots[main.SEC_PC].visible, "the sidebar's My PC has a dot")
	else:
		_ok(main._pages[0]._pc_btn.dot, "Earn's My PC glyph has a dot")
	main.open_pc("")
	await _settle(0.8)
	var dp = main._pages[main.SEC_PC] if desk else _top()
	var icn = dp.shell.icon("camera") if dp != null and dp.get("shell") != null else null
	await _settle(0.4)
	_ok(icn != null and icn.fresh and icn._dot.visible, "and Camera's desktop icon")
	var cam = await _open("camera")
	_ok(cam != null and not news.is_new("camera"), "opening Camera clears it")
	# An upload that finishes.
	kit.clear_passing()
	g.pc["apps"]["tube"] = true
	news.opened("tube")
	g.channel["uploaded"] = int(g.channel.get("uploaded", 0)) + 1
	g.video_changed.emit()
	await _settle(0.2)
	_ok(_toast_texts().has("Video uploaded") and news.is_new("tube"), "a finished upload says so and marks VidTube %s" % str(_toast_texts()))
	news.opened("tube")
	_ok(not news.has_new(), "opening VidTube clears it")
	# A cold start: what was on its way at the last save and is done now.
	g.ui["pc_wait"] = {"apps": ["camera"], "ups": []}
	news._catch_up()
	var earn = main._pages[0]
	var lines: String = earn._away_notes_lines(g.away_summary())
	_ok(news.away_notes().has("Camera installed") and lines.contains("Camera installed"), "the away card says what finished while away (%s)" % lines.replace("\n", " / "))
	g.away_parts = g.away_parts.duplicate()
	_ok(news.away_notes().is_empty(), "and only for that time away")
	g.pc["apps"].erase("tube")
	kit.clear_passing()
	# A crossed price alert shows on Coin Wallet's summary for a while.
	g._pc_grant(["wallet"])
	g.buy_asset("coin", "BTC", 1000.0)
	g._add_news({"text": "BTC is over %s" % g.alert_money(g.price("BTC")), "sym": "BTC", "pct": 0.0, "alert": true, "above": true}, false)
	var crossed: Dictionary = g.news[-1]   # (a market headline can land after it while the page opens)
	var wl = await _open("wallet")
	var hp = wl.hosted_page() if wl != null else null
	if hp != null:
		hp.refresh()
		await _settle(0.2)
		var shown: String = hp._dk_hint.text if desk else hp._alert_l.text
		var seen: bool = hp._dk_hint.is_visible_in_tree() if desk else hp._alert_l.is_visible_in_tree()
		_ok(seen and shown.begins_with("Alert: BTC is over"), "a crossed price alert shows on Coin Wallet's summary (%s)" % shown)
	var ip = load("res://scripts/invest_page.gd")
	g.ui["alert_shown"]["at"] = g.now() - 7.0 * 3600.0
	_ok(ip.alert_line() == "", "and goes a while after it was first shown")
	crossed["t"] = g.now() - 9.0 * 3600.0   # crossed while away, not seen yet
	_ok(ip.alert_line().begins_with("Alert: BTC is over"), "one that crossed while away still shows on return (%s)" % ip.alert_line())
	await _home()


func _toast_rect() -> Rect2:
	var t = kit.get("_toast")
	return (t as Control).get_global_rect() if t != null and is_instance_valid(t) else Rect2()


func _fills(t) -> void:
	## 1.13: on an upright phone an app takes the whole width, its name beside
	## the cash pill and clear of it, however long the cash. Sideways and on a
	## tablet it keeps its window, close and all.
	var was: float = g.cash
	for sz in [Vector2i(390, 844), Vector2i(320, 568), Vector2i(844, 390), Vector2i(800, 1280), Vector2i(390, 844)]:
		root.size = sz
		g.cash = 9.99e17
		g.flush_changes()
		await _settle(0.5)
		var ph: bool = kit.size_class == kit.COMPACT
		var fr: Control = t.frame
		var said := "%d x %d" % [sz.x, sz.y]
		_ok(ph == (sz.x < 600), "%s: %s" % [said, "a phone" if ph else "not an upright phone"])
		_ok(t.app.get_global_rect().size.x >= t.size.x - 0.5 if ph else t.app.size.x <= t.size.x - 32.0, "%s: the app is %.0f wide of the page's %.0f" % [said, t.app.size.x, t.size.x])
		_ok(fr.close_b.visible == not ph, "%s: %s" % [said, "no close" if ph else "its close shows"])
		if ph:
			var f: Font = fr.title_l.get_theme_font("font")
			var tw: float = f.get_string_size(fr.title_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fr.title_l.get_theme_font_size("font_size")).x
			var tr: Rect2 = fr.title_l.get_global_rect()
			var pill: Rect2 = main.cash_pill.get_global_rect()
			_ok(tw <= tr.size.x + 0.5 and tr.end.x <= pill.position.x and tr.position.y < pill.end.y, "%s: the app's name shows whole beside the cash (%.0f in %.0f, cash at %.0f)" % [said, tw, tr.size.x, pill.position.x])
	g.cash = was
	g.flush_changes()
	await _settle(0.4)


func _toasts() -> void:
	## A phone over My PC: a toast never covers a window's title bar (the
	## app's name) or the desktop's icons. Any build: a "Need £X more" toast goes
	## once the buy it was about goes through.
	kit.clear_passing()
	if not desk:
		var sp = await _open("speed")
		if sp != null:
			kit.toast("A test note")
			await _settle(0.8)
			var fr: Control = _top().frame
			var bar := Rect2(fr.global_position, Vector2(fr.size.x, fr.client_rect().position.y))
			var tr := _toast_rect()
			_ok(tr.size.y > 0.0 and not tr.intersects(bar) and fr.get_global_rect().encloses(tr), "a toast in an app sits under its title bar (%s, bar %s)" % [tr, bar])
			kit.clear_passing()
		await _home()
		main.open_pc("")
		await _settle(0.8)
		var dp = _top()
		if dp != null and dp.get("shell") != null:
			kit.toast("A test note")
			await _settle(0.8)
			var tr := _toast_rect()
			var hit := false
			for ic in dp.shell.icons.get_children():
				if (ic as Control).get_global_rect().intersects(tr):
					hit = true
			_ok(tr.size.y > 0.0 and not hit and tr.end.y <= dp.shell.taskbar.get_global_rect().position.y + 0.5, "a toast on the desktop sits above the taskbar, clear of the icons (%s)" % tr)
			kit.clear_passing()
	g.cash = 1.0e9
	g.pc["net"] = 0
	var app = await _open("speed")
	if app != null:
		kit.toast("Need %s more" % g.money_short(1000.0))
		await _settle(0.3)
		await _settle(0.6)
		await _click(app.buy_b)
		await _settle(0.3)
		var t = kit.get("_toast")
		var txt: String = String(t.get_meta("text", "")) if t != null and is_instance_valid(t) else ""
		_ok(g.net_level() == 1 and not txt.begins_with("Need "), "a stale \"Need more\" toast goes once the buy goes through (%s)" % txt)
	kit.clear_passing()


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


func _buttons_ok(where: String, n: Node, area: Rect2, need := true) -> void:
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
	_ok((seen > 0 or not need) and small.is_empty(), "%s: every button is at least %d units (%d checked) %s" % [where, int(MIN_CLICK if desk else MIN_TAP), seen, ", ".join(small)])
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
	g._pc_grant(["wallet", "miner"])   # the PC, and the Miner so the parts can be bought
	while kit.close_top():
		await _settle(0.2)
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
	# Its first moment a tap only skips (the tap that opened My PC, doubled,
	# opens nothing); after that the tap skips it and reaches the icon.
	for late in [false, true]:
		var good := false
		var opened := false
		for attempt in 3:
			bs = shell.boot()
			await process_frame
			var ic: Control = shell.icon("installer")
			if late:
				await create_timer(boot_s.HOLD_S + 0.15).timeout
			var t_click: float = bs.t
			await _click(ic)
			await _settle(0.6)
			opened = (shell.window_of("installer") != null) if desk else _top() != page
			good = not is_instance_valid(bs) and opened == late
			if desk:
				var w = shell.window_of("installer")
				if w != null:
					shell.close_window(w)
			elif _top() != page:
				main.pop()
				await _settle(0.6)
			if late or t_click < boot_s.HOLD_S:
				break   # (a slow frame let the early tap land late: try again)
		_ok(good, ("a tap after its first moment skips it and opens the app under it" if late else "a tap in its first moment only skips it") + " (opened %s)" % opened)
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
		# Every app of a landed step can be bought (Camera once said Coming soon).
		for a in Data.PC_APPS:
			var r: Dictionary = inst._rows.get(String(a["id"]), {})
			if r.is_empty() or int(a.get("step", 1)) > Data.PC_STEP or bool(a.get("builtin", false)):
				continue
			_ok((r["state"] as Label).text != "Coming soon", "%s (step %d) is not Coming soon" % [a["name"], int(a.get("step", 1))])
		var blocked := ""
		for rid in inst._rows:
			var rw: String = api.block_reason(String(rid))
			if rw != "" and not rw in ["Coming soon", "Installed", "Installing"]:
				blocked = String(rid)
				break
		var ed: Dictionary = inst._rows.get(blocked, {})
		var why: String = api.block_reason(blocked) if blocked != "" else ""
		_ok(why != "" and not ed.is_empty() and (ed["why"] as Label).is_visible_in_tree() and (ed["why"] as Label).text.begins_with(why) and not (ed["chip"] as Button).text.contains("·"),
			"an app that needs another first says so under its name, its price alone (%s; %s)" % [(ed["why"] as Label).text if not ed.is_empty() else "", (ed["chip"] as Button).text if not ed.is_empty() else ""])
		_ok(not notes.is_empty() and not (notes["why"] as Label).visible, "an app you can buy has no such line")
		if not notes.is_empty():
			await _click(notes["chip"])
			_ok(api.installing("notes") >= 0.0 or api.installed("notes"), "Buy starts the install")
			if api.installing("notes") >= 0.0:
				await _settle(0.3)
				_ok((notes["bar"] as Control).is_visible_in_tree(), "the install shows its bar")
				_ok(shell.icon("installer").progress >= 0.0, "and App Installer's desktop icon shows the download")
				_finish_installs()
			await _settle(0.5)
			inst.refresh_app()
			await _settle(0.4)
			_ok(api.installed("notes"), "the install finishes")
			_ok((notes["state"] as Label).text == "Installed", "the row then says Installed")
			_ok(shell.icon("notes") != null, "its icon lands on the desktop")
			await _settle(0.4)
			_ok(shell.icon("installer").progress < 0.0, "and the icon's bar goes")
	if not desk:
		var t = _top()
		if t != null and t.get("frame") != null:
			await _fills(t)
			_ok(not t.frame.close_b.is_visible_in_tree() and main.back_btn.is_visible_in_tree(), "an app has no close of its own on a phone: Back is in the bottom bar")
			await _click(main.back_btn)
			await _settle(0.6)
			_ok(_top() == page, "Back goes back to the desktop")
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
		_buttons_ok("Upload", _top(), _top().get_global_rect(), false)   # (nothing to press: Back is in the bottom bar)
		main.pop()
		await _settle(0.6)
	if desk:
		await _desk_windows(page)
		await _desk_windows2()
	else:
		# Bin, Notepad: open and fit too.
		for id in ["bin", "notes"]:
			if shell.icon(id) != null:
				await _click(shell.icon(id))
				await _settle(0.5)
				_ok(_app_of(id) != null, "%s opens" % id)
				_buttons_ok(id, _top(), _top().get_global_rect(), false)
				main.pop()
				await _settle(0.6)
		main.pop()
		await _settle(0.6)
		_ok(main._stack.is_empty(), "Back leaves the desktop")
	await _wiring()
	await _double_taps()
	await _lines()
	await _style()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _is(x, file: String) -> bool:
	## Class checks by script path (a class name here compiles before the autoloads).
	return x is Object and is_instance_valid(x) and x.get_script() != null and String(x.get_script().resource_path).ends_with("scripts/" + file)


func _top_app():
	## The open app: a phone's pushed app page, or the front window on My PC.
	if desk:
		var pcp = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
		if pcp == null or pcp.shell == null or pcp.shell.focused == null:
			return null
		return pcp.shell.focused.app
	var t = _top()
	return t.app if t != null and t.get("app") != null else null


func _card_h(n: Control) -> float:
	## How tall the card (panel) round this control is.
	var p: Node = n.get_parent()
	while p != null and not (p is PanelContainer):
		p = p.get_parent()
	return (p as Control).size.y if p != null else 9999.0


func _home() -> void:
	while kit.close_top():
		await _settle(0.2)
	main._clear_stack()
	if desk:
		var pcp = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
		if pcp != null and pcp.shell != null:
			for w in pcp.shell.windows():
				pcp.shell.close_window(w)
	main.set("_last_tab_ms", -100000)
	main.show_page(0)
	await _settle(0.5)
	main.set("_last_push_ms", -100000)


func _open(app: String):
	await _home()
	main.open_pc(app)
	await _settle(0.8)
	return _top_app()


func _wiring() -> void:
	## Helper D (1.7): the PC in the real game. Earn's card buys the PC and
	## opens it; every way in (open_pc) picks the buy screen, App Installer
	## at the app's row, or the app; Stocks and Coin Wallet host the Shares
	## and Crypto pages without doubled chrome and their detail pages work;
	## Crypto Miner shows the numbers the game pays; the old-miner refund
	## shows once on Earn; the Invest tab's cards open the apps; a reset PC
	## shows the buy screen again.
	await _home()
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.cash = 1.0e9
	g.open_business("shop", "Test Shop")
	g.flush_changes()
	await _settle(0.6)
	var earn = main._pages[0]
	earn.refresh()
	await _settle(0.4)
	var card = earn._pc_card
	_ok(card != null and card.is_visible_in_tree() and card.title_l.text == "Buy a PC" and card.chip.text == g.money_short(g.pc_price()), "Earn shows Buy a PC with its price (%s)" % (card.chip.text if card != null else "none"))
	if not desk:
		_ok(earn._pc_btn.visible, "the My PC glyph shows from the first company, before the PC is bought (a way in with no room for the card)")
		await _click(earn._pc_btn)
		await _settle(0.5)
		_ok(_is(_top(), "pc/pc_desktop_page.gd") and _top().buy_view != null, "before the PC is bought the glyph opens My PC's buy screen")
		await _home()
		earn.refresh()
		await _settle(0.4)
		_buttons_ok("Earn with the PC card", earn, earn.get_global_rect())
	var guide_s = load("res://scripts/guide.gd")
	var gd = guide_s.new()
	gd.main = main
	main.add_child(gd)
	await _settle(0.2)
	_ok(gd._target_rect("pc").size.x > 0.0, "the guide's Buy a PC step rings the card's chip")
	gd.queue_free()
	var paid: float = g.pc_price()
	var c0: float = g.cash
	await _click(card.chip)
	await _settle(0.8)
	_ok(g.pc_owned() and c0 - g.cash > paid - 100.0 and c0 - g.cash <= paid + 0.01, "its chip buys the PC for the price shown (owned %s, paid %s of %s)" % [g.pc_owned(), str(c0 - g.cash), str(paid)])
	var pcp = _top() if not desk else main._pages[main.SEC_PC]
	_ok(_is(pcp, "pc/pc_desktop_page.gd") and pcp.shell != null, "buying turns the PC on (My PC opens)")
	await _home()
	earn.refresh()
	await _settle(0.5)
	var gd2 = guide_s.new()
	gd2.main = main
	main.add_child(gd2)
	await _settle(0.2)
	_ok(gd2._target_rect("mypc").size.x > 0.0, "the guide's install-an-app step rings the way into My PC")
	gd2.queue_free()
	g.ui["guide_done"] = true
	if not desk:
		_ok(not card.visible and earn._pc_btn.visible, "then the card makes way for a My PC glyph at the top")
		await _click(earn._pc_btn)
		await _settle(0.6)
		_ok(_is(_top(), "pc/pc_desktop_page.gd"), "the glyph opens My PC")
	else:
		_ok(card.is_visible_in_tree() and card.title_l.text == "My PC", "a computer keeps the card as My PC")
	# Not installed: App Installer at the app's row.
	var inst = await _open("stocks")
	_ok(_is(inst, "pc/pc_installer.gd") and inst.focus == "stocks", "a way into Stocks without the app opens App Installer at it")
	if desk and inst != null:
		_ok(main._current == main.SEC_PC and main._pages[main.SEC_PC].shell.window_of("installer").size.x > 300.0, "a computer opens it as a full window on the My PC section")
	# A share's page opened from a link: Buy says why and goes to the app.
	await _home()
	main.push(load("res://scripts/asset_detail.gd").new("share", "NRV"))
	await _settle(0.6)
	var ad = main._stack.back() if not main._stack.is_empty() else null
	if _is(ad, "asset_detail.gd"):
		ad._on_buy()
		await _settle(0.8)
		var ia = _top_app()
		_ok(not kit.has_open() and _is(ia, "pc/pc_installer.gd") and ia.focus == "stocks", "Buy on a share without Stocks opens App Installer at Stocks")
	# The apps.
	g._pc_grant(["stocks", "wallet", "miner"])
	g.buy_asset("share", "NRV", 5000.0)
	g.buy_asset("coin", "BTC", 5000.0)
	var st = await _open("stocks")
	var sp = st.hosted_page() if st != null else null
	_ok(sp != null and sp.has_meta("hosted") and (sp.get("only") == 0 or sp.get("kind") == "share"), "Stocks hosts the Shares page")
	if sp != null and not desk:
		_ok(not sp._seg.visible and (sp._title_label == null or not sp._title_label.visible), "hosted on a phone: no tabs, no big title")
		_ok(sp._margin.get_theme_constant("margin_bottom") <= 16 and sp.body.get_child(0).custom_minimum_size.y <= 8.0, "hosted on a phone: no top gap or room for the tab bar")
		_buttons_ok("Stocks", _top(), _top().get_global_rect())
		for sz in [Vector2i(320, 568), Vector2i(844, 390)]:
			root.size = sz
			await _settle(0.6)
			sp.refresh()
			await _settle(0.3)
			var cut: Array = []
			for sym in sp._share_rows:
				var rr = sp._share_rows[sym]
				if rr.is_visible_in_tree() and rr.sub_l.visible:
					var fnt: Font = rr.sub_l.get_theme_font("font")
					if fnt.get_string_size(rr.sub_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, rr.sub_l.get_theme_font_size("font_size")).x > rr.sub_l.size.x + 0.5:
						cut.append("%s '%s' %d > %d" % [sym, rr.sub_l.text, int(fnt.get_string_size(rr.sub_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, rr.sub_l.get_theme_font_size("font_size")).x), int(rr.sub_l.size.x)])
			_ok(cut.is_empty(), "Stocks market rows are never cut with ... at %dx%d %s" % [sz.x, sz.y, str(cut.slice(0, 2))])
		root.size = Vector2i(390, 844)
		await _settle(0.6)
		var r: Control = sp._share_rows["NRV"]
		sp.scroll.ensure_control_visible(r)
		await _settle(0.3)
		await _click(r)
		await _settle(0.7)
		_ok(_is(_top(), "asset_detail.gd") and _top().sym == "NRV", "a share row opens its page over the app")
		_top()._on_buy()
		await _settle(0.5)
		_ok(kit.has_open(), "its Buy opens the trade sheet")
		kit.close_top()
		await _settle(0.4)
		main.pop()
		await _settle(0.6)
		_ok(_top() != null and _top().get("app") == st, "Back from it returns to Stocks")
	elif sp != null:
		_ok(sp._title_label == null or not sp._title_label.visible, "hosted on a computer: the window's title bar is the title")
		var win = main._pages[main.SEC_PC].shell.window_of("stocks")
		_ok(win != null and win.size.x >= minf(900.0, main._pages[main.SEC_PC].shell.layer.size.x - 40.0), "Stocks opens wide (%s)" % (str(win.size) if win != null else "none"))
		# A laptop's window (1024x640) is one column: the cue shows, where the Market list is; room for two columns and it goes.
		root.size = Vector2i(1024, 640)
		await _settle(0.8)
		var one: bool = sp._content_w() < sp.TWO_MIN
		_ok(one and sp._mkt_cue != null and sp._mkt_cue.is_visible_in_tree() and sp._mkt_cue.get_global_rect().end.y < sp._mkt.global_position.y and sp.scroll.get_global_rect().encloses(sp._mkt_cue.get_global_rect()), "a one-column Stocks window says where the Market list is, in sight above it (content %d wide)" % int(sp._content_w()))
		_ok(sp._chart_p.header_right.is_ancestor_of(sp._mkt_cue) and sp.scroll.get_global_rect().encloses(sp._c_buy.get_global_rect()) and sp.scroll.get_global_rect().encloses(sp._c_sell.get_global_rect()), "with no empty band over the chart, and Buy and Sell in sight without a scroll")
		sp._mkt_cue.pressed.emit()
		await _settle(0.3)
		_ok(sp.scroll.scroll_vertical > 0 or sp._mkt.get_global_rect().position.y < sp.scroll.get_global_rect().end.y, "and the cue goes to it")
		root.size = Vector2i(1440, 900)
		await _settle(0.8)
		sp.scroll.scroll_vertical = 0
		sp._details("NRV")
		await _settle(0.7)
		var insp = main._stack.back() if not main._stack.is_empty() else null
		_ok(_is(insp, "asset_detail.gd") and insp.get_parent().name == "DetailPane", "a share's details open in the inspector beside My PC")
		_ok(not sp.header.visible and sp._mkt.header_right.is_ancestor_of(sp._all_news) and sp._all_news.is_visible_in_tree() and (sp._mkt_cue == null or not sp._mkt_cue.visible), "Stocks has no empty strip on top: All news sits by the Market, and no way down to a list already in view")
		var lay: Control = main._pages[main.SEC_PC].shell.layer
		_ok(win != null and lay.get_global_rect().grow(0.5).encloses(win.close_b.get_global_rect()), "with the inspector open the Stocks window's close button stays on the desktop")
	var wa = await _open("wallet")
	var wp = wa.hosted_page() if wa != null else null
	_ok(wp != null and (wp.get("only") == 2 or wp.get("kind") == "coin"), "Coin Wallet hosts the Crypto page")
	if wp != null:
		# The news card shows crypto mood and price alert lines too (helper G's check).
		g.news.append({"text": "Sam's test: a bull run starts", "sym": "", "pct": 0.0, "mood": "bull", "t": g.now()})
		g.counters["news_total"] = int(g.counters.get("news_total", 0)) + 1
		wp.refresh()
		await _settle(0.3)
		var mood_ok := false
		if desk:
			mood_ok = wp._dk_news.visible and wp._dk_news_t.get("rows") != null
			for k in 4:
				var hl = wp._dk_leads.get("nh:%d" % k, null)
				mood_ok = mood_ok or (hl != null and hl.text.contains("a bull run starts"))
			mood_ok = mood_ok and wp._dk_news.visible
		else:
			var nr = wp._news_rows[wp._news_rows.size() - 1]
			mood_ok = nr.get_parent().visible and nr.title_l.text.contains("a bull run starts")
		_ok(mood_ok, "the Coin Wallet's news card shows a crypto mood line")
		g.news.append({"text": "Sam's test: BTC over its alert", "sym": "BTC", "pct": 0.0, "alert": true, "above": true, "t": g.now()})
		g.counters["news_total"] = int(g.counters.get("news_total", 0)) + 1
		wp.refresh()
		await _settle(0.3)
		var al_ok := false
		if desk:
			var hl0 = wp._dk_leads.get("nh:0", null)
			al_ok = wp._dk_news.visible and hl0 != null and hl0.text.contains("over its alert")
		else:
			var nr2 = wp._news_rows[wp._news_rows.size() - 1]
			al_ok = nr2.get_parent().visible and nr2.title_l.text.contains("over its alert") and nr2.value_l.text == "Alert"
		_ok(al_ok, "and a price alert line")
	if wp != null and not desk:
		_buttons_ok("Coin Wallet", _top(), _top().get_global_rect())
		wp.scroll.ensure_control_visible(wp._coin_rows["BTC"])
		await _settle(0.3)
		await _click(wp._coin_rows["BTC"])
		await _settle(0.7)
		_ok(_is(_top(), "asset_detail.gd") and _top().kind == "coin", "a coin row opens its page over the app")
		if _is(_top(), "asset_detail.gd"):
			_top()._on_stake()
			await _settle(0.5)
			_ok(kit.has_open(), "locking (staking) opens from it")
			kit.close_top()
			await _settle(0.3)
			_top()._on_convert()
			await _settle(0.5)
			_ok(kit.has_open(), "convert opens from it")
			kit.close_top()
			await _settle(0.3)
	# Crypto Miner.
	g.set_mine_target("BTC")
	g.buy_part("gpu")
	g.buy_part("gpu")
	var mn = await _open("miner")
	_ok(_is(mn, "pc/pc_miner.gd"), "Crypto Miner opens its mining room")
	if _is(mn, "pc/pc_miner.gd"):
		mn.refresh_app()
		_ok(mn.figs["hash"].text == mn.hash_text(g.mine_hashrate()) and mn.figs["net"].text == load("res://scripts/ui.gd").per_h(g.mine_net_h()), "the Miner shows the hash rate and what it pays (%s, %s)" % [mn.figs["hash"].text, mn.figs["net"].text])
		_ok(g.mine_power_cost_h() > 0.0 and mn.figs["power"].text.contains(g.money_short(g.mine_power_cost_h())), "and the power taken off (%s)" % mn.figs["power"].text)
		_ok(mn.room.cards == g.rigs_total() and mn.room.on, "its room shows every card at work (%d)" % mn.room.cards)
		var had := str(g.coins)
		var b0: int = mn.get_script().blocks
		mn._on_block()
		_ok(str(g.coins) == had, "a block found is only a picture (pays nothing)")
		mn.refresh_app()
		_ok(mn.get_script().blocks == b0 + 1 and mn.blocks_l.text.contains(str(b0 + 1)), "and moves the counter (%s)" % mn.blocks_l.text)
		# 1.13: what is only good to know waits under Details.
		_ok(mn.figs["net"].is_visible_in_tree() and mn.figs["heat"].is_visible_in_tree() and not mn.figs["hash"].is_visible_in_tree() and not mn.halve_l.is_visible_in_tree(), "the Miner shows what you get and the heat; the rest waits")
		mn.scroll.ensure_control_visible(mn.more_b)
		await _settle(0.2)
		await _click(mn.more_b)
		await _settle(0.2)
		_ok(mn.figs["hash"].is_visible_in_tree() and mn.figs["power"].is_visible_in_tree() and mn.blocks_l.is_visible_in_tree() and mn.halve_l.is_visible_in_tree() and mn.halve_l.text == mn.halving_text() and mn.more_b.text == "Less", "Details opens the hash rate, the power and the halving (%s)" % mn.halve_l.text)
		await _click(mn.more_b)
		await _settle(0.2)
		_ok(not mn.halve_l.is_visible_in_tree(), "and Less folds them away")
		var was: bool = g.mine_autosell
		mn.scroll.ensure_control_visible(mn.autosell)
		await _settle(0.2)
		await _click(mn.autosell)
		await _settle(0.4)
		mn.refresh_app()
		_ok(g.mine_autosell != was and mn.figs["net"].text == load("res://scripts/ui.gd").per_h(g.mine_net_h()), "Auto-sell switches and the pay follows (%s)" % mn.figs["net"].text)
		mn.scroll.ensure_control_visible(mn.change_b)
		await _settle(0.2)
		await _click(mn.change_b)
		await _settle(0.4)
		_ok(kit.has_open(), "Change lists the coins")
		var eth_row = null
		if kit.has_open():
			for r in kit._stack.back()["root"].find_children("*", "Button", true, false):
				if r.get("title_l") != null and r.title_l.text == String(Data.coin("ETH")[1]):
					eth_row = r
		var found_eth: bool = eth_row != null
		if found_eth:
			await _click(eth_row)
			await _settle(0.5)
		_ok(found_eth and g.mine_target == "ETH", "a tap on a coin in the list mines it (%s)" % g.mine_target)
		while kit.close_top():
			await _settle(0.2)
		mn.refresh_app()
		_ok(mn.coin_title.text.contains(String(Data.coin("ETH")[1])), "the Miner names the coin it digs")
		if not desk:
			_buttons_ok("Crypto Miner", _top(), _top().get_global_rect())
		mn.scroll.ensure_control_visible(mn.parts_b)
		await _settle(0.2)
		await _click(mn.parts_b)
		await _settle(0.6)
		_ok(_is(_top_app(), "pc/pc_computer.gd"), "Upgrade parts opens My Computer (%s)" % str(_top_app()))
		mn.refresh_app()
		_ok(mn.payback_l.visible == not is_inf(g.miner_payback_h()) and (is_inf(g.miner_payback_h()) or mn.payback_l.text.contains("pays back in " + load("res://scripts/ui.gd").dur(g.miner_payback_h() * 3600.0))), "the Miner says when the next card pays back (%s, %s h)" % [mn.payback_l.text, g.miner_payback_h()])
		var keep_m: Dictionary = g.miners.duplicate()
		g.miners = {"n": 0, "hash": 0.0}
		g.recalc()
		mn.refresh_app()
		_ok(not is_inf(g.miner_payback_h()) and mn.payback_l.visible and mn.payback_l.text == mn.payback_text() and mn.payback_l.text.contains("pays back in"), "a first card shows its payback (%s, %s h)" % [mn.payback_l.text, g.miner_payback_h()])
		g.miners = keep_m
		g.recalc()
		g.miners["hash"] = 1.0e30
		mn.refresh_app()
		_ok(mn.why_text() != "" and mn.why_l.visible, "a capped Miner says why (%s)" % mn.why_l.text)
		g.miners["hash"] = 0.0
		g.recalc()
	# The Invest tab's cards (a phone) and Invest on a computer.
	await _home()
	if not desk:
		main.show_page(2)
		await _settle(0.5)
		var ip = main.page(2)
		ip._seg.select(0, true)
		await _settle(0.4)
		var ob: Button = ip._pc_cards[0]["btn"]
		_ok(ob.is_visible_in_tree() and ob.text == "Open in My PC", "the Invest tab's Shares card says Open in My PC")
		var ml: Control = ip._pc_cards[0]["list"]
		ml.visible = false   # its rows run past the screen edge (scrolling); the card is checked alone
		_buttons_ok("Invest tab card", ip, ip.get_global_rect())
		ml.visible = true
		# The market is listed right on the phone's Invest tab once Stocks is installed.
		_ok(g.app_installed("stocks") and ml.is_visible_in_tree(), "the Invest tab lists the shares once Stocks is installed")
		var nrows := 0
		for sym in ip._pc_cards[0]["rows"]:
			var mrow: Row = ip._pc_cards[0]["rows"][sym]
			nrows += 1 if mrow.is_visible_in_tree() and mrow.title_l.text != "" else 0
		_ok(nrows == Data.STOCKS.size(), "every share has a priced row there (%d)" % nrows)
		var first_sym: String = Data.STOCKS[0][0]
		ip._pc_cards[0]["rows"][first_sym].pressed.emit()
		await _settle(0.5)
		_ok(_top() is AssetDetail, "a row opens the share's trade page")
		main.show_page(2)
		await _settle(0.3)
		await _click(ob)
		await _settle(0.7)
		_ok(_top_app() != null and _top_app().app_id == "stocks", "it opens Stocks")
		await _home()
		main.show_page(2)
		ip._seg.select(2, true)
		await _settle(0.7)
		# 1.13: with its app on the PC a card is a caption, a figure and one button; its My PC row is for before that.
		_ok(ip._pc_cards[2]["row"].is_visible_in_tree() != g.app_installed("wallet"), "the card's My PC row shows only while its app is missing")
		_ok(ip._pc_cards[2]["btn"].text == "Open in My PC" and _card_h(ip._pc_cards[2]["btn"]) < 170.0, "Coin Wallet's card is short, so the coins come sooner (%d high)" % int(_card_h(ip._pc_cards[2]["btn"])))
		var apps_was: Dictionary = (g.pc["apps"] as Dictionary).duplicate(true)
		(g.pc["apps"] as Dictionary).erase("wallet")
		ip.refresh()
		await _settle(0.3)
		await _click(ip._pc_cards[2]["row"])
		await _settle(0.7)
		_ok(_is(_top(), "pc/pc_desktop_page.gd"), "the My PC row opens the desktop")
		g.pc["apps"] = apps_was
		# B11: buying the PC from an Invest card opens My PC, as Earn does.
		var keep_pc: Dictionary = g.pc.duplicate(true)
		g.pc["owned"] = false
		g.cash = maxf(g.cash, g.pc_price() * 2.0)
		await _home()
		main.show_page(2)
		ip._seg.select(0, true)
		await _settle(0.4)
		ip._on_pc_card(0, ip._pc_cards[0]["btn"])
		await _settle(0.7)
		_ok(g.pc_owned() and _is(_top(), "pc/pc_desktop_page.gd"), "buying the PC from Invest opens My PC")
		g.pc = keep_pc
		await _home()
	else:
		g.ui["invest_tab"] = 0
		main.show_page(2)
		await _settle(0.4)
		_ok(main._current == main.SEC_PC, "Invest (a goal's link) opens My PC on a computer")
		g.ui["invest_tab"] = 1
		main.show_page(2)
		await _settle(0.4)
		_ok(main._current == main.SEC_PROPERTY, "and Property when that was last")
	# The old miners' refund: once, on Earn, never a pop-up.
	await _home()
	g.pc["refund"] = 12345.0
	g.pc["refund_seen"] = false
	if not desk:
		# A phone: the away card tells it (the first thing on Earn, and it
		# always has room), among its notes or alone.
		g.away_unseen = true
		g.away_parts = {"videos": 2500.0}
		earn.refresh()
		await _settle(0.5)
		_ok(not card.visible and earn._away.visible and earn._away_body.text.contains(earn.refund_line(12345.0)), "the away card's face tells the refund (%s)" % earn._away_body.text.replace("\n", " / "))
		_ok(earn.away_details().contains("Videos " + g.money_short(2500.0)), "and Details what videos earned while away")
		await _click(earn._away_btn)
		await _settle(0.4)
		_ok(g.pc_refund() == 0.0, "its button marks the refund seen")
		g.away_parts = {}
		g.pc["refund_seen"] = false
		g.away_unseen = false
		earn.refresh()
		await _settle(0.5)
		_ok(not kit.has_open() and earn._away.visible and earn._away_body.text.contains(g.money_short(12345.0)) and not card.visible, "with no time away the card shows the refund alone (%s)" % earn._away_body.text)
		await _click(earn._away_btn)
		await _settle(0.4)
		earn.refresh()
		await _settle(0.4)
		_ok(g.pc_refund() == 0.0 and (not earn._away.visible or earn._away_kept), "Got it marks it seen and the card goes (or stays as the kept buy offer)")
	else:
		g.away_unseen = false
		earn.refresh()
		await _settle(0.5)
		_ok(not kit.has_open() and card.is_visible_in_tree() and card.title_l.text == "Your old miners were refunded: " + g.money_short(12345.0), "the refund shows once on Earn's card (%s)" % card.title_l.text)
		await _click(card.chip)
		await _settle(0.4)
		earn.refresh()
		await _settle(0.4)
		_ok(g.pc_refund() == 0.0 and bool(g.pc.get("refund_seen", false)) and not card.title_l.text.begins_with("Your old miners"), "Got it marks it seen")
	# A reset PC (a rebirth) shows the buy screen again.
	main.open_pc("")
	await _settle(0.8)
	var dp = main._pages[main.SEC_PC] if desk else _top()
	g.reset_game(true)   # a real reset (as a rebirth: the PC goes), no pc_changed
	g.unlock_all()   # C1: a rebirth keeps what was open (the PC with it), a reset does not
	g.ui["guide_done"] = true
	g.cash = 1.0e9
	g.flush_changes()
	await _settle(0.8)
	_ok(_is(dp, "pc/pc_desktop_page.gd") and dp.shell == null and dp.buy_view != null, "after a reset, the open My PC shows the buy screen")
	if _is(dp, "pc/pc_desktop_page.gd") and dp.buy_b != null:
		await _click(dp.buy_b)
		await _settle(0.6)
		_ok(g.pc_owned() and dp.shell != null, "and its Buy turns the PC on")
	await _home()


func _finish_installs() -> void:
	## Downloads move on paid time only: jump ahead.
	g._tick_installs(1.0e6)


func _desk_windows2() -> void:
	## 1.7 play-test fixes for the PC's windows: a new window lands right of
	## the icons and never 8 px from another (D6); six and more fit the
	## taskbar (D4); a window wholly under others sleeps (D11); the game
	## window shrinking keeps every window, close button and all, on the
	## desktop, and growing again gives them back their size (D2, D3); Space
	## is a mini-game's only while its window is in front and nothing is
	## typed (D5); Esc with every window minimised leaves My PC (D9); a toast
	## sits above the taskbar (D10).
	g._pc_grant(["stocks", "wallet", "miner"])
	var page = load("res://scripts/pc/pc_desktop_page.gd").new()
	page.set_meta("desk_full", true)
	await _push(page)
	var shell = page.shell
	await _settle(0.3)
	shell.open_app("notes")
	await _settle(0.3)
	var n = shell.window_of("notes")
	_ok(n != null and n.position.x >= shell.icons_right(), "a new window starts right of the desktop icons (x %d, icons end %d)" % [int(n.position.x) if n != null else -1, int(shell.icons_right())])
	for id in ["installer", "computer", "bin", "speed", "stocks", "wallet", "miner"]:
		shell.open_app(id)
		await _settle(0.15)
	var ws: Array = shell.windows()
	var close := 99999.0
	for i in ws.size():
		for j in range(i + 1, ws.size()):
			close = minf(close, (ws[i].position as Vector2).distance_to(ws[j].position))
	_ok(ws.size() == 8 and close >= 20.0, "eight windows, no two corners closer than 20 px (%d)" % int(close))
	var tb = shell.taskbar
	var last_end := 0.0
	for w in ws:
		var b: Control = tb.window_button(w)
		last_end = maxf(last_end, b.get_global_rect().end.x)
	_ok(last_end <= tb._tray.get_global_rect().position.x + 0.5, "the taskbar's buttons shrink to fit (%d before the tray at %d)" % [int(last_end), int(tb._tray.get_global_rect().position.x)])
	var bw: float = tb.window_button(ws[0]).size.x
	_ok(bw >= tb.WIN_BTN_MIN and bw < tb.WIN_BTN_W, "evenly, each %d wide" % int(bw))
	# D11: Notepad wholly under the big Stocks window sleeps; in front, wakes.
	var st = shell.window_of("stocks")
	shell.focus_window(st)
	st.move_to(n.position - Vector2(8, 8))
	await _settle(0.1)
	var under: bool = Rect2(st.position, st.size).encloses(Rect2(n.position, n.size))
	_ok(under and n.covered and not n.app.visible, "a window wholly under another sleeps (its app hidden, no refreshes)")
	shell.focus_window(n)
	await _settle(0.1)
	_ok(not n.covered and n.app.visible, "brought to the front, it wakes")
	shell.minimise(n)
	await _settle(0.05)
	_ok(not n.covered, "a minimised window is not counted as covered (it is hidden anyway)")
	shell.restore(n)
	# D2, D3: the game window shrinks, then grows back.
	var want: Dictionary = {}
	for w in ws:
		want[w] = shell._window_size(w.app)
	root.size = Vector2i(1024, 640)
	await _settle(0.5)
	var lay := Rect2(Vector2.ZERO, shell.layer.size).grow(0.5)
	var out := 0
	var close_out := 0
	for w in ws:
		if not lay.encloses(Rect2(w.position, w.size)):
			out += 1
		if not shell.layer.get_global_rect().grow(0.5).encloses(w.close_b.get_global_rect()):
			close_out += 1
	_ok(out == 0 and close_out == 0, "a smaller game window keeps every window on the desktop (%d off) with its close button showing (%d hidden)" % [out, close_out])
	root.size = Vector2i(1440, 900)
	await _settle(0.5)
	var small := 0
	for w in ws:
		if (w.size - shell._window_size(w.app)).length() > 1.0 or (w.size - (want[w] as Vector2)).length() > 1.0:
			small += 1
	_ok(small == 0, "growing back gives every window its size again (%d still small)" % small)
	# D5: Space in a camera game only while its window is in front.
	var mg = load("res://scripts/pc/minigames/perfect_take.gd").new()
	mg.manual = true
	mg.sound_hook = func(_n: String) -> void: pass
	mg.size = Vector2(360, 340)
	n.app.add_child(mg)
	mg.setup(false, 0.0)
	mg.start()
	for i in 220:
		mg.advance(1.0 / 60.0)   # past the 3-2-1 and the start guard
	shell.focus_window(shell.window_of("bin"))
	await _settle(0.05)
	var k0: int = mg.results.size()
	await _key(KEY_SPACE)
	_ok(mg.playing() and mg.results.size() == k0, "Space typed with another window in front is not the game's")
	shell.focus_window(n)
	var le := LineEdit.new()
	n.app.add_child(le)
	le.grab_focus()
	await _settle(0.05)
	await _key(KEY_SPACE)
	_ok(mg.results.size() == k0, "nor while a text box has the keys")
	le.queue_free()
	await _settle(0.05)
	await _key(KEY_SPACE)
	_ok(mg.results.size() == k0 + 1, "in front with nothing typed, Space is the game's tap")
	mg.queue_free()
	# D10: a toast over My PC sits above the taskbar.
	kit.toast("A note over the desktop")
	for i in 40:   # after any toast still showing
		if kit._toast != null and is_instance_valid(kit._toast) and String(kit._toast.get_meta("text", "")) == "A note over the desktop":
			break
		await _settle(0.25)
	await _settle(0.6)
	var pill: Control = kit._toast
	_ok(pill != null and pill.get_global_rect().end.y <= tb.get_global_rect().position.y + 0.5, "a toast sits above the taskbar's clock and heat")
	# D9: every window minimised, Esc leaves My PC.
	for w in shell.windows():
		shell.minimise(w)
	await _settle(0.1)
	await _key(KEY_ESCAPE)
	await _settle(0.3)
	_ok(main._stack.is_empty(), "with every window minimised, Esc leaves My PC")
	main.show_page(main.SEC_PC)
	await _settle(0.5)
	var sp = main._pages[main.SEC_PC]
	sp.shell.open_app("notes")
	await _settle(0.3)
	for w in sp.shell.windows():
		sp.shell.minimise(w)
	main.set("_last_tab_ms", -100000)
	await _key(KEY_ESCAPE)
	await _settle(0.5)
	_ok(main._current == 0, "and the My PC section goes back to Earn (section %d)" % main._current)
	for w in sp.shell.windows():
		sp.shell.close_window(w)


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
	# Stocks hosts the game's own Shares page inside its window.
	g._pc_grant(["stocks"])
	shell.open_app("stocks")
	await _settle(0.4)
	var sw = shell.window_of("stocks")
	var hp = sw.app.hosted_page() if sw != null else null
	_ok(hp != null and hp.has_meta("hosted") and sw.get_global_rect().encloses(hp.get_global_rect().grow(-1.0)), "an existing Page sits inside a window, marked hosted")
	await _key(KEY_ESCAPE)
	_ok(shell.windows().is_empty(), "Esc closed the hosted window")
	await _key(KEY_ESCAPE)
	_ok(main._stack.is_empty(), "with no window open, Esc leaves My PC")


# ---- 1.8 part 6: make the PC yours -------------------------------------------

var st   # PcStyle (by path)


func _shell():
	## My PC's desktop, with no window open.
	await _home()
	main.open_pc("")
	await _settle(0.8)
	var pg = main._pages[main.SEC_PC] if desk else _top()
	if pg == null or pg.get("shell") == null or pg.shell == null:
		return null
	if pg.shell.boot_screen != null and is_instance_valid(pg.shell.boot_screen):
		pg.shell.boot_screen.queue_free()
		await _settle(0.2)
	return pg.shell


func _no_overlap(sh) -> bool:
	var rs: Array = []
	for id in sh._shown_ids:
		var b: Control = sh.icon(id)
		var r := Rect2(b.position, b.size)
		if not Rect2(Vector2.ZERO, sh.icons.size).grow(0.5).encloses(r):
			return false
		for q in rs:
			if (q as Rect2).grow(-0.5).intersects(r):
				return false
		rs.append(r)
	return true


func _style() -> void:
	st = load("res://scripts/pc/pc_style.gd")
	for k in ["pc_walls", "pc_wall", "pc_accent", "pc_icons_m", "pc_icons_d", "pc_win", "pc_max"]:
		g.ui.erase(k)
	g._pc_grant(["notes", "speed", "stocks", "wallet", "miner", "camera", "editor", "tube", "mail"])
	g.cash = 1.0e12
	var sh = await _shell()
	_ok(sh != null and sh.icon("personalise") != null and sh.icon("personalise").is_visible_in_tree(), "Personalise is on the desktop, built in")
	_ok(sh != null and sh.wall.id == "dusk", "the first wallpaper is City at dusk, as before")
	var app = await _open("personalise")
	_ok(app != null and app.get_script().resource_path.ends_with("pc_personalise.gd"), "Personalise opens")
	if app == null:
		return
	if not desk:
		_buttons_ok("Personalise", _top(), _top().get_global_rect())
	# Free wallpapers just apply.
	_ok(st.owned("plain") and st.price("plain") == 0.0 and app._cards["plain"]["chip"].text == "Use", "a free wallpaper says Use")
	var c0: float = g.cash
	app.scroll.ensure_control_visible(app._cards["plain"]["chip"])
	await _settle(0.6)
	await _click(app._cards["plain"]["chip"])
	_ok(st.current() == "plain" and g.cash == c0 and app._cards["plain"]["chip"].text == "In use", "Use puts it up, free")
	# A paid one: the chip shows the price Buy pays.
	var id := "harbour"
	var chip: Button = app._cards[id]["chip"]
	app.refresh_app()
	var p: float = st.price(id)
	_ok(p == float(Data.pc_wallpaper(id)["price"]) and chip.text == g.money_short(p), "a wallpaper's chip shows its price (%s, %s)" % [chip.text, g.money_short(p)])
	var dearer := true
	for i in range(1, Data.PC_WALLPAPERS.size()):
		dearer = dearer and float(Data.PC_WALLPAPERS[i]["price"]) >= float(Data.PC_WALLPAPERS[i - 1]["price"])
	_ok(dearer, "fancier wallpapers cost more")
	app.scroll.ensure_control_visible(chip)
	await _settle(0.6)   # past the once-a-tap guard of the last tap
	c0 = g.cash
	await _click(chip)
	await _settle(0.2)
	_ok(st.owned(id) and st.current() == id and absf((c0 - g.cash) - p) < 0.01 + p * 1e-9, "Buy pays the price shown and puts it up (paid %s)" % g.money_short(c0 - g.cash))
	sh = main._pages[main.SEC_PC].shell if desk else null
	if desk:
		_ok(sh.wall.id == id, "the desktop shows it")
	# A double tap buys once.
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.ui["pc_walls"] = ["harbour"]
			app.refresh_app()
			var tc: Button = app._cards["towers"]["chip"]
			app.scroll.ensure_control_visible(tc)
			await _settle(0.6)
			var pt: float = st.price("towers")
			c0 = g.cash
			real = await _double_tap(tc, gap)
			ok = st.owned("towers") and absf((c0 - g.cash) - pt) < 0.01 + pt * 1e-9
			if real < ONCE_MS:
				break
		_ok(ok, "Personalise: a double tap %d ms apart buys one wallpaper (gap %d ms)" % [gap, real])
	# Short of cash: nothing is taken.
	g.cash = 10.0
	app.refresh_app()
	var nc: Button = app._cards["night"]["chip"]
	app.scroll.ensure_control_visible(nc)
	await _settle(0.6)
	await _click(nc)
	_ok(not st.owned("night") and g.cash == 10.0, "without the cash it says why and buys nothing")
	_ok(not st.buy("night", 0.0) and not st.buy("eclipse", st.price("eclipse")), "a buy at the wrong price or without the cash is refused")
	g.cash = 1.0e12
	# The taskbar's accent.
	var sw = app._swatches["felt"]
	app.scroll.ensure_control_visible(sw)
	await _settle(0.3)
	await _click(sw)
	_ok(st.accent() == "felt", "a swatch sets the taskbar's accent")
	# Kept by save and load, a backup code and a rebirth.
	g.save_game()
	var keep_ui: Dictionary = g.ui.duplicate(true)
	for k in ["pc_walls", "pc_wall", "pc_accent"]:
		g.ui.erase(k)
	g.load_game()
	_ok(st.owned("towers") and st.owned("harbour") and st.current() == "towers" and st.accent() == "felt", "save and load keep wallpapers and accent (%s)" % st.current())
	var code: String = g.backup_code()
	for k in ["pc_walls", "pc_wall", "pc_accent"]:
		g.ui.erase(k)
	var restored: bool = g.restore_code(code)
	_ok(restored and st.owned("towers") and st.current() == "towers" and st.accent() == "felt", "a backup code keeps them")
	g.ui.merge(keep_ui, false)
	await _icons()
	if desk:
		await _resize()
	# Last: a rebirth keeps them (bought cosmetics are yours), a reset doesn't.
	await _home()
	if desk:
		# Windows left up on the desktop, and off to Earn.
		g._pc_grant(["speed", "camera"])
		var wsh = await _shell()
		wsh.open_app("speed")
		wsh.open_app("camera")
		await _settle(0.4)
		main.set("_last_tab_ms", -100000)
		main.show_page(0)
		await _settle(0.4)
	g.cash = 1.0e13
	var got: int = g.do_rebirth()
	_ok(got > 0 and st.owned("towers") and st.current() == "towers" and st.accent() == "felt", "a rebirth keeps bought wallpapers and the accent")
	if desk:
		# The PC bought again from Earn, before My PC was looked at: the old
		# run's windows stayed up, for apps that weren't installed.
		g.cash = 1.0e13
		var bought: bool = g.buy_pc()
		g.flush_changes()
		main.set("_last_tab_ms", -100000)
		main.open_pc("")
		await _settle(0.8)
		var again = main._pages[main.SEC_PC].shell
		_ok(bought and again != null and again.windows().is_empty(), "a rebirth closes the PC's windows (%d left)" % (again.windows().size() if again != null else -1))
	g.reset_game(true)
	_ok(not st.owned("towers") and st.current() == "dusk" and st.accent() == "teal", "a reset starts afresh")


func _drag_icon(sh, id: String, to: Vector2, hold: bool) -> void:
	## A real press, (a phone: a hold with a little wobble,) and a drag to `to` (global).
	var b: Control = sh.icon(id)
	var p0: Vector2 = b.get_global_rect().get_center()
	_mouse(p0, true)
	await process_frame
	if hold:
		_move(p0 + Vector2(2, 1), Vector2(2, 1))
		await create_timer(0.62).timeout
		await process_frame
	var p := p0
	for i in 8:
		var q := p0.lerp(to, float(i + 1) / 8.0)
		_move(q, q - p)
		p = q
		await process_frame
	_mouse(p, false)
	await _settle(0.3)


func _icons() -> void:
	var sh = await _shell()
	if sh == null:
		_ok(false, "the desktop opens for the icon checks")
		return
	var key: String = st.icons_key()
	g.ui.erase(key)
	sh._sync_style()
	await _settle(0.1)
	var first: Dictionary = sh._cells.duplicate()
	var order_ok := true
	var gr: Vector2i = sh.icon_grid()
	for i in sh._shown_ids.size():
		order_ok = order_ok and sh.icon_cell_of(sh._shown_ids[i]) == Vector2i(i / gr.y, i % gr.y)
	_ok(order_ok and _no_overlap(sh), "with nothing moved the icons sit in order down the left, as before")
	# A free cell to move Bin to.
	var taken := {}
	for v in first.values():
		taken[v] = true
	var free := Vector2i(-1, -1)
	for x in range(gr.x - 1, -1, -1):
		for y in gr.y:
			if free.x < 0 and not taken.has(Vector2i(x, y)):
				free = Vector2i(x, y)
	var cell: Vector2 = sh.icon("bin").size
	var to: Vector2 = sh.icons.global_position + sh.cell_pos(free) + cell * 0.5
	var top0 = _top()
	await _drag_icon(sh, "bin", to, not desk)
	_ok(sh.icon_cell_of("bin") == free, "%s moves an icon to a free spot (%s, wanted %s)" % ["a drag" if desk else "a long press and a drag", sh.icon_cell_of("bin"), free])
	_ok(sh.window_of("bin") == null if desk else _top() == top0, "and the move opens nothing")
	_ok(_no_overlap(sh) and st.icons_moved(), "no icons overlap, and the spot is remembered")
	if not desk:
		# A swipe without the hold moves nothing.
		var c1: Vector2i = sh.icon_cell_of("computer")
		await _drag_icon(sh, "computer", sh.icons.global_position + sh.cell_pos(free) + Vector2(0, cell.y) + cell * 0.5, false)
		_ok(sh.icon_cell_of("computer") == c1, "a quick swipe on an icon (no hold) moves nothing")
	# Onto another icon: it lands on the nearest free cell instead.
	var inst_c: Vector2i = sh.icon_cell_of("installer")
	await _drag_icon(sh, "notes", sh.icons.global_position + sh.cell_pos(inst_c) + cell * 0.5, not desk)
	_ok(sh.icon_cell_of("installer") == inst_c and sh.icon_cell_of("notes") != inst_c and _no_overlap(sh), "dropped on another icon it takes the nearest free spot (%s)" % sh.icon_cell_of("notes"))
	# A wobbly tap still opens.
	await _click(sh.icon("bin"))
	await _settle(0.5)
	_ok(sh.window_of("bin") != null if desk else _top() != top0, "a tap on a moved icon still opens it")
	if not desk:
		main.pop()
		await _settle(0.5)
	# The game window changes size: a moved icon off the grid flows to a free spot.
	if desk:
		g.ui[key] = {"bin": [40, 40]}
		sh._sync_style()
		await _settle(0.1)
		_ok(_no_overlap(sh) and sh.icon_cell_of("bin").x < sh.icon_grid().x, "an icon remembered off the desktop comes back on it")
	# Tidy icons.
	var app = await _open("personalise")
	g.ui[key] = {"bin": [free.x, free.y]}
	app.refresh_app()
	app.scroll.ensure_control_visible(app.tidy_b)
	await _settle(0.3)
	_ok(not app.tidy_b.disabled, "Tidy icons is on once an icon has moved")
	await _click(app.tidy_b)
	_ok(not st.icons_moved(), "Tidy icons puts them back in order")
	sh = await _shell()
	var back := true
	for id in first:
		back = back and sh.icon_cell_of(id) == first[id]
	_ok(back, "and the desktop shows them in order again")


func _resize() -> void:
	var sh = await _shell()
	sh.open_app("notes")
	await _settle(0.3)
	var w = sh.window_of("notes")
	if w == null:
		_ok(false, "Notepad opens for the resize checks")
		return
	var room: Vector2 = sh.layer.size
	w.position = Vector2(300, 100)
	w.size = Vector2(500, 420)
	await _settle(0.1)
	# The right edge.
	var r0 := Rect2(w.position, w.size)
	var p: Vector2 = w.get_global_rect().position + Vector2(w.size.x - 2.0, w.size.y * 0.5)
	_mouse(p, true)
	await process_frame
	for i in 4:
		p += Vector2(20, 0)
		_move(p, Vector2(20, 0))
		await process_frame
	_mouse(p, false)
	await _settle(0.1)
	_ok(absf(w.size.x - (r0.size.x + 80.0)) < 1.0 and w.position == r0.position, "the right edge widens the window (%d)" % int(w.size.x))
	_ok(st.win_size("notes") == w.size, "and the size is remembered")
	# The left edge, far right: it stops at the least size and the right edge stays.
	r0 = Rect2(w.position, w.size)
	p = w.get_global_rect().position + Vector2(2.0, w.size.y * 0.5)
	_mouse(p, true)
	await process_frame
	for i in 6:
		p += Vector2(200, 0)
		_move(p, Vector2(200, 0))
		await process_frame
	_mouse(p, false)
	await _settle(0.1)
	_ok(absf(w.size.x - w.min_size().x) < 1.0 and absf(w.position.x + w.size.x - r0.end.x) < 1.0, "the left edge stops at the least size, the right edge stays (%d wide)" % int(w.size.x))
	# The grip, far out: never past the desktop.
	p = w.grip.get_global_rect().get_center()
	_mouse(p, true)
	await process_frame
	for i in 6:
		p += Vector2(400, 400)
		_move(p, Vector2(400, 400))
		await process_frame
	_mouse(p, false)
	await _settle(0.1)
	_ok(Rect2(Vector2.ZERO, room).grow(0.5).encloses(Rect2(w.position, w.size)) and w.position + w.size == room, "the grip resizes to the desktop's edge and no further (%s)" % Rect2(w.position, w.size))
	# Double-click the title: maximised, and back.
	var before := Rect2(w.position, w.size)
	var bar: Vector2 = w.get_global_rect().position + w.bar_rect().get_center() - Vector2(60, 0)
	for k in 2:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.double_click = k == 1
		e.position = bar
		e.global_position = bar
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(e, true)
		await process_frame
		_mouse(bar, false)
		await process_frame
	await _settle(0.1)
	_ok(w.maximised and w.position == Vector2.ZERO and w.size == room, "a double-click on the title maximises")
	# Back with a real double-click: a pixel or two of jitter between the clicks.
	bar = w.get_global_rect().position + w.bar_rect().get_center() - Vector2(60, 0)
	for k in 2:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.double_click = k == 1
		e.position = bar
		e.global_position = bar
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(e, true)
		await process_frame
		_move(bar + Vector2(2, 1), Vector2(2, 1))
		await process_frame
		_mouse(bar + Vector2(2, 1), false)
		await process_frame
	await _settle(0.1)
	_ok(not w.maximised and Rect2(w.position, w.size) == before, "a double-click with a little jitter puts it back (%s)" % Rect2(w.position, w.size))
	# Dragged by the title while maximised: it comes down to its own size and follows.
	w.set_max(true)
	await _settle(0.05)
	bar = w.get_global_rect().position + w.bar_rect().get_center() - Vector2(60, 0)
	_mouse(bar, true)
	await process_frame
	var q := bar
	for i in 5:
		q += Vector2(10, 20)
		_move(q, Vector2(10, 20))
		await process_frame
	_mouse(q, false)
	await _settle(0.1)
	_ok(not w.maximised and w.size == before.size and w.position.y > 0.0, "dragging a maximised window's title brings it down to its size")
	w.position = before.position
	# Remembered after a close: its size, and maximised.
	var sz: Vector2 = w.size
	sh.close_window(w)
	sh.open_app("notes")
	await _settle(0.3)
	w = sh.window_of("notes")
	_ok(w != null and w.size == sz, "a closed window opens again at its size (%s)" % (w.size if w != null else Vector2.ZERO))
	w.set_max(true)
	sh.close_window(w)
	sh.open_app("notes")
	await _settle(0.3)
	w = sh.window_of("notes")
	_ok(w != null and w.maximised, "and maximised when it was left maximised")
	w.set_max(false)
	sh.close_window(w)
	# Every app at its least size: nothing pressable outside its window.
	for id in ["stocks", "wallet", "miner", "camera", "editor", "tube", "mail", "installer", "computer", "personalise", "notes", "speed", "bin"]:
		if not g.app_installed(id):
			continue
		sh.open_app(id)
		await _settle(0.3)
		var aw = sh.window_of(id)
		if aw == null:
			_ok(false, "%s opens" % id)
			continue
		aw.position = Vector2(20, 20)
		aw.size = aw.min_size()
		await _settle(0.5)
		var wr: Rect2 = aw.get_global_rect()
		_fits_across(id, aw, wr)
		sh.close_window(aw)
	for k in ["pc_win", "pc_max"]:
		g.ui.erase(k)


func _fits_across(id: String, aw, wr: Rect2) -> void:
	## At its least size an app's content fits across its window: no column
	## wider than the window, and every pressable button showing sits inside
	## it (one in a scrolling list may be scrolled part out of view, top or
	## bottom, but never cut at the sides) and is big enough to click.
	var wide: Array = []
	for sc in aw.find_children("*", "ScrollContainer", true, false):
		var scc := sc as ScrollContainer
		if not scc.is_visible_in_tree() or scc.get_child_count() == 0:
			continue
		for ch in scc.get_children():
			if ch is Control and (ch as Control).visible and not (ch is ScrollBar) and (ch as Control).size.x > scc.size.x + 0.5:
				wide.append("%s %d in %d" % [ch.name, int((ch as Control).size.x), int(scc.size.x)])
	var out: Array = []
	var small: Array = []
	for c in aw.find_children("*", "BaseButton", true, false):
		var b := c as BaseButton
		if not b.is_visible_in_tree() or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := b.get_global_rect()
		var scrolled := false
		var sc = b.get_parent()
		while sc != null and sc != aw:
			if sc is ScrollContainer:
				scrolled = true
				break
			sc = sc.get_parent()
		if scrolled and not (sc as Control).get_global_rect().intersects(r):
			continue
		var inside := wr.grow(1.0).encloses(r) if not scrolled else (r.position.x >= wr.position.x - 1.0 and r.end.x <= wr.end.x + 1.0)
		if not inside:
			out.append("%s at %s" % [b.name, r])
		if minf(r.size.x, r.size.y) < MIN_CLICK - 0.5:
			small.append("%s %dx%d" % [b.name, int(r.size.x), int(r.size.y)])
	_ok(wide.is_empty() and out.is_empty() and small.is_empty(), "%s at its least size (%s): it fits across, nothing cut off %s %s %s" % [id, aw.size, ", ".join(wide), ", ".join(out), ", ".join(small)])
