extends SceneTree
## Fit test: opens every screen (and the main pop-ups) in a rich late-game
## state with long numbers, and fails if any text is cut off ("...") or
## anything sits outside the 390 px wide screen.
##   godot --headless --path game -s res://tests/fit_test.gd

# Pages owned by others whose lines below the fold are still cut at Extra text
# on 320 (found when the audit began to read what a list holds below the fold),
# their first screen is checked as before; take a page off
# this list when its owner has fixed it.
const BELOW_FOLD_LATER := ["compare_page"]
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
# `-- text=1.3` sets Settings > Text size (0.9, 1.0, 1.15, 1.3) before the game starts.
var text_override := 1.0
var only := ""   # `-- only=stocks`: just the screens whose name holds this (quick while fixing one)
var mid := false   # `-- mid`: a mid-game save instead of the rich late game


func _initialize() -> void:
	create_timer(600.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _audit(where: String) -> void:
	if only != "" and not where.contains(only):
		return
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
		_audit_buttons(where, rc as Node, view)
		if not _later(where):
			_audit_wide(where, rc as Node, wide - float(kit.right_inset), kit)
		for n in (rc as Node).find_children("*", "Label", true, false):
			var l := n as Label
			if not l.is_visible_in_tree() or l.text.strip_edges() == "" or l.modulate.a < 0.05:
				continue
			var r := l.get_global_rect()
			# A clipped wrapping label has no height of its own: its lines vanish.
			if not _later(where) and l.autowrap_mode != TextServer.AUTOWRAP_OFF and (l.clip_text or (r.size.y < 2.0 and r.size.x >= 2.0)):
				problems.append("%s: wrapping text clipped to nothing '%s'" % [where, l.text.left(40)])
			if r.size.x < 2.0:
				if l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.text.length() > 3 and view.intersects(r):
					problems.append("%s: text squeezed to no width '%s'" % [where, l.text.left(30)])   # e.g. a wrapping name beside an expanding chip
				continue
			if not view.intersects(r) and not (_in_scroll(l) and not _later(where)):
				continue   # off screen and in no list: not on this page (what a list holds below the fold is checked too)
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
				# A wrapping label must have the room for its longest word, or the
				# word breaks in the middle ("Avalanch / e").
				var wf: Font = l.get_theme_font("font")
				var wfs := l.get_theme_font_size("font_size")
				for word in l.text.split(" ", false):
					if wf.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, wfs).x > r.size.x + 1.5 and word.length() > 3:
						problems.append("%s: breaks the word '%s' in '%s'%s" % [where, word, l.text.left(30), (" %s row %s" % [r, _dump(l)]) if OS.get_environment("SOL_FIT_DEBUG") != "" else ""])
						break
				continue
			var f: Font = l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if w > r.size.x + 1.5 and (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
				problems.append("%s: cut off '%s'" % [where, l.text.left(40)])
			elif w > r.size.x + 1.5 and r.position.x + w > wide + 1.0:
				problems.append("%s: spills off '%s'" % [where, l.text.left(40)])


func _dump(l: Label) -> String:
	var row: Node = l
	while row != null and not row is Row:
		row = row.get_parent()
	if row == null:
		return "?"
	var out := ""
	for c in (row as Row)._h.get_children():
		out += " %s %s;" % [c.get_class(), (c as Control).size]
	for c in (row as Row)._right.get_children():
		out += " R:%s %s;" % [c.get_class(), (c as Control).size]
	return out


func _audit_buttons(where: String, rc: Node, view: Rect2) -> void:
	## A button whose words end in "..." (clip_text, no wrapping) is cut off like a label.
	for n in rc.find_children("*", "Button", true, false):
		var b := n as Button
		if not b.is_visible_in_tree() or b.text.strip_edges() == "" or b.autowrap_mode != TextServer.AUTOWRAP_OFF:
			continue
		if not (b.clip_text or b.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
			continue
		var r := b.get_global_rect()
		if r.size.x < 2.0 or (not view.intersects(r) and not _in_scroll(b)):
			continue
		var f: Font = b.get_theme_font("font")
		var fs := b.get_theme_font_size("font_size")
		var w := 0.0
		for ln in b.text.split("\n"):
			w = maxf(w, f.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var room := r.size.x - b.get_theme_stylebox("normal").get_minimum_size().x
		if w > room + 1.5 and not _later(where):
			problems.append("%s: button text cut off '%s'" % [where, b.text.left(30)])


func _later(where: String) -> bool:
	for k in BELOW_FOLD_LATER:
		if where.begins_with(k):
			return true
	return false


func _in_scroll(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _audit_wide(where: String, rc: Node, limit_x: float, _kit) -> void:
	## A page must not be WIDER than the screen: no visible control may end past
	## the screen's right edge (less the safe gutter), or past its own list's
	## visible width when that list does not scroll sideways. This catches a
	## container that a long row pushes wider (labels inside it are cut off the
	## screen, not "cut off" in the label sense). A clip_contents panel does not
	## excuse what it hides (a chip row cut by its window is a bug); a list that
	## scrolls sideways on purpose is left alone, and so is a control marked
	## set_meta("wide_ok", true) or inside one.
	var seen := 0
	if OS.get_environment("SOL_FIT_DEBUG") != "":
		var mx := 0.0
		var who := ""
		for n in rc.find_children("*", "Control", true, false):
			var c0 := n as Control
			if c0.is_visible_in_tree() and c0.get_global_rect().end.x > mx:
				mx = c0.get_global_rect().end.x
				who = "%s %s" % [c0.get_class(), _cname(c0)]
		for b in rc.find_children("*", "Button", true, false):
			if (b as Button).text.begins_with("Service") and (b as Button).is_visible_in_tree():
				print("DBG svc ", (b as Button).text, (b as Button).get_global_rect())
		print("DBG %s: max right %d by %s (limit %d, view %s)" % [where, int(mx), who, int(limit_x), root.get_visible_rect().size])
	for n in rc.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.size.x < 2.0 or c.size.y < 2.0 or c.modulate.a < 0.05:
			continue
		if c is ScrollBar or c is Label and (c as Label).text.strip_edges() == "":
			continue
		var r := c.get_global_rect()
		var limit := limit_x
		var skip := false
		var p := c.get_parent()
		var sc_limit := INF
		while p != null and p != rc.get_parent():
			if p is Control:
				var pc := p as Control
				if p is ScrollContainer:
					var sc := p as ScrollContainer
					if sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_SHOW_NEVER:
						skip = true   # scrolls sideways on purpose
						break
					sc_limit = minf(sc_limit, sc.get_global_rect().end.x)
				if not pc.visible or pc.has_meta("wide_ok"):
					skip = true
					break
			p = p.get_parent()
		if skip:
			continue
		limit = minf(limit, sc_limit)
		var right := r.end.x
		if right > limit + 1.0:
			seen += 1
			if seen <= 3:
				problems.append("%s: wider than the screen: %s '%s' ends at %d (limit %d)" % [where, c.get_class(), _cname(c), int(right), int(limit)])


func _cname(c: Control) -> String:
	if c is Label:
		return (c as Label).text.left(30)
	if c is Button:
		return (c as Button).text.left(30)
	for k in c.find_children("*", "Label", true, false):
		if (k as Label).text != "":
			return "in '%s'" % (k as Label).text.left(24)
	return String(c.name)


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
	if only != "" and not where.contains(only):
		p.queue_free()
		return
	main.push(p)
	await create_timer(0.9).timeout
	await _audit(where)
	main.pop()
	await create_timer(0.6).timeout


func _run() -> void:
	g = root.get_node("Game")
	land = OS.get_cmdline_user_args().has("land")
	fresh = OS.get_cmdline_user_args().has("fresh")
	mid = OS.get_cmdline_user_args().has("mid")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("cash="):
			cash_override = float(a.substr(5))
		elif a.begins_with("size="):
			var p := a.substr(5).split("x")
			size_override = Vector2i(int(p[0]), int(p[1]))
		elif a.begins_with("only="):
			only = a.substr(5)
		elif a.begins_with("text="):
			text_override = clampf(float(a.substr(5)), 0.9, 1.3)
	root.size = Vector2i(844, 390) if land else Vector2i(390, 844)   # the phone's screen in game units
	if size_override != Vector2i.ZERO:
		root.size = size_override
	g.reset_game(true)
	g.ui["text_size"] = text_override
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
	if mid:
		# `-- mid`: a believable mid-game save (as tests/screenshot.gd's), where
		# companies are young and some rows say "Not owned", so the pages are
		# laid out with short, real data and not only the late game's long names.
		g.cash = 5.0e7
		g.level = 6
		for id in ["shop", "taxi", "shipping", "factory"]:
			g.open_business(id, Data.business(id)["names"][0])
		g.biz["shop"]["stage"] = 5
		g.biz["shop"]["units"] = 23
		g.biz["taxi"]["stage"] = 3
		g.biz["taxi"]["units"] = 15
		g.biz["shipping"]["stage"] = 2
		g.biz["shipping"]["units"] = 6
		g.buy_asset("share", "NRV", 4.0e5)
		g.buy_asset("share", "LMG", 2.0e5)
		g.buy_asset("coin", "SOL", 1.5e5)
		g.buy_asset("coin", "XRP", 6.0e4)
		g.stake("XRP", 1.0)
		g.buy_property(0)
		g.buy_miner()
		# A channel part way along, made through the game's own calls (as screenshot.gd's).
		g._pc_grant(["camera", "editor", "tube", "mail", "studio"])
		g.pc["parts"]["storage"] = 2
		g.channel["name"] = "Sam makes films"
		g.channel["subs"] = 2400.0
		g.recordings = []
		for spec in [["tech", 3, 88], ["gaming", 2, 82], ["cars", 2, 74]]:
			g.record_video(spec[0], spec[1], spec[2])
			var vid: int = int(g.recordings[-1]["id"])
			g.edit_video(vid)
			g._tick_videos(g.edit_left_s(vid) + 1.0)
			g.upload_video(vid, 1, 2)
			g._tick_videos(g.upload_left_s(vid) + 30.0 * 3600.0)
		g.channel["sponsors"] = []
		g._new_sponsor()
		g.buy_asset("coin", "AVAX", 1.0e4)
		g.set_mine_target("AVAX")   # the longest coin name in the Miner's window
		g.rebirth["nodes"]["u_casino"] = true   # the Casino company, as tests/screenshot.gd opens it
		g._rb_cache = {}
		g.cash = 1.0e8
		g.open_business("gaming", "Harbour Crown")
		g.biz["gaming"]["units"] = 4
		for bid in g.biz:
			g.biz[bid]["cond"] = 0.75   # worn: every company shows its Service button
		g.cash = 2.6e5   # little cash: buy buttons show "£1.2M · in 3 h", the longest they get
	else:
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
			["res://scripts/plinko_page.gd", ""], ["res://scripts/race_page.gd", ""], ["res://scripts/tower_page.gd", ""],
			["res://scripts/sicbo_page.gd", ""], ["res://scripts/casino_stats_page.gd", ""], ["res://scripts/mega_page.gd", ""]]:
		if not ResourceLoader.exists(path_arg[0]):
			continue
		var pg = load(path_arg[0]).new(path_arg[1]) if path_arg[1] != "" else load(path_arg[0]).new()
		await _push(pg, path_arg[0].get_file().get_basename())
	# A mined coin ("214 AVAX /h" under Mines) and an owned home's upgrade rows.
	g.set_mine_target("AVAX")
	await _push(load("res://scripts/asset_detail.gd").new("coin", "AVAX"), "coin AVAX")
	if g.props_owned() > 0:
		await _push(load("res://scripts/property_detail.gd").new(0), "property")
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
	# Every PC app (the phone shows one window at a time) and the desktop itself.
	for pa in Data.PC_APPS:
		var aid := String(pa["id"])
		if ["stocks", "wallet", "miner", "pip"].has(aid):
			continue
		g._pc_grant([aid])
		await _push(PcAppPage.new(aid), "app " + aid)
	await _push(load("res://scripts/pc/pc_desktop_page.gd").new(), "pc desktop")
	if only == "" or "pc desktop".contains(only):
		# The desktop's icon grid scrolls: scrolled to the end, every icon sits
		# fully above the taskbar (the last row was once half under it, with no way up).
		var dp = load("res://scripts/pc/pc_desktop_page.gd").new()
		main.push(dp)
		await create_timer(1.0).timeout
		var sh = dp.shell
		var sc: ScrollContainer = sh.icon_scroll
		sc.scroll_vertical = 100000
		await create_timer(0.4).timeout
		var lowest := 0.0
		for id in sh._icon_btns:
			lowest = maxf(lowest, (sh._icon_btns[id] as Control).get_global_rect().end.y)
		var tb: float = (sh.taskbar as Control).get_global_rect().position.y
		_ok(lowest <= tb + 1.0, "the PC desktop's icons scroll fully above the taskbar (lowest ends at %d, taskbar at %d, %d icons)" % [int(lowest), int(tb), sh._icon_btns.size()])
		main.pop()
		await create_timer(0.6).timeout
	await _push(PcAppPage.new("pip"), "app pip")   # 1.9: the Bot Trader lives in Pip
	await _push(AssetDetail.new("share", "QSF"), "share QSF")
	await _push(AssetDetail.new("coin", "SHIB"), "coin SHIB")
	await _push(AssetDetail.new("coin", "XRP"), "coin XRP")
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
