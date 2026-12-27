extends SceneTree
## Renders every screen in a mid-game state and saves PNGs (needs a display).
##   xvfb-run godot --path game --resolution 390x844 -s res://tests/screenshot.gd -- <out_dir>

var out := "/tmp"
var main
var _home := 0   # desktop: the section to go back to from Goals, Casino or Settings
var _money := -1.0   # --money=<n>: every shot with this much cash, saved and earned (big-number checks)


func _initialize() -> void:
	_run.call_deferred()


func _game(gid: String, pg: Control) -> Control:
	## A casino game. Phones push its page; a computer opens it the way a
	## click in the lobby does (CasinoPage._on_game: over the lobby, in the
	## Casino section), so `pg` is only used on a phone.
	if not _desk():
		main.push(pg)
		return pg
	pg.free()
	var lobby = main._pages[6]
	if not root.get_node("Game").tables_open():
		var gm: Array = CasinoPage._game(gid)
		lobby._open_game(gid, String(gm[3]), String(gm[4]))   # the shot needs the table even before High tables
	else:
		lobby._on_game(gid)
	return lobby.hosted_game()


func _game_close() -> void:
	if _desk():
		main._pages[6].close_game()
	else:
		main.pop()


func _pushes_done() -> void:
	## A pushed page's slide (main.gd "push_tw") can still run on a slow
	## render: the page under it ghosts through. Wait for it (3 s at most).
	if main == null or not is_instance_valid(main):
		return
	for i in 180:
		var busy := false
		for p in main._stack:
			if is_instance_valid(p) and p.has_meta("push_tw"):
				var t = p.get_meta("push_tw")
				if t is Tween and t.is_valid():   # valid until it ends (paused until the page is built)
					busy = true
		if not busy:
			return
		await process_frame
	await process_frame


func _shot(name: String) -> void:
	if _desk():
		# A long render on a slow machine counts as away on a PC: say the
		# player is here, so no "Click to continue" veil covers the shot.
		root.get_node("Game").note_input()
	if _money >= 0.0:
		var gm = root.get_node("Game")
		gm.cash = _money
		gm.bank["saved"] = _money
		gm.total_earned = maxf(_money, 1.0) * 3.0
	if _desk() and name != "16_confetti":
		# A goal finished by the set-up's cash shows its card; let it go, so
		# the page is not under it (the computer layout only; phones as before).
		var k = root.get_node("Kit")
		for i in 60:
			if not bool(k.get("_cele_open")) or k.has_open():   # (behind a dialog it waits anyway)
				break
			await create_timer(0.1).timeout
	await create_timer(0.6).timeout
	await _pushes_done()
	if name != "16_confetti":
		# No pop-ups in any shot (phones too): a goal card, a celebration or a
		# news toast that came up during the set-up goes, right before the
		# picture, so it can't arrive in the wait above. Sheets stay.
		root.get_node("Kit").clear_passing()
		await process_frame
		await process_frame
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _run() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		out = OS.get_cmdline_user_args()[0]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--money="):
			_money = a.trim_prefix("--money=").to_float()
	var g = root.get_node("Game")
	# Pin the time and weather so pictures don't change with the clock (1.2).
	SkyTime.force_hour = 15.0
	SkyTime.force_weather = "clear"
	g.reset_game()
	if OS.get_environment("SHOT_TEXT") != "":
		g.ui["text_size"] = float(OS.get_environment("SHOT_TEXT"))   # SHOT_TEXT=1.3: Settings > Text size Extra
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g.unlock_all()   # C1: a mid-game save has every system open (_c1_shots shows the early game)
	g.ui["seen_new"] = Data.RELEASE   # no What's new dot in shots
	g.ui["pc_opened"] = ["stocks", "wallet", "miner"]   # nor a "new app" dot on My PC (PcNews)
	# A believable mid-game save.
	g.cash = 5.0e7
	g.level = 6
	g.taps = 12480
	for id in ["shop", "taxi", "shipping", "factory"]:
		g.open_business(id, Data.business(id)["names"][0])
	g.biz["shop"]["stage"] = 5
	g.biz["shop"]["units"] = 23
	g.biz["taxi"]["stage"] = 3
	g.biz["taxi"]["units"] = 15
	g.biz["shipping"]["stage"] = 2
	g.biz["shipping"]["units"] = 6
	g.start_expansion("shipping")
	g.buy_asset("share", "NRV", 4.0e5)
	g.buy_asset("share", "LMG", 2.0e5)
	g.buy_asset("coin", "SOL", 1.5e5)
	g.buy_asset("coin", "XRP", 6.0e4)
	g.stake("XRP", 1.0)
	for i in 6:
		g._news_event()
	g.buy_property(0)
	g.buy_property(8)
	g.improve_property(8, 2)
	g.buy_item("watches", 0)
	g.buy_item("watches", 1)
	g.home = 3
	g.counters["rivals"] = float(Data.RIVALS.size())  # no pop-ups during the shots
	if _desk():
		# A believable record beside "Best run 12 days" (Goals, Profile).
		g.counters["days_played"] = 16.0
		g.counters["goals_done"] = 41.0
		g.counters["cal_weeks"] = 1.0
		g.counters["suns"] = 23.0
	g.streak_day = g._today()  # no daily-gift pop-up either
	g.streak_unseen = []
	g.cash = 2.4e5
	# SHOT_RICH=1: a very late game with huge numbers, to check nothing spills.
	if OS.get_environment("SHOT_RICH") == "1":
		g.cash = 1.0e16
		for b in Data.BUSINESSES:
			g.open_business(b["id"], b["names"][0])
			g.biz[b["id"]]["stage"] = 10
			g.biz[b["id"]]["units"] = 50
		g.cash = 9.87654e14
		g.buy_asset("coin", "LTC", 3.0e14)
		g.cash = 9.87654e14
		for k in 12:
			g.buy_rig("AVAX")
		g.cash = 9.87654e14
	if OS.get_environment("SHOT_SCI") == "1":
		g.sci = true
	g.recalc()
	if _desk():
		# A believable week behind the net worth chart: a computer shows it
		# big on Profile, where a flat line and one jump looked broken.
		g.history.clear()
		var t0: float = g.now() - 6.5 * 86400.0
		var nw: float = g.net_worth()   # ending where the game is now
		var inc: float = g.income_per_hour
		# A believable climb, not a sine wave: growth that comes in uneven
		# steps (busy evenings, quiet nights), small dips when money is spent
		# or a price falls, and income that rises in steps when a company is
		# bought. A fixed seed keeps the picture the same every run.
		var rng := RandomNumberGenerator.new()
		rng.seed = 140
		var lw := [0.0]   # log net worth, from 0
		var li := [0.0]   # log income, from 0
		for i in range(1, 160):
			var busy := 0.5 + 0.5 * sin(float(i) * TAU / 22.0 + 1.3)   # play comes in sessions
			var step := 0.004 + 0.018 * busy * rng.randf() + rng.randfn(0.0, 0.006)
			if rng.randf() < 0.05:
				step -= rng.randf_range(0.02, 0.06)   # a big buy or a bad day
			lw.append(float(lw[-1]) + step)
			li.append(float(li[-1]) + (rng.randf_range(0.03, 0.09) if rng.randf() < 0.12 else 0.0))
		var lw_end: float = lw[-1]
		var li_end: float = li[-1]
		for i in 160:
			# Scaled so the week ends where the game is now, about 5x up.
			var wk := (float(lw[i]) - lw_end) * log(5.0) / maxf(0.01, lw_end)
			var ik := (float(li[i]) - li_end) * log(2.6) / maxf(0.01, li_end)
			g.history.append([t0 + float(i) * 6.5 * 86400.0 / 160.0, nw * exp(wk), inc * exp(ik)])
		# Lifetime counters that fit that week and the companies the set-up
		# made by hand (it sets units and stages, which counts nothing), so
		# Stats and Profile don't read "0 min" played beside a £12M fortune.
		var units := 0
		var stages := 0
		for bid in g.biz:
			units += int(g.biz[bid]["units"])
			stages += maxi(0, int(g.biz[bid]["stage"]) - 1)
		g.counters["units_bought"] = float(units + 9)   # a few sold along the way
		g.counters["expansions"] = float(stages)
		g.counters["play_s"] = 41.0 * 3600.0 + 23.0 * 60.0
		g.counters["crits"] = float(roundi(float(g.taps) * g.crit_chance()))   # the share of taps the Tapping panel says
		g.counters["deals"] = 6.0
		g.total_earned = maxf(g.total_earned, nw * 1.7)   # more came in than the fortune holds
	else:
		for i in 8:
			g._record_history()
			g.cash += 2000.0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	SkyTime.force_hour = 15.0   # again: loading the scene can reset static vars
	SkyTime.force_weather = "clear"
	if OS.get_environment("SHOT_ONLY") == "pc":
		await _pc_shots()   # SHOT_ONLY=pc: just the PC's screens (quick to look at)
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "c1":
		await _c1_shots()   # SHOT_ONLY=c1: just the unlock chip, New line and Property card (1.9)
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "cloud":
		main._clear_stack()
		var svp := SavesPage.new()
		main.push(svp)   # SHOT_ONLY=cloud: the Saves page and its Cloud rows (1.9; shown once Data.CLOUD_URL is set)
		await create_timer(0.8).timeout
		var cr: Control = svp.find_child("CloudRestore", true, false)
		if cr != null:
			svp.scroll.ensure_control_visible(cr)
			await create_timer(0.4).timeout
		await _shot("23l_saves_cloud")
		# Linked: the code, when it last saved, Keep it up to date (CloudSync).
		CloudSync.set_link("ABCDE12345")
		svp.call("_cloud_fill")
		await create_timer(0.6).timeout
		svp.scroll.scroll_vertical = 100000
		await create_timer(0.4).timeout
		await _shot("23m_saves_cloud_linked")
		main.pop()
		await create_timer(0.4).timeout
		main.show_page(4)
		await create_timer(1.0).timeout
		var prof: Node = main.get("_pages")[4] if main.get("_pages") is Array else null
		if prof != null and prof.get("scroll") != null:
			prof.scroll.scroll_vertical = 100000
			await create_timer(0.6).timeout
		await _shot("23n_profile_cloud")
		# 1.10 D1: another device saved newer play: the choice row, then its sheet.
		CloudSync.set_link("ABCDE12345", true, 3)
		CloudSync._set_conflict({"n": 4, "play": 93600, "worth": 4.2e9, "rb": 1, "at": 1.7e9})
		main._clear_stack()
		var svc := SavesPage.new()
		main.push(svc)
		await create_timer(0.8).timeout
		await _shot("23r_saves_choose")
		SavesPage.choose_sheet()
		await create_timer(0.8).timeout
		await _shot("23s_choose_sheet")
		root.get_node("Kit").close_top()
		await create_timer(0.6).timeout
		SavesPage._no_cloud_sheet("bet or promotion")   # r8
		await create_timer(0.8).timeout
		await _shot("23u_no_cloud_sheet")
		CloudSync.forget()
		# 1.12 Move to another device: the move code, the backup code, the box.
		root.get_node("Kit").close_top()
		await create_timer(0.5).timeout
		MoveDevice._code_sheet("ABCDE-12345")
		await create_timer(0.8).timeout
		await _shot("23t_move_code")
		root.get_node("Kit").close_top()
		await create_timer(0.5).timeout
		MoveDevice.backup_sheet("Can't reach the cloud. Nothing changed.")
		await create_timer(0.8).timeout
		await _shot("23u_move_backup")
		root.get_node("Kit").close_top()
		await create_timer(0.5).timeout
		MoveDevice.get_sheet()
		await create_timer(0.8).timeout
		await _shot("23v_move_get")
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "egg":
		# SHOT_ONLY=egg (1.9.2): Settings' foot with the Sol mark, the gift's
		# sheet, and the Secrets medal with one found.
		main._clear_stack()
		var stp := SettingsPage.new()
		main.push(stp)
		await create_timer(0.8).timeout
		stp.scroll.scroll_vertical = 100000
		await create_timer(0.5).timeout
		await _shot("23o_settings_foot")
		for i in Data.EGG_LOGO_TAPS:
			LogoEgg.tap()
		await create_timer(0.8).timeout
		await _shot("23p_logo_gift")
		root.get_node("Kit").close_top()
		main._clear_stack()
		g.find_secret("logo")
		g.find_secret("sun")   # 1.11.2: a found secret's row shows what it paid
		g._check_achievements()
		AchievementsPage._filter = "other"
		var ap := AchievementsPage.new()
		main.push(ap)
		await create_timer(1.0).timeout
		ap.scroll.scroll_vertical = 100000
		await create_timer(0.4).timeout
		await _shot("23q_secrets_medal")
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "plan":
		await _plan_shots()   # SHOT_ONLY=plan: a run plan's line on the pages it changes
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "c3":
		await _c3_shots()   # SHOT_ONLY=c3: megaprojects, the Business card and the skyline landmarks (1.9)
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "c4":
		await _c4_shots()   # SHOT_ONLY=c4: the run twist choice and the Rebirth page after it (1.9)
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "goals":
		g.unlock_all()   # SHOT_ONLY=goals: the Goals page, top and bottom
		_section(GoalsPage.new())
		await create_timer(1.0).timeout
		await _shot("15_goals")
		await _aim(_top(), _top()._season_bar)
		await _shot("15b_goals_end")
		g.counters["days_played"] = 10.0
		g.week_tick()
		g.counters["w1_b0"] = float(g.counters.get("w1_b0", 0.0)) - 1.0
		_top().refresh()
		await create_timer(1.2).timeout
		_top().scroll.scroll_vertical = 0
		await _shot("15f_goals_event_top")
		ProfilePage._show_whats_new()
		await create_timer(0.6).timeout
		await _shot("25_whats_new")
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "c5":
		await _c5_shots()   # SHOT_ONLY=c5: the Casino night's offer, the Items row and the visit (1.9)
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "bonus":
		await _bonus_shots()   # SHOT_ONLY=bonus: the slots' and Sun Forge's Bonus buy and Jackpot sheets (1.9.x)
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "casino":
		await _casino_shots()   # SHOT_ONLY=casino: the lobby, every slot (free spins, bonus buy, autospin, jackpot show) and the tables
		quit()
		return
	if OS.get_environment("SHOT_ONLY") == "bot":
		await _bot_shots()   # SHOT_ONLY=bot: just the Bot Trader (1.8)
		quit()
		return
	await _shot("01_earn")
	main.show_page(1)
	await _shot("02_business")
	main.push(BusinessDetail.new("taxi"))
	await _shot("03_taxi")
	_top()._on_hire()
	await _shot("03b_manager")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	# 1.3: the condition and twist cards, scrolled into view.
	g.biz["taxi"]["cond"] = 0.62
	g.biz["taxi"]["svc"] = true   # serviced before, so its fading bonus is flagged on Earn
	g.recalc()
	await _aim(_top(), _top()._cond_val)
	await _shot("03c_taxi_condition")
	main.pop()
	await create_timer(0.4).timeout
	for jid in ["shop", "shipping"]:
		if g.biz.has(jid):
			main.push(BusinessDetail.new(jid))
			await create_timer(0.3).timeout
			if root.get_node("Kit").desktop:
				_top().show_group(2)   # PC: the twist lives in the Extras tab
				await create_timer(0.2).timeout
			else:
				await _aim(_top(), _top()._tw_note)
			await _shot("03d_%s_twist" % jid)
			main.pop()
			await create_timer(0.4).timeout
	# The Casino company (opened by the Sol Casino node): its house edge, and
	# the company list with it. Put back after, so later shots are as before.
	g.rebirth["nodes"]["u_casino"] = true
	g._rb_cache = {}
	var cash_keep: float = g.cash
	g.cash = 1.0e8
	g.open_business("gaming", "Harbour Crown")
	g.biz["gaming"]["units"] = 4
	g.cash = cash_keep
	g.recalc()
	main.show_page(1)
	await create_timer(0.4).timeout
	await _shot("02c_business_casino")
	main.push(BusinessDetail.new("gaming"))
	await create_timer(0.3).timeout
	await _shot("03e_casino")
	if root.get_node("Kit").desktop:
		_top().show_group(2)
		await create_timer(0.2).timeout
	else:
		await _aim(_top(), _top()._tw_note)
	_top()._edge_step(1)
	_top()._edge_step(1)
	await _shot("03f_casino_edge")
	main.pop()
	await create_timer(0.4).timeout
	g.biz.erase("gaming")
	g.rebirth["nodes"].erase("u_casino")
	g._rb_cache = {}
	g.recalc()
	# A full company: the units line says the way past it.
	g.biz["shop"]["units"] = g.capacity("shop")
	g.recalc()
	main.push(BusinessDetail.new("shop"))
	await create_timer(0.3).timeout
	await _aim(_top(), _top()._units_value)
	await _shot("03g_shop_full")
	main.pop()
	await create_timer(0.4).timeout
	g.biz["shop"]["units"] = 23
	g.recalc()
	main.show_page(0)
	await _shot("01b_earn_service")
	main.show_page(1)
	await create_timer(0.4).timeout
	await _shot("02b_business_worn")
	main.show_page(0)
	g.biz["taxi"]["cond"] = 1.0
	g.recalc()
	main.show_page(1)
	await create_timer(0.3).timeout
	main.push(StartBusinessPage.new())
	await _shot("04_new_business")
	# The open sheet: its income is the number the company pays once open.
	for bb in Data.BUSINESSES:
		if not g.biz.has(bb["id"]) and float(bb["cost"]) <= g.cash:
			_top()._pick(String(bb["id"]))
			break
	await _shot("04b_open_sheet")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	main.pop()
	await create_timer(0.4).timeout
	main.push(MergersPage.new())
	await _shot("05_mergers")
	main.pop()
	await create_timer(0.5).timeout
	main.push(load("res://scripts/head_office_page.gd").new())
	await _shot("05b_head_office")
	# 1.3.x Away time with every step bought.
	g.away_lv = Data.AWAY_STEP_PRICES.size()
	g.flush_changes()
	_top().refresh()
	await _aim(_top(), _top()._away)
	await _shot("05c_head_office_away_full")
	g.away_lv = 0
	g.flush_changes()
	main.pop()
	await create_timer(0.4).timeout
	main.push(ComparePage.new())   # 1.12.x: the best buys side by side, and demand
	await create_timer(0.5).timeout
	await _shot("05d_compare")
	main.show_page(2)
	if not _desk():
		main.page(2)._seg.select(0, true)
	await _shot("06a_invest_pc_card")
	_inv_tab(0)
	await create_timer(0.6).timeout
	await _shot("06_invest_shares")
	_inv_tab(1)
	await _shot("07_invest_property")
	# Property's two tabs: Buy and My properties (the phone's page, the PC's section).
	var ipg = main._pages[main.SEC_PROPERTY] if _desk() else main.page(2)
	var ptabs = ipg._tabs if _desk() else ipg._psub
	ptabs.select(0, true)
	await create_timer(0.4).timeout
	await _shot("07b_property_buy")
	ptabs.select(1, true)
	await create_timer(0.4).timeout
	await _shot("07c_property_mine")
	_inv_tab(2)
	g.market["mood"] = "bull"   # 1.7 step 3: the mood banner shows a Bull run
	g.market["since"] = g.now() - 5.0 * 3600.0
	g.flush_changes()
	await create_timer(0.6).timeout
	await _shot("08_invest_crypto")
	g.add_alert("XRP", g.alert_price("XRP", 10.0))   # 1.7: a price alert set
	main.set("_last_push_ms", -100000)
	_inv().push_page.emit(AssetDetail.new("coin", "XRP"))
	await _shot("09_coin")
	if not root.get_node("Kit").desktop: _top().scroll.scroll_vertical = 600
	await _shot("09b_coin_staking")
	g.ui["chart_candles"] = true   # 1.7: the same chart as candles, a month
	g.ui["range"] = 3
	main.pop()
	await create_timer(0.5).timeout
	main.set("_last_push_ms", -100000)
	_inv().push_page.emit(AssetDetail.new("coin", "XRP"))
	await _shot("09f_coin_candles")
	g.ui["chart_candles"] = false
	g.ui["range"] = 1
	g.market["mood"] = "calm"
	g.buy_asset("coin", "XRP", 2.0e4)
	TradeSheet.open("coin", "XRP", "sell")
	await _shot("09e_sell")
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	TradeSheet.open("coin", "XRP", "convert")
	await _shot("09f_convert")
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	TradeSheet.open("coin", "XRP", "buy")
	await _shot("09g_buy")
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	TradeSheet.open("coin", "XRP", "lock")
	await _shot("09h_lock")
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	main.pop()
	await create_timer(0.4).timeout
	_inv_tab(0)
	await create_timer(0.5).timeout
	main.set("_last_push_ms", -100000)
	main.push(AssetDetail.new("share", "NRV"))
	await _shot("09c_share")
	main.pop()
	await create_timer(0.4).timeout
	# Two sectors held (Energy and Finance): the sector bonus on the line.
	var keep_sh: Dictionary = g.shares.duplicate(true)
	var keep_cash: float = g.cash
	g.cash = maxf(g.cash, 2.0e5)
	g.buy_asset("share", "OSB", 1.5e5)
	g.recalc()
	main.push(AssetDetail.new("share", "NRV"))
	await create_timer(0.4).timeout
	await _aim(_top(), _top().get("_why"))
	await _shot("09i_share_two_sectors")
	main.pop()
	await create_timer(0.4).timeout
	g.shares = keep_sh
	g.cash = keep_cash
	g.recalc()
	main.push(NewsPage.new())
	await _shot("09d_news")
	main.pop()
	await create_timer(0.4).timeout
	if _desk():
		_inv_tab(1)   # a computer shows Property beside the inspector
		await create_timer(0.3).timeout
	main.push(PropertyDetail.new(8))
	await _shot("10_property")
	main.show_page(3)
	await _shot("11_items")
	main.push(ItemsPage.CollectionPage.new("watches"))
	await _shot("12_collection")
	var up = root.get_node("Updater")
	# One patch past this build, so the card offers a newer version.
	var cur: PackedStringArray = String(up.current_version()).split(".")
	cur[cur.size() - 1] = str(int(cur[cur.size() - 1]) + 1)
	up.latest_version = ".".join(cur)
	up._set_state(up.State.AVAILABLE)
	g.set_showcase(["watches:0", "watches:1"])
	main.show_page(4)
	await _shot("13_profile")
	main.page(4).scroll.scroll_vertical = 900
	await _shot("13b_profile_end")
	main.page(4).scroll.scroll_vertical = 0
	for ak in ["Studio flat", "Net worth £1M", "3 companies"]:
		g.add_reward("shot:" + ak, "ach", ak, 5970.0)
	await _view("achievements", func(): return AchievementsPage.new())
	await _shot("14_achievements")
	if root.get_node("Kit").desktop:
		g.find_secret("sun")   # 1.11.2: the Secrets panel under the medals, one found
		_top().scroll.scroll_vertical = 100000
		await create_timer(0.4).timeout
		await _shot("14c_achievements_secrets")
		_top().scroll.scroll_vertical = 0
	for ak in ["Studio flat", "Net worth £1M", "3 companies"]:
		g.rewards.erase(g.reward_for("shot:" + ak))
	_view_done()
	await create_timer(0.4).timeout
	g.daily_tasks()[0]["progress"] = 150
	g.weekly_tasks()[1]["progress"] = float(g.weekly_tasks()[1]["goal"]) * 0.6
	g.daily_tasks()[1]["done"] = true
	g.streak = 12
	g.counters["best_streak"] = 12.0
	# 1.3.x rewards calendar: four days played, three gifts claimed, today's waiting.
	for r in g.rewards.duplicate():
		if String(r.get("key", "")).begins_with("cal:"):
			g.rewards.erase(r)
	g.calendar = {"box": 0, "day": -1, "week": 0}
	for k in range(4):
		g._fill_calendar(g._today() - 3 + k)
	for k in range(3):
		g.rewards.erase(g.reward_for("cal:0:%d" % k))   # claimed earlier (no cash, so later shots keep their numbers)
	g.streak_unseen = []
	# Monthly goals: one part done, one done and waiting to claim.
	g.monthly_goals()   # makes this month's list
	g.monthly["tasks"][0]["progress"] = 5.0
	var mtask: Dictionary = g.monthly["tasks"][1]
	mtask["progress"] = float(mtask["goal"])
	mtask["done"] = true
	mtask["key"] = "goal:monthly:%d:%s" % [int(g.monthly["month"]), String(mtask["id"])]
	mtask["amt"] = g.monthly_reward()
	g.add_reward(String(mtask["key"]), "goal", String(mtask["text"]), float(mtask["amt"]))
	_section(GoalsPage.new())
	await _shot("15_goals")
	await _aim(_top(), _top()._month_box)
	await _shot("15b_goals_month")
	_top().scroll.scroll_vertical = 0
	# 1.10 B4: a city event week (the 3rd of next month), one goal part done.
	var d0 := Time.get_date_dict_from_unix_time(int(g._local_now()))
	var nm := int(d0["month"]) % 12 + 1
	var ny := int(d0["year"]) + (1 if nm == 1 else 0)
	var keep_clock: float = g.test_clock_s
	var keep_seen: float = float(g.counters.get("clock_seen", 0.0))
	g.test_clock_s += float(Time.get_unix_time_from_datetime_dict({"year": ny, "month": nm, "day": 3, "hour": 12, "minute": 0, "second": 0})) - g.now()
	g.city_tick()
	g.counters["ev_b0"] = float(g.counters.get("ev_b0", 0.0)) - float(Data.CITY_EVENTS[nm - 1][1][0][1]) * 0.6
	await create_timer(1.2).timeout
	await _shot("15c_goals_event")
	# 1.12.x: day 5 played, the Trade fair, one goal part done.
	var keep_dp: float = float(g.counters.get("days_played", 0.0))
	g.counters["days_played"] = 5.0
	g.week_tick()
	g.counters["w1_b0"] = float(g.counters.get("w1_b0", 0.0)) - 2.0
	await create_timer(1.2).timeout
	await _shot("15d_goals_week_one")
	# 1.12.13: day 10 played, the first event day, one goal part done.
	g.counters["days_played"] = 10.0
	g.week_tick()
	g.counters["w1_b0"] = float(g.counters.get("w1_b0", 0.0)) - 1.0
	await create_timer(1.2).timeout
	_top().refresh()
	await _aim(_top(), _top().find_children("*", "CityEventCard", true, false)[0])
	await _shot("15f_goals_event_day")
	g.counters["days_played"] = keep_dp
	# A run plan's step, part done.
	var keep_tw: float = float(g.counters.get("run_twist", 0.0))
	g.counters["run_twist"] = 6.0
	g.plan_tick()
	g.counters["plan_b"] = float(g.counters.get("plan_b", 0.0)) - 7.0
	await create_timer(1.2).timeout
	await _shot("15e_goals_plan")
	g.counters["run_twist"] = keep_tw
	g.test_clock_s = keep_clock
	g.counters["clock_seen"] = keep_seen   # the month ahead was only for the shot: no "clock is behind" later (the loan shots)
	root.get_node("Kit").celebrate("Daily goal done", "Tap your tower 300 times", "+£12.4K")
	await create_timer(0.3).timeout
	await _shot("16_confetti")
	await create_timer(2.6).timeout
	_back()
	for r in g.rewards.duplicate():
		var rk := String(r.get("key", ""))
		if rk.begins_with("cal:") or rk.begins_with("goal:monthly:"):
			g.rewards.erase(r)
	await create_timer(0.4).timeout
	var keep_riv: float = float(g.counters.get("rivals", 0.0))
	if _desk():
		# The set-up marks every rival passed (no pop-ups); for this one shot
		# the record is the rivals really passed, so Most passed fits #30.
		var passed := 0
		for rv in Data.RIVALS:
			if float(rv[2]) < g.net_worth():
				passed += 1
		g.counters["rivals"] = float(passed)
	await _view("rivals", func(): return RivalsPage.new())
	await _shot("17_rivals")
	g.counters["rivals"] = keep_riv
	_view_done()
	await create_timer(0.4).timeout
	var keep_runs = g.rebirth.get("runs")
	g.rebirth["runs"] = [{"n": 1, "days": 9.8, "gain": 3.1e10, "pts": 820, "tw": 0, "at": 1.0}, {"n": 2, "days": 8.8, "gain": 2.4e14, "pts": 10057, "tw": 2, "at": 2.0}, {"n": 3, "days": 9.2, "gain": 9.6e15, "pts": 7653, "tw": 1, "at": 3.0}]
	await _view("records", func(): return RecordsPage.new())
	await _shot("17b_records")
	_view_page().scroll.scroll_vertical = 4000
	await create_timer(0.5).timeout
	await _shot("17c_records_runs")
	if keep_runs == null:
		g.rebirth.erase("runs")
	else:
		g.rebirth["runs"] = keep_runs
	_view_done()
	await create_timer(0.4).timeout
	main.show_page(1)
	g.deal = {"kind": "supplier", "id": "taxi", "value": 1.0, "title": "Expansion discount", "text": "Halden Taxis · 25% off", "yes": "Take it"}
	main._show_deal()
	await _shot("18_deal")
	root.get_node("Kit").close_top()
	g.deal = {}
	main._deal_open = false
	main.push(BusinessDetail.new("taxi"))
	await create_timer(0.6).timeout
	await _aim(_top(), _top()._mgr)
	await _shot("19_manager")
	main.show_page(0)
	await create_timer(0.5).timeout
	# (21_streak is gone: the daily gift waits in the claim list, no sheet.)
	# Page shots must show the page, not a left-over pop-up on top of it.
	g.streak_unseen = []
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	await create_timer(2.6).timeout
	var card = main.find_child("TowerCard", true, false)
	for k in 60:
		card._do_tap(card.size * 0.5)
		await create_timer(0.02).timeout
	await _shot("22_combo")
	main.show_page(4)
	await create_timer(0.6).timeout
	_section(SettingsPage.new())
	await _shot("23_settings")
	# A computer: Settings' other tabs (Graphics, Sound, Game, Keys). The
	# phone has no tabs (one long list), so it takes none of these shots.
	if _desk() and _top().has_method("show_tab"):
		for ti in [[1, "23d_settings_graphics"], [2, "23e_settings_sound"], [3, "23f_settings_game"], [4, "23g_settings_keys"]]:
			_top().show_tab(ti[0])
			await create_timer(0.4).timeout
			await _shot(ti[1])
		# The keyboard's focus ring (Tab), on Settings > Game.
		_top().show_tab(3)
		var kf = main.get("sidebar").get("key_focus") if main.get("sidebar") != null else null
		if kf != null:
			kf.start()
			for e in 2:
				var ke := InputEventKey.new()
				ke.keycode = KEY_TAB
				ke.pressed = true
				root.push_input(ke)
				await process_frame
			await create_timer(0.3).timeout
			await _shot("23i_key_focus")
			kf.stop()
		DeskKeys.open_sheet()   # F1 or ?
		await _shot("23h_key_sheet")
		root.get_node("Kit").close_top()
		await create_timer(0.4).timeout
		_top().show_tab(3)
	# 1.4.x: the Smart spend section, scrolled into view.
	var ssf = _top().get("_smart")
	if ssf != null:
		# The section's title at the top, so the whole form (its last line
		# too) is on screen, not cut by the bar.
		var sc0: ScrollContainer = _top().scroll
		sc0.scroll_vertical = int(ssf.global_position.y - sc0.get_child(0).global_position.y) - 110
		await create_timer(0.4).timeout
		await _shot("23a_settings_smart")
		_top().scroll.scroll_vertical = 0
	_top()._on_backup_menu()
	await _shot("23b_backup")
	if _desk() and _top().has_method("show_tab"):
		_top().show_tab(0)
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	_back()
	await create_timer(0.6).timeout
	await _saves_shot()
	g.streak_unseen = []
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	if not _desk():   # a computer already has its week (set up at the start)
		# Growth that ends at today's real figures, so the line meets "now"
		# (a made-up week above them read as a sudden drop to the last point).
		var nw0: float = g.net_worth()
		var ip0: float = g.income_per_hour
		for k in 60:
			g.history.append([g.now() - (60 - k) * 1800.0, nw0 * pow(1.06, k - 60), ip0 * pow(1.05, k - 60)])
	await _view("stats", func(): return load("res://scripts/stats_page.gd").new())
	await _shot("23c_stats")
	await create_timer(0.4).timeout
	_view_done()
	await create_timer(0.4).timeout
	main.show_page(2)
	g.ui["sort"] = "up"
	_inv_tab(0)
	if _inv().has_method("_paint_sort"):
		_inv()._paint_sort()
	await _shot("24_sorted")
	# 1.1 screens: What's new, pickers, synergies, crit and buffs, mining.
	main.show_page(4)
	await create_timer(0.5).timeout
	ProfilePage._show_whats_new()
	await _shot("25_whats_new")
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	_section(SettingsPage.new())
	await create_timer(0.6).timeout
	_top()._on_sound()
	await _shot("26_sound_pick")
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	main.show_page(1)
	await create_timer(0.4).timeout
	g.cash = 5.0e7
	g.open_business("food", "Hatch & Ladle")
	g.biz["taxi"]["stage"] = 3
	main.push(load("res://scripts/business_detail.gd").new("food"))
	await create_timer(0.8).timeout
	if not root.get_node("Kit").desktop: _top().scroll.scroll_vertical = 600
	await _shot("28_synergies")
	main.show_page(0)
	await create_timer(0.5).timeout
	g.frenzy_until = g.now() + 18.0
	g.rush_until = g.now() + 500.0
	var tcard = main._pages[0].find_child("TowerCard", true, false)
	tcard._spawn_crit(Vector2(200, 300), 1680.0)
	await create_timer(0.15).timeout
	await _shot("29_crit_buffs")
	g.frenzy_until = 0.0
	g.rush_until = 0.0
	g.cash = 1.0e8
	# One miner first: the crypto page says "1 miner", not "1 miners".
	g.buy_rig("AVAX")
	main._clear_stack()
	main.set("_last_push_ms", -100000)
	main.open_pc("miner")   # 1.7: the Crypto Miner app, one card on its shelf
	await create_timer(1.0).timeout
	await _shot("30b_one_miner")
	main._clear_stack()
	main.show_page(0)
	await create_timer(0.5).timeout
	for k in 2:
		g.buy_rig("AVAX")
	g.sim_time = g.now()
	g.advance(3 * 3600.0)
	g.sim_time = -1.0
	main.push(AssetDetail.new("coin", "AVAX"))
	await create_timer(0.8).timeout
	if not root.get_node("Kit").desktop: _top().scroll.scroll_vertical = 420
	await _shot("30_mining")
	main.pop()
	await create_timer(0.5).timeout
	g.streak_unseen = []
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	for i in 5:
		g.buy_miner()
	main._clear_stack()
	main.set("_last_push_ms", -100000)
	main.open_pc("miner")   # 1.7: Crypto Miner, six cards on the shelf
	await create_timer(6.8).timeout   # a block or so: its coin rises off a card
	await _shot("31_crypto_mining")
	PcMiner.pick_coin()
	await _shot("32_mine_pick")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	main._clear_stack()
	# Casino lobby: locked, then open with chips.
	g.streak_unseen = []
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main.show_page(3)
	await create_timer(0.5).timeout
	main.push(CasinoPage.new())
	await create_timer(0.9).timeout
	await _shot("35_casino_locked")
	g.cash = 5.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(2.5e5)
	g.counters["casino_bet"] = 1.8e5
	g.counters["casino_won"] = 1.62e5
	g.flush_changes()
	await create_timer(0.4).timeout
	if _desk():
		# Open, the casino is a section of its own on a computer.
		_section(CasinoPage.new())
		await create_timer(0.9).timeout
	await _shot("36_casino")
	if _desk():
		# Each game its own record (rounds, stake, how often and how much it
		# paid), so Casino stats doesn't show four copies of one game; and
		# the Last strips hold rounds like the ones counted.
		# [game, rounds, stake, pay every n-th round, pay]
		for spec in [["forge", 30, 500.0, 3, 1400.0], ["plinko", 18, 300.0, 2, 420.0],
				["roulette", 14, 1000.0, 5, 3600.0], ["crash", 13, 600.0, 4, 1500.0]]:
			g.casino_game = String(spec[0])
			for k in int(spec[1]):
				g.casino_stake(float(spec[2]))
				if k % int(spec[3]) == 0:
					g.casino_pay(float(spec[4]))
		var last: Dictionary = {}
		last["crash_x"] = [["1.12×", false], ["2.50×", true], ["1.37×", false], ["4.08×", true], ["1.01×", false]]
		var pw: float = g.casino_net(420.0) - 300.0   # a paying drop, after its stake
		last["plinko"] = [pw, -300.0, pw, -300.0, pw]
		g.ui["casino_last"] = last
	else:
		for cg_id in ["forge", "plinko", "roulette", "crash"]:
			g.casino_game = cg_id
			for k in 12 if cg_id != "forge" else 30:
				g.casino_stake(500.0)
				if k % 3 == 0:
					g.casino_pay(1400.0)
	g.casino_game = ""
	if _desk():
		# The lobby once games have been played: rounds, results and the last
		# played fill its table (a computer shows them as columns).
		g.flush_changes()
		var lobby = _top()
		if lobby != null and lobby.has_method("refresh"):
			lobby.refresh()
		await create_timer(0.6).timeout
		await _shot("36c_casino_played")
	# A few weeks of play for the day-by-day chart (a mix of good and bad days).
	var cdays: Array = []
	var td: int = g._today()
	for i in range(29, 0, -1):
		if i % 4 == 3:
			continue   # a day off
		var bet_d := 4000.0 + float((i * 37) % 9) * 900.0
		cdays.append([td - i, bet_d, bet_d * (0.55 + float((i * 53) % 11) * 0.09)])
	var cd_now: Array = g.casino_days(1)[0]
	cdays.append([td, float(cd_now[1]), float(cd_now[2])])
	g.counters["cas_day"] = cdays
	main.push(CasinoStatsPage.new())
	await create_timer(0.4).timeout
	await _shot("36b_casino_stats")
	main.pop()
	await create_timer(0.5).timeout
	_game("forge", load("res://scripts/forge_page.gd").new())
	await create_timer(1.6).timeout
	await _shot("37b_sun_forge")
	_game_close()
	await create_timer(0.6).timeout
	var sp = _game("classic", load("res://scripts/slots_page.gd").new("classic"))
	await create_timer(1.0).timeout
	if _desk():
		await _play_rounds(sp, "slots")
	await _shot("37_slots")
	_game_close()
	await create_timer(0.6).timeout
	var rlp = _game("roulette", load("res://scripts/roulette_page.gd").new())
	await create_timer(1.0).timeout
	if _desk():
		await _play_rounds(rlp, "roulette")
	await _shot("38_roulette")
	_game_close()
	await create_timer(0.6).timeout
	var sbp = _game("sicbo", load("res://scripts/sicbo_page.gd").new())
	await create_timer(1.0).timeout
	await _play_rounds(sbp, "sicbo")
	await _shot("38b_sicbo")
	_game_close()
	await create_timer(0.6).timeout
	var bjp = _game("blackjack", load("res://scripts/blackjack_page.gd").new())
	await create_timer(1.0).timeout
	if _desk():
		await _play_rounds(bjp, "blackjack")
	await _shot("39_blackjack")
	_game_close()
	await create_timer(0.6).timeout
	# 1.2 casino: wheel, video poker, crash, plinko, races.
	var keep_rm: bool = g.reduce_motion
	g.reduce_motion = false
	g.casino["wheel_day"] = -1
	WheelSheet.open()
	await create_timer(0.8).timeout
	await _shot("39b_wheel")
	# The result: what was won and where it went (Less motion: the wheel stops at once).
	g.reduce_motion = true
	_wheel_sheet(root)._spin()
	await create_timer(0.4).timeout
	await _shot("39c_wheel_won")
	g.reduce_motion = false
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	var vp = _game("poker", load("res://scripts/video_poker_page.gd").new())
	await create_timer(0.9).timeout
	vp._on_go()
	await create_timer(1.0).timeout
	await _shot("39c_video_poker")
	_game_close()
	await create_timer(0.6).timeout
	var cp = _game("crash", load("res://scripts/crash_page.gd").new())
	await create_timer(0.9).timeout
	cp._cm.rng.seed = 12
	cp._on_go()
	await create_timer(4.0).timeout
	await _shot("39d_crash")
	_game_close()
	await create_timer(0.6).timeout
	var pp = _game("plinko", load("res://scripts/plinko_page.gd").new())
	await create_timer(0.9).timeout
	for k in 4:
		pp._on_drop()
		await create_timer(0.25).timeout
	await _shot("39e_plinko")
	_game_close()
	await create_timer(0.6).timeout
	var rp = _game("races", load("res://scripts/race_page.gd").new())
	await create_timer(0.9).timeout
	rp._on_go()
	await create_timer(2.6).timeout
	await _shot("39f_races")
	_game_close()
	await create_timer(0.4).timeout
	var twp = _game("tower", load("res://scripts/tower_page.gd").new())
	if _desk():
		await create_timer(0.8).timeout
		await _play_rounds(twp, "tower")
	await _shot("39g_tower")
	_game_close()
	await create_timer(0.6).timeout
	g.reduce_motion = keep_rm
	_back()
	await create_timer(0.5).timeout
	# Bank with savings and a loan running.
	g.cash = 2.0e6
	g.deposit(5.0e5)
	g.take_loan(g.loan_limit() * 0.5)
	main.show_page(4)
	await create_timer(0.5).timeout
	main.push(BankPage.new())
	await create_timer(0.9).timeout
	await _shot("48_bank")
	main.pop()
	await create_timer(0.5).timeout
	g.bank = {"saved": 0.0, "loan": {}}
	# The Borrow part with a fixed term running: why a loan can't start now,
	# and the hint on when one pays.
	g.cash = 2.0e6
	g.deposit(5.0e5)
	var termed: bool = g.open_term(int(g.term_rates()[0]["days"]), g.term_cap_left() * 0.5)
	if not termed:
		print("48b: no fixed term opened")
	main.push(BankPage.new())
	await create_timer(0.9).timeout
	await _aim(_top(), _top().get("_loan_title"))
	await _shot("48b_bank_borrow")
	if not root.get_node("Kit").desktop:
		await _aim(_top(), _top()._opt_rows[0][0])
		await _shot("48e_bank_terms")
		_top()._open_term_sheet(int(Data.TERMS[1][0]), float(Data.TERMS[1][1]))
		await create_timer(0.6).timeout
		await _shot("48f_bank_term_sheet")
		root.get_node("Kit").close_top()
		await create_timer(0.4).timeout
	main.pop()
	await create_timer(0.5).timeout
	g.bank = {"saved": 0.0, "loan": {}}
	# Auto deposit on: earnings go to savings, the cash pill shows the bank
	# icon, and the Earn page's line under the cash starts with it.
	g.cash = 2.0e6
	g.deposit(5.0e5)
	g.set_auto_deposit(true)
	g._earn(12345.0)
	main.push(BankPage.new())
	await create_timer(0.9).timeout
	await _aim(_top(), _top().get("_auto_l"))
	await _shot("48c_bank_auto")
	main.pop()
	await create_timer(0.5).timeout
	main.show_page(0)
	await create_timer(0.8).timeout
	await _shot("48d_earn_auto")
	main.show_page(4)
	await create_timer(0.5).timeout
	g.set_auto_deposit(false)
	g.bank = {"saved": 0.0, "loan": {}}
	# Rebirth and the tree: a second run with part of the tree bought.
	g.streak_unseen = []
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	g.rebirth = {"count": 2, "earned": 260, "nodes": {}}
	g._rb_cache = {}
	for id in ["emp_g", "emp_t1", "emp_t2", "emp_t3", "hand_g", "soul_g", "est_g", "est_t1", "bridge_1", "hand_t1"]:
		g.rebirth["nodes"][id] = true
	g._rb_cache = {}
	g.cash = 3.0e10
	main.show_page(4)
	await create_timer(0.6).timeout
	await _view("rebirth", func(): return RebirthPage.new())
	await create_timer(0.4 if _desk() else 1.0).timeout   # (phones: as before)
	await _shot("33_rebirth_tree")
	if not _desk():
		_view_page().next_sheet()
		await create_timer(1.0).timeout
		await _shot("33q_tree_compare")
		root.get_node("Kit").close_top()
		await create_timer(0.8).timeout
	_view_page()._on_node("emp_t4")
	await _shot("34_tree_node")
	root.get_node("Kit").close_top()
	await create_timer(0.8).timeout
	var tmap = _view_page().get("_view")
	if tmap != null:
		tmap.pan = Vector2.ZERO
		tmap.zoom = float(tmap.get("_zmin"))   # as far out as the wheel or a pinch goes
		await create_timer(0.8).timeout
		await _shot("33e_tree_far")
		tmap.zoom = float(tmap.get("home_zoom"))
	# 1.10 B2: points for several nodes, so Spend points shows.
	g.rebirth["earned"] = int(g.rebirth["earned"]) + 400
	g._rb_cache = {}
	_view_page().refresh()
	await create_timer(0.6).timeout
	await _shot("33f_rebirth_spend")
	_view_page().spend_sheet()
	await create_timer(0.4).timeout
	await _shot("33g_spend_sheet")
	root.get_node("Kit").close_top()
	g.rebirth["earned"] = int(g.rebirth["earned"]) - 400
	g._rb_cache = {}
	await create_timer(0.4).timeout
	_view_done()
	await create_timer(0.4).timeout
	# First rebirth: the "waiting pays more" line on the page, then the sheet.
	var keep_rb: Dictionary = g.rebirth.duplicate(true)
	g.rebirth = {"count": 0, "earned": 0, "nodes": {}}
	g._rb_cache = {}
	main.push(RebirthPage.new())
	await create_timer(1.0).timeout
	await _shot("33b_rebirth_first")
	_top()._explain()   # the ? sheet: Good time in short, Details for the rest
	await _shot("33j_rebirth_help")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	_top()._confirm()
	await _shot("33c_rebirth_confirm")
	RebirthPage.details_sheet()   # the confirm's Details: the full list
	await _shot("33i_rebirth_details")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	main.pop()
	await create_timer(0.4).timeout
	# Every node owned: Rebirth still opens; its points are kept as spare points.
	g.rebirth = {"count": 9, "earned": 30000, "nodes": {}}
	for tn in RebirthTree.nodes():
		if String(tn["id"]) != "core":
			g.rebirth["nodes"][String(tn["id"])] = true
	g._rb_cache = {}
	g.rebirth["earned"] = g.rbp_spent() + 400   # a few spare points, never below zero
	g._rb_cache = {}
	main.push(RebirthPage.new())
	await create_timer(1.0).timeout
	await _shot("33d_tree_complete")
	main.pop()
	await create_timer(0.4).timeout
	# 1.10 B1: Mastery, with a few ranks bought.
	g.rebirth["earned"] = g.rbp_spent() + 6000
	g.rebirth["mastery"] = {"biz": 3, "tap": 1}
	g._rb_cache = {}
	main.push(MasteryPage.new())
	await create_timer(0.9).timeout
	await _shot("33h_mastery")
	main.pop()
	await create_timer(0.4).timeout
	g.rebirth = keep_rb
	g._rb_cache = {}
	g.recalc()
	# Tree unlock content: relics, island estates, frontier companies.
	g.grant_node("u_frontier")
	g.grant_node("u_isles")
	g.grant_node("u_relics")
	g.cash = 5.0e12
	g.buy_item("relics", 0)
	g.buy_item("relics", 3)
	main.show_page(3)
	await create_timer(0.5).timeout
	main.push(ItemsPage.CollectionPage.new("relics"))
	await create_timer(0.9).timeout
	await _shot("40_relics")
	main.pop()
	await create_timer(0.5).timeout
	main.show_page(1)
	await create_timer(0.4).timeout
	main.push(StartBusinessPage.new())
	await create_timer(0.9).timeout
	_top().scroll.scroll_vertical = 2000
	await _shot("41_frontier")
	main.pop()
	await create_timer(0.5).timeout
	main.show_page(2)
	_inv_tab(1)
	await create_timer(0.5).timeout
	_inv().scroll.scroll_vertical = 5000
	await _shot("42_isles")
	# 1.2 look and feel: night, rain at dusk, fog, and inside your home.
	g.cash = 5.0e9
	for col in ["art", "watches", "cars", "jets"]:
		g.buy_item(col, 2)
	for h in 5:
		g.move_home()
	main.show_page(0)
	for spec in [[23.0, "clear", "43_night"], [19.5, "rain", "44_rain_dusk"], [8.0, "fog", "45_fog_morning"]]:
		SkyTime.force_hour = float(spec[0])
		SkyTime.force_weather = String(spec[1])
		var tc = main._pages[0].find_child("TowerCard", true, false)
		if tc:
			tc._sky_t = 0.0
			for ch in tc.get_children():
				if ch is SkyTime.Layer:
					ch._check = 0.0
		await create_timer(0.8).timeout
		await _shot(String(spec[2]))
	SkyTime.force_hour = 21.5
	SkyTime.force_weather = "clear"
	main.show_page(3)
	await create_timer(0.5).timeout
	main.push(HomePage.new())
	await create_timer(1.0).timeout
	await _shot("46_home")
	main.pop()
	await create_timer(0.5).timeout
	# 1.3: the other twist cards, a running contract, Gadgets with a restock,
	# company badges, and a city with every company.
	SkyTime.force_hour = 15.0
	SkyTime.force_weather = "clear"
	g.cash = 1.0e9
	if not g.biz.has("construction"):
		g.open_business("construction", Data.business("construction")["names"][0])
	g.start_job("shipping", 0)
	g.set_twist("shop", "gadgets")
	g.restock("shop")
	g.cash = 2.4e5
	g.recalc()
	if _desk():
		main.show_page(1)   # the companies open in the inspector beside Business
		await create_timer(0.4).timeout
	for jid in ["factory", "construction", "shipping", "shop"]:
		main.push(BusinessDetail.new(jid))
		await create_timer(0.3).timeout
		if root.get_node("Kit").desktop:
			_top().show_group(2)   # PC: the twist lives in the Extras tab
		else:
			await _aim(_top(), _top()._tw_note)
		await create_timer(0.2).timeout
		await _shot({"factory": "03e_factory_twist", "construction": "03e_construction_twist",
			"shipping": "03e_shipping_running", "shop": "03e_shop_restock"}[jid])
		main.pop()
		await create_timer(0.4).timeout
	g.biz["shop"]["stage"] = 10
	g.biz["taxi"]["stage"] = 7
	g.biz["factory"]["stage"] = 4
	g.recalc()
	main.show_page(1)
	await create_timer(0.5).timeout
	await _shot("02c_business_badges")
	main.push(BusinessDetail.new("shop"))
	await create_timer(0.4).timeout
	await _shot("03f_shop_gold")
	main.pop()
	await create_timer(0.4).timeout
	g.cash = 1.0e16
	var stg := [3, 10, 7, 5, 9, 2, 6, 8, 4, 10, 1, 7, 5, 3, 9, 6, 2, 8, 4]
	for i in range(Data.BUSINESSES.size()):
		var bb: Dictionary = Data.BUSINESSES[i]
		if not g.biz.has(bb["id"]):
			g.open_business(bb["id"], bb["names"][0])
		g.biz[bb["id"]]["stage"] = int(stg[i % stg.size()])
	g.cash = 2.4e5
	g.recalc()
	main.show_page(0)
	var tcc = main._pages[0].find_child("TowerCard", true, false)
	if tcc:
		tcc._sky_t = 0.0
	await create_timer(0.8).timeout
	await _shot("01c_earn_city")
	# 1.4.x: the first press of Spend opens its settings; once saved, a
	# press spends at once and a toast says what it bought.
	var ep = main._pages[0]
	g.smart_spend = g.smart_defaults()
	ep._on_spend()
	await create_timer(0.7).timeout
	await _shot("01d_spend_sheet")
	root.get_node("Kit").close_top()
	await create_timer(0.5).timeout
	g.set_smart_spend({"biz": true, "shares": true, "frac": 0.5})
	ep._on_spend()
	await create_timer(0.7).timeout
	await _shot("01e_spend_done")
	await create_timer(0.5).timeout
	# 1.3: dividend reinvest switch on Invest > Shares.
	main.show_page(2)
	_inv_tab(0)
	await create_timer(0.4).timeout
	var rb = _inv().get("_reinvest_box")
	if rb:
		_inv().scroll.scroll_vertical = int(maxf(0.0, rb.global_position.y - 300.0))
	await create_timer(0.4).timeout
	await _shot("06b_invest_reinvest")
	_inv().scroll.scroll_vertical = 0
	main.show_page(0)
	await create_timer(0.4).timeout
	# 1.3.x Earn: the next-step line (next_step() keeps its answer 3 s).
	g.streak_unseen = []
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	await create_timer(3.2).timeout
	g.flush_changes()
	await _shot("01f_earn_next_step")
	# The Away card after a long gap with a loan: payments fell due while away,
	# so its new parts (capped hours, loan repaid, what Claim holds) all show.
	g.cash = 5.0e6
	g.bank = {"saved": 0.0, "loan": {}}
	g.take_loan(g.loan_limit())
	var ln: Dictionary = g.loan()
	if not ln.is_empty():
		ln["next"] = g.now() - 13.0 * 3600.0
	g.add_reward("shot:away", "ach", "Worth £10M", 41000.0)
	g.apply_offline(26.0 * 3600.0)
	g.streak_unseen = []
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	g.flush_changes()
	main.show_page(1)
	await create_timer(0.3).timeout
	main.show_page(0)
	await create_timer(0.6).timeout
	await _shot("49_away_loan")
	await _pc_shots()
	await _c1_shots()
	await _c5_shots()
	# First-time guide on a brand-new game.
	g.reset_game()
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g.ui["guide_done"] = false
	main.show_page(0)
	await create_timer(0.5).timeout
	Guide.maybe_start(main)
	await create_timer(0.8).timeout
	await _shot("47_guide")
	g.ui["guide_done"] = true
	g.reset_game()
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	await _c4_shots()   # last: it starts a new game (the plan picker, spend by branch, a Blueprint)
	quit()

func _c1_shots() -> void:
	## C1 (1.9): one thing at a time. Earn's Next unlock chip early on, the
	## New line once the Bank opens, and Invest's Property before it opens.
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	g.reset_game()
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	g.taps = 420
	g.cash = 3000.0
	g.open_business("shop", Data.business("shop")["names"][0])
	g.biz["shop"]["units"] = 6
	g.cash = 2.2e4
	g.streak_day = g._today()
	g.streak_unseen = []
	g.away_unseen = false
	g.recalc()
	g.flush_changes()
	main.show_page(1)
	await create_timer(0.3).timeout
	main.show_page(0)
	await create_timer(0.8).timeout
	await _shot("94_unlock_chip")
	g.cash = 6.0e4
	g.unlock_tick()
	await create_timer(1.2).timeout   # the net worth medal arrives...
	g.claim_all()   # ...and is claimed: a reward to claim comes first in the Next row
	g.flush_changes()
	await create_timer(0.8).timeout
	await _shot("95_unlock_new")
	if not _desk():
		g.unlock_seen("bank")
		g.ui["invest_tab"] = 1
		main.show_page(2)
		await create_timer(0.8).timeout
		await _shot("96_property_locked")
	main.show_page(0)


func _plan_shots() -> void:
	## The run plan's line on the pages it changes, and the rebirth sheet.
	var g = root.get_node("Game")
	var was: float = float(g.counters.get("run_twist", 0.0))
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	for t in [["landlord", 1, "99a_plan_business"], ["landlord", 2, "99b_plan_property"], ["away", 1, "99c_plan_office"]]:
		for i in Data.RUN_TWISTS.size():
			if String(Data.RUN_TWISTS[i]["id"]) == String(t[0]):
				g.counters["run_twist"] = float(i)
		g.recalc()
		g.flush_changes()
		main.show_page(main.SEC_PROPERTY if int(t[1]) == 2 and root.get_node("Kit").desktop else int(t[1]))
		if int(t[1]) == 2 and not root.get_node("Kit").desktop and "_seg" in _top() and _top()._seg != null:
			main.page(2)._seg.select(1, true)
		if String(t[0]) == "away":
			main.push(load("res://scripts/head_office_page.gd").new())
		await create_timer(1.0).timeout
		_top().refresh()
		await _shot(String(t[2]))
		main._clear_stack()
	g.counters["run_twist"] = was
	g.recalc()


func _c3_shots() -> void:
	## C3 (1.9): every company owned, two projects built and the third under
	## way: the Business page's card, the Megaprojects page and Earn's skyline.
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	g.reset_game()
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	g.unlock_all()
	g.counters["run_earned"] = Data.MID_TO
	g.cash = 1.0e18
	for b in Data.BUSINESSES:
		g.open_business(String(b["id"]), String((b.get("names", [b["name"]]) as Array)[0]))
	for pi in 2:
		var p: Dictionary = Data.MEGAPROJECTS[pi]
		for st in Data.MEGA_STAGES:
			g.mega_buy(String(p["perks"][st % 2]))
			g.mega[String(p["id"])]["until"] = g.now() - 1.0
			g.mega_tick()
	g.mega_buy(String(Data.MEGAPROJECTS[2]["perks"][0]))
	g.cash = 2.0e13
	g.recalc()
	g.flush_changes()
	main.show_page(0)
	for tc in root.find_children("*", "TowerCard", true, false):
		tc.set("_sky_t", 0.0)   # the sky checks for a new landmark twice a minute: now
	await create_timer(1.5).timeout
	await _shot("97_mega_skyline")
	main.show_page(1)
	await create_timer(1.0).timeout
	await _shot("98_mega_business")
	main.push(MegaPage.new())
	await create_timer(1.0).timeout
	await _shot("99_mega_page")
	main.pop()


func _c4_shots() -> void:
	## C4 (1.9): straight after a second rebirth, the twist choice; then the
	## Rebirth page with a twist picked.
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	g.reset_game()
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	g.unlock_all()
	g.cash = 2.0e9
	g.recalc()
	g.do_rebirth()
	g.cash = 1.0e6
	g.recalc()
	g.flush_changes()
	main.push(RebirthPage.new())
	await create_timer(1.0).timeout
	await _shot("33g_rebirth_picking")
	RebirthPage.pick_twist_sheet()
	await create_timer(0.6).timeout
	await _shot("33f_twist_pick")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	g.pick_twist(int(g.twist_offer()[1]))
	g.cash = 3.0e10
	g.recalc()
	g.flush_changes()
	await create_timer(1.0).timeout
	await _shot("33h_rebirth_twist")
	# The spend choice (by branch), its confirm, the help and the rebirth confirm.
	var rp = _top() if not _desk() else _view_page()
	if rp == null or not rp.has_method("spend_sheet"):
		rp = _top()
	rp.spend_sheet()
	await create_timer(0.6).timeout
	await _shot("33k_spend_where")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	rp._spend_confirm("emp")
	await create_timer(0.6).timeout
	await _shot("33l_spend_confirm")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	rp._explain()
	await create_timer(0.6).timeout
	await _shot("33m_help")
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	rp._confirm()
	await create_timer(0.6).timeout
	await _shot("33n_confirm")
	# A company built up in an earlier run: its Blueprint line and sheet.
	root.get_node("Kit").close_top()
	await create_timer(0.4).timeout
	main._clear_stack()
	g.rebirth["bp"] = {"shop": 5, "food": 4, "taxi": 6}
	if not g.biz.has("taxi"):
		g.open_business("taxi", Data.business("taxi")["names"][0])
	g.biz["taxi"]["units"] = g.capacity("taxi")
	g.recalc()
	g.flush_changes()
	main.push(BusinessDetail.new("taxi"))
	await create_timer(1.2).timeout
	await _shot("33o_blueprint")
	_top()._expand_info()
	await create_timer(0.6).timeout
	await _shot("33p_blueprint_sheet")


func _c5_shots() -> void:
	## C5 (1.9): the Casino night. Earn's Next line at the first £1B of a
	## first run, the Items row (and tab dot), and the lobby during the visit.
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	g.reset_game()
	g.ui["guide_done"] = true
	g.ui["seen_new"] = Data.RELEASE
	g.taps = 420
	g.cash = 3000.0
	g.open_business("shop", Data.business("shop")["names"][0])
	g.biz["shop"]["units"] = 40
	g.unlock_all()
	g.counters["run_earned"] = Data.MID_TO
	g.cash = 1.2e9
	g.streak_day = g._today()
	g.streak_unseen = []
	g.away_unseen = false
	g.recalc()
	g.unlock_tick()
	await create_timer(1.2).timeout   # the net worth medals arrive...
	g.claim_all()   # ...and are claimed: a reward to claim comes first in the Next row
	g.rewards.clear()
	g.flush_changes()
	main.show_page(0)
	await create_timer(0.8).timeout
	await _shot("97_night_offer")
	if not _desk():
		main.show_page(3)
		await create_timer(0.6).timeout
		await _shot("98_night_items")
		main.show_page(0)
		await create_timer(0.3).timeout
	g.night_start()
	if _desk():
		main._open_target("casino")
	else:
		main.push(CasinoPage.new(), true)
	await create_timer(1.0).timeout
	await _shot("99_night_casino")
	main._clear_stack()
	g.night_end()
	main.show_page(0)
	await create_timer(0.4).timeout


func _bonus_shots() -> void:
	## 1.9.x: the Bonus buy button and its sheet on Red Sun Classic and the
	## Sun Forge, and each game's Jackpot sheet (what it pays, how to win it).
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	g.cash = 5.0e9
	g.grant_node("u_casino")
	g.buy_chips(2.5e6)
	g.flush_changes()
	if _desk():
		_section(CasinoPage.new())
	else:
		main.show_page(3)
		await create_timer(0.4).timeout
		main.push(CasinoPage.new())
	await create_timer(0.9).timeout
	for spec in [["classic", "b1_slots"], ["forge", "b4_forge"]]:
		var gid := String(spec[0])
		var pg: Control = load("res://scripts/slots_page.gd").new("classic") if gid == "classic" else load("res://scripts/forge_page.gd").new()
		var p = _game(gid, pg)
		await create_timer(1.4).timeout
		await _shot(String(spec[1]))
		if p != null and p.has_method("_on_bonus"):
			p._on_bonus()
		elif p != null and p.has_method("_on_buy"):
			p._on_buy()
		await create_timer(0.8).timeout
		await _shot(String(spec[1]) + "_bonus")
		while root.get_node("Kit").close_top():
			await create_timer(0.3).timeout
		if p != null and p.has_method("show_jackpot"):
			p.show_jackpot()
			await create_timer(0.8).timeout
			await _shot(String(spec[1]) + "_jackpot")
			while root.get_node("Kit").close_top():
				await create_timer(0.3).timeout
		_game_close()
		await create_timer(0.6).timeout


func _casino_shots() -> void:
	## The casino in one quick run (for checking a casino layout change): the
	## lobby, the four slots, free spins, the bonus buy sheet, autospin, the
	## jackpot show, roulette, blackjack, plinko and Casino stats.
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	g.cash = 5.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(2.5e6)
	if OS.get_environment("SHOT_CHIPS") != "":
		# SHOT_CHIPS=0, 7.36e11 or 9.99e17: the same screens with that many chips
		# (and as much cash), to check the numbers fit.
		var amt := float(OS.get_environment("SHOT_CHIPS"))
		g.casino["chips"] = amt
		g.cash = maxf(amt, 1.0)
		if amt > 0.0:   # and a bet near the top, so the bet boxes show the long amounts too
			g.ui["casino_bets"] = {"blackjack": amt * 0.3, "plinko": amt * 0.3, "classic": amt * 0.01, "neon": amt * 0.01, "vault": amt * 0.01, "forge": amt * 0.3}
	g.flush_changes()
	if _desk():
		_section(CasinoPage.new())
	else:
		main.show_page(3)
		await create_timer(0.4).timeout
		main.push(CasinoPage.new())
	await create_timer(0.9).timeout
	await _shot("k00_lobby")
	for spec in [["classic", "k01_classic"], ["neon", "k02_neon"], ["vault", "k03_vault"], ["forge", "k04_forge"]]:
		var gid := String(spec[0])
		var pg: Control = load("res://scripts/forge_page.gd").new() if gid == "forge" else load("res://scripts/slots_page.gd").new(gid)
		var p = _game(gid, pg)
		await create_timer(1.2).timeout
		if p != null and p.has_method("spin"):
			p.spin()
		await create_timer(3.4).timeout
		await _shot(String(spec[1]))
		_game_close()
		await create_timer(0.6).timeout
	# Neon Reef: the bonus buy sheet, autospin running, free spins, the jackpot show.
	var np = _game("neon", load("res://scripts/slots_page.gd").new("neon"))
	await create_timer(1.2).timeout
	np._on_bonus()
	await create_timer(0.8).timeout
	await _shot("k05_neon_bonus")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	np._start_auto(25)
	await create_timer(1.0).timeout
	await _shot("k06_neon_auto")
	np.stop_auto()
	await create_timer(3.0).timeout
	np.jackpot_fx(1.25e6)
	await create_timer(1.2).timeout
	await _shot("k07_jackpot")
	await create_timer(3.4).timeout
	_game_close()
	await create_timer(0.6).timeout
	g.ui["slots_free"] = {"theme": "neon", "left": 7, "line": 50.0, "won": 18400.0, "jp": 0.0, "cost": 0.0, "n": 10, "run": g.rebirths(), "fs": {}}
	np = _game("neon", load("res://scripts/slots_page.gd").new("neon"))
	await create_timer(1.3).timeout
	await _shot("k08_neon_free")
	await create_timer(3.4).timeout
	_game_close()
	g.ui.erase("slots_free")
	await create_timer(0.6).timeout
	for spec in [["roulette", "roulette_page", "k09_roulette"], ["blackjack", "blackjack_page", "k10_blackjack"]]:
		var tp = _game(String(spec[0]), load("res://scripts/%s.gd" % spec[1]).new())
		await create_timer(1.0).timeout
		await _play_rounds(tp, String(spec[0]))
		await _shot(String(spec[2]))
		_game_close()
		await create_timer(0.6).timeout
	var pp = _game("plinko", load("res://scripts/plinko_page.gd").new())
	await create_timer(0.9).timeout
	for k in 4:
		pp._on_drop()
		await create_timer(0.25).timeout
	await _shot("k11_plinko")
	_game_close()
	await create_timer(0.6).timeout
	main.push(CasinoStatsPage.new())
	await create_timer(0.6).timeout
	await _shot("k12_stats")


func _bot_shots() -> void:
	## 1.8: the Bot Trader (1.9: in Pip, its own PC app): the Shares page's
	## link before and after a bot, Pip before a bot, Pip at home with money
	## in, its cards and trades, a Pip in its looks, and the withdraw sheet.
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	g._pc_grant(["stocks", "wallet", "miner", "pip"])
	g._tick_installs(1.0e6)
	g.cash = maxf(g.cash, 5.0e6)
	main._clear_stack()
	main.set("_last_push_ms", -100000)
	main.open_pc("stocks")
	await create_timer(1.0).timeout
	await _shot("87_bot_card_new")
	await _open_pip()
	await _shot("89d_pip_new")
	g.buy_bot()
	g.buy_bot_up("strat")
	g.bot_set_strat(1)
	g.bot_deposit(g.bot_cap())
	for h in 60:   # 60 hours of the market, all paid time
		for m in 60:
			g._bump("market_ticks")
			g._market_tick()
			g._record_prices(1)
		g._bot_tick(3600.0)
	g.recalc()
	main._clear_stack()
	_close_pc_windows()
	await create_timer(0.5).timeout
	# Back after a while: Pip has news ("+£X while you were away").
	g.pip_seen()
	g.pip["seen_t"] = g.now() - 7.0 * 3600.0
	g.pip["seen_p"] = g.bot_profit() - maxf(1.0, g.bot_value() * 0.03)
	g.bot["day_v"] = g.bot_value() / 1.012
	for it in g.bot_trades():
		it["t"] = float(it["t"]) - 3600.0
	main.set("_last_push_ms", -100000)
	main.open_pc("stocks")
	await create_timer(1.0).timeout
	# The Open Pip link (phone) or panel (PC) scrolled into view.
	var hp = null
	if _desk():
		var pcw = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
		if pcw != null and pcw.shell != null and not pcw.shell.windows().is_empty():
			hp = pcw.shell.windows().back().app.hosted_page()
	elif not main._stack.is_empty():
		hp = main._stack.back().app.hosted_page()
	if hp != null:
		var bp = hp.get("_bot_p") if _desk() else hp.get("_pip_link")
		if bp != null:
			hp.scroll.ensure_control_visible(bp)
			await create_timer(0.3).timeout
	await _shot("88_bot_card")
	var pip = await _open_pip()
	await create_timer(0.6).timeout   # the bubble has faded in
	await _shot("89_bot_page")
	if pip != null and pip.scroll != null:
		var sc0: Control = pip._strat_cards[0]
		pip.scroll.scroll_vertical += int(sc0.global_position.y - pip.scroll.global_position.y) - 50
		await create_timer(0.4).timeout
		await _shot("89a_bot_page_more")
		pip.scroll.scroll_vertical = 100000   # the last trades, looks and the switch
		await create_timer(0.4).timeout
		await _shot("89e_pip_end")
	# Pip dressed up: every look, a day down (humble).
	g.bot["tier"] = 3
	g.bot["ups"]["net"] = 1
	g.bot["ups"]["res"] = 1
	g.bot["ups"]["size"] = 2
	g.bot["day_v"] = g.bot_value() / 0.97
	pip = await _open_pip()
	if pip != null:
		pip.say("oops", 1)
		await create_timer(0.5).timeout
	await _shot("89c_pip_looks")
	g.bot["tier"] = 1
	g.bot["ups"]["net"] = 0
	g.bot["ups"]["res"] = 0
	g.bot["ups"]["size"] = 0
	TradeSheet.open("bot", "", "bot_out")
	await create_timer(0.6).timeout
	await _shot("89b_bot_withdraw")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	_close_pc_windows()


func _close_pc_windows() -> void:
	if not _desk():
		return
	var pcp = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
	if pcp != null and pcp.shell != null:
		for w in pcp.shell.windows():
			pcp.shell.close_window(w)


func _open_pip():
	## Pip's app, fresh: a phone pushes its page, a computer opens its window.
	main._clear_stack()
	_close_pc_windows()
	main.set("_last_push_ms", -100000)
	main.open_pc("pip")
	await create_timer(1.0).timeout
	if _desk():
		var pcw = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
		if pcw != null and pcw.shell != null and not pcw.shell.windows().is_empty():
			return pcw.shell.windows().back().app
		return null
	return main._stack.back().app if not main._stack.is_empty() else null


func _pc_shots() -> void:
	## 1.7: the PC (Helios OS). A debug way in: the real nav is wired later.
	## Loaded by path (a class name here would compile before the autoloads).
	var api = load("res://scripts/pc/pc_api.gd")
	var boot = load("res://scripts/pc/pc_boot.gd")
	var g = root.get_node("Game")
	while root.get_node("Kit").close_top():
		await create_timer(0.3).timeout
	main._clear_stack()
	main.show_page(0)
	g.cash = maxf(g.cash, 2.0e5)
	g._pc_grant([])
	boot.shown = false
	var p = load("res://scripts/pc/pc_desktop_page.gd").new()
	p.set_meta("desk_full", true)
	main.set("_last_push_ms", -100000)
	main.push(p)
	await create_timer(0.8).timeout
	if p.shell.boot_screen != null:
		p.shell.boot_screen.hold = 0.62
	await _shot("70_pc_boot")
	if p.shell.boot_screen != null and is_instance_valid(p.shell.boot_screen):
		p.shell.boot_screen.queue_free()
	await create_timer(0.3).timeout
	await _shot("71_pc_desktop")
	p.shell.toggle_menu()
	await _shot("72_pc_start")
	root.get_node("Kit").close_top()
	await create_timer(0.3).timeout
	await _pc_style_shots(p)
	# Notepad and Stocks bought: one installed, one on its way (45%).
	api.buy_app("stocks")
	g._pc_grant(["notes", "speed"])
	g._tick_installs(g.app_install_left_s("stocks") * 0.45)
	g.pc["net"] = 1   # the Speed Test shows Broadband (Stocks keeps its slow start)
	await create_timer(0.3).timeout
	if _desk():
		p.shell.open_app("installer")
		await _shot("73_pc_installer")
		p.shell.open_app("computer")
		await _shot("74_pc_windows")
		p.shell.open_app("notes")
		p.shell.open_app("bin")
		await _shot("75_pc_four")
		for w in p.shell.windows():
			p.shell.close_window(w)
		g.buy_miner()
		g.mine_target = "BTC"
		p.shell.open_app("speed")
		await create_timer(1.6).timeout
		await _shot("76_pc_speed")
		var up = load("res://scripts/pc/pc_transfer.gd").App.new("Uploading", "up", func() -> Vector2: return Vector2(0.42, 95.0), "my_first_video.mp4")
		p.shell.open_window(up)
		await create_timer(0.8).timeout
		await _shot("77_pc_upload")
	else:
		var ids := ["installer", "computer", "speed", "notes", "bin"]
		for id in ids:
			p.shell.icon(id).pressed.emit()
			await create_timer(1.8 if id == "speed" else 0.6).timeout
			await _shot("7%d_pc_%s" % [3 + ids.find(id), id])
			main.pop()
			await create_timer(0.5).timeout
		var up = load("res://scripts/pc/pc_transfer.gd").App.new("Uploading", "up", func() -> Vector2: return Vector2(0.42, 95.0), "my_first_video.mp4")
		p.shell.open_window(up)
		await create_timer(0.8).timeout
		await _shot("78_pc_upload")
		main.pop()
		await create_timer(0.5).timeout
	await _video_shots(p)
	await _studio_shots(p)
	main._clear_stack()
	await create_timer(0.3).timeout
	await _pc_wired_shots()
	if _desk() and OS.get_environment("SHOT_ONLY") == "pc":
		await _pc_small_shots()


func _pc_style_shots(p) -> void:
	## 1.8 part 6 (make the PC yours): Personalise, the wallpapers on the
	## desktop, moved icons, a resized and a maximised window. Put back after.
	var g = root.get_node("Game")
	var sh = p.shell
	sh.open_app("personalise")
	await create_timer(0.8).timeout
	await _shot("79a_pc_personalise")
	if _desk():
		for w in sh.windows():
			sh.close_window(w)
	else:
		main.pop()
	await create_timer(0.4).timeout
	var all := []
	for w in Data.PC_WALLPAPERS:
		all.append(String(w["id"]))
	g.ui["pc_walls"] = all
	var show := all.slice(1) if OS.get_environment("SHOT_ONLY") == "pc" else ["night"]
	var acc := ["felt", "slate", "deep", "steel", "teal"]
	for i in show.size():
		g.ui["pc_wall"] = show[i]
		g.ui["pc_accent"] = acc[i % acc.size()]
		g.flush_changes()
		await create_timer(0.4).timeout
		await _shot("79b_pc_wall_%s" % show[i])
	# Moved icons, a window resized small and one maximised (a computer).
	g.ui["pc_wall"] = "harbour"
	g.ui.erase("pc_accent")
	var key: String = "pc_icons_d" if _desk() else "pc_icons_m"
	g.ui[key] = {"bin": [1, 0], "computer": [0, 2]}
	g.flush_changes()
	await create_timer(0.3).timeout
	if _desk():
		g.ui["pc_win"] = {"notes": [360, 300]}
		g._pc_grant(["notes"])
		sh.open_app("notes")
		sh.open_app("personalise")
		await create_timer(0.6).timeout
		await _shot("79c_pc_resized")
		sh.open_app("computer")
		await create_timer(0.4).timeout
		sh.window_of("computer").set_max(true)
		await create_timer(0.4).timeout
		await _shot("79d_pc_maximised")
		sh.window_of("computer").set_max(false)
		for w in sh.windows():
			sh.close_window(w)
	else:
		await _shot("79c_pc_icons")
	for k in ["pc_walls", "pc_wall", "pc_accent", key, "pc_win", "pc_max"]:
		g.ui.erase(k)
	g.flush_changes()
	await create_timer(0.3).timeout


func _pc_small_shots() -> void:
	## SHOT_ONLY=pc on a computer: every app's window at its least size
	## (1.8 resize), to see the content still reads.
	var g = root.get_node("Game")
	g._pc_grant(["stocks", "wallet", "miner", "camera", "editor", "tube", "mail", "notes", "speed"])
	main.show_page(main.SEC_PC)
	await create_timer(0.6).timeout
	var sh = main._pages[main.SEC_PC].shell
	for id in ["stocks", "wallet", "miner", "camera", "editor", "tube", "mail", "installer", "computer", "personalise", "speed"]:
		for w in sh.windows():
			sh.close_window(w)
		sh.open_app(id)
		await create_timer(0.5).timeout
		var w = sh.window_of(id)
		if w == null:
			continue
		w.position = Vector2(150, 10)
		w.size = w.min_size()
		await create_timer(0.8).timeout
		await _shot("79e_small_%s" % id)
	for w in sh.windows():
		sh.close_window(w)


func _pc_wired_shots() -> void:
	## 1.7 helper D: the PC in the game. Its money apps (Shares and Crypto
	## hosted in Stocks and Coin Wallet, the Miner), Earn's PC card before the
	## PC, the refund note, the Invest tab's card and My PC's buy screen.
	var g = root.get_node("Game")
	g._pc_grant(["stocks", "wallet", "miner"])
	g._tick_installs(1.0e6)
	g.cash = maxf(g.cash, 5.0e6)
	g.buy_asset("share", "NRV", 2.0e4)
	g.buy_asset("coin", "BTC", 2.0e4)
	g.set_mine_target("BTC")
	for k in 6:
		g.buy_part("gpu")
	var keep_rm: bool = g.reduce_motion
	g.reduce_motion = false
	for spec in [["stocks", "80_pc_stocks"], ["wallet", "81_pc_wallet"], ["miner", "82_pc_miner"]]:
		main._clear_stack()
		if _desk():
			var pcp = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
			if pcp != null and pcp.shell != null:
				for w in pcp.shell.windows():
					pcp.shell.close_window(w)
		main.set("_last_push_ms", -100000)
		main.open_pc(String(spec[0]))
		await create_timer(6.8 if spec[0] == "miner" else 1.0).timeout   # the Miner: a block or so
		await _shot(String(spec[1]))
	if not _desk():
		# The phone's Shares page inside Stocks: a share's page over it.
		main.set("_last_push_ms", -100000)
		main.open_pc("stocks")
		await create_timer(0.8).timeout
		var hp = main._stack.back().app.hosted_page() if not main._stack.is_empty() else null
		if hp != null:
			hp._open("share", "NRV")
			await create_timer(0.9).timeout
			await _shot("83_pc_stocks_share")
	g.reduce_motion = keep_rm
	main._clear_stack()
	if _desk():
		var pcp2 = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
		if pcp2 != null and pcp2.shell != null:
			for w in pcp2.shell.windows():
				pcp2.shell.close_window(w)
	# The old miners' refund note on Earn (once, never a pop-up).
	g.pc["refund"] = 48250.0
	g.pc["refund_seen"] = false
	g.away_unseen = false
	main.show_page(0)
	await create_timer(0.3).timeout
	main._pages[0].refresh()
	await _shot("84_earn_refund")
	g.pc_refund_seen()
	# The Invest tab's Shares card (a phone).
	if not _desk():
		main.show_page(2)
		main.page(2)._seg.select(0, true)
		await _shot("85_invest_pc_card")
	# No PC yet: Earn's Buy a PC card, then My PC's buy screen.
	g.pc["owned"] = false
	g.pc_changed.emit()
	main.show_page(0)
	await create_timer(0.3).timeout
	main._pages[0].refresh()
	await _shot("86_earn_buy_pc")
	main.set("_last_push_ms", -100000)
	main.open_pc("")
	await create_timer(0.8).timeout
	await _shot("87_pc_buy")
	g.pc["owned"] = true
	g.pc_changed.emit()
	main._clear_stack()
	main.show_page(0)
	await create_timer(0.3).timeout


func _video_shots(p) -> void:
	## 1.7 step 2: Camera, a take, Video Editor, VidTube and Mail, with a
	## channel part way along (made through the game's own calls).
	var g = root.get_node("Game")
	g._pc_grant(["camera", "editor", "tube", "mail"])
	g.pc["parts"]["storage"] = 2   # room for the set-up below
	g.channel["name"] = "Sam makes films"
	g.channel["subs"] = 2400.0
	g.channel["sponsors"] = []
	g.recordings = []
	var made := func(topic: String, len_i: int, score: int) -> int:
		g.record_video(topic, len_i, score)
		return int(g.recordings[-1]["id"])
	var tech: int = made.call("tech", 3, 88)
	g.edit_video(tech)
	g._tick_videos(g.edit_left_s(tech) + 1.0)
	g.upload_video(tech, 1, 2)
	g._tick_videos(g.upload_left_s(tech) + 30.0 * 3600.0)
	for older in [["vlogs", 1, 58], ["cooking", 2, 66], ["cars", 1, 71], ["tech", 2, 79]]:   # five up: Show more is there
		var oid: int = made.call(older[0], older[1], older[2])
		g.edit_video(oid)
		g._tick_videos(g.edit_left_s(oid) + 1.0)
		g.upload_video(oid, 0, 1)
		g._tick_videos(g.upload_left_s(oid) + 9.0 * 3600.0)
	var game_v: int = made.call("gaming", 2, 82)
	g.edit_video(game_v)
	g._tick_videos(g.edit_left_s(game_v) + 1.0)
	var cars: int = made.call("cars", 2, 74)
	g.edit_video(cars)
	g._tick_videos(g.edit_left_s(cars) * 0.4)
	made.call("cooking", 1, 61)
	g.channel["sponsors"] = []
	g._new_sponsor()
	g._new_sponsor()
	if g.sponsors().size() > 1:
		g.accept_sponsor(int(g.sponsors()[1]["id"]))
	p.shell._sync_icons()
	await create_timer(0.3).timeout
	if _desk():
		for w in p.shell.windows():
			p.shell.close_window(w)
		p.shell.open_app("camera")
		await _shot("90_vid_camera")
		var cw = p.shell.window_of("camera")
		cw.app._record()
		await create_timer(5.0).timeout
		await _shot("91_vid_take")
		await _game_shots(cw.app)
		cw.app.taking = false   # (leaving a take keeps it: not in a shot)
		p.shell.close_window(cw)
		p.shell.open_app("editor")
		p.shell.open_app("tube")
		await _shot("92_vid_editor_tube")
		for w in p.shell.windows():
			p.shell.close_window(w)
		p.shell.open_app("tube")
		var tw = p.shell.window_of("tube")
		tw.app.scroll.scroll_vertical = 100000
		p.shell.open_app("mail")
		await _shot("93_vid_tube_mail")
		for w in p.shell.windows():
			p.shell.close_window(w)
	else:
		for id in ["camera", "editor", "tube", "mail"]:
			main.set("_last_push_ms", -100000)
			p.shell.icon(id).pressed.emit()
			await create_timer(0.7).timeout
			var app = main._stack[-1].app
			await _shot("9%d_vid_%s" % [["camera", "editor", "tube", "mail"].find(id) * 2, id])
			if id == "camera":
				app._record()
				await create_timer(5.0).timeout
				await _shot("91_vid_take")
				await _game_shots(app)
				app.taking = false   # (leaving a take keeps it: not in a shot)
			elif id == "tube" or id == "editor":
				app.scroll.scroll_vertical = 100000
				await _shot("9%d_vid_%s_more" % [["camera", "editor", "tube", "mail"].find(id) * 2 + 1, id])
				var vmore = root.find_child("More", true, false) if id == "tube" else null
				if vmore is Button:
					vmore.pressed.emit()
					await create_timer(0.4).timeout
					await _shot("95b_vid_tube_open")
					app._all_vids = true
					app._refresh_videos()
					await create_timer(0.3).timeout
					app.scroll.scroll_vertical = 100000
					await _shot("95c_vid_tube_all")
			main.pop()
			await create_timer(0.5).timeout


func _studio_shots(p) -> void:
	## 1.8: VidTube Studio's four tabs and Mail's brand deals, on a channel
	## made through the game's own calls (a promotion running, a deal ready).
	var g = root.get_node("Game")
	g._pc_grant(["camera", "editor", "tube", "studio", "mail"])
	g.pc["parts"]["storage"] = 3
	g.channel["subs"] = 2400.0
	for i in 5:
		g.recordings = []
		g.record_video(["gaming", "cooking", "tech", "cars", "vlogs"][i], 3, 80 + i)
		var id: int = int(g.recordings[-1]["id"])
		g.edit_video(id)
		g._tick_videos(g.edit_left_s(id) + 1.0)
		var bp: Array = g.best_pick(id)
		g.upload_video(id, int(bp[0]), int(bp[1]))
		g._tick_videos(g.upload_left_s(id) + 0.5)
		g._tick_videos(20.0 * 3600.0)
	var live: Array = g.videos.filter(func(v): return String(v["state"]) == "live")
	if not live.is_empty():
		g.promote(int(live[-1]["id"]), 1)
		g._tick_videos(6.0 * 3600.0)
	g.channel["sponsors"] = []
	g._new_sponsor()
	g._new_sponsor()
	if g.sponsors().size() > 1:
		g.sponsors()[1]["state"] = "ready"
		g.sponsors()[1]["got"] = g.sponsors()[1]["pay"] * 0.8
	g.channel["uploaded"] = maxi(10, int(g.channel["uploaded"]))
	p.shell._sync_icons()
	await create_timer(0.3).timeout
	var vid: int = int(live[-1]["id"]) if not live.is_empty() else -1
	if _desk():
		for w in p.shell.windows():
			p.shell.close_window(w)
		p.shell.open_app("studio")
		var sw = p.shell.window_of("studio")
		await _shot("98_studio_overview")
		sw.app.open_vid = vid
		sw.app.show_tab(1)
		await _shot("98_studio_videos")
		sw.app.show_tab(2)
		p.shell.open_app("mail")
		await _shot("98_studio_promote_mail")
		for w in p.shell.windows():
			p.shell.close_window(w)
		p.shell.open_app("studio")
		p.shell.window_of("studio").app.show_tab(3)
		await _shot("98_studio_team")
		for w in p.shell.windows():
			p.shell.close_window(w)
	else:
		main.set("_last_push_ms", -100000)
		p.shell.icon("studio").pressed.emit()
		await create_timer(0.7).timeout
		var app = main._stack[-1].app
		await _shot("98_studio_overview")
		app.scroll.scroll_vertical = 100000
		await _shot("98_studio_overview_more")
		app.open_vid = vid
		app.show_tab(1)
		await create_timer(0.2).timeout
		await _shot("98_studio_videos")
		app.show_tab(2)
		await create_timer(0.2).timeout
		await _shot("98_studio_promote")
		app.show_tab(3)
		await create_timer(0.2).timeout
		await _shot("98_studio_team")
		main.pop()
		await create_timer(0.5).timeout
		main.set("_last_push_ms", -100000)
		p.shell.icon("mail").pressed.emit()
		await create_timer(0.7).timeout
		await _shot("99_mail_deals")
		main.pop()
		await create_timer(0.5).timeout
func _game_shots(app) -> void:
	## 1.8: each of the six recording games in the real Camera window, part
	## way through a round (its own clock run on, nobody playing), so every
	## device's sheet shows them. Each take starts with that game (Keep this
	## style's way in).
	var ids: Array = load("res://scripts/pc/minigames/mini_games.gd").IDS
	for id in ids:
		if app.game != null and is_instance_valid(app.game):
			app.game.queue_free()
		app.game = null
		if app.stage != null and is_instance_valid(app.stage):
			app.stage.queue_free()
		app.stage = null
		app.taking = false
		await process_frame
		app.keep_first = String(id)
		app._start_take()
		await create_timer(0.3).timeout
		if app.game == null:
			continue
		app.game.manual = true
		app.game.reduced = true   # a still picture: no blink half way through
		while app.game.t < 3.0 + 7.4 and app.game.state != 4:
			app.game.advance(1.0 / 30.0)
		await create_timer(0.2).timeout
		await _shot("91_take_%s" % id)
	# The take's end: a strong one, with Keep this style (pressed).
	var guard := 0
	while app.taking and app.game != null and guard < 4:
		app._on_round(88)
		guard += 1
	await create_timer(0.6).timeout
	if app.keep_b.visible:
		app._keep_style()
	await create_timer(0.3).timeout
	await _shot("91_take_result")


func _play_rounds(pg, kind: String) -> void:
	## A computer: a round or two through the game's own page, so its Last
	## spin and This visit lists show real rounds. Each call is guarded, so a
	## page without that method is shot as it is.
	if pg == null or not is_instance_valid(pg):
		return
	for k in 2:
		match kind:
			"slots":
				if pg.has_method("spin"):
					pg.spin()
				await create_timer(3.2).timeout
			"roulette":
				var cells = pg.get("_cells")
				if cells is Dictionary and (cells as Dictionary).has("red"):
					(cells["red"] as Button).pressed.emit()
				if pg.has_method("_on_spin"):
					pg._on_spin()
				await create_timer(6.0).timeout
			"blackjack":
				if pg.has_method("_on_deal"):
					pg._on_deal()
				await create_timer(1.6).timeout
				if pg.has_method("_on_stand"):
					pg._on_stand()
				await create_timer(2.6).timeout
			"sicbo":
				var cells = pg.get("_cells")
				if cells is Dictionary and (cells as Dictionary).has("small"):
					(cells["small"] as Button).pressed.emit()
				if pg.has_method("_on_roll"):
					pg._on_roll()
				await create_timer(3.0).timeout
			"tower":
				if pg.has_method("_on_go"):
					pg._on_go()
				await create_timer(0.5).timeout
				if pg.has_method("_on_pick"):
					pg._on_pick(k)
				await create_timer(1.2).timeout
				var r = root.get_node("Game").ui.get("tower_round")
				if r is Dictionary and not bool(r.get("over", true)) and pg.has_method("_on_go"):
					pg._on_go()   # cash out what the pick won
				await create_timer(1.2).timeout


func _aim(page, node) -> void:
	## Scrolls a page so a card sits near the top (shots follow the layout, not a fixed offset).
	if page == null or node == null or not is_instance_valid(node):
		return
	await process_frame
	page.scroll.scroll_vertical = int(maxf(0.0, node.global_position.y - page.scroll.global_position.y + page.scroll.scroll_vertical - 120.0))
	await process_frame


func _desk() -> bool:
	return bool(root.get_node("Kit").desktop)


var _inv_k := 1


func _inv():
	## Invest's page on show: Property (the phone's Invest tab, a computer's
	## Property section), or since 1.7 the Shares or Crypto page hosted in
	## the Stocks or Coin Wallet app.
	if _inv_k == 1:
		return main._pages[main._current] if _desk() else main.page(2)
	var app := "stocks" if _inv_k == 0 else "wallet"
	if _desk():
		var pcp = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
		var w = pcp.shell.window_of(app) if pcp != null and pcp.shell != null else null
		return w.app.hosted_page() if w != null else main._pages[main._current]
	var top = main._stack.back() if not main._stack.is_empty() else null
	return top.app.hosted_page() if top != null and top.get("app") != null and top.app.hosted_page() != null else main.page(2)


func _inv_tab(k: int) -> void:
	## Invest's Shares (0), Property (1) or Crypto (2). Shares and Crypto
	## open their apps on the PC (1.7).
	_inv_k = k
	main._clear_stack()
	if _desk():
		var pcp = main._pages[main.SEC_PC] if main._pages.size() > main.SEC_PC else null
		if pcp != null and pcp.shell != null:
			for w in pcp.shell.windows():
				pcp.shell.close_window(w)
		if k == 1:
			main.show_page(main.SEC_PROPERTY)
		else:
			main.open_pc("stocks" if k == 0 else "wallet")
	else:
		main.show_page(2)
		main.page(2)._seg.select(k, true)
		if k != 1:
			main.set("_last_push_ms", -100000)
			main.open_pc("stocks" if k == 0 else "wallet")


func _view(v: String, make: Callable) -> void:
	## One of Profile's views as a player sees it: on a computer Profile hosts
	## Rivals and Records, and Achievements, Stats and Rebirth are sections
	## (main._open_profile_view); a phone pushes the page.
	if _desk():
		main._open_profile_view(v)
		await create_timer(0.6).timeout
	else:
		main.push(make.call())


func _view_page():
	## The view opened by _view(): a Profile view, or (Achievements, Stats,
	## Rebirth on a computer since 1.4) the section itself.
	if _desk():
		if main._current != 4:
			return main._pages[main._current]
		var h = main.page(4).get("_hosted")
		if h != null:
			return h
	return _top()


func _view_done() -> void:
	if _desk():
		if main._current != 4:
			main.show_page(4)
		main.page(4).open_view("overview")
	else:
		main.pop()


func _saves_shot() -> void:
	## Settings > Saves.
	main.set("_last_push_ms", -100000)
	main.push(SavesPage.new())
	await create_timer(0.8).timeout
	await _shot("23j_saves")
	main.pop()
	await create_timer(0.6).timeout


func _top():
	## The page in front: the top pushed page, else the current section
	## (on a computer Goals, Casino and Settings are sections, not pushed).
	return main._stack[-1] if not main._stack.is_empty() else main._pages[main._current]


func _section(p) -> void:
	## Opens Goals, Casino or Settings: pushed on a phone, a section on a computer.
	_home = main._current
	main.push(p)


func _back() -> void:
	## Leaves what _section opened: a pop on a phone, the section before on a computer.
	if _desk() and main._stack.is_empty() and main._current > 4:
		main.show_page(_home)
		return
	main.pop()


func _wheel_sheet(n: Node) -> Node:
	if n is WheelSheet:
		return n
	for c in n.get_children():
		var r := _wheel_sheet(c)
		if r != null:
			return r
	return null
