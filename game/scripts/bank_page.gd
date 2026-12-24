class_name BankPage
extends Page
## The bank: savings that earn interest every hour, fixed terms that lock
## cash for 1, 3 or 7 days at a set rate, and one loan at a time on a term of
## 1, 2 or 4 days, paid back in payments or early, any amount.

const DAYS := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

var _saved: Label
var _pause_card: Control
var _pause_l: Label
var _rate: Label
var _full: Label
var _loan_title: Label
var _loan_line: Label
var _loan_btn: Button
var _minus: Label
var _dots: HBoxContainer
var _paid_l: Label
var _room_l: Label
var _week_l: Label
var _opt_rows: Array = []   # [Row, days, rate]
var _run_card: VBoxContainer
var _run_sig := "-"
var _cols: TwoColMove
var _loan_wrap: Control   # the loan card (phone) or panel (desktop): first on the page while a loan runs
var _sav_wrap: Control    # the savings card the loan card goes back under
var _dk_what: Control     # desktop: the figures panel the loan row goes above
var _deposit: Button   # off (with the reason) while you owe: savings earn nothing then
var _auto_sw: Switch   # auto deposit (1.4.x)
var _auto_l: Label     # what auto deposit has banked, or why earnings go to cash now


func _init(pushed := true) -> void:
	super("Bank", true)
	wide = true   # wide screens: savings and the loan on the left, fixed terms on the right
	if Kit.desktop and pushed:
		set_meta("desk_full", true)   # a computer: the whole section area, not the inspector (main.gd)


static func desk_section() -> Page:
	## A computer's Bank sidebar section (1.4): the same page, hosted as a
	## section instead of pushed over one (no "desk_full", no Back).
	return BankPage.new(false)


func build() -> void:
	Game.unlock_seen("bank")   # C1: looked at, so no more New
	if Kit.desktop:
		_build_desk()
		return
	body.add_child(ClaimList.new(["term"]))   # ended terms wait here for a tap
	# While a loan runs: one banner says savings and terms are paused (not a line on every row).
	var pcv := card()
	_pause_card = pcv.get_parent()
	_pause_card.name = "PausedBanner"
	var pb := padded(pcv, 16, 12)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 12)
	pb.add_child(prow)
	var pic := Icon.new("lock", UI.WARN, 20.0)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(pic)
	_pause_l = UI.label("Savings and fixed terms are paused until your loan is paid off.", UI.FS_SECONDARY, UI.TEXT)
	_pause_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(_pause_l)
	_pause_card.visible = false
	var sc := card()
	var sp := padded(sc, 16, 14)
	sp.add_child(UI.label("Savings", UI.FS_CAPTION, UI.SUB))
	_saved = UI.display("", 40)
	sp.add_child(_saved)
	_rate = UI.label("", UI.FS_SECONDARY, UI.TEXT)
	sp.add_child(_rate)
	_full = UI.label("", UI.FS_CAPTION, UI.SUB)
	sp.add_child(_full)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	sp.add_child(row)
	for spec in [["Deposit", "bank_in", true], ["Withdraw", "bank_out", false]]:
		var b := UI.pill(String(spec[0]), UI.TEXT if spec[2] else UI.RAISED, UI.INK if spec[2] else UI.TEXT, 17, 24)
		b.custom_minimum_size = Vector2(0, UI.BTN_PRIMARY_H)   # the same pair as Buy and Sell on a coin
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not spec[2]:
			Plain.outline(b)   # Deposit is the filled one; Withdraw is an outline
		var m: String = spec[1]
		if m == "bank_in":
			_deposit = b
		b.pressed.connect(func(): _on_move(m))
		Kit.press_fx(b)
		row.add_child(b)
	# Auto deposit: a switch, with what it has banked (or why it waits) under it.
	var ab := HBoxContainer.new()
	ab.name = "AutoDeposit"
	ab.add_theme_constant_override("separation", 12)
	sp.add_child(ab)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 0)
	av.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ab.add_child(av)
	av.add_child(UI.label("Auto deposit", UI.FS_SECONDARY, UI.TEXT))
	_auto_l = UI.label("", UI.FS_CAPTION, UI.SUB)
	_auto_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	av.add_child(_auto_l)
	_auto_sw = _make_auto_switch()
	ab.add_child(_auto_sw)

	# Fixed terms: lock cash for a set time at a set rate; the return is shown
	# before you commit.
	var th := HBoxContainer.new()
	body.add_child(th)
	var tl := UI.label("Fixed terms", UI.FS_BODY, UI.TEXT, true)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(tl)
	_room_l = UI.label("", UI.FS_CAPTION, UI.SUB)
	_room_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(_room_l)
	var oc := card()
	var first := true
	for r in Game.term_rates():
		if not first:
			separator(oc, 16)
		first = false
		var orow := Row.new("", "", true)
		var d := int(r["days"])
		var rate := float(r["rate"])
		orow.pressed.connect(func(): _open_term_sheet(d, rate))
		oc.add_child(orow)
		orow.wrap_sub()   # wraps at big text, never "..."
		_opt_rows.append([orow, d, rate])
	# What a week of each pays, side by side: terms of 1, 3 and 7 days compare by this.
	var fp := padded(oc, 16, 12)
	_week_l = UI.label("", UI.FS_CAPTION, UI.SUB)
	_week_l.name = "Week"
	_week_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fp.add_child(_week_l)
	_run_card = card()
	_run_card.visible = false

	var lc := card()
	_loan_wrap = lc.get_parent()
	_sav_wrap = sc.get_parent()
	var lp := padded(lc, 16, 14)
	_loan_title = UI.label("", UI.FS_BODY, UI.TEXT, true)
	lp.add_child(_loan_title)
	_loan_line = UI.label("", UI.FS_CAPTION, UI.SUB)
	_loan_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lp.add_child(_loan_line)
	# Payments as segments: paid ones lit, the rest a quiet track, with words under.
	_dots = HBoxContainer.new()
	_dots.add_theme_constant_override("separation", 4)
	lp.add_child(_dots)
	for i in dots_max():   # up to 12 payments (the 4-day term)
		var d := ColorRect.new()
		d.custom_minimum_size = Vector2(0, 6)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_dots.add_child(d)
	_paid_l = UI.label("", UI.FS_CAPTION, UI.SUB)
	lp.add_child(_paid_l)
	_loan_btn = UI.secondary_btn("")
	_loan_btn.pressed.connect(_on_loan)
	Kit.press_fx(_loan_btn)
	lp.add_child(_loan_btn)
	_minus = UI.label("", UI.FS_CAPTION, UI.DOWN)
	_minus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_minus)
	body.move_child(_minus, _pause_card.get_index())   # first: it is why nothing can be bought, and it sat a screen and a half down
	# Narrow: one column, as built. Wide (Plain.two_cols()): savings and the loan on
	# the left, the fixed terms beside them. Nodes move, nothing is rebuilt.
	_cols = TwoColMove.new(body, [sc.get_parent(), lc.get_parent()], [th, oc.get_parent(), _run_card.get_parent()], 0.5)
	_fit_cols.call_deferred()
	Kit.layout_changed.connect(_fit_cols)   # after TwoColMove's own Kit.wide
	resized.connect(_fit_cols.bind(false), CONNECT_DEFERRED)   # a resize within one size class


func _fit_cols(_l := false) -> void:
	_cols.apply(Plain.two_cols())
	_place_loan()


func _place_loan() -> void:
	## While a loan runs its card (owed, Pay back, next payment) is the top of
	## the page, above the greyed savings and terms; with no loan it sits
	## where it always did (the Borrow card under savings).
	if _loan_wrap == null or not is_instance_valid(_loan_wrap) or _loan_wrap.get_parent() == null:
		return
	var has := not Game.loan().is_empty()
	var par := _loan_wrap.get_parent()
	if Kit.desktop:
		# The loan panel leads its row, and the row leads the figures.
		if _dk_split != null and _dk_what != null and _dk_what.get_parent() == _dk_split.get_parent():
			var at := _dk_what.get_index()
			if has and _dk_split.get_index() > at:
				_dk_split.get_parent().move_child(_dk_split, at)
			elif not has and _dk_split.get_index() < _dk_what.get_index():
				_dk_split.get_parent().move_child(_dk_split, _dk_what.get_index())
		par.move_child(_loan_wrap, 0 if has else par.get_child_count() - 1)
		return
	if has:
		if par == body:
			par.move_child(_loan_wrap, _pause_card.get_index())   # above the paused banner
		else:
			par.move_child(_loan_wrap, 0)
	elif _sav_wrap != null and _sav_wrap.get_parent() == par:
		par.move_child(_loan_wrap, _sav_wrap.get_index() + 1)


func refresh() -> void:
	if _saved == null:
		return
	_saved.text = Game.money(Game.savings())
	# The real £ an hour (after the cap), and where the full rate stops.
	var full := full_rate_up_to()
	if Game.savings() >= 0.01:
		_rate.text = "Earns %s /h" % Game.money_short(Game.savings_per_hour())
	else:
		_rate.text = "Earns %s%% /h" % _pct(Data.BANK_RATE_H)
	_full.text = ("Only the first %s earns" if Game.savings() > full * 1.001 else "Earns on up to %s") % Game.money_short(full)
	if paused():
		# Borrow or save, never both: no interest while a loan runs.
		_rate.text = PAUSED
		_full.text = "Resumes when the loan is paid"
		if not Kit.desktop:
			_rate.visible = false   # the banner above says it once
			_full.visible = false
	elif not Kit.desktop:
		_rate.visible = true
		_full.visible = true
	if not Kit.desktop and _pause_card != null:
		_pause_card.visible = paused()
	_dim_paused()
	_place_loan()
	var l := Game.loan()
	var has := not l.is_empty()
	var count := Game.loan_payments()
	_dots.visible = has
	_paid_l.visible = has
	if has:
		var left := int(l["left"])
		var paid := count - left
		# The one thing that matters soon, in bold: the next payment.
		_loan_title.text = "Next payment %s in %s" % [Game.money_short(Game.loan_next_payment()), Plain.dur(maxf(0.0, float(l["next"]) - Game.now()))]
		_loan_line.text = loan_owe_text()
		for i in _dots.get_child_count():
			(_dots.get_child(i) as ColorRect).visible = i < count   # each loan keeps its own count
			(_dots.get_child(i) as ColorRect).color = UI.TEXT if i < paid else UI.TRACK
		_paid_l.text = "%d of %d paid · %s" % [paid, count, loan_fee_text()]
		_loan_btn.text = "Pay back"
		_loan_btn.tooltip_text = "Pay back any amount now, for less interest"
		if Kit.desktop:
			Plain.desk_enabled(_loan_btn, Game.cash >= 0.01)
		else:
			Page.set_enabled(_loan_btn, Game.cash >= 0.01, false)   # still tappable: it says why
	else:
		_loan_title.text = "Loan"
		_loan_line.text = "Up to %s, over %s\n%s" % [Game.money_short(Game.loan_limit()), terms_span(), loan_hint()]
		var why := Game.loan_block_reason()
		# A short reason sits on the button; a long one goes in the line (a
		# button never wraps, so it would push the page off a phone).
		var bt := "Borrow" if why == "" or Kit.desktop or why.length() > BTN_WHY_MAX else why
		if why.length() > BTN_WHY_MAX and not Kit.desktop:
			_loan_line.text = "Up to %s, over %s\n%s" % [Game.money_short(Game.loan_limit()), terms_span(), why]
		if _loan_btn.text != bt:
			_loan_btn.text = bt
		_loan_btn.tooltip_text = why if why != "" else "Borrow, pay back in parts"
		if Kit.desktop:
			Plain.desk_enabled(_loan_btn, why == "")
		else:
			Page.set_enabled(_loan_btn, why == "", false)
	_paint_deposit()
	_paint_auto()
	_refresh_terms()
	_minus.visible = Game.in_minus()
	_minus.text = "%s in the minus. Buying waits for income." % Game.money_short(-Game.cash)
	if Kit.desktop and not has:
		_loan_title.text = "No loan running"   # the panel is already called Loan


func _dim_paused() -> void:
	## D8: while a loan runs the new-term choices and Auto deposit are greyed, as the page says they are paused.
	var a := 0.45 if paused() else 1.0
	for o in _opt_rows:
		if o[0] is Control:
			(o[0] as Control).modulate.a = a
	for it in _dk_offer:
		if it.get("btn") is Control:
			(it["btn"] as Control).modulate.a = a
	if _auto_l != null:
		_auto_l.modulate.a = a
	if _auto_sw != null:
		_auto_sw.modulate.a = a


const BTN_WHY_MAX := 24   # longer reasons than this go in the loan's line, not on its button
const PAUSED := "Paused: loan"   # the one note for savings, terms and deposits while a loan runs
const OWE_DEPOSIT := PAUSED + ". Pay it off first."
const AUTO_LINE := "All earnings go here"
const AUTO_TIP := "Every pound you earn goes straight into savings. Cash you hold stays put."


func _make_auto_switch() -> Switch:
	var sw := Switch.new(Game.auto_deposit)
	sw.name = "AutoDepositSwitch"
	if Kit.desktop:
		sw.custom_minimum_size = Vector2(56, 32)
		sw.flat = false   # a faint wash under the mouse, like every desktop control
		sw.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 16))
		sw.set_meta("own_hover", true)
	sw.toggled_on.connect(func(on: bool):
		Game.set_auto_deposit(on)
		_paint_auto()
		Kit.toast("Auto deposit on" if on else "Auto deposit off"))
	return sw


static func auto_text(st: Dictionary) -> String:
	## The line under the switch: what it does and has banked, or why
	## earnings go to cash now (from Game.auto_deposit_status()).
	if not bool(st["on"]):
		return AUTO_LINE
	if String(st["why"]) != "":
		return "%s · to cash" % String(st["why"])
	if float(st["moved"]) >= 1.0:
		return "%s · %s in" % [AUTO_LINE, Game.money_short(float(st["moved"]))]
	return AUTO_LINE


func _paint_auto() -> void:
	if _auto_l == null:
		return
	var st := Game.auto_deposit_status()
	var t := auto_text(st)
	if _auto_l.text != t:
		_auto_l.text = t
	if Kit.desktop:
		_auto_l.tooltip_text = t   # the row may trim it; the whole line on hover
	if _auto_sw != null and _auto_sw.on != Game.auto_deposit:
		_auto_sw.set_on(Game.auto_deposit)   # set elsewhere (a restore, a rebirth)


func _on_move(m: String) -> void:
	Kit.tick()
	if m == "bank_in" and paused():
		# Borrow or save, never both: a deposit would sit there earning nothing.
		Kit.haptic("error")
		if _deposit != null:
			Motion.shake(_deposit)
		Kit.toast(OWE_DEPOSIT)
		return
	if (m == "bank_in" and Game.cash < 0.01) or (m == "bank_out" and Game.savings() < 0.01):
		Kit.toast("Nothing to move")
		return
	TradeSheet.open("bank", "", m)


func _paint_deposit() -> void:
	## Deposit is the page's main action; while you owe it is drawn off, with
	## the reason as its tooltip (a click says it too).
	if _deposit == null:
		return
	var on := not paused()
	if Kit.desktop:
		Plain.desk_enabled(_deposit, on, true)
	else:
		Page.set_enabled(_deposit, on, true)
	_deposit.tooltip_text = "Move cash into savings" if on else OWE_DEPOSIT


func _on_loan() -> void:
	Kit.tick()
	if Game.loan().is_empty():
		var why := Game.loan_block_reason()
		if why != "":
			Kit.toast(why)
			return
		TradeSheet.open("loan", "", "loan")
		_pick_card_term()
	elif Game.cash < 0.01:
		Kit.toast("No cash to pay with")
	else:
		TradeSheet.open("loan", "", "loan_pay")   # any amount, up to all of it


func _pick_card_term() -> void:
	## The Borrow sheet opens on the term the card calls worth it.
	var bt := Game.loan_best_term(Game.loan_limit())
	var segs := get_tree().root.find_children("LoanTerms", "", true, false)
	if bt >= 0 and not segs.is_empty():
		(segs.back() as Segmented).select(bt, true)


static func paused() -> bool:
	## Savings earn nothing while a loan runs (1.4: borrow or save, never both).
	return bool(Game.savings_rate_now().get("paused", false))


static func loan_hint() -> String:
	## When borrowing pays: a loan spent on a company buy that pays back
	## within the loan's own time earns more than it costs.
	## "On companies it earns back in 13h · Worth it over 2 days ✓" ("Too slow to be worth it" when
	## too slow on every term): the most you can borrow, spent on company
	## units, earning back all you repay (Game.loan_payback_days).
	var lim := Game.loan_limit()
	var bt := Game.loan_best_term(lim)
	var h := Game.loan_payback_days(lim, bt) * 24.0
	if h == INF:
		return "Worth it on buys that earn it back in %s" % Plain.dur(loan_worth_h() * 3600.0)
	var back := "On companies it earns back in %s" % Plain.dur(h * 3600.0)
	return back + (" · Worth it over %s ✓" % term_name(bt) if bt >= 0 else " · Too slow to be worth it")


static func loan_worth_h() -> float:
	## The slowest company buy a loan still pays for (Game.loan_worth_it's
	## rule): the longest term gives the most time.
	var within := 0.0
	for i in Data.LOAN_TERMS.size():
		within = maxf(within, Game.loan_length_h(i) * Game.loan_limit() / maxf(1.0, Game.loan_total(Game.loan_limit(), i)))
	return within


static func term_name(i: int) -> String:
	## "1 day", "2 days", "4 days": a loan term by its length.
	var d := int(round(Game.loan_length_h(i) / 24.0))
	return "%d day%s" % [d, "" if d == 1 else "s"]


static func terms_span() -> String:
	## "1 to 4 days": the shortest and the longest loan term.
	var a := int(round(Game.loan_length_h(0) / 24.0))
	return "%d to %s" % [a, term_name(Data.LOAN_TERMS.size() - 1)]


static func fee_pct(fee: float) -> String:
	## A term's interest held to the end, as "10%".
	return "%s%%" % _pct(fee)


static func loan_fee_text() -> String:
	## The running loan's interest: its term's, held to the end (a loan from
	## before 1.11.x kept its flat fee, already in its payments).
	var term := int(Game.loan().get("term", -1))
	if term < 0 or Game.loan_interest_rate() <= 0.0:
		return "fee included"
	return "%s if held to the end" % fee_pct(Game.loan_fee_of(Game.loan()))


static func loan_rule_text() -> String:
	## The Borrow sheet's plain rule: recent loans cost more, and the 2% least.
	var days := int(Data.LOAN_HEAT_DAYS)
	var up := int(round(Data.LOAN_HEAT_X * 100.0))
	var head := "Each loan adds %d%% to the next one's interest for about %d days." % [up, days]
	if Game.loan_heat() >= 0.05:
		head = "Recent loans: interest x%s now, back to normal in about %d days." % [String.num(Game.loan_heat_mult(), 1), ceili(Game.loan_heat() * Data.LOAN_HEAT_DAYS)]
	return "%s At least %s interest, however soon you repay." % [head, fee_pct(Data.LOAN_MIN_FEE)]


static func loan_owe_text() -> String:
	## "£1.10M left to pay. Pay off now for £1.02M."
	return "%s left to pay. Pay off now for %s." % [Game.money_short(Game.loan_left_total()), Game.money_short(Game.loan_owed())]


static func dots_max() -> int:
	## The most payments any loan has (the 4-day term: 12); a loan from before 1.4 had 5.
	var n := 5
	for t in Data.LOAN_TERMS:
		n = maxi(n, int(t[2]))
	return n


static func saved_earns(saved: float) -> float:
	## What this much in savings would really earn an hour: the game's own
	## savings_per_hour(), asked with the amount for a moment (Game.savings_earn_at).
	return Game.savings_earn_at(saved)


static func full_rate_up_to() -> float:
	## Savings above this earn nothing more: the most an hour can pay, at the full rate.
	return float(Game.savings_rate_now().get("full_rate_up_to", 0.0))


static func back_pct() -> String:
	## Breaking a term early gives this % back (Data.TERM_BREAK_FEE).
	return _pct(1.0 - Data.TERM_BREAK_FEE)


static func week_gain(amt: float, rate: float, days: int, room: float) -> float:
	## What locking amt earns in a week, as a share of amt: every term of this
	## length that ends within 7 days, each renewed with all it paid back (never
	## more than room locked at once). So terms of any length compare fairly.
	if amt <= 0.0:
		return 0.0
	var v := amt
	for i in range(int(7.0 / float(maxi(1, days)))):
		v += minf(v, maxf(room, amt)) * rate
	return v / amt - 1.0


static func weeks_text(amt: float, room: float) -> String:
	## Every term's week on one line: "Renewed for a week: 1 day +210%, 3 days +118%, 7 days +60%."
	var out: Array = []
	for t in Data.TERMS:
		var d := int(t[0])
		out.append(("%d day%s +%d%%" % [d, "" if d == 1 else "s", int(round(week_gain(amt, float(t[1]), d, room) * 100.0))]).replace(" ", "\u00a0"))
	return "Renewed for a week: %s." % ", ".join(out)


static func week_text(amt: float, rate: float, days: int, room: float) -> String:
	return "+%d%% a week%s" % [int(round(week_gain(amt, rate, days, room) * 100.0)), ", renewed" if days < 7 else ""]


static func lockable() -> float:
	## The cash you could lock now, else the whole room.
	var most := minf(maxf(Game.cash, 0.0), Game.term_cap_left())
	return most if most >= 1.0 else maxf(1.0, Game.term_cap_left())


static func when_text(unix: float) -> String:
	## "Mon 12:00" in local time.
	var d := Time.get_datetime_dict_from_unix_time(int(unix + float(Game._tz_bias_min) * 60.0))
	return "%s %02d:%02d" % [DAYS[int(d["weekday"])], int(d["hour"]), int(d["minute"])]


func _refresh_terms() -> void:
	if Kit.desktop:
		_dk_refresh_terms()
		return
	var room := Game.term_cap_left()
	_room_l.text = "Lock up to %s" % Game.money_short(room)
	if not Game.loan().is_empty():
		_room_l.text = ""   # no term while a loan runs: the banner says it
	_week_l.text = weeks_text(lockable(), room)
	(_week_l.get_parent().get_parent() as Control).visible = Game.loan().is_empty()   # paused while a loan runs
	for it in _opt_rows:
		var row: Row = it[0]
		var d: int = it[1]
		var rate: float = it[2]
		# The row: the term, when it is back, its rate. What a week pays is one line under them all.
		var line := "Back %s" % when_text(Game.now() + float(d) * 86400.0)
		row.set_texts("%d day%s" % [d, "" if d == 1 else "s"], PAUSED if not Game.loan().is_empty() else line)
		# Plain bold text: these are choices, not the page's main button (Deposit is).
		Plain.price(row, "+%s%%" % _pct(rate))
	# Running terms: rebuilt only when the set changes; times update in place.
	var ts: Array = Game.terms()
	var sig := ""
	for t in ts:
		sig += "%d:%d," % [int(t["start"]), int(t["days"])]
	if sig != _run_sig:
		_run_sig = sig
		for ch in _run_card.get_children():
			ch.queue_free()
		for i in range(ts.size()):
			if i > 0:
				separator(_run_card, 16)
			var r := Row.new("", "", true)
			var idx := i
			r.pressed.connect(func(): _on_break(idx))
			_run_card.add_child(r)
	_run_card.visible = not ts.is_empty()
	var k := 0
	for ch in _run_card.get_children():
		if ch is Row and k < ts.size():
			var t: Dictionary = ts[k]
			(ch as Row).set_texts("%s for %d day%s" % [Game.money_short(float(t["amount"])), int(t["days"]), "" if int(t["days"]) == 1 else "s"],
				"%s back in %s" % [Game.money_short(float(t["payout"])), Plain.dur(float(t["left_s"]))] if float(t["left_s"]) > 0.0 else "Ready to collect",
				"Break")
			(ch as Row).value_l.add_theme_color_override("font_color", UI.SUB)
			k += 1


static func _pct(rate: float) -> String:
	var v := rate * 100.0
	return str(snappedf(v, 0.1)) if absf(v - round(v)) > 0.01 else str(int(round(v)))


func _open_term_sheet(days: int, rate: float) -> void:
	Kit.tick()
	if not Game.loan().is_empty():
		Kit.toast(OWE_DEPOSIT)
		return
	var most := minf(Game.cash, Game.term_cap_left())
	if most < 1.0:
		Kit.toast("No room left" if Game.term_cap_left() < 1.0 else "No cash to lock")
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var amt := UI.display("", Kit.fs_title() if Kit.desktop else 40)
	box.add_child(amt)
	var back := UI.label("", Kit.fs_secondary(), UI.SUB)
	back.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(back)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	box.add_child(chips)
	var go := UI.primary_btn("")
	var cur := [most]
	var show := func():
		amt.text = Game.money_short(cur[0])
		back.text = "%s back on %s" % [Game.money_short(cur[0] * (1.0 + rate)), when_text(Game.now() + float(days) * 86400.0)]
		go.text = "Lock %s" % Game.money_short(cur[0])
	for f in [0.25, 0.5, 0.75, 1.0]:
		var c: Button
		if Kit.desktop:
			c = DeskUI.button("Max" if f == 1.0 else "%d%%" % int(f * 100.0), "secondary")
		else:
			c = UI.pill("Max" if f == 1.0 else "%d%%" % int(f * 100.0), UI.RAISED, UI.TEXT, 15, 16)
			if Kit.narrow():   # a fold's cover: a smaller pad keeps all four inside the card (as TradeSheet)
				for st in ["normal", "hover", "pressed", "disabled"]:
					var sb := c.get_theme_stylebox(st).duplicate() as StyleBox
					sb.content_margin_left = 6
					sb.content_margin_right = 6
					c.add_theme_stylebox_override(st, sb)
			c.custom_minimum_size = Vector2(0, 48)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ff: float = f
		c.pressed.connect(func():
			Kit.tick()
			cur[0] = maxf(1.0, most * ff)
			show.call())
		Kit.press_fx(c)
		chips.add_child(c)
	box.add_child(go)
	show.call()
	var root := Kit.sheet("%d-day term · +%s%%" % [days, _pct(rate)], "Break early: %s%% back, no interest." % back_pct(), [{"text": "Close", "style": "plain"}], true, box)
	if Kit.desktop:
		Kit.set_default(root, go)   # Enter locks
	var done := [false]   # a fast second tap while the sheet slides away opens nothing more
	var opened_ms := Time.get_ticks_msec()   # a double tap on the term row must not land on Lock (it locked the whole cap)
	go.pressed.connect(func():
		if done[0] or Time.get_ticks_msec() - opened_ms < TradeSheet.GO_GUARD_MS:
			return
		if Game.open_term(days, cur[0]):
			done[0] = true
			Kit.haptic("success")
			Kit.toast("Locked %s for %d day%s" % [Game.money_short(cur[0]), days, "" if days == 1 else "s"], true)
			Game.flush_changes()
			Kit.close_top()
		else:
			Kit.haptic("error")
			var why := Game.term_block_reason()
			Kit.toast(why if why != "" else "Couldn't lock that"))
	Kit.press_fx(go)


func _on_break(i: int) -> void:
	Kit.tick()
	var ts: Array = Game.terms()
	if i >= ts.size():
		return
	var t: Dictionary = ts[i]
	if float(t["left_s"]) <= 0.0:
		Kit.toast("Claim it at the top")
		return
	var tid := int(t["id"])   # D8: the sheet stays open while terms end or are claimed, so break by id, not by list place
	Kit.sheet("Break this term?", "Now: %s (%s%%), no interest.\nWait %s: %s." % [Game.money_short(float(t["amount"]) * (1.0 - Data.TERM_BREAK_FEE)), back_pct(), Plain.dur(float(t["left_s"])), Game.money_short(float(t["payout"]))], [
		{"text": "Keep it", "style": "primary"},
		{"text": "Break", "style": "plain", "guard_ms": Kit.LOSS_GUARD_MS, "call": func():
			var got: float = Game.break_term_id(tid)   # by id: a term that ends while the sheet is open can't shift which one breaks
			if got > 0.0:
				Kit.toast("%s back" % Game.money_short(got), true)
				Game.flush_changes()},
	])


# ---- desktop (Kit.desktop) ---------------------------------------------------
# Reading order: what the bank gives you now, in figures; savings with their
# growth over the next week (the one main action, Deposit) beside the loan
# and its payments on a time line; the fixed terms as a ladder on one shared
# time line, with what the cash you could lock now gets back and the running
# terms under them; the bank's rules in figures. The pictures are DeskBank's
# (desktop_bank.gd) and read the game's own sums. The page starts at the
# same left edge as every section (Plain.desk_fit), as a section of its own
# (BankPage.desk_section()) or pushed over one.

var _dk_split: BoxContainer
var _dk_get: Array = []       # "What you get" figures
var _dk_interest: Label
var _dk_growth: DeskBank.GrowthChart
var _dk_growth_cap: Label
var _dk_loanline: DeskBank.LoanLine
var _dk_loan_figs: Array = []   # you get, you pay back, last payment
var _dk_rules: Array = []     # value labels of "How the bank works"
var _dk_how_g: GridContainer
var _dk_ladder: VBoxContainer
var _dk_offer: Array = []     # [{days, rate, bar, name, sub, get, btn}] one per term on offer
var _dk_run_box: VBoxContainer
var _dk_run_l: Label
var _dk_runs: Array = []      # [{bar, name, sub, btn}] reused rows for running terms
var _dk_terms_p: DeskPanel


func _fit_column() -> void:
	if Kit.desktop:
		Plain.desk_fit(self)
		_dk_arrange()
		return
	super()


func _build_desk() -> void:
	# The bank's one rule, in plain words, right under the title.
	var rule := UI.label("Borrow or save, never both.", Kit.fs_secondary(), Plain.sub_col())
	rule.name = "BankRule"
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(rule)
	body.add_child(ClaimList.new(["term"]))   # ended terms wait here for a click
	Plain.top_fade(self)
	# What you get, in figures.
	var gp := DeskPanel.new("")
	gp.name = "WhatYouGet"
	_dk_what = gp
	body.add_child(gp)
	_dk_get = Plain.desk_stats(gp.body, [
		["Savings", "Saved now", true],
		["Interest", "Earned an hour now"],
		["In a week", "Next 7 days, left alone"],
		["Fixed terms", "Locked now → paid back"],
		["Loan", ""],
	], 5)
	_saved = _dk_get[0].val
	_dk_split = BoxContainer.new()
	_dk_split.add_theme_constant_override("separation", 16)
	body.add_child(_dk_split)
	# Savings: the growth chart and the one main action.
	var sv := DeskPanel.new("Savings")
	sv.name = "SavingsPanel"
	sv.size_flags_vertical = Control.SIZE_FILL
	sv.size_flags_stretch_ratio = 1.4
	_dk_split.add_child(sv)
	_dk_growth_cap = UI.label("Next 7 days", Kit.fs_caption(), Plain.sub_col())
	sv.header_right.add_child(DeskUI.tip(_dk_growth_cap, "Paid hourly, and it earns too"))
	var sh := Plain.desk_row(12)
	sv.body.add_child(sh)
	_rate = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_rate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(_rate)
	_full = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_full.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_full.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_full.clip_text = true
	_full.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sh.add_child(_full)
	_dk_growth = BankChart.new()   # the chart look (bank_chart.gd)
	_dk_growth.name = "GrowthChart"
	_dk_growth.tooltip_text = ""
	sv.body.add_child(_dk_growth)
	var key := Plain.desk_row(16)
	sv.body.add_child(key)
	for spec in [["Savings", UI.TEXT, false], ["With your cash", UI.sub(), true]]:
		var kh := Plain.desk_row(6)
		var sw := ColorRect.new()
		sw.color = spec[1]
		sw.custom_minimum_size = Vector2(14, 2)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		kh.add_child(sw)
		kh.add_child(UI.label(String(spec[0]), Kit.fs_caption(), Plain.sub_col()))
		key.add_child(kh)
		if bool(spec[2]):
			kh.name = "KeyMore"
	_dk_interest = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_interest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dk_interest.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	DeskUI.tip(_dk_interest, "All interest paid")
	key.add_child(_dk_interest)
	var row := Plain.desk_row(8)
	sv.body.add_child(row)
	for spec in [["Deposit", "bank_in", "primary", "Cash to savings"], ["Withdraw", "bank_out", "secondary", "Savings to cash"]]:
		var b := DeskUI.button(String(spec[0]), String(spec[2]), String(spec[3]))
		b.custom_minimum_size.y = Kit.primary_h()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m: String = spec[1]
		if m == "bank_in":
			_deposit = b
		b.pressed.connect(func(): _on_move(m))
		row.add_child(b)
	# Auto deposit: the switch, what it has banked, or why earnings go to cash.
	var ar := Plain.desk_row(10)
	ar.name = "AutoDeposit"
	sv.body.add_child(ar)
	var al := UI.label("Auto deposit", Kit.fs_secondary(), UI.TEXT)
	al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar.add_child(DeskUI.tip(al, AUTO_TIP))
	_auto_l = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_auto_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_auto_l.clip_text = true
	_auto_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_auto_l.mouse_filter = Control.MOUSE_FILTER_PASS
	ar.add_child(_auto_l)
	_auto_sw = _make_auto_switch()
	_auto_sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar.add_child(_auto_sw)
	# The loan and its payments.
	var lp := DeskPanel.new("Loan")
	lp.name = "LoanPanel"
	_loan_wrap = lp
	lp.size_flags_vertical = Control.SIZE_FILL
	_dk_split.add_child(lp)
	_loan_title = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_loan_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lp.body.add_child(_loan_title)
	_loan_line = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_loan_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lp.body.add_child(_loan_line)
	_dk_loanline = DeskBank.LoanLine.new()
	_dk_loanline.name = "LoanLine"
	lp.body.add_child(_dk_loanline)
	_dk_loan_figs = Plain.desk_stats(lp.body, [["You get", "Cash now"], ["You pay back", "All payments, interest included"], ["Last payment", "When the loan ends"]])
	# The phone's payment dots stay (refresh() paints them) but the line shows instead.
	_dots = HBoxContainer.new()
	for i in dots_max():
		_dots.add_child(ColorRect.new())
	var park := Control.new()
	park.visible = false
	park.add_child(_dots)
	lp.body.add_child(park)
	_paid_l = UI.label("", Kit.fs_caption(), Plain.sub_col())
	lp.body.add_child(_paid_l)
	var gap2 := Control.new()
	gap2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lp.body.add_child(gap2)
	_loan_btn = DeskUI.button("", "secondary")
	_loan_btn.custom_minimum_size.y = Kit.primary_h()
	_loan_btn.pressed.connect(_on_loan)
	lp.body.add_child(_loan_btn)
	# Fixed terms: a ladder on one time line.
	_dk_terms_p = DeskPanel.new("Fixed terms")
	_dk_terms_p.name = "TermsPanel"
	body.add_child(_dk_terms_p)
	_room_l = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_terms_p.header_right.add_child(DeskUI.tip(_room_l, "How much more your terms can hold"))
	_dk_ladder = VBoxContainer.new()
	_dk_ladder.add_theme_constant_override("separation", 0)
	_dk_terms_p.body.add_child(_dk_ladder)
	for r in Game.term_rates():
		var d := int(r["days"])
		var rate := float(r["rate"])
		_opt_rows.append([null, d, rate])
		var it := _dk_term_row(true)
		it["days"] = d
		it["rate"] = rate
		(it["btn"] as Button).pressed.connect(func(): _open_term_sheet(d, rate))
		_dk_offer.append(it)
	_dk_run_l = UI.label("Running", Kit.fs_secondary(), UI.TEXT, true)
	_dk_terms_p.body.add_child(_dk_run_l)
	_dk_run_box = VBoxContainer.new()
	_dk_run_box.add_theme_constant_override("separation", 0)
	_dk_terms_p.body.add_child(_dk_run_box)
	# The rules, in figures (the same numbers the bank uses).
	var hw := DeskPanel.new("How the bank works")
	body.add_child(hw)
	_dk_how_g = GridContainer.new()
	_dk_how_g.columns = 2
	_dk_how_g.add_theme_constant_override("h_separation", 48)
	_dk_how_g.add_theme_constant_override("v_separation", 0)
	hw.body.add_child(_dk_how_g)
	# Two columns fill row by row: savings and terms on the left, the loan on the right.
	var specs := [["Savings", "Paid hourly"], ["Loan", "One at a time, pay back early any time"],
		["Fixed terms", "All running terms together"], ["Loan interest", "Held to the end, by term. Less if you pay early."],
		["Break early", "Back now, no interest"], ["Payment due", "Paid even if cash runs out"],
		["Borrow or save", "While you owe: no interest, no terms. While a term runs: no loan."], ["Loan worth it", "A company buy that pays back in time"],
		["Auto deposit", "Earnings go to cash while you owe or in a casino round; otherwise to savings"]]
	for spec in specs:
		var ln: Array = Plain.desk_line(String(spec[0]), "", String(spec[1]))
		(ln[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# The label in a column about 140 wide, its value right after it
		# (a4 #8: not 700 px away at the far edge).
		var cap_l := (ln[0] as Control).get_child(0) as Label
		cap_l.size_flags_horizontal = Control.SIZE_FILL
		cap_l.custom_minimum_size.x = HOW_CAP_W
		(ln[1] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		(ln[1] as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_dk_how_g.add_child(ln[0])
		_dk_rules.append(ln[1])
	_minus = UI.label("", Kit.fs_secondary(), UI.DOWN)
	_minus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_minus)
	body.move_child(_minus, 2)
	resized.connect(_dk_arrange, CONNECT_DEFERRED)
	Kit.layout_changed.connect(func(_l: bool): _dk_arrange())
	_dk_arrange.call_deferred()


func _dk_term_row(offer: bool) -> Dictionary:
	## One line of the ladder: the term and its rate, its bar on the shared
	## time line, what it gets you, and its button (Lock, or Break).
	var h := Plain.desk_row(16)
	h.custom_minimum_size.y = 52
	(_dk_ladder if offer else _dk_run_box).add_child(h)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 0)
	nv.custom_minimum_size.x = TERM_NAME_W
	nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(nv)
	var nl := UI.label("", Kit.fs_body(), UI.TEXT, true)
	nv.add_child(nl)
	var sub := UI.label("", Kit.fs_caption(), Plain.sub_col())
	nv.add_child(sub)
	var bar := DeskBank.TermBar.new()
	bar.size_flags_horizontal = Control.SIZE_FILL   # capped near TERM_BAR_MAX, the payout just after it (a4 #8)
	bar.custom_minimum_size.x = _dk_bar_w()
	h.add_child(bar)
	var gl := UI.label("", Kit.fs_secondary(), UI.TEXT)
	gl.custom_minimum_size.x = TERM_GET_W
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(gl)
	var sp := Control.new()   # the spare room goes before the button: buttons line up at the right
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sp)
	var btn := DeskUI.button("Lock" if offer else "Break", "secondary" if offer else "plain", "")
	btn.custom_minimum_size.x = 76
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(btn)
	return {"row": h, "bar": bar, "name": nl, "sub": sub, "get": gl, "btn": btn}


const HOW_CAP_W := 140.0      # "How the bank works": the label column
const TERM_BAR_MAX := 760.0   # a term's bar on a wide window
const TERM_NAME_W := 150.0    # the term and its rate ("+30% · +527% a week, renewed")
const TERM_GET_W := 200.0     # what it gets you, or why not
const TERM_ROW_GAPS := 76.0 + 16.0 * 4.0   # the button and the gaps
var _dk_name_w := TERM_NAME_W   # the ladder's columns now (_dk_align_cols)
var _dk_get_w := TERM_GET_W


func _dk_bar_w() -> float:
	## A term's bar: what the ladder leaves after the fixed parts, 120 to TERM_BAR_MAX.
	## From the page's content width (never the ladder's own, which the bars
	## hold open), less the panel's padding.
	var lw := Plain.desk_width() - 48.0
	return clampf(lw - _dk_name_w - _dk_get_w - TERM_ROW_GAPS, 120.0, TERM_BAR_MAX)


func _dk_fit_bars() -> void:
	var bw := _dk_bar_w()
	for box in [_dk_ladder, _dk_run_box]:
		if box == null:
			continue
		for h in (box as Control).get_children():
			for c in (h as Control).get_children():
				if c is DeskBank.TermBar and absf((c as Control).custom_minimum_size.x - bw) > 0.5:
					(c as Control).custom_minimum_size.x = bw


func _dk_align_cols() -> void:
	## Every ladder row on the same columns: the name and payout columns take
	## the widest text any row shows (never less than their set width), so the
	## bars and the buttons line up whatever the figures.
	var nw := TERM_NAME_W
	var gw := TERM_GET_W
	var rows: Array = []
	for it in _dk_offer + _dk_runs:
		if not (it["row"] as Control).visible and not _dk_offer.has(it):
			continue
		rows.append(it)
		for k in ["name", "sub"]:
			nw = maxf(nw, ceilf((it[k] as Label).get_minimum_size().x))
		gw = maxf(gw, ceilf((it["get"] as Label).get_minimum_size().x))
	if nw != _dk_name_w or gw != _dk_get_w:
		_dk_name_w = nw
		_dk_get_w = gw
		_dk_fit_bars()
	for it in rows:
		var nv := (it["name"] as Control).get_parent() as Control
		if absf(nv.custom_minimum_size.x - nw) > 0.5:
			nv.custom_minimum_size.x = nw
		var gl: Control = it["get"]
		if absf(gl.custom_minimum_size.x - gw) > 0.5:
			gl.custom_minimum_size.x = gw


func _dk_arrange() -> void:
	## Savings beside the loan when each gets room (about 900 of content);
	## else one above the other.
	if _dk_split == null:
		return
	var w := Plain.desk_width()
	_dk_split.vertical = w < 900.0
	for ch in _dk_split.get_children():
		(ch as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_dk_get[0].get_parent() as GridContainer).columns = 5 if w >= 760.0 else 3
	_dk_how_g.columns = 2 if w >= 760.0 else 1
	_dk_fit_bars()


func _dk_refresh_terms() -> void:
	var room := Game.term_cap_left()
	_room_l.text = "Lock up to %s" % Plain.money(room) if Game.loan().is_empty() else "After the loan"
	# What the cash you could lock now would get back (else the whole room).
	var most := minf(maxf(Game.cash, 0.0), room)
	var amt := most if most >= 1.0 else room
	var span := 1.0
	for it in _dk_offer:
		span = maxf(span, float(it["days"]))
	var has_loan := not Game.loan().is_empty()
	for it in _dk_offer:
		var d: int = it["days"]
		var rate: float = it["rate"]
		var back := when_text(Game.now() + float(d) * 86400.0)
		(it["name"] as Label).text = "%d day%s" % [d, "" if d == 1 else "s"]
		(it["sub"] as Label).text = ("+%s%% · " % _pct(rate) if d < 7 else "") + week_text(amt, rate, d, room)
		(it["bar"] as DeskBank.TermBar).set_bar(float(d), span, -1.0, "Back " + back)
		var g: Label = it["get"]
		if has_loan:
			g.text = PAUSED   # borrow or save, never both
		elif amt >= 1.0:
			g.text = "%s → %s" % [Plain.money(amt), Plain.money(DeskBank.term_payout(amt, rate))]
		else:
			g.text = "No room left"
		g.tooltip_text = ("%s → %s on %s" % [Plain.money(amt), Plain.money(DeskBank.term_payout(amt, rate)), back]) if amt >= 1.0 else ""
		g.mouse_filter = Control.MOUSE_FILTER_PASS
		var b: Button = it["btn"]
		var why := ""
		if has_loan:
			why = PAUSED
		elif room < 1.0:
			why = "No room left"
		elif Game.cash < 1.0:
			why = "No cash to lock"
		Plain.desk_enabled(b, why == "")
		b.tooltip_text = why if why != "" else "Lock for %d day%s" % [d, "" if d == 1 else "s"]
	# Running terms, on the same line: how far each has come.
	var ts: Array = Game.terms()
	_dk_run_l.visible = not ts.is_empty()
	_dk_run_box.visible = not ts.is_empty()
	while _dk_runs.size() < ts.size():
		var idx := _dk_runs.size()
		var it := _dk_term_row(false)
		(it["btn"] as Button).pressed.connect(func(): _on_break(idx))
		_dk_runs.append(it)
	for i in _dk_runs.size():
		var it: Dictionary = _dk_runs[i]
		var on := i < ts.size()
		(it["row"] as Control).visible = on
		if not on:
			continue
		var t: Dictionary = ts[i]
		var ready := float(t["left_s"]) <= 0.0
		(it["name"] as Label).text = Plain.money(float(t["amount"]))
		(it["sub"] as Label).text = "%d day%s at +%s%%" % [int(t["days"]), "" if int(t["days"]) == 1 else "s", _pct(float(t["rate"]))]
		(it["bar"] as DeskBank.TermBar).set_bar(float(t["days"]), span, float(t["progress"]), "Ready" if ready else UI.dur(float(t["left_s"])) + " left")
		(it["get"] as Label).text = "%s back" % Plain.money(float(t["payout"]))
		var b: Button = it["btn"]
		b.visible = not ready
		b.tooltip_text = "%s back now (%s%%), no interest" % [Plain.money(float(t["amount"]) * (1.0 - Data.TERM_BREAK_FEE)), back_pct()]
	_dk_align_cols()
	_dk_refresh_more()


func _dk_refresh_more() -> void:
	## What you get, the growth chart, the loan's line and the rules.
	var full := full_rate_up_to()
	var cash := maxf(0.0, Game.cash)
	_dk_get[0].set_value(Game.money(Game.savings()))
	_dk_growth.update(Game.savings(), 0.0 if paused() else cash, full, paused())
	var more := _dk_growth.get_parent().find_child("KeyMore", true, false)
	if more != null:
		# Paused: the dashed line is what the savings would earn without the loan.
		(more as Control).visible = paused() or cash >= 1.0
		var kl := (more as Node).get_child(1) as Label
		var kt := "Without the loan" if paused() else "With your cash"
		if kl.text != kt:
			kl.text = kt
	var got := float(Game.counters.get("interest_earned", 0.0))
	_dk_interest.text = ("Paid " + Plain.money(got)) if got >= 0.01 else ""
	var per_h := Game.savings_per_hour()
	_rate.text = ("Earns %s" % UI.per_h(per_h)) if Game.savings() >= 0.01 else "Earns %s%%/h" % _pct(Data.BANK_RATE_H)
	_full.text = ("Only the first %s earns" if Game.savings() > full * 1.001 else "Earns on up to %s") % Plain.money(full)
	if paused():
		_rate.text = PAUSED
		_full.text = "Resumes when the loan is paid"
	_dk_growth_cap.text = PAUSED if paused() else "Next 7 days"
	_dk_get[1].set_value(UI.per_h(per_h) if per_h >= 0.01 else Game.CUR + "0/h")
	_dk_get[1].tooltip_text = PAUSED if paused() else "Earned an hour now"
	var week := _dk_growth.gain(7 * 24)
	_dk_get[2].set_value("+" + Plain.money(week) if week >= 0.01 else Game.CUR + "0", UI.UP if week >= 0.01 else UI.TEXT)
	var locked := Game.terms_total()
	var back := 0.0
	for t in Game.terms():
		back += float(t["payout"])
	_dk_get[3].set_value("%s → %s" % [Plain.money(locked), Plain.money(back)] if locked >= 0.01 else "None")
	var l := Game.loan()
	if l.is_empty():
		_dk_get[4].cap.text = "Can borrow"
		_dk_get[4].set_value(Plain.money(Game.loan_limit()))
		_dk_get[4].tooltip_text = "The most you can borrow now"
		_loan_title.text = "No loan running"
		var q := DeskBank.loan_quote(Game.loan_limit())
		_loan_line.text = "%d payments, every %s, first %s · %s interest" % [int(q["count"]), UI.dur(float(q["every_h"]) * 3600.0), Plain.money(float(q["payment"])), fee_pct(float(q["fee"]))]
		var why := Game.loan_block_reason()
		_loan_line.text += "\n" + (why if why != "" else "Shorter is cheaper. " + loan_hint())
		_dk_loan_figs[0].cap.text = "You get"
		_dk_loan_figs[0].set_value(Plain.money(Game.loan_limit()))
		_dk_loan_figs[1].cap.text = "You pay back"
		_dk_loan_figs[1].set_value(Plain.money(float(q["total"])))
		_dk_loan_figs[1].tooltip_text = "Over %s, all payments" % term_name(Data.LOAN_TERM_DEFAULT)
		_dk_loan_figs[2].cap.text = "Paid off in"
		_dk_loan_figs[2].set_value(UI.dur(float(q["hours"]) * 3600.0))
	else:
		var nxt := "Next payment %s in %s" % [Plain.money(Game.loan_next_payment()), UI.dur(maxf(0.0, float(l["next"]) - Game.now()))]
		_dk_get[4].cap.text = "Loan owed"
		_dk_get[4].set_value(Plain.money(Game.loan_owed()))
		_dk_get[4].tooltip_text = nxt
		_loan_title.text = nxt
		_loan_line.text = "%s left to pay. Pay off now for %s, any amount for less interest." % [Plain.money(Game.loan_left_total()), Plain.money(Game.loan_owed())]
		_dk_loan_figs[0].cap.text = "You got"
		_dk_loan_figs[0].set_value(Plain.money(float(l.get("amount", 0.0))))
		_dk_loan_figs[1].cap.text = "Left to pay"
		_dk_loan_figs[1].set_value(Plain.money(Game.loan_left_total()))
		_dk_loan_figs[1].tooltip_text = "Every payment still to come, " + loan_fee_text()
		_dk_loan_figs[2].cap.text = "Paid off in"
		_dk_loan_figs[2].set_value(UI.dur(maxf(0.0, float(l["next"]) + float(int(l["left"]) - 1) * Game.loan_every_h() * 3600.0 - Game.now())))
	_dk_loanline.update()
	var days: Array = []
	for r in Game.term_rates():
		days.append(str(int(r["days"])))
	var dl: String = (", ".join(days.slice(0, days.size() - 1)) + " or " + String(days.back())) if days.size() > 1 else "".join(days)
	var vals := [
		"%s%%/h on up to %s" % [_pct(Data.BANK_RATE_H), Plain.money(full)],
		"Up to %s over %s" % [Plain.money(Game.loan_limit()), terms_span()],
		"%s days, up to %s" % [dl, Plain.money(Game.term_cap())],
		"%s to %s, at least %s" % [fee_pct(float(Game.loan_term(0)["fee"])), fee_pct(float(Game.loan_term(Data.LOAN_TERMS.size() - 1)["fee"])), fee_pct(Data.LOAN_MIN_FEE)],
		"%s%% back, no interest" % back_pct(),
		"From cash, even into the minus",
		"Never both",
		"Buys that pay back in %s" % UI.dur(loan_worth_h() * 3600.0),
		"All earnings to savings",
	]
	for i in _dk_rules.size():
		if (_dk_rules[i] as Label).text != vals[i]:
			(_dk_rules[i] as Label).text = vals[i]
