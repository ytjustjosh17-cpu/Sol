class_name EarnPage
extends Control
## Earn: the stage. Cash is the star, centred and big, with income an hour
## and net worth on the line under it; one quiet Next row; the tower to tap;
## and a tray of three tiles under it (Level, Boost, Auto taps), each with
## its word, its value and its own bar. Only the one action worth taking is
## filled. Goals and Spend sit at the top left as glyphs; Service shows at
## the top right only when a company needs it. The tower card is pure art:
## only small chips sit on it (per tap, combo, golden sun buffs).
## Wide screens (Kit.wide: phone sideways, tablets): side by side. Cash, the
## Next row, the away card (when it fits) and the tray (as a column of rows)
## on the left; the tower art on the right, never wider than Kit.art_max(),
## and the pair centred on very wide screens.
## The same nodes are moved, never rebuilt, so a combo survives a turn.
## A computer builds its own dashboard from the same nodes (see "desktop").

signal push_page(page: Control)
signal open_tab(i: int)   # the next step line can send you to a tab (main.gd)

const NAV_SPACE := 92.0     # room for the bottom tab bar (a rail needs none)
const TRAY_H := 92.0        # the tray of three tiles under the tower...
const TRAY_SHORT := 80.0    # ...on a short screen...
const TRAY_TINY := 72.0     # ...and a very short one (split screen)
const STRIP_H := TRAY_H     # (old name: the guide and tests read the tray as the strip)
const SHORT_H := 700.0      # under this height: smaller cash, shorter tray
const TINY_H := 520.0       # under this: no Next row either
const CASH_FS := 58         # the cash, Tanker
const CASH_FS_SHORT := 46
const LAND_COL := 340.0     # wide: width of the cash and actions column...
const LAND_COL_MAX := 400.0 # ...growing a little on big screens
const LAND_ROW_H := 56.0    # wide: each action is one row of the tray
const CARD_MAX_TALL := 1.8  # the tower art is never wider than Kit.art_max() or taller than this times its width
const LAND_GAP := 20.0  # sideways, tall: with the 8 under Next, the 28 between groups
const MIN_ROW := 48.0   # the sideways action rows never get shorter (tap targets)
const NEXT_H := 48.0        # the Next row: one quiet panel row, a 48 px tap area
const GAP_LONG_S := 4.0 * 3600.0   # visits usually this far apart: a "long gap" player

var _worth: CountLabel
var _bank_ic: Icon          # Auto deposit is banking: earnings skip the cash
var _worth_font: Font = UI.DISPLAY
var _rate_row: HBoxContainer   # income an hour and net worth, under the cash
var _rate: Label               # "+£307K/h" (or "£512K in bank" while banking)
var _rate2: Label              # "Net worth £12.3M" (or "+£307K/h")
var _cash_cx := -1.0           # the cash is centred on this x (-1: left-aligned at its position)
var _cash_len := -1
var _tasks: HeadBtn
var _card: TowerCard
var _chips: VBoxContainer
var _chip_row: HBoxContainer   # per tap and the combo, side by side
var _per_tap: Label
var _combo: Label
var _buff_row: HBoxContainer
var _frenzy: Label
var _rush: Label
var _hint: Control
var _strip: Panel           # the tray: three tiles upright, a panel of rows sideways
var _service: Button
var _spend: HeadBtn
var _next: Button           # one quiet row under the cash: what to do next
var _next_cap: Label
var _next_l: Label
var _next_chev: Icon
var _next_target := ""
var _next_text := ""
var _away: PanelContainer
var _away_title: Label
var _away_body: Label
var _away_notes: Label
var _away_tip: Label
var _away_sep: ColorRect
var _away_wait: Label
var _away_wait_sub: Label
var _away_btn: Button
var _away_top: HBoxContainer
var _away_wrow: HBoxContainer
var _away_was := false
var _away_stops: HBoxContainer      # C6: what stopped (icon and a few words each)
var _away_stop_l: Array = []        # its two chips: [Icon, Label] pairs
var _away_buy_row: HBoxContainer    # C6: the one best next buy and its Buy button
var _away_buy_l: Label
var _away_buy_sub: Label
var _away_buy_btn: Button
var _away_buy_key := ""
var _away_hid: Array = []           # card rows a very small phone hid to keep the tray on screen
var _away_open_l: Label             # R2: "Or open <company>" under the best buy
var _away_open_id := ""             # R2: the company the buy row offers to open ("" = a plain Buy)
var _away_kept := false             # R2: Claim was tapped: the buy offer stays as a small card until used
var _away_mode := ""
var _away_brief_ms := -10000
var _away_key := ""
var _dirty := false   # Game.changed fires ~10 times a second; redraw at 4 Hz
var _level_btn: Button      # the tray's tiles on a phone; the tiles under the tower on a computer
var _boost_btn: Button
var _auto_btn: Button
var _gaps_n := -1
var _gaps_long := false
var _next_room := true      # the Next row fits (a very short screen drops it)
var side := false   # wide layout: the tower beside the column (the guide reads it)
var _pc_card: PcEarnCard    # 1.7: Buy a PC (a phone: until it is bought), My PC (a computer: always)
var _pc_btn: HeadBtn        # 1.7, phone: the My PC glyph at the top once the PC is yours
var _pc_shown := -1         # what the phone showed last: 0 none, 1 the card, 2 the glyph
var _pc_want := false       # the phone's card is wanted (it shows when the tower keeps PC_MIN_ART)
const MIN_ART := 120.0       # the tower art's least height, so a small screen with the away card still fits
const PC_MIN_ART := 180.0   # the PC card steps aside rather than squeeze the tower under this
# C1 (1.9): one thing at a time. The next system to open shows as a chip on
# the art ("Next: Bank at £50K net worth" over a thin bar) from about a third of the
# way; once it opens, the Next row says its line once ("New").
var _unl_box: PanelContainer
var _unl_l: Label
var _unl_bar: ColorRect
var _unl_fill: ColorRect
var _next_new := ""          # the unlock the Next row is showing ("" for a normal step)
var _glyph_sig := ""         # which top-left glyphs show (they close up when one hides)
const NEXT_H_TWO := 64.0     # the Next row with a two-line New line


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	# Top left: Goals and Spend, each a glyph with its word under it.
	_tasks = HeadBtn.new("list", "Goals")
	_tasks.tooltip_text = "Goals"
	_tasks.pressed.connect(_show_tasks)
	add_child(_tasks)

	# The star: cash to the penny, centred.
	_worth = CountLabel.new(Game.cash_text)
	_worth.name = "CashLabel"   # claimed money flies here (Kit.fly_money)
	_worth.fit_width = Kit.art_max()   # _layout refits it to its column
	_worth.add_theme_font_size_override("font_size", CASH_FS)
	_worth.add_theme_font_override("font", UI.DISPLAY)
	_worth.add_theme_color_override("font_color", UI.TEXT)
	_worth.set_value(Game.cash, true)
	if not Kit.desktop:
		# Follows the cash every frame, so fast tapping glides on smoothly
		# instead of in steps four times a second.
		_worth.source = func() -> float: return Game.cash
	add_child(_worth)
	# Under it: "+£307K/h · Net worth £12.3M". While Auto deposit banks
	# the pay: "[bank] £512K in bank · +£307K/h", and a tap opens the Bank.
	_rate_row = HBoxContainer.new()
	_rate_row.name = "RateLine"
	_rate_row.add_theme_constant_override("separation", 8)
	_rate_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_rate_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rate_row.tooltip_text = "Open the Bank"
	_rate_row.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and Game.banking() and not Kit.dragged and not Kit.stray(_rate_row):
			Kit.tick()
			push_page.emit(Lazy.page(Lazy.BANK_PAGE)))
	Kit.watch(_rate_row)
	add_child(_rate_row)
	# Auto deposit: a small bank icon starts the line while earnings go to
	# the bank, so the cash above staying still reads as meant.
	_bank_ic = Icon.new("bank", UI.TEXT, 18.0)
	_bank_ic.name = "CashBank"
	_bank_ic.visible = false
	_bank_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rate_row.add_child(_bank_ic)
	_rate = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	_rate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rate_row.add_child(_rate)
	_rate2 = UI.label("", UI.FS_SECONDARY, UI.SUB)
	_rate2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rate_row.add_child(_rate2)

	# The next step: one quiet panel row; a tap opens where you can do it.
	_next = Button.new()
	_next.name = "NextStep"
	_next.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "focus", "disabled"]:
		_next.add_theme_stylebox_override(st, UI.box(UI.PANEL, 16))
	_next.add_theme_stylebox_override("pressed", UI.box(UI.PANEL.lerp(UI.RAISED, 0.7), 16))
	_next.pressed.connect(_on_next)
	Kit.press_fx(_next)
	add_child(_next)
	_next_cap = UI.label("Next", UI.FS_CAPTION, UI.SUB)
	_next_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next.add_child(_next_cap)
	_next_l = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	_next_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_l.clip_text = true
	_next_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_next_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next.add_child(_next_l)
	_next_chev = Icon.new("chevron", UI.TEXT, 16.0)
	_next.add_child(_next_chev)
	_next.resized.connect(_fit_next)

	_card = TowerCard.new()
	_card.name = "TowerCard"
	add_child(_card)
	# Chips at the top of the art: per tap and the combo, golden sun buffs,
	# the first-time hint. They let a tap through to the tower.
	_chips = VBoxContainer.new()
	_chips.add_theme_constant_override("separation", 6)
	_chips.position = Vector2(12, 12)
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_chips)
	_chip_row = HBoxContainer.new()
	_chip_row.add_theme_constant_override("separation", 6)
	_chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips.add_child(_chip_row)
	_per_tap = _chip(_chip_row, 15)
	_combo = _chip(_chip_row, 15)
	_combo.get_parent().visible = false
	_buff_row = HBoxContainer.new()
	_buff_row.add_theme_constant_override("separation", 6)
	_buff_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips.add_child(_buff_row)
	_frenzy = _chip(_buff_row, 13)
	_rush = _chip(_buff_row, 13)
	var hl := _chip(_chips, 15)
	hl.text = "Tap the tower"
	_hint = hl.get_parent()
	_build_unlock_chip()

	# 1.3: one tap services every company under 75%. Only shows when needed,
	# outlined: it is a chore, not the screen's main action.
	_service = UI.pill("", Color(0, 0, 0, 0), UI.TEXT, 13, 24)
	UI.paint_outline(_service, UI.TEXT, 24)
	_service.name = "ServiceAll"
	_service.custom_minimum_size = Vector2(0, 48)
	_service.clip_text = true
	_service.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_service.add_theme_constant_override("h_separation", 0)
	_service.visible = false
	_service.pressed.connect(func():
		Kit.tick()
		var n := Game.service_all()
		if n > 0:
			Kit.haptic("success")
			Kit.toast("Serviced %d compan%s" % [n, "y" if n == 1 else "ies"])
			Game.flush_changes()
		else:
			Kit.toast("Not enough cash")
		_refresh())
	Kit.press_fx(_service)
	add_child(_service)

	# 1.3: Spend smart: one tap spends a share of cash on the best buys.
	_spend = HeadBtn.new("coins", "Spend")
	_spend.name = "SpendSmart"
	_spend.tooltip_text = "Spend smart"
	_spend.pressed.connect(_on_spend)
	_hold_opens_settings(_spend)
	add_child(_spend)
	# 1.7: My PC, beside Goals and Spend from the first company (before the
	# PC is bought it opens the buy screen), so a small phone with no room
	# for the Buy a PC card still has a way in.
	_pc_btn = HeadBtn.new("desktop", "My PC")
	_pc_btn.name = "MyPcGlyph"
	_pc_btn.tooltip_text = "My PC"
	_pc_btn.visible = false
	_pc_btn.pressed.connect(func():
		Kit.tick()
		PcRoute.open(self, ""))
	add_child(_pc_btn)

	# 1.3: "While you were away": a card at the top of Earn, never a pop-up.
	# What you earned (already in your cash) is kept apart from what waits
	# to be claimed, so Claim never looks like it collects the earnings.
	_away = PanelContainer.new()
	_away.name = "AwayCard"
	_away.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16, 16, 12))
	_away.visible = false
	add_child(_away)
	# A line that wraps settles a frame after the card is placed: place it
	# again, or the card keeps the tall size and pushes the tray off screen.
	_away.minimum_size_changed.connect(func():
		if _away.visible and not Kit.desktop and absf(_away.size.y - _away.get_combined_minimum_size().y) > 0.5:
			Kit.layout_soon(_layout))
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 2)
	_away.add_child(av)
	# Top: what happened (and "Got it" on the right when nothing waits).
	_away_top = HBoxContainer.new()
	_away_top.add_theme_constant_override("separation", 12)
	av.add_child(_away_top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_away_top.add_child(tv)
	# 1.10: on a phone the notes and the away-limit tip wait behind a tap
	# on the words ("Away 1d 2h ›"), so the card stays three lines.
	tv.mouse_filter = Control.MOUSE_FILTER_STOP
	tv.gui_input.connect(_on_away_words)
	_away_title = _away_line(tv, 15, UI.TEXT, true)
	_away_body = _away_line(tv, 13 if Kit.desktop else 15, UI.SUB if Kit.desktop else UI.TEXT)   # phone: the main news reads first (a3 M15)
	if not Kit.desktop:
		# Two lines before a cut: "£57.9B to your loan" at Extra text.
		_away_body.clip_text = false
		_away_body.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_away_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_away_notes = _away_line(tv, 13, UI.SUB)
	_away_tip = _away_line(tv, 13, UI.SUB)
	_away_sep = ColorRect.new()
	_away_sep.color = UI.RAISED
	_away_sep.custom_minimum_size = Vector2(0, 1)
	_away_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# C6: the briefing: what stopped, then the one best next buy.
	_away_stops = HBoxContainer.new()
	_away_stops.add_theme_constant_override("separation", 12)
	_away_stops.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(_away_stops)
	for i in AwayBrief.MAX_STOPS:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := Icon.new("briefcase", UI.SUB, 16.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(ic)
		var tl := _away_line(cell, UI.FS_CAPTION, UI.SUB)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_away_stops.add_child(cell)
		_away_stop_l.append([cell, ic, tl])
	_away_buy_row = HBoxContainer.new()
	_away_buy_row.add_theme_constant_override("separation", 12)
	av.add_child(_away_buy_row)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 0)
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	_away_buy_row.add_child(bv)
	_away_buy_l = _away_line(bv, 15, UI.TEXT, true)
	_away_buy_sub = _away_line(bv, 13, UI.SUB)
	_away_open_l = _away_line(bv, 13, UI.SUB)
	_away_open_l.visible = false
	_away_open_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long company name wraps (big text, narrow phones)
	_away_open_l.clip_text = false   # clipped and wrapping, it was 1 px high
	_away_open_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_away_buy_btn = UI.pill("Buy", UI.TEXT, UI.INK, 15, 24)
	_away_buy_btn.name = "AwayBuy"
	UI.paint_outline(_away_buy_btn, UI.TEXT, 24)   # Claim stays the card's one filled button
	_away_buy_btn.custom_minimum_size = Vector2(96, 48)
	_away_buy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_away_buy_btn.pressed.connect(_on_away_buy)
	Kit.press_fx(_away_buy_btn)
	_away_buy_row.add_child(_away_buy_btn)
	var sepbox := MarginContainer.new()
	sepbox.add_theme_constant_override("margin_top", 6)
	sepbox.add_theme_constant_override("margin_bottom", 4)
	sepbox.add_child(_away_sep)
	av.add_child(sepbox)
	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 12)
	av.add_child(wr)
	_away_wrow = wr
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 0)
	wv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wr.add_child(wv)
	_away_wait = _away_line(wv, 15, UI.TEXT, true)
	_away_wait_sub = _away_line(wv, 13, UI.SUB)
	_away_btn = UI.pill("", UI.TEXT, UI.INK, 15, 24)
	_away_btn.custom_minimum_size = Vector2(96, 48)
	_away_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_away_btn.pressed.connect(_on_away)
	Kit.press_fx(_away_btn)
	wr.add_child(_away_btn)

	# 1.7: Buy a PC (then My PC on a computer), a card like the away card.
	_pc_card = PcEarnCard.new()
	_pc_card.visible = false
	add_child(_pc_card)
	_pc_card.minimum_size_changed.connect(func():
		if _pc_card.visible and not Kit.desktop:
			Kit.layout_soon(_layout))   # its line wrapped to more (or fewer) lines

	# The tray under the art: three tiles (a panel of rows when sideways).
	_strip = Panel.new()
	_strip.name = "Tray"
	_strip.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_strip.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_strip)
	if Kit.desktop:
		_strip.visible = false
		_build_desk()   # a dashboard: the cash, the tower and its tiles, a column of panels
	else:
		_level_btn = _tile("level", "Level", _on_level_up)
		_boost_btn = _tile("bolt", "Boost ×%d" % int(Game.BOOST_MULT), _on_boost)
		_auto_btn = _tile("cpu", "Auto taps", _on_auto)
		_level_btn.name = "LevelTile"
		_boost_btn.name = "BoostTile"
		_auto_btn.name = "AutoTile"

	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_away_kept = false)   # R2: the kept buy offer lasts until the next visit
	resized.connect(_layout)
	Kit.layout_changed.connect(func(_l: bool): _layout())
	# Game.changed fires about ten times a second: note it and refresh on the
	# 4 Hz timer instead (the cash readout animates on its own in between).
	Game.changed.connect(func(): _dirty = true)
	var t := Timer.new()
	t.wait_time = 0.25
	t.autostart = true
	t.timeout.connect(func():
		if Kit.desktop:
			_desk_upkeep(t.wait_time)   # the log follows the game even while another section shows
		if _dirty:
			_refresh()   # also runs _tick
		else:
			_tick()
		_note_new_shown())
	add_child(t)
	_layout()
	_refresh()


const MORE_MARK := "  ›"
var _away_more := ""   # phone: the notes and tip, shown in a sheet on a tap (1.10)


func _on_away_words(e: InputEvent) -> void:
	if _away_more == "" or not (e is InputEventMouseButton or e is InputEventScreenTouch):
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
		return
	if e.is_pressed():
		return
	accept_event()
	Kit.sheet(_away_title.text.trim_suffix(MORE_MARK), _away_more, [{"text": "OK", "style": "secondary", "call": func(): pass}])


func _away_line(parent: Control, fs: int, col: Color, semi := false) -> Label:
	var l := UI.label("", fs, col, semi)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _chip(parent: Control, fs: int) -> Label:
	## A small solid pill on the art, so its text never sits on lit windows.
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 14, 10, 4))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(pc)
	var l := UI.label("", fs, UI.TEXT, true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(l)
	return l


func _tile(icon: String, title: String, call: Callable) -> StageTile:
	var b := StageTile.new(icon, title)
	b.pressed.connect(call)
	_strip.add_child(b)
	return b


func _refit_cash(w: float) -> void:
	## The big number shrinks to fit its column; a new width needs a refit.
	if is_equal_approx(_worth.fit_width, w):
		return
	_worth.fit_width = w
	_worth.text = ""
	_worth.set_value(Game.cash, true)
	_cash_len = -1


func _bottom() -> float:
	## Room kept free at the foot: the tab bar, or a small gap beside a rail.
	return 16.0 if Kit.rail else NAV_SPACE


func _cash_size(fs: int) -> void:
	## The cash's font size (before any shrink to fit its column).
	if int(_worth.get("_base_size")) == fs and _worth.get_theme_font_size("font_size") <= fs:
		return
	_worth.set("_base_size", fs)
	_worth.add_theme_font_size_override("font_size", fs)
	_worth.text = ""
	_worth.set_value(Game.cash, true)
	_cash_len = -1


func _place_cash() -> void:
	## Centred on _cash_cx, by the width of the figure with every digit an
	## 8: the cash only moves when it gains or loses a digit, never as the
	## digits count up (Tanker's figures are not all one width).
	if _cash_cx < 0.0:
		return
	_cash_len = _worth.text.length()
	var t := _worth.text
	for d in "0123456789":
		t = t.replace(d, "8")
	var fs := _worth.get_theme_font_size("font_size")
	var tw := _worth.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_worth.position.x = roundf(_cash_cx - tw * 0.5)
	_worth.size.x = tw + 8.0


func _process(_d: float) -> void:
	if _cash_cx >= 0.0 and _worth.text.length() != _cash_len:
		_place_cash()


func _layout() -> void:
	if Kit.desktop:
		set_process(false)
		_layout_desk()
		return
	# Side by side on a sideways page that fits two columns, or any short
	# sideways window (no height for the stacked look). Upright pages, even
	# wide tablets, stack: cash, the tower, the tray.
	side = size.x > size.y and (Kit.wide or Kit.short)
	_strip.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16) if side else StyleBoxEmpty.new())
	for b in [_level_btn, _boost_btn, _auto_btn]:
		(b as StageTile).set_row(side)
	if side:
		_layout_land()
		return
	var w := size.x
	var h := size.y
	# One column: the page less its side margins (16 on a phone), never
	# wider than Kit.art_max() and centred on big upright screens.
	var cw := minf(w - Kit.margin() * 2.0, Kit.art_max())
	var x0 := (w - cw) * 0.5
	var short := h < SHORT_H
	var tiny := h < TINY_H
	var fs := CASH_FS_SHORT if short else CASH_FS
	_cash_size(fs)
	_refit_cash(cw - 8.0)
	_next_room = not tiny
	for n in _away_hid:
		(n as Control).visible = true   # tried again each time: there may be room now
	_away_hid.clear()
	var tray_h := TRAY_TINY if tiny else (TRAY_SHORT if short else TRAY_H)
	# Heights first: what sits above the art, then how tall the art may be.
	var cash_h := UI.DISPLAY.get_height(fs)
	var cash_y := 54.0 - roundf(fs * 0.12)
	var rate_y := cash_y + cash_h - roundf(fs * 0.14)
	var top := rate_y + 24.0 + 10.0
	if _next.visible:
		top += _next_h(cw) + 10.0
	var away_h := 0.0
	if _away.visible:
		_place_away(cw)
		# A very small phone at a big text size: the card's extra rows step
		# aside so Level up, Boost and Auto taps stay above the tab bar.
		for n in [_away_stops, _away_open_l, _away_buy_row]:
			if h - _bottom() - tray_h - 10.0 - top - (_away.size.y + 10.0) >= MIN_ART:
				break
			if (n as Control).visible:
				(n as Control).visible = false
				_away_hid.append(n)
				_place_away(cw)
		away_h = _away.size.y + 10.0
	# The PC card only when the tower keeps its room (a short phone at a big
	# text size: it waits, like the Next row on a very short one).
	var pc_h := 0.0
	if _pc_want:
		_place_pc(cw)
		pc_h = _pc_card.height_for(cw) + 10.0   # its words' height (its size can lag while the wrap settles)
	_pc_card.visible = _pc_want and h - _bottom() - tray_h - 10.0 - top - away_h - pc_h >= PC_MIN_ART
	if _pc_card.visible:
		away_h += pc_h
	var room := h - _bottom() - tray_h - 10.0 - top - away_h
	# No room (the away card, or a split screen 400 high): the art gives way,
	# never the tray, whose foot went under the tab bar.
	var ch := maxf(0.0, room)
	_card.visible = ch >= 40.0
	# A very tall screen: the art stops at CARD_MAX_TALL times its width and
	# the whole stack sits in the middle, the tray just under the art.
	var y0 := 0.0
	if ch > cw * CARD_MAX_TALL:
		ch = cw * CARD_MAX_TALL
		y0 = (room - ch) * 0.5
	var gx := _place_glyphs(x0 - 4.0, y0 + 2.0)
	if not _service.visible:
		_spread_glyphs(x0 - 4.0, x0 + cw + 4.0)   # Service needs the right: then they stay packed
	_place_service(maxf(gx + 6.0, x0 + 110.0) if _pc_btn.visible else x0 + 110.0, x0 + cw, y0 + 4.0)
	_worth.position.y = y0 + cash_y
	_worth.size.y = cash_h
	_cash_cx = x0 + cw * 0.5
	_place_cash()
	_rate_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_rate_row.position = Vector2(x0, y0 + rate_y)
	_rate_row.size = Vector2(cw, 24)
	var y := y0 + rate_y + 24.0 + 10.0
	if _next.visible:
		_place_next(Vector2(x0, y), cw)
		y += _next.size.y + 10.0
	if _away.visible:
		_away.position = Vector2(x0, y)
		y += _away.size.y + 10.0
	if _pc_card.visible:
		_pc_card.position = Vector2(x0, y)
		y += pc_h
	_card.position = Vector2(x0, y)
	_card.size = Vector2(cw, ch)
	_strip.position = Vector2(x0, y + ch + 10.0)
	_strip.size = Vector2(cw, tray_h)
	var gap := 8.0
	var tw := (cw - gap * 2.0) / 3.0
	for i in 3:
		var b := [_level_btn, _boost_btn, _auto_btn][i] as StageTile
		b.position = Vector2((tw + gap) * i, 0.0)
		b.size = Vector2(tw, tray_h)
	_set_titles()
	_refresh()


func _layout_land() -> void:
	## The column on the left, the tower on the right, sized from this
	## page's own width and height (a phone held sideways, a tablet...).
	_card.visible = true   # r9: the upright layout can run once at the new size first and hide it (turned on another tab)
	var w := size.x
	var h := size.y
	var bottom := _bottom()
	# Beside a rail the rail is the left gap; with a bottom bar, side margins.
	var lpad := 0.0 if Kit.rail else Kit.margin()
	var rpad := 16.0 if Kit.rail else Kit.margin()
	var room := w - lpad - rpad
	var col := minf(room * 0.45, clampf(room * 0.36, LAND_COL, LAND_COL_MAX))
	var cw := clampf(room - col - 16.0, 160.0, maxf(160.0, Kit.art_max()))
	var x0 := lpad + maxf(0.0, (room - (col + 16.0 + cw)) * 0.5)   # centred when very wide
	_next_room = true
	var fs := CASH_FS_SHORT if h < 560.0 else CASH_FS
	_cash_size(fs)
	_refit_cash(col - 8.0)
	_cash_cx = -1.0   # left-aligned in the column
	var gx := _place_glyphs(x0, 4.0)
	var sleft := maxf(gx + 6.0, x0 + 114.0) if _pc_btn.visible else x0 + 114.0
	_place_service(sleft, x0 + col, 6.0)
	var cash_h := UI.DISPLAY.get_height(fs)
	var cash_y := 50.0 - roundf(fs * 0.12)
	_worth.position = Vector2(x0 + 4, cash_y)
	_worth.size = Vector2(col - 4.0, cash_h)
	var rate_y := cash_y + cash_h - roundf(fs * 0.14)
	_rate_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_rate_row.position = Vector2(x0 + 6, rate_y)
	_rate_row.size = Vector2(col - 6.0, 24)
	var ytop := rate_y + 24.0 + 8.0
	var strip_min := MIN_ROW * 3.0 + 16.0
	var cx := x0 + col + 16.0
	var ctop := 8.0
	if _next.visible:
		if ytop + _next_h(col) + 8.0 + strip_min <= h - bottom:
			_place_next(Vector2(x0, ytop), col)
			ytop += _next.size.y + 8.0
		else:
			# A very short window: the next step tops the tower column, so
			# the three actions keep 48 units each.
			_place_next(Vector2(cx, ctop), cw)
			ctop += _next.size.y + 8.0
	# The away card goes in the column when it fits above the actions (tall
	# screens); otherwise at the top of the tower column, the tower shrinking
	# under it until it is claimed.
	if _away.visible:
		_place_away(col)
		if ytop + _away.size.y + 12.0 + strip_min <= h - bottom:
			_away.position = Vector2(x0, ytop)
			ytop += _away.size.y + 12.0
		else:
			_away.position = Vector2(cx, ctop)
			_place_away(cw)
			ctop += _away.size.y + 8.0
	_pc_card.visible = _pc_want
	if _pc_card.visible:
		# Sized once, at the width it ends up with: trying the column's width
		# first changed its height twice a layout, and each change asked for
		# another layout, for ever (844x390 froze the game).
		if ytop + _pc_card.height_for(col) + 12.0 + strip_min <= h - bottom:
			_place_pc(col)
			_pc_card.position = Vector2(x0, ytop)
			ytop += _pc_card.size.y + 12.0
		else:
			_place_pc(cw)
			_pc_card.position = Vector2(cx, ctop)
			ctop += _pc_card.size.y + 8.0
	# The three actions stacked as rows at the foot of the column.
	var row_h := clampf((h - bottom - ytop - 16.0) / 3.0, MIN_ROW, LAND_ROW_H)
	var strip_h := row_h * 3.0 + 16.0
	# A tall sideways screen (a tablet) has room to spare: the column keeps
	# one group gap between the Next row and the tray and sits in the middle
	# of the height, instead of a hole down the middle of it. Phones held
	# sideways have no spare room, so nothing moves there.
	var spare := h - bottom - strip_h - ytop
	if h >= 560.0 and spare > LAND_GAP * 2.0:   # tablets only (a phone sideways is under 560 tall)
		var dy := roundf((spare - LAND_GAP) * 0.5)
		var moved: Array = [_tasks, _spend, _pc_btn, _service, _worth, _rate_row]
		for n in [_next, _away, _pc_card]:
			if is_equal_approx((n as Control).position.x, x0):   # in the column, not over the tower
				moved.append(n)
		for n in moved:
			(n as Control).position.y += dy
		ytop += dy
		_strip.position = Vector2(x0, ytop + LAND_GAP)
	else:
		_strip.position = Vector2(x0, maxf(ytop, h - bottom - strip_h))
	_strip.size = Vector2(col, strip_h)
	for i in 3:
		var b := [_level_btn, _boost_btn, _auto_btn][i] as StageTile
		b.position = Vector2(8.0, 8.0 + row_h * i)
		b.size = Vector2(col - 16.0, row_h)
	# A very tall card sits at the foot, level with the actions.
	var ch := minf(maxf(120.0, h - ctop - bottom), cw * CARD_MAX_TALL)
	_card.position = Vector2(cx, maxf(ctop, h - bottom - ch))
	_card.size = Vector2(cw, ch)
	if x0 + col - sleft < 96.0:
		# No room beside the glyphs (a small phone held sideways): Service sat
		# on My PC. It goes to the top right of the tower instead.
		_place_service(cx + cw - 170.0, cx + cw - 8.0, _card.position.y + 8.0, true)
	_set_titles()
	_refresh()


func _build_unlock_chip() -> void:
	## C1: "Next: Bank at £50K net worth" and a thin bar under it, on the art with the
	## other chips (it lets taps through to the tower). One goal in view.
	_unl_box = PanelContainer.new()
	_unl_box.name = "UnlockChip"
	_unl_box.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 14, 10, 5))
	_unl_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unl_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_unl_box.visible = false
	_chips.add_child(_unl_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unl_box.add_child(v)
	_unl_l = UI.label("", UI.FS_CAPTION, UI.TEXT, true)
	_unl_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_unl_l)
	_unl_bar = ColorRect.new()
	_unl_bar.color = UI.TRACK
	_unl_bar.custom_minimum_size = Vector2(0, 3)
	_unl_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_unl_bar)
	_unl_fill = ColorRect.new()
	_unl_fill.color = UI.TEXT
	_unl_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unl_bar.add_child(_unl_fill)
	_unl_bar.resized.connect(_fill_unlock_bar)


func _refresh_unlock() -> void:
	## The Next unlock chip: shown from about a third of the way (Game.unlock_next),
	## not while the guide or the away card has the stage.
	var nx: Dictionary = Game.unlock_next()
	var show := not nx.is_empty() and not _guide_on() and not _away.visible
	if _unl_box.visible != show:
		_unl_box.visible = show
	if not show:
		return
	# Say what the number is (1.9 play test): "at £50K net worth", "with 3 companies".
	var t := ("Next: %s at %s net worth" if String(Game.unlock_def(String(nx["id"]))["kind"]) == "worth" else "Next: %s with %s") % [String(nx["name"]), String(nx["need"])]
	if _unl_l.text != t:
		_unl_l.text = t
	_unl_box.tooltip_text = "%d%% of the way" % int(floor(float(nx["progress"]) * 100.0))
	_unl_bar.set_meta("p", float(nx["progress"]))
	_fill_unlock_bar()


func _fill_unlock_bar() -> void:
	var p := float(_unl_bar.get_meta("p", 0.0))
	_unl_fill.size = Vector2(roundf(_unl_bar.size.x * clampf(p, 0.0, 1.0)), 3)


func _place_glyphs(x: float, y: float) -> float:
	## Goals, Spend and My PC at the top left, 54 apart; a hidden one (Goals
	## before it opens, C1) leaves no hole. Returns where the next would go.
	for g in [_tasks, _spend, _pc_btn]:
		(g as Control).position = Vector2(x, y)
		(g as Control).size = Vector2(52, 52)
		if (g as Control).visible:
			x += 54.0
	return x


func _spread_glyphs(left: float, right: float) -> void:
	## Upright phone (1.10.x): the glyphs spread across the column, one at the
	## left, one in the middle, one at the right (two: left and right).
	var shown: Array = []
	for g in [_tasks, _spend, _pc_btn]:
		if (g as Control).visible:
			shown.append(g)
	if shown.size() < 2:
		return
	for i in shown.size():
		(shown[i] as Control).position.x = roundf(left + (right - left - 52.0) * float(i) / float(shown.size() - 1))


func _set_titles() -> void:
	## Boost says how long it lasts where there is room (the sideways rows).
	var bx := int(Game.BOOST_MULT)
	(_boost_btn as StageTile).set_title(("Boost ×%d · %s" % [bx, _dur(Game.BOOST_LEN_S)]) if side else "Boost ×%d" % bx)


static func _dur(s: float) -> String:
	if Kit.desktop:
		return UI.dur(s)   # the one computer style
	if s >= 60.0 and int(s) % 60 == 0:
		return "%d min" % (int(s) / 60)
	return "%d s" % int(s)


func _place_next(at: Vector2, width: float) -> void:
	_next.position = at
	_next.size = Vector2(width, _next_h(width))
	_fit_next()


func _next_h(width: float) -> float:
	## 48, or 64 when a New line needs two lines at this width (C1).
	var two := _next_new != "" and _next_text_w(_next_l.text) > width - 16.0 - UI.REG.get_string_size(_next_cap.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.FS_CAPTION).x - 10.0 - 30.0
	_next_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if two else TextServer.AUTOWRAP_OFF
	_next_l.clip_text = not two
	return NEXT_H_TWO if two else NEXT_H


func _next_text_w(t: String) -> float:
	return _next_l.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, _next_l.get_theme_font_size("font_size")).x


func _fit_next() -> void:
	## "Next" quietly at the left, the step, the chevron at the right edge;
	## long lines end in "...".
	var cw := UI.REG.get_string_size(_next_cap.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.FS_CAPTION).x
	var nh := _next.size.y if _next.size.y > 0.0 else NEXT_H
	_next_cap.position = Vector2(16, 0)
	_next_cap.size = Vector2(cw, nh)
	var x := 16.0 + cw + 10.0
	var chev := 16.0 + 14.0 if _next_chev.visible else 16.0
	_next_l.position = Vector2(x, 0)
	_next_l.size = Vector2(maxf(0.0, _next.size.x - x - chev), nh)
	_next_chev.position = Vector2(_next.size.x - 14.0 - 16.0, (nh - 16.0) * 0.5)
	if not Kit.desktop and _next_l.autowrap_mode == TextServer.AUTOWRAP_OFF and _next_text != "":
		var t := price_kept(_next_text, _next_l.size.x, _next_text_w)
		if _next_l.text != t:
			_next_l.text = t


static func price_kept(txt: String, room: float, width: Callable) -> String:
	## A step too long for the Next row keeps its price, the useful part:
	## "Buy a unit for Ironmere Works · £13K" becomes "Unit for Ironmere
	## Works · £13K", then "Unit for Ironmere W... · £13K".
	if room <= 0.0 or float(width.call(txt)) <= room:
		return txt
	var cut := txt.rfind(" · ")
	if cut < 0:
		return txt
	var head := txt.substr(0, cut)
	var tail := txt.substr(cut)
	if head.begins_with("Buy a unit for "):
		head = "Unit for " + head.substr(15)
	if float(width.call(head + tail)) <= room:
		return head + tail
	while head.length() > 4 and float(width.call(head + "..." + tail)) > room:
		head = head.substr(0, head.length() - 1)
	return head.strip_edges() + "..." + tail


func refresh() -> void:
	## main.gd calls this when the player is back at the PC.
	_refresh()


static func away_body(earned: float, banked: float, repaid := 0.0) -> String:
	## The Away card's line: where the pay went (Auto deposit banks it).
	## A loan that took a big share says so ("+£40.6M earned · £7.9M to your
	## loan"): the pay counted is before the loan's payments (C1).
	if earned < 1.0:
		return ""
	if repaid >= 1.0 and repaid >= earned * 0.1:
		return "+%s earned · %s to your loan" % [Game.money_short(earned), Game.money_short(repaid)]   # the whole payment, even past the pay (cash then fell)
	if banked >= earned - 0.5:
		return "+%s in your bank" % Game.money_short(earned)
	if banked >= 1.0:
		return "+%s · %s in your bank" % [Game.money_short(earned), Game.money_short(banked)]
	return "+%s in your cash" % Game.money_short(earned)


static func rate_text(v: float) -> String:
	## Income an hour, one style everywhere: "+£307K/h".
	return ("+" if v > 0.0 else "") + Game.money_short(v) + "/h"


func _refresh() -> void:
	if _worth == null or not is_visible_in_tree():
		return   # nothing to update while another tab is showing
	_dirty = false
	if Kit.desktop:
		_refresh_desk()
		return
	var cf := UI.caps_font(Game.cash_text(Game.cash))
	if cf != _worth_font:
		# Huge sums ("£3Qi") swap to Switzer, which keeps small letters.
		_worth_font = cf
		_worth.add_theme_font_override("font", cf)
		_worth.text = ""
		_worth.set_value(Game.cash, true)
		_cash_len = -1
	_worth.set_value(Game.cash)
	var bk := Game.banking()
	if bk:
		# Auto deposit: say where the money is going, first (a tap opens the Bank).
		_rate.text = "%s in bank" % Game.money_short(Game.savings())
		_rate2.text = "·  " + rate_text(Game.income_shown_h()) if Game.income_shown_h() > 0.0 else ""
	else:
		_rate.text = rate_text(Game.income_shown_h()) if Game.income_shown_h() > 0.0 else ""
		var wl := Light.worth_line()
		_rate2.text = ("·  " if _rate.text != "" else "") + "%s %s" % [wl[0], Game.money_short(float(wl[1]))]
	_rate.visible = _rate.text != ""
	_rate2.visible = _rate2.text != ""
	_rate_row.mouse_filter = Control.MOUSE_FILTER_STOP if bk else Control.MOUSE_FILTER_IGNORE
	_rate_row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if bk else Control.CURSOR_ARROW
	_bank_ic.visible = bk
	# The guide says it already while it runs, so the chip waits for it to end.
	_hint.visible = Game.taps < 10 and bool(Game.ui.get("guide_done", false)) and not (Game.frenzy_active() or Game.rush_active())
	# A dot only when a reward waits, and not while the guide talks (it
	# shows from the guide's Goals step, which points at it).
	_tasks.set_dot((Game.unclaimed() > 0 or Game.unlock_is_new("goals")) and (not _guide_on() or String(Guide.STEPS[clampi(int(Game.ui.get("guide_step", 0)), 0, Guide.STEPS.size() - 1)][0]) == "goals"))
	_tasks.visible = Game.unlock_open("goals")   # C1: Goals open with the third company
	var worn: Array = Game.needs_service()
	_service.visible = not worn.is_empty()
	if _service.visible:
		var full := "Service · %s" % Game.money_short(Game.service_all_cost())
		_service.text = full if _text_w(_service, full) + 32.0 <= _service_room else full.replace(" · ", "\n")   # it spends money: the price always shows
		_fit_service()
	_spend.visible = not Game.biz.is_empty()
	_refresh_pc()
	_refresh_away()
	_refresh_next()
	_refresh_unlock()
	var sig := "%s%s%s%s" % [_tasks.visible, _spend.visible, _pc_btn.visible, _service.visible]
	if sig != _glyph_sig:
		_glyph_sig = sig
		_layout.call_deferred()   # the glyphs close up (Goals opens, Spend shows)
	_tick()


# ---- next step ---------------------------------------------------------------

func _long_gaps() -> bool:
	## True when visits are usually hours apart (from the visit notes kept on
	## the phone). Worked out again only when a visit is added.
	var vs: Array = Game.visits
	if vs.size() == _gaps_n:
		return _gaps_long
	_gaps_n = vs.size()
	var gaps: Array = []
	for i in range(1, vs.size()):
		var a: Dictionary = vs[i - 1]
		var b: Dictionary = vs[i]
		gaps.append(float(b.get("start", 0.0)) - float(a.get("start", 0.0)) - float(a.get("len", 0.0)))
	gaps.sort()
	_gaps_long = gaps.size() >= 3 and float(gaps[gaps.size() / 2]) >= GAP_LONG_S
	return _gaps_long


func _guide_on() -> bool:
	## The first-time guide is on screen (it marks itself done when it ends).
	return not bool(Game.ui.get("guide_done", false)) and is_inside_tree() and get_tree().get_first_node_in_group("guide") != null


func _note_new_shown() -> void:
	## A New line's time only runs while it is on screen (1.9 play test: one
	## hidden behind a reward or another tab used to run out unseen).
	if not is_visible_in_tree():
		return
	var on := (_dk_next_target.begins_with("unlock:")) if Kit.desktop else (_next.visible and _next_new != "" and _next_new != "night")
	if on:
		Game.unlock_line_ms = Time.get_ticks_msec()


func _refresh_next() -> void:
	## One quiet row: what to do next (Game.next_step). The away card already
	## says what waits, so the row steps aside while it shows.
	# While the first-time guide runs it is the one prompt (a3 M6).
	var show := not _away.visible and not _guide_on() and _next_room
	var txt := ""
	var col := UI.SUB
	var target := ""
	if show:
		var st: Dictionary = Game.next_step()
		var kind := String(st.get("kind", ""))
		txt = claim_words(st)   # "Claim", the game's one word for rewards
		target = String(st.get("target", ""))
		if kind == "wait" and is_inf(float(st.get("wait_s", 0.0))):
			target = ""   # no income yet ("Tap the tower to earn"): nothing to open
		if kind != "hint" and kind != "":
			col = UI.TEXT
		# The x2 income boost runs while you're away: worth starting before a
		# long gap. A quiet line, never a pop-up; a ready step comes first.
		if kind != "ready" and not Game.biz.is_empty() and Game.ibost_ready() and not Game.ibost_active() and _long_gaps():
			txt = "Start ×2 income before you go"
			col = UI.SUB
			target = "business"
		# C1: a system just opened says its line once, here (never a pop-up).
		# A reward to claim still comes first.
		var nw := fresh_unlock()
		if nw != "":   # C4: fresh news shows even while a reward waits (it is still in the claim list)
			txt = unlock_line(nw)
			col = UI.TEXT
			target = "unlock:" + nw
		elif Game.night_offered() and Game.rewards.is_empty():
			txt = Data.NIGHT_LINE   # C5: the Casino night, once, at the first Data.NIGHT_NEED
			col = UI.TEXT
			target = "night"
		show = txt != ""
	var new_id := target.trim_prefix("unlock:") if show and target.begins_with("unlock:") else ("night" if show and target == "night" else "")
	var relayout := show != _next.visible or new_id != _next_new
	if new_id != _next_new:
		_next_new = new_id
		_next_cap.text = "New" if new_id != "" else "Next"
	if show:
		_next_target = target
		_next.mouse_filter = Control.MOUSE_FILTER_STOP if target != "" else Control.MOUSE_FILTER_IGNORE
		_next_chev.visible = target != ""
		_next_l.add_theme_color_override("font_color", col)
		if txt != _next_text:
			_next_text = txt
			_next_l.text = txt
	if relayout:
		_next.visible = show
		_layout()
	elif show:
		_fit_next()


static func fresh_unlock() -> String:
	## The system to announce: Game.unlock_new, except the Bank's "pays
	## interest" line while a loan pauses savings (C12: it would not).
	var nw := Game.unlock_new()
	if nw == "bank" and Game.savings_paused():
		return ""
	return nw


static func unlock_line(id: String) -> String:
	## The New line: the problem, then the answer (Data.UNLOCKS).
	return String(Game.unlock_def(id).get("line", ""))


func _open_unlock(id: String) -> void:
	## Where a New line leads: the Bank, Goals, or Invest's Property.
	Game.unlock_seen(id)
	match String(Game.unlock_def(id).get("go", "")):
		"bank":
			push_page.emit(Lazy.page(Lazy.BANK_PAGE))
		"goals":
			push_page.emit(Lazy.page(Lazy.GOALS_PAGE))
		"property":
			Game.ui["invest_tab"] = 1
			open_tab.emit(2)


func _on_next() -> void:
	var tg := _next_target
	if tg == "":
		return
	if Time.get_ticks_msec() - _away_shut_ms < 450:
		return   # the away card just closed and this line moved up under the finger
	Kit.tick()
	if tg.begins_with("unlock:"):
		_open_unlock(tg.trim_prefix("unlock:"))
		return
	match tg:
		"night":
			if Game.night_start():
				push_page.emit(Lazy.casino_page())
		"goals":
			push_page.emit(Lazy.page(Lazy.GOALS_PAGE))
		"achievements":
			push_page.emit(Lazy.page(Lazy.ACHIEVEMENTS_PAGE))
		"business":
			open_tab.emit(1)
		"office":
			push_page.emit(Lazy.page(Lazy.HEAD_OFFICE_PAGE))
		"bank":
			push_page.emit(Lazy.page(Lazy.BANK_PAGE))
		"rebirth":
			push_page.emit(Lazy.page(Lazy.REBIRTH_PAGE))
		_:
			if Game.biz.has(tg):
				push_page.emit(Lazy.script(Lazy.BUSINESS_DETAIL).new(tg))
			else:
				open_tab.emit(1)


# ---- away card ---------------------------------------------------------------

func _place_away(width: float) -> void:
	_away.size = Vector2(width, 0)
	_away.size = Vector2(width, _away.get_combined_minimum_size().y)


func _place_pc(width: float) -> void:
	_pc_card.size = Vector2(width, _pc_card.height_for(width))


func _refresh_pc() -> void:
	## 1.7: the phone shows the Buy a PC card once there is a company (the
	## first minutes stay about the tower), and the My PC glyph once it is
	## bought; a computer keeps its PC panel. An old save's miner refund
	## shows on the card once (PcEarnCard), never as a pop-up.
	_pc_card.refresh()
	if Kit.desktop:
		return
	_pc_btn.set_dot(PcNews.has_new())   # a download or upload finished: until the app is opened
	# The card: Buy a PC, or the one-time note that old miners were refunded.
	# Never beside the away card (a short phone has no room for both): the
	# refund note waits for Got it there, so it shows once that is gone.
	# (The phone's refund note is in the away card, which always has room.)
	var card := not Game.pc_owned() and Game.unlock_open("pc") and not Game.away_unseen and not _refund_on_away()
	# A very short upright window (split screen) keeps its room for the
	# tower and the tray, as it does with the Next row.
	if size.y < TINY_H and not side:
		card = false
	var glyph := Game.pc_owned() or Game.unlock_open("pc")
	var want := int(card) + 2 * int(glyph)
	if want == _pc_shown:
		return
	_pc_shown = want
	_pc_want = card
	_pc_card.visible = card   # the layout may still hide it (no room)
	_pc_btn.visible = glyph
	_layout.call_deferred()


static func _n(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]


func _waiting_text(cb: Dictionary) -> String:
	## What the claim holds, in a few words: "Day 3 gift, 3 goals, 24 achievements".
	var out: Array = []
	var cal := int(cb.get("calendar", 0))
	if cal == 1:
		for rw in Game.rewards:
			if String(rw.get("key", "")).begins_with("cal:"):
				out.append(String(rw.get("title", "Calendar gift")).get_slice(" · ", 0))
				break
	elif cal > 1:
		out.append(_n(cal, "calendar gift", "calendar gifts"))
	var parts := [["gifts", "gift", "gifts"], ["goals", "goal", "goals"], ["achievements", "achievement", "achievements"],
		["terms", "term", "terms"], ["jobs", "contract", "contracts"], ["season", "season prize", "season prizes"],
		["days", "milestone gift", "milestone gifts"], ["other", "more", "more"]]
	for p in parts:
		var k := int(cb.get(p[0], 0))
		if k > 0:
			out.append(_n(k, p[1], p[2]))
	return ", ".join(out)


func _fit_wait_sub(count: int) -> void:
	## Phone: a list too long for its line becomes a count ("38 rewards"),
	## never cut short.
	await get_tree().process_frame
	if not is_instance_valid(_away_wait_sub) or _away_wait_sub.size.x <= 0.0:
		return
	var l := _away_wait_sub
	var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	if w > l.size.x + 1.0:
		l.text = _n(count, "reward", "rewards")


func _away_notes_lines(a: Dictionary, lines_max := 2) -> String:
	## Short notes, two facts a line at most (one where two don't fit the
	## card's width), `lines_max` lines at most.
	var p: Dictionary = a.get("parts", {})
	var notes: Array = []
	if p.is_empty():
		for s in a.get("notes", []):
			if not String(s).begins_with("Capped"):
				notes.append(String(s))
	else:
		var ex := int(p.get("expansions", 0))
		if ex > 0:
			notes.append(_n(ex, "expansion done", "expansions done"))
		var ms := int(p.get("managers_started", 0))
		if ms > 0:
			notes.append("Managers: %s" % _n(ms, "expansion", "expansions"))
		for k in [["loan_repaid", "Loan repaid"], ["videos", "Videos"], ["dividends", "Dividends"], ["mined", "Mined"], ["staking", "Locked coins"], ["interest", "Interest"], ["deals", "Deals paid"]]:
			var v := float(p.get(k[0], 0.0))
			if v >= 1.0:
				notes.append("%s %s" % [k[1], Game.money_short(v)])
	notes = PcNews.away_notes() + notes   # 1.7: "Camera installed", "Video uploaded" first (the card keeps 2 lines)
	var lr := notes.filter(func(x): return String(x).begins_with("Loan repaid"))
	if not lr.is_empty():
		notes.erase(lr[0])
		notes.push_front(lr[0])   # C1: a loan that took pay is never the note that gets cut
	var room := _notes_room()
	var f: Font = _away_notes.get_theme_font("font")
	var fs: int = _away_notes.get_theme_font_size("font_size")
	var lines: Array = []
	var i := 0
	while i < notes.size() and lines.size() < lines_max:
		var two := "  ·  ".join(notes.slice(i, i + 2))
		if i + 1 < notes.size() and f.get_string_size(two, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= room:
			lines.append(two)
			i += 2
		else:
			lines.append(String(notes[i]))
			i += 1
	return "\n".join(lines)


func _notes_room() -> float:
	## How wide the away card's notes may be: the label's own width once
	## laid out, else the card less its padding and Got it beside them.
	if _away_notes.size.x > 40.0:
		return _away_notes.size.x
	return maxf(80.0, (_away.size.x if _away.size.x > 40.0 else Kit.page_width() - 32.0) - 32.0 - 108.0)


static func cap_words(cap_h: float) -> String:
	## Hours and minutes, never rounded to the hour: "10h 15m" with the tree's
	## quarter hour.
	return UI.dur(roundf(cap_h * 60.0) * 60.0)


static func cap_line(cap_h: float) -> String:
	## "Paid for 8h, the away limit." and, when Head office can raise it,
	## "Head office can raise it to 9h (£100K)." Numbers from the game.
	var t := "Paid for %s, the away limit." % cap_words(cap_h)
	var st: Dictionary = Game.away_steps()
	if float(st.get("next_price", 0.0)) > 0.0:
		t += "\nHead office can raise it to %s (%s)." % [cap_words(float(st["next_hours"])), Game.money_short(float(st["next_price"]))]
	return t


func _refund_on_away() -> bool:
	## A phone: the old miners' refund (once, after the 1.7 update) is told
	## in the away card, the first thing on Earn and always given room, so
	## the smallest phone sees it too. With no time away to report the card
	## shows the refund alone. A computer has it on its PC panel.
	## A very short upright window (split screen) keeps its room for the
	## tower and the tray: the note waits for a bigger one there.
	return not Kit.desktop and Game.pc_refund() > 0.0 and not (size.y < TINY_H and not side)


static func refund_line(amt: float) -> String:
	## Short: the card's lines never wrap (a 320 phone shows it whole).
	return "Miners refunded %s" % Game.money_short(amt)


func _refresh_away() -> void:
	var refund := _refund_on_away()
	var kept_only := _away_kept and not Game.away_unseen and not refund
	var show := Game.away_unseen or refund or kept_only
	var mode := "kept" if kept_only else ("refund" if refund and not Game.away_unseen else "normal")
	var mode_new := mode != _away_mode
	if mode_new:
		_away_mode = mode   # the rows are rewritten for the new card
		_away_hid.clear()
		_away_buy_key = ""
		_away_key = ""
		_away_brief_ms = -10000
	_away_top.visible = not kept_only
	if kept_only:
		# R2: after Claim the buy offer stays, alone, until it is used.
		_away_wrow.visible = false
		_away_sep.get_parent().visible = false
		var rows := _refresh_brief()
		_away_stops.visible = false
		if not (_away_buy_row.visible and _away_buy_btn.visible):
			_away_kept = false   # nothing left to offer (cash spent, or no longer covers it)
			show = false
		elif (rows or mode_new) and show == _away_was:
			_layout()   # only when the rows changed: _layout runs _refresh, which comes back here
	elif refund and not Game.away_unseen:
		var rk := "refund|%s" % Game.money_short(Game.pc_refund())
		if rk != _away_key:
			_away_key = rk
			_away_more = ""
			_away_title.text = "Old miners refunded"
			_away_body.text = "+%s in your cash" % Game.money_short(Game.pc_refund())
			_away_body.visible = true
			_away_notes.visible = false   # (mining's new home: My PC's Crypto Miner; no room for it on the smallest)
			_away_tip.visible = false
			_away_wait.visible = false
			_away_wait_sub.visible = false
			_away_sep.get_parent().visible = false
			_away_stops.visible = false   # the briefing is for a real time away
			_away_buy_row.visible = false
			# Got it under the words (they get the card's whole width, so a
			# narrow sideways column still shows them whole).
			_away_wrow.visible = true
			if _away_btn.get_parent() != _away_wrow:
				_away_btn.get_parent().remove_child(_away_btn)
				_away_wrow.add_child(_away_btn)
			_away_btn.text = "Got it"
			UI.paint_outline(_away_btn, UI.TEXT, 8 if Kit.desktop else 24)
			if show == _away_was:
				_layout()
	elif Game.away_unseen:
		var a: Dictionary = Game.away_summary()
		var p: Dictionary = a.get("parts", {})
		var capped := float(a.get("capped_h", 0.0)) > 0.01
		var away_s := float(a.get("seconds", 0.0))
		var title := "Away %s" % (Light.clk(away_s) if Kit.desktop or away_s >= 3600.0 else UI.dur(away_s))   # C11: "Away 11m", not a clock time
		var cap_h := float(p.get("cap_h", Game.offline_cap_h()))
		if capped and Kit.desktop:
			title += "  ·  paid for %s" % cap_words(cap_h)   # "8h", like "Away 1d 2h" beside it
		var earned := float(a.get("earned", 0.0))
		var body := away_body(earned, float(p.get("banked", 0.0)), float(p.get("loan_repaid", 0.0)))
		var notes := _away_notes_lines(a, 1 if refund else 2)
		if refund:
			# Its own line, first; the notes keep one line (two at most).
			notes = refund_line(Game.pc_refund()) + ("\n" + notes if notes != "" else "")
		# The details sheet has room for every line, not just the card's two.
		var all_notes := _away_notes_lines(a, 99)
		if refund:
			all_notes = refund_line(Game.pc_refund()) + ("\n" + all_notes if all_notes != "" else "")
		var tip := String(a.get("cap_tip", "")) if capped else ""
		var face_tip := ""
		if capped and not Kit.desktop:
			tip = cap_line(cap_h)   # phone: why only 8h paid, and Head office as an offer (a3 M15)
			face_tip = "Paid for %s, the away limit" % cap_words(cap_h)   # C2: said on the card face too
		var cb: Dictionary = a.get("claim", {})
		var count := int(cb.get("count", a.get("count", 0)))
		var total := float(cb.get("total", a.get("rewards", 0.0)))
		var wait := ""
		if count > 0:
			wait = ("Waiting %s" % Game.money_short(total)) if total >= 0.01 else "Waiting: %s" % _n(count, "reward", "rewards")
		var key := "|".join([title, body, all_notes, tip, face_tip, wait, _waiting_text(cb) if count > 0 else "", str(refund)])
		if key != _away_key:
			_away_key = key
			_away_more = "\n".join([all_notes, tip]).strip_edges() if not Kit.desktop else ""
			_away_title.text = title + (MORE_MARK if _away_more != "" else "")
			_away_body.text = body
			_away_body.visible = body != ""
			_away_notes.text = notes
			_away_notes.visible = notes != "" and Kit.desktop
			_away_tip.text = tip if Kit.desktop else face_tip
			_away_tip.visible = (tip != "" and Kit.desktop) or face_tip != ""
			_away_wait.text = wait if count > 0 else ""
			_away_wait.visible = count > 0
			_away_wait_sub.text = _waiting_text(cb) if count > 0 else ""
			_away_wait_sub.visible = count > 0
			if count > 0 and not Kit.desktop:
				_fit_wait_sub.call_deferred(count)
			_away_sep.get_parent().visible = count > 0
			# r6: a main line too long to sit beside Got it ("+£210K earned ·
			# £121K to your loan") takes the width too: Got it goes under.
			var long_body := not Kit.desktop and body != "" and _away_body.get_theme_font("font").get_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, -1, _away_body.get_theme_font_size("font_size")).x > maxf(80.0, (_away.size.x if _away.size.x > 40.0 else Kit.page_width() - 32.0) - 32.0 - 108.0)   # the room beside Got it, not the label's own (no flip-flop)
			_away_wrow.visible = count > 0 or refund or long_body   # the refund's line takes the width: Got it goes under
			# The button sits by what it does: Claim by what waits, Got it
			# beside the news when nothing waits.
			var slot: Control = _away_wrow if count > 0 or refund or long_body else _away_top
			if _away_btn.get_parent() != slot:
				_away_btn.get_parent().remove_child(_away_btn)
				slot.add_child(_away_btn)
			var ar := 8 if Kit.desktop else 24
			if count > 0:
				_away_btn.text = "Claim"
				UI.paint(_away_btn, UI.TEXT, UI.INK, ar)
			else:
				_away_btn.text = "Got it"
				UI.paint_outline(_away_btn, UI.TEXT, ar)
			if show == _away_was:
				_layout()   # the card's height may have changed
		if not _away_was:
			_away_brief_ms = -10000   # the card coming up reads its rows now, so they can't move its button a second later
		if _refresh_brief() and show == _away_was:
			_layout()   # the briefing's rows came or went
		# The calendar gift is in the claim list (and named here), so nothing
		# else needs to show it.
		Game.streak_unseen = []
	if show != _away_was:
		_away_was = show
		_away.visible = show
		_layout()


func _refresh_brief() -> bool:
	## C6: the briefing's two rows, read from the game at most once a second
	## (the best buy weighs every company). True when the rows' size changed.
	var now := Time.get_ticks_msec()
	if now - _away_brief_ms < 1000 and now >= _away_brief_ms and _away_buy_key != "":
		return false
	_away_brief_ms = now
	var stops := AwayBrief.stops()
	var b := AwayBrief.best()
	var sg := AwayBrief.suggest(b)
	var key := AwayBrief.key(stops, b, sg)
	if key == _away_buy_key:
		return false
	_away_buy_key = key
	_away_offer = _offer_of(b)
	_away_hid.clear()   # the rows below say afresh what shows
	_away_stops.visible = not stops.is_empty()
	for i in _away_stop_l.size():
		var cell: Control = _away_stop_l[i][0]
		cell.visible = i < stops.size()
		if i < stops.size():
			(_away_stop_l[i][1] as Icon).kind = String(stops[i]["icon"])
			(_away_stop_l[i][1] as Icon).queue_redraw()
			(_away_stop_l[i][2] as Label).text = String(stops[i]["text"])
	_away_open_id = ""
	_away_open_l.visible = false
	if b.is_empty() and not sg.is_empty():
		# R2: nothing to buy in a company, but cash covers a new one: say so.
		_away_open_id = String(sg["id"])
		_away_buy_row.visible = true
		_away_buy_l.text = String(sg["name"])
		_away_buy_btn.text = "Open"
		_away_buy_btn.visible = true
		_away_buy_sub.text = "New company  ·  %s" % Game.money_short(float(sg["price"]))
		return true
	_away_buy_row.visible = not b.is_empty()
	_away_buy_btn.text = "Buy"
	if not b.is_empty():
		_away_buy_l.text = String(b["name"])
		var can := bool(b["can"])
		_away_buy_btn.visible = can
		var sub := "%s  ·  %s" % [String(b["what"]), Game.money_short(float(b["price"]))]
		if not can:
			sub = "%s  ·  %s" % [String(b["what"]), Game.money_short(float(b["price"]))] + ("  ·  " + String(b["wait"]) if String(b["wait"]) != "" else "")   # no button: the line has the room (r6: it still says what it buys)
		_away_buy_sub.text = sub
		if not sg.is_empty():
			_away_open_l.text = "Or open %s  ·  %s" % [String(sg["name"]), Game.money_short(float(sg["price"]))]
			_away_open_l.visible = true
	return true


var _away_offer := ""   # the buy the row names: what, whose and the price


static func _offer_of(b: Dictionary) -> String:
	return "" if b.is_empty() else "%s|%s|%s" % [b["name"], b["what"], Game.money_short(float(b["price"]))]


func _on_away_buy() -> void:
	## C6: Buy in the briefing: one buy per tap (a quick second tap is the
	## same tap), through Game.buy_best (the buy Smart spend makes).
	if not Light.once(_away_buy_btn) or not (Game.away_unseen or _away_kept):
		return
	Kit.tick()
	_shield(_away_buy_btn)
	if _away_open_id != "":
		_away_kept = false   # the Business tab opens it (its name is the player's to pick)
		_away_buy_key = ""
		_refresh()
		open_tab.emit(1)
		return
	if _away_offer != _offer_of(AwayBrief.best()):
		# The row is read once a second: a buy a moment ago can change the best
		# one. Show it, never buy what the row didn't say.
		_away_buy_key = ""
		_away_brief_ms = -10000
		_refresh()
		Kit.toast("The best buy just changed")
		return
	var got := Game.buy_best()
	if got.is_empty():
		Kit.toast("Not enough cash yet")
	else:
		Kit.haptic("success")
		Kit.toast("Bought: %s" % String(got[0]))
	Game.flush_changes()
	_away_kept = false   # R2: the kept offer is used
	_away_buy_key = ""   # the next best buy now
	_away_brief_ms = -10000
	_refresh()


var _away_shut_ms := -10000   # when the away card closed (see _on_next)


func _shield(b: Button) -> void:
	## r12: the away card closes (or changes) under its own button: the second
	## tap of a double tap on Got it, Claim or Buy landed on what slid there
	## and bought the PC or a company unit. This spot takes no tap for a moment.
	var s := Control.new()
	s.name = "TapShield"
	s.top_level = true
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	var r := b.get_global_rect().grow(8.0)
	add_child(s)
	s.global_position = r.position
	s.size = r.size
	get_tree().create_timer(0.65 if Kit.desktop else 0.45).timeout.connect(func():
		if is_instance_valid(s):
			s.queue_free())


func _on_away() -> void:
	if _refund_on_away():
		Game.pc_refund_seen()   # the card said it (alone, or among the away notes)
		if not Game.away_unseen:
			Kit.tick()
			Game.flush_changes()
			_refresh()
			return
	if not Game.away_unseen:
		return   # already taken: a quick second tap
	_shield(_away_btn)
	_away_shut_ms = Time.get_ticks_msec()
	_guard_tower()
	Kit.tick()
	var from := _away_btn.get_global_rect().get_center()
	Game.away_unseen = false
	# R2: the Buy row stays (alone) after Claim, until it is used.
	var kb := AwayBrief.best()
	_away_kept = (not kb.is_empty() and bool(kb["can"])) or not AwayBrief.suggest(kb).is_empty()
	var got := Game.claim_all()
	if got > 0.0:
		Kit.haptic("success")
		Kit.fly_money(from, got)
	Game.flush_changes()
	_refresh()


func _guard_tower() -> void:
	## C7: the card that closes lets the tower slide up under a double tap on
	## Claim; the tower ignores touches for the same 450 ms the Next row does.
	if Kit.desktop or _card == null or _card.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return
	var keep := _card.mouse_filter
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().create_timer(0.45).timeout.connect(func():
		if is_instance_valid(_card):
			_card.mouse_filter = keep)


# ---- spend smart ---------------------------------------------------------------
# 1.4.x: the first press asks what Spend smart may buy and how much (a
# compact sheet, saved once); after that every press spends at once and a
# toast says what it bought. Hold Spend (a computer: right-click, or the
# gear) to change the settings; Settings has them too.

func _on_spend() -> void:
	if _hold_fired:
		_hold_fired = false   # the release of a long press: the sheet is open
		return
	Kit.tick()
	if not Game.smart_spend_set():
		_spend_settings()
		return
	_do_spend()


func _spend_settings() -> Control:
	## The Smart spend settings as a compact sheet: switches, how much, Save.
	var form: Control = Lazy.script(Lazy.SMART_SPEND_FORM).new(Game.smart_spend, false, false)
	form.custom_minimum_size.x = Kit.sheet_width() - (48.0 if Kit.desktop else 40.0)
	var first := not Game.smart_spend_set()
	return Kit.sheet("Smart spend", "Fastest payback first.", [
		{"text": "Save", "style": "primary", "call": func():
			Game.set_smart_spend(form.value)
			Kit.haptic("success")
			if first:
				Kit.toast("Saved. %s to change." % ("Right-click Spend smart" if Kit.desktop else "Hold Spend"))
			_refresh()},
		{"text": "Close", "style": "plain"}], true, form)


func _do_spend() -> void:
	if Game.smart_spendable() < 1.0:
		# Savings are never spent by themselves: say where the money is.
		Kit.toast("No cash. Withdraw from the bank first" if Game.savings() >= 1.0 else "No cash to spend yet")
		return
	var res = Game.spend_smart_now()
	var got: Array = smart_bought(res)
	if got.is_empty():
		# Say why nothing was bought when the game knows ("Waiting for 2
		# expansions"), else the plain line.
		var why := smart_why(res)
		Kit.toast(why if why != "" else "Nothing worth buying yet")
		return
	Kit.haptic("success")
	Game.flush_changes()
	# A phone toast is one line: at most two parts there ("3 companies, more").
	Kit.toast(Game.smart_summary(got, 4 if Kit.desktop or Kit.wide else 2, Game.smart_gain_h, Game.smart_later_h))
	if not Game.smart_relock.is_empty():
		Kit.toast(relock_text(Game.smart_relock))
	_refresh()


static func relock_text(syms: Array) -> String:
	## Adding to a lock starts it again: said, or coins due soon seem stuck.
	return "%s lock%s started again: %d h" % [syms[0] if syms.size() == 1 else "%d coin" % syms.size(), "" if syms.size() == 1 else "s", int(Data.STAKE_LOCK_H)]


static func smart_bought(res) -> Array:
	## What Spend smart bought: the list itself, or a result's "got" (or
	## "bought") list when the game answers with a Dictionary.
	if res is Array:
		return res
	if res is Dictionary:
		var g = (res as Dictionary).get("got", (res as Dictionary).get("bought", []))
		return g if g is Array else []
	return []


static func smart_why(res = null) -> String:
	## Why Spend smart bought nothing, as the game words it (Game.smart_why,
	## set by the press that bought nothing); a "why" key if a result ever
	## carries one.
	if res is Dictionary and String((res as Dictionary).get("why", "")) != "":
		return String((res as Dictionary).get("why", ""))
	return Game.smart_why


var _hold_fired := false   # a long press opened the settings: ignore its release


func _clear_hold() -> void:
	_hold_fired = false


func _hold_opens_settings(b: Button) -> void:
	## Phone: hold the button half a second to open the settings (no spend).
	## A computer: right-click does the same.
	b.button_down.connect(func():
		var t0 := Time.get_ticks_msec()
		b.set_meta("down_ms", t0)
		get_tree().create_timer(0.5).timeout.connect(func():
			if is_instance_valid(b) and b.is_pressed() and int(b.get_meta("down_ms", 0)) == t0:
				_hold_fired = true
				Kit.haptic("selection")
				_spend_settings()))
	# A hold whose release never presses the button (the finger slid off,
	# or the sheet took it) must not swallow the next real tap.
	b.button_up.connect(func(): _clear_hold.call_deferred())
	b.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_RIGHT:
			b.accept_event()
			if not mb.pressed:
				_spend_settings.call_deferred())   # on release, so the press is over first


var _service_room := 96.0   # how wide Service may be (from Spend to the right edge)
var _service_right := 0.0


func _place_service(left: float, right: float, y: float, on_art := false) -> void:
	## Service sits at the top right, outlined, as wide as its words.
	_service_room = maxf(96.0, right - left)
	_service_right = right
	_service.position.y = y
	UI.paint(_service, UI.PANEL if on_art else Color(0, 0, 0, 0), UI.TEXT, 24, UI.DIM)   # readable over the sun
	_fit_service()


func _fit_service() -> void:
	var w := clampf(_text_w(_service, _service.text) + 32.0, 96.0, _service_room)
	_service.size = Vector2(w, 48)
	_service.position.x = _service_right - w


static func _text_w(b: Button, t: String) -> float:
	## The widest line of t in b's font.
	var w := 0.0
	for line in t.split("\n"):
		w = maxf(w, b.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x)
	return w


func _best() -> String:
	## The one action worth taking now gets the pale fill (the only filled
	## tile): Level up first, then a ready Boost, then a first Auto clicker.
	if Game.level < Data.MAX_LEVEL and Game.can_level_up():
		return "level"
	if Game.boost_ready() and not Game.boost_active() and Game.taps >= 20:
		return "boost"
	if Game.auto_level == 0 and Game.auto_cost() > 0.0 and Game.cash >= Game.auto_cost():
		return "auto"
	return ""


func shown_tap(tv: float = -1.0) -> float:
	## One tap as the chip says it: tap_value with the boost (or Frenzy), no
	## combo. Every "a tap" number on Earn uses this basis.
	if tv < 0.0:
		tv = Game.tap_value()
	return tv * _tap_mult()


func _tap_mult() -> float:
	## The boosts on top of tap_value(), no combo: they add up (Game.tap_boost_x).
	return Game.tap_boost_x()


static func afford(cost: float) -> String:
	## When you can afford it: Game.afford_text (counts tapping too) when
	## there is one, else the income-only estimate.
	if Kit.desktop:
		return Light.eta(cost)   # the same plan, the one computer time style
	return Game.afford_text(cost)


func _tick() -> void:
	if _boost_btn == null or not is_visible_in_tree():
		return
	if Kit.desktop:
		_tick_desk()
		return
	_tick_chips(shown_tap())
	# One readiness language: each tile says its state in words and its own
	# bar; only the single best action is filled (no red: the sun's).
	var best := _best()
	var maxed := Game.level >= Data.MAX_LEVEL
	var lv := _level_btn as StageTile
	if maxed:
		lv.set_state("Level %d" % Game.level, "Max", 1.0, false)
	else:
		var price := Game.money_short(Game.level_cost())
		if side and not Game.can_level_up():
			var wait := afford(Game.level_cost())
			if wait != "":
				price += " · " + wait   # the wide layout's rows have room for when
		# C5: the tile is the next level's price, so it says "Level up", not a level number
		lv.set_state(level_tile_title(side), price, Game.level_progress(), best == "level")
	var bo := _boost_btn as StageTile
	if Game.boost_active():
		bo.set_state("", "On · " + Light.clk(Game.boost_left()), Game.boost_left() / Game.BOOST_LEN_S, false)
	elif Game.boost_ready() and Game.taps < 20:
		bo.set_state("", "Tap first", 1.0, false, true)   # a press only says so (don't waste it before the player knows to tap)
	elif Game.boost_ready():
		bo.set_state("", "Ready", 1.0, best == "boost")
	else:
		bo.set_state("", ("Ready in " if side else "In ") + Light.clk(Game.boost_cooldown_left()), Game.boost_wait_progress(), false, true)
	# Auto clicker: the bar fills towards its price, then towards the next auto tap.
	var au := _auto_btn as StageTile
	if Game.auto_level == 0:
		var cost := Game.auto_cost()
		au.set_state("", Game.money_short(cost), clampf(Game.cash / cost, 0.0, 1.0) if cost > 0.0 else 0.0, best == "auto", Game.cash < cost)
	elif Game.auto_running():
		au.set_state("", auto_rate_text(auto_now(), side), clampf(Game._auto_acc / Game.auto_interval(), 0.0, 1.0), false)
	else:
		au.set_state("", "Paused", 0.0, false, true)


func level_tile_title(wide: bool) -> String:
	## "Level up", and in a wide row what it adds ("Level up · +19% a tap"),
	## from Game.tap_value at the next level (the number paid).
	if not wide:
		return "Level up"
	var now := Game.tap_value()
	if now <= 0.0 or Game.level >= Data.MAX_LEVEL:
		return "Level up"
	var pct := roundi((_tap_at(Game.level + 1) / now - 1.0) * 100.0)
	return "Level up · +%d%% a tap" % pct if pct > 0 else "Level up"


func _tick_chips(shown: float) -> void:
	## The chips on the art: "£246 a tap", the combo once it pays more,
	## golden sun buffs. The tap chip is what a tap pays right now with no
	## combo (boost included): 1.9.2, it counted the combo, which a
	## pause or a buy breaks, so "+£700 a tap" on Level read wrong against
	## it. The combo shows on its own (the tower's counter, the PC's chip).
	var combo := int(_card._combo) if Time.get_ticks_msec() - int(_card._combo_ms) < TowerCard.COMBO_GAP_MS else 0
	var cm := Game.combo_now(combo)
	var st := Game.tap_stack()   # boosts on (no combo): they add up, so the chip says the total
	var pt := Game.money_short(shown) + " a tap" + ((" · " + Game.x_text(st)) if st > 1.0 else "")
	if _per_tap.text != pt:
		_per_tap.text = pt
	var cp := _combo.get_parent() as Control
	# A phone's big combo counter on the tower already says the multiplier; the small chip would sit under it.
	cp.visible = cm > 1.0 and Kit.desktop
	if cp.visible:
		_combo.text = "Combo ×%.1f" % cm
	_frenzy.get_parent().visible = Game.frenzy_active()
	if Game.frenzy_active():
		_frenzy.text = "×%d taps · %s" % [int(Data.FRENZY_MULT), Light.clk(Game.frenzy_until - Game.now())]
	_rush.get_parent().visible = Game.rush_active()
	if Game.rush_active():
		# Rush doubles companies and rent, not dividends: the chip says so.
		_rush.text = "×2 companies, rent · %s" % Light.clk(Game.rush_until - Game.now())
		(_rush.get_parent() as Control).tooltip_text = "Rush: " + Light.rush_text()
	_buff_row.visible = Game.frenzy_active() or Game.rush_active()
	_wrap_buffs()


func _wrap_buffs() -> void:
	## Frenzy and Rush share a line on the art; where that line would run
	## past the art (a narrow phone), Rush takes a line of its own.
	var rc := _rush.get_parent() as Control
	var room := _card.size.x - 24.0
	var row_w := 0.0
	for c in _buff_row.get_children():
		if (c as Control).visible and c != rc:
			row_w += (c as Control).get_combined_minimum_size().x + 6.0
	var own := rc.visible and row_w > 0.0 and row_w + rc.get_combined_minimum_size().x > room
	if own and rc.get_parent() == _buff_row:
		rc.reparent(_chips, false)
		_chips.move_child(rc, _buff_row.get_index() + 1)
	elif not own and rc.get_parent() == _chips:
		rc.reparent(_buff_row, false)


func _show_tasks() -> void:
	Kit.tick()
	push_page.emit(Lazy.page(Lazy.GOALS_PAGE))


func _on_level_up() -> void:
	if Game.level_up():
		Kit.haptic("success")
		_card.celebrate()
		Kit.toast("Level %d · %s a tap" % [Game.level, Game.money_short(shown_tap())], true)
		Game.flush_changes()
		_tick()   # the tile shows the new price at once: a quick second tap must see what it pays
	elif Game.level < Data.MAX_LEVEL:
		Motion.shake(_level_btn)
		var wait := afford(Game.level_cost())
		Kit.toast("Level up needs %s more%s" % [Game.money_short(Game.level_cost() - Game.cash), (" · " + wait) if wait != "" else ""])


static func auto_rate_text(rate: float, long := false) -> String:
	## "3 taps a second" (long) or "3 /s" for the small tile; the number is the
	## one the game pays (Data.AUTO_LEVELS).
	var n := ("%d" % int(rate)) if is_equal_approx(rate, roundf(rate)) else ("%.1f" % rate)
	if long:
		return "%s tap%s a second" % [n, "" if is_equal_approx(rate, 1.0) else "s"]
	return "%s /s" % n


static func share_text(share: float) -> String:
	if is_equal_approx(share, 0.5):
		return "half"
	return "%d%% of" % int(round(share * 100.0))


static func auto_now() -> float:
	## The auto clicker's live rate (W2: it can slow while taps run hot).
	return Game.auto_rate_now()


static func auto_name() -> String:
	## One name per platform, the one on its button (a3 M14): a phone's
	## strip says "Auto taps", a computer's "Auto clicker".
	return "Auto clicker" if Kit.desktop else "Auto taps"


static func idle_words(span: String) -> String:
	## What the auto clicker does with nobody tapping: stops, or (Keep
	## clicking while idle) slows to Data.AUTO_IDLE_RATE: "a tap every 4 s".
	if Game.auto_idle_on():
		return "After %s with no taps: a tap every %d s." % [span, int(round(1.0 / Data.AUTO_IDLE_RATE))]
	return "Stops after %s with no taps." % span


func _on_auto() -> void:
	Kit.tick()
	var lv := Game.auto_level
	var maxed := Game.auto_cost() <= 0.0
	var idle_t := UI.dur(Data.AUTO_IDLE_S) if Kit.desktop else "%d min" % int(Data.AUTO_IDLE_S / 60.0)
	var body := "Each auto tap: %s a tap.\n%s" % [share_text(Data.AUTO_TAP_SHARE), idle_words(idle_t)]
	if lv > 0:
		body += "\nNow: level %d, %s" % [lv, auto_rate_text(auto_now(), true)]
	var actions: Array = []
	if not maxed:
		var nxt: Array = Data.AUTO_LEVELS[lv]
		body += "\nNext: %s" % auto_rate_text(float(nxt[1]), true)
		actions.append(Kit.buy_action(float(nxt[0]), func():
			if Game.buy_auto():
				Kit.haptic("success")
				Kit.sound("buy")
				Kit.toast("%s · Level %d" % [auto_name(), Game.auto_level], true)
				Game.flush_changes()
				_tick(), "Upgrade" if lv > 0 else "Buy"))
	else:
		body += "\nMax level"
	actions.append({"text": "Close", "style": "plain"})
	Kit.sheet(auto_name(), body, actions)


func _on_boost() -> void:
	if Game.boost_ready() and Game.taps < 20:
		# Don't waste the boost before the player knows to tap.
		Motion.shake(_boost_btn)
		Kit.toast("Click the tower first" if Kit.desktop else "Tap the tower first")
		return
	if Game.start_boost():
		Kit.haptic("medium")   # no bounce: Boost is pressed again every hour
	else:
		Motion.shake(_boost_btn)
	_tick()


# ---- desktop (Kit.desktop) -------------------------------------------------------
# "One Earn": cash is the hero. On the left the cash in big Tanker where the
# page title would be, income an hour under it (with Auto deposit: where the
# money goes), the page's actions at the right of that row; then the tower
# with its chips (per tap, combo, golden sun buffs) and a row of three tiles
# under it (Level, Boost, Auto clicker: the whole tile is the button, only
# the best one filled). On the right one column of panels that ends where
# the tower does: the next step (or the away card), the daily gift, rewards
# to claim, today's goals and Recent with this session's takings. The status
# bar hides its cash on Earn (main.gd), so there is one cash figure. One
# arrangement at every size; Space taps the tower (key_tap). Phones never
# build any of this.

const DESK_RCOL_MIN := 320.0
const DESK_RCOL_MAX := 400.0
const DESK_LOG_ROWS := 3     # Recent keeps at least this many lines
const DESK_TOP := 12.0       # the hero and the column start this far under the status bar
const DESK_HERO_MIN := 280.0   # the hero column's least width before the right column gives
const DESK_RCOL_TIGHT := 280.0  # the right column's least width when it must give
const DESK_KEYS_W := 600.0      # the hero's width the Keys hint needs to show
const DESK_GEAR_W := 420.0      # ... and the gear beside Spend smart
const DESK_CASH_MIN := 150.0    # the cash's least room beside the actions (else they go under it)
const DESK_TILES_ROW_W := 540.0 # the hero's width three tiles need side by side (else they stack)

var _dk_head: HBoxContainer   # the page's actions, at the right of the cash row
var _dk_spend: Button
var _dk_spend_set: Button   # the gear beside Spend smart
var _dk_service: Button
var _dk_keys_btn: Button
var _dk_gear_room := true   # false: the hero is too narrow for the gear (a side pane open)
var _dk_rate_row: HBoxContainer
var _dk_rate_sub: Label
var _dk_bank_l: Label
var _dk_combo: Label        # the combo chip on the art
var _dk_rcol: ScrollContainer
var _dk_rbox: VBoxContainer
var _dk_tiles: BoxContainer   # a row of three, or one a row in a narrow column
var _dk_level: Control   # EarnDesk.Tile
var _dk_boost: Control   # EarnDesk.Tile
var _dk_auto: Control   # EarnDesk.Tile
var _dk_next: Control   # EarnDesk.NextCard
var _dk_next_target := ""
var _dk_gift: Control   # EarnDesk.GiftPanel
var _dk_claims: ClaimList
var _dk_goals: Control   # EarnDesk.GoalsPanel
var _dk_log: Control   # EarnDesk.EventLog
var _dk_cash_fs := 0
# The log's bookkeeping (this session only, nothing saved).
var _dk_earned := -1.0      # total_earned when the last income line was written
var _dk_known := 0.0        # earned since then on lines of their own (taps, auto, dividends, claims)
var _dk_income_t := 0.0     # seconds of play since the last income line
var _dk_keys := {}          # rewards waiting: key -> [title, amount]
var _dk_frenzy := false
var _dk_rush := false
const DESK_INCOME_S := 60.0
var _dk_back_ms := -100000   # when the player came back to the PC (the waking click)
const DESK_WAKE_MS := 600


func _dk_waking() -> bool:
	## The click that brings the player back lands on what is under the
	## mouse: it must not buy a level, the auto clicker or a service, or
	## start the hourly Boost. (A tower tap may pass.)
	return Time.get_ticks_msec() - _dk_back_ms < DESK_WAKE_MS


static func _ed() -> Script:
	## EarnDesk by path: only a computer compiles it.
	return Lazy.script(Lazy.EARN_DESK)


func _build_desk() -> void:
	side = true   # the guide floats its card on the tower, as in the wide layout
	for n in [_tasks, _next, _spend, _service, _pc_btn]:
		(n as CanvasItem).visible = false
	# The hero: cash to the penny, where the page title would be. It reads the
	# cash every frame, so fast clicking glides on as on a phone.
	_worth.source = func() -> float: return Game.cash
	_worth.mouse_filter = Control.MOUSE_FILTER_PASS
	_worth.tooltip_text = "Cash: what you can spend now"
	(_hint.get_child(0) as Label).text = "Click the tower or press Space"
	# Income an hour under it, in words; with Auto deposit, where it goes.
	_rate_row.visible = false
	_dk_rate_row = HBoxContainer.new()
	_dk_rate_row.name = "RateLine"
	_dk_rate_row.add_theme_constant_override("separation", 8)
	_dk_rate_row.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_dk_rate_row)
	var fig := UI.label("", Kit.fs_body() + 4, UI.TEXT, true)   # desktop-ok (the PC rate figure)
	fig.name = "Figure"
	fig.mouse_filter = Control.MOUSE_FILTER_PASS
	_dk_rate_row.add_child(fig)
	_dk_rate_sub = UI.label("income", Kit.fs_body(), _ed().sub())
	_dk_rate_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_rate_row.add_child(_dk_rate_sub)
	_bank_ic.reparent(_dk_rate_row)
	_bank_ic.set_style(UI.TEXT)
	_bank_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bank_ic.mouse_filter = Control.MOUSE_FILTER_PASS
	_bank_ic.tooltip_text = Lazy.script(Lazy.DESK_TOP_BAR).BANK_TIP
	_dk_bank_l = UI.label("", Kit.fs_body(), _ed().sub())
	_dk_bank_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_bank_l.mouse_filter = Control.MOUSE_FILTER_PASS
	_dk_bank_l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_dk_bank_l.tooltip_text = "Earnings go to the bank. Click for Bank"
	_dk_bank_l.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and Game.banking() and not Kit.stray(_dk_bank_l):
			_dk_go("bank"))
	Kit.watch(_dk_bank_l)
	_dk_rate_row.add_child(_dk_bank_l)
	# The page's actions at the right of the cash row.
	_dk_head = HBoxContainer.new()
	_dk_head.name = "DeskActions"
	_dk_head.add_theme_constant_override("separation", 8)
	_dk_head.alignment = BoxContainer.ALIGNMENT_END
	_dk_head.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_dk_head)
	_dk_keys_btn = DeskUI.button("Keys  F1", "plain", "Every key (F1 or ?). Space taps the tower")
	_dk_keys_btn.name = "AllKeys"
	_dk_keys_btn.focus_mode = Control.FOCUS_NONE
	_dk_keys_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_keys_btn.pressed.connect(func():
		Kit.tick()
		Lazy.script(Lazy.DESK_KEYS).open_sheet())
	_dk_head.add_child(_dk_keys_btn)
	_dk_service = DeskUI.button("Service", "secondary")
	_dk_service.name = "ServiceAll"
	_dk_service.focus_mode = Control.FOCUS_NONE
	_dk_service.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_service.visible = false
	_dk_service.pressed.connect(_on_service_desk)
	_dk_head.add_child(_dk_service)
	_dk_spend = DeskUI.button("Spend smart", "secondary",
		"Spends cash on the buys that pay back fastest. Right-click to set up.")
	_dk_spend.name = "SpendSmart"
	_dk_spend.focus_mode = Control.FOCUS_NONE
	_dk_spend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_spend.pressed.connect(_on_spend)
	_hold_opens_settings(_dk_spend)
	_dk_head.add_child(_dk_spend)
	# The gear beside it: what Spend smart may buy and how much.
	_dk_spend_set = DeskUI.icon_button("gear", "Smart spend settings", Kit.ctrl_h())
	_dk_spend_set.name = "SpendSettings"
	_dk_spend_set.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_spend_set.pressed.connect(func():
		Kit.tick()
		_spend_settings())
	_dk_head.add_child(_dk_spend_set)
	# Chips on the art: per tap and the combo (their tooltips carry the
	# working), then the golden sun buffs. A click on a chip still taps the
	# tower (the chips pass the click on).
	_dk_combo = _combo
	for c in [_per_tap.get_parent(), _dk_combo.get_parent()]:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	# The three tiles under the tower.
	_dk_tiles = BoxContainer.new()
	_dk_tiles.name = "DeskTiles"
	_dk_tiles.add_theme_constant_override("separation", 12)
	_dk_tiles.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_dk_tiles)
	_dk_level = _ed().Tile.new("level", "Level")
	_dk_level.name = "LevelTile"
	_dk_boost = _ed().Tile.new("bolt", "Boost")
	_dk_boost.name = "BoostTile"
	_dk_auto = _ed().Tile.new("cpu", "Auto clicker")
	_dk_auto.name = "AutoTile"
	for t in [_dk_level, _dk_boost, _dk_auto]:
		_dk_tiles.add_child(t)
	_level_btn = _dk_level
	_boost_btn = _dk_boost
	_auto_btn = _dk_auto
	_level_btn.pressed.connect(_on_level_desk)
	_boost_btn.pressed.connect(_on_boost_desk)
	_auto_btn.pressed.connect(_on_auto_desk)
	# The right column: panels in a scroll (a short window scrolls it).
	_dk_rcol = ScrollContainer.new()
	_dk_rcol.name = "DeskPanels"
	_dk_rcol.scroll_deadzone = 10
	_dk_rcol.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_dk_rcol)
	_dk_rbox = VBoxContainer.new()
	_dk_rbox.add_theme_constant_override("separation", 12)
	_dk_rbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dk_rcol.add_child(_dk_rbox)
	# The next step first; the away card takes its place while it shows.
	_dk_next = _ed().NextCard.new()
	_dk_next.pressed.connect(_on_next_desk)
	_dk_rbox.add_child(_dk_next)
	var sb := UI.box(UI.PANEL, Kit.radius(), 16, 14)
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_EDGE
	_away.add_theme_stylebox_override("panel", sb)
	_away_btn.custom_minimum_size = Vector2(88, Kit.ctrl_h())
	_away_btn.add_theme_font_size_override("font_size", Kit.fs_body())
	_away_title.add_theme_font_size_override("font_size", Kit.fs_section())
	for l in [_away_body, _away_notes, _away_tip, _away_wait_sub]:
		(l as Label).add_theme_font_size_override("font_size", Kit.fs_secondary())
	_away_wait.add_theme_font_size_override("font_size", Kit.fs_body())
	# What waits ("3 goals, 48 achievements, 1 season prize") wraps, never cut.
	_away_wait_sub.clip_text = false
	_away_wait_sub.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_away_wait_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Buy in the briefing: the same compact control as Claim.
	_away_buy_btn.custom_minimum_size = Vector2(88, Kit.ctrl_h())
	_away_buy_btn.add_theme_font_size_override("font_size", Kit.fs_body())
	UI.paint_outline(_away_buy_btn, UI.TEXT, 8)
	_away_sep.color = UI.DESK_LINE
	remove_child(_away)
	_dk_rbox.add_child(_away)
	remove_child(_pc_card)
	_dk_rbox.add_child(_pc_card)
	_pc_card.visible = true
	# The daily gift, rewards to claim (the gift claims in its own panel),
	# today's goals, then Recent in the room the column has left.
	_dk_gift = _ed().GiftPanel.new()
	_dk_rbox.add_child(_dk_gift)
	_dk_claims = EarnClaims.new()
	_dk_rbox.add_child(_dk_claims)
	_dk_goals = _ed().GoalsPanel.new()
	_dk_rbox.add_child(_dk_goals)
	_dk_log = _ed().EventLog.new()
	_dk_log.name = "RecentLog"
	_dk_rbox.add_child(_dk_log)
	_dk_hooks()


func _dk_cash_size(h: float) -> int:
	## The hero's size from the page's height: 76 on a 1080p screen, 60 at
	## 768, 46 on a short window.
	if h >= 900.0:
		return 76
	if h >= 740.0:
		return 60
	return 46


func _layout_desk() -> void:
	# The shared edges (Kit.desk_sides): the gutter on the left whether or
	# not the inspector is open, so the page never shifts when it opens.
	var sides := Kit.desk_sides(size.x)
	var m := sides.x
	var w := size.x - sides.y + m   # the content's width plus a gutter each side (the maths below)
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var bot := h - 24.0
	var rw := clampf(w * 0.3, DESK_RCOL_MIN, DESK_RCOL_MAX)
	var gap := 16.0
	var avail := w - m * 2.0 - gap
	if avail - rw < DESK_HERO_MIN:
		rw = maxf(DESK_RCOL_TIGHT, avail - DESK_HERO_MIN)   # a side pane open on a small window: the column gives a little, never runs under the pane
	var cw := maxf(60.0, avail - rw)
	# The hero row: the cash on the left, the actions on the right.
	var fs := _dk_cash_size(h + Kit.TOPBAR_H)
	if fs != _dk_cash_fs:
		_dk_cash_fs = fs
		_worth.add_theme_font_size_override("font_size", fs)
		_worth.set("_base_size", fs)   # CountLabel shrinks from this size when a long figure needs it
		_worth.text = ""
		_worth.set_value(Game.cash, true)
	var cash_h := UI.DISPLAY.get_height(fs)
	# A narrow hero (a side pane open): the Keys hint goes first (F1 still
	# works), then the gear (right-click Spend smart sets it up), so the cash
	# keeps its room. Narrower still, the actions take a line of their own.
	_dk_keys_btn.visible = cw >= DESK_KEYS_W
	_dk_gear_room = cw >= DESK_GEAR_W
	_dk_spend_set.visible = _dk_spend.visible and _dk_gear_room
	var hw := _dk_head.get_combined_minimum_size()
	var head_below := cw - hw.x - 24.0 < DESK_CASH_MIN
	_refit_cash(maxf(60.0, cw - 8.0) if head_below else cw - hw.x - 24.0)
	# Tanker sits low in its line box: pull the figure up so its caps line
	# up with the column's first panel.
	var cy := DESK_TOP - roundf(fs * 0.12)
	_worth.position = Vector2(m - roundf(fs * 0.03), cy)
	_worth.size = Vector2(cw - (0.0 if head_below else hw.x + 16.0), cash_h)
	var ry := cy + cash_h - roundf(fs * 0.16)
	if WebHost.on():
		ry = cy + cash_h + 2.0   # 1.9.3: the web's Inter has a deeper comma than Tanker: keep the whole line clear
	var rh := _dk_rate_row.get_combined_minimum_size().y
	_dk_rate_row.position = Vector2(m, ry)
	_dk_rate_row.size = Vector2(cw, rh)
	var top := ry + rh + 16.0
	if head_below:
		_dk_head.alignment = BoxContainer.ALIGNMENT_BEGIN
		_dk_head.position = Vector2(m, ry + rh + 8.0)
		_dk_head.size = Vector2(cw, hw.y)
		top += hw.y + 8.0
	else:
		_dk_head.alignment = BoxContainer.ALIGNMENT_END
		_dk_head.position = Vector2(m + cw - hw.x, DESK_TOP + maxf(0.0, (cash_h * 0.78 - hw.y) * 0.5))
		_dk_head.size = hw
	# The tower, then the tiles at the foot: side by side, or one a row when
	# the column is too narrow for three titles.
	var stack := cw < DESK_TILES_ROW_W
	var tgap := float(_dk_tiles.get_theme_constant("separation"))
	for t in [_dk_level, _dk_boost, _dk_auto]:
		t.set_stacked(stack)
	_dk_tiles.vertical = stack
	var th := float(_ed().Tile.H_STACKED * 3) + tgap * 2.0 if stack else float(_ed().Tile.H)
	_dk_tiles.position = Vector2(m, bot - th)
	_dk_tiles.size = Vector2(cw, th)
	_card.position = Vector2(m, top)
	_card.size = Vector2(cw, maxf(120.0, bot - th - 12.0 - top))
	# The right column runs from the top to the tiles' foot; Recent takes what is left.
	_dk_rcol.position = Vector2(m + cw + gap, DESK_TOP)
	_dk_rcol.size = Vector2(rw, bot - DESK_TOP)
	# Today's goals: three rows, one on a short window, none on a very short one.
	_dk_goals.set_shown(3 if h + Kit.TOPBAR_H >= 760.0 else (1 if h + Kit.TOPBAR_H >= 690.0 else 0))
	_dk_goals.visible = _dk_goals.shown > 0 and Game.unlock_open("goals")   # C1
	_fit_rcol()


func _fit_rcol() -> void:
	## Share the right column's height so it ends where the tower does: the
	## panels above at their own height; Recent takes the rest (at least
	## DESK_LOG_ROWS lines). When the panels above already fill it (the away
	## card, a long To claim), the column scrolls and Recent sits at its
	## smallest at the end.
	if _dk_log == null or _dk_rcol.size.y < 10.0:
		return
	var sep := float(_dk_rbox.get_theme_constant("separation"))
	var used := 0.0
	for c in _dk_rbox.get_children():
		var cc := c as Control
		if cc == null or not cc.visible or cc == _dk_log:
			continue
		used += cc.get_combined_minimum_size().y + sep
	var room := _dk_rcol.size.y - used   # for Recent
	var want := floorf(maxf(_dk_log.height_for(DESK_LOG_ROWS), room))
	if absf(_dk_log.custom_minimum_size.y - want) >= 1.0:
		_dk_log.custom_minimum_size.y = want


func key_tap(event: InputEvent = null) -> float:
	## Desktop: Space taps the tower (main.gd sends the key here while Earn
	## shows). Through TowerCard.key_tap and Game.key_tap: a held key (echo)
	## pays nothing and lights nothing; the combo counts fresh presses only.
	if event == null:
		var k := InputEventKey.new()   # an old caller with no event: main has already checked it is a fresh press
		k.keycode = KEY_SPACE
		k.pressed = true
		event = k
	if _card == null:
		return 0.0
	return _card.key_tap(event)


func _refresh_desk() -> void:
	_hint.visible = Game.taps < 10 and bool(Game.ui.get("guide_done", false)) and not (Game.frenzy_active() or Game.rush_active())
	var cf := UI.caps_font(Game.cash_text(Game.cash))
	if cf != _worth_font:
		_worth_font = cf   # huge sums ("£3Qi") swap to Switzer, which keeps small letters
		_worth.add_theme_font_override("font", cf)
		_worth.text = ""
		_worth.set_value(Game.cash, true)
	var worn: Array = Game.needs_service()
	var was_service := _dk_service.visible
	_dk_service.visible = not worn.is_empty()
	if _dk_service.visible:
		_dk_service.text = "Service · %s" % Game.money_short(Game.service_all_cost())
		_dk_service.tooltip_text = "Services %d compan%s, as far as your cash goes" % [
			worn.size(), "y" if worn.size() == 1 else "ies"]
	var was_spend := _dk_spend.visible
	_dk_spend.visible = not Game.biz.is_empty()
	_dk_spend_set.visible = _dk_spend.visible and _dk_gear_room
	if was_service != _dk_service.visible or was_spend != _dk_spend.visible:
		_layout_desk.call_deferred()   # the actions changed width: the cash gets the rest
	_refresh_rate_desk()
	_refresh_away()
	_pc_card.refresh()
	_refresh_next_desk()
	_refresh_unlock()
	if _dk_gift.visible != Game.unlock_open("goals"):
		_dk_gift.visible = Game.unlock_open("goals")   # C1: the calendar opens with Goals
		_fit_rcol.call_deferred()
	_dk_gift.refresh()
	if _dk_goals.visible != (_dk_goals.shown > 0 and Game.unlock_open("goals")):
		_layout_desk.call_deferred()   # C1: today's goals join Earn when Goals open
	_dk_goals.refresh()
	_tick_desk()


func _refresh_rate_desk() -> void:
	## "+£307K/h income"; with Auto deposit also "[bank] £512K in
	## bank, cash stays put" (a click opens the Bank).
	var fig := _dk_rate_row.get_node("Figure") as Label
	var t := UI.per_h(Game.income_shown_h(), true) if Game.income_shown_h() > 0.0 else UI.per_h(0.0)
	if fig.text != t:
		fig.text = t
	fig.tooltip_text = Lazy.script(Lazy.DESK_TOP_BAR).income_tip()
	var bk := Game.banking()
	_bank_ic.visible = bk
	_dk_bank_l.visible = bk
	_dk_rate_sub.text = "income" if not bk else "income,"
	if bk:
		var bt := "%s in bank, cash stays put" % Game.money_short(Game.savings())
		if _dk_bank_l.text != bt:
			_dk_bank_l.text = bt
	_worth.tooltip_text = "Cash: what you can spend now" + ("\n" + Lazy.script(Lazy.DESK_TOP_BAR).BANK_TIP if bk else "")


static func claim_words(st: Dictionary) -> String:
	## The next step in the game's one word for rewards, "Claim": "Claim
	## today's gift · £76.5K" when only the calendar gift waits, else
	## "Claim £1.2M". Other steps as the game words them.
	var txt := String(st.get("text", ""))
	if not txt.begins_with("Collect"):
		return txt
	var cal := 0.0
	var n_cal := 0
	var total := 0.0
	for r in Game.rewards:
		var a := float(r.get("amount", 0.0))
		total += a
		if String(r.get("key", "")).begins_with("cal:"):
			cal += a
			n_cal += 1
	if n_cal > 0 and n_cal == Game.rewards.size():
		return "Claim today's gift" + (" · " + Game.money_short(cal) if cal >= 0.01 else "")
	return "Claim" + txt.substr(7)


static func gift_waits() -> bool:
	## The calendar gift is among the rewards waiting.
	for r in Game.rewards:
		if String(r.get("key", "")).begins_with("cal:"):
			return true
	return false


func _refresh_next_desk() -> void:
	## The Next card: what to do next, where a click takes you. Rewards are
	## claimed right here on Earn, so it points at the gift or To claim
	## below, never at Goals. The away card takes its place while it shows.
	var show := not _away.visible
	_dk_next.visible = show
	if not show:
		return
	var st: Dictionary = Game.next_step()
	var kind := String(st.get("kind", ""))
	var tg := String(st.get("target", ""))
	if kind == "wait" and is_inf(float(st.get("wait_s", 0.0))):
		tg = ""   # no income yet: nothing to open
	var words := claim_words(st)
	if words != String(st.get("text", "")):
		tg = "gift" if gift_waits() else "claims"
	if words == "":
		words = Game.tap_words()
	var nw := fresh_unlock()   # C1: a system just opened says its line once
	var fresh := nw != ""   # C4: also while rewards wait (To claim stays in view below)
	if fresh:
		words = unlock_line(nw)
		tg = "unlock:" + nw
		kind = "ready"
	elif nw == "" and Game.night_offered() and Game.rewards.is_empty():
		words = Data.NIGHT_LINE   # C5: the Casino night, once
		tg = "night"
		kind = "ready"
		fresh = true
	if _dk_next.set_new(fresh, words):
		_fit_rcol.call_deferred()   # two lines: the card grew
	_dk_next_target = tg
	var tip := words
	match tg:
		"gift":
			tip += "\nClick to see the daily gift"
		"claims":
			tip += "\nClick to see what waits in To claim"
		"":
			pass
		_:
			tip += "\nClick to go there"
	_dk_next.set_step(words, tip, tg != "", kind == "hint" or kind == "")


func _on_next_desk() -> void:
	if _dk_waking() or _dk_next_target == "":
		return
	if Time.get_ticks_msec() - _away_shut_ms < 650:
		return   # C7: the away card just closed (a double click on Claim: Windows allows 500 ms between its clicks) and this card slid under the pointer
	Kit.tick()
	match _dk_next_target:
		"night":
			if Game.night_start():
				_dk_go("casino")
		"gift":
			_point_at(_dk_gift)
		"claims":
			_point_at(_dk_claims if _dk_claims.visible else _dk_gift)
		_:
			if _dk_next_target.begins_with("unlock:"):
				var id := _dk_next_target.trim_prefix("unlock:")
				Game.unlock_seen(id)
				_dk_go(String(Game.unlock_def(id).get("go", "")))
				return
			_dk_go(_dk_next_target)


func _dk_go(tg: String) -> void:
	## A target as the status bar opens it (main.gd's _open_target).
	var main := get_tree().root.get_node_or_null("Main")
	if main != null and main.has_method("_open_target"):
		main.call("_open_target", tg)


func _point_at(p: Control) -> void:
	## Shows a panel in the column: scrolls to it and lights its edge once.
	if p == null or not p.is_visible_in_tree():
		return
	_dk_rcol.ensure_control_visible(p)
	await get_tree().process_frame
	if not is_instance_valid(p):
		return
	var fl := Panel.new()
	fl.name = "PointAt"
	var sb := UI.box(Color(UI.TEXT, 0.06), Kit.radius())
	sb.set_border_width_all(2)
	sb.border_color = UI.TEXT
	fl.add_theme_stylebox_override("panel", sb)
	fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fl)
	var r := p.get_global_rect()
	fl.position = r.position - global_position
	fl.size = r.size
	var tw := fl.create_tween()
	tw.tween_interval(Motion.d(0.35))
	tw.tween_property(fl, "modulate:a", 0.0, Motion.d(0.6))
	tw.tween_callback(fl.queue_free)


func _tick_desk() -> void:
	var tv := Game.tap_value()
	_tick_chips(shown_tap(tv))
	(_per_tap.get_parent() as Control).tooltip_text = _pertap_tip(tv)
	var combo := int(_card._combo) if Time.get_ticks_msec() - int(_card._combo_ms) < TowerCard.COMBO_GAP_MS else 0
	var cm := Game.combo_now(combo)
	(_dk_combo.get_parent() as Control).tooltip_text = combo_tip(combo)
	var best := _best()
	_tick_level(tv, best)
	_tick_boost(tv, best)
	_tick_auto(tv, best)
	_dk_log.refresh_session()
	_dk_log.render()
	_fit_rcol()


static func combo_tip(combo: int) -> String:
	## The combo chip's tooltip, read from Data.
	return "%s fast for a combo: up to ×%s at %d in a row. It adds to other boosts.%s" % ["Click" if Kit.desktop else "Tap", _num(Data.COMBO_MAX_MULT), Data.COMBO_FULL,
		(" Now %d in a row." % combo) if combo > 0 else ""]


func _pertap_tip(tv: float) -> String:
	var base := Data.tap_base(Game.level)
	var inc := Game.income_per_hour * Data.TAP_INCOME_SHARE
	var lines: Array = ["Level %d: %s a tap, plus %s of an hour's income (%s)." % [Game.level, Game.money_short(base),
		_pct(Data.TAP_INCOME_SHARE), Game.money_short(inc)]]
	var extra := tv / (base + inc) if base + inc > 0.0 else 1.0
	if extra > 1.001:
		lines.append("Bonuses: ×%s, so %s a tap." % [_num(extra), Game.money_short(tv)])
	lines.append("Big taps: a %s%% chance each tap to pay ×%d (%s)." % [_pct(Game.crit_chance()), int(Game.crit_mult()), Game.money_short(tv * Game.crit_mult())])
	lines.append("Boost ×%d, Frenzy ×%d and a combo (up to ×%s) add up." % [
		int(Game.BOOST_MULT), int(Data.FRENZY_MULT), _num(Data.COMBO_MAX_MULT)])
	lines.append("Click the tower or press Space to tap.")
	return "\n".join(lines)


func _tap_at(lv: int) -> float:
	## Per tap at another level, from Game.tap_value itself (so it is the number paid).
	var keep := Game.level
	Game.level = lv
	var v := Game.tap_value()
	Game.level = keep
	return v


static func level_gain_text(now: float, after: float) -> String:
	## What the next level adds, one way at every income: "+£176 a tap" (the
	## before and after are in the tooltip). A before -> after line read as
	## no change once income made most of a tap ("£11.3M → £11.3M").
	return "+%s a tap" % Game.money_short(maxf(0.0, after - now))


func _tick_level(tv: float, best: String) -> void:
	var lv := Game.level
	if lv >= Data.MAX_LEVEL:
		_dk_level.set_state("Level %d" % lv, "Max", "The top level", 1.0, "off",
			"Level %d is the top level. Each tap pays %s." % [lv, Game.money_short(tv)])
		return
	var cost := Game.level_cost()
	# The chip's basis (boost, no combo), so now + gain = the next tap.
	var k := shown_tap(tv) / tv if tv > 0.0 else 1.0
	tv *= k
	var nv := _tap_at(lv + 1) * k
	var can := Game.can_level_up()
	var tip := "Level %d costs %s.\nPer tap: %s now, %s at level %d (+%s)." % [lv + 1, Game.money_short(cost),
		Game.money_short(tv), Game.money_short(nv), lv + 1, Game.money_short(nv - tv)]
	if can:
		tip += "\nReady to buy."
	else:
		var wait := afford(cost)
		tip += "\n%s to go%s." % [Game.money_short(cost - Game.cash), (", " + wait) if wait != "" else ""]
	# What the level adds a tap (from Game.tap_value, so it is the number
	# paid); not yet, how far your cash is toward it too.
	var prog := clampf(Game.level_progress(), 0.0, 1.0)
	var gain := level_gain_text(tv, nv)
	var sub := gain if can else "%d%% · %s" % [int(floorf(prog * 100.0)), gain]
	_dk_level.set_state("Level %d" % (lv + 1), Game.money_short(cost), sub, prog,
		"main" if best == "level" else ("line" if can else "off"), tip)


func _tick_boost(tv: float, best: String) -> void:
	var bm := Game.BOOST_MULT
	var tip := "Taps pay ×%d for %s: %s, not %s.\nBack %s after it ends, or %s of play." % [
		int(bm), _dur(Game.BOOST_LEN_S), Game.money_short(tv * bm), Game.money_short(tv), _span(Game.BOOST_COOLDOWN_S), _span(Game.BOOST_PLAY_S)]
	var title := "Boost ×%d" % int(bm)
	if Game.boost_active():
		_dk_boost.set_state(title, Light.clk(Game.boost_left()), "On: every tap ×%d" % int(bm),
			Game.boost_left() / Game.BOOST_LEN_S, "line", tip)
	elif Game.boost_ready() and Game.taps < 20:
		_dk_boost.set_state(title, "Ready", "Click the tower first", 1.0, "off", tip)   # a click only says so (_on_boost)
	elif Game.boost_ready():
		_dk_boost.set_state(title, "Start", "%s of ×%d taps" % [_dur(Game.BOOST_LEN_S), int(bm)], 1.0,
			"main" if best == "boost" else "line", tip)
	else:
		_dk_boost.set_state(title, Light.clk(Game.boost_cooldown_left()), "Cooling down",
			Game.boost_wait_progress(), "off", tip, _ed().sub())


func _tick_auto(tv: float, best: String) -> void:
	var lv := Game.auto_level
	var cost := Game.auto_cost()
	var each := tv * Data.AUTO_TAP_SHARE
	var tip := "Taps for you. Each is %s a tap: %s." % [share_text(Data.AUTO_TAP_SHARE), Game.money_short(each)]
	if lv > 0:
		tip += "\nNow %s: %s a second." % [auto_rate_text(Game.auto_rate(), true), Game.money_short(each * Game.auto_rate())]
	tip += "\n" + idle_words(_span(Data.AUTO_IDLE_S))
	if cost > 0.0:
		var nr := float(Data.AUTO_LEVELS[lv][1])
		tip += "\nLevel %d: %s (%s a second) for %s." % [lv + 1, auto_rate_text(nr, true), Game.money_short(each * nr), Game.money_short(cost)]
	var can := cost > 0.0 and Game.cash >= cost
	var look := "main" if best == "auto" else ("line" if can else "off")
	if lv == 0:
		_dk_auto.set_state("Auto clicker", Game.money_short(cost), "Taps for you",
			clampf(Game.cash / cost, 0.0, 1.0) if cost > 0.0 else 0.0, look, tip)
		return
	var title := "Auto clicker · Lv %d" % lv
	var sub := auto_rate_text(auto_now(), true) if Game.auto_running() else "Paused: click to start it"
	if cost <= 0.0:
		_dk_auto.set_state(title, "Max", sub, 1.0, "off", tip)
	else:
		_dk_auto.set_state(title, Game.money_short(cost), sub, clampf(Game.cash / cost, 0.0, 1.0), look, tip,
			UI.TEXT if Game.auto_running() else _ed().sub())


static func _pct(f: float) -> String:
	## 0.042 -> "4.2", 0.5 -> "50", 0.0012 -> "0.12".
	var p := f * 100.0
	if is_equal_approx(p, roundf(p)):
		return "%d" % int(roundf(p))
	return str(snappedf(p, 0.01 if p < 1.0 else 0.1))


static func _num(f: float) -> String:
	return ("%d" % int(f)) if is_equal_approx(f, roundf(f)) else str(snappedf(f, 0.01))


static func _span(s: float) -> String:
	## A wait in words: "an hour", "10 min", "2 min".
	if Kit.desktop:
		return UI.dur(s)   # the one computer style ("1h", "10m")
	if s >= 3600.0 and int(s) % 3600 == 0:
		return "an hour" if int(s) == 3600 else "%d hours" % (int(s) / 3600)
	return _dur(s)


# ---- desktop actions ------------------------------------------------------------

func _on_level_desk() -> void:
	if _dk_waking():
		return
	var lv := Game.level
	var cost := Game.level_cost()
	_on_level_up()
	if Game.level > lv:
		_dk_log.add("level", "Level %d" % Game.level, -cost)
	_tick()


func _on_boost_desk() -> void:
	if _dk_waking():
		return
	if Game.boost_active():
		Kit.toast("Boost is on: %s left" % Light.clk(Game.boost_left()))
		return
	if not Game.boost_ready():
		Motion.shake(_boost_btn)
		Kit.toast("Boost ready in %s" % Light.clk(Game.boost_cooldown_left()))
		return
	var was := Game.boost_active()
	_on_boost()
	if Game.boost_active() and not was:
		_dk_log.add("boost", "Boost on: taps ×%d for %s" % [int(Game.BOOST_MULT), _dur(Game.BOOST_LEN_S)])


func _on_auto_desk() -> void:
	## Buys or upgrades in place (no sheet on a computer: the tooltip says it all).
	if _dk_waking() or not Light.once(_dk_auto):
		return
	var cost := Game.auto_cost()
	if cost <= 0.0:
		Kit.toast("Auto clicker at max")
		return
	if Game.buy_auto():
		Kit.sound("buy")
		Kit.toast("Auto clicker · Level %d · %s" % [Game.auto_level, auto_rate_text(Game.auto_rate(), true)], true)
		_dk_log.add("autobuy", "Auto clicker level %d" % Game.auto_level, -cost)
		Game.flush_changes()
		_tick()
		return
	Motion.shake(_auto_btn)
	var wait := afford(cost)
	Kit.toast("Auto clicker needs %s more%s" % [Game.money_short(cost - Game.cash), (" · " + wait) if wait != "" else ""])


func _on_service_desk() -> void:
	if _dk_waking():
		return
	var cost := Game.service_all_cost()
	var n := Game.service_all()
	if n > 0:
		Kit.toast("Serviced %d compan%s" % [n, "y" if n == 1 else "ies"])
		_dk_log.add("service", "Serviced %d compan%s" % [n, "y" if n == 1 else "ies"], -cost)
		Game.flush_changes()
	else:
		Kit.toast("Not enough cash")
	_refresh()


# ---- desktop: the Recent log -----------------------------------------------------

func _dk_hooks() -> void:
	_card.tapped.connect(func(v: float, crit: bool):
		_dk_known += v
		if crit:
			_dk_log.add("crit", "Big taps ×%d", v, 4000)
		else:
			_dk_log.add("tap", "Taps ×%d", v, 4000))
	Game.auto_tapped.connect(func(n: int, v: float):
		_dk_known += v
		_dk_log.add("auto", "Auto clicker ×%d", v, 60000, n))
	Game.dividends_paid.connect(func(v: float):
		if v >= 0.01:
			_dk_known += v
			_dk_log.add("div", "Dividends paid", v))
	Game.golden_sun.connect(func(): _dk_log.add("sun", "A golden sun is up"))
	Game.expansion_done.connect(func(id: String, stage: int):
		if Game.biz.has(id):
			_dk_log.add("exp", "%s reached stage %d" % [String(Game.biz[id]["name"]), stage]))
	Game.rival_beaten.connect(func(i: int):
		_dk_log.add("rival", "Passed %s" % String(Data.RIVALS[i][0])))
	Game.desk_away_changed.connect(_on_desk_away)
	Game.game_reset.connect(_dk_on_reset)
	_dk_on_reset(false)


func _dk_on_reset(clear_log := true) -> void:
	## Start (and Settings > Reset): Recent forgets the old game, so the
	## rewards it had are never read as "claimed".
	if clear_log and _dk_log != null:
		_dk_log.clear()
	_dk_earned = Game.total_earned
	_dk_keys = {}
	for r in Game.rewards:
		_dk_keys[String(r.get("key", ""))] = [String(r.get("title", "")), float(r.get("amount", 0.0))]


func _on_desk_away(away: bool) -> void:
	if away:
		_dk_log.add("away", "Away from the PC")
		return
	# Back: what the time away paid, once; then the income line starts afresh.
	_dk_back_ms = Time.get_ticks_msec()
	if Game.away_unseen:
		_dk_log.add("back", "Back after %s" % Light.clk(Game.away_seconds), Game.away_earned)
	_dk_earned = Game.total_earned
	_dk_known = 0.0
	_dk_income_t = 0.0
	_refresh()


func _desk_upkeep(dt: float) -> void:
	## Four times a second, on any section: rewards that arrived or were
	## claimed, buffs that started, and a line of income each minute of play.
	if _dk_log == null:
		return
	var now_keys := {}
	var arrived := false
	var waiting := 0       # what Earn's To claim lists (the calendar gift has its own panel)
	var last_title := ""
	for r in Game.rewards:
		var k := String(r.get("key", ""))
		now_keys[k] = [String(r.get("title", "")), float(r.get("amount", 0.0))]
		if not k.begins_with("cal:"):
			waiting += 1
			last_title = String(r.get("title", ""))
		if not _dk_keys.has(k):
			arrived = true
	var gone := false
	for k in _dk_keys.keys():
		if not now_keys.has(k):
			var it: Array = _dk_keys[k]
			_dk_known += float(it[1])
			_dk_log.add("claim", "Claimed: " + String(it[0]), float(it[1]), -1, 1, "Claimed %d rewards")
			gone = true
	if arrived or gone:
		# One running line for what waits, not a new line each time: news
		# moves it to the top, a claim only lowers its count.
		var fmt := ("To claim: " + last_title) if waiting == 1 else "%d rewards to claim"
		_dk_log.running("new", fmt, waiting, arrived)
	_dk_keys = now_keys
	if Game.frenzy_active() and not _dk_frenzy:
		_dk_log.add("frenzy", "Frenzy: taps ×%d for %s" % [int(Data.FRENZY_MULT), _dur(Data.FRENZY_S)])
	if Game.rush_active() and not _dk_rush:
		_dk_log.add("rush", "Rush: " + Light.rush_text())
	_dk_frenzy = Game.frenzy_active()
	_dk_rush = Game.rush_active()
	if Game.desk_away():
		return
	_dk_income_t += dt
	if _dk_income_t >= DESK_INCOME_S:
		_dk_income_t = 0.0
		# What total_earned grew by that has no line of its own: company
		# income, Rush, interest. The number paid, not an estimate.
		var inc := Game.total_earned - _dk_earned - _dk_known
		_dk_earned = Game.total_earned
		_dk_known = 0.0
		if inc >= 0.01:
			_dk_log.add("inc", "Income, last minute", inc, -1, 1, "Income, last %dm" if Kit.desktop else "Income, last %d min")
	if not is_visible_in_tree():
		return
	_dk_log.render()


class EarnClaims extends ClaimList:
	## Earn's "To claim" on a computer: the calendar gift has its own panel.
	func _mine() -> Array:
		var out: Array = []
		for r in super():
			if not String(r.get("key", "")).begins_with("cal:"):
				out.append(r)
		return out


class HeadBtn extends Button:
	## A glyph with its word under it (Goals, Spend): a 52 px square to tap,
	## and a round red dot when a reward waits.
	var dot := false
	var _icon: Icon
	var _l: Label

	func _init(kind: String, word: String) -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", UI.box(Color(UI.RAISED, 0.6), 14))
		custom_minimum_size = Vector2(52, 52)
		size = custom_minimum_size
		_icon = Icon.new(kind, UI.TEXT, 24.0)
		add_child(_icon)
		_l = UI.label(word, UI.FS_CAPTION, UI.SUB)
		_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_l)
		resized.connect(_lay)
		_lay()
		Kit.press_fx(self)

	func _lay() -> void:
		_icon.position = Vector2((size.x - 24.0) * 0.5, 6.0)
		_l.position = Vector2(0.0, 31.0)
		_l.size = Vector2(size.x, 18.0)
		pivot_offset = size * 0.5

	func set_dot(on: bool) -> void:
		if on != dot:
			dot = on
			queue_redraw()

	func _draw() -> void:
		if dot:
			draw_circle(Vector2(size.x * 0.5 + 14.0, 8.0), 4.0, UI.RED)


class StageTile extends Button:
	## One action in the phone's tray: the whole tile is the button. Upright,
	## a tile: the glyph, its word (13), its value (15 semibold) and its own
	## bar at the foot. Sideways, a row: the glyph, the word and the value on
	## one line, the bar under. The one action worth taking is filled pale
	## (and needs no bar: it is ready).
	var row := false
	var _icon: Icon
	var _title: Label
	var _value: Label
	var _prog := 0.0
	var _filled := false
	var _dim := false
	var _full := ""   # the whole title; a narrow row drops what follows " · "
	var _full_v := ""   # the whole value; a narrow row drops the wait after " · " (never the price)
	var _sb_on: StyleBoxFlat
	var _sb_off: StyleBoxFlat
	var _sb_down: StyleBoxFlat
	var _sb_on_down: StyleBoxFlat

	func _init(kind: String, title: String) -> void:
		focus_mode = Control.FOCUS_NONE
		flat = true
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_sb_off = UI.box(UI.PANEL, 16)
		_sb_down = UI.box(UI.PANEL.lerp(UI.RAISED, 0.7), 16)
		_sb_on = UI.box(UI.TEXT, 16)
		_sb_on_down = UI.box(UI.TEXT.lerp(UI.SUB, 0.3), 16)
		_icon = Icon.new(kind, UI.TEXT, 22.0)
		add_child(_icon)
		_title = UI.label(title, UI.FS_CAPTION, UI.SUB)
		_full = title   # 1.11.4 (visual QA): a row with no set_title (Auto taps) kept no word at all
		_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title.clip_text = true
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(_title)
		_value = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
		_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_value.clip_text = true
		_value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(_value)
		resized.connect(_lay)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)
		Kit.press_fx(self)

	func set_row(on: bool) -> void:
		if on == row:
			return
		row = on
		_title.add_theme_font_size_override("font_size", UI.FS_SECONDARY if on else UI.FS_CAPTION)
		_title.add_theme_font_override("font", UI.SEMI if on else UI.REG)
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if on else HORIZONTAL_ALIGNMENT_CENTER
		_paint()
		_lay()

	func set_title(t: String) -> void:
		if t != "" and _full != t:
			_full = t
			_title.text = t
			_lay()

	func set_state(title: String, value: String, prog: float, filled: bool, dim := false) -> void:
		## Called four times a second: only what changed is redrawn.
		set_title(title)
		if _full_v != value:
			_full_v = value
			_value.text = value
			if row:
				_lay()
		prog = clampf(prog, 0.0, 1.0)
		if filled != _filled or dim != _dim:
			_filled = filled
			_dim = dim
			_paint()
			queue_redraw()
		if absf(prog - _prog) >= 0.002 or (prog == 1.0) != (_prog == 1.0):
			_prog = prog
			queue_redraw()

	func _paint() -> void:
		var fg: Color = UI.INK if _filled else UI.TEXT
		_icon.set_style(UI.SUB if _dim and not _filled else fg)
		_title.add_theme_color_override("font_color", UI.INK if _filled else (UI.TEXT if row else UI.SUB))
		_value.add_theme_color_override("font_color", UI.SUB if _dim and not _filled else fg)

	func _lay() -> void:
		pivot_offset = size * 0.5
		if row:
			# Sideways: glyph | word ............ value, the bar under the words.
			_icon.visible = true
			_icon.position = Vector2(14.0, roundf((size.y - 22.0) * 0.5) - 2.0)
			var x := 50.0
			var vf: Font = _value.get_theme_font("font")
			var vfs := _value.get_theme_font_size("font_size")
			# Too long for its room: keep the price, drop the wait after it
			# ("£1K · under a minute" was cut to "£1K · under a minute ...").
			# The word counts too: "£286K · 5 min" left "Level ..." on a small phone.
			var v := _full_v
			var word := _title.get_theme_font("font").get_string_size(_full.get_slice(" · ", 0), HORIZONTAL_ALIGNMENT_LEFT, -1, _title.get_theme_font_size("font_size")).x + 2.0
			if v.contains(" · ") and vf.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs).x + 2.0 > minf(size.x * 0.55, size.x - 24.0 - x - word):
				v = v.get_slice(" · ", 0)
			if _value.text != v:
				_value.text = v
			var vw := minf(vf.get_string_size(_value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs).x + 2.0, size.x * 0.55)
			_value.position = Vector2(size.x - 16.0 - vw, 0.0)
			_value.size = Vector2(vw, size.y - 4.0)
			_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_title.position = Vector2(x, 0.0)
			_title.size = Vector2(maxf(0.0, size.x - 16.0 - vw - 8.0 - x), size.y - 4.0)
			# A narrow row keeps the word and drops the extra ("Boost ×3 · 1 min").
			var tf: Font = _title.get_theme_font("font")
			var tw := tf.get_string_size(_full, HORIZONTAL_ALIGNMENT_LEFT, -1, _title.get_theme_font_size("font_size")).x + 2.0
			var t := _full if tw <= _title.size.x or not _full.contains(" · ") else _full.get_slice(" · ", 0)
			if _title.text != t:
				_title.text = t
			_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		else:
			if _full != "" and _title.text != _full:
				_title.text = _full
			if _value.text != _full_v:
				_value.text = _full_v
			# Upright: the glyph at the top, the word and the value under it.
			var pad := 14.0
			var short := size.y < 86.0
			# 1.11.4 (visual QA, a 400 dp split screen): a tile too short for
			# the glyph above its words shows the words only (never on top).
			_icon.visible = size.y >= 84.0 or size.y <= 1.0
			_icon.position = Vector2(roundf((size.x - 22.0) * 0.5), 10.0 if short else 14.0)   # centred (1.10.x)
			_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			_value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			_title.position = Vector2(pad, size.y - (50.0 if short else 54.0))
			_title.size = Vector2(size.x - pad * 2.0, 18.0)
			_value.position = Vector2(pad, size.y - (34.0 if short else 36.0))
			_value.size = Vector2(size.x - pad * 2.0, 20.0)
		queue_redraw()

	func _draw() -> void:
		var down := is_pressed() and not disabled
		var sb: StyleBoxFlat = (_sb_on_down if down else _sb_on) if _filled else (_sb_down if down else _sb_off)
		if not row or _filled:
			draw_style_box(sb, Rect2(Vector2.ZERO, size))
		elif down:
			draw_style_box(_sb_down, Rect2(Vector2.ZERO, size))
		if _filled:
			return   # ready: the fill says it
		var bx := 50.0 if row else 14.0
		var bw := size.x - bx - (16.0 if row else 14.0)
		var by := size.y - (8.0 if row else 12.0)
		draw_rect(Rect2(bx, by, bw, 3.0), UI.TRACK)
		if _prog > 0.0:
			draw_rect(Rect2(bx, by, roundf(bw * _prog), 3.0), UI.SUB if _dim else UI.TEXT)
