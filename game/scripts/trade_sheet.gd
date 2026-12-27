class_name TradeSheet
extends VBoxContainer
## The buy / sell / convert pop-up: a slider, quick 25/50/75/Max chips and an
## amount box, with live numbers for what you have, what you get and what's
## left. mode: "buy", "sell", "convert" or "lock" (coins only), the bank's
## moves, "loan" (borrow, with a term picker) and "loan_pay" (pay a loan back,
## any amount). Numbers stay live while it is open, and a typed amount stays
## fixed in pounds.

var kind := "coin"
var sym := ""
var mode := "sell"
var to_sym := ""          # convert target
var frac := 0.0           # 0..1 of the most you can trade
var _have: Label
var _big: Label
var _sub: Label
var _after: Label
var _slider: AmountSlider
var _field: LineEdit
var _go: Button
var _typing := false
var _type_btn: Button     # looks like the amount box; a tap opens the real one
var _field_box: Control   # the amount box: £ then the typed number
var _warn: Control        # a short warning line with an icon (lock: the 24 h restarts)
var _warn_l: Label
var _typed := -1.0        # an amount typed in £ (-1 = use the slider)
var _amount := 0.0        # what the button shows, in £
var _panel: Control       # the sheet, lifted above the phone keyboard
var _rest_y := NAN
# A wide card (1.2): the same parts in two columns (what you get on the left,
# how much on the right) so the button fits a short screen. Parts are
# moved, never rebuilt, so a turn of the phone keeps the amount.
const FIELD_FS := 19   # the amount you type on a phone, a step over body (off the scale, named: R19)
const TWO_COL_W := 560.0  # a card at least this wide (Kit.sheet_width(true)) uses two columns
var _parts := {}          # name -> Control
var _order: Array = []    # names in portrait order
var _cols: HBoxContainer
var _lcol: VBoxContainer
var _rcol: VBoxContainer
var _go_row: HBoxContainer
var _into: Button          # convert: the coin to convert into (a drop-down)
var _into_tile: AssetTile
var _done := false         # traded: the sheet is sliding away, a second tap does nothing
var _term := Data.LOAN_TERM_DEFAULT   # loan: the picked term (Data.LOAN_TERMS)
var _term_seg: Segmented   # loan: 1 day / 2 days / 4 days
# A fast double tap on Buy or Sell opens the sheet with its first tap; the
# second lands on the trade button that slid in under the finger. The button
# ignores taps this soon after the sheet opens (longer than Kit's own 350 ms
# for its buttons: a play-tester traded at 440 ms gaps).
const GO_GUARD_MS := 500


static func open(k: String, s: String, m: String) -> void:
	var ts := TradeSheet.new()
	ts.kind = k
	ts.sym = s
	ts.mode = m
	var title: String = {"buy": "Buy ", "sell": "Sell ", "convert": "Convert ", "lock": "Lock ", "chips_in": "Buy chips", "chips_out": "Cash out", "bank_in": "Deposit", "bank_out": "Withdraw", "loan": "Borrow", "loan_pay": "Pay back", "bot_in": "Deposit to the bot", "bot_out": "Withdraw from the bot"}[m] + s
	if wants_wide():
		ts.set_meta("wide_sheet", true)   # Kit sizes the card with sheet_width(true): room for two columns
	if Kit.desktop:
		# A computer: the dialog carries its own buttons (the trade, Cancel);
		# Enter presses the trade even when the amount box hasn't the keyboard.
		var root := Kit.sheet(title, "", [], true, ts)
		if is_instance_valid(ts) and ts._go != null:
			Kit.set_default(root, ts._go)
		return
	Kit.sheet(title, "", [{"text": "Close", "style": "plain"}], true, ts)


func _ready() -> void:
	BusinessPage.once(self, GO_GUARD_MS)   # opened now: see GO_GUARD_MS
	if Kit.desktop:
		_ready_desk()
		return
	add_theme_constant_override("separation", 11)
	_have = UI.label("", UI.FS_SECONDARY, UI.SUB)
	_have.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a big holding is wider than a narrow card
	_put("have", _have)
	if mode == "loan":
		_put("terms", _make_terms())
	if mode == "convert":
		# One drop-down for the coin to convert into (not a 12-tile grid that
		# fills the screen): its logo, name and a down arrow; a tap lists them.
		to_sym = "BTC" if sym != "BTC" else "ETH"
		_into = Kit.drop_pill("")
		_into.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UI.paint(_into, UI.RAISED, UI.TEXT, 24)
		_into_tile = AssetTile.new(to_sym, 26.0)
		_into_tile.position = Vector2(14, 11)
		_into.add_child(_into_tile)
		_into.pressed.connect(func():
			_field.release_focus()
			var opts: Array = []
			for c in Data.COINS:
				if c[0] != sym:
					opts.append([String(c[0]), String(c[1])])
			Kit.pick("Convert into", opts, to_sym, func(v):
				Kit.haptic("selection")
				to_sym = String(v)
				_paint_targets()
				_update()))
		Kit.press_fx(_into)
		_put("grid", _into)
		_paint_targets()
	# A fold's cover or a 320 phone: the figure a step smaller, so the sheet stays clear of the top.
	_big = UI.display("", UI.FS_FIGURE if Kit.narrow() else UI.FS_TITLE)
	_put("big", _big)
	_sub = UI.label("", UI.FS_SECONDARY, UI.TEXT)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_put("sub", _sub)
	# What you'll have afterwards, right under the amount (it is the result).
	_after = UI.label("", UI.FS_SECONDARY, UI.SUB)
	_after.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_put("after", _after)
	var wh := HBoxContainer.new()
	wh.add_theme_constant_override("separation", 8)
	wh.visible = false
	_put("warn", wh)
	_warn = wh
	var wi := Icon.new("clock" if mode == "lock" else "info", UI.WARN, 18.0)   # lock: it resets a timer
	wi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wh.add_child(wi)
	_warn_l = UI.label("", UI.FS_SECONDARY, UI.WARN, true)
	_warn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_warn_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wh.add_child(_warn_l)
	_slider = AmountSlider.new()
	_slider.changed.connect(func(v: float):
		_field.release_focus()
		_typed = -1.0
		frac = v
		_update())
	_put("slider", _slider)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	_put("chips", chips)
	for p in [0.25, 0.5, 0.75, 1.0]:
		var pv: float = p
		var b := UI.pill(_chip_text(pv), UI.RAISED, UI.TEXT, 15, 16)
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			Kit.haptic("selection")
			_field.release_focus()
			_typed = -1.0
			frac = pv
			_slider.set_value(pv)
			_update())
		Kit.press_fx(b)
		if Kit.narrow() and not Kit.desktop:
			# A fold's cover: four chips at the usual side room are wider than
			# the card, and pushed the box and the button to its edge.
			for st in ["normal", "hover", "pressed", "disabled"]:
				var sb := b.get_theme_stylebox(st).duplicate() as StyleBox
				sb.content_margin_left = 6
				sb.content_margin_right = 6
				b.add_theme_stylebox_override(st, sb)
		chips.add_child(b)
	# Or type an amount in pounds: a real-looking box with a £ in front.
	var fb := PanelContainer.new()
	fb.add_theme_stylebox_override("panel", _field_style())
	fb.visible = false   # shown by a tap, so the amount isn't on screen three times
	_put("field", fb)
	_field_box = fb
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 6)
	fb.add_child(fh)
	var cur := UI.label(Game.CUR, UI.FS_BODY, UI.SUB)
	cur.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fh.add_child(cur)
	_field = LineEdit.new()
	_field.placeholder_text = "Amount"
	_field.select_all_on_focus = true   # a tap replaces the amount, never mixes into it
	_field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	_field.custom_minimum_size = Vector2(0, 48)
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.add_theme_font_override("font", UI.REG)
	_field.add_theme_font_size_override("font_size", UI.FS_BODY)
	_field.add_theme_color_override("font_color", UI.TEXT)
	_field.add_theme_color_override("font_placeholder_color", UI.SUB)
	for st in ["normal", "focus", "read_only"]:
		_field.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	_field.text_changed.connect(_on_typed)
	fh.add_child(_field)
	# Until tapped, the same box shows "£  Type an amount" as a button.
	_type_btn = Button.new()
	_type_btn.text = Game.CUR + "   Amount"
	_type_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_type_btn.focus_mode = Control.FOCUS_NONE
	_type_btn.custom_minimum_size = Vector2(0, 48)
	_type_btn.add_theme_font_override("font", UI.REG)
	_type_btn.add_theme_font_size_override("font_size", UI.FS_BODY)
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		_type_btn.add_theme_stylebox_override(st, _field_style())
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_type_btn.add_theme_color_override(st, UI.TEXT)   # it is a button: full-strength text
	_type_btn.pressed.connect(func():
		Kit.haptic("selection")
		show_field())
	_put("type", _type_btn)
	_go = UI.pill("", UI.TEXT, UI.INK, 17, 24)
	_go.custom_minimum_size = Vector2(0, 52)
	_go.pressed.connect(_on_go)
	Kit.press_fx(_go)
	_go.name = "TradeGo"
	_go.set_meta("pin_go", true)   # a sheet too tall for the screen keeps it in view (Kit._scroll_tall)
	if mode == "loan":
		var how := UI.text_btn("How loans work")
		how.name = "HowLoans"
		how.custom_minimum_size.y = 48
		how.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		how.pressed.connect(func():
			Kit.tick()
			Kit.sheet("How loans work", BankPage.loan_rule_text() + "\n\nShorter is cheaper. Pay early any time for less.\n\n" + BankPage.loan_hint() + ".", [{"text": "Close", "style": "plain"}]))
		_put("how", how)
	_put("go", _go)
	frac = {"buy": 0.1, "lock": 1.0, "chips_in": 0.1, "chips_out": 1.0, "bank_in": 0.5, "bank_out": 1.0, "loan": 0.5, "loan_pay": 1.0, "bot_in": 0.5, "bot_out": 1.0}.get(mode, 0.5)
	_slider.set_value(frac)
	_update()
	Game.changed.connect(_update)   # cash and prices move while it is open
	_arrange(two_cols())
	# The card's width decides, not how the phone is held (the signal's flag).
	Kit.layout_changed.connect(_on_layout)
	_field.focus_exited.connect(func(): _field.text = _plain(_amount))


func _put(name: String, c: Control) -> void:
	_parts[name] = c
	_order.append(name)
	add_child(c)


func _chip_text(p: float) -> String:
	## A quick amount: 25% / 50% / 75% / Max (paying a loan back: All, the
	## same steps as borrowing otherwise).
	if mode == "loan_pay" and p >= 1.0:
		return "All"
	return "Max" if p >= 1.0 else "%d%%" % int(p * 100.0)


func _make_terms() -> Segmented:
	## Loan: how soon you pay it back. Each choice says its interest held to
	## the end ("1 day · 10%"), from Game.loan_term(); 2 days is picked first.
	var labels: Array = []
	for i in Data.LOAN_TERMS.size():
		# A small phone at Extra text: the interest under the days, not a row too wide.
		labels.append(("%s · %s" if Kit.desktop or Kit.sheet_width() >= 320.0 else "%s\n%s") % [BankPage.term_name(i), BankPage.fee_pct(Game.loan_fee_now(i))])
	_term_seg = Segmented.new(labels)
	_term_seg.name = "LoanTerms"
	_term_seg.select(_term)
	_term_seg.changed.connect(func(i: int):   # Segmented ticks by itself
		_term = i
		_update()
		if Kit.desktop:
			_focus_field()   # back to the amount box: type, then Enter
		elif _field != null:
			_field.release_focus())
	return _term_seg


func _on_layout(_l: bool) -> void:
	# Kit re-sizes the card a frame later from its "wide_sheet" flag: set it
	# for the new size first (a tablet turned to a short window, or back).
	var p := get_parent()
	while p != null and not p.has_meta("wide_sheet"):
		p = p.get_parent()
	if p != null:
		p.set_meta("wide_sheet", wants_wide())
	_arrange(two_cols())   # the card's width decides, not the signal's flag


static func wants_wide() -> bool:
	## A wide two-column card only where the screen is short (a phone held
	## sideways) or on a computer. A tablet or a tall window has the height
	## for the centred 520 card in one column, the amount by its controls.
	## A low window (an 800 x 600 browser) is short enough to need two.
	return Kit.desktop or Kit.short or Kit.units.y < 720.0


static func two_cols() -> bool:
	## Two columns when the card Kit gives this sheet is wide enough for them.
	return Kit.sheet_width(wants_wide()) >= TWO_COL_W


func _arrange(land: bool) -> void:
	## Narrow card: one column in the original order. Wide card: what you own on
	## top (and, to convert, all coins in two rows of six), then two columns:
	## the amount and what you get on the left; the slider, quick amounts, the
	## amount box and the button on the right. The separate Close button hides
	## (a tap outside or a flick down still closes) so the button always fits.
	if _cols == null:
		_cols = HBoxContainer.new()
		_cols.add_theme_constant_override("separation", 20)
		_lcol = VBoxContainer.new()
		_rcol = VBoxContainer.new()
		for c in [_lcol, _rcol]:
			c.add_theme_constant_override("separation", 10)
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_cols.add_child(c)
		_go_row = HBoxContainer.new()
		_go_row.add_theme_constant_override("separation", 8)
	# The button pinned beside Close (a sheet too tall for the screen) stays there.
	var pinned: bool = not land and _go != null and _go.get_parent() != null and not (_go.get_parent() in [self, _go_row])
	for n in _order:
		if not (pinned and n == "go"):
			_detach(_parts[n])
	_detach(_cols)
	_detach(_go_row)
	add_theme_constant_override("separation", 10 if land else 11)   # 11: a 360 x 640 phone's sheet still fits over the tab bar, so a note never covers Close
	_close_button_visible(not land)
	if not land:
		for n in _order:
			if not (pinned and n == "go"):
				add_child(_parts[n])
		for n in ["field", "type", "go"]:
			(_parts[n] as Control).size_flags_horizontal = Control.SIZE_FILL
		return
	# Converting puts the coins on top; what you own then joins the left column
	# so the button still fits the short screen.
	var top: Array = ["grid"] if mode == "convert" else ["have", "terms"]   # "Into" stays portrait only; the loan's terms stay on top
	var left: Array = ["have", "big", "sub", "after", "warn"] if mode == "convert" else ["big", "sub", "after", "how", "warn"]   # "After" under the amount, as upright
	for n in top:
		if _parts.has(n):
			add_child(_parts[n])
	add_child(_cols)
	for n in left:
		if _parts.has(n):
			_lcol.add_child(_parts[n])
	for n in ["slider", "chips"]:
		_rcol.add_child(_parts[n])
	_rcol.add_child(_go_row)
	for n in ["field", "type", "go"]:
		(_parts[n] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_go_row.add_child(_parts[n])


func _close_button_visible(on: bool) -> void:
	## Kit puts the sheet's "Close" button after this content, in the same column.
	var col := get_parent()
	if col == null:
		if is_inside_tree():
			return
		ready.connect(func(): _close_button_visible(on), CONNECT_ONE_SHOT)
		return
	for ch in col.get_children():
		if ch is Button and (ch as Button).text == "Close":
			ch.visible = on


func _notification(what: int) -> void:
	# The column parts that aren't in use for this orientation sit outside the
	# tree; free them with the sheet, or each open leaks a few nodes (1.3 fix).
	if what == NOTIFICATION_PREDELETE:
		for c in [_cols, _go_row]:
			if c != null and is_instance_valid(c) and c.get_parent() == null:
				c.free()
		for n in _parts.keys():
			var p = _parts[n]   # no type: the pinned button (Kit._scroll_tall) may have gone first
			if is_instance_valid(p) and p.get_parent() == null:
				p.free()


static func _detach(c: Node) -> void:
	if c != null and c.get_parent() != null:
		c.get_parent().remove_child(c)


func show_field() -> void:
	## Swaps the "Type an amount" button for the amount box and focuses it.
	_type_btn.visible = false
	_field_box.visible = true
	_field.text = _plain(_amount)
	_field.grab_focus()


static func _field_style() -> StyleBoxFlat:
	## The amount box: raised fill, a thin border, so it reads as somewhere to type.
	var sb := UI.box(UI.RAISED, 12, 14, 0)
	sb.border_color = UI.TRACK
	sb.set_border_width_all(1)
	return sb


static func _plain(v: float) -> String:
	## An amount for the box, without the £ (the box shows its own).
	return "" if v <= 0.0 else Game.money(v).replace(Game.CUR, "")


func _book() -> Dictionary:
	return Game.shares if kind == "share" else Game.coins


func _max_value() -> float:
	## The most this trade can move, in £.
	if mode == "buy" or mode == "chips_in":
		return maxf(0.0, Game.cash)   # cash in the minus: nothing to spend, never a negative amount
	if mode == "chips_out":
		return Game.chips()
	if mode == "bank_in":
		return maxf(0.0, Game.cash)
	if mode == "bank_out":
		return Game.savings()
	if mode == "bot_in":
		return maxf(0.0, minf(Game.cash, Game.bot_room()))   # 1.8: up to the bot's size limit
	if mode == "bot_out":
		return Game.bot_value()
	if mode == "loan":
		return Game.loan_limit()
	if mode == "loan_pay":
		return maxf(0.0, minf(Game.cash, Game.loan_owed()))   # any amount, up to all of it
	return Game.holding(_book(), sym) * Game.price(sym)


func _paint_targets() -> void:
	if _into == null:
		return
	_into.text = "          Into " + String(Data.coin(to_sym)[1]) + "  " + UI.DROP   # room for the logo
	_into_tile.sym = to_sym
	_into_tile.col = UI.asset_color(to_sym)
	_into_tile.queue_redraw()


static func typed_amount(t: String) -> float:
	## "2,500", "£2.5K", "3m", "1.2 bn": the box shows amounts like £3B, so it
	## reads them too ("2M" was once £2). Any other word is no amount.
	var s := t.replace("£", "").replace(",", "").replace(" ", "").to_lower()
	var n := s.length()
	while n > 0 and not (s[n - 1] >= "0" and s[n - 1] <= "9") and s[n - 1] != ".":
		n -= 1
	var unit := s.substr(n)
	var x: float = {"": 1.0, "k": 1e3, "m": 1e6, "b": 1e9, "bn": 1e9, "t": 1e12, "tn": 1e12}.get(unit, 0.0)
	if x == 0.0:
		for u in Game.BIG_UNITS:   # the game's own names for bigger numbers
			if String(u[1]).to_lower() == unit:
				x = float(u[0])
	return s.substr(0, n).to_float() * x


func _on_typed(t: String) -> void:
	var v := typed_amount(t)
	var mx := _max_value()
	if mx <= 0.0:
		return
	_typing = true
	_typed = maxf(0.0, v)
	frac = clampf(v / mx, 0.0, 1.0)
	_slider.set_value(frac)
	_update()
	_typing = false


func _lock_over() -> bool:
	return Game.staked(sym) > 0.0 and Game.stake_left(sym) <= 0.0


func _update() -> void:
	var p := Game.price(sym)
	var free := Game.holding(_book(), sym)
	var mx := _max_value()
	if _typed >= 0.0:
		frac = clampf(_typed / mx, 0.0, 1.0) if mx > 0.0 else 0.0
		_slider.set_value(frac)
	var amount := mx * frac
	_amount = amount
	var units := amount / p if p > 0.0 else 0.0
	# Set once, at the end: hiding it and showing it again on every tick lost
	# the finger that was on it, and a swiped sheet stayed where it was.
	var warn_on := false
	if mode == "bank_in" or mode == "bank_out":
		var dep := mode == "bank_in"
		_have.text = "Cash %s · Saved %s" % [Game.money(Game.cash), Game.money(Game.savings())]
		_big.text = Game.money_short(amount)
		# What the savings would really earn an hour afterwards (after the cap).
		var left_saved := Game.savings() + (amount if dep else -amount)
		var full := BankPage.full_rate_up_to()
		_sub.text = "Then earns %s" % UI.per_h(BankPage.saved_earns(left_saved))
		if dep and left_saved > full * 1.001:
			_sub.text += " (only the first %s earns)" % Game.money_short(full)
		_after.text = "After: %s saved · %s cash" % [Game.money_short(Game.savings() + (amount if dep else -amount)), Game.money_short(Game.cash + (-amount if dep else amount))]
		_go.text = ("Deposit · " if dep else "Withdraw · ") + Game.money_short(amount)
	elif mode == "bot_in" or mode == "bot_out":
		# 1.8: the Bot Trader. A withdrawal pays exactly this; a deposit buys
		# shares at once, so its balance shows the spread straight away.
		var inn := mode == "bot_in"
		_have.text = "Cash %s · In the bot %s" % [Game.money(Game.cash), Game.money(Game.bot_value())]
		_big.text = Game.money_short(amount)
		if inn:
			_sub.text = "Up to %s in all (its size limit)" % Game.money_short(Game.bot_cap())
		else:
			_sub.text = "Its shares are sold at the price less the %s%% spread" % str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))
		_after.text = "After: %s in the bot · %s cash" % [Game.money_short(Game.bot_value_after(amount) if inn else maxf(0.0, Game.bot_value() - amount)), Game.money_short(Game.cash + (-amount if inn else amount))]
		_go.text = ("Deposit · " if inn else "Withdraw · ") + Game.money_short(amount)
	elif mode == "loan":
		# What this term costs, as take_loan will set it up (Game.loan_quote).
		var q := Game.loan_quote(amount, _term)
		_have.text = "Up to %s" % Game.money_short(Game.loan_limit())
		_big.text = Game.money_short(amount)
		_sub.text = "Pay back %s in all: %d payments, every %s, first %s" % [Game.money_short(float(q["total"])), int(q["count"]), Plain.hours(float(q["every_h"])), Game.money_short(float(q["payment"]))]
		# A phone keeps the rules behind "How loans work".
		_after.text = BankPage.loan_rule_text() + " Shorter is cheaper. Pay early any time for less." if Kit.desktop else ""
		if Game.savings() >= 0.01:
			_after.text = (_after.text + " Savings earn nothing while you owe.").strip_edges()
		_after.visible = _after.text != ""
		_go.text = "Borrow · " + Game.money_short(amount)
	elif mode == "loan_pay":
		# Paying back early: interest so far first, then what you owe (Game.pay_loan).
		var owed := Game.loan_owed()
		var all := amount >= owed - 0.005
		var saves := Game.loan_pay_saves(amount)
		_have.text = "Pay off now %s · Cash %s" % [Game.money_short(owed), Game.money_short(Game.cash)]
		_big.text = Game.money_short(amount)
		_sub.text = ("Saves you %s" % Game.money_short(saves)) if Game.loan_interest_rate() > 0.0 and saves >= 0.01 else ""
		if Game.cash < 0.01:
			_sub.text = "Cash is in the minus" if Game.cash < 0.0 else "No cash to pay with"
			if Game.chips() >= 0.01:
				_sub.text += ". Cash out some chips first."
		if all:
			_after.text = "After: no loan · %s cash" % Game.money_short(Game.cash - amount)
		else:
			# Still to pay if held to the end: today's total less this and what it saves.
			_after.text = "After: %s left to pay · %s cash" % [Game.money_short(maxf(0.0, Game.loan_left_total() - amount - saves)), Game.money_short(Game.cash - amount)]
		_go.text = ("Pay it all · " if all else "Pay back · ") + Game.money_short(amount)
	elif mode == "chips_in" or mode == "chips_out":
		var inn := mode == "chips_in"
		_have.text = "Cash %s · Chips %s" % [Game.money(Game.cash), Game.money(Game.chips())]
		_big.text = Game.money_short(amount)
		_sub.text = "Cash is in the minus" if inn and Game.cash < 0.0 else ""
		_after.text = "After: %s chips · %s cash" % [Game.money_short(Game.chips() + (amount if inn else -amount)), Game.money_short(Game.cash + (-amount if inn else amount))]
		_go.text = ("Buy chips · " if inn else "Cash out · ") + Game.money_short(amount)
	elif mode == "buy":
		_big.text = Game.money_short(amount)
		_sub.text = "%s %s at %s" % [InvestPage.qty_short(units), sym, AssetDetail.price_text(p)]
		var lk := Game.staked(sym) if kind == "coin" else 0.0
		_have.text = "Cash %s · You own %s %s" % [Game.money(Game.cash), AssetDetail.qty_sum([free, lk]), sym]
		_after.text = "After: %s %s" % [AssetDetail.qty_sum([free, lk, units]), sym]
		if Kit.desktop:
			# A computer: the big figure is what you get; what you pay is in the box and on the button.
			_big.text = "%s %s" % [InvestPage.qty_short(units), sym]
			_sub.text = "at %s" % AssetDetail.price_text(p)
			_after.text += " · %s cash" % Game.money_short(Game.cash - amount)
		if Game.cash < 0.0:
			_sub.text = "Cash is in the minus"
		if kind == "share":
			# A big buy can push your other sectors under their minimum: every
			# share then pays less a day. Say so before the buy.
			var sb := Game.sector_bonus_if(sym, amount)
			if int(sb["lost"]) > 0 and float(sb["now"]) - float(sb["after"]) >= 0.005:
				warn_on = true
				_warn_l.text = "All your shares will pay less: sector bonus %s, now %s. Each sector must stay at least %d%% of your shares." % [AssetDetail.bonus_text(float(sb["after"])), AssetDetail.bonus_text(float(sb["now"])), int(round(Data.SHARE_SECTOR_MIN * 100.0))]
		_go.text = "Buy · " + Game.money_short(amount)
	else:
		var got := amount * (1.0 - Data.SELL_SPREAD)
		if Game.staked(sym) > 0.0:
			# Some are locked: say which part can move ("Free" is what this trades).
			_have.text = "Free %s · Locked %s %s" % [InvestPage.qty_short(free), InvestPage.qty_short(Game.staked(sym)), sym]
		else:
			_have.text = "You own %s %s · %s" % [InvestPage.qty_short(free), sym, Game.money_short(free * p)]
		_big.text = "%s %s" % [InvestPage.qty_short(units), sym]
		if mode == "lock":
			# The real rate once these are locked (after the limit on all locks).
			var la := AssetDetail.lock_after(sym, units)
			# "8.6% a day · £354 /h": the rate and the £ an hour of the whole lock after this.
			_sub.text = "%s a day" % AssetDetail.pct_text(float(la["day"])) + ((" · " + UI.per_h(float(la["hour"]))) if float(la["hour"]) >= 0.01 else "")
			if Kit.desktop and float(la["hour"]) >= 0.01:
				_big.text = Game.money_short(float(la["hour"]))   # (the big type is all capitals: "/H" reads wrong)
				_sub.text = "an hour · %s a day" % AssetDetail.pct_text(float(la["day"])) + (", all you have locked" if Game.staked(sym) > 0.0 else "")
			# Lock earnings left: what more locks can still earn an hour, for all
			# coins together. Past it, the extra coins earn nothing more.
			var room := Game.stake_room_left()
			var adds := units * Game.stake_rate(sym) * p
			var over := units > 0.0 and adds > room + 0.01
			# The room left only matters near the limit: the cap's line when the
			# rate is cut, a warning when this lock goes past it.
			if bool(la["capped"]) and not over:
				_sub.text += "\n" + AssetDetail.lock_limit_text()
			var warns: Array = []
			if over:
				warns.append(("Only %s of this %s earns (lock cap)." % [UI.per_h(room), UI.per_h(adds)]) if room > 0.0 else "Lock cap reached: this adds nothing.")
			warns.append(("Restarts %s lock" if Game.staked(sym) > 0.0 else "Locked for %s") % Plain.hours(Data.STAKE_LOCK_H))
			warn_on = not warns.is_empty()
			_warn_l.text = "\n".join(warns)
			_after.text = "After: %s %s free · %s locked" % [InvestPage.qty_short(maxf(0.0, free - units)), sym, AssetDetail.qty_pair(Game.staked(sym), units)]
			_go.text = "Lock · %s %s" % [InvestPage.qty_short(units), sym]
			if _lock_over():
				# It ended with the sheet open: a lock now would hold the ready coins again.
				if Kit.desktop:
					_big.text = "%s %s" % [InvestPage.qty_short(Game.staked(sym)), sym]   # what comes back
				_sub.text = "Your lock has ended. Unlock first, then lock again."
				_after.text = "After: %s %s free" % [AssetDetail.qty_sum([free, Game.staked(sym)]), sym]
				warn_on = false
				_go.text = "Unlock · %s %s" % [InvestPage.qty_short(Game.staked(sym)), sym]
		elif mode == "sell":
			_sub.text = "You get %s (%s%% fee)" % [Game.money_short(got), str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))]
			_after.text = "After: %s %s left" % [InvestPage.qty_short(maxf(0.0, free - units)), sym]
			_go.text = "Sell · " + Game.money_short(got)
			if Kit.desktop:
				_big.text = Game.money_short(got)
				_sub.text = "for %s %s at %s · %s%% fee" % [InvestPage.qty_short(units), sym, AssetDetail.price_text(p), str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))]
				_after.text += " · %s cash" % Game.money_short(Game.cash + got)
		else:
			var tp := Game.price(to_sym)
			var to_units := got / tp if tp > 0.0 else 0.0
			_sub.text = "Becomes %s %s (%s%% fee)" % [InvestPage.qty_short(to_units), to_sym, str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))]
			_after.text = "After: %s %s left · %s %s" % [InvestPage.qty_short(maxf(0.0, free - units)), sym, AssetDetail.qty_pair(Game.holding(Game.coins, to_sym), to_units), to_sym]
			_go.text = "Convert into %s" % String(Data.coin(to_sym)[1])
			if Kit.desktop:
				_big.text = "%s %s" % [InvestPage.qty_short(to_units), to_sym]
				_sub.text = "for %s %s · %s%% fee" % [InvestPage.qty_short(units), sym, str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))]
	_warn.visible = warn_on
	_sub.visible = _sub.text != ""   # chips need no line here
	Page.set_enabled(_go, amount >= 0.01 or (mode == "lock" and _lock_over()))
	# A box you haven't typed in (a computer opens with it chosen) follows the button too.
	if _field.has_focus() and not _typing and _typed < 0.0 and frac > 0.0 and _field.text != "" and _field.get_selected_text() == _field.text:
		if _field.text != _plain(amount):
			_field.text = _plain(amount)
			_field.select_all()
	elif not _typing and not _field.has_focus():
		_field.text = "" if frac <= 0.0 else _plain(amount)


func _process(_d: float) -> void:
	# Lift the sheet so the amount box and button sit above the phone keyboard.
	if _panel == null:
		# The card itself (Kit may wrap a tall sheet's content in a scroll view).
		var n := get_parent()
		while n != null and not (n is GlassPanel):
			n = n.get_parent()
		_panel = n as Control
		return
	var kb := 0.0
	if _field.has_focus() and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) and not WebHost.on():   # (a browser: web_page.html lifts the game)
		var win := float(DisplayServer.window_get_size().y)
		kb = float(DisplayServer.virtual_keyboard_get_height()) * get_viewport_rect().size.y / maxf(1.0, win)
	if kb > 0.0 and is_nan(_rest_y):
		_rest_y = _panel.position.y
	if is_nan(_rest_y):
		return
	var lift := 0.0
	if kb > 0.0:
		var bottom := _go.global_position.y + _go.size.y + 12.0 - (_panel.position.y - _rest_y)
		lift = maxf(0.0, bottom - (get_viewport_rect().size.y - kb))
	_panel.position.y = _rest_y - lift
	if kb <= 0.0:
		_rest_y = NAN


func _on_go() -> void:
	## The trade button: not the tap that opened the sheet (GO_GUARD_MS).
	if not BusinessPage.once(self, GO_GUARD_MS):
		return
	_confirm()


func _confirm() -> void:
	if _done:
		return   # a fast second tap while the sheet slides away must not trade again
	_update()   # trade exactly what the button shows right now
	var ok := false
	var msg := ""
	match mode:
		"buy":
			var spend := minf(_amount, Game.cash)
			ok = Game.buy_asset(kind, sym, spend)
			msg = "Bought %s · %s" % [sym, Game.money_short(spend)]
		"sell":
			var got := Game.sell_asset(kind, sym, frac)
			ok = got > 0.0
			msg = "Sold for " + Game.money_short(got)
		"convert":
			var n := Game.convert_coin(sym, to_sym, frac)
			ok = n > 0.0
			msg = "Now %s %s more" % [InvestPage.qty_short(n), to_sym]
		"lock":
			if _lock_over():
				msg = "Unlocked %s %s" % [InvestPage.qty_short(Game.staked(sym)), sym]
				ok = Game.unstake(sym)
			else:
				ok = Game.stake(sym, frac)
				msg = "Locked for %d hours" % int(Data.STAKE_LOCK_H)
		"bank_in":
			ok = Game.deposit(_amount)
			msg = "Saved " + Game.money_short(_amount)
		"bank_out":
			ok = Game.withdraw(_amount)
			msg = "Withdrew " + Game.money_short(_amount)
		"bot_in":
			ok = Game.bot_deposit(_amount)
			msg = "Into the bot · " + Game.money_short(_amount)
		"bot_out":
			var got := Game.bot_withdraw(INF if frac >= 0.9999 and _typed < 0.0 else _amount)
			ok = got > 0.0
			msg = "Out of the bot · " + Game.money_short(got)
		"loan":
			ok = Game.take_loan(_amount, _term)
			msg = "Borrowed " + Game.money_short(_amount)
		"loan_pay":
			# All (not typed): all your cash on offer, so it covers the interest
			# to this second (pay_loan takes no more than the loan costs now).
			var paid := Game.pay_loan(Game.cash if frac >= 0.9999 and _typed < 0.0 else _amount)
			ok = paid > 0.0
			msg = ("Loan paid off · " if Game.loan().is_empty() else "Paid back ") + Game.money_short(paid)
		"chips_in":
			ok = Game.buy_chips(_amount)
			msg = "Chips · " + Game.money_short(_amount)
		"chips_out":
			ok = Game.cash_out(_amount)
			msg = "Cashed out " + Game.money_short(_amount)
	if ok:
		_done = true
		Kit.haptic("success")
		Kit.drop_stale_toasts()
		Kit.toast(msg, true)
		Game.flush_changes()
		Kit.close_top()
	else:
		Kit.haptic("error")
		Motion.shake(_go)
		if mode in ["buy", "convert", "lock"] and Game.trade_block_reason(kind) != "":
			Kit.toast(Game.trade_block_reason(kind))   # 1.7: shares and coins need their app on the PC


class AmountSlider extends Control:
	## A thick, easy slider: drag anywhere on it. Takes the touch, so the sheet
	## behind doesn't slide.
	signal changed(v: float)
	var value := 0.0
	var slim := false:   # desktop: a thin track and a small knob (the mouse is precise)
		set(v):
			slim = v
			custom_minimum_size.y = 24 if v else 48
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
	var _drag := false
	var _from := Vector2.ZERO
	var _way := 0   # a finger: 0 not clear yet, 1 across (sets the amount), 2 up or down (scrolls the sheet)
	const WAY_PX := 8.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 48)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_value(v: float) -> void:
		value = clampf(v, 0.0, 1.0)
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			if e.pressed:
				_from = e.position
				_way = 1 if Kit.desktop else 0
			# A finger's tap sets it on release: a swipe up the sheet that
			# began here must not change the amount.
			if e.pressed == Kit.desktop and _way != 2:
				_set_from(e.position.x)
			accept_event()
		elif e is InputEventMouseMotion and _drag and Kit.let_go(e):
			_drag = false
		elif e is InputEventMouseMotion and _drag:
			var d: Vector2 = (e.position - _from).abs()
			if _way == 0 and maxf(d.x, d.y) >= WAY_PX:
				_way = 2 if d.y > d.x else 1
			if _way == 1:
				_set_from(e.position.x)
			elif _way == 2:
				_scroll_by(e.relative.y)
			accept_event()

	func _scroll_by(dy: float) -> void:
		var n := get_parent()
		while n != null and not (n is ScrollContainer):
			n = n.get_parent()
		if n != null:
			(n as ScrollContainer).scroll_vertical -= roundi(dy)

	const PAD := 14.0   # the knob's radius: it stays inside the sheet at Max, the track lines up with the chips

	func _pad() -> float:
		return 8.0 if slim else PAD

	func _set_from(x: float) -> void:
		var pad := _pad()
		var v := clampf((x - pad) / maxf(1.0, size.x - pad * 2.0), 0.0, 1.0)
		# Gentle snaps at the quarters, with a tick you can feel.
		for q in [0.0, 0.25, 0.5, 0.75, 1.0]:
			if absf(v - q) < 0.02:
				if absf(value - q) > 0.001:
					Kit.haptic("selection")
				v = q
		value = v
		queue_redraw()
		changed.emit(value)

	func _draw() -> void:
		var pad := _pad()
		var y := size.y * 0.5
		var w := size.x - pad * 2.0
		if slim:
			draw_line(Vector2(pad, y), Vector2(pad + w, y), UI.TRACK, 4.0, true)
			draw_line(Vector2(pad, y), Vector2(pad + w * value, y), UI.TEXT, 4.0, true)
			for q in [0.25, 0.5, 0.75]:
				draw_circle(Vector2(pad + w * q, y), 2.0, UI.SUB)
			draw_circle(Vector2(pad + w * value, y), 8.0, UI.TEXT)
			return
		draw_line(Vector2(pad, y), Vector2(pad + w, y), UI.TRACK, 8.0, true)
		draw_line(Vector2(pad, y), Vector2(pad + w * value, y), UI.TEXT, 8.0, true)
		for q in [0.25, 0.5, 0.75]:
			draw_circle(Vector2(pad + w * q, y), 3.0, UI.SUB)
		draw_circle(Vector2(pad + w * value, y), 14.0, UI.TEXT)
		draw_circle(Vector2(pad + w * value, y), 6.0, UI.INK)


# ---- desktop (Kit.desktop) ---------------------------------------------------
# A centred order dialog: what you have, an amount box that has the keyboard
# from the start (type, then Enter), 25/50/75/Max beside it, a slim slider,
# what you get and what's left, and the button at the bottom right. Esc or a
# click outside closes it. The numbers are the same _update() as on phones.

var _field_edge: StyleBoxFlat


func _ready_desk() -> void:
	set_process(false)   # no phone keyboard to lift the card above
	add_theme_constant_override("separation", 12)
	_have = UI.label("", Kit.fs_secondary(), Plain.sub_col())
	_have.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_have)
	if mode == "loan":
		add_child(_make_terms())
	if mode == "convert":
		to_sym = "BTC" if sym != "BTC" else "ETH"
		_into = Kit.drop_pill("")
		_into.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_into.tooltip_text = "The coin to convert into"
		UI.paint_outline(_into, UI.TEXT, 8)
		_into_tile = AssetTile.new(to_sym, 20.0)
		_into_tile.position = Vector2(10, 6)
		_into.add_child(_into_tile)
		_into.pressed.connect(func():
			var opts: Array = []
			for c in Data.COINS:
				if c[0] != sym:
					opts.append([String(c[0]), String(c[1])])
			Kit.pick("Convert into", opts, to_sym, func(v):
				to_sym = String(v)
				_paint_targets()
				_update()
				_focus_field()))
		add_child(_into)
		_paint_targets()
	# The amount: a box with £, then the quick amounts.
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 8)
	add_child(ar)
	var fb := PanelContainer.new()
	_field_edge = UI.box(UI.PANEL, 8, 12, 0)
	_field_edge.set_border_width_all(1)
	_field_edge.border_color = UI.DIM
	fb.add_theme_stylebox_override("panel", _field_edge)
	fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar.add_child(fb)
	_field_box = fb
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 6)
	fb.add_child(fh)
	var cur := UI.label(Game.CUR, (Kit.fs_body() + 2) if Kit.desktop else FIELD_FS, Plain.sub_col())
	cur.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fh.add_child(cur)
	_field = LineEdit.new()
	_field.name = "Amount"
	_field.placeholder_text = "Amount"
	_field.select_all_on_focus = true
	_field.custom_minimum_size = Vector2(0, Kit.primary_h())
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.add_theme_font_override("font", UI.SEMI)
	_field.add_theme_font_size_override("font_size", (Kit.fs_body() + 2) if Kit.desktop else FIELD_FS)
	_field.add_theme_color_override("font_color", UI.TEXT)
	_field.add_theme_color_override("font_placeholder_color", Plain.sub_col())
	for st in ["normal", "focus", "read_only"]:
		_field.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	_field.tooltip_text = "Type an amount in pounds, then Enter"
	_field.text_changed.connect(_on_typed)
	_field.text_submitted.connect(func(_t: String): _confirm())
	_field.gui_input.connect(func(e: InputEvent):
		# Esc closes the dialog (a LineEdit would only drop the keyboard).
		var k := e as InputEventKey
		if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			_field.accept_event()
			Kit.close_top())
	_field.focus_entered.connect(func(): _field_edge.border_color = Plain.sub_col())
	_field.focus_exited.connect(func():
		_field_edge.border_color = UI.DIM
		_field.text = _plain(_amount))
	fh.add_child(_field)
	for p in [0.25, 0.5, 0.75, 1.0]:
		var pv: float = p
		var b := DeskUI.button(_chip_text(pv), "secondary", "All of it" if pv >= 1.0 else "%d%% of the most you can" % int(pv * 100.0))
		b.custom_minimum_size = Vector2(56, Kit.primary_h())
		b.pressed.connect(func():
			_field.release_focus()
			_typed = -1.0
			frac = pv
			_slider.set_value(pv)
			_update()
			_focus_field())
		ar.add_child(b)
	_slider = AmountSlider.new()
	_slider.slim = true
	_slider.changed.connect(func(v: float):
		_field.release_focus()
		_typed = -1.0
		frac = v
		_update())
	add_child(_slider)
	add_child(DeskUI.hairline())
	# What you trade and what you get as one block (the big figure with its
	# result right under it), then what's left after.
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 2)
	add_child(rv)
	_big = UI.display("", Kit.fs_title())
	rv.add_child(_big)
	_sub = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_sub)
	_after = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_after.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_after)
	var wh := HBoxContainer.new()
	wh.add_theme_constant_override("separation", 8)
	wh.visible = false
	add_child(wh)
	_warn = wh
	var wi := Icon.new("clock" if mode == "lock" else "info", UI.TEXT, 16.0)
	wi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wh.add_child(wi)
	_warn_l = UI.label("", Kit.fs_secondary(), UI.TEXT)
	_warn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_warn_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wh.add_child(_warn_l)
	# The buttons, at the bottom right: the trade first, then Cancel.
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 8)
	bh.alignment = BoxContainer.ALIGNMENT_END
	add_child(bh)
	var cancel := DeskUI.button("Cancel", "plain")
	cancel.custom_minimum_size = Vector2(96, Kit.primary_h())
	cancel.pressed.connect(func(): Kit.close_top())
	_go = DeskUI.button("", "primary")
	_go.custom_minimum_size.x = 168
	_go.tooltip_text = "Enter does this too. Esc closes"
	_go.focus_mode = Control.FOCUS_ALL
	_go.pressed.connect(func():
		if _go.get_meta("blocked", false):
			Motion.shake(_go)
			return
		_on_go())
	bh.add_child(_go)
	bh.add_child(cancel)
	frac = {"buy": 0.1, "lock": 1.0, "chips_in": 0.1, "chips_out": 1.0, "bank_in": 0.5, "bank_out": 1.0, "loan": 0.5, "loan_pay": 1.0, "bot_in": 0.5, "bot_out": 1.0}.get(mode, 0.5)
	_slider.set_value(frac)
	_update()
	Game.changed.connect(_update)
	_focus_field()


func _focus_field() -> void:
	## The amount box has the keyboard: type a number, then Enter.
	await get_tree().process_frame
	if is_instance_valid(_field) and _field.is_visible_in_tree() and not _done:
		_field.grab_focus()
