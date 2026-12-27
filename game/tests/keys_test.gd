extends SceneTree
## Keyboard-only play on a computer (round 6 found bugs here). Real key
## events, for every pop-up the game can open:
##   godot --headless --path game -s res://tests/keys_test.gd -- --desktop
## For each dialog: the focus moves inside it; Tab and Shift+Tab stay inside;
## Enter presses the focused (or default) button and never one on the page
## behind; Esc closes it; the focus goes back to what opened it. A dialog for
## something that costs or can't be undone (spend points, restore, replace,
## reset, sell, delete) must give Enter the safe choice, and Enter must change
## nothing. Then number keys and Esc on the PC desktop with windows open and a
## page in the inspector. The trade sheets are the one exception: Enter is
## their trade, by design (the dialog is the order form).

const SAFE := ["Close", "Cancel", "Keep", "Keep it", "Not now", "Not yet", "OK", "Keep playing", "Stay", "No thanks"]

var fails := 0
var main
var g
var kit
var behind_pressed: Array = []   # buttons outside the pop-ups that were pressed
var dialogs := 0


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
	for i in 3:
		await process_frame
	await create_timer(t).timeout
	await process_frame


func _key(k: Key, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		e.shift_pressed = shift
		if k >= KEY_0 and k <= KEY_9:
			e.unicode = int(k)
		root.push_input(e, true)
		await process_frame
	await _settle(0.02)


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _name(c: Control) -> String:
	if c == null:
		return "nothing"
	var t = c.get("text")
	return "%s '%s'" % [c.get_class(), str(t) if t != null else str(c.name)]


func _top_root() -> Control:
	return kit._stack.back()["root"] if not kit._stack.is_empty() else null


func _inside(c: Control) -> bool:
	var r := _top_root()
	return c != null and r != null and r.is_ancestor_of(c)


func _watch_behind() -> void:
	## Every button of the page (not of a pop-up) reports being pressed.
	for b in main.find_children("*", "BaseButton", true, false):
		var bb := b as BaseButton
		if not bb.has_meta("kt"):
			bb.set_meta("kt", true)
			var label := _name(bb)
			bb.pressed.connect(func(): behind_pressed.append(label))


func _opener() -> Control:
	## A button on the screen to open from: the open page's first, else the sidebar's.
	var roots: Array = [main._stack.back()] if not main._stack.is_empty() else [main._pages[main._current]]
	roots.append(main.sidebar)
	for r in roots:
		for b in (r as Node).find_children("*", "BaseButton", true, false):
			var bb := b as BaseButton
			if bb.is_visible_in_tree() and bb.focus_mode != Control.FOCUS_NONE and not bb.disabled:
				return bb
	return null


func _close_all() -> void:
	var n := 0
	while kit.close_top() and n < 8:
		n += 1
		await _settle(0.3)


func _money_state() -> String:
	## What a costly or permanent press would change (not cash: income ticks it up).
	return "points %d, companies %s, recordings %d, items %d, property %d, rebirths %d, slot %s, mail %d" % [g.rbp_free(), g.biz.keys(), g.recordings.size(),
		g.items.size(), g.props.size(), g.rebirths(), g.slot_name(2), (g.channel.get("sponsors", []) as Array).size()]


func _dialog(what: String, open: Callable, costly := false, enter := true) -> void:
	## One pop-up, keyboard only. `costly`: Enter must be the safe choice and
	## change nothing. `enter` false: Enter would reach out of the game.
	await _close_all()
	await _settle(0.3)
	var opener := _opener()
	if opener != null:
		opener.grab_focus()
	_watch_behind()
	behind_pressed.clear()
	open.call()
	await _settle(0.7)
	if not kit.has_open():
		_ok(false, "%s: opens" % what)
		return
	dialogs += 1
	var top := _top_root()
	_ok(_inside(_focus()), "%s: focus moves inside (%s)" % [what, _name(_focus())])
	var n: int = top.find_children("*", "BaseButton", true, false).size() + top.find_children("*", "LineEdit", true, false).size()
	var escaped := ""
	var seen := {}
	for shift in [false, true]:
		for i in mini(n, 30) + 2:
			await _key(KEY_TAB, shift)
			if not _inside(_focus()):
				escaped = "%s after %s %d" % [_name(_focus()), "Shift+Tab" if shift else "Tab", i + 1]
				break
			seen[_focus().get_instance_id()] = true
		if escaped != "":
			break
	_ok(escaped == "", "%s: Tab and Shift+Tab stay inside (%d stops) %s" % [what, seen.size(), escaped])
	await _key(KEY_ESCAPE)
	await _settle(0.45)
	var closed: bool = not kit._stack.any(func(q): return q["root"] == top)
	_ok(closed, "%s: Esc closes it" % what)
	if opener != null and is_instance_valid(opener) and opener.is_visible_in_tree():
		_ok(_focus() == opener, "%s: focus returns to the opener (%s, was %s)" % [what, _name(_focus()), _name(opener)])
	_ok(behind_pressed.is_empty(), "%s: no key pressed the page behind %s" % [what, str(behind_pressed)])
	if not enter:
		await _close_all()
		return
	# Again, and Enter.
	await _close_all()
	if opener != null and is_instance_valid(opener):
		opener.grab_focus()
	behind_pressed.clear()
	open.call()
	await _settle(0.8)
	if not kit.has_open():
		_ok(false, "%s: opens again" % what)
		return
	var f := _focus()
	var state := _money_state()
	if costly:
		var b: Control = f if f is BaseButton and _inside(f) else kit.default_button(_top_root())
		_ok(b != null and str(b.get("text")) in SAFE, "%s: Enter's button is the safe one (%s)" % [what, _name(b)])
	var target: Control = f if f is BaseButton and _inside(f) else (kit.default_button(_top_root()) if not f is LineEdit else null)
	var hit: Array = []
	if target is BaseButton:
		(target as BaseButton).pressed.connect(func(): hit.append(1))
	var aimed: bool = target is BaseButton and not (target as BaseButton).disabled
	var aim := _name(target)
	await _key(KEY_ENTER)
	await _settle(0.45)
	if aimed:
		_ok(hit.size() == 1, "%s: Enter presses the focused button, once (%s, %d)" % [what, aim, hit.size()])
	_ok(behind_pressed.is_empty(), "%s: Enter never presses the page behind %s" % [what, str(behind_pressed)])
	if costly:
		_ok(_money_state() == state, "%s: Enter changes nothing (%s -> %s)" % [what, state, _money_state()])
	await _close_all()


func _push(p: Control) -> Control:
	await _close_all()
	main.set("_last_push_ms", -100000)
	main.push(p)
	await _settle(0.7)
	return main._stack.back() if not main._stack.is_empty() else null


func _section(i: int) -> void:
	await _close_all()
	while not main._stack.is_empty():
		main.pop()
		await _settle(0.3)
	main.set("_last_tab_ms", -100000)
	main.tab_request(i)
	await _settle(0.6)


func _page(p: String) -> GDScript:
	return load("res://scripts/%s.gd" % p)


func _run() -> void:
	Engine.max_fps = 0
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	_ok(bool(kit.desktop), "Kit.desktop is on (run with -- --desktop)")
	if not bool(kit.desktop):
		print("Failures: ", fails)
		quit(1)
		return
	root.size = Vector2i(1440, 900)
	g.reset_game(true)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.8)
	_setup()
	await _settle(0.3)

	await _money_dialogs()
	await _rebirth_dialogs()
	await _save_dialogs()
	await _page_dialogs()
	await _desk_dialogs()
	await _desktop_keys()

	_ok(dialogs >= 35, "%d pop-ups checked" % dialogs)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _setup() -> void:
	g.reset_game(true)
	g.sim_time = -1.0
	g.reduce_motion = true
	g.ui["guide_done"] = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.away_unseen = false
	g.counters["rivals"] = float(Data.RIVALS.size())
	g.unlock_all()
	g.cash = 5.0e8
	g.open_business("shop", "Key Test")
	g.biz["shop"]["units"] = 20
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(1.0e6)
	g.buy_property(0)
	g.buy_item(String(Data.COLLECTIONS[0]["id"]), 0)
	g.deposit(1.0e6)
	g._pc_grant(["camera", "editor", "tube", "studio", "mail", "stocks", "crypto"])
	g.recalc()


# ---- money: trades, the bank, the wheel, the casino ---------------------------

func _money_dialogs() -> void:
	var trade := _page("trade_sheet")
	var sym := String(Data.STOCKS[0][0])
	await _section(main.SEC_PC)
	await _dialog("buy shares", func(): trade.open("share", sym, "buy"))
	g.buy_asset("share", sym, 1000.0)
	await _dialog("sell shares", func(): trade.open("share", sym, "sell"))
	await _section(main.SEC_BANK)
	await _dialog("deposit", func(): trade.open("bank", "", "bank_in"))
	await _dialog("withdraw", func(): trade.open("bank", "", "bank_out"))
	var bank = main._pages[main.SEC_BANK]
	if bank.get("_cols") == null and not main._stack.is_empty():
		bank = main._stack.back()
	await _dialog("term deposit", func(): bank._open_term_sheet(1, 0.05))
	await _dialog("borrow", func(): trade.open("loan", "", "loan"))
	await _section(main.SEC_CASINO)
	await _dialog("buy chips", func(): trade.open("chips", "", "chips_in"))
	await _dialog("cash out chips", func(): trade.open("chips", "", "chips_out"))
	await _dialog("daily wheel", func(): _page("wheel_sheet").open(), false, false)
	# Enter spins the free wheel (its sheet takes the key itself).
	_page("wheel_sheet").open()
	await _settle(0.8)
	var free: bool = g.wheel_ready()
	await _key(KEY_ENTER)
	await _settle(0.4)
	_ok(not free or not g.wheel_ready(), "daily wheel: Enter spins the free wheel")
	await _close_all()
	var desk = main._pages[main.SEC_CASINO]._desk
	await _dialog("casino rules", func(): desk._rules())


# ---- rebirth --------------------------------------------------------------------

func _rebirth_dialogs() -> void:
	await _section(main.SEC_REBIRTH)
	var rb = main._pages[main.SEC_REBIRTH]
	if rb.get_script() != _page("rebirth_page"):
		var found: Array = main.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == _page("rebirth_page"))
		rb = found[0] if not found.is_empty() else null
	_ok(rb != null, "the Rebirth section is up")
	if rb == null:
		return
	await _dialog("about rebirth", func(): rb._explain())
	await _dialog("what a rebirth takes", func(): _page("rebirth_page").details_sheet())

	g.cash = 1.0e13
	g.recalc()
	_ok(g.rebirth_pending() > 0, "a rebirth is worth points")
	await _dialog("rebirth confirm", func(): rb._confirm(), true)
	g.rebirth["earned"] = 400
	g.recalc()
	_ok(g.rbp_free() > 0, "points to spend (%d)" % g.rbp_free())
	await _dialog("where do the points go", func(): rb.spend_sheet())
	await _dialog("spend points", func(): rb._spend_confirm(""), true)
	# The plan is offered only at the start of a run.
	var biz: Dictionary = g.biz
	g.biz = {}
	g.counters["twist_pick"] = 1.0
	g.counters["clock_seen"] = 0.0
	g.rebirth["run_start"] = g.now()
	_ok(g.twist_picking(), "a plan is on offer")
	await _dialog("choose a plan", func(): _page("rebirth_page").pick_twist_sheet())
	g.counters["twist_pick"] = 0.0
	g.biz = biz


# ---- saves, restores, reset -------------------------------------------------------

func _save_dialogs() -> void:
	var code: String = g.short_code()
	await _section(main.SEC_SETTINGS)
	var st = main._pages[main.SEC_SETTINGS]
	await _dialog("reset", func(): st._on_reset(), true)
	await _dialog("restore a code", func(): st._ask_restore(code, "No code"), true)
	await _dialog("restore, no code", func(): st._ask_restore("nothing", "No code here"))
	await _dialog("report a problem", func(): st._on_report(), false, false)
	var move := _page("move_device")
	await _dialog("replace this game", func(): move.ask_restore(code), true)
	await _dialog("backup code", func(): move.backup_sheet(""), false, false)
	await _dialog("get a game here", func(): move.get_sheet(), false, false)
	var sp = await _push(_page("saves_page").new())
	await _dialog("save slot menu", func(): sp._slot_menu(1), false, false)
	await _dialog("new game in a slot", func(): sp._ask_new(2), false, false)
	await _dialog("delete a slot", func(): sp._ask_delete(2), true)
	await _dialog("rename a slot", func(): sp._rename(1), false, false)
	await _dialog("restore an older copy", func(): sp._ask_copy({"at": g.now() - 3600.0, "worth_now": 100.0, "path": "user://no_such_copy.json"}), true)
	await _dialog("load a file", func(): _page("saves_page")._file_loaded(g.backup_code()), true)
	await _dialog("cloud code", func(): _page("saves_page").code_sheet(), false, false)
	await _dialog("your cloud code", func(): _page("saves_page").code_card("ABCDE23456"), false, false)
	await _section(0)
	g.away_earned = 5000.0
	g.away_unseen = true
	var ep = main._pages[0]
	ep._refresh()
	await _settle(0.4)
	await _dialog("away details", func(): ep._away_details(), false, false)
	g.away_unseen = false
	ep._refresh()


# ---- company, property, items, PC apps -----------------------------------------------

func _page_dialogs() -> void:
	await _section(1)
	var bd = await _push(_page("business_detail").new("shop"))
	await _dialog("sell a company", func(): bd._on_sell(), true)
	g.cash = 1.0e13
	await _dialog("hire a manager", func(): bd._on_hire())
	var pd = await _push(_page("property_detail").new(0))
	await _dialog("sell a property", func(): pd._on_sell(), true)
	await _section(3)
	var col = await _push(_page("items_page").CollectionPage.new(String(Data.COLLECTIONS[0]["id"])))
	_ok(col != null and g.item_owned(String(Data.COLLECTIONS[0]["id"]), 0), "an item to sell")
	if col != null:
		col._bought_at.clear()
		await _dialog("sell an item", func(): col._tap(0), true)
	await _section(main.SEC_PC)
	var shell = main._pages[main.SEC_PC].shell
	shell.open_app("editor")
	await _settle(0.6)
	g.record_video(String(Data.VID_TOPICS[0]), 1, 80)
	var ed = shell.window_of("editor").app
	ed.refresh_app()
	_ok(not g.recordings.is_empty(), "a recording to delete")
	if not g.recordings.is_empty():
		var rid := int(g.recordings[0]["id"])
		await _dialog("delete a recording", func(): ed._ask_delete(rid), true)
	shell.open_app("mail")
	await _settle(0.6)
	var mail = shell.window_of("mail").app
	if g.channel.get("sponsors") == null:
		g.channel["sponsors"] = []
	g.channel["sponsors"].append({"id": 991, "state": "ready", "got": 500.0, "from": "A sponsor", "pay": 500.0, "accepted": true, "topic": "tech", "ends": 0.0, "len": 1, "q": 0, "vid": 0})
	_ok(g.deal_delete_warning(991) != "", "an email that warns before deleting")
	await _dialog("delete an email", func(): mail._delete(991), true)
	g.channel["sponsors"] = []
	for id in ["editor", "mail"]:
		shell.close_window(shell.window_of(id))


# ---- pop-ups from anywhere --------------------------------------------------------

func _desk_dialogs() -> void:
	await _section(0)
	await _dialog("the keys (F1)", func(): _key(KEY_F1))
	await _dialog("a plain sheet", func(): kit.sheet("A sheet", "Words.", [{"text": "Do it", "style": "primary"}, {"text": "Close", "style": "plain"}]))
	await _dialog("a plain alert", func(): kit.alert("An alert", "Words.", [{"text": "Yes", "style": "primary"}, {"text": "No thanks", "style": "plain"}]))
	await _dialog("a pick list", func(): kit.pick("Pick", [[1, "One"], [2, "Two"], [3, "Three"]], 2, func(_v): pass))
	await _section(4)
	await _dialog("what's new", func(): _page("profile_page")._show_whats_new())
	await _dialog("casino night leave", func(): kit.alert("Leave Casino night?", "This visit ends.", [{"text": "Leave", "style": "primary"}, {"text": "Stay", "style": "plain"}]))


# ---- the PC desktop: number keys and Esc with windows and the inspector ----------

func _count() -> Array:
	var shell = main._pages[main.SEC_PC].shell
	return [kit._stack.size(), shell._wins.size(), main._stack.size()]


func _desktop_keys() -> void:
	await _section(main.SEC_PC)
	var shell = main._pages[main.SEC_PC].shell
	for w in shell._wins.duplicate():
		shell.close_window(w)
	await _settle(0.4)
	shell.open_app("editor")
	await _settle(0.4)
	shell.open_app("mail")
	await _settle(0.6)
	await _push(_page("business_detail").new("shop"))
	_ok(_count() == [0, 2, 1], "two windows and a page in the inspector %s" % str(_count()))
	# A pop-up on top: number keys do nothing, Esc takes it alone.
	kit.alert("An alert", "Words.", [{"text": "OK", "style": "primary"}])
	await _settle(0.5)
	await _key(KEY_1)
	await _settle(0.4)
	_ok(main._current == main.SEC_PC and _count() == [1, 2, 1], "a number key under a pop-up does nothing %s" % str(_count()))
	await _key(KEY_ESCAPE)
	await _settle(0.5)
	_ok(_count() == [0, 2, 1], "Esc closes only the pop-up %s" % str(_count()))
	# Then one thing a press: the windows and the inspector's page.
	var left := 3
	for i in 3:
		await _key(KEY_ESCAPE)
		await _settle(0.5)
		var c := _count()
		_ok(int(c[1]) + int(c[2]) == left - 1, "Esc %d closes one thing (windows %d, inspector %d)" % [i + 1, c[1], c[2]])
		left = int(c[1]) + int(c[2])
	await _key(KEY_ESCAPE)
	await _settle(0.4)
	_ok(main._current == 0 and _count() == [0, 0, 0], "Esc with nothing open leaves My PC for Earn (section %d, %s)" % [main._current, str(_count())])
	await _section(main.SEC_PC)
	# Number keys with windows open and the inspector open: the section changes, nothing is left behind.
	shell.open_app("editor")
	await _settle(0.5)
	await _push(_page("business_detail").new("shop"))
	var other := -1
	for n in range(1, 10):
		var i: int = _page("desktop_sidebar").key_section(n)
		if i >= 0 and i != main.SEC_PC and main.sidebar.is_shown(i):
			other = n
			break
	_ok(other > 0, "there is a number key for another section")
	main.set("_last_tab_ms", -100000)
	await _key(KEY_0 + other)
	await _settle(0.6)
	_ok(main._current == _page("desktop_sidebar").key_section(other) and main._stack.is_empty(), "%d opens its section and closes the inspector (at %d, inspector %d)" % [other, main._current, main._stack.size()])
	var back := 0
	for n in range(1, 10):
		if _page("desktop_sidebar").key_section(n) == main.SEC_PC:
			back = n
	if back > 0:
		main.set("_last_tab_ms", -100000)
		await _key(KEY_0 + back)
		await _settle(0.6)
		_ok(main._current == main.SEC_PC and shell._wins.size() == 1, "%d comes back to My PC with its window still open (%d)" % [back, shell._wins.size()])
		await _key(KEY_ESCAPE)
		await _settle(0.5)
		_ok(shell._wins.is_empty(), "and Esc closes it")
	# Typing in a box: digits belong to the box.
	await _section(main.SEC_PC)
	_page("trade_sheet").open("bank", "", "bank_in")
	await _settle(0.8)
	var boxes: Array = _top_root().find_children("*", "LineEdit", true, false) if kit.has_open() else []
	if not boxes.is_empty():
		(boxes[0] as LineEdit).grab_focus()
		var at: int = main._current
		await _key(KEY_1)
		_ok(main._current == at and kit.has_open(), "a digit typed in an amount box doesn't switch section")
	await _close_all()
