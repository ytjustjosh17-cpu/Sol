class_name BotPage
extends Page
## The Bot Trader (1.8), in the Stocks app: a bot that trades shares with
## cash you put in. Its rules are Game's "the Bot Trader" section; this page
## only shows them and calls Game's own buttons (buy_bot, buy_bot_up,
## bot_set_strat, and TradeSheet's "bot_in" and "bot_out" for bot_deposit
## and bot_withdraw). Every number shown is read from Game or Data.
## Phone: pushed from the Shares page's Bot Trader card. Computer: opened in
## the inspector from the Stocks window's Bot Trader panel.
## Summary (below) is the balance block both of those show.

const UP_ICON := {"strat": "gauge", "net": "lock", "res": "search", "size": "stats"}
var _sum: Summary
var _strat_rows: Array = []
var _bot_rows: Array = []
var _up_rows := {}
var _trades_box: VBoxContainer
var _trade_rows: Array = []
var _foot: Label


func _init() -> void:
	super("Bot Trader", true)


func build() -> void:
	var c := card()
	var p := padded(c, 16, 10)
	_sum = Summary.new(false)
	p.add_child(_sum)
	section("Strategy")
	var sc := card()
	for i in Data.BOT_STRATS.size():
		if i > 0:
			separator(sc, 16)
		var r := Row.new("", "", false)
		var idx := i
		r.pressed.connect(func(): _on_strat(idx))
		sc.add_child(r)
		_fit(r)
		_strat_rows.append(r)
	section("Upgrades")
	var uc := card()
	var first := true
	for k in Data.BOT_UP_ORDER:
		if k == "strat":
			continue   # bought from the strategy rows
		if not first:
			separator(uc, 50)
		first = false
		var r := Row.new(String(UP_ICON.get(k, "sparkle")), "", false)
		var kk: String = k
		r.pressed.connect(func(): _on_up(kk))
		uc.add_child(r)
		_fit(r)
		_up_rows[k] = r
	section("Bots")
	var bc := card()
	for t in range(1, Data.BOTS.size() + 1):
		if t > 1:
			separator(bc, 50)
		var r := Row.new("cpu", "", false)
		var tt := t
		r.pressed.connect(func(): _on_bot(tt))
		bc.add_child(r)
		_fit(r)
		_bot_rows.append(r)
	section("Last trades")
	_trades_box = card()
	for i in Data.BOT_TRADES:
		if i > 0:
			separator(_trades_box, 16)
		var r := Row.new("", "", false)
		r.focus_mode = Control.FOCUS_NONE
		r.mouse_filter = Control.MOUSE_FILTER_PASS   # a list, not buttons: scrolling over it stays easy
		_trades_box.add_child(r)
		_fit(r)
		_trade_rows.append(r)
	_foot = UI.label("", Kit.fs_caption(), UI.sub())
	_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_foot)


static func _fit(r: Row) -> void:
	## A narrow phone (or big text) wraps a long line and the row grows,
	## rather than widening the page or cutting the words.
	for l in [r.title_l, r.sub_l]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.grow_to_fit()


func refresh() -> void:
	if _sum == null:
		return
	_sum.refresh()
	var owned := Game.bot_owned()
	for i in _strat_rows.size():
		var r: Row = _strat_rows[i]
		var s: Dictionary = Data.BOT_STRATS[i]
		var sub := "%s a paid day · %d%% in shares" % [pct(Game.bot_avg_day(-1, i)), int(round(float(s["invest"]) * 100.0))]
		if i <= Game.bot_up_level("strat"):
			r.set_texts(String(s["name"]), sub)
			BusinessPage.plain_value(r, "In use" if i == Game.bot_strat() and owned else "")
		elif i == Game.bot_up_level("strat") + 1 and owned:
			r.set_texts(String(s["name"]), sub)
			var pr := Game.bot_up_price("strat")
			PriceChip.row(r, Game.money_short(pr), PriceChip.state(Game.cash >= pr, false))
		else:
			r.set_texts(String(s["name"]), sub)
			BusinessPage.plain_value(r, "Later")
	for k in _up_rows.keys():
		var r: Row = _up_rows[k]
		r.set_texts(String(Data.BOT_UPS[k]["name"]), up_line(k))
		var pr := Game.bot_up_price(k)
		if not owned:
			BusinessPage.plain_value(r, "")
		elif pr <= 0.0:
			BusinessPage.plain_value(r, "Top level")
		else:
			PriceChip.row(r, Game.money_short(pr), PriceChip.state(Game.cash >= pr, false))
	for i in _bot_rows.size():
		var t := i + 1
		var r: Row = _bot_rows[i]
		r.set_texts(Game.bot_name(t), "Edge %s · %d names · every %s" % [pct(Game.bot_edge_day(t, 0)), int(Data.BOTS[t - 1]["picks"]),
			UI.dur(float(Data.BOTS[t - 1]["every_h"]) * 3600.0)])
		if t <= Game.bot_tier():
			BusinessPage.plain_value(r, "Yours" if t == Game.bot_tier() else "Had")
		elif t == Game.bot_tier() + 1:
			var pr := Game.bot_price(t)
			PriceChip.row(r, Game.money_short(pr), PriceChip.state(Game.cash >= pr and Game.bot_block_reason() == "", false))
		else:
			BusinessPage.plain_value(r, Game.money_short(Game.bot_price(t)))
	var tr: Array = Game.bot_trades()
	_trades_box.get_parent().visible = owned
	for i in _trade_rows.size():
		var r: Row = _trade_rows[i]
		var k := tr.size() - 1 - i
		r.visible = k >= 0 or i == 0
		if k >= 0:
			var it: Dictionary = tr[k]
			r.set_texts(trade_text(it), NewsPage.ago(float(it.get("t", 0.0))) + " ago" if NewsPage.ago(float(it.get("t", 0.0))) != "now" else "Now", Game.money_short(float(it.get("amt", 0.0))))
		elif i == 0:
			r.set_texts("No trades yet", "", "")
		if i > 0:
			(_trades_box.get_child(i * 2 - 1) as Control).visible = r.visible   # the separator above it
	_foot.text = foot_text()


static func pct(v: float) -> String:
	## A small share a day as text: 0.0123 -> "1.2%", 0.08 -> "8%".
	var t := String.num(snappedf(v * 100.0, 0.1 if absf(v) < 0.1 else 1.0), 1 if absf(v) < 0.1 else 0)
	return t.trim_suffix(".0") + "%"


static func trade_text(it: Dictionary) -> String:
	if it.has("text"):
		return String(it["text"])
	var st: Array = Game._stock(String(it.get("sym", "")))
	var name: String = String(st[1]) if not st.is_empty() else String(it.get("sym", ""))
	return "%s %s %s" % ["Bought" if bool(it.get("buy", false)) else "Sold", InvestPage.qty_short(float(it.get("qty", 0.0))), name]


static func up_line(k: String) -> String:
	## What the next level changes, now -> then, from the game's own numbers.
	var lv := Game.bot_up_level(k)
	var top := lv >= Game.bot_up_max(k)
	match k:
		"net":
			var now_s := "A day stops at −%s" % pct(Game.bot_net_share(lv))
			return now_s if top else now_s + " → −" + pct(Game.bot_net_share(lv + 1))
		"res":
			var e := Game.bot_edge_day(-1, lv)
			return ("Edge %s" % pct(e)) if top else "Edge %s → %s" % [pct(e), pct(Game.bot_edge_day(-1, lv + 1))]
		"size":
			var c := Game.bot_cap_at(lv)
			return ("Up to %s" % Game.money_short(c)) if top else "Up to %s → %s" % [Game.money_short(c), Game.money_short(Game.bot_cap_at(lv + 1))]
	return ""


static func foot_text() -> String:
	return ("Results go up and down: losing days and weeks happen. Its average comes from its edge on the money in shares, plus the market. " +
		"The safety net sells everything if a trading day loses more than %s, then waits for the next one. " +
		"Every trade pays the usual %s spread. Its days are paid time: play, and time away up to your away cap; past that it waits in cash. A rebirth pays its balance back to you first.") % [
		pct(Game.bot_net_share()), pct(Data.SELL_SPREAD)]


# ---- taps ---------------------------------------------------------------------

func _on_strat(i: int) -> void:
	Kit.tick()
	if not Game.bot_owned():
		Kit.toast("Buy a bot first")
		return
	if i <= Game.bot_up_level("strat"):
		if Game.bot_set_strat(i):
			Kit.haptic("selection")
			Kit.toast("%s from its next trade" % String(Data.BOT_STRATS[i]["name"]), true)
			Game.flush_changes()
		return
	if i > Game.bot_up_level("strat") + 1:
		Kit.toast("Unlock %s first" % String(Data.BOT_STRATS[i - 1]["name"]))
		return
	_buy_sheet(String(Data.BOT_STRATS[i]["name"]), "Higher average, bigger swings: about %s a day with %d%% in shares." % [pct(Game.bot_avg_day(-1, i)),
		int(round(float(Data.BOT_STRATS[i]["invest"]) * 100.0))], Game.bot_up_price("strat"), func(): return Game.buy_bot_up("strat"))


func _on_up(k: String) -> void:
	Kit.tick()
	if not Game.bot_owned():
		Kit.toast("Buy a bot first")
		return
	var pr := Game.bot_up_price(k)
	if pr <= 0.0:
		Kit.toast("Top level")
		return
	_buy_sheet(String(Data.BOT_UPS[k]["name"]), up_line(k) + ". Resets when you rebirth.", pr, func(): return Game.buy_bot_up(k))


func _on_bot(t: int) -> void:
	Kit.tick()
	if t <= Game.bot_tier():
		return
	if t > Game.bot_tier() + 1:
		Kit.toast("Get %s first" % Game.bot_name(t - 1))
		return
	var why := Game.bot_block_reason()
	if why != "":
		Kit.toast(why)
		return
	var b: Dictionary = Data.BOTS[t - 1]
	_buy_sheet(String(b["name"]), "Edge %s a day, %d names, a trade every %s. Your balance and upgrades carry over. Resets when you rebirth." % [
		pct(Game.bot_edge_day(t, Game.bot_up_level("res"))), int(b["picks"]), UI.dur(float(b["every_h"]) * 3600.0)], Game.bot_price(t), func(): return Game.buy_bot())


static func _buy_sheet(title: String, text: String, price: float, buy: Callable) -> void:
	var can := Game.cash >= price
	Kit.sheet(title, text, [
		{"text": ("Buy · " + Game.money_short(price)) if can else ("Need %s more" % Game.money_short(price - Game.cash)), "style": "primary", "disabled": not can, "call": func():
			if bool(buy.call()):
				Kit.haptic("success")
				Kit.toast(title + " · Done", true)
				Game.flush_changes()},
		{"text": "Close", "style": "plain"},
	])


static func on_move(m: String, from: Control = null) -> void:
	## Deposit ("bot_in") or Withdraw ("bot_out"): the shared amount sheet.
	Kit.tick()
	if m == "bot_in":
		var why := Game.bot_deposit_reason()
		if why != "":
			Kit.haptic("error")
			if from != null:
				Motion.shake(from)
			Kit.toast(why)
			return
	elif Game.bot_value() < 0.01:
		Kit.toast("Nothing in the bot")
		return
	TradeSheet.open("bot", "", m)


# ---- the balance block --------------------------------------------------------

class Summary extends VBoxContainer:
	## Balance, profit, this trading day, what it is doing, a chart of its
	## balance, and Deposit and Withdraw (or Get Starter). compact: the
	## Shares page's card and the Stocks window's panel (a smaller figure, an
	## Open button to the full page).
	signal open_page
	var compact := false
	var _cap: Label
	var _bal: Label
	var _pl: Label
	var _day: Label
	var _status: Label
	var _chart: BotChart
	var _btns: HBoxContainer
	var _in: Button
	var _out: Button
	var _get: Button
	var _open: Button

	func _init(small := false) -> void:
		compact = small
		add_theme_constant_override("separation", 6)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		add_child(top)
		_cap = UI.label("", Kit.fs_caption(), UI.sub())
		_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_cap.clip_text = true
		_cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top.add_child(_cap)
		if compact:
			# Its whole page: a quiet link on the top line, so Deposit and
			# Withdraw keep the room below even 320 wide.
			_open = DeskUI.button("Open", "plain") if Kit.desktop else UI.text_btn("Open", UI.TEXT)
			if not Kit.desktop:
				_open.custom_minimum_size = Vector2(64, UI.BTN_H)
				Kit.press_fx(_open)
			_open.pressed.connect(func():
				Kit.tick()
				open_page.emit())
			top.add_child(_open)
		_bal = UI.display("", UI.FS_FIGURE if compact else UI.FS_TITLE)
		add_child(_bal)
		var line := HFlowContainer.new()   # profit, then the day: on two lines when narrow
		line.add_theme_constant_override("h_separation", 12)
		add_child(line)
		_pl = UI.label("", Kit.fs_secondary(), UI.TEXT)
		line.add_child(_pl)
		_day = UI.label("", Kit.fs_secondary(), UI.TEXT)
		line.add_child(_day)
		_status = UI.label("", Kit.fs_caption(), UI.sub())
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(_status)
		_chart = BotChart.new()
		_chart.custom_minimum_size = Vector2(0, 96 if compact else 140)
		add_child(_chart)
		_btns = HBoxContainer.new()
		_btns.add_theme_constant_override("separation", 8)
		add_child(_btns)
		_in = _btn("Deposit", true)
		_in.pressed.connect(func():
			if BusinessPage.once(_in) and _calm():
				BotPage.on_move("bot_in", _in))
		_out = _btn("Withdraw", false)
		_out.pressed.connect(func():
			if BusinessPage.once(_out) and _calm():
				BotPage.on_move("bot_out", _out))
		_get = _btn("", true)
		_get.pressed.connect(_on_get)

	func _btn(text: String, primary: bool) -> Button:
		var b: Button
		if Kit.desktop:
			b = DeskUI.button(text, "primary" if primary else "secondary")
		else:
			b = UI.pill(text, UI.TEXT if primary else UI.RAISED, UI.INK if primary else UI.TEXT, UI.FS_BODY, 24)
			b.custom_minimum_size = Vector2(0, UI.BTN_H)
			if not primary:
				Plain.outline(b)
			Kit.press_fx(b)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_btns.add_child(b)
		return b

	var _got_ms := -100000

	func _calm() -> bool:
		## Deposit and Withdraw appear where Get Starter was: a fast second
		## tap on the bot just bought mustn't open them.
		return Time.get_ticks_msec() - _got_ms > 500

	func _on_get() -> void:
		Kit.tick()
		if not BusinessPage.once(_get):
			return
		var why := Game.bot_block_reason()
		if why != "":
			Kit.toast(why)
			return
		if Game.cash < Game.bot_price():
			Motion.shake(_get)
			Kit.toast("Need %s more" % Game.money_short(Game.bot_price() - Game.cash))
			return
		if Game.buy_bot():
			_got_ms = Time.get_ticks_msec()
			Kit.haptic("success")
			Kit.toast("%s bot · Done" % Game.bot_name(), true)
			Game.flush_changes()

	func refresh() -> void:
		var owned := Game.bot_owned()
		# The phone's card has no title of its own: it names the Bot Trader.
		var named := compact and not Kit.desktop
		_cap.text = ("%s%s bot · %s" % ["Bot Trader · " if named else "", Game.bot_name(), String(Data.BOT_STRATS[Game.bot_strat()]["name"])]) if owned else ("Bot Trader" if named else "")
		_in.visible = owned
		_out.visible = owned
		_get.visible = not owned
		_pl.visible = owned
		_day.visible = owned
		_chart.visible = owned and Game.bot_hist().size() >= 2
		if not owned:
			_bal.text = Game.bot_name(1)
			_status.text = "A bot that trades shares for you with cash you put in: about %s a paid day on average, with ups and downs and a safety net." % BotPage.pct(Game.bot_avg_day(1, 0, 0))
			_get.text = "Get Starter · " + Game.money_short(Game.bot_price())
			if Kit.desktop:
				Plain.desk_enabled(_get, Game.cash >= Game.bot_price(), true)
			else:
				Page.set_enabled(_get, Game.cash >= Game.bot_price(), true)
			return
		_bal.text = Game.money_short(Game.bot_value()) if compact else Game.money(Game.bot_value())
		var pr := Game.bot_profit()
		_pl.text = "Profit %s" % _signed(pr)
		_pl.add_theme_color_override("font_color", UI.change_color(pr) if absf(pr) >= 0.01 else UI.TEXT)
		var dc := Game.bot_day_change()
		_day.text = "Trading day %s (%s)" % [_signed(dc), Row.change_text(Game.bot_day_pct()).substr(2)]
		_day.add_theme_color_override("font_color", UI.change_color(dc) if absf(dc) >= 0.01 else UI.sub())
		_status.text = Game.bot_status()
		_chart.queue_redraw()
		if Kit.desktop:
			Plain.desk_enabled(_in, Game.bot_deposit_reason() == "", true)
		else:
			Page.set_enabled(_in, Game.bot_deposit_reason() == "", true)
		_in.tooltip_text = Game.bot_deposit_reason() if Game.bot_deposit_reason() != "" else "Cash into the bot, up to %s" % Game.money_short(Game.bot_cap())

	static func _signed(v: float) -> String:
		return ("+" if v >= 0.0 else "−") + Game.money_short(absf(v))


class BotChart extends Control:
	## The bot's balance, one point an hour (the last week), in the game's
	## chart look: one pale line, a soft fill, the "now" dot. Press and hold
	## (a computer: point) to read a value.
	var _reader: ChartKit.Reader
	var _over: ChartKit.Overlay
	var _pts := PackedVector2Array()
	var _plot := Rect2()
	var _vals: Array = []

	func _ready() -> void:
		resized.connect(queue_redraw)
		mouse_filter = Control.MOUSE_FILTER_PASS
		_over = ChartKit.Overlay.new(_paint_over)
		add_child(_over)
		_reader = ChartKit.Reader.new(self)
		_reader.moved.connect(_over.queue_redraw)

	func _gui_input(e: InputEvent) -> void:
		if _reader != null:
			_reader.feed(e)

	func _draw() -> void:
		_pts = PackedVector2Array()
		_plot = Rect2(Vector2(0, 8), size - Vector2(10, 14))
		if size.x < 20.0 or size.y < 20.0:
			return
		_vals = Game.bot_hist().duplicate()
		_vals.append(Game.bot_value())
		if _vals.size() < 2:
			ChartKit.empty(self, _plot, "")
			return
		var lo := INF
		var hi := -INF
		for v in _vals:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		var rng := ChartKit.span(lo, hi, 0.06, lo >= 0.0)
		var n := _vals.size()
		for i in n:
			_pts.append(Vector2(_plot.size.x * float(i) / float(n - 1), ChartKit.y_of(float(_vals[i]), rng.x, rng.y, _plot)))
		var col := ChartKit.trend_col(float(_vals[0]), float(_vals[n - 1]))
		ChartKit.fill(self, _pts, size.y, _plot.position.y, col, 0.14)
		ChartKit.line(self, _pts, col)
		ChartKit.marker(self, _pts[n - 1], col)

	func _paint_over(ci: Control) -> void:
		if _reader == null or _reader.x < 0.0 or _pts.size() < 2:
			return
		var i := ChartKit.nearest(_pts, _reader.x)
		if i < 0 or i >= _vals.size():
			return
		ChartKit.crosshair(ci, _plot, _pts[i], UI.TEXT)
		var back := _vals.size() - 1 - i
		ChartKit.card(ci, Rect2(Vector2.ZERO, size), _pts[i], [[Game.money_short(float(_vals[i])), UI.TEXT], ["Now" if back == 0 else "%s ago" % UI.dur(float(back) * 3600.0), UI.sub()]])
