extends SceneTree
## Fit test: opens every screen (and the main pop-ups) in a rich late-game
## state with long numbers, and fails if any text is cut off ("...") or
## anything sits outside the 390 px wide screen.
##   godot --headless --path game -s res://tests/fit_test.gd

var fails := 0
var main
var g
var problems: Array = []
var checked := 0
var land := false   # `-- land`: the same checks with the phone held sideways (844 x 390)
# Money states (1.11.5): `-- fresh` audits a new save at £0 (nothing unlocked,
# empty states); `-- cash=7.36e11` puts that much cash (and savings) into the
# rich game; `-- size=320x568` audits at another phone size in units.
var fresh := false
var cash_override := -1.0
var size_override := Vector2i.ZERO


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


func _audit(where: String) -> void:
	await create_timer(0.7).timeout
	# SOL_FIT_SHOTS=<dir> (run under xvfb-run, not --headless) saves each audited screen.
	var shots := OS.get_environment("SOL_FIT_SHOTS")
	if shots != "" and DisplayServer.get_name() != "headless":
		await process_frame
		root.get_texture().get_image().save_png(shots.path_join(where.validate_filename() + ".png"))
	var roots: Array = []
	if not main._stack.is_empty():
		roots.append(main._stack.back())
	else:
		roots.append(main._pages[main._current])
	var kit = root.get_node("Kit")
	if kit.has_open():
		roots = [kit._stack.back()["root"]]
	var view := root.get_visible_rect()
	var wide := view.size.x
	for rc in roots:
		for n in (rc as Node).find_children("*", "Label", true, false):
			var l := n as Label
			if not l.is_visible_in_tree() or l.text.strip_edges() == "" or l.modulate.a < 0.05:
				continue
			var r := l.get_global_rect()
			if r.size.x < 2.0:
				continue
			if not view.intersects(r):
				continue   # scrolled out of view vertically is fine
			if r.position.x < -1.0 or r.end.x > wide + 1.0:
				problems.append("%s: off screen '%s'" % [where, l.text.left(40)])
				continue
			if land and r.position.x < 84.0 - 1.0 and not kit.has_open():
				problems.append("%s: under the tab rail '%s'" % [where, l.text.left(40)])
				continue
			checked += 1
			if l.get_theme_font_size("font_size") < 13:
				problems.append("%s: text under 13 px (%d) '%s'" % [where, l.get_theme_font_size("font_size"), l.text.left(30)])
			if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
				continue
			var f: Font = l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if w > r.size.x + 1.5 and (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
				problems.append("%s: cut off '%s'" % [where, l.text.left(40)])
			elif w > r.size.x + 1.5 and r.position.x + w > wide + 1.0:
				problems.append("%s: spills off '%s'" % [where, l.text.left(40)])


func _run_fresh() -> void:
	## A new save at £0: only what a first-day player sees, with its empty states.
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.cash = 0.0
	g.streak_unseen = []
	g.away_unseen = false
	g.recalc()
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	for ti in 5:
		main.show_page(ti)
		await _audit("fresh tab %d" % ti)
	for path in ["res://scripts/start_business_page.gd", "res://scripts/settings_page.gd", "res://scripts/goals_page.gd",
			"res://scripts/stats_page.gd", "res://scripts/bank_page.gd", "res://scripts/achievements_page.gd",
			"res://scripts/rivals_page.gd", "res://scripts/records_page.gd", "res://scripts/news_page.gd"]:
		await _push(load(path).new(), "fresh " + path.get_file().get_basename())
	_ok(checked > 60, "the fresh audit looked at enough text (%d labels)" % checked)
	for p in problems:
		print("  ", p)
	_ok(problems.is_empty(), "a fresh save at £0: nothing is cut off or off screen (%d problems)" % problems.size())
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _push(p: Control, where: String) -> void:
	main.push(p)
	await create_timer(0.9).timeout
	await _audit(where)
	main.pop()
	await create_timer(0.6).timeout


func _run() -> void:
	g = root.get_node("Game")
	land = OS.get_cmdline_user_args().has("land")
	fresh = OS.get_cmdline_user_args().has("fresh")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("cash="):
			cash_override = float(a.substr(5))
		elif a.begins_with("size="):
			var p := a.substr(5).split("x")
			size_override = Vector2i(int(p[0]), int(p[1]))
	root.size = Vector2i(844, 390) if land else Vector2i(390, 844)   # the phone's screen in game units
	if size_override != Vector2i.ZERO:
		root.size = size_override
	g.reset_game(true)
	if fresh:
		await _run_fresh()
		return
	g.unlock_all()   # C1: everything open, as in a game past each unlock
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	g.ui["guide_done"] = true
	g.reduce_motion = true
	# A rich, late game: long names and big numbers everywhere.
	g.cash = 4.56789e15
	for b in Data.BUSINESSES:
		g.open_business(b["id"], Data.business(b["id"])["names"][0])
		g.biz[b["id"]]["units"] = g.capacity(b["id"]) - 3
		g.biz[b["id"]]["stage"] = 6
	g.hire_manager("shop")
	for s in Data.STOCKS:
		g.buy_asset("share", s[0], 3.3e11)
	for c in Data.COINS:
		g.buy_asset("coin", c[0], 3.3e11)
	for i in Data.PROPERTIES.size():
		g.buy_property(i)
	for nid in ["u_casino", "u_tables", "u_frontier", "u_isles", "u_relics"]:
		g.grant_node(nid)
	g.open_business("gaming", Data.GAMING["names"][1])   # the Casino company (the Sol Casino node opens it)
	g.biz["gaming"]["stage"] = 6
	g.biz["gaming"]["units"] = g.capacity("gaming") - 3
	g.rebirth["earned"] = 123456
	g.cash = 4.56789e15
	g.buy_chips(9.87654e12)
	g.deposit(1.23456e13)
	g.take_loan(g.loan_limit())
	g.buy_miner()
	if cash_override >= 0.0:
		g.cash = cash_override
		g.deposit(cash_override * 0.5)
		g.cash = cash_override
		g.total_earned = maxf(g.total_earned, cash_override * 3.0)
	g.streak_unseen = []
	g.away_unseen = false
	g.recalc()
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	for ti in 5:
		main.show_page(ti)
		await _audit("tab %d" % ti)
	var inv = main.page(2)
	for seg in 3:
		main.show_page(2)
		inv._seg.select(seg, true)
		await _audit("invest %d" % seg)
	for path_arg in [["res://scripts/business_detail.gd", "shop"], ["res://scripts/business_detail.gd", "space"], ["res://scripts/business_detail.gd", "gaming"],
			["res://scripts/start_business_page.gd", ""], ["res://scripts/settings_page.gd", ""],
			["res://scripts/goals_page.gd", ""], ["res://scripts/rebirth_page.gd", ""], ["res://scripts/stats_page.gd", ""],
			["res://scripts/bank_page.gd", ""], ["res://scripts/casino_page.gd", ""], ["res://scripts/achievements_page.gd", ""],
			["res://scripts/rivals_page.gd", ""], ["res://scripts/records_page.gd", ""], ["res://scripts/mergers_page.gd", ""], ["res://scripts/head_office_page.gd", ""], ["res://scripts/compare_page.gd", ""],
			["res://scripts/home_page.gd", ""], ["res://scripts/news_page.gd", ""],
			["res://scripts/slots_page.gd", "vault"], ["res://scripts/forge_page.gd", ""], ["res://scripts/roulette_page.gd", ""],
			["res://scripts/blackjack_page.gd", ""], ["res://scripts/video_poker_page.gd", ""], ["res://scripts/crash_page.gd", ""],
			["res://scripts/plinko_page.gd", ""], ["res://scripts/race_page.gd", ""], ["res://scripts/tower_page.gd", ""]]:
		if not ResourceLoader.exists(path_arg[0]):
			continue
		var pg = load(path_arg[0]).new(path_arg[1]) if path_arg[1] != "" else load(path_arg[0]).new()
		await _push(pg, path_arg[0].get_file().get_basename())
	# D3: a worn company shows its Service button; the condition row and the button must both fit the width.
	g.biz["shop"]["cond"] = 0.4
	g.biz["shop"]["svc"] = true
	g.recalc()
	var wd = load("res://scripts/business_detail.gd").new("shop")
	main.push(wd)
	await create_timer(0.9).timeout
	var vw := root.get_visible_rect().size.x
	var svc: Button = wd._service_btn
	var info: Control = wd.find_child("ConditionInfo", true, false)
	_ok(svc.is_visible_in_tree() and info != null, "the company page shows Service on a worn company")
	_ok(svc.get_global_rect().end.x <= vw + 1.0 and info.get_global_rect().end.x <= vw + 1.0 and svc.get_global_rect().position.x >= -1.0,
		"the condition row with Service fits the width (service ends at %.0f, row at %.0f, screen %.0f)" % [svc.get_global_rect().end.x, info.get_global_rect().end.x, vw])
	await _audit("company with Service")
	main.pop()
	await create_timer(0.6).timeout
	# 1.7: the PC's money apps (Shares and Crypto hosted in their windows, the Miner).
	for app in ["stocks", "wallet", "miner"]:
		await _push(PcAppPage.new(app), "app " + app)
		main.pop()
		await create_timer(0.5).timeout
	# 1.8: the Bot Trader, with money in: its link in Stocks, then Pip (1.9).
	g.buy_bot()
	g.buy_bot_up("strat")
	g.bot_deposit(g.bot_cap())
	g._bot_tick(7.0 * 3600.0)
	await _push(PcAppPage.new("stocks"), "app stocks with a bot")
	main.pop()
	await create_timer(0.5).timeout
	await _push(PcAppPage.new("pip"), "app pip")   # 1.9: the Bot Trader lives in Pip
	await _push(AssetDetail.new("share", "QSF"), "share QSF")
	await _push(AssetDetail.new("coin", "SHIB"), "coin SHIB")
	await _push(load("res://scripts/property_detail.gd").new(0), "property")
	await _push(ItemsPage.CollectionPage.new("jets"), "collection")
	# Pop-ups with the longest texts.
	for m in [["share", "QSF", "buy"], ["share", "QSF", "sell"], ["coin", "SHIB", "convert"], ["coin", "SHIB", "lock"],
			["chips", "", "chips_in"], ["bank", "", "bank_in"], ["bank", "", "bank_out"]]:
		TradeSheet.open(m[0], m[1], m[2])
		await _audit("sheet %s" % m[2])
		root.get_node("Kit").close_top()
		await create_timer(0.5).timeout
	# Self-check: a label that is far too long must be caught.
	var probe := UI.label("This line is far too long to ever fit on a phone screen at this size", 17, UI.TEXT)
	probe.clip_text = true
	probe.custom_minimum_size = Vector2(120, 0)
	main._pages[0].add_child(probe)
	main.show_page(0)
	var before := problems.size()
	await _audit("probe")
	_ok(problems.size() > before, "the audit catches a cut-off line")
	problems.resize(before)
	probe.queue_free()
	_ok(checked > 300, "the audit looked at enough text (%d labels)" % checked)
	for p in problems:
		print("  ", p)
	_ok(problems.is_empty(), "nothing is cut off or off screen (%d problems)" % problems.size())
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)
