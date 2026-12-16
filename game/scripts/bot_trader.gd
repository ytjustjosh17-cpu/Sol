class_name BotPage
extends RefCounted
## The Bot Trader (1.8): what its screens share. Since 1.9 its home is Pip,
## its own PC app (pc/apps/pc_pip.gd); the Shares page in Stocks keeps a
## small "Open Pip" link (PipLink, below). Its rules are Game's "the Bot
## Trader" section; these helpers only show them and call Game's own buttons
## (buy_bot, buy_bot_up, bot_set_strat, and TradeSheet's "bot_in" and
## "bot_out" for bot_deposit and bot_withdraw). Every number shown is read
## from Game or Data. BotChart is its 7-day balance chart.

const UP_ICON := {"strat": "gauge", "net": "lock", "res": "search", "size": "stats"}
const STRAT_ICON := ["pie", "gauge", "fire"]   # Careful, Balanced, Bold


static func _fit(r: Row) -> void:
	## A narrow phone (or big text) wraps a long line and the row grows,
	## rather than widening the page or cutting the words.
	for l in [r.title_l, r.sub_l]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.clip_text = false   # a clipped or trimmed wrapping label is one pixel high
		l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.grow_to_fit()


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
	return ("Results go up and down. Safety net: sells all if a day loses over %s. Each trade pays a %s spread. Only paid time counts. A rebirth pays your balance back.") % [
		pct(Game.bot_net_share()), pct(Data.SELL_SPREAD)]


static func up_change(k: String) -> String:
	## Just the change the next level makes ("−10% → −8%"), or where it
	## stands at the top: the short line on Pip's upgrade cards.
	var lv := Game.bot_up_level(k)
	var top := lv >= Game.bot_up_max(k)
	match k:
		"net":
			var a := "−" + pct(Game.bot_net_share(lv))
			return a if top else a + " → −" + pct(Game.bot_net_share(lv + 1))
		"res":
			var e := pct(Game.bot_edge_day(-1, lv))
			return e if top else e + " → " + pct(Game.bot_edge_day(-1, lv + 1))
		"size":
			var c := Game.money_short(Game.bot_cap_at(lv))
			return c if top else c + " → " + Game.money_short(Game.bot_cap_at(lv + 1))
	return ""


static func signed(v: float) -> String:
	return ("+" if v >= 0.0 else "−") + Game.money_short(absf(v))


# ---- taps ---------------------------------------------------------------------

static func on_strat(i: int) -> void:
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
	_buy_sheet(String(Data.BOT_STRATS[i]["name"]), "About %s a day, %d%% in shares. Bigger swings." % [pct(Game.bot_avg_day(-1, i)),
		int(round(float(Data.BOT_STRATS[i]["invest"]) * 100.0))], Game.bot_up_price("strat"), func(): return Game.buy_bot_up("strat"))


static func on_up(k: String) -> void:
	Kit.tick()
	if not Game.bot_owned():
		Kit.toast("Buy a bot first")
		return
	var pr := Game.bot_up_price(k)
	if pr <= 0.0:
		Kit.toast("Top level")
		return
	_buy_sheet(String(Data.BOT_UPS[k]["name"]), up_line(k) + ". Resets on rebirth.", pr, func(): return Game.buy_bot_up(k))


static func on_bot(t: int) -> void:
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
	_buy_sheet(String(b["name"]), "Edge %s a day, %d names, a trade every %s. Resets on rebirth." % [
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


# ---- the link on the Shares page ------------------------------------------------

class PipLink extends Row:
	## 1.9: the Shares page's (and the Stocks window's) small way to Pip: a
	## little Pip, what the bot is doing in a few words, and Open Pip. All
	## the bot's buttons live in Pip.
	var face: PipFace

	func _init() -> void:
		super("", "", true)
		name = "PipLink"
		face = PipFace.new(40.0)
		face.still = true
		set_lead(face)
		pressed.connect(func():
			Kit.tick()
			if BusinessPage.once(self):
				PcRoute.open(self, "pip"))
		BotPage._fit(self)

	func refresh() -> void:
		face.set_state(PipMood.mood(), PipMood.looks())
		# A phone: a short name, so it stays on one line beside the button.
		var nm := "Pip, your trading bot" if Kit.desktop else "Pip, trading bot"
		if not Game.app_installed("pip"):
			set_texts(nm, "Free in App Installer", "Get Pip")
		elif not Game.bot_owned():
			set_texts(nm, "Trades shares for you", "Open Pip")
		elif Game.bot_value() < 0.01:
			set_texts("Pip", "Deposit cash and it starts trading", "Open Pip")
		else:
			set_texts("Pip · " + Game.money_short(Game.bot_value()), "Today " + BotPage.signed(Game.bot_day_change()), "Open Pip")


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
