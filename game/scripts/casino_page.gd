class_name CasinoPage
extends Page
static var _DESK: bool = OS.has_feature("desktop") or OS.get_cmdline_user_args().has("--desktop") or WebHost.wide()   # PC: animate every frame
## Sol Casino: the cage (buy chips, cash out), the table limits and the games.
## Opened by unlock nodes in the RBP tree: Sol Casino (slots) and High
## tables (roulette and blackjack). Tree nodes last through every rebirth.

const GAMES := [
	# id, title, subtitle, page script, arg, gate ("slots" = Sol Casino, "tables" = High tables)
	["forge", "Sun Forge", "Tumbling gems", "res://scripts/forge_page.gd", "forge", "slots"],
	["classic", "Red Sun Classic", "Steady wins", "res://scripts/slots_page.gd", "classic", "slots"],
	["neon", "Neon Reef", "Tumbling multiplier", "res://scripts/slots_page.gd", "neon", "slots"],
	["vault", "Iron Vault", "Sticky wilds", "res://scripts/slots_page.gd", "vault", "slots"],
	["crash", "Crash", "Cash out before it crashes", "res://scripts/crash_page.gd", "", "slots"],
	["plinko", "Plinko", "Drop a ball", "res://scripts/plinko_page.gd", "", "slots"],
	["roulette", "Roulette", "One zero", "res://scripts/roulette_page.gd", "", "tables"],
	["sicbo", "Sic Bo", "Three dice", "res://scripts/sicbo_page.gd", "", "tables"],
	["blackjack", "Blackjack", "Beat the dealer", "res://scripts/blackjack_page.gd", "", "tables"],
	["poker", "Video poker", "Jacks or better", "res://scripts/video_poker_page.gd", "", "tables"],
	["races", "Races", "Back a car", "res://scripts/race_page.gd", "", "tables"],
	["tower", "Tower", "Climb, then cash out", "res://scripts/tower_page.gd", "", "tables"],
]

# The two games outside the shared jackpot (their pages' in_jackpot() is false).
const NO_JACKPOT := ["blackjack", "poker"]
# The two games shown as big picture cards; the rest are list rows.
const FEATURED := ["forge", "classic"]
const GAMES_MIN := 320.0     # narrowest games column beside the left pane
const WALLET_ROW := 272.0    # chips, Buy chips and Cash out side by side need this much
const FEATURE_ART := 104.0   # height of a big card's picture


var _locked: VBoxContainer
var _teaser: Control
var _unlock: Button
var _lock_l: Label
var _open: VBoxContainer
var _chips: Label
var _jp: Label
var _stats: Row
var _table_rows: Array = []
var _wheel_row: Row
var _wallet_btns: Control   # Buy chips and Cash out (hidden in a Casino night)
var _night_l: Label         # the Casino night's line under the chips
var _night_end_l: Label     # and that leaving ends it


func _init() -> void:
	super("Casino", true)
	add_to_group(CasinoGame.SCREEN_GROUP)   # the murmur plays while the lobby shows


var _desk: DeskCasino   # a computer with the casino open: the games library (desktop_casino.gd)
var _game_pg: Control   # a computer: the game being played, over the lobby (see _host)


func build() -> void:
	wide = true   # wide screens: sign and wallet on the left, the games on the right
	CasinoDecor.warm()   # the casino's textures, made on a worker while the lobby builds
	if _title_label != null:
		SecretSpot.over(_title_label, "casino", 7)   # a secret
	if Kit.desktop and Game.casino_open():
		_desk = DeskCasino.new(self)
		body.add_child(_desk)
		visibility_changed.connect(func():
			if not is_visible_in_tree():
				Game.night_end()   # C5: leaving the casino ends a Casino night
				close_game()   # another section: the game ends, as leaving it does on a phone
				_ambience(false))   # (shown again: refresh() starts it)
		tree_exiting.connect(_ambience.bind(false))
		return
	tree_exiting.connect(_ambience.bind(false))   # a phone: leaving the casino pops this page
	tree_exiting.connect(Game.night_end)   # C5: and ends a Casino night, paying back what is left
	compact_title_land = true
	var sign := CasinoArt.new("sign")
	sign.custom_minimum_size = Vector2(0, 124)
	sign.clip_contents = true
	_sign = sign
	var sc := card()
	sc.add_child(sign)
	_sign_card = sc.get_parent() as Control
	# The shared jackpot rides on the sign, in gold, on the board under the
	# marquee: the one figure of hope.
	_jp = UI.label("", UI.FS_SECONDARY, UI.GOLD, true)
	_jp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_jp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_jp.anchor_left = 0.0
	_jp.anchor_right = 1.0
	_jp.anchor_top = CasinoArt.BOARD_TOP
	_jp.anchor_bottom = CasinoArt.BOARD_BOTTOM
	_jp.add_theme_color_override("font_outline_color", UI.INK)
	_jp.add_theme_constant_override("outline_size", 6)
	sign.add_child(_jp)
	# The casino's speaker, over the sign's top right corner (no room taken).
	var mute := CasinoDecor.mute_button()
	mute.anchor_left = 1.0
	mute.anchor_right = 1.0
	mute.offset_left = -mute.custom_minimum_size.x
	mute.offset_right = 0.0
	mute.offset_top = 0.0
	mute.offset_bottom = mute.custom_minimum_size.y
	DeskCasino.center_icon(mute)
	sign.add_child(mute)
	# Locked: one clear way in, and a dimmed look at what's inside.
	_locked = VBoxContainer.new()
	_locked.add_theme_constant_override("separation", 12)
	body.add_child(_locked)
	_lock_l = UI.label("Opens in the Rebirth tree.", UI.FS_SECONDARY, UI.sub())
	_lock_l.name = "LockLine"
	_lock_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_locked.add_child(_lock_l)
	_unlock = UI.pill("", UI.TEXT, UI.INK, 17, 24)
	_unlock.custom_minimum_size = Vector2(0, 52)
	_unlock.pressed.connect(_on_unlock)
	Kit.press_fx(_unlock)
	_locked.add_child(_unlock)
	_locked.add_child(UI.label("%d games · free daily wheel" % GAMES.size(), UI.FS_SECONDARY, UI.TEXT, true))
	if Kit.desktop:
		_desk_lock = _desk_teaser()
		body.add_child(_desk_lock)
	# Open: wallet and wheel (left on wide screens), the games (right).
	_open = VBoxContainer.new()
	_open.add_theme_constant_override("separation", 12)
	body.add_child(_open)
	_cols = BoxContainer.new()
	_cols.add_theme_constant_override("separation", 16)
	_open.add_child(_cols)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 12)
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cols.add_child(_left)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 12)
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cols.add_child(_right)
	_left.add_child(_wallet())
	# The free daily wheel: a banner only while a spin is waiting.
	_wheel_card = PanelContainer.new()
	var wbox := UI.box(UI.PANEL, 16)
	wbox.border_color = Color(UI.GOLD, 0.6)   # a gold edge: a free spin waits
	wbox.set_border_width_all(1)
	_wheel_card.add_theme_stylebox_override("panel", wbox)
	_left.add_child(_wheel_card)
	_wheel_row = Row.new("", "", true)
	_wheel_row.set_lead(CasinoArt.new("wheel", 40.0))
	_wheel_row.pressed.connect(func():
		Kit.tick()
		WheelSheet.open())
	_wheel_card.add_child(_wheel_row)
	# Rakeback (1.11.x): what has built up, when it is paid in full, Claim.
	var rkc := PanelContainer.new()
	rkc.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16))
	_left.add_child(rkc)
	_rake_row = Row.new("", "", true)
	_rake_row.pressed.connect(RakebackSheet.open)
	rkc.add_child(_rake_row)
	_rake_card = rkc
	# Stats under the wallet when wide, under the games on a phone (so the
	# games are near the top of the page).
	_extra = VBoxContainer.new()
	_extra.add_theme_constant_override("separation", 12)
	_left.add_child(_extra)
	# Your stats: the all-time result here, every game's numbers one tap away.
	var stc := PanelContainer.new()
	stc.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16))
	_extra.add_child(stc)
	_stats = Row.new("stats", "", true)
	_stats.pressed.connect(func():
		Kit.tick()
		push_page.emit(CasinoStatsPage.new()))
	stc.add_child(_stats)
	_wrap_sub(_stats)
	# Continue: the last three games you played, with what's waiting in them.
	_recent_head = UI.label("Continue", UI.FS_BODY, UI.TEXT, true)
	_right.add_child(_recent_head)
	_recent = HBoxContainer.new()
	_recent.add_theme_constant_override("separation", 10)
	_right.add_child(_recent)
	# The games, grouped the way they open. A locked group's header carries
	# its cost on the right. The groups sit side by side when the right
	# column has room for two. No return figures: the owner keeps them off.
	_groups = AdaptiveCols.new(2)
	_right.add_child(_groups)
	for grp in GROUPS:
		var gv := VBoxContainer.new()
		gv.add_theme_constant_override("separation", 12)
		gv.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_groups.add_child(gv)
		var hh := HBoxContainer.new()
		hh.add_theme_constant_override("separation", 8)
		gv.add_child(hh)
		var gl := UI.label(String(grp[0]), UI.FS_BODY, UI.TEXT, true)
		gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hh.add_child(gl)
		var cap := UI.label("", UI.FS_CAPTION, UI.sub())
		cap.size_flags_vertical = Control.SIZE_SHRINK_END
		hh.add_child(cap)
		if String(grp[0]) == "High tables":
			_tables_lock = cap
		gv.add_child(_games_block(true, grp[1]))
	_apply_cols()
	Kit.layout_changed.connect(func(_land: bool): _apply_cols())


const GROUPS := [
	["Slots", ["forge", "classic", "neon", "vault"]],
	["Quick games", ["crash", "plinko"]],
	["High tables", ["roulette", "sicbo", "blackjack", "poker", "races", "tower"]],
]

var _wheel_card: PanelContainer
var _rake_card: PanelContainer
var _rake_row: Row
var _desk_lock: VBoxContainer   # a computer, casino shut: the lobby dimmed under a padlock plate
var _recent_head: Label
var _recent: HBoxContainer
var _recent_sig := "-"
var _tables_lock: Label
var _sign: Control
var _cols: BoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _sign_card: Control
var _extra: VBoxContainer
var _groups: AdaptiveCols
var _two := false        # two panes: sign and wallet left, games right
const GROUP_MAX := 560.0   # a group of games never gets wider than this


func _left_w() -> float:
	## The left pane: 300 on a phone held sideways (short), a little more on
	## big screens.
	return 300.0 if Kit.screen().y < 480.0 else 340.0


func _want_two() -> bool:
	return Kit.wide and Kit.page_width() - 2.0 * Kit.margin() - _left_w() - 16.0 >= GAMES_MIN


func _apply_cols() -> void:
	## Phones: one column. Wide screens: sign and wallet left (fixed), games
	## right, so the games are on the first screen; with room for three
	## columns the game groups go two across.
	if _cols == null:
		return
	# Beside only when the games keep a phone-width column next to the left
	# pane (a 673 unit fold stacks: rows would cut their lines off).
	_two = _want_two()
	_cols.vertical = not _two
	_left.custom_minimum_size.x = _left_w() if _two else 0.0
	_left.size_flags_horizontal = Control.SIZE_FILL if _two else Control.SIZE_EXPAND_FILL
	# The sign tops the left column when wide, so the games still start on
	# the first screen; on a phone it heads the page.
	if _sign_card != null:
		var at: Control = _left if _two else body
		if _sign_card.get_parent() != at:
			_sign_card.get_parent().remove_child(_sign_card)
			at.add_child(_sign_card)
			at.move_child(_sign_card, 0 if _two else _locked.get_index())
		_sign.custom_minimum_size.y = 112.0 if _two else 124.0
	var to: Control = _left if _two else _open
	if _extra.get_parent() != to:
		_extra.get_parent().remove_child(_extra)
		to.add_child(_extra)
	# The left pane takes one of the page's columns; the groups get the rest.
	_groups.max_cols = clampi(Kit.cols - 1, 1, 2) if _two else 1
	_groups._reflow(false)
	_fit_column()


func _fit_column() -> void:
	## On a very wide screen the lobby stops growing and sits in the middle.
	super()
	if _cols != null and _want_two() != _two:
		_apply_cols()   # the window changed size within its class
		return
	if _wallet_top != null:
		var room := (size.x if size.x > 1.0 else Kit.page_width()) - 2.0 * Kit.margin() - 32.0
		var narrow := not _two and room < WALLET_ROW
		if _wallet_top.vertical != narrow:
			_wallet_top.vertical = narrow
	if _margin == null or _groups == null:
		return
	var n := float(_groups.columns)
	var cap := (_left_w() + 16.0 + n * GROUP_MAX + (n - 1.0) * Kit.gap()) if _two else Kit.COLUMN_MAX
	var w := size.x if size.x > 1.0 else Kit.column_width()
	var now := float(_margin.get_theme_constant("margin_left"))
	if w - 2.0 * now > cap:
		var m := int((w - cap) * 0.5)
		_margin.add_theme_constant_override("margin_left", m)
		_margin.add_theme_constant_override("margin_right", m)


func _title_band() -> void:
	## On a phone, "CASINO" sits in the top band beside the cash pill when it
	## fits (it always does unless cash runs very long), so the games start a
	## row higher. Two panes keep the gap: the title heads both.
	var gap := body.get_child(0) as Control if body.get_child_count() > 0 else null
	if gap == null or gap is Label or _title_label == null:
		return
	var on := false
	if not _two and is_inside_tree():
		var pill := get_tree().root.find_child("CashPill", true, false) as Control
		var pw := pill.size.x if pill != null and pill.visible else 200.0
		var tw := UI.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, _title_label.get_theme_font_size("font_size")).x
		on = tw + 16.0 <= (size.x if size.x > 1.0 else Kit.screen().x) - 32.0 - pw
	if gap.visible == on:
		gap.visible = not on


const SHORT_NAMES := {"classic": "Red Sun"}   # for a tile too narrow for the full name


static func _fit_name(l: Label, base: int, gid: String) -> void:
	## A game's name on a narrow tile: a size smaller (never under 13), then
	## its short form, so it is never cut off with "...".
	if l.size.x < 2.0:
		return
	var full := String(l.get_meta("full", l.text))
	l.set_meta("full", full)
	var f: Font = l.get_theme_font("font")
	var fs := base
	while fs > 13 and f.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > l.size.x:
		fs -= 1
	var t := full
	if f.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > l.size.x:
		t = String(SHORT_NAMES.get(gid, full))
	if l.text != t:
		l.text = t
	if l.get_theme_font_size("font_size") != fs:
		l.add_theme_font_size_override("font_size", fs)


const CHIPS_FS := 24      # the lobby's chips figure
const CHIPS_FS_MIN := 17


func _fit_chips() -> void:
	## The full amount when it fits beside the two buttons, else the short form.
	if _chips == null:
		return
	var full := Game.money(Game.chips())
	var room := _chips.size.x if _chips.size.x > 0.0 else 140.0
	var t := full if UI.caps_font(full).get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, CHIPS_FS).x <= room else Game.money_short(Game.chips())
	UI.set_display(_chips, t)
	# The short form in Semibold ("£999Qa") is wider than in Tanker: a size
	# smaller (never under 17) rather than cut to "£999Q".
	var fs := CHIPS_FS
	while fs > CHIPS_FS_MIN and UI.caps_font(t).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	if _chips.get_theme_font_size("font_size") != fs:
		_chips.add_theme_font_size_override("font_size", fs)


var _wallet_top: BoxContainer


func _wallet() -> Control:
	## One compact row for the money: your chips, then Buy chips and Cash out.
	## (The jackpot rides on the sign. Limits live in the stats row.)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16, 16, 12))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pc.add_child(v)
	# Chips and the two buttons share a row; on the narrowest screens (a
	# fold's cover, under WALLET_ROW units inside the card) the buttons go under.
	var top := BoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	_wallet_btns = btns
	_wallet_top = top
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", -2)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(cv)
	cv.add_child(UI.label("Your chips", UI.FS_CAPTION, UI.sub()))
	_chips = UI.display("", 24)
	_chips.clip_text = true
	_chips.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_chips.resized.connect(_fit_chips)
	cv.add_child(_chips)
	var buy := UI.pill("Buy chips", UI.TEXT, UI.INK, 15, 16)
	buy.custom_minimum_size = Vector2(96, 48)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.pressed.connect(func():
		Kit.tick()
		if Game.cash < 0.01:
			Kit.toast("No cash to spend")
			return
		TradeSheet.open("chips", "", "chips_in"))
	Kit.press_fx(buy)
	btns.add_child(buy)
	var out := UI.pill("Cash out", UI.RAISED, UI.TEXT, 15, 16)
	UI.paint_outline(out, UI.TEXT, 16)
	out.custom_minimum_size = Vector2(92, 48)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.pressed.connect(func():
		Kit.tick()
		if Game.chips() < 0.01:
			Kit.toast("No chips to cash out")
			return
		TradeSheet.open("chips", "", "chips_out"))
	Kit.press_fx(out)
	btns.add_child(out)
	top.add_child(btns)
	# C5: a Casino night's chips are the house's: no buying or cashing, only
	# this line (the back button leaves, and pays back up to the pile).
	_night_l = UI.label("", UI.FS_CAPTION, UI.sub())
	_night_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_night_l.visible = false
	v.add_child(_night_l)
	_night_end_l = UI.label("Leaving the casino ends the night.", UI.FS_CAPTION, UI.sub())
	_night_end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_night_end_l.visible = false
	v.add_child(_night_end_l)
	return pc


func _games_block(live: bool, ids: Array = []) -> VBoxContainer:
	## A group of games: the featured ones as big picture cards side by
	## side, the rest as list rows in one card (like Items). The whole card or
	## row is the button. A teaser (locked casino) takes no taps.
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var big := HBoxContainer.new()
	big.add_theme_constant_override("separation", 10)
	var list: VBoxContainer = null
	for gm in GAMES:
		var gid := String(gm[0])
		if not ids.is_empty() and not ids.has(gid):
			continue
		var b: Button
		if FEATURED.has(gid):
			b = _feature_card(gm)
			big.add_child(b)
		else:
			if list == null:
				list = card(box)
			else:
				separator(list, 68)
			b = _game_row(gm, live)
			list.add_child(b)
		if not live:
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
			continue
		if String(gm[5]) == "tables":
			_table_rows.append(b)
		b.pressed.connect(_on_game.bind(gid))
		if not b is Row:
			Kit.press_fx(b)   # a row lights up when pressed instead, like the wheel row
	if big.get_child_count() > 0:
		box.add_child(big)
		box.move_child(big, 0)
	else:
		big.free()   # a group with no featured game: never added, so it would stay behind
	return box


func _game_row(gm: Array, live: bool) -> Row:
	## One game as a list row: its small picture, name and one plain line
	## about how it plays.
	var gid := String(gm[0])
	var r := Row.new("", "", live)
	r.set_lead(CasinoArt.new(gid, 40.0))
	var sub := String(gm[2]) + (" · no jackpot" if NO_JACKPOT.has(gid) else "")
	r.set_texts(String(gm[1]), sub)
	_wrap_sub(r)
	return r


static func _wrap_sub(r: Row) -> void:
	## A long second line wraps (Extra text on 320), never "...".
	r.sub_l.clip_text = false
	r.sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	r.sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.grow_to_fit()


func _feature_card(gm: Array) -> Button:
	## A featured game: its picture runs to the card's edges, like a
	## company's, with the name and how it plays underneath.
	var gid := String(gm[0])
	var t := Button.new()
	t.focus_mode = Control.FOCUS_NONE
	t.custom_minimum_size = Vector2(0, FEATURE_ART + 60.0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_stylebox_override("normal", UI.box(UI.PANEL, 16))
	t.add_theme_stylebox_override("hover", UI.box(UI.PANEL, 16))
	t.add_theme_stylebox_override("pressed", UI.box(UI.RAISED, 16))
	t.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	t.add_theme_stylebox_override("disabled", UI.box(UI.PANEL, 16))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(v)
	var art := CasinoArt.new(gid)
	art.feature = true
	art.clip_contents = true   # the scene is wider than the card: crop it at the edges
	art.custom_minimum_size = Vector2(0, FEATURE_ART)
	v.add_child(art)
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(m)
	# The name on its own line (full width), then how it plays.
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(tv)
	var nm := UI.label(String(gm[1]), UI.FS_SECONDARY, UI.TEXT, true)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nm.resized.connect(_fit_name.bind(nm, 15, gid))
	tv.add_child(nm)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(h)
	var sub := UI.label(String(gm[2]), UI.FS_CAPTION, UI.sub())
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A narrow card (a small phone) wraps how it plays onto a second line
	# rather than cutting it off; it is one line from 390 units up.
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sub)
	return t


func back_first() -> bool:
	## C5: Back from a Casino night's lobby ends the visit, so it asks first.
	if not Game.night_active():
		return false
	Kit.alert("Leave Casino night?", "This visit ends for good; up to %s of your chips becomes cash." % Game.money_short(Game.night_keep()), [
		{"text": "Leave", "style": "primary", "call": func(): pop_page.emit()},
		{"text": "Stay", "style": "plain"}])
	return true


func _on_game(gid: String) -> void:
	Kit.tick()
	var gm := _game(gid)
	if String(gm[5]) == "tables" and not Game.tables_open():
		Kit.sheet("High tables", "Unlock High tables in the Rebirth tree (%d points)." % Game.path_cost("u_tables"), [
			{"text": "Open the tree", "style": "primary", "call": func(): push_page.emit(RebirthPage.new())},
			{"text": "Close", "style": "plain"}])
		return
	_open_game(gid, String(gm[3]), String(gm[4]))


func _open_game(gid: String, path: String, arg: String) -> void:
	Game.casino_game = gid   # per-game stats
	# Remember it for "Continue" (the three most recent, newest first).
	var rec: Array = (Game.ui.get("casino_recent", []) as Array).duplicate() if typeof(Game.ui.get("casino_recent")) == TYPE_ARRAY else []
	rec.erase(gid)
	rec.push_front(gid)
	Game.ui["casino_recent"] = rec.slice(0, 3)
	var pg = load(path).new(arg) if arg != "" else load(path).new()
	if _desk != null:
		_host(pg)
		return
	push_page.emit(pg)


# ---- a computer: the game takes the casino's whole page ---------------------------
# The inspector (400 to 560 wide) is too small for a table, so on a computer
# the game opens over the lobby inside the Casino section: its header reads
# "Casino / Roulette" with Back; Esc and the mouse's back button close it.

func _host(pg: Control) -> void:
	close_game()
	_game_pg = pg
	scroll.visible = false
	header.visible = false
	pg.set_meta("desk_hosted", true)
	add_child(pg)
	Game.note_screen(String(pg.get_script().get_global_name()))
	GameLog.info("ui", "Open %s" % String(pg.get("title")))
	if pg.has_method("set_crumb"):
		pg.set_crumb("Casino", "back")
	pg.pop_page.connect(close_game)
	pg.push_page.connect(func(q: Control): push_page.emit(q))


func hosted_game() -> Control:
	return _game_pg if _game_pg != null and is_instance_valid(_game_pg) else null


func close_game() -> void:
	## Back to the lobby (a hand in play settles as it does when you leave).
	var g := hosted_game()
	_game_pg = null
	if g == null:
		return
	g.queue_free()
	scroll.visible = true
	header.visible = true
	Game.note_screen("CasinoPage")
	if is_visible_in_tree():
		refresh()


func _input(e: InputEvent) -> void:
	## The mouse's back button closes a game (main has no page to pop).
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_XBUTTON1 and hosted_game() != null and is_visible_in_tree() and not Kit.has_open() and not Kit.pane_open:
		close_game()
		get_viewport().set_input_as_handled()


static func _game(gid: String) -> Array:
	for gm in GAMES:
		if String(gm[0]) == gid:
			return gm
	return []


func _waiting(gid: String) -> String:
	## What a game is keeping for you (shown on its Continue tile).
	if gid == "tower" and Game.ui.has("tower_round"):
		return "Climb waiting"
	var f = Game.ui.get("slots_free", {})
	if typeof(f) == TYPE_DICTIONARY and String(f.get("theme", "")) == gid and int(f.get("left", 0)) > 0:
		return "%d free spins" % int(f.get("left", 0))
	return ""


func _refresh_recent() -> void:
	var rec: Array = Game.ui.get("casino_recent", []) if typeof(Game.ui.get("casino_recent")) == TYPE_ARRAY else []
	var ids: Array = []
	for r in rec:
		if not _game(String(r)).is_empty():
			ids.append(String(r))
	var sig := ",".join(ids) + "|" + ",".join(ids.map(func(x): return _waiting(x)))
	if sig == _recent_sig:
		return
	_recent_sig = sig
	for ch in _recent.get_children():
		ch.queue_free()
	_recent_head.visible = not ids.is_empty()
	_recent.visible = not ids.is_empty()
	for gid in ids:
		var gm := _game(gid)
		var t := Button.new()
		t.focus_mode = Control.FOCUS_NONE
		t.custom_minimum_size = Vector2(0, 88)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_theme_stylebox_override("normal", UI.box(UI.PANEL, 16))
		t.add_theme_stylebox_override("hover", UI.box(UI.PANEL, 16))
		t.add_theme_stylebox_override("pressed", UI.box(UI.RAISED, 16))
		t.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for sd in ["left", "right", "top", "bottom"]:
			m.add_theme_constant_override("margin_" + sd, 10)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(m)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(v)
		var art := CasinoArt.new(gid, 36.0)
		art.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(art)
		var nm := UI.label(String(gm[1]), UI.FS_CAPTION, UI.TEXT, true)
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.resized.connect(_fit_name.bind(nm, 13, String(gm[0])))
		v.add_child(nm)
		var w := _waiting(gid)
		if w != "":
			var wl := UI.label(w, UI.FS_CAPTION, UI.GOLD)
			wl.clip_text = true
			wl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			wl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(wl)
		# Same as the game's own row: a locked table says how to open it.
		t.pressed.connect(_on_game.bind(gid))
		Kit.press_fx(t)
		_recent.add_child(t)


func _ambience(on: bool) -> void:
	## The room's murmur: on while the open casino's lobby (or a game over
	## it) is on screen, off when you leave the casino.
	if Kit.sfx != null:
		Kit.sfx.ambience(on)


func refresh() -> void:
	if is_visible_in_tree() and Game.casino_open():
		_ambience(true)
	var over := Game.night_check()   # C5: the chips ran out
	if over != "":
		Kit.toast(over)
		if _desk == null:
			pop_page.emit()
		return
	if _desk != null:
		if hosted_game() != null:
			return   # the game in play pays its own jackpot (win_fx)
		var won := Game.settle_jackpot()   # a jackpot won on a round walked away from
		if won > 0.0:
			Kit.celebrate("Jackpot", "Won on your last round", "+" + Game.money_short(won))
		_desk.refresh()
		return
	if _chips == null:
		return
	_title_band()
	var open := Game.casino_open()
	_locked.visible = not open and _desk_lock == null
	if _locked.visible and _teaser == null:   # made only while the casino is shut
		_teaser = _games_block(false)
		_teaser.modulate.a = 0.5
		_locked.add_child(_teaser)
		_tap_for_reason(_teaser)
	if _desk_lock != null:
		_desk_lock.visible = not open
		_sign_card.visible = open   # the plate names it while shut
	_open.visible = open
	if not open:
		_lock_l.text = lock_words(true)
		_unlock.text = "Open the Rebirth tree" if Game.rebirths() > 0 else "Rebirth first, then open the tree"
		Page.set_enabled(_unlock, Game.rebirths() > 0)   # before a first rebirth there is nothing to tap yet
		return
	# Locked High tables: the cost once, on the header, not five dim tiles.
	if _tables_lock != null:
		var tables := Game.tables_open()
		_tables_lock.text = "" if tables else "Rebirth tree · %d points" % Game.path_cost("u_tables")
		for r in _table_rows:
			if r is Row:
				(r as Row).set_locked(not tables)
	# A jackpot won on a round that was walked away from is paid and shown here.
	var left := Game.settle_jackpot()
	if left > 0.0:
		Kit.celebrate("Jackpot", "Won on your last round", "+" + Game.money_short(left))
	_jp.text = "" if Game.night_active() else "Jackpot " + Game.money_short(Game.jackpot_pot())   # (no jackpot on the house's chips)
	_fit_chips()
	var night := Game.night_active()
	_wallet_btns.visible = not night
	_night_l.visible = night
	_night_end_l.visible = night
	if night:
		_night_l.text = "Free chips tonight. Leave any time and keep up to %s." % Game.money_short(Game.night_keep())
	_wheel_card.visible = Game.wheel_ready()
	_wheel_row.set_texts("Free spin ready", "Daily wheel", "Spin")
	_rake_card.visible = Game.casino_full() and not night
	if _rake_card.visible:
		_rake_row.set_texts(RakebackSheet.short_text(), RakebackSheet.when_text(), "Claim" if RakebackSheet.can_claim() else "")
	_refresh_recent()
	var bet := float(Game.counters.get("casino_bet", 0.0))
	var won := float(Game.counters.get("casino_won", 0.0))
	var net := won - bet
	_stats.set_texts("Your stats", "Wins up to %s a round · biggest win %s" % [Game.money_short(Game.casino_max_win()), Game.money_short(float(Game.counters.get("casino_best", 0.0)))] if bet > 0.0 and float(Game.counters.get("casino_best", 0.0)) > 0.0 else "Wins up to %s a round" % Game.money_short(Game.casino_max_win()), Plain.signed(net) if bet > 0.0 else "")


func _desk_teaser() -> VBoxContainer:
	## A computer with the casino shut (it opens in the inspector): a brass
	## padlock plate with the way in, then the real floor, dimmed.
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var plate := DeskCasino.Plaque.new()
	plate.custom_minimum_size.x = 0.0
	v.add_child(plate)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	plate.add_child(h)
	var lock := LockBadge.new()
	lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(lock)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 8)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	var t := UI.display("SOL CASINO", 26)
	t.add_theme_color_override("font_color", UI.BRASS_HI)
	tv.add_child(t)
	tv.add_child(UI.label("%d games · free daily wheel" % GAMES.size(), Kit.fs_body(), UI.sub(), true))
	_lock_l.get_parent().remove_child(_lock_l)
	tv.add_child(_lock_l)
	_unlock.get_parent().remove_child(_unlock)
	tv.add_child(_unlock)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.modulate = Color(1, 1, 1, 0.42)
	v.add_child(grid)
	for gm in GAMES:
		var c := DeskCasino.Card.new(gm)
		c.custom_minimum_size = Vector2(0, 150)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.focus_mode = Control.FOCUS_NONE
		grid.add_child(c)
	_tap_for_reason(grid)
	return v


class LockBadge extends Control:
	## A brass padlock on a round dark plate.
	func _init() -> void:
		custom_minimum_size = Vector2(64, 64)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c + Vector2(0, 2), 31.0, Color(UI.INK, 0.6))
		draw_circle(c, 29.0, UI.WALNUT_DARK.darkened(0.4))
		CasinoDecor.brass_ring(self, c, 26.0, 30.0)
		DeskCasino.padlock(self, c + Vector2(0, 2), 13.0, UI.BRASS_HI)


static func lock_words(full := false) -> String:
	## Why the casino is shut, one wording everywhere (Game.casino_lock_words:
	## Items names it too without loading the casino).
	return Game.casino_lock_words(full)


func _tap_for_reason(box: Control) -> void:
	## A shut casino's dimmed games say why when tapped (a tap that moves more
	## than a few pixels is a scroll, not a tap).
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var down := [Vector2.ZERO]
	box.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			down[0] = mb.global_position
		elif mb.global_position.distance_to(down[0]) < 12.0 and not Game.casino_open():
			Kit.tick()
			Kit.toast("Casino · " + lock_words()))


func _on_unlock() -> void:
	Kit.tick()
	push_page.emit(RebirthPage.new())


class CasinoArt extends Control:
	## Small drawings for the casino: the sign, each slot machine, the wheel
	## and a blackjack hand. kind: sign or a game id. feature: the wide
	## picture for a big card instead of the small tile.
	const BOARD_TOP := 0.6      # the jackpot board on the sign, as parts of its height
	const BOARD_BOTTOM := 0.8
	var kind := "sign"
	var feature := false
	var mono := false        # the wheel in the page's teal and cream (a computer's lobby)
	var bg: Color = UI.BG    # what shows round the rounded corners (a desktop tile is lighter)
	var corner := 16.0       # their radius (a desktop panel's is Kit.radius())
	var bare := false        # no tile behind a thumbnail (a computer's lobby draws its own table)
	var _t := 0.0
	var _acc := 0.0

	func _init(k := "sign", side := 0.0) -> void:
		kind = k
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if side > 0.0:
			custom_minimum_size = Vector2(side, side)

	func _ready() -> void:
		# Godot turns processing on at ready for any script with _process, so
		# set it here: only the sign's marquee animates; thumbnails draw once.
		set_process(kind == "sign")

	func _process(delta: float) -> void:
		if kind != "sign" or not is_visible_in_tree() or Game.reduce_motion:
			return
		# The marquee lights chase at 15 frames a second: plenty, and it saves battery.
		_t += delta
		_acc += delta
		if _acc >= 1.0 / 15.0 or CasinoPage._DESK:
			_acc = 0.0
			queue_redraw()

	var _pen: Pen

	func _draw() -> void:
		_pen = Pen.new(self)   # one job for the graphics chip, not one a shape
		_picture()
		_pen.done()
		_pen = null

	func _picture() -> void:
		if kind == "sign":
			_draw_sign()
			return
		if feature:
			_draw_feature()
			return
		if not bare:
			_tile(Rect2(Vector2.ZERO, size))
		_thumb(size)

	func _draw_sign() -> void:
		## Night sky, a concrete casino, the marquee with chasing bulbs and
		## the Split sun (SunMark) before the name, and a dark board under it
		## for the jackpot (a label the page lays over BOARD_TOP..BOARD_BOTTOM).
		var s := size
		_pen.draw_rect(Rect2(Vector2.ZERO, s), UI.SKY)
		for k in 4:
			_pen.draw_rect(Rect2(Vector2(0, s.y * 0.2 * float(k)), Vector2(s.x, s.y * 0.2)), Color(UI.HAZE, 0.06 * float(k)))
		_pen.draw_rect(Rect2(Vector2(0, s.y * 0.86), Vector2(s.x, s.y * 0.14)), UI.FAR)
		# The building: a concrete block, columns down its face.
		var blk := Rect2(Vector2(s.x * 0.12, s.y * 0.44), Vector2(s.x * 0.76, s.y * 0.56))
		_pen.draw_rect(Rect2(blk.position + Vector2(4, 4), blk.size), Color(UI.INK, 0.5))
		_pen.draw_rect(blk, UI.SIDE)
		_pen.draw_rect(Rect2(blk.position, Vector2(blk.size.x, 3)), UI.TRACK)
		var cols := 8
		for ci in cols + 1:
			var cx := blk.position.x + 6.0 + (blk.size.x - 12.0) * float(ci) / float(cols)
			_pen.draw_rect(Rect2(Vector2(cx - 2.0, blk.position.y + 6.0), Vector2(4.0, blk.size.y - 6.0)), UI.SIDE.lerp(UI.RAISED, 0.6))
		# The jackpot board: a dark recess across the face.
		var board := Rect2(Vector2(blk.position.x + 10.0, s.y * BOARD_TOP), Vector2(blk.size.x - 20.0, s.y * (BOARD_BOTTOM - BOARD_TOP)))
		_pen.draw_rect(board, Color(UI.INK, 0.85))
		_pen.draw_rect(Rect2(board.position, Vector2(board.size.x, 1.0)), Color(UI.GOLD, 0.25))
		# Lit windows low on the face, either side of the doors.
		var door := Rect2(Vector2(s.x * 0.5 - s.x * 0.07, s.y * 0.84), Vector2(s.x * 0.14, s.y * 0.16))
		for wi in 6:
			var side := -1.0 if wi < 3 else 1.0
			var k := float(wi % 3)
			var wx := s.x * 0.5 + side * (door.size.x * 0.5 + 14.0 + k * 22.0)
			var lit := wi != 1 and wi != 5
			_pen.draw_rect(Rect2(Vector2(wx - 6.0, s.y * 0.87), Vector2(12.0, 7.0)), Color(UI.GOLD, 0.55) if lit else UI.WINDOW)
		# The marquee: a framed sign with chasing bulbs all round.
		var mq := Rect2(Vector2(blk.position.x + 6.0, s.y * 0.2), Vector2(blk.size.x - 12.0, s.y * 0.32))
		_pen.draw_rect(Rect2(mq.position + Vector2(3, 3), mq.size), Color(UI.INK, 0.5))
		_pen.draw_rect(mq, UI.SIDE.lerp(UI.RAISED, 0.3))
		_pen.draw_rect(mq.grow(-5.0), UI.INK)
		var perim := 2.0 * (mq.size.x + mq.size.y)
		var nb := int(perim / 12.0)
		for i in nb:
			var d := perim * float(i) / float(nb)
			var bp := Vector2.ZERO
			if d < mq.size.x:
				bp = mq.position + Vector2(d, 2.5)
			elif d < mq.size.x + mq.size.y:
				bp = mq.position + Vector2(mq.size.x - 2.5, d - mq.size.x)
			elif d < 2.0 * mq.size.x + mq.size.y:
				bp = mq.position + Vector2(mq.size.x - (d - mq.size.x - mq.size.y), mq.size.y - 2.5)
			else:
				bp = mq.position + Vector2(2.5, mq.size.y - (d - 2.0 * mq.size.x - mq.size.y))
			var on := fmod(_t * 3.0 + float(i) * 0.5, 2.0) < 1.2
			if on:
				_pen.draw_circle(bp, 3.2, Color(UI.GOLD, 0.25))
			_pen.draw_circle(bp, 1.8, UI.GOLD if on else UI.TRACK)
		# The mark and the name fill the marquee's inner panel, whatever the sign's size.
		var f: Font = UI.DISPLAY
		var title := "SOL CASINO"
		var fs := int(clampf((mq.size.y - 12.0) * 0.95, 12.0, 40.0))
		var room := mq.size.x - 24.0
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var total := float(fs) * (0.34 * SunMark.WIDE + 0.3) + tw
		if total > room:
			fs = maxi(8, int(float(fs) * room / maxf(1.0, total)))
			tw = f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			total = float(fs) * (0.34 * SunMark.WIDE + 0.3) + tw
		var sun_r := float(fs) * 0.34
		var x0 := mq.get_center().x - total * 0.5
		var base := mq.position.y + mq.size.y * 0.5 + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5
		SunMark.paint(_pen, Vector2(x0 + sun_r * SunMark.WIDE * 0.5, mq.get_center().y), sun_r)
		_pen.draw_string(f, Vector2(x0 + sun_r * SunMark.WIDE + float(fs) * 0.3, base), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
		# The entrance: warm light through the doors, a canopy and a step.
		_pen.draw_rect(Rect2(door.position - Vector2(4, 0), door.size + Vector2(8, 0)), Color(UI.GOLD, 0.12))
		_pen.draw_rect(door, Color(UI.GOLD, 0.55))
		_pen.draw_line(Vector2(door.get_center().x, door.position.y), Vector2(door.get_center().x, door.end.y), UI.SIDE, 2.0)
		_pen.draw_rect(Rect2(Vector2(door.position.x - 8.0, door.position.y - 4.0), Vector2(door.size.x + 16.0, 4.0)), UI.TRACK)
		_pen.draw_rect(Rect2(Vector2(door.position.x - 6.0, s.y - 3.0), Vector2(door.size.x + 12.0, 3.0)), UI.RAISED)
		# Round the corners like every other picture card.
		for piece in Geometry2D.clip_polygons(UI.rect_poly(Rect2(Vector2.ZERO, s)), UI.rounded_rect_poly(Rect2(Vector2.ZERO, s), corner)):
			if not Geometry2D.is_polygon_clockwise(piece):
				_pen.tri(piece, bg)   # a clipped corner can be a sliver: Art.tri skips it

	func _draw_feature() -> void:
		## A big card's picture: the game's own scene, full width, its top
		## corners rounded to match the card (the page shows round them).
		var s := size
		match kind:
			"forge":
				# Inside the furnace: gems in rows over a low molten glow.
				_pen.draw_rect(Rect2(Vector2.ZERO, s), UI.INK)
				for k in 12:
					var bh := s.y * 0.05 * float(k + 1)
					_pen.draw_rect(Rect2(Vector2(0, s.y - bh), Vector2(s.x, bh)), Color(UI.RED, 0.02))
				var rows := 3
				var cell := (s.y - 12.0) / float(rows)
				var ncol := int(floor((s.x - 4.0) / cell))
				var x0 := (s.x - cell * float(ncol)) * 0.5
				var seq := [6, 8, 0, 10, 3, 9, 1, 2, 4, 0, 3, 8, 7, 1, 6, 2, 9, 4, 10, 5]
				for r in rows:
					for c in ncol:
						var sym: int = seq[(r * 7 + c * 3) % seq.size()]
						var gc := Vector2(x0 + cell * (float(c) + 0.5), 6.0 + cell * (float(r) + 0.5))
						ForgePage.ForgeGrid.draw_symbol(_pen, sym, 5, gc, cell * 1.05, 1.0, 1.0)
			_:
				# A row of machines under a quiet sun: this game's cabinet in
				# front, two more either side.
				_pen.draw_rect(Rect2(Vector2.ZERO, s), UI.SKY)
				for k in 4:
					_pen.draw_rect(Rect2(Vector2(0, s.y * 0.2 * float(k)), Vector2(s.x, s.y * 0.2)), Color(UI.HAZE, 0.06 * float(k)))
				var sun := Vector2(s.x * 0.5, s.y * 0.42)
				_pen.draw_circle(sun, s.y * 0.5, Color(Art.MUTED_RED, 0.12))
				_pen.draw_circle(sun, s.y * 0.4, Art.MUTED_RED)
				_pen.draw_rect(Rect2(Vector2(0, s.y * 0.88), Vector2(s.x, s.y * 0.12)), UI.FAR)
				var side := s.y * 0.94
				var small := side * 0.78
				for e in [[-0.95, "neon"], [0.95, "vault"]]:
					_pen.draw_set_transform(Vector2(s.x * 0.5 + float(e[0]) * side - small * 0.5, s.y - small), 0.0)
					_thumb(Vector2(small, small), String(e[1]))
				_pen.draw_set_transform(Vector2(s.x * 0.5 - side * 0.5, s.y - side), 0.0)
				_thumb(Vector2(side, side))
				_pen.draw_set_transform(Vector2.ZERO, 0.0)
				_pen.draw_rect(Rect2(Vector2(0, s.y - 3.0), Vector2(s.x, 3.0)), UI.INK)
		_round_top(s, corner)

	func _round_top(s: Vector2, r: float) -> void:
		## Paints the page background into the two top corners.
		for piece in Geometry2D.clip_polygons(UI.rect_poly(Rect2(Vector2.ZERO, s)), UI.rounded_rect_poly(Rect2(Vector2.ZERO, s + Vector2(0, r * 3.0)), r)):
			if not Geometry2D.is_polygon_clockwise(piece):
				_pen.tri(piece, bg)   # a clipped corner can be a sliver: Art.tri skips it

	func _card(at: Vector2, h: float, rot: float, rank: String, red: bool) -> void:
		## A playing card drawn small enough to read: a white face, the rank
		## as a corner index top left with its pip under it (so a card fanned
		## over it never hides the rank), in the suit's colour.
		var w := h * 0.72
		_pen.draw_set_transform(at, rot)
		var r := Rect2(Vector2.ZERO, Vector2(w, h))
		_pen.draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(1.5, 2.0), r.size), w * 0.12), Color(UI.INK, 0.5))
		_pen.draw_colored_polygon(UI.rounded_rect_poly(r, w * 0.12), UI.TEXT)
		var col: Color = UI.ROUL_RED if red else UI.ROUL_BLACK
		var f: Font = UI.SEMI
		var fs := int(maxf(8.0, h * 0.4))
		var rw := f.get_string_size(rank, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ix := w * 0.08
		_pen.draw_string(f, Vector2(ix, h * 0.06 + f.get_ascent(fs) * 0.92), rank, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		var pc := Vector2(ix + rw * 0.5, h * 0.06 + f.get_ascent(fs) + w * 0.2)
		var pr := w * 0.12
		_pip(pc, pr, red, col)
		if h >= 26.0:
			_pip(Vector2(w * 0.62, h * 0.66), w * 0.2, red, col)   # the face's big pip
		_pen.draw_set_transform(Vector2.ZERO, 0.0)

	func _pip(pc: Vector2, pr: float, red: bool, col: Color) -> void:
		if red:
			# A heart: two circles over a point.
			_pen.draw_circle(pc + Vector2(-pr * 0.55, -pr * 0.2), pr * 0.62, col)
			_pen.draw_circle(pc + Vector2(pr * 0.55, -pr * 0.2), pr * 0.62, col)
			_pen.draw_colored_polygon(PackedVector2Array([pc + Vector2(-pr * 1.15, 0), pc + Vector2(pr * 1.15, 0), pc + Vector2(0, pr * 1.2)]), col)
		else:
			# A spade: a point over two circles, and a stem.
			_pen.draw_colored_polygon(PackedVector2Array([pc + Vector2(0, -pr * 1.2), pc + Vector2(pr * 1.15, pr * 0.1), pc + Vector2(-pr * 1.15, pr * 0.1)]), col)
			_pen.draw_circle(pc + Vector2(-pr * 0.55, pr * 0.2), pr * 0.62, col)
			_pen.draw_circle(pc + Vector2(pr * 0.55, pr * 0.2), pr * 0.62, col)
			_pen.draw_colored_polygon(PackedVector2Array([pc + Vector2(0, pr * 0.2), pc + Vector2(pr * 0.4, pr * 1.2), pc + Vector2(-pr * 0.4, pr * 1.2)]), col)

	static func body_col(gid: String) -> Color:
		## A slot cabinet's lacquer: walnut for the classic machines, deep
		## teal for Neon Reef, gunmetal for Iron Vault.
		match gid:
			"neon":
				return UI.FELT_MID.lerp(UI.NEON_TEAL, 0.22)
			"vault":
				return UI.TRACK.lerp(UI.SUB, 0.18)
		return UI.WALNUT_DARK.darkened(0.3)

	func _tile(tr: Rect2) -> void:
		## The small tile under a thumbnail: felt in a walnut rim for the
		## card and dice tables, dark lacquer with a brass edge for the rest.
		var r := minf(10.0, tr.size.y * 0.25)
		if kind in ["roulette", "sicbo", "blackjack", "poker"]:
			_pen.draw_colored_polygon(UI.rounded_rect_poly(tr, r), UI.WALNUT_DARK)
			_pen.done()
			CasinoDecor.felt(self, tr.grow(-2.0), maxf(2.0, r - 2.0))
			_pen.draw_polyline(CasinoGame._top_edge(tr.grow(-0.5), r - 0.5), Color(UI.BRASS_HI, 0.45), 1.0, true)
			return
		_pen.draw_colored_polygon(UI.rounded_rect_poly(tr, r), UI.SIDE)
		_pen.draw_polyline(CasinoGame._top_edge(tr.grow(-1.0), r - 1.0), Color(UI.BRASS_HI, 0.22), 1.0, true)

	func _thumb(s: Vector2, gid := "") -> void:
		## One game's small picture in a box of size s (drawn from 0,0).
		var kd := gid if gid != "" else kind
		match kd:
			"forge":
				# A furnace window: an iron frame, a molten seam, gems inside.
				var fr := Rect2(Vector2(s.x * 0.08, s.y * 0.14), Vector2(s.x * 0.84, s.y * 0.72))
				_pen.draw_rect(fr, UI.SIDE)
				_pen.draw_rect(Rect2(fr.position, Vector2(fr.size.x, 3.0)), UI.RED)
				var inner := fr.grow(-4.0)
				_pen.draw_rect(inner, UI.INK)
				var cw := inner.size.x / 3.0
				var ch := inner.size.y / 2.0
				var gems := [6, 8, 0, 10, 3, 9]
				for gi in 6:
					var gc := inner.position + Vector2(cw * (float(gi % 3) + 0.5), ch * (float(gi / 3) + 0.5))
					ForgePage.ForgeGrid.draw_symbol(_pen, gems[gi], 5, gc, minf(cw, ch) * 1.15, 1.0, 1.0)
			"classic", "neon", "vault":
				# A cabinet: dark lacquer in a brass frame, a neon strip on the
				# topper in the machine's colour, three ivory reels, a brass lever.
				var neon: Color = {"classic": UI.NEON, "neon": UI.NEON_TEAL, "vault": UI.BRASS_HI}[kd]
				var u := minf(s.x, s.y)
				var r := Rect2(Vector2(s.x * 0.16, s.y * 0.08), Vector2(s.x * 0.62, s.y * 0.86))
				_pen.draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(1.5, 2), r.size), u * 0.1), Color(UI.INK, 0.5))
				_pen.draw_colored_polygon(UI.rounded_rect_poly(r, u * 0.1), CasinoArt.body_col(kd))
				_pen.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r, u * 0.1)), UI.BRASS, maxf(1.0, u * 0.03), true)
				_pen.draw_line(r.position + Vector2(u * 0.08, 1.0), Vector2(r.end.x - u * 0.08, r.position.y + 1.0), Color(UI.BRASS_GLINT, 0.5), 1.0, true)
				# The topper's neon strip.
				var ty := r.position.y + s.y * 0.1
				CasinoDecor.neon_line(_pen, PackedVector2Array([Vector2(r.position.x + r.size.x * 0.18, ty), Vector2(r.end.x - r.size.x * 0.18, ty)]), neon, maxf(1.5, u * 0.04))
				# The screen: three ivory reels behind glass.
				var scr := Rect2(r.position + Vector2(r.size.x * 0.1, s.y * 0.2), Vector2(r.size.x * 0.8, s.y * 0.32))
				_pen.draw_rect(scr.grow(1.0), UI.INK)
				var syms: Array = {"classic": ["seven", "sun", "seven"], "neon": ["wild", "bell", "wild"], "vault": ["crown", "bar", "crown"]}[kd]
				var rw := scr.size.x / 3.0
				for i in 3:
					var col := Rect2(Vector2(scr.position.x + rw * float(i) + 0.5, scr.position.y), Vector2(rw - 1.0, scr.size.y))
					_pen.draw_rect(col, UI.IVORY.darkened(0.08))
					_pen.draw_rect(Rect2(col.position, Vector2(col.size.x, col.size.y * 0.22)), Color(UI.INK, 0.45))
					_pen.draw_rect(Rect2(Vector2(col.position.x, col.end.y - col.size.y * 0.22), Vector2(col.size.x, col.size.y * 0.22)), Color(UI.INK, 0.45))
					_pen.draw_circle(col.get_center(), minf(col.size.x, col.size.y) * 0.3, UI.SLOT_COL[syms[i]])
				_pen.draw_line(scr.position + Vector2(1, scr.size.y * 0.3), scr.position + Vector2(scr.size.x * 0.4, 1), Color(UI.TEXT, 0.25), 1.5, true)
				# Button deck and the belly's glow.
				_pen.draw_rect(Rect2(Vector2(r.position.x + r.size.x * 0.08, s.y * 0.6), Vector2(r.size.x * 0.84, s.y * 0.06)), UI.WALNUT)
				_pen.draw_rect(Rect2(Vector2(r.position.x + r.size.x * 0.18, s.y * 0.72), Vector2(r.size.x * 0.64, s.y * 0.13)), Color(neon, 0.22))
				# The lever: brass, with a brass ball.
				_pen.draw_line(Vector2(r.end.x, s.y * 0.5), Vector2(s.x * 0.9, s.y * 0.5), UI.BRASS_LO, maxf(1.5, u * 0.04))
				_pen.draw_line(Vector2(s.x * 0.9, s.y * 0.5), Vector2(s.x * 0.9, s.y * 0.22), UI.BRASS, maxf(1.5, u * 0.04))
				CasinoGame.draw_ball(_pen, Vector2(s.x * 0.9, s.y * 0.19), maxf(2.5, u * 0.075), UI.BRASS_HI)
			"roulette":
				# The wheel from above: walnut bowl, the pocket ring with brass
				# frets, a wooden cone and a brass turret, the ivory ball.
				var c := s * 0.5
				var rad := minf(s.x, s.y) * 0.47
				_pen.draw_circle(c + Vector2(0, rad * 0.04), rad * 1.02, Color(UI.INK, 0.5))
				_pen.draw_circle(c, rad, UI.WALNUT)
				_pen.draw_arc(c, rad * 0.93, PI * 1.05, PI * 1.55, 12, Color(UI.WALNUT_GRAIN, 0.8), maxf(1.0, rad * 0.06), true)
				var pr := rad * 0.8
				for i in 37:
					var a0 := TAU * float(i) / 37.0
					var a1 := TAU * float(i + 1) / 37.0
					var col: Color = UI.ROUL_GREEN if i == 0 else (UI.ROUL_RED if i % 2 == 1 else UI.ROUL_BLACK)
					_pen.draw_colored_polygon(PackedVector2Array([c + Vector2(cos(a0), sin(a0)) * pr * 0.62, c + Vector2(cos(a0), sin(a0)) * pr, c + Vector2(cos(a1), sin(a1)) * pr, c + Vector2(cos(a1), sin(a1)) * pr * 0.62]), col)
				if rad >= 30.0:
					for i in 37:
						var a := TAU * float(i) / 37.0
						_pen.draw_line(c + Vector2(cos(a), sin(a)) * pr * 0.62, c + Vector2(cos(a), sin(a)) * pr, Color(UI.BRASS, 0.7), 1.0, true)
				_pen.draw_arc(c, pr, 0.0, TAU, 48, UI.BRASS, maxf(1.0, rad * 0.04), true)
				_pen.draw_circle(c, pr * 0.62, UI.WALNUT_DARK)
				_pen.draw_circle(c, pr * 0.5, UI.WALNUT)
				_pen.draw_arc(c, pr * 0.5, PI * 1.0, PI * 1.6, 10, Color(UI.WALNUT_GRAIN, 0.9), maxf(1.0, rad * 0.04), true)
				CasinoGame.draw_ball(_pen, c, rad * 0.16, UI.BRASS_HI)
				for k in 4:
					var d := Vector2.from_angle(TAU * float(k) / 4.0 + 0.4)
					_pen.draw_line(c, c + d * rad * 0.34, UI.BRASS, maxf(1.0, rad * 0.05), true)
				CasinoGame.draw_ball(_pen, c + Vector2(cos(-0.7), sin(-0.7)) * pr * 0.82, maxf(1.8, rad * 0.08), UI.IVORY)
			"wheel":
				var c := s * 0.5
				var rad := minf(s.x, s.y) * 0.44
				for i in 8:
					var a0 := TAU * float(i) / 8.0
					var a1 := TAU * float(i + 1) / 8.0
					var pts := PackedVector2Array([c])
					for k in 5:
						var a := lerpf(a0, a1, float(k) / 4.0)
						pts.append(c + Vector2(cos(a), sin(a)) * rad)
					_pen.draw_colored_polygon(pts, UI.CHIP_COL[i % UI.CHIP_COL.size()] if i % 2 == 0 else UI.RAISED)
				if mono:
					# A computer's lobby: the wheel in the page's own teal and
					# cream, so it sits with the icons round it.
					for i in 8:
						var a0 := TAU * float(i) / 8.0
						var a1 := TAU * float(i + 1) / 8.0
						var pts := PackedVector2Array([c])
						for k in 5:
							pts.append(c + Vector2(cos(lerpf(a0, a1, float(k) / 4.0)), sin(lerpf(a0, a1, float(k) / 4.0))) * rad)
						_pen.draw_colored_polygon(pts, UI.sub() if i % 2 == 0 else UI.RAISED)
					_pen.draw_circle(c, rad * 0.24, UI.PANEL)
					_pen.draw_arc(c, rad * 0.24, 0.0, TAU, 16, UI.TEXT, 1.2, true)
					_pen.draw_colored_polygon(PackedVector2Array([c + Vector2(-3.5, -rad - 3), c + Vector2(3.5, -rad - 3), c + Vector2(0, -rad + 5)]), UI.TEXT)
					return
				_pen.draw_arc(c, rad, 0.0, TAU, 40, UI.BRASS, maxf(1.5, rad * 0.08), true)
				_pen.draw_arc(c, rad, PI * 1.05, PI * 1.55, 10, UI.BRASS_GLINT, maxf(1.0, rad * 0.04), true)
				CasinoGame.draw_ball(_pen, c, rad * 0.22, UI.BRASS_HI)
				_pen.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -rad - 3), c + Vector2(4, -rad - 3), c + Vector2(0, -rad + 6)]), UI.RED)
			"crash":
				_pen.draw_rect(Rect2(Vector2(s.x * 0.08, s.y * 0.1), Vector2(s.x * 0.84, s.y * 0.8)), UI.INK)
				for gk in 3:
					var gy := s.y * (0.3 + 0.2 * float(gk))
					_pen.draw_line(Vector2(s.x * 0.1, gy), Vector2(s.x * 0.9, gy), Color(UI.TEXT, 0.07), 1.0)
				var pts2 := PackedVector2Array()
				for k in 12:
					var x := float(k) / 11.0
					pts2.append(Vector2(s.x * (0.14 + 0.72 * x), s.y * (0.82 - 0.62 * x * x)))
				_pen.draw_polyline(pts2, Color(UI.GOLD, 0.25), 6.0, true)
				_pen.draw_polyline(pts2, UI.GOLD, 2.5, true)
				_pen.draw_circle(pts2[pts2.size() - 1], 6.0, Color(UI.RED, 0.25))
				_pen.draw_circle(pts2[pts2.size() - 1], 3.5, UI.RED)
			"plinko":
				for row in 4:
					for k in row + 1:
						_pen.draw_circle(Vector2(s.x * 0.5 + (float(k) - float(row) * 0.5) * s.x * 0.18, s.y * (0.18 + 0.16 * float(row))), 2.5, UI.sub())
				for k in 5:
					_pen.draw_rect(Rect2(Vector2(s.x * (0.1 + 0.165 * float(k)), s.y * 0.82), Vector2(s.x * 0.14, s.y * 0.1)), UI.GOLD if k == 0 or k == 4 else UI.RAISED)
				CasinoGame.draw_ball(_pen, Vector2(s.x * 0.56, s.y * 0.42), 3.5)
			"poker":
				# Three spades fanned out: Q, K, A (the ace on top).
				for i in 3:
					_card(Vector2(s.x * (0.06 + 0.27 * float(i)), s.y * (0.2 - 0.05 * float(i % 2))), s.y * 0.56, -0.16 + 0.16 * float(i), ["Q", "K", "A"][i], false)
			"races":
				for k in 3:
					var y := s.y * (0.25 + 0.25 * float(k))
					_pen.draw_line(Vector2(s.x * 0.06, y + 6), Vector2(s.x * 0.94, y + 6), UI.TRACK, 1.0)
					var x := s.x * (0.25 + 0.2 * float(k))
					RacePage.draw_car(_pen, Vector2(x, y), 0.55, RacePage.car_color(k, k == 2))
				_pen.draw_rect(Rect2(Vector2(s.x * 0.86, s.y * 0.14), Vector2(3, s.y * 0.72)), UI.TEXT)
			"tower":
				# Three columns of boxes, the climbed ones lit, one red cross.
				var bw := s.x * 0.22
				var bh := s.y * 0.15
				for row in 4:
					for k in 3:
						var rr := Rect2(Vector2(s.x * 0.14 + float(k) * (bw + s.x * 0.04), s.y * 0.8 - float(row + 1) * (bh + s.y * 0.04)), Vector2(bw, bh))
						var col: Color = UI.RAISED
						if row < 2 and k == (row + 1) % 3:
							col = UI.GOLD
						elif row == 2 and k == 0:
							col = Color(UI.RED, 0.85)
						_pen.draw_rect(rr, col)
			"sicbo":
				# Three ivory dice on a brass plinth under a glass dome.
				var c := Vector2(s.x * 0.5, s.y * 0.66)
				var dr := minf(s.x, s.y) * 0.42
				var u := minf(s.x, s.y)
				_pen.draw_set_transform(c, 0.0, Vector2(1.0, 0.32))
				_pen.draw_circle(Vector2(0, u * 0.04 / 0.32), dr * 1.08, Color(UI.INK, 0.45))
				_pen.draw_circle(Vector2.ZERO, dr * 1.04, UI.BRASS_LO)
				_pen.draw_circle(Vector2(0, -u * 0.015 / 0.32), dr, UI.BRASS)
				_pen.draw_circle(Vector2(0, -u * 0.015 / 0.32), dr * 0.86, UI.FELT_EDGE)
				_pen.draw_set_transform(Vector2.ZERO, 0.0)
				var ds := u * 0.25
				SicBoPage.draw_die(_pen, c + Vector2(-ds * 0.66, -ds * 0.42), ds, 4, -0.15)
				SicBoPage.draw_die(_pen, c + Vector2(ds * 0.66, -ds * 0.42), ds, 1, 0.12)
				SicBoPage.draw_die(_pen, c + Vector2(0, -ds * 1.3), ds, 6, 0.05)
				# The dome: a faint glass outline with one bright reflection.
				var dc := c + Vector2(0, -u * 0.02)
				_pen.draw_arc(dc, dr, PI, TAU, 28, Color(UI.TEXT, 0.28), maxf(1.0, u * 0.025), true)
				_pen.draw_arc(dc, dr * 0.84, PI * 1.12, PI * 1.38, 10, Color(UI.TEXT, 0.5), maxf(1.0, u * 0.03), true)
			"blackjack":
				# A blackjack: an ace and a king, slightly fanned.
				_card(Vector2(s.x * 0.16, s.y * 0.16), s.y * 0.7, -0.16, "A", false)
				_card(Vector2(s.x * 0.42, s.y * 0.08), s.y * 0.7, 0.14, "K", true)
				if s.y >= 30.0:
					CasinoGame.draw_chip_stack(_pen, Vector2(s.x * 0.8, s.y * 0.8), s.y * 0.11, 3, "", 2)
