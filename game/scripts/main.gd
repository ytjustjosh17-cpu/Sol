extends Control
## Root: background, pages with transitions, the glass tab bar, back gesture
## handling and the update prompt.

var _content: Control
var _pane: Control        # big screens: pushed pages open here, beside the tab page (list and detail)
var _laying := false
var _pages: Array = []
var _nav: NavBar
var _current := 0
var _toured := {}   # sections opened this sitting (a secret)
var _back_armed := false
var _stack: Array = []
var back_btn: Button   # bottom right, under the thumb; shown while a page is open
var cash_pill: Control  # top right on every screen but Earn: what you can spend
var _cash_l: Label
var _last_push_ms := -10000
var _last_tab := -1        # the tab asked for last, and when (tab_request)
var _last_tab_ms := -10000
# Desktop (Kit.desktop): a sidebar, a status bar and an inspector replace the
# tab bar, the cash pill and back. Sections 5 and up (Goals, Casino,
# Settings, then My PC, Property, Bank, Achievements, Stats and Rebirth) are
# made the first time they open. Section 2 (Invest) is not made on a
# computer: asking for it opens Property or My PC. Since 1.7 Shares and
# Crypto are apps on the PC (section 10, the old Crypto, is never made).
var sidebar: Control   # DeskSidebar, by path: a phone never compiles it
var topbar: Control    # DeskTopBar
var _pane_bg: ColorRect
const DESK_SECTIONS := ["Goals", "Casino", "Settings", "My PC", "Property", "Crypto", "Bank", "Achievements", "Stats", "Rebirth"]   # sections 5 to 14 (10 unused since 1.7)
const SEC_GOALS := 5
const SEC_CASINO := 6
const SEC_SETTINGS := 7
const SEC_PC := 8          # My PC (1.7; was Shares)
const SEC_PROPERTY := 9
const SEC_BANK := 11
const SEC_ACH := 12
const SEC_STATS := 13
const SEC_REBIRTH := 14
const SEC_LAST := 14
## Desktop Quit: what ends the game once it is saved. A test swaps it for a stub.
var quit_fn: Callable = func(): get_tree().quit()
var _closing := false   # the window is closing, waiting for the cloud save


var _hid := []   # the frame, press, taps and cash of the last save as the tab hid


func _web_hide_save() -> void:
	## Saves as the tab hides. A hidden tab runs no frames, so when it is then
	## closed (or taken over) the game is just as it was saved, and a second
	## save would only move its time on: the hours hidden were never paid (r7).
	## (A press can land between two frames: that is something to save.)
	var at := [Engine.get_process_frames(), Game.last_press(), Game.taps, Game.cash]
	if Game.sim_time >= 0.0 or at == _hid:
		return
	_hid = at
	Game.tab_hidden(true)   # r13: a hand in play is saved as leaving it would pay, as on a phone
	Game.save_game()


func _web_shown() -> void:
	## The tab is back, still alive: the hand plays on, so the file is the live
	## game again (or the hand would be paid twice).
	_hid = []
	Game.tab_hidden(false)


func _ready() -> void:
	if Game.save_held != "":   # 1.8 (S1): a newer Sol's save, or one that didn't load whole: one calm page, no game over it
		add_child(Lazy.page(Lazy.SAVE_BLOCKED_PAGE))
		set_process_input(false)
		set_process_unhandled_key_input(false)
		return
	if Lazy.warm_wanted():
		Lazy.warm(get_tree())   # speed pass: later pages compile on a worker thread
	add_child(CloudSync.new())   # 1.9.x: one cloud code per game, kept up to date (CloudSync.me)
	WebHost.keep_storage()   # 1.10 D2: a browser keeps the games when space runs low
	WebHost.watch_hide(_web_hide_save, _web_shown)   # 1.12: a phone browser saves when it hides the tab
	WebHost.watch_tabs(func(last_save: bool):   # r7: Sol was opened in another tab
		if last_save:
			_web_hide_save()
		Game.save_blocked = true
		get_tree().paused = true
		AudioServer.set_bus_mute(0, true))
	WebHost.watch_no_save(_web_no_save)
	Game.secret_found.connect(_on_secret)
	for sh in Game.secrets_held:   # found while the save loaded (back after a week away)
		_on_secret.call_deferred(String(sh[0]), float(sh[1]))
	Game.secrets_held.clear()
	var ed_left := func():
		Game.editor_gone = false
		Kit.toast("Your video editor left: no money for the wage")
	Game.editor_left.connect(ed_left)
	if Game.editor_gone:   # while the save loaded (time away)
		ed_left.call_deferred()
	# The Settings switch decides, both ways (the project default is off).
	DisplayServer.screen_set_keep_on(bool(Game.ui.get("keep_awake", false)))
	# Save trouble is said in a toast, never a pop-up: once at start (a
	# damaged or newer save), and when a write fails.
	if not Game.save_trouble.is_connected(Kit.toast):
		Game.save_trouble.connect(Kit.toast)
	if Game.load_notice != "":
		get_tree().create_timer(1.0).timeout.connect(Kit.toast.bind(Game.load_notice))
	if WebHost.on():   # 1.12 Move: a link with a backup code opened the game
		# Loaded by path: naming the class here would compile Settings and Saves at start (small_draw_test).
		get_tree().create_timer(1.2).timeout.connect(func(): load("res://scripts/move_device.gd").from_link())
	var crash_got := Game.settle_crash_round()   # r8: a climb the app closed on
	if crash_got > 0.0:
		get_tree().create_timer(1.0).timeout.connect(Kit.toast.bind("Crash: Auto stop paid %s" % Game.money_short(crash_got)))
	elif Game.crash_lost > 0.0:   # r13: the loss was never said
		get_tree().create_timer(1.0).timeout.connect(Kit.toast.bind(Game.crash_lost_words()))
	Game.night_closed.connect(Kit.toast)
	PcNews.start()   # 1.7: a toast and a dot when a download or upload finishes
	# Default font for everything, including overlays.
	var th := Theme.new()
	th.default_font = UI.REG
	if Kit.desktop:
		DeskUI.theme_into(th)   # tooltips, scroll bars, amount boxes
	get_tree().root.theme = th
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_content)
	_pane = Control.new()
	_pane.name = "DetailPane"
	_pane.mouse_filter = Control.MOUSE_FILTER_PASS
	_pane.clip_contents = true
	_pane.visible = false
	add_child(_pane)
	if Kit.desktop:
		# The inspector is a step lighter than the page beside it.
		_pane_bg = ColorRect.new()
		_pane_bg.color = UI.DESK_INSPECTOR
		_pane_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_pane_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pane.add_child(_pane_bg)
	var line := ColorRect.new()   # a hairline between the list and the detail
	line.color = UI.DESK_LINE if Kit.desktop else UI.RAISED
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.anchor_bottom = 1.0
	line.offset_right = 1.0
	_pane.add_child(line)

	var earn := EarnPage.new()
	# A computer has no Invest tab: Shares, Property and Crypto are sections.
	# Every tab but Earn is made the first time it opens (page(i), start-up
	# speed): their scripts compile then, not before the first frame.
	_pages = [earn, null, null, null, null]
	for p in _pages:
		if p == null:
			continue
		_content.add_child(p)
		p.visible = false
		if p.has_signal("push_page"):
			p.push_page.connect(func(q: Control): push(q, true))
	earn.open_tab.connect(tab_request)   # the next step line can open a tab
	# Achievements are quiet: the round dot on Profile says one is waiting.
	Game.goal_done.connect(func(scope: String, text: String, reward: float):
		Kit.celebrate(String(DONE_TITLES.get(scope, "Goal done")), Data.act_words(text) + " · claim it in Goals", Game.money_short(reward),
			func(): return Game.rewards.any(func(r): return String(r.get("kind", "")) == "goal" and String(r.get("title", "")).begins_with(text))))   # claimed while it waited: nothing to claim
	Game.rival_beaten.connect(func(i: int):
		var r: Array = Data.RIVALS[i]
		Kit.haptic("success")
		Kit.toast("Passed %s · now #%d" % [r[0], Data.RIVALS.size() - i], true, "rival"))
	Game.deal_ready.connect(func(_d): _show_deal())
	# Shares pay on the hour: one quiet note when it lands.
	Game.dividends_paid.connect(func(v: float):
		if v >= 0.01:
			Kit.toast("Dividends paid · +" + Game.money_short(v)))
	var dt := Timer.new()
	dt.wait_time = 1.0
	dt.autostart = true
	dt.timeout.connect(_show_deal)
	dt.timeout.connect(_told_missed)
	dt.timeout.connect(_update_badges)
	dt.timeout.connect(_show_sun)
	add_child(dt)
	Game.game_reset.connect(_on_other_game)
	Game.golden_sun.connect(func():
		_sun_pending = true
		_show_sun())
	Game.market_news.connect(func(item: Dictionary):
		# Only tell the player about news that touches what they own.
		var sym := String(item.get("sym", ""))
		var mine := Game.shares.has(sym) or Game.coins.has(sym)
		for k in Game.shares.keys():
			if Game.sector_of(k) == sym:
				mine = true
		if mine and not bool(Game.ui.get("news_quiet", false)):
			if item.has("mine"):
				Kit.toast("%s · mining ×%s" % [item["text"], str(snappedf(1.0 + float(item["pct"]) / 100.0, 0.1))], bool(item["mine"]))
			else:
				Kit.toast("%s · %s" % [item["text"], Plain.change(float(item["pct"]))], float(item["pct"]) >= 0.0))
	Game.expansion_done.connect(func(id: String, stage: int):
		Kit.haptic("success")
		Kit.toast("%s · stage %d" % [Game.biz[id]["name"], stage], true))

	_nav = NavBar.new()
	_nav.anchor_left = 0.0
	_nav.anchor_right = 1.0
	_nav.anchor_top = 1.0
	_nav.anchor_bottom = 1.0
	# Soft fade so list rows melt away behind the floating tab bar.
	var fade := TextureRect.new()
	var grad := Gradient.new()
	# Dense under the bar: text behind it must not read through the glass (a3 M10).
	grad.set_color(0, Color(UI.BG, 0.0))
	grad.set_color(1, Color(UI.BG, 1.0))
	grad.add_point(0.45, Color(UI.BG, 0.94))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	fade.texture = gt
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	fade.offset_top = -120
	fade.name = "BottomFade"
	add_child(fade)
	# And a short one at the top, so scrolled content slips away under the
	# status bar and the cash pill instead of running into them.
	var top_fade := TextureRect.new()
	var tgrad := Gradient.new()
	tgrad.set_color(0, Color(UI.BG, 0.96))
	tgrad.set_color(1, Color(UI.BG, 0.0))
	var tgt := GradientTexture2D.new()
	tgt.gradient = tgrad
	tgt.fill_from = Vector2(0, 0)
	tgt.fill_to = Vector2(0, 1)
	tgt.width = 4
	tgt.height = 64
	top_fade.texture = tgt
	top_fade.stretch_mode = TextureRect.STRETCH_SCALE
	top_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_fade.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_fade.offset_bottom = Kit.top_inset + 56.0
	top_fade.name = "TopFade"
	add_child(top_fade)
	_build_top_strip()
	_build_update_band()
	add_child(_nav)
	_nav.tab_selected.connect(_on_nav_tab)
	# Back sits next to the tab bar on the right, where the thumb rests.
	back_btn = UI.flat_button()
	back_btn.name = "BackButton"
	var bglass := GlassPanel.new(32.0, Color(0.035, 0.133, 0.145, 0.85), 12.0)
	bglass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bglass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_btn.add_child(bglass)
	var chev := Icon.new("back", UI.TEXT, 24.0)
	chev.position = Vector2(20, 20)
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_btn.add_child(chev)
	back_btn.resized.connect(func(): chev.position = ((back_btn.size - Vector2(24, 24)) * 0.5).round())
	back_btn.anchor_left = 1.0
	back_btn.anchor_right = 1.0
	back_btn.anchor_top = 1.0
	back_btn.anchor_bottom = 1.0
	back_btn.visible = false
	back_btn.pressed.connect(func():
		if not _stack.is_empty():
			if _back_used_first():
				return
			_pop_from(_stack.back()))
	Kit.press_fx(back_btn)
	add_child(back_btn)
	# Cash you can spend, always in view (Earn already shows it big).
	cash_pill = GlassPanel.new(20.0, Color(0.035, 0.133, 0.145, 0.96), 10.0)   # near solid: readable over any content
	cash_pill.name = "CashPill"
	cash_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cash_pill.anchor_left = 1.0
	cash_pill.anchor_right = 1.0
	_cash_l = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	_cash_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cash_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cash_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cash_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cash_pill.add_child(_cash_l)
	# Auto deposit: a small bank icon while earnings go to the bank, so a
	# cash figure that stays still reads as meant.
	_cash_bank = Icon.new("bank", UI.TEXT, 16.0)   # the money is going to the bank (TEXT: gold is the casino's)
	_cash_bank.name = "CashBank"
	_cash_bank.position = Vector2(14.0, 10.0)
	_cash_bank.visible = false
	cash_pill.add_child(_cash_bank)
	add_child(cash_pill)
	Game.changed.connect(_update_cash)

	if Kit.desktop:
		_build_desk_frame()
	get_viewport().size_changed.connect(_apply_safe_area)
	Kit.layout_changed.connect(func(_l: bool): _apply_safe_area())
	# Claimed money flies here: the cash on show. The status bar's (a
	# computer, off Earn), the cash pill, or Earn's big number.
	Kit.cash_target = func() -> Vector2:
		if topbar != null and topbar.cash_shown():
			return topbar.cash_center()
		if topbar == null and cash_pill.visible:
			return cash_pill.get_global_rect().get_center()
		var big := _pages[0].find_child("CashLabel", true, false) as Control
		return big.get_global_rect().get_center() if big != null else Vector2(get_viewport_rect().size.x * 0.5, 80.0)
	_apply_safe_area()
	_pages[0].visible = true
	if sidebar == null:
		_nav.set_active(0)
	if sidebar != null:
		sidebar.set_active(0)
		_crumb(_pages[0], "", "none")

	# After updating to a new release, a quiet dot on Profile says there is
	# something new to read (never a toast over the page). Opening What's new
	# clears it. A brand-new game has nothing to catch up on.
	if String(Game.ui.get("seen_new", "")) != Data.RELEASE and Game.taps == 0 and Game.biz.is_empty():
		Game.ui["seen_new"] = Data.RELEASE
	Game.note_screen(NavBar.TABS[0][1])
	Updater.update_available.connect(_on_update)
	Updater.update_ready.connect(_on_update_ready)
	Updater.state_changed.connect(_update_badges)
	Updater.state_changed.connect(_sync_update_band)
	if OS.has_feature("android"):
		get_tree().create_timer(3.0).timeout.connect(func(): Updater.check())
	Guide.maybe_start.call_deferred(self)   # first-time guide for a brand-new game


func push(p: Control, from_tab := false) -> void:
	## Slides a detail page in from the right, over the current tab. On big
	## screens (Kit.detail_pane) it opens in the pane beside the tab page
	## instead; a new pick on the tab page replaces what the pane shows.
	## Repeated taps while a page is sliding in don't stack copies.
	var now_ms := Time.get_ticks_msec()
	if Kit.desktop:
		var sec := _desk_section_of(p)
		if sec >= 0:
			# Goals, Casino, Settings, Bank, Achievements, Stats and Rebirth
			# are sections of their own on a computer: every link that pushed
			# one (the claim list, the next step, the casino's unlock) opens it.
			p.queue_free()
			tab_request(sec)
			return
	# Desktop: a "desk_full" page (Bank) covers the section area, and pages
	# opened from it stay there too. A pick on the section page swaps between
	# the two (a full page for what the inspector shows, or back).
	var full := _desk_full(p)
	var under_full := not _stack.is_empty() and _desk_full(_stack[0])
	var swap := from_tab and not _stack.is_empty() and (full or under_full)
	var cover := (full and (_stack.is_empty() or swap)) or (under_full and not swap)
	var in_pane := Kit.detail_pane and not cover
	var replace := in_pane and from_tab and not _stack.is_empty()
	var same: bool = not _stack.is_empty() and _stack.back().get_script() == p.get_script()
	if same and Lazy.is_a(p, Lazy.PC_APP_PAGE) and String(_stack.back().get("app_id")) != String(p.get("app_id")):
		same = false   # one PC app opening another (the Miner's Upgrade parts): a new page
	if (now_ms - _last_push_ms < 450 and not Kit.fresh_press()) or (same and not Lazy.is_a(p, Lazy.ASSET_DETAIL) and not replace and not (swap and not full)):
		p.queue_free()
		return
	_last_push_ms = now_ms
	Kit.page_opened(p)
	if swap:
		_clear_stack()   # the section page shows again, the inspector closes
	elif replace:
		for q in _stack:
			_stop_push(q)
			q.queue_free()
		_stack.clear()
	(_pane if in_pane else _content).add_child(p)
	if in_pane:
		_reserve_bar(p)
	GameLog.info("ui", "Open %s" % (p.title if "title" in p else p.name))
	Game.note_screen(_screen_name(p))
	p.push_page.connect(push)
	p.pop_page.connect(func(): _pop_from(p))
	var w := _content.size.x
	var under: Control = _stack.back() if not _stack.is_empty() else _pages[_current]
	_stack.append(p)
	if Kit.desktop:
		var from := _home_name(p)   # a section's own name ("Shares", not "Invest")
		if under != _pages[_current] and under.get("title") != null and String(under.get("title")) != "":
			from = String(under.get("title"))
		_crumb(p, from, "close" if in_pane and _stack.size() == 1 else "back")
	_sync_back()
	_light_tab()
	if in_pane:
		_apply_safe_area()   # opens the pane (the tab page narrows beside it)
		_slide_into_pane(p, null if under == _pages[_current] else under)
		return
	p.position.x = w
	if p.has_method("entered"):
		p.entered.call_deferred()
	# Building a page can take a frame; start the slide after it so the
	# first part of the motion isn't skipped on the phone.
	var t := p.create_tween().set_parallel(true)
	p.set_meta("push_tw", t)
	t.tween_property(p, "position:x", 0.0, Motion.d(0.38)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.tween_property(under, "position:x", -w * 0.25, Motion.d(0.38)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.tween_property(under, "modulate:a", 0.4, Motion.d(0.34))
	t.pause()
	_play_after_build(t)
	t.chain().tween_callback(func():
		# Only hide the page underneath while this page is open (another may
		# be on top of it by now: a slow phone still slid when it came).
		if is_instance_valid(under) and _stack.has(p):
			under.visible = false)


static func _screen_name(p: Control) -> String:
	## The kind of page for the visit notes ("BusinessDetail", "BankPage"),
	## never its title, so no company or coin names end up in the summary.
	var sc: Script = p.get_script()
	if sc != null and sc.get_global_name() != "":
		return String(sc.get_global_name())
	return String(p.name)


func _light_tab() -> void:
	## The tab bar lights the tab the open page belongs to: a company page
	## lights Business; any other page (a PC app) the tab you came from.
	if sidebar != null:
		return
	var lit := _current
	for q in _stack:
		if Lazy.is_a(q, Lazy.BUSINESS_DETAIL):
			lit = 1
	_nav.set_active(lit)


func _play_after_build(t: Tween) -> void:
	## Waits out the slow frame that built the page, so the slide starts
	## smoothly instead of jumping half way.
	await get_tree().process_frame
	await get_tree().process_frame
	if t.is_valid():
		t.play()


func _slide_into_pane(p: Control, prev: Control) -> void:
	## The pane's page fades in with a short slide; the tab page stays put.
	if p.has_method("entered"):
		p.entered.call_deferred()
	p.modulate.a = 0.0
	p.position.x = 0.0 if Motion.reduced() else 24.0
	var t := p.create_tween().set_parallel(true)
	p.set_meta("push_tw", t)
	t.tween_property(p, "modulate:a", 1.0, Motion.d(0.22))
	t.tween_property(p, "position:x", 0.0, Motion.d(0.32)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.pause()
	_play_after_build(t)
	t.chain().tween_callback(func():
		if prev != null and is_instance_valid(prev) and _stack.has(p):
			prev.visible = false)


func _back_used_first() -> bool:
	## A page may use Back for something smaller first (Page.back_first()).
	var top: Control = _stack.back()
	return top is Page and (top as Page).back_first()


func _pop_from(p: Control) -> void:
	## Only the page on top may close itself (stops double back taps skipping pages).
	if not _stack.is_empty() and _stack.back() == p and not _match_asks(p):
		pop()


func _match_asks(only: Control = null, quitting := false) -> bool:
	## A computer: closing My PC mid-match (a breadcrumb, the mouse's back
	## button, a sidebar click or key) asks "Leave match?" in Landfall first.
	if not Kit.desktop or Game.lf_open().is_empty():
		return false
	var pages: Array = []
	pages.append_array(_stack)
	if quitting:
		pages.append_array(_pages)   # the My PC section counts too, even behind another one
	for q in pages:
		if q != null and (only == null or q == only) and Lazy.is_a(q, Lazy.PC_DESKTOP) and q.shell != null and q.shell.match_asks(quitting):
			if quitting and q in _pages and (_current != SEC_PC or not _stack.is_empty()):
				show_page(SEC_PC)   # the question has to be seen
			return true
	return false


func _quit_called_off() -> void:
	## Game and the log closed up when they heard the close; the app is staying.
	Game.notification(NOTIFICATION_APPLICATION_RESUMED)
	GameLog.notification(NOTIFICATION_APPLICATION_RESUMED)


func pop() -> void:
	if _stack.is_empty():
		return
	var p: Control = _stack.pop_back()
	_stop_push(p)
	_left(p)
	if back_btn != null and back_btn.visible:
		_last_back_ms = Time.get_ticks_msec()   # Back leaves the bar now (_on_nav_tab)
	_sync_back()
	_light_tab()
	if p.get_parent() == _pane:
		_pop_pane(p)
		return
	var under: Control = _stack.back() if not _stack.is_empty() else _pages[_current]
	var w := _content.size.x
	under.visible = true
	Game.note_screen(_screen_name(under) if not _stack.is_empty() else _tab_name(_current))
	Kit.tick(5)
	var t := p.create_tween().set_parallel(true)
	# Same curve as the push, in reverse: smooth, no snap at the end.
	t.tween_property(p, "position:x", w, Motion.d(0.32)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.tween_property(under, "position:x", 0.0, Motion.d(0.32)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.tween_property(under, "modulate:a", 1.0, Motion.d(0.28))
	t.chain().tween_callback(p.queue_free)


func _left(p: Control) -> void:
	## A page on its way out is still on screen for a moment: tell it now.
	if p.has_method("on_leaving"):
		p.on_leaving()


func _pop_pane(p: Control) -> void:
	## Back in the pane: the page fades out; the last one closes the pane.
	var under: Control = _stack.back() if not _stack.is_empty() else null
	if under != null:
		under.visible = true
		under.modulate.a = 1.0
		under.position.x = 0.0
	Game.note_screen(_screen_name(under) if under != null else _tab_name(_current))
	Kit.tick(5)
	var t := p.create_tween().set_parallel(true)
	t.tween_property(p, "modulate:a", 0.0, Motion.d(0.18))
	if not Motion.reduced():
		t.tween_property(p, "position:x", 24.0, Motion.d(0.22)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.chain().tween_callback(func():
		p.queue_free()
		if _stack.is_empty():
			_apply_safe_area())   # closes the pane: the tab page gets its full width back


func _kill_tab_tween(page: Control) -> void:
	if not page.has_meta("tab_tw"):
		return
	var t = page.get_meta("tab_tw")
	if t is Tween and t.is_valid():
		t.kill()


func _stop_push(p: Control) -> void:
	## Stops a page's slide-in if it is still running (fast back taps).
	if not p.has_meta("push_tw"):
		return
	var t = p.get_meta("push_tw")
	if t is Tween and t.is_valid():
		t.kill()


func _clear_stack() -> void:
	for p in _stack:
		_stop_push(p)
		p.queue_free()
	_stack.clear()
	_sync_back()
	var base: Control = _pages[_current]
	base.position.x = 0.0
	base.modulate.a = 1.0
	base.visible = true
	_apply_safe_area()   # closes the detail pane if it was open


const TAB_DEBOUNCE_MS := 350
const BACK_GUARD_MS := 400   # a tab tap this soon after Back is Back's own second tap
var _last_back_ms := -100000


func _on_nav_tab(i: int) -> void:
	## A tap on the tab bar. Back sits in the bar while a page is open and
	## the tabs slide over when it goes, so a fast double tap on Back used to
	## land its second tap on Profile: a tap that soon after Back is dropped.
	if Time.get_ticks_msec() - _last_back_ms < BACK_GUARD_MS:
		return
	tab_request(i)



func tab_request(i: int) -> void:
	## A tap on a tab (or a line that opens one). A quick second tap on the
	## same tab is the same request: it is ignored, so it can't cut the
	## fade short or jump the page back to the top.
	var now_ms := Time.get_ticks_msec()
	if i == _last_tab and now_ms - _last_tab_ms < TAB_DEBOUNCE_MS:
		return
	_last_tab = i
	_last_tab_ms = now_ms
	if not Kit.desktop and not _stack.is_empty() and not Game.lf_open().is_empty() and Lazy.is_a(_stack.back(), Lazy.PC_APP_PAGE) and _stack.back().back_first():
		return   # r5: a Landfall match in play asks "Leave match?" first, as Back does (a second tap leaves)
	if _match_asks():
		return   # r7: a computer's sidebar and section keys ask too
	if not Kit.desktop and Game.night_active() and _stack.any(func(q): return Lazy.is_a(q, Lazy.CASINO_PAGE)):
		# w4: another tab leaves the casino, and that ends a Casino night: ask, as Back does.
		Kit.alert("Leave Casino night?", Game.night_leave_words(), [
			{"text": "Leave", "style": "primary", "call": func(): show_page(i)},
			{"text": "Stay", "style": "plain"}])
		return
	show_page(i)


func _on_secret(n: String, paid: float) -> void:
	Kit.toast(Game.secret_toast(n, paid), true)


func show_page(i: int) -> void:
	if Kit.desktop and i == 2:
		# Invest: Property, or My PC where Shares and Crypto live now.
		i = SEC_PROPERTY if int(Game.ui.get("invest_tab", 0)) == 1 else SEC_PC
	elif Kit.desktop and i == SEC_PROPERTY + 1:
		i = SEC_PC   # the old Crypto section
	if Kit.desktop and sidebar != null and sidebar.is_locked(i) and i != SEC_CASINO:
		sidebar.call("_open_locked", i)   # C1: Bank, Property or Goals not open yet: say when
		return
	if i >= _pages.size() or _pages[i] == null:
		if not _ensure_section(i):
			return
	_toured[i] = true
	if _toured.size() == Data.EGG_TOUR:
		Game.find_secret("tour")   # a secret: every main part in one sitting
	var leaving: Control = null   # an open detail page fades out with the tab
	if not _stack.is_empty():
		if i == _current:
			# Same tab again: slide back to its main page, one smooth move.
			while _stack.size() > 1:
				var extra: Control = _stack.pop_front()
				_stop_push(extra)
				extra.queue_free()
			pop()
			return
		leaving = _stack.pop_back()
		_stop_push(leaving)
		_left(leaving)
		_clear_stack()
		_pages[_current].visible = false
	if i == _current:
		# Re-tapping the current tab always leaves it fully shown,
		# and scrolls it back to the top (like iOS).
		var cur: Control = _pages[_current]
		_sync_invest_tab(i)
		if Kit.desktop and cur.has_method("hosted_game") and cur.call("hosted_game") != null:
			cur.call("close_game")   # Casino (7) during a game: back to the lobby
			return
		_kill_tab_tween(cur)
		cur.visible = true
		cur.modulate.a = 1.0
		cur.position.x = 0.0
		var sc = cur.get("scroll")
		if sc is ScrollContainer and sc.scroll_vertical > 0:
			var t: Tween = sc.create_tween()
			t.tween_property(sc, "scroll_vertical", 0, Motion.d(0.35)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		return
	var old: Control = _pages[_current]
	var new: Control = _pages[i]
	GameLog.info("ui", "Tab %s" % _tab_name(i))
	Game.note_screen(_tab_name(i))
	var dir := 1.0 if _order_of(i) > _order_of(_current) else -1.0
	_current = i
	_sync_invest_tab(i)
	_sync_fade()
	_update_cash()
	if sidebar != null:
		sidebar.set_active(i)
	else:
		_nav.set_active(i)
		_update_badges()
	Kit.tick(6)
	# Old page fades out quickly, new page fades in with a short slide.
	_kill_tab_tween(old)
	_kill_tab_tween(new)
	if leaving != null:
		var tl := leaving.create_tween()
		tl.tween_property(leaving, "modulate:a", 0.0, Motion.d(0.12))
		tl.tween_callback(leaving.queue_free)
	var to := old.create_tween().set_parallel(true)
	old.set_meta("tab_tw", to)
	to.tween_property(old, "modulate:a", 0.0, Motion.d(0.12))
	if not Motion.reduced():
		to.tween_property(old, "position:x", -10.0 * dir, Motion.d(0.12))
	to.chain().tween_callback(func():
		# Only hide it if the player hasn't already switched back to it.
		if _pages[_current] != old:
			old.visible = false
		old.modulate.a = 1.0
		old.position.x = 0.0)
	new.visible = true
	new.modulate.a = 0.0
	new.position.x = 0.0 if Motion.reduced() else 18.0 * dir
	var tn := new.create_tween().set_parallel(true)
	new.set_meta("tab_tw", tn)
	tn.tween_property(new, "modulate:a", 1.0, Motion.d(0.22)).set_delay(Motion.d(0.06))
	tn.tween_property(new, "position:x", 0.0, Motion.d(Motion.STANDARD)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT).set_delay(Motion.d(0.06))


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_on_back()
		NOTIFICATION_WM_CLOSE_REQUEST:
			Game.save_game()
			if not _closing and _match_asks(null, true):
				if not Game.desk_away():
					_quit_called_off.call_deferred()
			elif _closing or CloudSync.me == null:
				quit_fn.call()   # a second click on the X never waits
			else:
				_closing = true
				CloudSync.me.leave(quit_fn)   # the cloud save goes first (3 s at most)
		NOTIFICATION_APPLICATION_RESUMED:
			if OS.has_feature("android"):
				Updater.check()


var _no_save_said := false


func _web_no_save() -> void:
	## A browser that keeps nothing (private mode, storage blocked or full):
	## say so once, with the way to keep the game.
	if _no_save_said:
		return
	_no_save_said = true
	GameLog.warn("save", "The browser isn't keeping the game")
	get_tree().create_timer(1.6).timeout.connect(func():
		Kit.toast("Not saving here. Use Save to cloud."))


func _on_back() -> void:
	if Kit.close_top():
		return
	if not _stack.is_empty():
		if _back_used_first():
			return
		pop()
		return
	if Kit.desktop:
		return   # Esc on a section page: nothing to close, and never quits
	if _current != 0:
		show_page(0)
		return
	if _back_armed:
		Game.save_game()
		if OS.has_feature("web"):
			Kit.back_wants_exit = true   # the page lets the browser go back (quit does nothing there)
			return
		get_tree().quit()
		return
	_back_armed = true
	Kit.toast("Swipe again to exit")
	get_tree().create_timer(2.2).timeout.connect(func(): _back_armed = false)


var _toasted_version := ""


func _on_update(version: String) -> void:
	_update_badges()
	# A phone (or a PC set to update by itself) fetches it in the background
	# first and says so once it is ready (_on_update_ready).
	if Updater.fetches_alone():
		return
	if version != _toasted_version:
		_toasted_version = version
		Kit.toast("New version · see Profile", true)


func _on_update_ready(version: String) -> void:
	## Downloaded and checked: one quiet toast, never a pop-up.
	_update_badges()
	if version == _toasted_version:
		return
	_toasted_version = version
	if Kit.desktop:
		Kit.toast("Update ready · click Restart at the top", true)
	else:
		Kit.toast("Update ready · tap to install in Profile", true)


func _apply_safe_area() -> void:
	## Lays the frame out for the window (see docs/LAYOUT.md). Kit.rail: a
	## rail down the left with back under it, pages to its right. Otherwise
	## the tab bar along the bottom with back on its right. Kit.detail_pane:
	## pushed pages show in a pane beside the tab page. Nothing is rebuilt,
	## so open pages, pop-ups and scroll positions survive a turn, a fold or
	## a split screen.
	if _laying:
		return
	_laying = true
	var ins := _read_insets() if not Kit.desktop else Vector4.ZERO
	# 1.10.5: the browser's "Update ready" band sits under the safe area and
	# counts as more of it, so every page, pill and rail moves down for it.
	var band := _band_wanted(ins)
	Kit.top_inset = ins.x + (UPDATE_BAND_H if band else 0.0)
	if _update_band != null:
		_update_band.visible = band
		_update_band.offset_top = ins.x
		_update_band.offset_bottom = ins.x + UPDATE_BAND_H
		_update_band.offset_left = ins.z
		_update_band.offset_right = -ins.w
	Kit.bottom_inset = ins.y
	Kit.left_inset = ins.z
	Kit.right_inset = ins.w
	Kit.pane_open = Kit.detail_pane and not _stack.is_empty() and not _desk_full(_stack[0])
	Kit.relayout()   # classes with these insets (layout_changed fires if anything changed)
	var want := Kit.detail_pane and not _stack.is_empty() and not _desk_full(_stack[0])
	if want != Kit.pane_open:
		Kit.pane_open = want
		Kit.relayout()
	_laying = false
	_layout_frame()


const GESTURE_MARGIN := 6.0   # a little room above the system's swipe-up line


func _read_insets() -> Vector4:
	## Top, bottom, left and right safe-area insets in game units, read fresh
	## for the window as it is now (cut-outs, status bar, split screen).
	if Kit.fake_insets.x >= 0.0:
		return Kit.fake_insets
	var top := 0.0
	var bottom := 0.0
	var left := 0.0
	var right := 0.0
	if OS.has_feature("mobile"):
		var win := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if win.x > 0.0 and win.y > 0.0 and safe.size.x > 0.0 and safe.size.y > 0.0:
			# Some systems give the safe area in screen pixels: move it into the window.
			if safe.end.x > win.x + 1.0 or safe.end.y > win.y + 1.0:
				safe.position -= Vector2(DisplayServer.window_get_position())
			safe = safe.intersection(Rect2(Vector2.ZERO, win))
			var k := 1.0 / maxf(0.01, Kit.px_per_unit)
			top = clampf(safe.position.y * k, 0.0, 80.0)
			bottom = clampf((win.y - safe.end.y) * k, 0.0, 60.0)
			left = clampf(safe.position.x * k, 0.0, 80.0)
			right = clampf((win.x - safe.end.x) * k, 0.0, 80.0)
		bottom = maxf(bottom, GESTURE_MARGIN)
	return Vector4(top, bottom, left, right)


func _layout_frame() -> void:
	if Kit.desktop:
		_layout_desk()
		return
	var top := Kit.top_inset
	var bottom := Kit.bottom_inset
	var left := Kit.left_inset
	var right := Kit.right_inset
	var r := Kit.rail
	_nav.set_vertical(r)
	var fade := get_node_or_null("BottomFade")
	if fade != null:
		fade.visible = not r
	_sync_fade()
	_place_stack(Kit.pane_open)
	var x0 := left + 12.0 + Kit.RAIL_W if r else 0.0
	_content.anchor_left = 0.0
	_content.anchor_top = 0.0
	_content.anchor_bottom = 1.0
	_content.offset_left = x0
	_content.offset_top = top
	_content.offset_bottom = -bottom
	if Kit.pane_open:
		var pw := Kit.pane_widths()
		_content.anchor_right = 0.0
		_content.offset_right = x0 + pw.x
		_pane.visible = true
		_pane.anchor_left = 0.0
		_pane.anchor_right = 1.0
		_pane.anchor_top = 0.0
		_pane.anchor_bottom = 1.0
		_pane.offset_left = x0 + pw.x
		_pane.offset_right = -right
		_pane.offset_top = top
		_pane.offset_bottom = -bottom
	else:
		_content.anchor_right = 1.0
		_content.offset_right = -right if r else 0.0
		_pane.visible = false
	if r:
		_nav.anchor_left = 0.0
		_nav.anchor_right = 0.0
		_nav.anchor_top = 0.0
		_nav.anchor_bottom = 1.0
		_nav.offset_left = left + 12.0
		_nav.offset_right = left + 12.0 + 64.0
		_nav.offset_top = top + 12.0
		back_btn.anchor_left = 0.0
		back_btn.anchor_right = 0.0
		back_btn.anchor_top = 1.0
		back_btn.anchor_bottom = 1.0
		back_btn.offset_left = _nav.offset_left
		back_btn.offset_right = _nav.offset_right
		back_btn.offset_bottom = -(12.0 + bottom)
		back_btn.offset_top = back_btn.offset_bottom - 64.0
	else:
		_nav.anchor_top = 1.0
		_nav.anchor_bottom = 1.0
		_nav.offset_bottom = -(12 + bottom)
		_nav.offset_top = _nav.offset_bottom - 64
		back_btn.anchor_top = 1.0
		back_btn.anchor_bottom = 1.0
		back_btn.offset_bottom = _nav.offset_bottom
		back_btn.offset_top = _nav.offset_top
	var tf := get_node_or_null("TopFade")
	if tf != null:
		tf.offset_bottom = top + 56.0
	_sync_back()
	_cash_len = -1
	_update_cash()


func _place_stack(pane: bool) -> void:
	## Moves open pages between the pane and the full-screen stack when the
	## window crosses the edge (unfold, split screen, rotate). The same page
	## objects move, so their scroll and typed text stay.
	if _stack.is_empty():
		return
	var holder: Control = _pane if pane else _content
	if (_stack[0] as Control).get_parent() == holder:
		return
	Kit.moving_pages = true   # r6: a page moved on a turn hasn't been left (no night end, no settle)
	for i in _stack.size():
		var p: Control = _stack[i]
		_stop_push(p)
		var sc = p.get("scroll")
		var keep := int(sc.scroll_vertical) if sc is ScrollContainer else 0
		if p.has_method("scroll_wish"):
			keep = maxi(keep, int(p.scroll_wish()))
		p.get_parent().remove_child(p)
		holder.add_child(p)
		p.position = Vector2.ZERO
		p.modulate.a = 1.0
		p.visible = i == _stack.size() - 1
		if sc is ScrollContainer and keep > 0:
			_restore_scroll.call_deferred(sc, keep)
	Kit.moving_pages = false
	var base: Control = _pages[_current]
	_kill_tab_tween(base)
	base.position.x = 0.0
	base.modulate.a = 1.0
	base.visible = pane   # beside the pane it shows; full screen the open page covers it


func _restore_scroll(sc: ScrollContainer, v: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(sc):
		sc.scroll_vertical = v


const NAV_MIN_W := 5 * 48.0 + 12.0   # five 48 unit tabs and the bar's padding


func _place_bar() -> void:
	## The bottom bar (and back beside it when a page is open). Phones: the
	## full width less 16 at each side. Bigger screens: centred, at most 480.
	## With the rail, the rail stops above back.
	var open := not _stack.is_empty()
	if Kit.rail:
		_nav.offset_bottom = -(12.0 + Kit.bottom_inset + (64.0 + 8.0 if open else 0.0))
		return
	if Kit.size_class == Kit.COMPACT:
		# Each tab keeps 48 units: on a very narrow screen (a fold's cover,
		# 320 units) the side margins, the gap and back shrink to make room.
		var side := 16.0
		var gap := 8.0
		var bw := 64.0
		var w := get_viewport_rect().size.x
		if open and w - 2.0 * side - gap - bw < NAV_MIN_W:
			side = 8.0
			gap = 4.0
			bw = clampf(w - 2.0 * side - gap - NAV_MIN_W, 48.0, 64.0)
		_nav.anchor_left = 0.0
		_nav.anchor_right = 1.0
		_nav.offset_left = side
		_nav.offset_right = -(side + bw + gap) if open else -side
		back_btn.anchor_left = 1.0
		back_btn.anchor_right = 1.0
		back_btn.offset_right = -side
		back_btn.offset_left = -side - bw
		return
	var w := get_viewport_rect().size.x - 32.0
	var group := minf(w, 480.0 + (72.0 if open else 0.0))
	_nav.anchor_left = 0.5
	_nav.anchor_right = 0.5
	_nav.offset_left = -group * 0.5
	_nav.offset_right = group * 0.5 - (72.0 if open else 0.0)
	back_btn.anchor_left = 0.5
	back_btn.anchor_right = 0.5
	back_btn.offset_right = group * 0.5
	back_btn.offset_left = group * 0.5 - 64.0


# ---- top strip (phones): once a page scrolls, a solid strip with its name -----
# The cash pill floats top right; on a scrolled page it once sat over the
# page's own controls with the title gone (a3 M9). The strip is solid and
# takes taps, so nothing hides under the pill, and it says where you are.
const STRIP_H := 52.0
const STRIP_AT := 40.0     # scrolled this far: the page title has gone...
const STRIP_BAND_AT := 14.0   # ...sooner when it shares the cash's row: the rows under it are closer
var _strip: ColorRect
var _strip_l: Label


const UPDATE_BAND_H := 48.0
var _update_band: Button   # phone design in a browser: "Update ready · Refresh" (1.10.5)


func _build_update_band() -> void:
	## A browser with the phone design: while a new Sol waits, a band across
	## the top says so until it is tapped (one tap saves and reloads), never a
	## pop-up. The PC design has the top bar's chip instead.
	if Kit.desktop:
		return
	var b := Button.new()
	b.name = "UpdateBand"
	b.focus_mode = Control.FOCUS_NONE
	b.anchor_right = 1.0
	b.text = "Update ready · Tap to refresh"
	b.add_theme_font_override("font", UI.SEMI)
	b.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, UI.TEXT)
	b.add_theme_stylebox_override("normal", UI.box(UI.RAISED, 0))
	b.add_theme_stylebox_override("hover", UI.box(UI.RAISED, 0))
	b.add_theme_stylebox_override("pressed", UI.box(UI.TRACK, 0))
	b.add_theme_stylebox_override("disabled", UI.box(UI.RAISED, 0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.visible = false
	b.pressed.connect(func():
		Kit.tick()
		if Updater.must_wait():
			return   # r15: a round or a recording is on
		b.disabled = true
		b.text = "Updating"
		Updater.web_reload())
	add_child(b)
	_update_band = b


func _band_wanted(ins := Vector4(-1, 0, 0, 0)) -> bool:
	## Over Earn in a window too short for both (a split screen), the band
	## waits for another tab: Earn's tower and tiles need the height. The
	## browser still updates by itself when left alone (Updater).
	if _update_band == null or not Updater.web_band():
		return false
	if _current != 0 or not _stack.is_empty():
		return true
	if ins.x < 0.0:
		ins = Vector4(Kit.top_inset - (UPDATE_BAND_H if _update_band.visible else 0.0), Kit.bottom_inset, Kit.left_inset, Kit.right_inset)
	var v := get_viewport_rect().size
	var h := v.y - ins.x - ins.y - UPDATE_BAND_H
	return h >= EarnPage.TINY_H or (v.x > v.y and (Kit.wide or Kit.short))


func _sync_update_band() -> void:
	if _update_band != null and _band_wanted() != _update_band.visible:
		_apply_safe_area()


func _build_top_strip() -> void:
	_strip = ColorRect.new()
	_strip.name = "TopStrip"
	_strip.color = UI.BG
	_strip.mouse_filter = Control.MOUSE_FILTER_STOP   # a tap here never reaches a hidden control
	_strip.visible = false
	_strip_l = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_strip_l.name = "TopStripTitle"
	_strip_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_strip_l.clip_text = true
	_strip_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_strip.add_child(_strip_l)
	var line := ColorRect.new()   # a hairline under it
	line.color = UI.RAISED
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.anchor_top = 1.0
	line.anchor_bottom = 1.0
	line.anchor_right = 1.0
	line.offset_top = -1.0
	_strip.add_child(line)
	# A short fade under it, so a picture scrolling up (a company's hero)
	# slips away under the strip instead of showing a hard sliver.
	var under := TextureRect.new()
	var ug := Gradient.new()
	ug.set_color(0, Color(UI.BG, 0.9))
	ug.set_color(1, Color(UI.BG, 0.0))
	var ut := GradientTexture2D.new()
	ut.gradient = ug
	ut.fill_from = Vector2(0, 0)
	ut.fill_to = Vector2(0, 1)
	ut.width = 4
	ut.height = 32
	under.texture = ut
	under.stretch_mode = TextureRect.STRETCH_SCALE
	under.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.name = "StripFade"
	under.anchor_top = 1.0
	under.anchor_bottom = 1.0
	under.anchor_right = 1.0
	under.offset_bottom = 16.0
	_strip.add_child(under)
	add_child(_strip)


func _strip_page() -> Control:
	## The page under the cash pill: the open page, else the tab page.
	if not _stack.is_empty():
		return _stack.back()
	return _pages[_current] if _current < _pages.size() else null


func _scrolled_under() -> bool:
	## r8: something is under the top fade. At rest it only greyed the titles
	## of pages that start at the top (Casino, its games, My PC), and Earn's
	## Goals and Spend with a page open beside it.
	var p := _strip_page()
	var sc: ScrollContainer = p.get("scroll") if p != null and "scroll" in p else null
	return sc != null and is_instance_valid(sc) and sc.scroll_vertical > 0


func _process(_d: float) -> void:
	if Kit.desktop or _strip == null:
		set_process(false)
		return
	_sync_strip()


func _sync_strip() -> void:
	var p := _strip_page()
	var sc: ScrollContainer = p.get("scroll") if p != null and "scroll" in p else null
	var on: bool = cash_pill != null and cash_pill.visible and sc != null and is_instance_valid(sc) and sc.is_visible_in_tree() and sc.scroll_vertical > (STRIP_BAND_AT if p is Page and (p as Page).title_in_band() else STRIP_AT)
	if on != _strip.visible:
		_strip.visible = on
	var tf := get_node_or_null("TopFade")
	if tf != null:
		tf.visible = cash_pill != null and cash_pill.visible and not on and _scrolled_under()   # the strip is the edge now
	if not on:
		return
	var r := p.get_global_rect()
	var x0 := r.position.x - global_position.x
	var h := Kit.top_inset + STRIP_H
	if _strip.position != Vector2(x0, 0.0) or _strip.size != Vector2(size.x - x0, h):
		_strip.position = Vector2(x0, 0.0)
		_strip.size = Vector2(size.x - x0, h)
	var t := String(p.get("title")) if "title" in p else ""
	if _strip_l.text != t:
		_strip_l.text = t
	var left := maxf(Kit.margin(), (r.size.x - Kit.column_width()) * 0.5 + 4.0)
	var right := cash_pill.get_global_rect().position.x - global_position.x - x0 - 12.0
	_strip_l.position = Vector2(left, Kit.top_inset)
	_strip_l.size = Vector2(maxf(0.0, right - left), STRIP_H)


var _cash_len := -1
var _cash_bank: Icon   # the bank icon in the cash pill (Auto deposit is banking)


func _update_cash() -> void:
	## Top-right cash pill: hidden on Earn (the big number is there already).
	if cash_pill == null:
		return
	if Kit.desktop:
		cash_pill.visible = false   # the status bar shows cash on a computer...
		if topbar != null:
			topbar.set_on_earn(earn_shown())   # ...except on Earn, whose hero is the cash
		return
	cash_pill.visible = _current != 0 or not _stack.is_empty()
	if _update_band != null and _band_wanted() != _update_band.visible:
		_sync_update_band.call_deferred()   # a tab change: the band may come or go (short windows)
	# Earn doesn't scroll, and the top fade dimmed its level pill and the
	# Goals and Spend buttons: it only shows over pages that scroll.
	var tf := get_node_or_null("TopFade")
	if tf != null:
		tf.visible = cash_pill.visible and not (_strip != null and _strip.visible) and _scrolled_under()
	if not cash_pill.visible:
		if _strip != null:
			_strip.visible = false
		return
	var t := Game.cash_text(Game.shown_cash())
	var bk := Game.banking()
	if t == _cash_l.text and _cash_len == t.length() and bk == _cash_bank.visible:
		return
	_cash_l.text = t
	if t.length() == _cash_len and bk == _cash_bank.visible:
		return   # same width class: no need to measure the text again
	_cash_len = t.length()
	_cash_bank.visible = bk
	_cash_l.offset_left = 22.0 if bk else 0.0   # the figure moves over for the icon
	var w := Kit.cash_pill_w()
	cash_pill.offset_right = -16.0 - Kit.right_inset
	cash_pill.offset_left = -16.0 - Kit.right_inset - w
	cash_pill.offset_top = Kit.top_inset + 8.0
	cash_pill.offset_bottom = Kit.top_inset + 8.0 + 36.0
	var over := _strip_page()
	if over is Page:
		(over as Page).cash_wider()


const FADE_H := 120.0       # the fade over pages that scroll under the tab bar...
const FADE_PINNED_H := 76.0 # ...and only the bar's own height (its 64 and the 12 under it)


func _sync_fade() -> void:
	## The fade behind the floating tab bar: 120 tall over pages that scroll
	## under it, solid under the bar itself. A page with its buttons pinned
	## at its foot (a casino game: Spin, Deal, Draw) never scrolls there, so
	## the fade stops at the bar's top and never darkens those buttons. Earn's
	## tray is the same.
	var fade := get_node_or_null("BottomFade") as Control
	if fade == null or Kit.desktop:
		return
	var top: Control = _stack.back() if not _stack.is_empty() else null
	# Earn never scrolls either: its tray sits right on the bar.
	var pinned := Lazy.is_a(top, Lazy.CASINO_GAME) or (top == null and _current == 0)
	fade.offset_top = -((FADE_PINNED_H if pinned else FADE_H) + Kit.bottom_inset)
	var solid := fade.get_node_or_null("GuideFoot") as ColorRect
	if _guide_h <= 0.0:
		if solid != null:
			solid.visible = false
		return
	if solid == null:
		solid = ColorRect.new()
		solid.name = "GuideFoot"
		solid.color = UI.BG
		solid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		solid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fade.add_child(solid)
	solid.visible = true
	# Solid from 4 over the line down, and a soft 12 over that.
	var line_top := FADE_PINNED_H + 6.0 + _guide_h + 4.0 + Kit.bottom_inset
	fade.offset_top = -(line_top + 12.0)
	solid.offset_top = 12.0


var _guide_h := 0.0         # the guide's slim line shows, this high (0: none)
var _guide_page: Page       # the phone page keeping room for it at its end


func guide_room(h: float) -> void:
	## 1.13: the guide's slim line never covers a row. A computer's section
	## page ends above it. Over a bottom tab bar the page goes solid behind the
	## line, so rows end above it as they do at the bar, and the last row can
	## scroll clear. With the side rail it has the top row, and a title waits
	## under it.
	var p := _strip_page() as Page if h > 0.0 and not Kit.desktop else null
	if h == _guide_h and p == _guide_page and Kit.top_line == (h > 0.0 and Kit.rail):
		return
	_guide_h = h
	if is_instance_valid(_guide_page) and _guide_page != p:
		_guide_page.foot_room = 0
		_guide_page._fit_column()
	_guide_page = p
	if Kit.desktop:
		_layout_desk()
		return
	Kit.top_line = h > 0.0 and Kit.rail
	if p != null:
		p.foot_room = maxi(0, ceili(h - 6.0))   # 104 less the bar's 76: the page ends 16 above the line
		p._fit_column()
	var front := _strip_page() as Page
	if front != null:
		front._title_band()
	_sync_fade()


func earn_shown() -> bool:
	## Earn's page is on screen: its tab, with nothing over it (a page in the
	## inspector beside it still leaves it in view).
	if _current != 0:
		return false
	for p in _stack:
		if is_instance_valid(p) and p.get_parent() != _pane:
			return false
	return true


func _sync_back() -> void:
	## With a page open, the tab bar makes room for the back button.
	var open := not _stack.is_empty()
	if back_btn == null:
		return
	back_btn.visible = open and not Kit.desktop
	_sync_fade()
	_update_cash()
	_place_bar()


var _deal_open := false
var _sun_pending := false


func _on_other_game() -> void:
	## r13: a reset, a restore or another saved game: the old game's sun and
	## guide card stay behind, and a game still in its guide shows its own.
	_sun_pending = false
	_toured.clear()   # r18: the last game's tabs counted here: the secret came early, or never
	_was_picking = Game.twist_picking()   # r15: "the choice closed" was said in a game whose choice it wasn't
	var card = _pages[0].find_child("TowerCard", true, false) if not _pages.is_empty() and _pages[0] != null else null
	if card != null:
		for ch in card.get_children():
			if ch.has_method("_catch"):
				ch.queue_free()
	Guide.restart(self)


func _show_sun() -> void:
	## The sun only appears on the Earn tab; it waits there if you're elsewhere.
	if Game.biz.is_empty():
		_sun_pending = false   # r12: Reset: the old game's sun floated into the new one (none come before a company)
	if not _sun_pending or _current != 0 or not _stack.is_empty():
		return
	_sun_pending = false
	var card = _pages[0].find_child("TowerCard", true, false)
	if card and card.has_method("spawn_sun"):
		for ch in card.get_children():
			if ch.has_method("_catch"):
				return   # one sun at a time
		card.spawn_sun()
		Kit.sound("sun")
var _deal_forced := false


func open_waiting_deal() -> void:
	## From the Business tab: show the waiting deal now.
	_deal_forced = true
	Game.last_tap_at = 0.0
	_show_deal()


var _was_picking := false

# A finished goal's banner, by Game.goal_done's scope ("week": a one-day event;
# r17: month goals and event days both said "Week goal done").
const DONE_TITLES := {"daily": "Goal done", "weekly": "Week goal done", "monthly": "Month goal done", "week": "Event done", "plan": "Plan step done"}


func _told_missed() -> void:
	## A toast when the run plan's choice closes by itself or a city badge is
	## won, whatever page is up.
	if _was_picking and Game.plan_missed():
		Kit.toast(Data.PLAN_MISSED)   # (the page itself would load at start)
	_was_picking = Game.twist_picking()
	if Game.badge_new != "":   # r17: a city badge was won without a word (a toast, never a pop-up)
		Kit.toast("Badge won: %s" % Game.badge_new, true)
		Game.badge_new = ""


func _show_deal() -> void:
	## Shows the waiting deal when the player asks for it on Business. One
	## line, two choices. Nothing here opens by itself during play: time away
	## is a card on Earn, and the calendar gift ("Day 3 gift") waits in the
	## claim list (Goals, and the away card's Claim), never in a pop-up.
	if Game.deal.is_empty() or _deal_open or Kit.has_open():
		return
	if not _deal_forced:
		return  # deals never pop up by themselves: they wait on the Business tab
	var forced := _deal_forced
	_deal_forced = false
	if not forced and (not _stack.is_empty() or Game.now() - Game.last_tap_at < 4.0 or Kit._cele_open):
		return  # wait until the player is on a main tab and not tapping
	_deal_open = true
	var d: Dictionary = Game.deal
	var yes := {"text": d["yes"], "style": "primary", "call": func():
			_deal_open = false
			# r11: an offer runs out while its sheet is open and the next one takes
			# its place: the button took that one, unseen. Only the one shown.
			if Game.deal != d:
				Kit.haptic("error")
				Kit.toast("That offer has gone. Nothing was bought or sold.")
			elif Game.accept_deal():
				Kit.toast("Deal done", true)
			else:
				Kit.toast("That deal isn't possible any more")}
	if String(d["kind"]) == "order":
		# Short of cash: "Need £X more", off. A tap used to lose the offer.
		yes = Kit.buy_action(float(d["value"]), yes["call"], "Pay")
	var sh := Kit.sheet(d["title"], d["text"], [
		yes,
		{"text": "No thanks", "style": "plain", "call": func():
			_deal_open = false
			if Game.deal == d:
				Game.decline_deal()},
	])
	# Swiping the sheet away counts as "No thanks".
	sh.tree_exited.connect(func():
		_deal_open = false
		if Game.deal == d:
			Game.decline_deal())


func _update_badges() -> void:
	## Few dots: a reward to claim marks one place, Goals (Earn on a phone),
	## whatever it is for. Items or Casino: the free daily spin. Profile: an update. Opening the tab clears its dot
	## until something new arrives.
	var here := Game.unlock_open("goals")   # before Goals opens, achievements wait on their own page
	var counts := {0: Game.unclaimed() if here else Game.unclaimed("goal") + Game.unclaimed("streak"), 3: (0 if Kit.desktop or not Game.night_offered() else 1) + (0 if Kit.desktop or not Game.wheel_ready() else 1), 4: (0 if Kit.desktop or here else Game.unclaimed("ach")) + (1 if Updater.has_update() else 0)}
	# C1: a system that just opened marks where it lives (Goals on Earn,
	# Property on Invest, the Bank on Profile) until it is looked at. A
	# computer marks their own sections instead (_gate_sidebar).
	for nu in ([] if Kit.desktop else [[0, "goals"], [2, "property"], [4, "bank"]]):
		if Game.unlock_is_new(String(nu[1])):
			counts[nu[0]] = int(counts.get(nu[0], 0)) + 1
	var seen: Dictionary = Game.ui.get("dots_seen", {})
	for i in range(NavBar.TABS.size()):
		var key := str(i)
		var n := int(counts.get(i, 0))
		if i == _current or n < int(seen.get(key, 0)):
			seen[key] = n
		_nav.set_badge(i, n > int(seen.get(key, 0)) and i != _current)
		if sidebar != null and i != 0:
			sidebar.set_badge(i, n > int(seen.get(key, 0)) and i != _current, _dot_why(i))
	if sidebar != null:
		# A computer: rewards to claim mark Goals, where they are claimed,
		# medals too (Profile keeps updates and what's new).
		var extra := {SEC_GOALS: int(counts.get(0, 0)), SEC_ACH: 0 if here else Game.unclaimed("ach"), SEC_CASINO: (1 if Game.wheel_ready() else 0)}
		for si in extra.keys():
			var n := int(extra[si])
			var key := str(si)
			if _current == si or n < int(seen.get(key, 0)):
				seen[key] = n
			sidebar.set_badge(si, n > int(seen.get(key, 0)) and _current != si, _dot_why(si))
		sidebar.set_shown(SEC_CASINO, Game.casino_open())
		if _current == SEC_CASINO and not Game.casino_open():
			tab_request(0)   # C5: a Casino night ended while its section was up
		_gate_sidebar()
		# 1.7: an app that finished downloading (or a video up) marks My PC until opened.
		sidebar.set_badge(SEC_PC, PcNews.has_new() and _current != SEC_PC, PcNews.why())
	Game.ui["dots_seen"] = seen


func _gate_sidebar() -> void:
	## C1: Bank, Property and Goals show from about a third of the way, dim
	## with when they open, and wear a dot while new (Goals keeps its
	## rewards dot too).
	for gu in [[SEC_BANK, "bank"], [SEC_PROPERTY, "property"], [SEC_GOALS, "goals"]]:
		var si := int(gu[0])
		var gid := String(gu[1])
		var gopen := Game.unlock_open(gid)
		sidebar.set_gate(si, gopen, gopen or Game.unlock_progress(gid) >= Data.UNLOCK_PREVIEW, Game.unlock_block(gid))
		var fresh := gopen and Game.unlock_is_new(gid) and _current != si
		if fresh or si != SEC_GOALS:
			sidebar.set_badge(si, fresh, "New")


static func _dot_why(i: int) -> String:
	## Desktop: what a section's red dot is for, for its tooltip.
	var parts: Array = []
	match i:
		4:
			if Updater.has_update():
				parts.append("a new version")
		5:
			var n := Game.unclaimed()
			if n > 0:
				parts.append("%d %s to claim" % [n, "reward" if n == 1 else "rewards"])
		6:
			if Game.wheel_ready():
				parts.append("a free spin")
		12:
			var a := Game.unclaimed("ach")
			if a > 0:
				parts.append("%d %s to claim" % [a, "achievement" if a == 1 else "achievements"])
	if parts.is_empty():
		return ""
	var t := ", ".join(parts)
	return t.substr(0, 1).to_upper() + t.substr(1)


# ---- desktop frame (Kit.desktop) ---------------------------------------------
# Sidebar on the left, status bar along the top, the section page under it,
# and the inspector on the right for pushed pages when there is room (else
# they cover the section page). Back is the arrow in each page's header,
# Esc or the mouse's back button. See docs/LAYOUT.md "Desktop".

func _build_desk_frame() -> void:
	for n in [_nav, back_btn, cash_pill, get_node_or_null("BottomFade"), get_node_or_null("TopFade")]:
		if n != null:
			(n as CanvasItem).visible = false
	_nav.process_mode = Node.PROCESS_MODE_DISABLED
	sidebar = Lazy.page(Lazy.DESK_SIDEBAR)
	sidebar.name = "Sidebar"
	sidebar.section_selected.connect(tab_request)
	sidebar.quit_pressed.connect(desk_quit)
	add_child(sidebar)
	topbar = Lazy.page(Lazy.DESK_TOP_BAR)
	topbar.name = "TopBar"
	topbar.next_pressed.connect(_open_target)
	add_child(topbar)
	for p in _pages:
		_crumb(p, "", "none")
	sidebar.set_shown(6, Game.casino_open())
	_gate_sidebar()
	_build_away_cue()


func desk_quit() -> void:
	## The sidebar's Quit: the same as closing the window. Every node hears
	## the close (Game ends the visit and saves, DeskWindow keeps the
	## window's place, a blackjack hand settles); this one saves once more
	## and quits. Only a Landfall match in play is asked about first.
	GameLog.info("ui", "Quit from the sidebar")
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)


var _away_cue: Control


func _build_away_cue() -> void:
	## A PC left alone goes away (Game.desk_away(): no input for a while, or
	## in the background) and the screen stands still. A quiet veil says how
	## to come back. That click only brings you back (main.gd _input swallows
	## it), so it never buys or opens what happens to be under the mouse.
	_away_cue = AwayCue.new()
	_away_cue.name = "AwayCue"
	_away_cue.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_away_cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_away_cue.z_index = 40
	var veil := ColorRect.new()
	veil.color = Color(UI.BG, 0.55)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_away_cue.add_child(veil)
	var card := PanelContainer.new()
	var sb := UI.box(UI.PANEL, 10, 20, 12)
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_LINE
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_away_cue.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)
	var t := UI.label("Click to continue", UI.FS_SECONDARY, UI.TEXT, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var sub := UI.label("Time away is paid when you're back", UI.FS_CAPTION, UI.SUB)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	add_child(_away_cue)
	_away_cue.visible = Game.desk_away()
	Game.desk_away_changed.connect(_on_desk_away)


class AwayCue extends Control:
	## The away veil's node. It sits after every page in the tree, so its
	## _input runs before theirs (Godot calls _input from the last node
	## back): the click that brings the player back only does that. It never
	## presses what is under the mouse (a buy, a claim, a section, a page's
	## own mouse-back), and its release is swallowed too. The wheel passes
	## (scrolling buys nothing). Game is told here, as it never sees a
	## handled event.
	var _wake_button := MOUSE_BUTTON_NONE

	func _input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb == null or mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			return
		if mb.pressed and Game.desk_away():
			_wake_button = mb.button_index
			Game.note_input(e)
			get_viewport().set_input_as_handled()
		elif not mb.pressed and mb.button_index == _wake_button:
			_wake_button = MOUSE_BUTTON_NONE
			get_viewport().set_input_as_handled()


func _on_desk_away(away: bool) -> void:
	_away_cue.visible = away
	if not away:
		# Back: the away card on Earn (Game.away_unseen) and the figures catch up now.
		topbar.refresh()
		var earn: Control = _pages[0]
		if earn.is_visible_in_tree() and earn.has_method("refresh"):
			earn.refresh()


func _layout_desk() -> void:
	var sw := Kit.nav_space()
	sidebar.set_full(Kit.sidebar_full)
	sidebar.anchor_bottom = 1.0
	sidebar.offset_left = 0.0
	sidebar.offset_top = 0.0
	sidebar.offset_right = sw
	sidebar.offset_bottom = 0.0
	topbar.anchor_right = 1.0
	topbar.offset_left = sw
	topbar.offset_top = 0.0
	topbar.offset_right = 0.0
	topbar.offset_bottom = Kit.TOPBAR_H
	_place_stack(Kit.pane_open)
	_content.anchor_left = 0.0
	_content.anchor_top = 0.0
	_content.anchor_bottom = 1.0
	_content.offset_left = sw
	_content.offset_top = Kit.TOPBAR_H
	_content.offset_bottom = -(_guide_h + 24.0) if _guide_h > 0.0 else 0.0   # the guide's line has the foot
	if Kit.pane_open:
		var pw := Kit.pane_widths()
		_content.anchor_right = 0.0
		_content.offset_right = sw + pw.x
		_pane.visible = true
		_pane.anchor_left = 0.0
		_pane.anchor_right = 1.0
		_pane.anchor_top = 0.0
		_pane.anchor_bottom = 1.0
		_pane.offset_left = sw + pw.x
		_pane.offset_right = 0.0
		_pane.offset_top = Kit.TOPBAR_H
		_pane.offset_bottom = 0.0
	else:
		_content.anchor_right = 1.0
		_content.offset_right = 0.0
		_pane.visible = false
	# The first page in the inspector closes it; under it, Back.
	for i in _stack.size():
		var p: Control = _stack[i]
		var from := _home_name(p) if i == 0 else String(_stack[i - 1].get("title"))
		_crumb(p, from, "close" if Kit.pane_open and i == 0 else "back")
	_sync_back()


static func _reserve_bar(p: Control) -> void:
	## The inspector keeps the scroll bar's room whether it shows or not, so
	## a page that scrolls and one that doesn't end at the same right edge.
	var sc = p.get("scroll")
	if sc is ScrollContainer and (sc as ScrollContainer).vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO:
		(sc as ScrollContainer).vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE


func _home_name(p: Control) -> String:
	## The crumb for a page opened straight from a section: the section it
	## belongs to. A coin opened from Earn's mining reads "Crypto", a share
	## "Shares", a property "Property"; anything else names the section on show.
	if Lazy.is_a(p, Lazy.ASSET_DETAIL):
		return Data.pc_app("wallet" if String(p.get("kind")) == "coin" else "stocks").get("name", "My PC")
	if Lazy.is_a(p, Lazy.PROPERTY_DETAIL):
		return _tab_name(SEC_PROPERTY)
	return _tab_name(_current)


func _crumb(p: Control, from: String, back: String) -> void:
	if p != null and p.has_method("set_crumb"):
		p.set_crumb(from, back)


func _tab_name(i: int) -> String:
	## A section's name: the five tabs, then Goals, Casino, Settings and the
	## 1.4 sections.
	if i < NavBar.TABS.size():
		return String(NavBar.TABS[i][1])
	return String(DESK_SECTIONS[clampi(i - NavBar.TABS.size(), 0, DESK_SECTIONS.size() - 1)])


static func _order_of(i: int) -> int:
	## Where a section sits (the sidebar's order on a computer), for the
	## direction of the switch's little slide.
	if not Kit.desktop:
		return i
	var o: int = Lazy.script(Lazy.DESK_SIDEBAR).order().find(i)
	return o if o >= 0 else 99


func nav_button(i: int) -> Control:
	## The button that opens section i (the guide points at it). On a
	## computer Invest (2) is the Property item.
	if sidebar != null:
		return sidebar.button(SEC_PROPERTY if i == 2 else i)
	if i < _nav._buttons.size():
		return _nav._buttons[i]
	return null


static func _desk_full(p: Control) -> bool:
	## Desktop: a page with the meta "desk_full" opens over the whole section
	## area (Back in its header) instead of in the inspector, and so do the
	## pages opened from it. Set it before the push: p.set_meta("desk_full", true).
	return Kit.desktop and p != null and p.has_meta("desk_full") and bool(p.get_meta("desk_full"))


static func _desk_section_of(p: Control) -> int:
	## The section a pushed page stands for on a computer, or -1.
	if p.has_meta("hosted"):
		return -1
	if Lazy.is_a(p, Lazy.GOALS_PAGE):
		return SEC_GOALS
	if Lazy.is_a(p, Lazy.CASINO_PAGE) and Game.casino_open():
		return SEC_CASINO   # (a locked casino opens its locked page in the inspector, as on phones)
	if Lazy.is_a(p, Lazy.SETTINGS_PAGE):
		return SEC_SETTINGS
	if Lazy.is_a(p, Lazy.BANK_PAGE):
		return SEC_BANK
	if Lazy.is_a(p, Lazy.ACHIEVEMENTS_PAGE):
		return SEC_ACH
	if Lazy.is_a(p, Lazy.STATS_PAGE):
		return SEC_STATS
	if Lazy.is_a(p, Lazy.REBIRTH_PAGE):
		return SEC_REBIRTH
	return -1


func page(i: int) -> Control:
	## Tab or section i, made now if it has not opened yet (null if it can't be).
	if (i >= _pages.size() or _pages[i] == null) and not _ensure_section(i):
		return null
	return _pages[i]


func _ensure_section(i: int) -> bool:
	## Makes a tab (Business, Invest, Items, Profile) or, on a computer, a section from
	## 5 up the first time it opens.
	var tab := i >= 1 and i < NavBar.TABS.size() and not (Kit.desktop and i == 2)
	if not tab and (not Kit.desktop or i < NavBar.TABS.size() or i > SEC_LAST):
		return false
	if i == SEC_CASINO and not Game.casino_open():
		return false
	while _pages.size() <= i:
		_pages.append(null)
	if _pages[i] != null:
		return true
	var p: Control
	match i:
		SEC_GOALS:
			p = Lazy.page(Lazy.GOALS_PAGE)
		SEC_CASINO:
			p = Lazy.casino_page()
		SEC_SETTINGS:
			p = Lazy.page(Lazy.SETTINGS_PAGE)
		SEC_BANK:
			p = Lazy.script(Lazy.BANK_PAGE).desk_section()
		SEC_ACH:
			p = Lazy.page(Lazy.ACHIEVEMENTS_PAGE)
		SEC_STATS:
			p = Lazy.page(Lazy.STATS_PAGE)
		SEC_REBIRTH:
			p = Lazy.page(Lazy.REBIRTH_PAGE)
		SEC_PC:
			p = Lazy.pc_desktop()
		SEC_PROPERTY:
			p = Lazy.script(Lazy.INVEST_PAGE).desk_section("property")
		1:
			p = Lazy.page(Lazy.BUSINESS_PAGE)
			p.deal_open.connect(open_waiting_deal)
		2:
			p = Lazy.page(Lazy.INVEST_PAGE)
		3:
			p = Lazy.page(Lazy.ITEMS_PAGE)
		4:
			p = Lazy.page(Lazy.PROFILE_PAGE)
		_:
			return false
	if not tab:
		p.set_meta("desk_section", i)
	_pages[i] = p
	p.visible = false
	_content.add_child(p)
	if p.has_signal("push_page"):
		p.push_page.connect(func(q: Control): push(q, true))
	if Kit.desktop:
		_crumb(p, "", "none")
	_sync_invest_tab(i)
	return true


func _sync_invest_tab(i: int) -> void:
	## A computer: the Property section is the Invest tab's Property, so a
	## link to Invest (2) comes back to it; My PC stands for Shares and Crypto.
	if not Kit.desktop:
		return
	if i == SEC_PROPERTY:
		Game.ui["invest_tab"] = 1
	elif i == SEC_PC and int(Game.ui.get("invest_tab", 0)) == 1:
		Game.ui["invest_tab"] = 0


func open_pc(app := "") -> void:
	## Every way into the PC (Earn's card, the Invest tab, links that used to
	## open Shares or Crypto): no PC yet, My PC's buy screen; an app that is
	## installed, the app; one that isn't, App Installer at its row. A phone
	## pushes the app page alone (Back returns to where you were); a computer
	## opens the My PC section and the app's window on it.
	if Kit.desktop:
		show_page(SEC_PC)
		var pg = _pages[SEC_PC] if SEC_PC < _pages.size() else null
		if Lazy.is_a(pg, Lazy.PC_DESKTOP) and app != "":
			pg.call("show_app", app)
		return
	if not Game.pc_owned() or app == "":
		push(Lazy.pc_desktop(), true)
	elif Game.app_installed(app):
		push(Lazy.pc_app(app), true)
	else:
		push(Lazy.pc_installer_at(app), true)


func _open_target(tg: String) -> void:
	## The status bar's next step: the same places Earn's line opens.
	match tg:
		"goals":
			tab_request(SEC_GOALS)
		"achievements":
			tab_request(SEC_ACH)
		"rebirth":
			tab_request(SEC_REBIRTH)
		"business":
			tab_request(1)
		"office":
			push(Lazy.page(Lazy.HEAD_OFFICE_PAGE), true)
		"bank":
			tab_request(SEC_BANK)
		"property":
			tab_request(SEC_PROPERTY)   # C1: a New line's way in
		"casino":
			tab_request(SEC_CASINO)   # C5: the Casino night
		_:
			if Game.biz.has(tg):
				push(Lazy.script(Lazy.BUSINESS_DETAIL).new(tg), true)
			else:
				tab_request(1)


func _open_profile_view(v: String) -> void:
	## Profile's views on a computer (overview, rivals, records). Achievements,
	## Stats and Rebirth are sections of their own since 1.4.
	match v:
		"achievements":
			tab_request(SEC_ACH)
			return
		"stats":
			tab_request(SEC_STATS)
			return
		"rebirth":
			tab_request(SEC_REBIRTH)
			return
	tab_request(4)
	var prof: Control = page(4)
	if prof != null and prof.has_method("open_view"):
		prof.call("open_view", v)


func _desk_back() -> void:
	## Esc and the mouse's back button: close a dialog, else go back a page.
	if Kit.close_top():
		return
	if not _stack.is_empty():
		_pop_from(_stack.back())


func _input(e: InputEvent) -> void:
	if not Kit.desktop:
		return
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_XBUTTON1:
		Game.note_input(e)   # it never reaches Game's own _input once handled here
		_desk_back()
		get_viewport().set_input_as_handled()


func _unhandled_key_input(e: InputEvent) -> void:
	## Desktop keys (the list is DeskKeys): 1 to 9 the sidebar's first nine
	## sections (DeskSidebar.key_section), R, C and P the rest (not while
	## a casino game is open: letters are its own), Ctrl+, Settings, F1 or ?
	## every key, Esc back or close, Enter the dialog's main button, Space
	## taps the tower on Earn, Tab with nothing in focus starts the keyboard
	## (DeskFocus).
	if not Kit.desktop:
		return
	var k := e as InputEventKey
	if k == null or not k.pressed:
		return
	var f := get_viewport().gui_get_focus_owner()
	var typing := (f is LineEdit or f is TextEdit) and f.is_visible_in_tree()
	if typing and k.keycode != KEY_ESCAPE:
		return   # typing an amount: digits, Space and Enter belong to the box
	var handled := true
	if k.keycode == KEY_ESCAPE:
		if not k.echo:
			_desk_back()
	elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
		handled = not k.echo and Kit.confirm_top()
	elif k.keycode == KEY_COMMA and k.is_command_or_control_pressed():
		if not Kit.has_open():
			tab_request(SEC_SETTINGS)
	elif Lazy.script(Lazy.DESK_KEYS).is_help(k):
		if not k.echo and not Kit.has_open():
			Lazy.script(Lazy.DESK_KEYS).open_sheet()
	elif k.keycode == KEY_TAB and not k.ctrl_pressed and not k.alt_pressed:
		handled = not k.echo and get_viewport().gui_get_focus_owner() == null and sidebar.key_focus != null \
			and sidebar.key_focus.start(k.shift_pressed)
	elif Lazy.script(Lazy.DESK_KEYS).section_of(k.keycode) >= 0 and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed and not k.shift_pressed:
		var si: int = Lazy.script(Lazy.DESK_KEYS).section_of(k.keycode)
		handled = not k.echo and not Kit.has_open() and not sidebar.key_focus.in_game() and sidebar.button(si) != null \
			and sidebar.button(si).visible
		if handled:
			sidebar.button(si).pressed.emit()   # a shut Casino shows its locked page, as a click does
	elif k.keycode == KEY_SPACE and not k.ctrl_pressed and not k.alt_pressed:
		handled = false
		if _current == 0 and _stack.is_empty() and not Kit.has_open():
			# The tower. Earn counts its combo and calls Game.key_tap(); a held
			# key (echo) is passed on too and pays nothing (Game.key_tap_ok).
			handled = true
			var earn: Control = _pages[0]
			if earn.has_method("key_tap"):
				earn.call("key_tap", k)
			elif Game.key_tap_ok(k):
				Game.key_tap(k)
	elif k.keycode >= KEY_1 and k.keycode <= KEY_9 and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
		var i: int = Lazy.script(Lazy.DESK_SIDEBAR).key_section(int(k.keycode - KEY_1) + 1)
		if not k.echo and not Kit.has_open() and i >= 0 and sidebar.is_shown(i) \
				and not (sidebar.key_focus != null and sidebar.key_focus.in_game()):   # r8: a slip past a game's own number keys never leaves a paid round
			tab_request(i)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
