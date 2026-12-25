class_name DeskTopBar
extends Control
## The desktop status bar (Kit.desktop): always in view above the page.
## Cash first and biggest (a Tanker figure in its own panel, income per hour
## beside it), then net worth and level; the FPS counter (Settings >
## Graphics) and the next step on the right, which opens where you can do
## it. Every figure has a tooltip with the detail and a fixed slot.
## On Earn the page itself shows cash big and the next step in its column,
## so the bar hides those two (set_on_earn; main.gd): one cash figure.
## Redraws at most 4 times a second.

signal next_pressed(target: String)

var cash: DeskPanel.Stat
var income: DeskPanel.Stat
var worth: DeskPanel.Stat
var level: DeskPanel.Stat
var _lv_bar: ColorRect
var _lv_fill: ColorRect
var _lv_pct: Label
var _next: Button
var _next_l: Label
var _next_target := ""
var _last_ms := -100000
var _queued := false
var _next_key := ""
var _chev: Icon
var cash_block: PanelContainer
var _bank_was := false
var cash_bank: Icon   # Auto deposit is banking: earnings skip the cash
const BANK_TIP := "Earnings go to the bank"
var fps: Label
var upd: Button   # "Update ready · Restart": quiet, only while an update waits
var on_earn := false   # Earn's own hero shows the cash: the bar leaves it out
const CASH_SIZE := 28   # the cash figure (Tanker): the biggest thing on the bar
const CASH_INSET := 3.0   # the cash panel's gap to the bar's top and to its bottom line
const CASH_SEP := -8   # caption to figure until _fit_cash measures the fonts
const CASH_GAP := 6.0   # from the caption's baseline to the top of the figure's digits
var cash_box: MarginContainer
const WEB_CASH_SIZE := 22   # the same in a browser (Inter)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var edge := ColorRect.new()
	edge.color = UI.DESK_LINE
	edge.anchor_top = 1.0
	edge.anchor_right = 1.0
	edge.anchor_bottom = 1.0
	edge.offset_top = -1.0
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(edge)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 24
	row.offset_right = -16
	row.offset_bottom = -1
	row.add_theme_constant_override("separation", 32)
	add_child(row)
	# Cash and income together in one quiet panel, where the eye lands first.
	cash_block = PanelContainer.new()
	cash_block.name = "CashBlock"
	var cb := UI.box(UI.PANEL, 8, 14, 1)
	cb.set_border_width_all(1)
	cb.border_color = UI.DESK_EDGE
	cash_block.add_theme_stylebox_override("panel", cb)
	cash_block.mouse_filter = Control.MOUSE_FILTER_PASS
	cash_block.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # a panel inside the bar, never touching its edges
	cash_block.custom_minimum_size.y = Kit.TOPBAR_H - 1.0 - CASH_INSET * 2.0
	row.add_child(cash_block)
	var cbox := HBoxContainer.new()
	cbox.add_theme_constant_override("separation", 20)
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cash_block.add_child(cbox)
	# 1.9.3: the web's Inter is taller than Tanker at the same size, so the
	# browser's figure is smaller to keep the panel inside the bar.
	cash = DeskPanel.Stat.new("Cash", "What you can spend now", true, WEB_CASH_SIZE if WebHost.on() else CASH_SIZE)
	cash.name = "Cash"
	cash.add_theme_constant_override("separation", CASH_SEP)   # the figure's tall line box: it sits close under its name
	# The panel sits inset in the bar (CASH_INSET above and below) and "Cash"
	# shares one line with Income, Net worth and Level: a margin puts the
	# caption there, and the figure's empty space under its baseline hangs
	# below the margin so it never pushes the panel to the bar's edges.
	cash_box = MarginContainer.new()
	cash_box.name = "CashBox"
	cash_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cbox.add_child(cash_box)
	cash_box.add_child(cash)
	cash.val.minimum_size_changed.connect(_fit_cash)
	# Auto deposit: a small bank icon after "Cash" while earnings go to the
	# bank, so a figure that stays still reads as meant.
	cash_bank = Icon.new("bank", UI.TEXT, 14.0)   # the money is going to the bank (TEXT: gold is the casino's)
	cash_bank.name = "CashBank"
	cash_bank.mouse_filter = Control.MOUSE_FILTER_PASS
	cash_bank.tooltip_text = BANK_TIP
	cash_bank.visible = false
	cash.cap.add_child(cash_bank)
	income = DeskPanel.Stat.new("Income", "")
	income.name = "Income"
	cbox.add_child(income)
	worth = DeskPanel.Stat.new("Net worth", "All you own, less loans")
	row.add_child(worth)
	level = DeskPanel.Stat.new("Level", "")
	row.add_child(level)
	# The level, then how far your cash is toward the next one: a bar and
	# its share in words ("6", bar, "89%"), all on the value's line.
	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 8)
	lv_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.add_child(lv_row)
	level.val.reparent(lv_row)
	_lv_bar = ColorRect.new()
	_lv_bar.color = UI.track()
	_lv_bar.custom_minimum_size = Vector2(64, 4)
	_lv_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lv_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv_row.add_child(_lv_bar)
	_lv_fill = ColorRect.new()
	_lv_fill.color = UI.TEXT
	_lv_fill.size = Vector2(0, 4)
	_lv_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lv_bar.add_child(_lv_fill)
	_lv_pct = UI.label("", Kit.fs_caption(), UI.sub())
	_lv_pct.custom_minimum_size.x = UI.REG.get_string_size("100%", HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_caption()).x + 2.0
	lv_row.add_child(_lv_pct)
	_fix_slots()
	_fit_cash()
	var spring := Control.new()
	spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spring)
	# A new version: a quiet chip, never a pop-up. A click restarts into it
	# (or downloads it first); closing Sol puts it in anyway.
	upd = Button.new()
	upd.name = "UpdateChip"
	upd.focus_mode = Control.FOCUS_NONE
	upd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	upd.custom_minimum_size = Vector2(0, 32)
	upd.set_meta("own_hover", true)
	var chip := UI.box(UI.PANEL, 8, 12, 1)
	chip.set_border_width_all(1)
	chip.border_color = UI.DESK_EDGE
	upd.add_theme_stylebox_override("normal", chip)
	upd.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 8, 12, 1))
	upd.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 8, 12, 1))
	upd.add_theme_stylebox_override("disabled", chip)
	upd.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	upd.add_theme_font_override("font", UI.SEMI)
	upd.add_theme_font_size_override("font_size", 13)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		upd.add_theme_color_override(c, UI.TEXT)
	upd.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	upd.visible = false
	upd.pressed.connect(func():
		Kit.tick()
		if Updater.state == Updater.State.FAILED:
			Updater.state = Updater.State.AVAILABLE
		Updater.start_update())
	row.add_child(upd)
	Updater.state_changed.connect(_on_update_state)
	# Settings > Graphics > Show FPS: a small counter, off by default.
	fps = UI.label("", Kit.fs_caption(), UI.faint())
	fps.name = "Fps"
	fps.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fps.custom_minimum_size.x = UI.REG.get_string_size("888 FPS", HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_caption()).x + 2.0
	fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps.tooltip_text = "Frames a second (Settings > Graphics)"
	fps.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(fps)
	# The next step: quiet words and a chevron; a click goes there.
	_next = Button.new()
	_next.name = "NextStep"
	_next.focus_mode = Control.FOCUS_NONE
	_next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next.custom_minimum_size = Vector2(0, 32)
	_next.set_meta("own_hover", true)
	_next.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_next.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 8))
	_next.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 8))
	_next.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	_next.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_next.pressed.connect(func():
		if _next_target != "":
			Kit.tick()
			next_pressed.emit(_next_target))
	row.add_child(_next)
	var nh := HBoxContainer.new()
	nh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nh.offset_left = 10
	nh.offset_right = -6
	nh.add_theme_constant_override("separation", 6)
	nh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next.add_child(nh)
	var cap := UI.label("Next", 12, UI.sub())
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.size_flags_vertical = Control.SIZE_FILL
	nh.add_child(cap)
	_next_l = UI.label("", 13, UI.TEXT, true)
	_next_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next_l.size_flags_vertical = Control.SIZE_FILL
	_next_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_l.clip_text = true
	_next_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nh.add_child(_next_l)
	_chev = Icon.new("chevron", UI.sub(), 14.0)
	_chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nh.add_child(_chev)
	Game.changed.connect(_on_changed)
	Game.game_reset.connect(func(): _cash_shown = NAN)
	resized.connect(func():
		_next_key = ""
		refresh())
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(refresh)
	add_child(t)
	var ft := Timer.new()
	ft.name = "FpsTimer"
	ft.wait_time = 0.5
	ft.autostart = true
	ft.timeout.connect(_tick_fps)
	add_child(ft)
	Kit.graphics_changed.connect(_tick_fps)
	_tick_fps()
	_on_update_state()
	refresh()


func _fit_cash() -> void:
	## "Cash" lines up with the other captions (Income, Net worth and Level
	## sit centred in the bar), the figure's digits start a few px under it
	## whatever its font (Tanker or Semibold), and the panel keeps its inset.
	if cash_box == null or income == null:
		return
	var inner := cash_block.custom_minimum_size.y - 2.0   # inside the panel's 1 px border
	var cap_h := cash.cap.get_combined_minimum_size().y
	var small_h := cap_h + income.val.get_combined_minimum_size().y
	var top := int((inner - small_h) * 0.5)
	var cf: Font = cash.cap.get_theme_font("font")
	var cfs := cash.cap.get_theme_font_size("font_size")
	var vf: Font = cash.val.get_theme_font("font")
	var vfs := cash.val.get_theme_font_size("font_size")
	# Digits rise about 0.72 of the size above the baseline.
	var val_top := cf.get_ascent(cfs) + CASH_GAP - (vf.get_ascent(vfs) - 0.72 * vfs)
	var sep := int(roundf(val_top - cap_h))
	cash.add_theme_constant_override("separation", sep)
	var stat_h := cap_h + sep + cash.val.get_combined_minimum_size().y
	cash_box.add_theme_constant_override("margin_top", top)
	cash_box.add_theme_constant_override("margin_bottom", int(minf(0.0, inner - top - stat_h)))


func _on_update_state() -> void:
	var t: String = Updater.chip_text()
	var busy: bool = Updater.state == Updater.State.INSTALLING
	upd.tooltip_text = Updater.chip_tip()
	if upd.text == t and upd.visible == (t != "") and upd.disabled == busy:
		return
	upd.text = t
	upd.visible = t != ""
	upd.disabled = busy
	upd.mouse_default_cursor_shape = Control.CURSOR_ARROW if busy else Control.CURSOR_POINTING_HAND
	_next_key = ""
	refresh()


func fps_on() -> bool:
	return Kit.window != null and Kit.window.show_fps()


func _tick_fps() -> void:
	var on := fps_on()
	if fps.visible != on:
		fps.visible = on
		_next_key = ""
		refresh()
	if on:
		fps.text = "%d FPS" % roundi(Engine.get_frames_per_second())


func _fix_slots() -> void:
	## Each figure has a fixed slot, as wide as the widest text it can ever
	## show (each form measured in the font it draws in), so Income, Net
	## worth and Level never slide sideways as cash grows or a purchase
	## takes a digit away. Worked out once.
	if level.val.custom_minimum_size.x > 0.0:
		return
	var c := Game.CUR
	var shorts: Array = []   # every short form: "£888.8Qa", "£888.8M" ... and scientific "£8.88e88"
	for u in Game.BIG_UNITS:
		shorts.append(c + "888.8" + String(u[1]))
	shorts.append(c + "8.88e88")
	var penny := c + "888,888.88"   # cash to the penny, under a million (bar_cash)
	for u in Game.BIG_UNITS:
		shorts.append(c + "8.88" + String(u[1]))   # three figures, zeros kept
	var cs := cash.val.get_theme_font_size("font_size")
	var w := _widest([penny], cs, true)
	w = maxf(w, _widest(shorts, cs, true))
	cash.custom_minimum_size.x = w
	var vs := income.val.get_theme_font_size("font_size")
	var per: Array = []
	for t in shorts:
		per.append(String(t) + UI.per_h_unit())
	income.custom_minimum_size.x = _widest(per, vs, false)
	var neg: Array = []
	for t in shorts:
		neg.append("-" + String(t))
	worth.custom_minimum_size.x = _widest(neg, vs, false)
	level.val.custom_minimum_size.x = _widest(["88"], vs, false)


static func _widest(texts: Array, sz: int, display: bool) -> float:
	## The widest of these texts: `display` ones draw as Tanker unless they
	## have small letters (UI.caps_font), the rest in Switzer Semibold.
	var w := 0.0
	for t in texts:
		var f: Font = UI.caps_font(String(t)) if display else UI.SEMI
		w = maxf(w, f.get_string_size(String(t), HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
	return ceilf(w) + 2.0


func _on_changed() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_ms >= 250:
		_last_ms = now
		refresh()
	elif not _queued and is_inside_tree():   # F5: Game.changed can fire after the bar left the tree
		_queued = true
		get_tree().create_timer(0.26).timeout.connect(func():
			_queued = false
			refresh())


func set_on_earn(on: bool) -> void:
	## Earn shows the cash as its hero and the next step in its column: the
	## bar hides its cash block and its Next, so neither shows twice.
	if on == on_earn:
		return
	on_earn = on
	cash_block.visible = not on
	_next_key = ""
	refresh()


func cash_shown() -> bool:
	## The bar's cash is on screen (not on Earn, where the page shows it).
	return cash_block.visible and is_visible_in_tree()


func cash_center() -> Vector2:
	## Where flying money lands (Kit.cash_target).
	return cash.val.get_global_rect().get_center()


static func bar_cash(v: float) -> String:
	## The status bar's cash, one rule: Game.cash_text under £1M (to the
	## penny under £100K, then whole pounds, £240,036), then three figures with their zeros (£3.66B, £5.00B,
	## £12.3M, £240M), so the figure never changes shape between shots.
	## Scientific numbers keep their own form.
	var a := absf(v)
	if a < 999999.995:
		return Game.cash_text(v)
	var sign := "-" if v < 0.0 else ""
	if Game.sci:
		return Game.money_short(v)
	for u in Game.BIG_UNITS:
		if a >= float(u[0]) * 0.9995:
			var x: float = a / float(u[0])
			var dec := 0 if x >= 99.95 else (1 if x >= 9.995 else 2)
			return sign + Game.CUR + (("%." + str(dec) + "f") % x) + String(u[1])
	return Game.cash_text(v)


var _cash_shown := NAN   # the cash figure as it glides (NAN: show the cash at once)


func _process(delta: float) -> void:
	## The cash glides towards Game.cash every frame and lands exactly on
	## it, so a burst of clicks counts up smoothly instead of in steps.
	if is_nan(_cash_shown) or not is_visible_in_tree() or _cash_shown == Game.shown_cash():
		return
	_cash_shown = CountLabel.step(_cash_shown, Game.shown_cash(), delta)
	cash.set_value(bar_cash(_cash_shown))


func refresh() -> void:
	if is_nan(_cash_shown) or not is_visible_in_tree():
		_cash_shown = Game.shown_cash()
		cash.set_value(bar_cash(Game.shown_cash()))
	var bk := Game.banking()
	# "Cash · £512K in bank": where the money goes, beside the figure that stays still.
	var cap_t := ("Cash · %s in bank" % Game.money_short(Game.shown_savings())) if bk else "Cash"
	if cash.cap.text != cap_t:
		cash.cap.text = cap_t
	if _bank_was != bk:
		_bank_was = bk
		cash_bank.visible = bk
		cash.tooltip_text = ("What you can spend now. " + BANK_TIP) if bk else "What you can spend now"
	if bk:
		var cw := cash.cap.get_theme_font("font").get_string_size(cash.cap.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cash.cap.get_theme_font_size("font_size")).x
		# Extra text: no room for the icon before Income's column, where it looked like Income's own.
		cash_bank.visible = cw + 20.0 <= maxf(cash.custom_minimum_size.x, cash.size.x)
		cash_bank.position = Vector2(ceilf(cw) + 6.0, maxf(0.0, (cash.cap.size.y - 14.0) * 0.5))
	income.set_value(UI.per_h(Game.income_shown_h()))
	income.tooltip_text = income_tip()
	var wl := Light.worth_line()
	if worth.cap.text != String(wl[0]):
		worth.cap.text = String(wl[0])
	worth.set_value(Game.money_short(float(wl[1])))
	level.set_value(str(Game.level))
	_fix_slots()
	var p := Game.level_progress()
	_lv_fill.size = Vector2(_lv_bar.size.x * p, 4)
	if Game.level >= Data.MAX_LEVEL:
		level.tooltip_text = "Top level"
		_lv_pct.text = "Top"
	else:
		_lv_pct.text = "%d%%" % int(floor(p * 100.0))
		level.tooltip_text = "Level %d: %s on Earn\nYou have %d%% of it" % [Game.level + 1, Game.money_short(Game.level_cost()), int(floor(p * 100.0))]
	var st: Dictionary = Game.next_step()
	var kind := String(st.get("kind", ""))
	var txt := String(st.get("text", ""))
	var tg := String(st.get("target", ""))
	if kind == "wait" and is_inf(float(st.get("wait_s", 0.0))):
		tg = ""
	var key := "%s|%s|%s|%s|%s" % [txt, tg, kind, cash.val.text.length(), on_earn]
	if key == _next_key:
		return   # nothing to measure again (this runs 4 times a second)
	_next_key = key
	_next_target = tg
	if txt.begins_with("Collect"):
		txt = EarnPage.claim_words(st)   # the game's one word for rewards: Claim
	_next.visible = txt != "" and not on_earn
	_next_l.text = txt
	_next.tooltip_text = txt + ("" if tg == "" else "\nClick to go there")
	_next.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if tg != "" else Control.CURSOR_ARROW
	_next_l.add_theme_color_override("font_color", UI.TEXT if kind != "hint" and kind != "" else UI.sub())
	_chev.visible = tg != ""
	_fit()


static func income_tip() -> String:
	## All your income an hour, and where it comes from (the Business page's
	## Income is the companies' part only).
	var t := ("%s: companies + dividends + rent + videos" if Game.video_pay_per_hour() > 0.0 else "%s: companies + dividends + rent") % UI.per_h(Game.income_shown_h())
	var parts = Game.get("_income_parts")
	if parts is Dictionary and not (parts as Dictionary).is_empty():
		var lines: Array = []
		for k in [["biz", "Companies"], ["div", "Share dividends"], ["rent", "Property rent"]]:
			var v := float((parts as Dictionary).get(k[0], 0.0))
			if v > 0.0:
				lines.append("%s %s" % [k[1], UI.per_h(v)])
		if Game.rush_active():
			lines.append("Rush, for now %s" % UI.per_h(Game.rush_per_hour()))
		if lines.size() > 1:
			t += "\n" + "\n".join(lines)
	return t


func _fit() -> void:
	## The next step is as wide as its words, at most what the figures leave
	## (and 460); it sits at the right end of the bar.
	if _next == null:
		return
	var used := 24.0 + 16.0
	for c in [cash_block, worth, level, fps, upd]:
		if (c as Control).visible:
			used += (c as Control).get_combined_minimum_size().x + 32.0
	var room := minf(size.x - used - 32.0, 460.0)
	var words := UI.SEMI.get_string_size(_next_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var want := 10.0 + UI.REG.get_string_size("Next", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6.0 + words + 6.0 + 14.0 + 10.0
	_next.custom_minimum_size.x = clampf(want, 0.0, maxf(room, 0.0))
	_next.visible = _next.visible and room >= 160.0
