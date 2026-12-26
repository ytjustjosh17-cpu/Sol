class_name DeskCasino
extends VBoxContainer
## The casino lobby on a computer (Kit.desktop, casino open): a casino floor,
## not a list. CasinoPage builds it into its body and hands it refresh().
##   room     carpet, a dark far wall with warm glows, a vignette: a layer
##            behind the page's scroll (Room), so the floor runs edge to edge
##   top      the chips plaque | the lit sign (neon name, chase bulbs, the
##            jackpot as a big number) | result, daily wheel and Continue
##   floor    every game as the thing itself under a downlight: slot
##            cabinets (neon topper, chase bulbs, reels under glass), bar-top
##            cabinets for the quick games, then Tables (a kidney roulette
##            table, a square Sic Bo table, a half-moon blackjack table, a
##            video poker cabinet) and Arcade (a tote board, a lit pillar).
##            One name on each. Sized from the window, so all twelve are
##            in view from a 1366 x 768 laptop up. Keys 1 to 9, 0, - and =
##            open them in floor order (each card shows its key at the right of its name).
## Buy chips, Cash out, Stats and Rules are the page's header actions, the
## casino's speaker beside Rules. The wordy parts (limits, the jackpot's
## rules) are behind Rules.
## A narrow page (the inspector open beside it, a small window) folds: no
## sign (the jackpot moves to the chips plaque), the groups stack and wrap.

const RATE_TEXT := "Chips 1 to 1, no fee"   # as Game.buy_chips() and Game.cash_out() do (casino_desk_test checks)
const WIDE_AT := 900.0       # under this the lobby folds (see _fit)
const GAP := 14.0
const HEAD_H := 22.0         # a group's floor label
const PLAQUE_W := 280.0
const CARD_MIN := 168.0      # a folded floor wraps cards at this width
const TOP_NAMES := {"forge": "SUN FORGE", "classic": "RED SUN", "neon": "NEON REEF", "vault": "IRON VAULT"}
# The floor on a computer: two rows, two groups each (phones keep CasinoPage.GROUPS).
const DESK_GROUPS := [
	["Slots", ["forge", "classic", "neon", "vault"]],
	["Quick games", ["crash", "plinko"]],
	["Tables", ["roulette", "sicbo", "blackjack", "poker"]],
	["Arcade", ["races", "tower"]],
]
# The key that opens each game, in floor order (CasinoPage.GAMES order).
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL]
const KEY_NAMES := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="]

var page: CasinoPage
var _out_b: Control   # Cash out and Buy chips (hidden in a Casino night)
var _buy_b: Control
var _room: Room
var _top: HBoxContainer
var _sign: Sign
var _wallet: Plaque
var _side: Plaque
var _chips_l: Label
var _bet_l: Label
var _win_l: Label
var _jp_l: Label             # the jackpot in the chips plaque when the sign is folded away
var _result_l: Label
var _wheel_b: Button
var _wheel_l: Label
var _rk_box: Control
var _rk_l: Label
var _recent_wrap: VBoxContainer
var _recent_box: HBoxContainer
var _recent_sig := "-"
var _rate_l: Label
var _row_a: BoxContainer     # slots | quick games (stacked when folded)
var _row_b: BoxContainer     # tables | arcade
var _groups := {}            # group name -> {"grid": GridContainer, "head": FloorLabel, "n": int, "ids": Array}
var _cards := {}             # game id -> Card
var _narrow := -1


func _init(p: CasinoPage) -> void:
	page = p
	add_theme_constant_override("separation", int(GAP))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_header_actions()
	_room = Room.new()
	page.add_child(_room)
	page.move_child(_room, 0)   # behind the header and the scroll
	page.scroll.visibility_changed.connect(func(): _room.visible = page.scroll.visible)   # a game hosted over the lobby draws its own room
	_top_row()
	_floor()
	page.resized.connect(_fit, CONNECT_DEFERRED)
	page.scroll.resized.connect(_fit, CONNECT_DEFERRED)
	resized.connect(_fit, CONNECT_DEFERRED)
	_fit.call_deferred()


func _room_w() -> float:
	## The width the page gives its content: its size less the margins the
	## shell set, so the floor never runs past its right margin.
	var m := page.get("_margin") as MarginContainer
	if m != null:
		return page.size.x - float(m.get_theme_constant("margin_left")) - float(m.get_theme_constant("margin_right"))
	return page.size.x - 2.0 * Kit.margin()


func _fit() -> void:
	## Wide: sign between the plaques, slots and quick games on one row,
	## tables on the next, every card sized from the window's height so the
	## floor fills it. Narrow: no sign, groups stacked, cards wrapping.
	var room := _room_w()
	if room < 1.0 or _top == null:
		return
	var n := 1 if room < WIDE_AT else 0
	if n != _narrow:
		_narrow = n
		_sign.visible = n == 0
		_jp_l.visible = n == 1
		_row_a.vertical = n == 1
		_row_b.vertical = n == 1
		for p in [_wallet, _side]:
			(p as Control).custom_minimum_size.x = 0.0 if n == 1 else PLAQUE_W
			(p as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL if n == 1 else Control.SIZE_FILL
		if _rate_l != null:
			_rate_l.visible = n == 0   # (the Buy chips tooltip and Rules still say it)
	var avail := page.scroll.size.y - 40.0   # the scroll less the margins above and below the body
	var card_h := 190.0
	if n == 0:
		var top_h := clampf(avail * 0.22, 128.0, 212.0)
		_sign.custom_minimum_size.y = top_h
		var pw := clampf(room * 0.2, 236.0, 330.0)
		_wallet.custom_minimum_size.x = pw
		_side.custom_minimum_size.x = pw
		_chips_l.add_theme_font_size_override("font_size", int(clampf(top_h * 0.21, 26.0, 44.0)))
		_result_l.add_theme_font_size_override("font_size", int(clampf(top_h * 0.13, 20.0, 28.0)))
		card_h = clampf((avail - top_h - 2.0 * HEAD_H - 4.0 * GAP - 6.0) * 0.5, 176.0, 420.0)
		for k in _groups.keys():
			var gd: Dictionary = _groups[k]
			(gd["grid"] as GridContainer).columns = int(gd["n"])
	else:
		_sign.custom_minimum_size.y = 0.0
		var cols := clampi(int((room + GAP) / (CARD_MIN + GAP)), 2, 6)
		for k in _groups.keys():
			var gd: Dictionary = _groups[k]
			(gd["grid"] as GridContainer).columns = mini(cols, int(gd["n"]))
	for c in _cards.values():
		if absf((c as Control).custom_minimum_size.y - card_h) > 0.5:
			(c as Control).custom_minimum_size.y = card_h


# ---- the page header: chips, stats, rules, sound ---------------------------------

func _header_actions() -> void:
	if page.header_right == null:
		return
	_rate_l = DeskUI.caption(RATE_TEXT)
	_rate_l.tooltip_text = "Buy chips with cash and cash them out at the same rate, any time"
	_rate_l.mouse_filter = Control.MOUSE_FILTER_PASS
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_right", 8)
	rm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rm.add_child(_rate_l)
	page.header_right.add_child(rm)
	var stats := DeskUI.button("Stats", "secondary", "Every game's rounds, wins and result")
	stats.pressed.connect(func():
		Kit.tick()
		page.push_page.emit(CasinoStatsPage.new()))
	page.header_right.add_child(stats)
	var out := DeskUI.button("Cash out", "secondary", "Turn chips back into cash")
	_out_b = out
	out.pressed.connect(func():
		Kit.tick()
		if Game.chips() < 0.01:
			Kit.toast("No chips to cash out")
			return
		TradeSheet.open("chips", "", "chips_out"))
	page.header_right.add_child(out)
	var buy := DeskUI.button("Buy chips", "primary", "Chips play every game. " + RATE_TEXT + ".")
	_buy_b = buy
	buy.pressed.connect(func():
		Kit.tick()
		if Game.cash < 0.01:
			Kit.toast("No cash to spend")
			return
		TradeSheet.open("chips", "", "chips_in"))
	page.header_right.add_child(buy)
	var rules := DeskUI.button("Rules", "secondary", "Limits and the jackpot")
	rules.pressed.connect(func():
		Kit.tick()
		_rules())
	page.header_right.add_child(rules)
	var mute := CasinoDecor.mute_button()
	mute.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	page.header_right.add_child(mute)
	center_icon(mute)


static func center_icon(b: Control) -> void:
	## The speaker's icon in the middle of its button (MuteButton centres it
	## only on resized, which a fixed-size button never sends).
	var fit := func():
		for ch in b.get_children():
			if ch is Control:
				var c := ch as Control
				var cs := c.size if c.size.x > 0.5 else c.get_combined_minimum_size()
				c.position = ((b.size - cs) * 0.5).round()
	b.item_rect_changed.connect(fit)
	for ch in b.get_children():
		if ch is Control:
			(ch as Control).resized.connect(fit)
	b.ready.connect(fit.call_deferred)


func _rules() -> void:
	## The lobby's small print, short lines, figures from Data and Game.
	var outside: Array = CasinoPage.NO_JACKPOT.map(func(gid): return String(CasinoPage._game(String(gid))[1]))
	var night := Game.night_active()   # C5: the house's chips: nothing to buy, no jackpot
	var lines: PackedStringArray = [
		"Casino night: free chips. Leaving ends it." if night else "Chips: 1 to 1 with cash, no fee.",
		"Bet as much as you like.",
		"Max win %s a round. It grows with your income." % Game.money_short(Game.casino_max_win()),
	]
	if night:
		lines.append("No jackpot on the house's chips.")
	else:
		lines.append_array(PackedStringArray([
			"Jackpot %s. Bet %s+ for a 1 in %s chance." % [Game.money_short(Game.jackpot_pot()), Game.money_short(Game.jackpot_min_bet()), Game.group(int(round(1.0 / Data.JP_CHANCE)))],
			"Bet %s+ to win it all. Smaller bets win a share." % Game.money_short(Game.jackpot_full_bet()),
			"%d%% of wins feeds the jackpot." % int(round(Data.JP_TRIM * 100.0)),
			"No jackpot: " + " and ".join(PackedStringArray(outside)) + ".",
		]))
	lines.append("Keys: 1 to 9, 0, - and = open a game.")
	var n := int(Game.counters.get("jackpots", 0.0))
	if n > 0:
		lines.append("Jackpots won: %s. Biggest %s." % [Game.group(n), Game.money_short(float(Game.counters.get("best_jackpot", 0.0)))])
	Kit.sheet("Casino rules", "\n".join(lines), [{"text": "Close", "style": "plain"}])


# ---- top: chips | sign | result, wheel, Continue ---------------------------------

func _top_row() -> void:
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", int(GAP))
	add_child(_top)
	# Chips: the big number, the table limits under it.
	_wallet = Plaque.new()
	_top.add_child(_wallet)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 2)
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	_wallet.add_child(wv)
	wv.add_child(_cap("Chips"))
	_chips_l = UI.label("", 30, UI.TEXT)
	_chips_l.add_theme_font_override("font", UI.DISPLAY)
	_chips_l.clip_text = true
	_chips_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	wv.add_child(_chips_l)
	_jp_l = UI.label("", Kit.fs_body(), UI.BRASS_HI, true)
	_jp_l.visible = false
	wv.add_child(_jp_l)
	var lim := HBoxContainer.new()
	lim.add_theme_constant_override("separation", 18)
	wv.add_child(lim)
	_bet_l = _mini(lim, "Max bet", "")
	_bet_l.get_parent().visible = false   # 1.11.x: no bet limit (the rules line names the jackpot bet)
	_win_l = _mini(lim, "Max win", "The most one round can pay. Grows with your income.")
	# Rakeback (1.11.x): what has built up; a click opens its card (Claim).
	_rk_l = _mini(wv, "Rakeback", RakebackSheet.info_text() + " Click to claim.")
	_rk_l.add_theme_color_override("font_color", UI.UP)
	_rk_box = _rk_l.get_parent() as Control
	_rk_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_rk_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rk_box.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and not Kit.stray(_rk_box):
			RakebackSheet.open())
	Kit.watch(_rk_box)
	# The sign: the casino's name in neon, the jackpot under it.
	_sign = Sign.new()
	_sign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top.add_child(_sign)
	# Result, the daily wheel, Continue.
	_side = Plaque.new()
	_top.add_child(_side)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	_side.add_child(sv)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 16)
	sv.add_child(sh)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 0)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(rv)
	rv.add_child(_cap("Casino all time"))
	_result_l = UI.label("", 20, UI.TEXT)
	_result_l.add_theme_font_override("font", UI.DISPLAY)
	DeskUI.tip(_result_l, "Won less bet, every round. Stats has each game.")
	rv.add_child(_result_l)
	var wh := VBoxContainer.new()
	wh.add_theme_constant_override("separation", 2)
	wh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(wh)
	wh.add_child(_cap("Daily wheel"))
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 8)
	wh.add_child(wrow)
	var wart := CasinoPage.CasinoArt.new("wheel", 34.0)
	wart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrow.add_child(wart)
	_wheel_b = DeskUI.button("Free spin", "secondary", "1 free spin a day: each slice pays your income for that time")
	_wheel_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_wheel_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wheel_b.custom_minimum_size.x = 64.0
	_wheel_b.pressed.connect(func():
		Kit.tick()
		WheelSheet.open())
	wrow.add_child(_wheel_b)
	_wheel_l = UI.label("Tomorrow", Kit.fs_body(), UI.sub(), true)
	_wheel_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrow.add_child(_wheel_l)
	_recent_wrap = VBoxContainer.new()
	_recent_wrap.add_theme_constant_override("separation", 4)
	_recent_wrap.visible = false
	sv.add_child(_recent_wrap)
	_recent_wrap.add_child(_cap("Continue"))
	_recent_box = HBoxContainer.new()
	_recent_box.add_theme_constant_override("separation", 6)
	_recent_wrap.add_child(_recent_box)


static func _cap(t: String) -> Label:
	## A plaque's quiet label: small brass capitals.
	var l := UI.label(t.to_upper(), Kit.fs_caption(), Color(UI.BRASS_HI, 0.75), true)
	return l


func _mini(parent: Control, cap: String, tip: String) -> Label:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	parent.add_child(v)
	var c := UI.label(cap, Kit.fs_caption(), UI.sub())
	v.add_child(c)
	var l := UI.label("", Kit.fs_body(), UI.TEXT, true)
	DeskUI.tip(v, tip)
	v.add_child(l)
	return l


# ---- the floor: every game, grouped ----------------------------------------------

func _floor() -> void:
	## Two rows of two groups: Slots | Quick games, then Tables | Arcade.
	_row_a = BoxContainer.new()
	_row_a.add_theme_constant_override("separation", int(GAP) * 2)
	add_child(_row_a)
	_row_b = BoxContainer.new()
	_row_b.add_theme_constant_override("separation", int(GAP) * 2)
	add_child(_row_b)
	for grp in DESK_GROUPS:
		var gname := String(grp[0])
		var ids: Array = grp[1]
		var gv := VBoxContainer.new()
		gv.add_theme_constant_override("separation", 8)
		gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gv.size_flags_stretch_ratio = float(ids.size())
		(_row_a if gname in ["Slots", "Quick games"] else _row_b).add_child(gv)
		var head := FloorLabel.new(gname)
		gv.add_child(head)
		var grid := GridContainer.new()
		grid.columns = ids.size()
		grid.add_theme_constant_override("h_separation", int(GAP))
		grid.add_theme_constant_override("v_separation", int(GAP))
		gv.add_child(grid)
		for gid in ids:
			var gm := CasinoPage._game(String(gid))
			if gm.is_empty():
				continue
			var c := Card.new(gm, key_name(String(gid)))
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.pressed.connect(page._on_game.bind(String(gid)))
			grid.add_child(c)
			_cards[String(gid)] = c
		_groups[gname] = {"grid": grid, "head": head, "n": ids.size(), "ids": ids}


static func key_name(gid: String) -> String:
	## The key that opens a game in the lobby ("" past the twelfth).
	for i in CasinoPage.GAMES.size():
		if String(CasinoPage.GAMES[i][0]) == gid:
			return String(KEY_NAMES[i]) if i < KEY_NAMES.size() else ""
	return ""


func _unhandled_key_input(e: InputEvent) -> void:
	## The lobby's keys: 1 to 9, 0, - and = open the games in floor order.
	## (While the lobby shows these take the place of the sidebar's 1 to 9.)
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo or not is_visible_in_tree():
		return
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or k.shift_pressed or Kit.has_open() or Kit.pane_open:
		return
	if page.hosted_game() != null:
		return
	for n in get_tree().get_nodes_in_group(CasinoGame.SCREEN_GROUP):
		if n is CasinoGame and (n as Control).is_visible_in_tree():
			return   # a game open over the lobby (in the inspector) keeps its own keys
	var f := get_viewport().gui_get_focus_owner()
	if (f is LineEdit or f is TextEdit) and f.is_visible_in_tree():
		return
	var i := key_index(k)
	if i < 0 or i >= CasinoPage.GAMES.size():
		return
	get_viewport().set_input_as_handled()
	page._on_game(String(CasinoPage.GAMES[i][0]))


static func key_index(k: InputEventKey) -> int:
	## Which game a key opens (its place in floor order, or -1): the key
	## itself, the same key on the number pad, or the key in that place on the
	## board (a layout where the digit is a shifted one).
	var i := KEYS.find(k.keycode)
	if i < 0 and k.keycode >= KEY_KP_0 and k.keycode <= KEY_KP_9:
		i = KEYS.find(KEY_0 + int(k.keycode - KEY_KP_0))
	if i < 0 and k.keycode == KEY_NONE:
		i = KEYS.find(k.physical_keycode)
	return i


static func last_text(at: float) -> String:
	## "3 h ago" (Casino stats uses it too).
	if at <= 0.0:
		return "Not played"
	var s := Game.now() - at
	return "Just now" if s < 60.0 else UI.dur(s) + " ago"


func refresh() -> void:
	if _sign == null:
		return
	var jp := Game.money_short(Game.jackpot_shown())
	var jn := Game.night_active()   # C5: no jackpot on the house's chips
	_sign.set_jackpot("" if jn else jp)
	_jp_l.text = "" if jn else "Jackpot " + jp
	var full := Game.money(Game.shown_chips())
	var cfs := _chips_l.get_theme_font_size("font_size")
	var fits := _chips_l.size.x <= 0.0 or UI.caps_font(full).get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x <= _chips_l.size.x
	UI.set_display(_chips_l, full if fits else Game.money_short(Game.shown_chips()))   # never "£1,790,0..."
	_chips_l.tooltip_text = "Chips to play with. Cash %s." % Game.money_short(Game.shown_cash())
	var night := Game.night_active()   # C5: the house's chips: no buying or cashing; leaving pays back
	_out_b.visible = not night
	_buy_b.visible = not night
	_rate_l.text = ("Casino night: leaving ends it; up to %s comes back" % Game.money_short(Game.night_keep())) if night else RATE_TEXT
	_bet_l.text = Game.money_short(Game.casino_ref_bet())
	_win_l.text = Game.money_short(Game.casino_max_win())
	var bet := float(Game.counters.get("casino_bet", 0.0))
	var net := float(Game.counters.get("casino_won", 0.0)) - bet + Game.casino_waiting_stake()
	if bet > 0.0:
		_result_l.text = Plain.signed(net)
		_result_l.add_theme_color_override("font_color", UI.UP if net >= 0.0 else UI.DOWN)
	else:
		_result_l.text = "None yet"
		_result_l.add_theme_color_override("font_color", UI.sub())
	var ready := Game.wheel_ready()
	_wheel_b.visible = ready
	_wheel_l.text = "Ready" if ready else ("Full casino" if Game.night_active() else "Tomorrow")   # C5: not on a Casino night
	_wheel_l.add_theme_color_override("font_color", UI.GOLD if ready else UI.sub())
	_wheel_l.tooltip_text = "" if ready or Game.night_active() else WheelSheet.next_words()
	_rk_box.visible = Game.casino_full() and not night
	_rk_l.text = Game.money_short(Game.rake_total()) + (" · Claim ›" if RakebackSheet.can_claim() else " ›")
	# A group whose games wait on High tables says its price on its header.
	for gname in _groups.keys():
		var gd: Dictionary = _groups[gname]
		var shut := false
		for gid in gd["ids"]:
			if not _game_open(String(gid)):
				shut = true
		(gd["head"] as FloorLabel).set_note("%d points" % Game.path_cost("u_tables") if shut else "", shut)
	for gid in _cards.keys():
		var cd: Card = _cards[gid]
		cd.set_state(not _game_open(String(gid)), page._waiting(String(gid)))
		cd.tooltip_text = cd._tip()   # the jackpot's smallest bet moves with income
	_refresh_recent()


static func _game_open(gid: String) -> bool:
	## Keyed on the game's gate: "tables" games wait on High tables.
	var gm := CasinoPage._game(gid)
	return gm.is_empty() or String(gm[5]) != "tables" or Game.tables_open()


func _refresh_recent() -> void:
	## Continue: the games opened last (newest first), as small pictures; on
	## a save from before that list, the games played last. None: hidden.
	var rec: Array = (Game.ui.get("casino_recent", []) as Array).duplicate() if typeof(Game.ui.get("casino_recent")) == TYPE_ARRAY else []
	if rec.is_empty():
		var by_last: Array = []
		for gm in CasinoPage.GAMES:
			var st: Dictionary = Game.casino_game_stats(String(gm[0]))
			var at := float(st.get("last", 0.0))
			if at > 0.0 or float(st.get("rounds", 0.0)) > 0.0:
				by_last.append([at, String(gm[0])])
		by_last.sort_custom(func(x, y): return float(x[0]) > float(y[0]))
		for e in by_last.slice(0, 3):
			rec.append(e[1])
	var ids: Array = []
	for r in rec:
		if not CasinoPage._game(String(r)).is_empty():
			ids.append(String(r))
	var sig := ",".join(ids) + "|" + ",".join(ids.map(func(x): return page._waiting(x)))
	if sig == _recent_sig:
		return
	_recent_sig = sig
	for ch in _recent_box.get_children():
		ch.queue_free()
	_recent_wrap.visible = not ids.is_empty()
	for gid in ids:
		var gm := CasinoPage._game(gid)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(40, 40)
		var wait := page._waiting(gid)
		b.tooltip_text = "Back to %s%s" % [String(gm[1]), (" · " + wait) if wait != "" else ""]
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 8))
		b.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 8))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.set_meta("own_hover", true)
		b.set_meta("id", gid)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var a := CasinoPage.CasinoArt.new(gid, 34.0)
		a.position = Vector2(3, 3)
		b.add_child(a)
		if wait != "":
			var dot := Dot.new()
			dot.position = Vector2(30, 2)
			b.add_child(dot)
		b.pressed.connect(page._on_game.bind(gid))
		_recent_box.add_child(b)


# ---- the parts -----------------------------------------------------------------------

class Room extends Control:
	## The casino floor behind the lobby: patterned carpet, a dark far wall
	## with three warm chandelier glows, and the room's vignette. Drawn once
	## per size (no animation).
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 2.0 or r.size.y < 2.0:
			return
		CasinoDecor.carpet(self, r)
		draw_rect(r, Color(UI.VIGNETTE, 0.45))   # the carpet stays underfoot, not in your face
		# The far wall: dark at the top, fading into the floor.
		var wall := Rect2(r.position, Vector2(r.size.x, r.size.y * 0.42))
		draw_polygon(UI.rect_poly(wall), PackedColorArray([Color(UI.VIGNETTE, 0.92), Color(UI.VIGNETTE, 0.92), Color(UI.VIGNETTE, 0.0), Color(UI.VIGNETTE, 0.0)]))
		for k in 3:
			var x := r.size.x * (0.2 + 0.3 * float(k))
			CasinoDecor.light_pool(self, Vector2(x, r.size.y * 0.02), r.size.x * 0.16, 0.07)
		CasinoDecor.vignette(self, r, 0.7)


class Plaque extends PanelContainer:
	## A small walnut board in a thin brass frame (chips, result, wheel).
	func _init() -> void:
		var sb := StyleBoxEmpty.new()
		for sd in [SIDE_LEFT, SIDE_RIGHT]:
			sb.set_content_margin(sd, 18.0)
		for sd in [SIDE_TOP, SIDE_BOTTOM]:
			sb.set_content_margin(sd, 14.0)
		add_theme_stylebox_override("panel", sb)
		custom_minimum_size.x = PLAQUE_W
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 24.0 or r.size.y < 24.0:
			return
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 3), r.size), 12.0), Color(UI.INK, 0.5))
		draw_colored_polygon(UI.rounded_rect_poly(r, 12.0), UI.WALNUT_DARK.darkened(0.45))
		draw_colored_polygon(UI.rounded_rect_poly(r.grow(-2.0), 10.0), Color(UI.WALNUT_DARK, 0.6), CasinoDecor._uvs(UI.rounded_rect_poly(r.grow(-2.0), 10.0), r.position, r.size), CasinoDecor.radial_texture(0.8))
		CasinoDecor.brass_rect(self, r, 12.0, 2.0)


class Dot extends Control:
	## A small gold dot: something waits in this game (free spins, a climb).
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(8, 8)
		size = custom_minimum_size

	func _draw() -> void:
		draw_circle(Vector2(4, 4), 4.0, UI.INK)
		draw_circle(Vector2(4, 4), 3.0, UI.GOLD)


class FloorLabel extends Control:
	## A group's name on the floor: brass capitals, a fine brass line to the
	## right, and a note at its end (a locked group's price, with a padlock).
	var text := ""
	var note := ""
	var locked := false

	func _init(t: String) -> void:
		text = t.to_upper()
		custom_minimum_size = Vector2(0, HEAD_H)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func set_note(n: String, lock: bool) -> void:
		if n == note and lock == locked:
			return
		note = n
		locked = lock
		tooltip_text = "Opens with High tables in the Rebirth tree" if lock else ("What £100 of bets returns, on average" if n != "" else "")
		mouse_filter = Control.MOUSE_FILTER_PASS if n != "" else Control.MOUSE_FILTER_IGNORE
		queue_redraw()

	func _draw() -> void:
		var f: Font = UI.DISPLAY
		var fs := 17
		var base := size.y * 0.5 + float(fs) * 0.36
		draw_string(f, Vector2(0, base + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.INK, 0.6))
		draw_string(f, Vector2(0, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.BRASS_HI)
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var end := size.x
		if note != "":
			var nf: Font = UI.SEMI
			var nfs := Kit.fs_caption() + 1
			var nw := nf.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
			var inset := 12.0   # over the cards' figures
			nw += inset
			draw_string(nf, Vector2(size.x - nw, size.y * 0.5 + float(nfs) * 0.36), note, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, UI.BRASS_HI if locked else Color(UI.BRASS_HI, 0.7))
			end = size.x - nw - 8.0
			if locked:
				DeskCasino.padlock(self, Vector2(end - 6.0, size.y * 0.5), 6.0, UI.BRASS_HI)
				end -= 18.0
		var y := size.y * 0.5
		if end - tw - 24.0 > 8.0:
			draw_line(Vector2(tw + 12.0, y), Vector2(end - 8.0, y), Color(UI.BRASS, 0.35), 1.0, true)


static func padlock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	## A small padlock centred on c, s about half its height.
	ci.draw_arc(c + Vector2(0, -s * 0.25), s * 0.55, PI, TAU, 12, col, maxf(1.5, s * 0.25), true)
	ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(c + Vector2(-s * 0.85, -s * 0.2), Vector2(s * 1.7, s * 1.25)), maxf(1.0, s * 0.2)), col)
	ci.draw_circle(c + Vector2(0, s * 0.35), maxf(1.0, s * 0.18), UI.INK)


class Sign extends Control:
	## The casino's sign: a dark board in a brass frame, chase bulbs round it
	## (CasinoDecor.Lights, the only part that moves), the red sun and SOL
	## CASINO in neon, and the jackpot as a big gold number on a recessed board.
	var jackpot := ""
	var _lights: CasinoDecor.Lights

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		tooltip_text = "Shared jackpot. Not in Blackjack or Video poker. See Rules."
		resized.connect(_layout)

	func _ready() -> void:
		_lights = CasinoDecor.Lights.new(18.0, 0.0)
		add_child(_lights)
		_layout()

	func set_jackpot(t: String) -> void:
		tooltip_text = "Free chips tonight. No jackpot." if t == "" else "Shared jackpot. Not in Blackjack or Video poker. See Rules."
		if t != jackpot:
			jackpot = t
			queue_redraw()

	func _layout() -> void:
		if _lights != null:
			_lights.position = Vector2(9, 9)
			_lights.size = size - Vector2(18, 18)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 60.0 or r.size.y < 60.0:
			return
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 4), r.size), 14.0), Color(UI.INK, 0.55))
		draw_colored_polygon(UI.rounded_rect_poly(r, 14.0), UI.WALNUT_DARK.darkened(0.55))
		CasinoDecor.brass_rect(self, r, 14.0, 3.0)
		var inner := r.grow(-22.0)
		var h := inner.size.y
		# The title: the Split sun (SunMark, flat, no glow), then SOL CASINO in red neon.
		var f: Font = UI.DISPLAY
		var fs := int(clampf(h * 0.3, 22.0, 64.0))
		var title := "SOL CASINO"
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sun_r := float(fs) * 0.34
		var total := sun_r * SunMark.WIDE + float(fs) * 0.35 + tw
		if total > inner.size.x:
			fs = maxi(8, int(float(fs) * inner.size.x / total))
			tw = f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			sun_r = float(fs) * 0.34
			total = sun_r * SunMark.WIDE + float(fs) * 0.35 + tw
		var x0 := inner.get_center().x - total * 0.5
		var base := inner.position.y + h * 0.36
		SunMark.paint(self, Vector2(x0 + sun_r * SunMark.WIDE * 0.5, base - float(fs) * 0.36), sun_r)
		CasinoDecor.neon_text(self, f, Vector2(x0 + sun_r * SunMark.WIDE + float(fs) * 0.35, base), title, fs, UI.NEON)
		# The jackpot board: black glass set in brass, JACKPOT small, the pot
		# in amber LED dots with a soft inner glow.
		var board := Rect2(Vector2(inner.position.x + inner.size.x * 0.08, inner.position.y + h * 0.5), Vector2(inner.size.x * 0.84, h * 0.5))
		var bpoly := UI.rounded_rect_poly(board, 8.0)
		draw_colored_polygon(bpoly, UI.VIGNETTE)
		draw_colored_polygon(bpoly, Color(UI.BULB_ON, 0.07), CasinoDecor._uvs(bpoly, board.position, board.size), CasinoDecor.radial_texture(1.4))
		CasinoDecor.brass_rect(self, board.grow(2.0), 9.0, 2.0)
		draw_polyline(CasinoGame._top_edge(board.grow(-1.5), 6.5), Color(UI.INK, 0.95), 3.0, true)   # the glass sits in a recess
		var jf := int(clampf(board.size.y * 0.62, 18.0, 64.0))
		var cap := "JACKPOT" if jackpot != "" else "CASINO NIGHT"   # no pot on the house's chips: never an empty board
		var cf := maxi(12, int(float(jf) * 0.34))
		var cw := f.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cf).x
		var jw := f.get_string_size(jackpot, HORIZONTAL_ALIGNMENT_LEFT, -1, jf).x
		var gap := float(jf) * 0.4 if jackpot != "" else 0.0
		var row_w := cw + gap + jw
		if row_w > board.size.x - 24.0:
			# A squeezed board (a pane closing) could give 0 or less: font size 0 errors.
			jf = maxi(8, int(float(jf) * (board.size.x - 24.0 - cw - gap) / maxf(1.0, jw)))
			jw = f.get_string_size(jackpot, HORIZONTAL_ALIGNMENT_LEFT, -1, jf).x
			row_w = cw + gap + jw
		var bx := board.get_center().x - row_w * 0.5
		var by := board.get_center().y + float(jf) * 0.36
		draw_string(f, Vector2(bx, by), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cf, Color(UI.BRASS_HI, 0.85))
		# The pot: an amber glow, the digits, then a fine dark grid over them
		# so they read as lit LED dots.
		var jx := bx + cw + gap
		for g in [[16, 0.08], [8, 0.2]]:
			draw_string_outline(f, Vector2(jx, by), jackpot, HORIZONTAL_ALIGNMENT_LEFT, -1, jf, int(g[0]), Color(UI.BULB_ON, float(g[1])))
		draw_string(f, Vector2(jx, by), jackpot, HORIZONTAL_ALIGNMENT_LEFT, -1, jf, UI.BULB_ON.lerp(UI.BRASS_GLINT, 0.35))
		var dot := clampf(float(jf) / 12.0, 3.0, 5.0)
		var top := by - f.get_ascent(jf) - 2.0
		var grid := Rect2(Vector2(jx - 2.0, top), Vector2(jw + 4.0, by + 2.0 - top))
		var gx := grid.position.x
		while gx < grid.end.x:
			draw_line(Vector2(gx, grid.position.y), Vector2(gx, grid.end.y), Color(UI.VIGNETTE, 0.42), 1.0)
			gx += dot
		var gy := grid.position.y
		while gy < grid.end.y:
			draw_line(Vector2(grid.position.x, gy), Vector2(grid.end.x, gy), Color(UI.VIGNETTE, 0.42), 1.0)
			gy += dot
		# The glass: a faint sheen across the top half.
		var sheen := Rect2(board.position + Vector2(6, 3), Vector2(board.size.x - 12.0, board.size.y * 0.38))
		draw_polygon(UI.rect_poly(sheen), PackedColorArray([Color(UI.TEXT, 0.06), Color(UI.TEXT, 0.06), Color(UI.TEXT, 0.0), Color(UI.TEXT, 0.0)]))


class Card extends Button:
	## One game on the floor, drawn as the thing itself under its downlight:
	##   slot      a cabinet: neon topper with chase bulbs, reels under glass
	##   quick     a bar-top cabinet on a walnut bar (Crash, Plinko)
	##   roulette  a kidney table: the wheel in the round end, the number grid
	##   sicbo     a square table: the dice under their dome, the bet boxes
	##   blackjack a half-moon table: leather armrest, chip rack, spots, cards
	##   poker     a video poker cabinet: lit pay glass, five cards on a CRT
	##   races     a tote board: six lit lanes, the cars in them
	##   tower     a lit pillar of boxes, the climbed ones gold
	## Its name on a strip at the foot. Under the mouse (or with
	## keyboard focus) it lifts a few pixels, its light warms and its key shows.
	const LIFT := 5.0
	var gid := ""
	var kind := "table"
	var key_t := ""
	var title_t := ""
	var locked := false
	var waiting := ""
	var hover := 0.0   # (desktop_test reads it)
	var _kb := false   # focus came from the keyboard (draw the ring)
	var _art: CasinoPage.CasinoArt
	var _lights: CasinoDecor.Lights
	var _a := Rect2()      # the art's area (above the name strip)
	var _top := Rect2()    # a cabinet's topper (bulbs)
	var _scr := Rect2()    # a cabinet's screen; a table's outline box

	func _init(gm: Array, key := "") -> void:
		gid = String(gm[0])
		match gid:
			"forge", "classic", "neon", "vault":
				kind = "slot"
			"crash", "plinko":
				kind = "quick"
			_:
				kind = gid
		key_t = key
		title_t = String(gm[1])
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		set_meta("own_hover", true)
		set_meta("id", gid)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = _tip()
		custom_minimum_size = Vector2(120, 176)
		mouse_entered.connect(_hover_to.bind(1.0))
		mouse_exited.connect(func():
			if not (has_focus() and _kb):
				_hover_to(0.0))
		focus_entered.connect(func():
			_kb = not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			if _kb:
				_hover_to(1.0))
		focus_exited.connect(func():
			_kb = false
			if not get_global_rect().has_point(get_global_mouse_position()):
				_hover_to(0.0))
		resized.connect(_layout)

	func _ready() -> void:
		if kind == "slot":
			_lights = CasinoDecor.Lights.new(13.0, 0.0, UI.BULB_ON)
			add_child(_lights)
		elif kind in ["quick", "roulette", "sicbo"]:
			_art = CasinoPage.CasinoArt.new(gid)
			_art.bare = true
			add_child(_art)
		_layout()

	func _tip() -> String:
		if locked:
			return "%s · opens with High tables in the Rebirth tree" % title_t
		var t := title_t
		if CasinoPage.NO_JACKPOT.has(gid):
			t += " · no jackpot"
		else:
			t += " · jackpot on bets of %s+" % Game.money_short(Game.jackpot_min_bet())
		if waiting != "":
			t += " · " + waiting
		if key_t != "":
			t += " · key " + key_t
		return t

	func set_state(lock: bool, wait: String) -> void:
		if lock == locked and wait == waiting:
			return
		locked = lock
		waiting = wait
		tooltip_text = _tip()
		var dim := Color(0.62, 0.62, 0.62) if locked else Color.WHITE
		self_modulate = dim
		if _art != null:
			_art.modulate = dim
		if _lights != null:
			_lights.modulate = dim
		queue_redraw()

	func _hover_to(v: float) -> void:
		if Motion.reduced():
			_set_hover(v)
			return   # reduced-checked
		var t := Motion.tween(self, "hover")
		t.tween_method(_set_hover, hover, v, Motion.d(0.18)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	func _set_hover(v: float) -> void:
		hover = v
		_layout()

	func _strip_h() -> float:
		return clampf(size.y * 0.17, 36.0, 52.0)

	func _layout() -> void:
		## Where each part sits for this size (and the lift under the mouse).
		var s := size
		if s.x < 20.0 or s.y < 20.0:
			return
		var lift := -LIFT * hover
		_a = Rect2(Vector2(0, lift), Vector2(s.x, s.y - _strip_h() - 4.0))
		var a := _a
		match kind:
			"slot":
				var cw := minf(s.x * 0.84, a.size.y * 0.7)
				var cab := Rect2(Vector2((s.x - cw) * 0.5, a.position.y + 6.0), Vector2(cw, a.size.y - 8.0))
				_top = Rect2(cab.position + Vector2(cw * 0.05, cab.size.y * 0.035), Vector2(cw * 0.9, cab.size.y * 0.2))
				_scr = Rect2(Vector2(cab.position.x + cw * 0.1, cab.position.y + cab.size.y * 0.29), Vector2(cw * 0.8, cab.size.y * 0.33))
				if _lights != null:
					_lights.position = _top.position
					_lights.size = _top.size
			"quick":
				# The bar along the foot; the cabinet stands on it.
				var bar_y := a.end.y - a.size.y * 0.2
				var cw := minf(s.x * 0.62, a.size.y * 0.78)
				var ch := bar_y - a.position.y - a.size.y * 0.04
				var cab := Rect2(Vector2((s.x - cw) * 0.5, bar_y - ch), Vector2(cw, ch))
				_top = Rect2(cab.position + Vector2(cw * 0.1, ch * 0.05), Vector2(cw * 0.8, ch * 0.16))
				_scr = Rect2(Vector2(cab.position.x + cw * 0.1, cab.position.y + ch * 0.27), Vector2(cw * 0.8, ch * 0.52))
				if _art != null:
					var side := minf(_scr.size.x, _scr.size.y) - 6.0
					_art.position = _scr.get_center() - Vector2(side, side) * 0.5
					_art.size = Vector2(side, side)
			"roulette":
				var tw := minf(s.x * 0.96, a.size.y * 2.0)
				var th := minf(a.size.y * 0.86, tw * 0.6)
				_scr = Rect2(Vector2((s.x - tw) * 0.5, a.position.y + (a.size.y - th) * 0.5), Vector2(tw, th))
				if _art != null:
					var k := _kidney_dims()
					var side := minf(k.y * 2.0 * 0.86, k.x * 0.72)
					_art.position = Vector2(_scr.get_center().x - k.x * 0.58, _scr.get_center().y - k.y * 0.04) - Vector2(side, side) * 0.5
					_art.size = Vector2(side, side)
			"sicbo":
				var tw := minf(s.x * 0.9, a.size.y * 1.2)
				var th := minf(a.size.y * 0.92, tw * 0.92)
				_scr = Rect2(Vector2((s.x - tw) * 0.5, a.position.y + (a.size.y - th) * 0.5), Vector2(tw, th))
				if _art != null:
					var rail := clampf(th * 0.07, 6.0, 12.0)
					var felt := _scr.grow(-rail)
					var side := minf(felt.size.y * 0.6, felt.size.x * 0.38)
					_art.position = Vector2(felt.get_center().x - side * 0.5, felt.position.y + felt.size.y * 0.02)
					_art.size = Vector2(side, side)
			"blackjack":
				var tw := minf(s.x * 0.96, a.size.y * 1.9)
				var th := minf(a.size.y * 0.86, tw * 0.56)
				_scr = Rect2(Vector2((s.x - tw) * 0.5, a.position.y + (a.size.y - th) * 0.5), Vector2(tw, th))
			"poker":
				var cw := minf(s.x * 0.7, a.size.y * 0.66)
				_scr = Rect2(Vector2((s.x - cw) * 0.5, a.position.y + 6.0), Vector2(cw, a.size.y - 8.0))
			"races":
				var bw := minf(s.x * 0.9, a.size.y * 1.45)
				var bh := minf(a.size.y * 0.74, bw * 0.7)
				var y0 := maxf(a.position.y + 4.0, a.end.y - 2.0 - bh * 1.35)   # short legs under it
				_scr = Rect2(Vector2((s.x - bw) * 0.5, y0), Vector2(bw, bh))
			"tower":
				var pw := minf(s.x * 0.44, a.size.y * 0.5)
				_scr = Rect2(Vector2((s.x - pw) * 0.5, a.position.y + 8.0), Vector2(pw, a.size.y - 12.0))
		queue_redraw()

	func _draw() -> void:
		var s := size
		if s.x < 40.0 or s.y < 60.0 or _a.size.y < 20.0:
			return
		match kind:
			"slot":
				_draw_cabinet()
			"quick":
				_draw_bartop()
			"roulette":
				_draw_roulette()
			"sicbo":
				_draw_sicbo()
			"blackjack":
				_draw_blackjack()
			"poker":
				_draw_poker()
			"races":
				_draw_tote()
			"tower":
				_draw_pillar()
		if locked:
			var c := _a.get_center()
			draw_circle(c, 18.0, Color(UI.INK, 0.8))
			DeskCasino.padlock(self, c, 8.0, UI.BRASS_HI)
		if waiting != "":
			_tag(waiting)
		_strip()
		if key_t != "":
			_key_cap()   # always shown, brighter under the mouse
		if has_focus() and _kb:
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(Rect2(Vector2(1, 1 - LIFT * hover), size - Vector2(2, 2 - LIFT * hover)), 10.0)), Color(UI.BRASS_HI, 0.85), 2.0, true)

	func _key_cap() -> void:
		## The key that opens this game, as a small key at the right end of
		## the name strip (off the art, so it never covers a board).
		var f: Font = UI.SEMI
		var fs := 13
		var w := maxf(22.0, f.get_string_size(key_t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0)
		var sh := _strip_h()
		var r := Rect2(Vector2(size.x - w - 10.0, size.y - sh * 0.5 - 11.0), Vector2(w, 22.0))
		var al := 0.6 + 0.4 * clampf(hover * 1.4, 0.0, 1.0)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 2), r.size), 5.0), Color(UI.INK, 0.7 * al))
		draw_colored_polygon(UI.rounded_rect_poly(r, 5.0), Color(UI.WALNUT_DARK.darkened(0.3), 0.95 * al))
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r, 5.0)), Color(UI.BRASS_HI, 0.7 * al), 1.0, true)
		draw_string(f, Vector2(r.position.x, r.get_center().y + float(fs) * 0.36), key_t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(UI.BRASS_GLINT, al))

	func _pool(c: Vector2, r: float) -> void:
		CasinoDecor.light_pool(self, c, r, (0.07 if locked else 0.11) + 0.08 * hover)

	func _floor_shadow(c: Vector2, w: float) -> void:
		var rr := Rect2(c - Vector2(w * 0.5, w * 0.07), Vector2(w, w * 0.14))
		draw_texture_rect(CasinoDecor.radial_texture(0.8), rr, false, Color(UI.INK, 0.7))

	func _strip() -> void:
		## The name on a dark strip at the foot.
		var sh := _strip_h()
		var r := Rect2(Vector2(0, size.y - sh), Vector2(size.x, sh))
		draw_colored_polygon(UI.rounded_rect_poly(r, 8.0), Color(UI.INK, 0.62 + 0.1 * hover))
		draw_line(Vector2(r.position.x + 8.0, r.position.y + 0.5), Vector2(r.end.x - 8.0, r.position.y + 0.5), Color(UI.BRASS_HI, 0.2 + 0.35 * hover), 1.0, true)
		var fs := int(clampf(size.x * 0.075, 13.0, 17.0))
		var room := maxf(10.0, r.size.x - 24.0 - (34.0 if key_t != "" else 0.0))   # (the key sits at the right end)
		var name := title_t
		var nfs := fs
		while nfs > 12 and UI.SEMI.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > room:
			nfs -= 1
		if UI.SEMI.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > room:
			name = String(CasinoPage.SHORT_NAMES.get(gid, name))
		var base := r.get_center().y + float(fs) * 0.36
		var nc: Color = UI.sub() if locked else UI.TEXT.lerp(UI.BRASS_GLINT, 0.4 * hover)
		draw_string(UI.SEMI, Vector2(r.position.x + 12.0, base), name, HORIZONTAL_ALIGNMENT_LEFT, room, nfs, nc)

	func _tag(t: String) -> void:
		## A small gold tag top right: free spins or a climb waiting.
		var f: Font = UI.SEMI
		var fs := Kit.fs_caption()
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var h := float(fs) + 10.0
		var r := Rect2(Vector2(size.x - tw - 22.0, _a.end.y - h - 2.0), Vector2(tw + 16.0, h))
		draw_colored_polygon(UI.rounded_rect_poly(r, r.size.y * 0.5), UI.GOLD)
		draw_string(f, Vector2(r.position.x + 8.0, r.get_center().y + float(fs) * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.INK)

	# -- shared pieces ------------------------------------------------------------------

	static func _offset(poly: PackedVector2Array, d: float) -> PackedVector2Array:
		var res := Geometry2D.offset_polygon(poly, d, Geometry2D.JOIN_ROUND)
		return res[0] if res.size() > 0 else PackedVector2Array()

	static func _shift(poly: PackedVector2Array, by: Vector2) -> PackedVector2Array:
		var out := PackedVector2Array()
		for q in poly:
			out.append(q + by)
		return out

	func _rail(outer: PackedVector2Array, width: float, leather := false) -> PackedVector2Array:
		## A rail round any table outline (walnut, or a padded leather
		## armrest with a stitch line); returns the felt's outline inside it.
		draw_colored_polygon(_shift(outer, Vector2(0, 4)), Color(UI.INK, 0.55))
		draw_colored_polygon(outer, UI.LEATHER.darkened(0.35) if leather else UI.WALNUT_DARK)
		var n := clampi(int(width), 3, 12)
		for i in n:
			var g := (float(i) + 0.5) * width / float(n)
			var ring := _offset(outer, -g)
			if ring.size() < 3:
				break
			var prof := sin(PI * pow((float(i) + 0.5) / float(n), 0.85))
			var col: Color
			if leather:
				col = UI.LEATHER.darkened(0.35).lerp(UI.LEATHER.lerp(UI.STITCH, 0.45), prof)
			else:
				var t := 0.5 + 0.5 * sin(float(i) * 1.7)
				col = UI.WALNUT_DARK.lerp(UI.WALNUT, minf(1.0, prof * 1.25)).lerp(UI.WALNUT_GRAIN, t * 0.5 * prof)
			draw_polyline(CasinoDecor.closed(ring), col, width / float(n) + 0.8, true)
		if leather:
			var mid := _offset(outer, -width * 0.5)
			if mid.size() > 2:
				CasinoDecor._dashes(self, CasinoDecor.closed(mid), 4.0, 3.0, Color(UI.STITCH.lightened(0.15), 0.9), 1.0)
		var inner := _offset(outer, -width)
		if inner.size() > 2:
			draw_polyline(CasinoDecor.closed(_offset(outer, -width + 0.5)), Color(UI.BRASS_LO, 0.9), 1.4, true)   # the brass inlay
		return inner

	func _felt(poly: PackedVector2Array) -> void:
		## Felt over any outline: dark edge, the lamp lifting the middle.
		if poly.size() < 3:
			return
		var bb := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			bb = bb.expand(q)
		draw_colored_polygon(poly, UI.FELT_EDGE)
		var uv := CasinoDecor._uvs(poly, bb.position, bb.size)
		draw_colored_polygon(poly, UI.FELT_MID, uv, CasinoDecor.radial_texture(0.6))
		draw_colored_polygon(poly, Color(UI.FELT_LAMP, 0.55), uv, CasinoDecor.radial_texture(1.6))
		var lip := _offset(poly, -1.5)
		if lip.size() > 2:
			draw_polyline(CasinoDecor.closed(lip), Color(UI.INK, 0.4), 2.0, true)

	func _mini_card(c: Vector2, h: float, rot: float, rank: String, red: bool, up := true) -> void:
		## A small playing card centred on c: the rank as a corner index, or
		## the red back.
		var w := h * 0.7
		draw_set_transform(c, rot)
		var r := Rect2(Vector2(-w, -h) * 0.5, Vector2(w, h))
		var rad := maxf(1.5, w * 0.12)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(1, 1.5), r.size), rad), Color(UI.INK, 0.5))
		if up:
			draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.IVORY)
			var col: Color = UI.ROUL_RED if red else UI.ROUL_BLACK
			var fs := int(maxf(7.0, h * 0.42))
			draw_string(UI.SEMI, r.position + Vector2(w * 0.1, float(fs) * 0.9), rank, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			draw_circle(r.position + Vector2(w * 0.64, h * 0.68), w * 0.16, col)
		else:
			draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.ROUL_RED.darkened(0.25))
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r.grow(-maxf(1.5, w * 0.12)), maxf(1.0, rad * 0.6))), Color(UI.IVORY, 0.6), 1.0, true)
		draw_set_transform(Vector2.ZERO, 0.0)

	func _neon_name(top: Rect2, name: String, neon: Color) -> void:
		## A machine's name in neon on its dark topper (never under 11 px).
		draw_colored_polygon(UI.rounded_rect_poly(top, 5.0), UI.INK)
		var tf := int(clampf(top.size.y * 0.5, 11.0, 30.0))
		var tws := UI.DISPLAY.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, tf).x
		if tws > top.size.x - 10.0:
			tf = maxi(11, int(float(tf) * (top.size.x - 10.0) / tws))
		CasinoDecor.neon_text(self, UI.DISPLAY, Vector2(top.position.x, top.get_center().y + float(tf) * 0.36), name, tf, neon, 0.45 if locked else 1.0, top.size.x)

	# -- a slot cabinet --------------------------------------------------------------

	func _draw_cabinet() -> void:
		var a := _a
		var cw := minf(size.x * 0.84, a.size.y * 0.7)
		var cab := Rect2(Vector2((size.x - cw) * 0.5, a.position.y + 6.0), Vector2(cw, a.size.y - 8.0))
		var neon: Color = {"forge": UI.NEON, "classic": UI.NEON, "neon": UI.NEON_TEAL, "vault": UI.BRASS_HI}.get(gid, UI.NEON)
		_floor_shadow(Vector2(cab.get_center().x, cab.end.y), cw * 1.5)
		_pool(Vector2(cab.get_center().x, cab.position.y + cab.size.y * 0.45), cw * 1.0)
		# A neon wash on the floor in front, the cabinet's own glow.
		CasinoDecor.light_pool(self, Vector2(cab.get_center().x, cab.end.y - 4.0), cw * 0.7, (0.05 if locked else 0.09) + 0.05 * hover)
		# The body: lacquer (walnut, teal or gunmetal), darker at the sides, a brass frame.
		var body := CasinoPage.CasinoArt.body_col(gid).darkened(0.3)
		draw_colored_polygon(UI.rounded_rect_poly(cab, 9.0), body)
		var side_w := cw * 0.08
		draw_rect(Rect2(cab.position + Vector2(2, 9), Vector2(side_w, cab.size.y - 18.0)), Color(UI.INK, 0.35))
		draw_rect(Rect2(Vector2(cab.end.x - side_w - 2.0, cab.position.y + 9.0), Vector2(side_w, cab.size.y - 18.0)), Color(UI.INK, 0.35))
		CasinoDecor.brass_rect(self, cab, 9.0, 2.0)
		# The topper: a dark glass box, the machine's name in neon (bulbs: Lights).
		_neon_name(_top, String(TOP_NAMES.get(gid, title_t.to_upper())), neon)
		# The screen: a brass bezel, reels as lit drums, glass over them.
		var scr := _scr
		draw_colored_polygon(UI.rounded_rect_poly(scr.grow(4.0), 7.0), Color(UI.INK, 0.9))
		CasinoDecor.brass_rect(self, scr.grow(4.0), 7.0, 2.0)
		if gid == "forge":
			_forge_reels(scr)
		else:
			_reels(scr)
		# Glass: a soft diagonal sheen.
		var sp := PackedVector2Array([scr.position + Vector2(scr.size.x * 0.06, 0), scr.position + Vector2(scr.size.x * 0.34, 0),
			scr.position + Vector2(scr.size.x * 0.12, scr.size.y), scr.position + Vector2(-scr.size.x * 0.0, scr.size.y)])
		draw_colored_polygon(sp, Color(UI.TEXT, 0.06))
		# Payline lamps either side.
		for sx in [scr.position.x - 9.0, scr.end.x + 9.0]:
			draw_circle(Vector2(sx, scr.get_center().y), 3.6, Color(UI.BULB_ON, 0.25))
			draw_circle(Vector2(sx, scr.get_center().y), 2.2, UI.BULB_ON if not locked else UI.BULB_OFF)
		# The button deck: a walnut ledge with three lit buttons.
		var deck := Rect2(Vector2(cab.position.x + cw * 0.06, scr.end.y + cab.size.y * 0.06), Vector2(cw * 0.88, cab.size.y * 0.075))
		draw_colored_polygon(PackedVector2Array([deck.position + Vector2(cw * 0.04, 0), Vector2(deck.end.x - cw * 0.04, deck.position.y), deck.end, Vector2(deck.position.x, deck.end.y)]), UI.WALNUT)
		draw_line(deck.position + Vector2(cw * 0.04, 0.5), Vector2(deck.end.x - cw * 0.04, deck.position.y + 0.5), Color(UI.BRASS_GLINT, 0.35), 1.0, true)
		var br := clampf(deck.size.y * 0.24, 2.0, 5.0)
		for i in 3:
			var bc := Vector2(deck.position.x + deck.size.x * (0.25 + 0.25 * float(i)), deck.get_center().y + 1.0)
			var col: Color = UI.BULB_ON if i == 2 else UI.IVORY
			draw_circle(bc, br + 1.0, Color(UI.INK, 0.6))
			draw_circle(bc, br, col if not locked else col.darkened(0.5))
		# The belly: dark glass with the machine's neon tube as a sweep.
		var belly := Rect2(Vector2(cab.position.x + cw * 0.12, deck.end.y + cab.size.y * 0.05), Vector2(cw * 0.76, cab.end.y - deck.end.y - cab.size.y * 0.12))
		if belly.size.y > 12.0:
			draw_colored_polygon(UI.rounded_rect_poly(belly, 5.0), Color(UI.INK, 0.8))
			var y := belly.get_center().y
			var pts := PackedVector2Array()
			for i in 9:
				var u := float(i) / 8.0
				pts.append(Vector2(belly.position.x + belly.size.x * (0.12 + 0.76 * u), y + sin(u * TAU) * belly.size.y * 0.16))
			CasinoDecor.neon_line(self, pts, neon, 1.6, 0.35 if locked else 0.8)
		# The plinth.
		draw_rect(Rect2(Vector2(cab.position.x + 4.0, cab.end.y - 6.0), Vector2(cw - 8.0, 6.0)), Color(UI.INK, 0.7))

	func _reels(scr: Rect2) -> void:
		var syms: Array = {"classic": ["seven", "sun", "seven"], "neon": ["wild", "bell", "wild"], "vault": ["crown", "bar", "crown"]}.get(gid, ["seven", "seven", "seven"])
		var rw := scr.size.x / 3.0
		for i in 3:
			var col := Rect2(Vector2(scr.position.x + rw * float(i) + 1.5, scr.position.y), Vector2(rw - 3.0, scr.size.y))
			# The drum: ivory in the middle, falling into shadow top and bottom.
			draw_rect(col, UI.IVORY.darkened(0.06))
			var band := col.size.y * 0.28
			draw_polygon(UI.rect_poly(Rect2(col.position, Vector2(col.size.x, band))), PackedColorArray([Color(UI.INK, 0.85), Color(UI.INK, 0.85), Color(UI.INK, 0.0), Color(UI.INK, 0.0)]))
			draw_polygon(UI.rect_poly(Rect2(Vector2(col.position.x, col.end.y - band), Vector2(col.size.x, band))), PackedColorArray([Color(UI.INK, 0.0), Color(UI.INK, 0.0), Color(UI.INK, 0.85), Color(UI.INK, 0.85)]))
			var u := minf(col.size.x, col.size.y * 0.5) * 0.92
			SlotsPage.SlotMachine.draw_symbol(self, String(syms[i]), Rect2(col.get_center() - Vector2(u, u) * 0.5, Vector2(u, u)), 0.45 if locked else 1.0)
		# The payline across the middle.
		draw_line(Vector2(scr.position.x, scr.get_center().y), Vector2(scr.end.x, scr.get_center().y), Color(UI.NEON, 0.35), 1.0, true)

	func _forge_reels(scr: Rect2) -> void:
		## The forge: gems in a 4 x 3 grid over a low molten glow.
		draw_rect(scr, UI.INK)
		for k in 6:
			var bh := scr.size.y * 0.06 * float(k + 1)
			draw_rect(Rect2(Vector2(scr.position.x, scr.end.y - bh), Vector2(scr.size.x, bh)), Color(UI.RED, 0.03))
		var rows := 3
		var cols := 4
		var cell := minf(scr.size.x / float(cols), scr.size.y / float(rows))
		var x0 := scr.get_center().x - cell * float(cols) * 0.5
		var y0 := scr.get_center().y - cell * float(rows) * 0.5
		var seq := [6, 8, 0, 10, 3, 9, 1, 2, 4, 0, 3, 8]
		for r in rows:
			for c in cols:
				var gc := Vector2(x0 + cell * (float(c) + 0.5), y0 + cell * (float(r) + 0.5))
				ForgePage.ForgeGrid.draw_symbol(self, seq[(r * cols + c) % seq.size()], 5, gc, cell * 1.05, 0.45 if locked else 1.0, 1.0)

	# -- a bar-top cabinet (Crash, Plinko) ----------------------------------------------

	func _draw_bartop() -> void:
		## A small machine standing on a walnut bar: the bar's top and brass
		## foot rail across the floor, the cabinet's sloped screen in a brass
		## bezel, its name in a short neon strip, two buttons on the ledge.
		var a := _a
		var bar_y := a.end.y - a.size.y * 0.2
		var cx := size.x * 0.5
		_floor_shadow(Vector2(cx, a.end.y), size.x * 0.95)
		_pool(Vector2(cx, a.position.y + a.size.y * 0.45), size.x * 0.6)
		# The bar: a lit walnut top, a dark front, the brass foot rail.
		var top := Rect2(Vector2(2, bar_y), Vector2(size.x - 4.0, a.size.y * 0.07))
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(top.position + Vector2(0, 3), top.size), 3.0), Color(UI.INK, 0.6))
		draw_colored_polygon(UI.rounded_rect_poly(top, 3.0), UI.WALNUT)
		draw_line(top.position + Vector2(3, 0.5), Vector2(top.end.x - 3.0, top.position.y + 0.5), Color(UI.BRASS_GLINT, 0.4), 1.0, true)
		for k in 3:
			var gy := top.position.y + top.size.y * (0.3 + 0.22 * float(k))
			draw_line(Vector2(top.position.x + 6.0 + 20.0 * float(k), gy), Vector2(top.end.x - 10.0 - 14.0 * float(k), gy), Color(UI.WALNUT_GRAIN, 0.35), 1.0, true)
		var front := Rect2(Vector2(6, top.end.y), Vector2(size.x - 12.0, a.end.y - top.end.y - 2.0))
		draw_rect(front, UI.WALNUT_DARK.darkened(0.25))
		draw_line(Vector2(front.position.x, front.position.y + 1.0), Vector2(front.end.x, front.position.y + 1.0), Color(UI.INK, 0.8), 2.0)
		var rail_y := front.position.y + front.size.y * 0.62
		draw_line(Vector2(front.position.x + 4.0, rail_y), Vector2(front.end.x - 4.0, rail_y), UI.BRASS, 2.5, true)
		draw_line(Vector2(front.position.x + 4.0, rail_y - 1.0), Vector2(front.end.x - 4.0, rail_y - 1.0), Color(UI.BRASS_GLINT, 0.6), 1.0, true)
		# The cabinet: dark lacquer narrowing to the top, a brass edge.
		var cw := minf(size.x * 0.62, a.size.y * 0.78)
		var ch := bar_y - a.position.y - a.size.y * 0.04
		var cab := Rect2(Vector2(cx - cw * 0.5, bar_y - ch), Vector2(cw, ch))
		var inset := cw * 0.06
		var body := PackedVector2Array([cab.position + Vector2(inset, 0), Vector2(cab.end.x - inset, cab.position.y), Vector2(cab.end.x, cab.end.y), Vector2(cab.position.x, cab.end.y)])
		draw_colored_polygon(_shift(body, Vector2(0, 3)), Color(UI.INK, 0.5))
		draw_colored_polygon(body, UI.WALNUT_DARK.darkened(0.45))
		draw_polyline(CasinoDecor.closed(body), UI.BRASS_LO, 1.5, true)
		draw_line(body[0] + Vector2(2, 1), body[1] + Vector2(-2, 1), Color(UI.BRASS_GLINT, 0.4), 1.0, true)
		_neon_name(_top, title_t.to_upper(), UI.NEON)
		# The screen: brass bezel, dark glass (the game's picture is the art on it).
		var scr := _scr
		draw_colored_polygon(UI.rounded_rect_poly(scr.grow(3.0), 6.0), Color(UI.INK, 0.9))
		CasinoDecor.brass_rect(self, scr.grow(3.0), 6.0, 2.0)
		draw_colored_polygon(UI.rounded_rect_poly(scr, 4.0), UI.INK)
		draw_colored_polygon(UI.rounded_rect_poly(scr, 4.0), Color(UI.FELT_LAMP, 0.3), CasinoDecor._uvs(UI.rounded_rect_poly(scr, 4.0), scr.position, scr.size), CasinoDecor.radial_texture(1.2))
		var sp := PackedVector2Array([scr.position + Vector2(scr.size.x * 0.58, 0), scr.position + Vector2(scr.size.x * 0.82, 0),
			scr.position + Vector2(scr.size.x * 0.52, scr.size.y), scr.position + Vector2(scr.size.x * 0.28, scr.size.y)])
		draw_colored_polygon(sp, Color(UI.TEXT, 0.035))
		# The ledge with two buttons.
		var ly := scr.end.y + (bar_y - scr.end.y) * 0.5
		var br := clampf(cw * 0.045, 2.5, 6.0)
		for i in 2:
			var bc := Vector2(cx + (float(i) - 0.5) * cw * 0.34, ly)
			draw_circle(bc, br + 1.0, Color(UI.INK, 0.6))
			draw_circle(bc, br, UI.BULB_ON if i == 1 else UI.IVORY)

	# -- roulette: a kidney table ---------------------------------------------------------

	func _kidney_dims() -> Vector2:
		## Half the kidney's width and its half-height before the taper.
		return Vector2(_scr.size.x * 0.5, _scr.size.y * 0.5 / 1.1)

	func _kidney() -> PackedVector2Array:
		## A roulette table's outline: a rounded oblong, taller at the wheel
		## end (left), with the players' side drawn in.
		var k := _kidney_dims()
		var c := _scr.get_center()
		var pts := PackedVector2Array()
		var n := 72
		for i in n:
			var t := TAU * float(i) / float(n)
			var ct := cos(t)
			var st := sin(t)
			var x := signf(ct) * pow(absf(ct), 0.55)
			var y := signf(st) * pow(absf(st), 0.6)
			var py := y * k.y * (1.0 - 0.1 * x)
			if st > 0.0:
				py -= k.y * 0.22 * exp(-pow((x - 0.28) / 0.42, 2.0)) * st
			pts.append(c + Vector2(x * k.x, py))
		return pts

	func _draw_roulette() -> void:
		var tr := _scr
		var k := _kidney_dims()
		var c := tr.get_center()
		_floor_shadow(Vector2(c.x, tr.end.y), tr.size.x * 1.0)
		_pool(c, tr.size.x * 0.6)
		var felt := _rail(_kidney(), clampf(tr.size.y * 0.08, 5.0, 12.0))
		_felt(felt)
		# The wheel's well (the art sits on it): a dark ring under the bowl.
		var wc := Vector2(c.x - k.x * 0.58, c.y - k.y * 0.04)
		var wr := minf(k.y * 0.86, k.x * 0.36)
		draw_circle(wc + Vector2(0, 2), wr * 1.04, Color(UI.INK, 0.45))
		# The number grid: zero in green, then three rows of twelve in red and
		# black, ruled in the felt's printed cream.
		var g := Rect2(Vector2(c.x - k.x * 0.12, c.y - k.y * 0.5), Vector2(k.x * 0.9, k.y * 0.8))
		var zw := g.size.x * 0.07
		var cwid := (g.size.x - zw) / 12.0
		var ch := g.size.y / 3.0
		var reds := [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]
		draw_colored_polygon(PackedVector2Array([g.position + Vector2(zw, 0), g.position + Vector2(zw, g.size.y), g.position + Vector2(0, g.size.y * 0.5)]), Color(UI.ROUL_GREEN, 0.85))
		for col in 12:
			for row in 3:
				var nb := 3 * (col + 1) - row
				var cell := Rect2(Vector2(g.position.x + zw + cwid * float(col), g.position.y + ch * float(row)), Vector2(cwid, ch))
				draw_rect(cell.grow(-0.5), Color(UI.ROUL_RED if reds.has(nb) else UI.ROUL_BLACK, 0.8))
		draw_rect(Rect2(g.position + Vector2(zw, 0), g.size - Vector2(zw, 0)), UI.FELT_INK, false, 1.0)
		for col in range(1, 12):
			var x := g.position.x + zw + cwid * float(col)
			draw_line(Vector2(x, g.position.y), Vector2(x, g.end.y), Color(UI.FELT_INK, 0.5), 1.0)
		for row in range(1, 3):
			var y := g.position.y + ch * float(row)
			draw_line(Vector2(g.position.x + zw, y), Vector2(g.end.x, y), Color(UI.FELT_INK, 0.5), 1.0)
		# The dozens under the grid, a printed band.
		var dz := Rect2(Vector2(g.position.x + zw, g.end.y + 2.0), Vector2(g.size.x - zw, ch * 0.8))
		draw_rect(dz, Color(UI.FELT_INK, 0.6), false, 1.0)
		for d in range(1, 3):
			var x := dz.position.x + dz.size.x * float(d) / 3.0
			draw_line(Vector2(x, dz.position.y), Vector2(x, dz.end.y), Color(UI.FELT_INK, 0.5), 1.0)
		# Two bets down.
		var cr := clampf(ch * 0.55, 3.0, 8.0)
		CasinoGame.draw_chip_stack(self, Vector2(g.position.x + zw + cwid * 6.5, g.position.y + ch * 1.0), cr, 1, "", 2)
		CasinoGame.draw_chip_stack(self, Vector2(g.position.x + zw + cwid * 9.0, g.position.y + ch * 2.5), cr, 3, "", 1)

	# -- Sic Bo: a square table -------------------------------------------------------------

	func _draw_sicbo() -> void:
		var tr := _scr
		var c := tr.get_center()
		_floor_shadow(Vector2(c.x, tr.end.y + 2.0), tr.size.x * 1.08)
		_pool(c, tr.size.x * 0.62)
		var rail := clampf(tr.size.y * 0.07, 6.0, 12.0)
		var felt := CasinoGame.draw_table(self, tr, minf(tr.size.y, tr.size.x) * 0.16, rail)
		var f: Font = UI.SEMI
		# Small and Big boxes either side of the dome.
		var bw := felt.size.x * 0.28
		var bh := felt.size.y * 0.3
		var fs := int(clampf(bh * 0.3, 7.0, 14.0))
		while fs > 7 and f.get_string_size("SMALL", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > bw - 6.0:
			fs -= 1
		for e in [[0.04, "SMALL"], [0.68, "BIG"]]:
			var r := Rect2(Vector2(felt.position.x + felt.size.x * float(e[0]), felt.position.y + felt.size.y * 0.12), Vector2(bw, bh))
			draw_rect(r, Color(UI.FELT_INK, 0.9), false, 1.0)
			if fs >= 8 and f.get_string_size("SMALL", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= bw - 6.0:
				draw_string(f, Vector2(r.position.x, r.get_center().y + float(fs) * 0.36), String(e[1]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, UI.FELT_INK)
		# A row of single-die boxes along the players' side.
		var row := Rect2(Vector2(felt.position.x + felt.size.x * 0.06, felt.position.y + felt.size.y * 0.66), Vector2(felt.size.x * 0.88, felt.size.y * 0.24))
		var cw := row.size.x / 6.0
		for i in 6:
			var cell := Rect2(Vector2(row.position.x + cw * float(i), row.position.y), Vector2(cw, row.size.y))
			draw_rect(cell, Color(UI.FELT_INK, 0.8), false, 1.0)
			var ds := minf(cell.size.x, cell.size.y) * 0.62
			if ds >= 6.0:
				SicBoPage.draw_die(self, cell.get_center(), ds, i + 1, 0.0, 0.85)
		var cr := clampf(bh * 0.2, 3.0, 8.0)
		CasinoGame.draw_chip_stack(self, Vector2(felt.position.x + felt.size.x * 0.82, felt.position.y + felt.size.y * 0.5), cr, 2, "", 2)

	# -- blackjack: a half-moon table -------------------------------------------------------

	func _draw_blackjack() -> void:
		var tr := _scr
		var cx := tr.get_center().x
		var y0 := tr.position.y + 2.0
		var ax := tr.size.x * 0.5
		var by := tr.size.y - 4.0
		_floor_shadow(Vector2(cx, tr.end.y), tr.size.x * 1.0)
		_pool(Vector2(cx, y0 + by * 0.45), tr.size.x * 0.6)
		# The outline: a straight dealer's edge, the players' curve.
		var outer := PackedVector2Array()
		var n := 48
		for i in n + 1:
			var t := PI * float(i) / float(n)
			outer.append(Vector2(cx + cos(t) * ax, y0 + sin(t) * by))
		var rail := clampf(tr.size.y * 0.1, 6.0, 14.0)
		var felt := _rail(outer, rail, true)
		_felt(felt)
		# The dealer's side: a walnut edge, the chip rack set into it.
		var edge := Rect2(Vector2(cx - ax + rail * 0.6, y0), Vector2(ax * 2.0 - rail * 1.2, rail * 0.8))
		draw_rect(edge, UI.WALNUT)
		draw_line(edge.position + Vector2(0, 0.5), Vector2(edge.end.x, edge.position.y + 0.5), Color(UI.BRASS_GLINT, 0.35), 1.0, true)
		var rack := Rect2(Vector2(cx - ax * 0.3, edge.end.y), Vector2(ax * 0.6, maxf(5.0, rail * 0.9)))
		draw_rect(rack, Color(UI.INK, 0.85))
		var tubes := 8
		var tw := rack.size.x / float(tubes)
		for i in tubes:
			var col: Color = UI.CHIP_COL[(i / 2) % UI.CHIP_COL.size()]
			draw_rect(Rect2(Vector2(rack.position.x + tw * float(i) + 1.0, rack.position.y + 1.0), Vector2(tw - 2.0, rack.size.y - 2.0)), col.darkened(0.15))
			draw_line(Vector2(rack.position.x + tw * float(i) + 1.0, rack.position.y + 1.5), Vector2(rack.position.x + tw * float(i + 1) - 1.0, rack.position.y + 1.5), Color(UI.TEXT, 0.35), 1.0)
		# The dealer's two cards, one face down.
		var chh := clampf(tr.size.y * 0.22, 11.0, 40.0)
		var dy := rack.end.y + chh * 0.62
		_mini_card(Vector2(cx - chh * 0.38, dy), chh, -0.04, "K", false)
		_mini_card(Vector2(cx + chh * 0.38, dy), chh, 0.05, "", false, false)
		# The insurance line: a plain double band (Sol has no insurance).
		for rr in [0.5, 0.545]:
			var band := PackedVector2Array()
			for i in 25:
				var t := lerpf(0.2, PI - 0.2, float(i) / 24.0)
				band.append(Vector2(cx + cos(t) * ax * rr, y0 + sin(t) * by * rr))
			draw_polyline(band, Color(UI.BRASS_HI, 0.45), 1.0, true)
		# Five player spots along the curve, cards and a bet on the middle one.
		var sr := clampf(tr.size.y * 0.07, 4.0, 11.0)
		for i in 5:
			var t := lerpf(0.22 * PI, 0.78 * PI, float(i) / 4.0)
			var sp := Vector2(cx + cos(t) * ax * 0.74, y0 + sin(t) * by * 0.72)
			draw_arc(sp, sr, 0.0, TAU, 20, Color(UI.BRASS_HI, 0.7), 1.0, true)
			if i == 2:
				CasinoGame.draw_chip_stack(self, sp, sr * 0.78, 3, "", 2)
				_mini_card(sp + Vector2(-chh * 0.3, -chh * 0.62), chh, -0.12, "A", false)
				_mini_card(sp + Vector2(chh * 0.25, -chh * 0.66), chh, 0.1, "K", true)

	# -- video poker: a machine cabinet -----------------------------------------------------

	func _draw_poker() -> void:
		## Dark body, chrome edges, the pay table on lit glass at the top, five
		## cards on the CRT, hold buttons on the deck.
		var cab := _scr
		var cw := cab.size.x
		_floor_shadow(Vector2(cab.get_center().x, cab.end.y), cw * 1.5)
		_pool(Vector2(cab.get_center().x, cab.position.y + cab.size.y * 0.45), cw)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(cab.position + Vector2(0, 3), cab.size), 8.0), Color(UI.INK, 0.5))
		draw_colored_polygon(UI.rounded_rect_poly(cab, 8.0), UI.SIDE.lerp(UI.TRACK, 0.25))
		# Chrome: a cool bright edge, lit down the left.
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(cab.grow(-1.0), 7.0)), UI.SUB.darkened(0.2), 2.0, true)
		draw_line(cab.position + Vector2(2.0, 10.0), Vector2(cab.position.x + 2.0, cab.end.y - 10.0), Color(UI.TEXT, 0.55), 1.0, true)
		# The pay glass: lit lines of the table, the top line brightest.
		var pay := Rect2(cab.position + Vector2(cw * 0.08, cab.size.y * 0.05), Vector2(cw * 0.84, cab.size.y * 0.24))
		draw_colored_polygon(UI.rounded_rect_poly(pay, 4.0), UI.INK)
		draw_colored_polygon(UI.rounded_rect_poly(pay, 4.0), Color(UI.NEON_TEAL, 0.12), CasinoDecor._uvs(UI.rounded_rect_poly(pay, 4.0), pay.position, pay.size), CasinoDecor.radial_texture(1.0))
		var rows := 5
		for i in rows:
			var y := pay.position.y + pay.size.y * (float(i) + 0.7) / float(rows + 0.4)
			var al := 0.95 if i == 0 else 0.55
			draw_line(Vector2(pay.position.x + pay.size.x * 0.1, y), Vector2(pay.position.x + pay.size.x * (0.55 - 0.05 * float(i % 2)), y), Color(UI.BULB_ON, al), 1.5)
			draw_line(Vector2(pay.position.x + pay.size.x * 0.72, y), Vector2(pay.position.x + pay.size.x * 0.9, y), Color(UI.BULB_ON, al), 1.5)
		CasinoDecor.brass_rect(self, pay.grow(2.0), 5.0, 1.5)
		# The CRT: a rounded dark screen, five cards (a royal flush), a sheen.
		var crt := Rect2(cab.position + Vector2(cw * 0.08, cab.size.y * 0.34), Vector2(cw * 0.84, cab.size.y * 0.3))
		draw_colored_polygon(UI.rounded_rect_poly(crt.grow(3.0), 8.0), Color(UI.INK, 0.95))
		draw_colored_polygon(UI.rounded_rect_poly(crt, 7.0), UI.FELT_EDGE.lerp(UI.INK, 0.3))
		var chh := minf(crt.size.y * 0.66, crt.size.x / 5.0 / 0.72 * 0.92)
		var ranks := ["10", "J", "Q", "K", "A"]
		for i in 5:
			var cc := Vector2(crt.position.x + crt.size.x * (float(i) + 0.5) / 5.0, crt.get_center().y)
			_mini_card(cc, chh, 0.0, ranks[i], true)
		var sp := PackedVector2Array([crt.position + Vector2(crt.size.x * 0.05, 1), crt.position + Vector2(crt.size.x * 0.6, 1),
			crt.position + Vector2(crt.size.x * 0.45, crt.size.y * 0.35), crt.position + Vector2(crt.size.x * 0.03, crt.size.y * 0.35)])
		draw_colored_polygon(sp, Color(UI.TEXT, 0.07))
		# The deck: five hold buttons and the lit deal button.
		var deck := Rect2(Vector2(cab.position.x + cw * 0.06, crt.end.y + cab.size.y * 0.06), Vector2(cw * 0.88, cab.size.y * 0.09))
		draw_colored_polygon(UI.rounded_rect_poly(deck, 3.0), UI.INK)
		draw_line(deck.position + Vector2(3, 0.5), Vector2(deck.end.x - 3.0, deck.position.y + 0.5), Color(UI.TEXT, 0.35), 1.0, true)
		var bw := deck.size.x / 6.6
		for i in 6:
			var r := Rect2(Vector2(deck.position.x + bw * 0.3 + bw * 1.05 * float(i), deck.position.y + deck.size.y * 0.25), Vector2(bw * 0.8, deck.size.y * 0.5))
			draw_rect(r, UI.BULB_ON if i == 5 else UI.IVORY.darkened(0.15))
		# The belly: dark glass, a thin teal line.
		var belly := Rect2(Vector2(cab.position.x + cw * 0.12, deck.end.y + cab.size.y * 0.05), Vector2(cw * 0.76, cab.end.y - deck.end.y - cab.size.y * 0.1))
		if belly.size.y > 8.0:
			draw_colored_polygon(UI.rounded_rect_poly(belly, 4.0), Color(UI.INK, 0.8))
			draw_line(Vector2(belly.position.x + belly.size.x * 0.15, belly.get_center().y), Vector2(belly.end.x - belly.size.x * 0.15, belly.get_center().y), Color(UI.NEON_TEAL, 0.45), 1.5, true)

	# -- races: a tote board ------------------------------------------------------------------

	func _draw_tote() -> void:
		## A black glass board in brass on two posts: a lane per car, the car
		## in it, how far along, and its number lit in amber.
		var bd := _scr
		var cx := bd.get_center().x
		var foot := _a.end.y - 2.0
		_floor_shadow(Vector2(cx, foot), bd.size.x * 0.9)
		_pool(bd.get_center(), bd.size.x * 0.6)
		for px in [bd.position.x + bd.size.x * 0.2, bd.end.x - bd.size.x * 0.2]:
			draw_rect(Rect2(Vector2(px - 3.0, bd.end.y), Vector2(6.0, foot - bd.end.y)), UI.WALNUT_DARK.darkened(0.2))
			draw_rect(Rect2(Vector2(px - 8.0, foot - 4.0), Vector2(16.0, 4.0)), UI.BRASS_LO)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(bd.position + Vector2(0, 3), bd.size), 8.0), Color(UI.INK, 0.55))
		draw_colored_polygon(UI.rounded_rect_poly(bd, 8.0), UI.VIGNETTE)
		CasinoDecor.brass_rect(self, bd, 8.0, 2.0)
		var inner := bd.grow(-7.0)
		var lanes := 6
		var lh := inner.size.y / float(lanes)
		var nfs := int(clampf(lh * 0.7, 8.0, 18.0))
		var nw := float(nfs) * 1.3
		var prog := [0.82, 0.55, 0.68, 0.4, 0.92, 0.6]
		for i in lanes:
			var y := inner.position.y + lh * float(i)
			if i > 0:
				draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), Color(UI.BULB_OFF, 0.6), 1.0)
			draw_string(UI.DISPLAY, Vector2(inner.position.x, y + lh * 0.5 + float(nfs) * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, nw, nfs, UI.BULB_ON)
			# The lane: dim dots, lit up to the car.
			var x0 := inner.position.x + nw + 4.0
			var x1 := inner.end.x - 4.0
			var dots := int((x1 - x0) / 5.0)
			var lit := int(float(dots) * float(prog[i]))
			for d in dots:
				draw_rect(Rect2(Vector2(x0 + 5.0 * float(d), y + lh * 0.5 - 1.0), Vector2(2.0, 2.0)), Color(UI.BULB_ON, 0.55) if d < lit else Color(UI.BULB_OFF, 0.7))
			var cs := clampf(lh / 24.0, 0.28, 0.7)
			RacePage.draw_car(self, Vector2(minf(x0 + 5.0 * float(lit), x1 - 23.0 * cs), y + lh * 0.5 + 6.0 * cs), cs, RacePage.car_color(i, i == 4))
		# The glass.
		var sh := Rect2(bd.position + Vector2(5, 3), Vector2(bd.size.x - 10.0, bd.size.y * 0.3))
		draw_polygon(UI.rect_poly(sh), PackedColorArray([Color(UI.TEXT, 0.05), Color(UI.TEXT, 0.05), Color(UI.TEXT, 0.0), Color(UI.TEXT, 0.0)]))

	# -- tower: a lit pillar ------------------------------------------------------------------

	func _draw_pillar() -> void:
		## A tall walnut pillar on a brass plinth, its face three boxes wide:
		## the climbed rows gold, a red mine on the row that ended it, a glow
		## round the top.
		var p := _scr
		var cx := p.get_center().x
		_floor_shadow(Vector2(cx, p.end.y), p.size.x * 2.4)
		_pool(Vector2(cx, p.position.y + p.size.y * 0.4), p.size.x * 1.6)
		draw_texture_rect(CasinoDecor.radial_texture(1.6), Rect2(Vector2(cx, p.position.y + p.size.y * 0.25) - Vector2(p.size.x, p.size.x) * 1.1, Vector2(p.size.x, p.size.x) * 2.2), false, Color(UI.BULB_ON, 0.12 + 0.06 * hover))
		var plinth := Rect2(Vector2(p.position.x - p.size.x * 0.12, p.end.y - p.size.y * 0.07), Vector2(p.size.x * 1.24, p.size.y * 0.07))
		var col := Rect2(Vector2(p.position.x, p.position.y + p.size.y * 0.06), Vector2(p.size.x, plinth.position.y - p.position.y - p.size.y * 0.06))
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(col.position + Vector2(3, 3), col.size), 4.0), Color(UI.INK, 0.55))
		draw_colored_polygon(UI.rounded_rect_poly(col, 4.0), UI.WALNUT_DARK)
		draw_rect(Rect2(col.position + Vector2(2, 4), Vector2(col.size.x * 0.12, col.size.y - 8.0)), Color(UI.WALNUT_GRAIN, 0.25))
		CasinoDecor.brass_rect(self, col, 4.0, 1.5)
		# The cap and the plinth in brass.
		var cap := Rect2(Vector2(p.position.x - p.size.x * 0.08, p.position.y), Vector2(p.size.x * 1.16, p.size.y * 0.06))
		for r: Rect2 in [cap, plinth]:
			draw_colored_polygon(UI.rounded_rect_poly(r, 2.0), UI.BRASS_LO)
			draw_line(r.position + Vector2(2, 0.5), Vector2(r.end.x - 2.0, r.position.y + 0.5), UI.BRASS_HI, 1.0, true)
		# The boxes.
		var face := col.grow(-maxf(4.0, col.size.x * 0.08))
		var rows := clampi(int(face.size.y / (face.size.x / 3.0 * 0.8)), 5, 9)
		var bh := face.size.y / float(rows)
		var bw := face.size.x / 3.0
		var path := [1, 0, 2, 1, 1, 0, 2, 1, 0]
		var climbed := rows - 3
		for row in rows:
			for k in 3:
				var r := Rect2(Vector2(face.position.x + bw * float(k), face.end.y - bh * float(row + 1)), Vector2(bw, bh)).grow(-1.5)
				var c: Color = UI.INK.lerp(UI.WALNUT_DARK, 0.4)
				if row < climbed and k == int(path[row % path.size()]):
					c = UI.GOLD
				elif row == climbed and k == int(path[row % path.size()]):
					c = UI.ROUL_RED
				draw_rect(r, c)
				if c == UI.GOLD:
					draw_rect(Rect2(r.position, Vector2(r.size.x, 1.0)), Color(UI.BRASS_GLINT, 0.8))
					draw_texture_rect(CasinoDecor.radial_texture(1.5), r.grow(r.size.y * 0.6), false, Color(UI.GOLD, 0.18))
				else:
					draw_rect(Rect2(r.position, Vector2(r.size.x, 1.0)), Color(UI.TEXT, 0.06))
