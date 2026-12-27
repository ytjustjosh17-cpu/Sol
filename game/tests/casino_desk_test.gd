extends SceneTree
## The casino on a computer (Kit.desktop): the lobby as a games library and
## every game laid out as a PC table, played with the mouse and the keys.
##   $G --headless --path . -s res://tests/casino_desk_test.gd -- --desktop
## Checks, at 1440 x 900 and at the smallest window (1024 x 640):
##   the lobby: a card for every game, Buy chips and Rules in the header, a card opens its game;
##   every game opens over the lobby (not in the inspector), the board beside a
##   rail, its name in the page header, Rules there, the rail inside the
##   window and its main button at least 28 units high;
##   keys: Space plays a round (stake saved), a held Space (echo) plays none,
##   Space under a pop-up plays none, Up raises the bet, Esc goes back to the
##   lobby; blackjack's H and S, roulette's Left and Right chips;
##   and that the money is the same as with clicks (a round's stake is taken once).

var fails := 0
var main
var g
var kit


func _initialize() -> void:
	# Casino rounds deal the same on every run, so a random pick can't fail
	# the suite now and then. --seed=N (after --) tries another deal.
	var sd := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			sd = int(a.get_slice("=", 1))
	CasinoGame.test_seed = sd
	seed(sd)
	print("INFO  casino seed %d" % sd)
	create_timer(600.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _settle(t := 0.05) -> void:
	for i in 4:
		await process_frame
	await create_timer(t).timeout
	await process_frame


func _key(k: Key, echo := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		e.echo = echo and down
		root.push_input(e, true)
		await process_frame
	await _settle(0.1)


func _click(c: Control) -> void:
	var p := c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await process_frame
	await _settle(0.15)


func _click_at(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await process_frame
	await _settle(0.15)


func _texts(n: Node) -> String:
	## Every label's words under a node.
	var t: String = (n as Label).text + "\n" if n is Label else ""
	for c in n.get_children():
		t += _texts(c)
	return t


func _lobby() -> Control:
	return main._pages[6] if main._pages.size() > 6 else null


func _inside(c: Control) -> bool:
	return Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0).encloses(c.get_global_rect())


func _hover_ok(b: BaseButton) -> bool:
	## A look of its own under the mouse: drawn by the control, a hover style
	## that differs from the normal one, or a hover text colour.
	if b.has_meta("own_hover"):
		return true
	var n := b.get_theme_stylebox("normal")
	var h := b.get_theme_stylebox("hover")
	if n is StyleBoxFlat and h is StyleBoxFlat:
		if (n as StyleBoxFlat).bg_color != (h as StyleBoxFlat).bg_color or (n as StyleBoxFlat).border_color != (h as StyleBoxFlat).border_color:
			return true
	elif n != h and not h is StyleBoxEmpty:
		return true
	return b.get_theme_color("font_hover_color") != b.get_theme_color("font_color")


func _no_hover(roots: Array) -> Array:
	var bad: Array = []
	for rc in roots:
		if rc == null:
			continue
		for b in (rc as Node).find_children("*", "BaseButton", true, false):
			var bb := b as BaseButton
			if bb.is_visible_in_tree() and bb.mouse_filter != Control.MOUSE_FILTER_IGNORE and not _hover_ok(bb):
				bad.append("%s '%s'" % [bb.get_class(), String(bb.get("text"))])
	return bad


const RAIL_PAD := 16.0   # the rail panel's own padding
const RAIL_WORDS := 34   # a slot's whole rail, buttons and figures included


static func _return_in(t: String) -> String:
	## A return figure in a text: "pays back" or any game's
	## Data.CASINO_RETURN figure as a percentage ("97.3%", "97%").
	var low := t.to_lower()
	if low.contains("pays back") or low.contains("rtp"):
		return t
	for v in Data.CASINO_RETURN.values():
		var r := float(v)
		var figs: Array = ["%.1f%%" % r, "%.2f%%" % r]
		if is_equal_approx(r, roundf(r)):
			figs.append("%d%%" % int(r))   # phones showed whole ones as "97%"
		for f in figs:
			if t.contains(f):
				return t
	return ""


static func count_shown(n: Node, t: String) -> int:
	## How many visible labels under n read t.
	var c := 0
	for l in n.find_children("*", "Label", true, false):
		if (l as Label).text == t and (l as Label).is_visible_in_tree():
			c += 1
	return c


static func squashed(n: Node) -> Array:
	## Rows or lines set closer than their own height (a negative gap): the
	## way three lines were once squeezed into one small box.
	var bad: Array = []
	for c in n.find_children("*", "Control", true, false):
		var cc := c as Control
		if not cc.is_visible_in_tree():
			continue
		if cc is BoxContainer and cc.get_theme_constant("separation") < 0:
			bad.append("%s gap %d" % [cc.get_path(), cc.get_theme_constant("separation")])
		if cc is GridContainer and mini(cc.get_theme_constant("v_separation"), cc.get_theme_constant("h_separation")) < 0:
			bad.append("%s grid gap" % cc.get_path())
		if cc is Label and cc.get_theme_constant("line_spacing") < 0:
			bad.append("'%s' line spacing" % (cc as Label).text)
	return bad


static func money_text(gp: Control) -> Array:
	## What is wrong with the words of a game's money panel (the money row, the
	## links, the bet, the bonus): each stands on one line, the font's own
	## width inside its box, and the box inside its row and the page.
	var bad: Array = []
	var page := gp.get_global_rect()
	var bar = gp.find_bet_bar()
	var seen: Array = []
	for home in [gp.status, gp.status.links, bar, gp.dock.find_child("BonusRow", true, false), gp.dock.find_child("GoRow", true, false)]:
		if home == null:
			continue
		for c in (home as Node).find_children("*", "Control", true, false):
			var cc := c as Control
			if not (cc is Label or cc is Button) or not cc.is_visible_in_tree() or seen.has(cc) or String(cc.get("text")) == "":
				continue
			seen.append(cc)
			var t := String(cc.get("text"))
			var f := cc.get_theme_font("font")
			var fs := cc.get_theme_font_size("font_size")
			var room := cc.size
			if cc is Button:
				room -= cc.get_theme_stylebox("normal").get_minimum_size()
			var need := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			if t.contains("\n") or (cc is Label and (cc as Label).get_line_count() != 1):
				bad.append("'%s' on more than one line" % t)
			if need.x > room.x + 0.75:
				bad.append("'%s' %d wide in %d" % [t, int(ceilf(need.x)), int(room.x)])
			if f.get_height(fs) > cc.size.y + 1.0:
				bad.append("'%s' %d high in %d" % [t, int(ceilf(f.get_height(fs))), int(cc.size.y)])
			var r := cc.get_global_rect()
			var p := cc.get_parent_control().get_global_rect().grow(1.0)
			if r.position.x < p.position.x or r.end.x > p.end.x or r.position.x < page.position.x - 1.0 or r.end.x > page.end.x + 1.0:
				bad.append("'%s' runs out of its row" % t)
	return bad


static func return_shown(n: Node) -> String:
	## The first visible text (or tooltip) under n that shows a return figure.
	if n is CanvasItem and not (n as CanvasItem).visible:
		return ""
	if n is Control:
		var c := n as Control
		var t := ""
		if c is Label:
			t = (c as Label).text
		elif c is Button:
			t = (c as Button).text
		elif c is RichTextLabel:
			t = (c as RichTextLabel).get_parsed_text()
		for x in [t, c.tooltip_text]:
			if _return_in(String(x)) != "":
				return String(x)
	for ch in n.get_children():
		var r := return_shown(ch)
		if r != "":
			return r
	return ""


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
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.counters["rivals"] = float(Data.RIVALS.size())
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.6)
	# C5: the Casino night on a computer. The Next card offers it, a click
	# opens the Casino section (built fresh, so leaving can't fire early) with
	# the night in play, Buy and Cash out hidden, no jackpot; another
	# section ends it.
	g.unlock_all()
	g.cash = 3000.0
	g.open_business("shop", "Night Test")
	g.cash = 1.2e9
	g.recalc()
	g.unlock_tick()
	g.rewards.clear()
	var earn = main._pages[0]
	main.show_page(0)
	await _settle(0.5)
	g.rewards.clear()   # a reward to claim would come first
	earn._refresh_next_desk()
	_ok(g.night_offered() and String(earn.get("_dk_next_target")) == "night", "night: the Next card offers the Casino night (%s)" % String(earn.get("_dk_next_target")))
	earn.set("_dk_back_ms", -100000)
	earn._on_next_desk()
	await _settle(1.0)
	var nl = _lobby()
	_ok(g.night_active() and g.chips() == g.night_given() and main.get("_current") == 6 and nl != null and nl.get("_desk") != null and nl.is_visible_in_tree(), "night: a click opens the Casino section with the night in play")
	nl._desk.refresh()
	_ok(nl._desk != null and not nl._desk.get("_out_b").visible and not nl._desk.get("_buy_b").visible and nl._desk.get("_jp_l").text == "", "night: no Buy chips, no Cash out and no jackpot on the house's chips")
	nl._desk._rules()
	await _settle(0.3)
	var night_rules := _texts(root)
	_ok(night_rules.contains("No jackpot on the house's chips.") and not night_rules.contains("wins feeds the jackpot") and not night_rules.contains("1 to 1 with cash"), "night: the Rules sheet offers no jackpot and no buying")
	_ok(nl._desk.get("_sign").jackpot == "" and String(nl._desk.get("_sign").tooltip_text).contains("No jackpot"), "night: the sign promises no jackpot")
	while kit.close_top():
		await _settle(0.2)
	await _settle(1.0)
	_ok(g.night_active(), "night: still in play a moment later")
	# All the night's chips on one drop: the night must not end between the
	# stake leaving and the win landing (the lobby behind hears the stake).
	nl._on_game("plinko")
	await _settle(1.0)
	var pl = nl.hosted_game()
	var pile: float = g.chips()
	pl._bet.value = pile
	nl._last_refresh_ms = -100000   # the lobby hears the stake at once, as after a quiet quarter second
	pl._on_drop()
	_ok(g.night_active() and g.chips() > 0.0, "night: an all-in drop's win stays in the night (%s of %s, night %s)" % [g.money_short(g.chips()), g.money_short(pile), str(g.night_active())])
	await _settle(4.0)
	nl.close_game()
	await _settle(0.5)
	g.ui.erase("casino_recent")   # (the lobby check below wants no Continue yet)
	g.counters.erase("cg")
	main.show_page(0)
	await _settle(0.6)
	# The sidebar follows Game from Main's 1 s timer, so it may lag a moment on a slow machine: poll, with a generous deadline.
	var t_end := Time.get_ticks_msec()
	while main.sidebar.is_shown(6) and Time.get_ticks_msec() - t_end < 6000:
		await _settle(0.1)
	_ok(not g.night_active() and g.night_state() != 2 and not g.casino_open() and g.chips() == 0.0 and not main.sidebar.is_shown(6), "night: another section ends it and the Casino leaves the sidebar")
	g.cash = 5.0e9
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.buy_chips(2.0e6)
	while kit.close_top():
		await _settle(0.2)
	main.show_page(6)
	await _settle(0.5)
	var lobby = _lobby()
	_ok(lobby != null and lobby.get("_desk") != null, "the Casino section is the desktop lobby")
	if lobby == null or lobby.get("_desk") == null:
		print("Failures: ", fails)
		quit(1)
		return
	var desk = lobby._desk
	_ok(kit.sfx != null, "the sound player is there (the murmur checks below mean something)")
	_ok(kit.sfx == null or kit.sfx.ambience_on(), "the room murmur is on in the lobby")
	var bjc = desk._cards.get("blackjack")
	_ok(bjc != null and String(bjc.tooltip_text).contains("no jackpot"), "blackjack's card says it has no jackpot (%s)" % (bjc.tooltip_text if bjc != null else "none"))
	_ok(desk._cards.size() == lobby.GAMES.size(), "the casino floor shows every game (%d)" % desk._cards.size())
	# No return figure anywhere (the owner's call): not on the cards, their
	# tooltips, the group headers or the Rules sheet.
	var ret_ok := true
	for gm in lobby.GAMES:
		var cd = desk._cards.get(String(gm[0]))
		if cd == null or "ret_t" in cd or _return_in(String(cd.tooltip_text)) != "":
			ret_ok = false
	_ok(ret_ok, "no card or card tooltip shows a return figure")
	desk._rules()
	await _settle(0.3)
	var rl := return_shown(root)
	_ok(rl == "", "the lobby and its Rules sheet show no return figure (%s)" % rl)
	while kit.close_top():
		await _settle(0.2)
	var actions: Array = lobby.header_right.get_children().filter(func(b): return b is Button).map(func(b): return String((b as Button).text))
	_ok(actions.has("Buy chips") and actions.has("Cash out") and actions.has("Stats") and actions.has("Rules"), "Buy chips, Cash out, Stats and Rules are the header's actions %s" % [actions])
	_ok(lobby.header_right.get_children().any(func(b): return b.is_in_group("cas_mute")), "the casino's speaker sits in the header")
	# The chip rate beside them is the rate the game uses: buy X, chips up X
	# and cash down X; cash out X, cash up X.
	_ok(desk._rate_l != null and desk._rate_l.is_visible_in_tree() and desk._rate_l.text == desk.RATE_TEXT, "the chip rate shows beside Buy chips")
	var cash0: float = g.cash
	var k0: float = g.chips()
	g.buy_chips(1000.0)
	var bought: bool = absf(g.chips() - k0 - 1000.0) < 0.001 and absf(cash0 - g.cash - 1000.0) < 0.001
	g.cash_out(500.0)
	var sold: bool = absf(g.cash - (cash0 - 500.0)) < 0.001
	_ok(bought and sold and desk.RATE_TEXT.contains("1 to 1") and desk.RATE_TEXT.contains("no fee"), "chips really swap 1 to 1 with cash, no fee")
	# A fresh casino: no empty Continue, cards point.
	lobby.refresh()
	await _settle(0.2)
	_ok(not desk._recent_wrap.visible, "no Continue before a game is played")
	var rb: Button = desk._cards.get("forge")
	_ok(rb != null and rb.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "a game's card shows a hand cursor")
	# The floor's second row: Tables, then Arcade (phones keep High tables).
	_ok(desk._groups.has("Tables") and desk._groups.has("Arcade") and desk._groups["Arcade"]["ids"] == ["races", "tower"], "the PC floor groups Tables and Arcade")
	# A number key opens its game (keys run in floor order: 2 is Red Sun Classic).
	await _key(KEY_2)
	var kp: Control = lobby.hosted_game()
	_ok(kp != null and kp.get_script().resource_path.ends_with("slots_page.gd") and g.casino_game == "classic", "key 2 opens Red Sun Classic from the lobby")
	if kp != null:
		lobby.close_game()
		await _settle(0.3)
	g.ui["casino_recent"] = []
	# A 1366 x 768 laptop sees every game without scrolling.
	root.size = Vector2i(1366, 768)
	await _settle(0.4)
	var seen := 0
	for gm in lobby.GAMES:
		var r: Button = desk._cards.get(String(gm[0]))
		if r != null and r.get_global_rect().end.y <= 768.0:
			seen += 1
	_ok(seen == lobby.GAMES.size(), "at 1366 x 768 %d of %d games are in view (all)" % [seen, lobby.GAMES.size()])
	root.size = Vector2i(1440, 900)
	await _settle(0.3)
	# A click on a card opens that game over the lobby.
	lobby.scroll.ensure_control_visible(desk._cards["plinko"])
	await _settle(0.2)
	await _click(desk._cards["plinko"])
	var pg: Control = lobby.hosted_game()
	_ok(pg != null and pg.get_script().resource_path.ends_with("plinko_page.gd"), "a click on a game's card opens it in the casino page")
	_ok(kit.sfx == null or kit.sfx.ambience_on(), "the room murmur keeps on with a game open")
	_ok(main._stack.is_empty(), "the game is not in the inspector")
	if pg != null:
		# Space drops a ball: one stake, saved.
		var bet0 := float(g.counters.get("casino_bet", 0.0))
		await _key(KEY_UP)
		var bb = pg.find_bet_bar()
		var v0: float = bb.value
		await _key(KEY_DOWN)
		_ok(bb.value < v0, "Up and Down step the bet (%s then %s)" % [v0, bb.value])
		await _key(KEY_SPACE)
		var bet1 := float(g.counters.get("casino_bet", 0.0))
		_ok(absf(bet1 - bet0 - bb.value) < 0.01, "Space plays one round (stake %s)" % (bet1 - bet0))
		await _settle(0.5)
		await _key(KEY_SPACE, true)
		# Plinko's Drop repeats while Space is held (1.11.x, key_repeat); other
		# games ignore a key repeat (CasinoGame.key_repeat is off by default).
		_ok(absf(float(g.counters.get("casino_bet", 0.0)) - bet1 - bb.value) < 0.01, "plinko: a held Space (key repeat) drops again")
		# r7: every ball that lands is a row of "This visit", lost ones too.
		await _settle(3.0)
		var rows: Array = CasinoGame._recent.get("plinko", [])
		_ok(rows.size() >= 2, "plinko: every landed ball is a round on This visit, wins and losses (%d rows)" % rows.size())
		bet1 = float(g.counters.get("casino_bet", 0.0))
		kit.alert("Test", "A pop-up", [{"text": "OK", "style": "plain"}])
		await _settle(0.2)
		await _key(KEY_SPACE)
		_ok(absf(float(g.counters.get("casino_bet", 0.0)) - bet1) < 0.001, "Space under a pop-up plays nothing")
		await _key(KEY_ESCAPE)
		_ok(not kit.has_open() and lobby.hosted_game() == pg, "Esc closes the pop-up only")
		# M mutes the casino and M again unmutes it; the speaker follows.
		var m0 := bool(g.ui.get("cas_mute", false))
		await _key(KEY_M)
		var m1 := bool(g.ui.get("cas_mute", false))
		await _key(KEY_M)
		_ok(m1 != m0 and bool(g.ui.get("cas_mute", false)) == m0 and String(pg.mute_b.tooltip_text).contains("(M)"), "M toggles the casino's sound (%s, %s)" % [m1, pg.mute_b.tooltip_text])
		await _settle(1.5)
		await _key(KEY_ESCAPE)
		_ok(lobby.hosted_game() == null and lobby.scroll.visible, "Esc goes back to the lobby")
	lobby.refresh()
	await _settle(0.2)
	_ok(desk._recent_wrap.visible and desk._recent_box.get_child_count() >= 1, "Continue shows the game just played")
	# With the inspector open beside it (Stats), the folded lobby and the
	# stats table stay inside their margins, at a laptop size and the smallest.
	main.push(load("res://scripts/casino_stats_page.gd").new(), true)
	for wsize in [Vector2i(1366, 768), Vector2i(1024, 640)]:
		root.size = wsize
		await _settle(0.5)
		var lobby_end: float = desk.get_global_rect().end.x
		var head_end: float = lobby.header_right.get_global_rect().end.x
		var sp = main._stack.back() if not main._stack.is_empty() else null
		# The pane's own 16 inset on the right, measured from the window (the
		# page itself once grew past the window, taking the table with it).
		var st_end: float = sp._table.get_global_rect().end.x if sp != null else INF
		var all_end: float = sp.body.get_global_rect().end.x if sp != null else INF
		var st_ok: bool = sp != null and sp.get_global_rect().end.x <= wsize.x + 0.5 and st_end <= wsize.x - 16.0 + 0.5 and all_end <= wsize.x - 16.0 + 0.5
		_ok(lobby_end <= head_end + 0.5 and st_ok, "at %dx%d with Stats open the lobby ends by its header (%d, %d) and the stats panels end 16 inside the window (%d, %d)" % [wsize.x, wsize.y, int(lobby_end), int(head_end), int(all_end), int(st_end)])
	while not main._stack.is_empty():
		main.pop()
		await _settle(0.4)
	root.size = Vector2i(1440, 900)
	await _settle(0.3)
	# Hover on everything clickable in the lobby, and the lobby uses the width.
	var no_hover := _no_hover([lobby])
	_ok(no_hover.is_empty(), "every button in the lobby has a hover look %s" % [no_hover])
	root.size = Vector2i(1920, 1080)
	await _settle(0.4)
	var lw: float = desk.get_global_rect().size.x
	_ok(lw >= 0.6 * 1920.0, "the lobby spans %d of 1920 (at least 60%%)" % int(lw))
	root.size = Vector2i(1440, 900)
	await _settle(0.3)
	# Every game at three sizes: beside, rail in the window, header title, Rules;
	# hover on every button; at 1920 the table and its rail use the width.
	for size in [Vector2i(1920, 1080), Vector2i(1440, 900), Vector2i(1024, 640)]:
		root.size = size
		await _settle(0.3)
		for gm in lobby.GAMES:
			var gid := String(gm[0])
			lobby._on_game(gid)
			await _settle(0.4)
			var gp = lobby.hosted_game()
			if gp == null:
				_ok(false, "%s opens" % gid)
				continue
			var tag := "%s at %dx%d" % [gid, size.x, size.y]
			var go = gp.go_button()
			var ok: bool = gp.beside and gp._rail.is_visible_in_tree() and _inside(gp._rail) and go != null and _inside(go) \
				and go.size.y >= 28.0 and gp.title_row == null and gp._title_label.text == gp.title \
				and gp.rules_b != null and gp.rules_b.is_visible_in_tree() and _inside(gp.area)
			_ok(ok, "%s: board beside a rail in the window, main button %s, title in the header" % [tag, go.size if go != null else Vector2.ZERO])
			# The rail (1.13): the money, the game's own rows, the bet and the main
			# button, then the links; it ends where that ends, at the stage's foot.
			var foot: Control = gp._desk_foot
			var rail_r: Rect2 = gp._rail.get_global_rect()
			var free_h: float = rail_r.size.y - (foot.get_global_rect().end.y - gp.status.get_global_rect().position.y) - 2.0 * RAIL_PAD
			_ok(gp.status.get_index() == 0 and foot.get_index() == gp.side.get_child_count() - 1 and foot.get_index() == gp.dock.get_index() + 1 and gp._rail.size_flags_vertical == Control.SIZE_SHRINK_END and free_h <= 2.0,
				"%s: the rail is money, controls, links and ends with them (%d px spare)" % [tag, int(free_h)])
			_ok(gp.status.links.get_parent() == foot and gp.status.rk_l.is_visible_in_tree() and gp.status.jp_l.is_visible_in_tree() == gp.in_jackpot(), "%s: Rakeback, and Jackpot in the games that play for it, at the rail's foot" % tag)
			if gp.status_in_dock:
				var brow: Node = gp.dock.get_node_or_null("BonusRow")
				_ok(brow != null and brow.get_index() > gp.find_bet_bar().get_index(), "%s: Buy bonus on its own row under the bet" % tag)
			# The keys are the main button's tooltip, one to a line, each once.
			var kt: String = go.tooltip_text
			var keys: Array = Array(kt.split("\n"))
			_ok(keys.size() >= 4 and kt.contains("Space ") and keys.has("I rules") and keys.has("M mute") and kt.count("Esc ") == 1 and kt.count("M mute") == 1, "%s: the main button's tooltip lists every key once %s" % [tag, keys])
			var small_t: Array = []
			var words := 0
			for l in gp._rail.find_children("*", "Label", true, false):
				if (l as Label).is_visible_in_tree() and (l as Label).text != "":
					words += (l as Label).text.split(" ", false).size()
					if (l as Label).get_theme_font_size("font_size") < CasinoGame.DESK_CAP_FS:
						small_t.append((l as Label).text)
			for b in gp._rail.find_children("*", "Button", true, false):
				if (b as Button).is_visible_in_tree():
					words += (b as Button).text.replace("·", "").replace("›", "").split(" ", false).size()
			_ok(small_t.is_empty(), "%s: nothing in the rail is under %d %s" % [tag, CasinoGame.DESK_CAP_FS, small_t])
			_ok(words <= RAIL_WORDS, "%s: the rail is short to read (%d words)" % [tag, words])
			gp.status.set_win(1.23e6, true)
			await _settle(0.1)
			var mt := money_text(gp)
			_ok(mt.is_empty() and squashed(gp).is_empty(), "%s: every money label is one line inside its box %s %s" % [tag, mt, squashed(gp)])
			var mi: int = gp.mute_b.get_index() if gp.mute_b != null else -1
			_ok(gp.mute_b != null and gp.mute_b.get_parent() == gp.header_right and mi == gp.rules_b.get_index() + 1, "%s: the speaker sits right of Rules" % tag)
			# The money sits just above the bet bar (no dead gap between them).
			var st_end: float = gp.status.get_global_rect().end.y
			var dk_top: float = gp.dock.get_global_rect().position.y
			for n in gp.side.get_children():   # (Sic Bo's tabs on a small window stand between them)
				if n is Control and (n as Control).visible and n.get_index() > gp.status.get_index() and n.get_index() < gp.dock.get_index():
					st_end += (n as Control).size.y
			_ok(gp.status.get_index() < gp.dock.get_index() and dk_top - st_end <= 60.0, "%s: chips and win sit just above the bet (%d px)" % [tag, int(dk_top - st_end)])
			if size.x == 1920:
				var span: float = gp._rail.get_global_rect().end.x - gp.area.get_global_rect().position.x
				_ok(span >= 0.6 * 1920.0, "%s: the table and rail span %d (at least 60%%)" % [tag, int(span)])
			elif size.x == 1440:
				var nh := _no_hover([gp._rail, gp.header_right, gp.area])
				_ok(nh.is_empty(), "%s: every button has a hover look %s" % [tag, nh])
				var trims := count_shown(gp, CasinoGame.trim_text())
				_ok(trims == (1 if gp.in_jackpot() else 0), "%s: the jackpot's share shows %d time(s)" % [tag, trims])
				# No return figure on the game, its rail or its Rules sheet.
				gp.rules_b.pressed.emit()
				await _settle(0.3)
				var kb: Node = root.find_child("Keys", true, false)
				_ok(kb != null and (kb as Control).is_visible_in_tree() and (kb as Node).find_children("*", "HBoxContainer", true, false).size() == keys.size(), "%s: the Rules sheet lists the same keys" % tag)
				var gr := return_shown(root)
				_ok(gr == "" and _return_in(String(gp.rules_b.tooltip_text)) == "", "%s: the game, rail and Rules show no return figure (%s)" % [tag, gr])
				while kit.close_top():
					await _settle(0.2)
			lobby.close_game()
			await _settle(0.2)
	root.size = Vector2i(1440, 900)
	await _settle(0.3)
	# Blackjack on the keys: Space deals, S stands, the hand is paid once.
	lobby._on_game("blackjack")
	await _settle(0.5)
	var bj = lobby.hosted_game()
	if bj != null:
		var before: float = g.chips()
		await _key(KEY_SPACE)
		await _settle(1.2)
		var dealt: bool = bj._bj.phase != "idle" or bj._settled
		_ok(dealt and g.chips() < before + bj._paid + 0.01, "blackjack: Space deals")
		if bj._bj.phase == "player":
			_ok(bj.is_busy(), "blackjack: busy while a hand is in play (the rail waits)")
			await _key(KEY_SPACE)
			await _settle(0.3)
			_ok(bj._bj.phase == "player", "blackjack: Space mid-hand does not stand")
			await _key(KEY_S)
			await _settle(2.5)
		_ok(bj._bj.phase != "player", "blackjack: S stands")
		var t_idle := Time.get_ticks_msec()
		while bj.is_busy() and Time.get_ticks_msec() - t_idle < 30000:   # polls: a generous deadline costs nothing when it passes
			await _settle(0.2)
		_ok(not bj.is_busy(), "blackjack: not busy once the result has shown")
		lobby.close_game()
		await _settle(0.3)
	# Video poker: keys 1 to 5 hold the cards; busy while the draw turns over.
	lobby._on_game("poker")
	await _settle(0.5)
	var vp = lobby.hosted_game()
	if vp != null:
		await _key(KEY_SPACE)
		await _settle(0.8)
		if vp._phase == "hold":
			await _key(KEY_1)
			await _key(KEY_3)
			_ok(vp._holds == [true, false, true, false, false], "poker: keys 1 and 3 hold those cards (%s)" % [vp._holds])
			await _key(KEY_1)
			_ok(not vp._holds[0], "poker: 1 again frees the card")
			await _key(KEY_6)   # r8: a slip past the 5 opened another section and lost the hand
			await _settle(0.8)
			_ok(lobby.hosted_game() == vp and vp._phase == "hold" and main.get("_current") == 6, "poker: 6 beside the 5 never leaves the hand")
			vp._on_go()
			_ok(vp.is_busy() or Motion.reduced(), "poker: busy while the drawn cards turn over")
			var t_vp := Time.get_ticks_msec()
			while vp.is_busy() and Time.get_ticks_msec() - t_vp < 30000:
				await _settle(0.2)
			_ok(not vp.is_busy() and vp._phase == "idle", "poker: idle again after the draw")
		else:
			_ok(false, "poker: Space deals (phase %s)" % vp._phase)
		lobby.close_game()
		await _settle(0.3)
	# Every other game holds the rail's numbers back while a round plays
	# out, then shows it (blackjack and poker above, roulette and Sic Bo in
	# tables_ui_test).
	g.reduce_motion = false
	for bid in ["forge", "classic", "crash", "plinko", "races", "tower"]:
		lobby._on_game(bid)
		await _settle(0.5)
		var bp = lobby.hosted_game()
		if bp == null:
			_ok(false, "%s opens" % bid)
			continue
		# What the rail says of the round: the chips with the pay already in, or
		# a win, would tell the result before the reveal.
		var pre: float = g.chips()
		var bet_c0 := float(g.counters.get("casino_bet", 0.0))
		var bet_of := 0.0
		var first := ""
		var won0 := float(g.casino_game_stats(bid).get("won", 0.0))
		if bid == "tower":
			# Called directly: key timing on a busy machine made this flaky.
			bp._on_go()   # start a climb
			await _settle(0.1)
			_ok(bp._live(), "tower: a climb starts")
			# Only the stake has gone; a cash out then shows its pay at once.
			bet_of = float(g.counters.get("casino_bet", 0.0)) - bet_c0
			first = bp.status.chips_l.text
			bp._on_pick(0)   # a bad box reveals the tower at once
			if bp._live() and not bp.is_busy():
				bp._on_go()   # a safe box: cash out, which reveals it too
		else:
			if bid == "crash":
				# A seeded round that climbs past 2x: about 3% of real rounds
				# crash at 1.00x at once, too fast to see it busy (a CI flake).
				var cs := 1
				while CrashMath.new(cs).roll() < 2.0 and cs < 200:
					cs += 1
				bp._cm = CrashMath.new(cs)
			# The game's own Space, called directly (1.9): a key pushed through
			# input on a loaded CI machine sometimes started nothing or two things.
			bp.desk_key(KEY_SPACE)
		var was_busy := false
		var leaked := false
		var cashed := false
		var skipped := false
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 60000:
			if bp.is_busy():
				if not was_busy and bid != "tower":   # the round has just begun: only the stake has gone
					bet_of = float(g.counters.get("casino_bet", 0.0)) - bet_c0
					first = bp.status.chips_l.text
				was_busy = true
				if bid in ["plinko", "races"] and g.chips() > pre - bet_of + 0.005 and bp.status.chips_l.text == CasinoGame.chips_text(g.chips()):
					leaked = true
			elif was_busy:
				break
			var el := Time.get_ticks_msec() - t0
			if bid == "crash" and bp._running and ((not cashed and el > 500) or (cashed and not skipped and el > 2500)):
				# Cash out; the curve runs on to its crash, and Space again skips it.
				skipped = cashed
				cashed = true
				bp.desk_key(KEY_SPACE)
			await _settle(0.05)
		var t1 := Time.get_ticks_msec()
		while bp.status.chips_l.text != CasinoGame.chips_text(g.chips()) and Time.get_ticks_msec() - t1 < 20000:   # a loaded machine: give it a moment
			await _settle(0.1)
		var said: String = bp.status.chips_l.text
		_ok(was_busy and not leaked and bet_of > 0.0 and first == CasinoGame.chips_text(pre - bet_of) and said == CasinoGame.chips_text(g.chips()), "%s: busy while the round plays, the rail's chips wait, then show it (busy %s, early %s, %s then %s, wants %s then %s, still busy %s, %d ms)" % [bid, was_busy, leaked, first, said, CasinoGame.chips_text(pre - bet_of), CasinoGame.chips_text(g.chips()), bp.is_busy(), Time.get_ticks_msec() - t0])
		lobby.close_game()
		await _settle(0.3)
	g.reduce_motion = true
	# Roulette: Right picks the next chip.
	lobby._on_game("roulette")
	await _settle(0.5)
	var rp = lobby.hosted_game()
	if rp != null:
		var c0: float = rp._chip
		await _key(KEY_RIGHT)
		_ok(rp._chip > c0, "roulette: Right picks a bigger chip (%s to %s)" % [c0, rp._chip])
		await _key(KEY_LEFT)
		_ok(is_equal_approx(rp._chip, c0), "roulette: Left goes back")
		# One Rebet on screen: with last spin's bets and an empty table the
		# main button is "Rebet · £X" and the small Rebet hides; R still rebets.
		for tp in [rp]:
			(tp._cells["red"] as Button).pressed.emit()
			await _settle(0.1)
			tp._last_bets = tp._bets.duplicate(true)
			tp._bets = {}
			tp._update_marks()
			tp.refresh()
			var rebets: int = tp.find_children("*", "Button", true, false).filter(func(b): return (b as Button).is_visible_in_tree() and String((b as Button).text).begins_with("Rebet")).size()
			_ok(String(tp.go_button().text).begins_with("Rebet · ") and not tp._again_b.visible and rebets == 1, "roulette: one Rebet on screen (%d), the main button's" % rebets)
			await _key(KEY_R)
			await _settle(0.2)
			_ok(not tp._bets.is_empty() and tp._again_b.visible, "roulette: R puts the last bets down; the small button is back as ×2")
			tp._bets = {}
			tp._last_bets = {}
			tp._update_marks()
			tp.refresh()
		# The whole mat on a computer: no tabs, every bet's cell in view on
		# the felt, none on another, and a click on one places a chip there.
		var mat_r: Rect2 = rp._mat.get_global_rect().grow(0.5)
		var rects: Array = []
		var cells_ok: bool = rp._full and not rp._tabs.is_visible_in_tree() and rp._cells.size() == 49
		for k in rp._cells.keys():
			var cb: Button = rp._cells[k]
			var cr := cb.get_global_rect()
			if not cb.is_visible_in_tree() or not mat_r.encloses(cr) or not _inside(cb):
				cells_ok = false
			for o in rects:
				if (o as Rect2).grow(-0.5).intersects(cr.grow(-0.5)):
					cells_ok = false
			rects.append(cr)
		_ok(cells_ok, "roulette: one whole mat, all 49 bets in view, none overlapping, no tabs")
		var z: Button = rp._cells["straight:0"]
		var c1: Button = rp._cells["column:1"]
		var n1: Button = rp._cells["straight:1"]
		var n3: Button = rp._cells["straight:3"]
		_ok(z.size.y > 2.5 * n1.size.y and absf(c1.get_global_rect().get_center().y - n1.get_global_rect().get_center().y) < 1.0 \
			and n3.global_position.y < n1.global_position.y and rp._wheel.get_parent() == rp._wheel_slot and rp._wheel.is_visible_in_tree(),
			"roulette: zero down three rows, 3 above 1, Col 1 at the end of 1's row, the wheel above the mat")
		await _click(rp._cells["straight:17"])
		await _click(rp._cells["red"])
		_ok(rp._bets.has("straight:17") and rp._bets.has("red"), "roulette: a click on the mat places a chip (%s)" % [rp._bets.keys()])
		await _key(KEY_C)
		await _key(KEY_TAB)
		_ok(not rp._tabs.is_visible_in_tree(), "roulette: Tab does nothing with the whole mat")
		# A resize with a game open keeps the desktop sizes (no second shrink).
		var go_h: float = rp.go_button().size.y
		root.size = Vector2i(1024, 640)
		await _settle(0.4)
		root.size = Vector2i(1440, 900)
		await _settle(0.4)
		_ok(absf(rp.go_button().size.y - go_h) < 0.5 and rp.go_button().size.y >= 40.0, "a resize keeps the main button's size (%s then %s)" % [go_h, rp.go_button().size.y])
		# With the inspector open beside the game, Esc closes the inspector first.
		main.push(load("res://scripts/casino_stats_page.gd").new(), true)
		await _settle(0.6)
		# The board beside the inspector is too narrow for the whole mat:
		# the tabs come back, every cell still a fair size.
		var n7: Button = rp._cells["straight:7"]
		_ok(not rp._full and rp._tabs.is_visible_in_tree() and n7.size.x >= 30.0, "roulette with the inspector open: the tabbed mat, cells %s" % n7.size)
		await _key(KEY_ESCAPE)
		await _settle(0.4)
		_ok(lobby.hosted_game() == rp and main._stack.is_empty(), "Esc closes the inspector before the game")
		_ok(rp._full and not rp._tabs.is_visible_in_tree() and rp._wheel.is_visible_in_tree(), "roulette: the inspector closed, the whole mat and the wheel are back")
		# Switched to the tabs with the ball running: the wheel stays in view.
		rp._spinning = true
		main.push(load("res://scripts/casino_stats_page.gd").new(), true)
		await _settle(0.6)
		_ok(not rp._full and rp._wheel.is_visible_in_tree(), "roulette: the inspector opening mid-spin keeps the wheel in view")
		await _key(KEY_ESCAPE)
		await _settle(0.4)
		rp._spinning = false
		lobby.close_game()
		await _settle(0.3)
	# A game pushed into the inspector (as a plain page) still works there,
	# laid out down the page.
	var ip = load("res://scripts/roulette_page.gd").new()
	main.push(ip, true)
	await _settle(0.8)
	var ig = ip.go_button()
	_ok(not ip.beside and ig != null and _inside(ig), "a game in the inspector lays out down the page, main button in the window")
	_ok(not ip._full and ip._tabs.is_visible_in_tree(), "roulette in the inspector keeps its Numbers and Outside tabs")
	_ok(ip.is_in_group(CasinoGame.SCREEN_GROUP) and lobby.is_in_group(CasinoGame.SCREEN_GROUP), "the lobby and the game are casino screens (the murmur's group)")
	await _key(KEY_1)
	await _settle(0.3)
	_ok(lobby.hosted_game() == null, "with a game open over the lobby, 1 does not open another")
	main.show_page(6)   # (1 may have gone to the sidebar: Home)
	await _settle(0.4)
	while not main._stack.is_empty():
		main.pop()
		await _settle(0.4)
	# Another section ends the game, as leaving it does on a phone.
	lobby._on_game("tower")
	await _settle(0.4)
	# Tower with real clicks (above, the climb is driven from code to keep its
	# timing tight): the main button starts a climb, a click on a box picks it.
	var tw = lobby.hosted_game()
	if tw != null:
		var tb0 := float(g.counters.get("casino_bet", 0.0))
		if not tw._live():
			await _click(tw.go_button())
		var started: bool = tw._live() and float(g.counters.get("casino_bet", 0.0)) > tb0
		await _settle(0.5)   # past the start's double-tap hold
		var rr: Dictionary = g.ui.get("tower_round", {})
		var picks0 := (rr.get("picks", []) as Array).size()
		var cell: Rect2 = tw._board._cell(int(rr.get("step", 0)), 0)
		await _click_at(tw._board.get_global_transform() * cell.get_center())
		_ok(started and (rr.get("picks", []) as Array).size() == picks0 + 1, "tower: a real click on the main button starts a climb, a click on a box picks it")
	main.show_page(0)
	await _settle(0.4)
	_ok(lobby.hosted_game() == null, "leaving the Casino section closes the game")
	_ok(kit.sfx == null or not kit.sfx.ambience_on(), "leaving the Casino section stops the room murmur")
	# The smallest window: the tote board's six names in full, and a
	# computer's words say Click.
	root.size = Vector2i(1024, 640)
	main.show_page(6)
	await _settle(0.5)
	lobby._on_game("races")
	await _settle(0.8)
	var rc = lobby.hosted_game()
	var cut: Array = []
	for i in rc._rows.size():
		if String(rc._rows[i].shown_name) != String(RaceMath.RUNNERS[i][0]):
			cut.append(rc._rows[i].shown_name)
	_ok(cut.is_empty(), "races at 1024 x 640: every car's name in full %s" % [cut])
	lobby.close_game()
	await _settle(0.3)
	lobby._on_game("poker")
	await _settle(0.5)
	lobby.hosted_game().show_info()
	await _settle(0.4)
	var pw := _texts(root)
	_ok(pw.contains("Click Suggest holds") and not pw.contains("Tap Suggest holds"), "video poker's rules say Click on a computer")
	while kit.close_top():
		await _settle(0.2)
	lobby.close_game()
	await _settle(0.5)
	# No choice in a round gives away how it will go.
	await load("res://tests/casino_same.gd").run(self, main, _ok)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)
