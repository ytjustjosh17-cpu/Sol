class_name AssetDetail
extends Page
## One company share or one coin: chart, what you own, buy, sell, staking and news.

const RANGES := ["1H", "1D", "1W", "1M"]   # 1.7: a month too (index 3, so saved choices still fit)
const RANGE_WORDS := ["Hour", "Day", "Week", "Month"]          # phone: words, not "1H" (a3 M13)
const RANGE_PAST := ["past hour", "past day", "past week", "past month"]
const RANGE_MIN := [60, 1440, 10080, 43200]

var kind := "share"   # "share" or "coin"
var sym := ""
var _price: Label
var _change: Label
var _seg   # Segmented on phones, Plain.DeskTabs on a computer (same API)
var _chart: PriceChart
var _own_card: Control
var _own_qty: Label
var _own_val: Label
var _own_earn: Label
var _profit: Label
var _avg: Label
var _div_pct: Label
var _mine_line: Control
var _mine_rate: Label
var _why: Label
var _news_title: Control
var _sell: Button
var _convert: Row
var _lock_row: Row
var _profit_cap: Label
var _news_box: VBoxContainer
var _news_count := -1
var _scrubbing := false
var _tc: TwoCol
const CHART_H := 180.0        # the chart in one column
const CHART_LEAST := 88.0     # ...at least, when a shorter one keeps Buy and Sell in view
const CHART_H_WIDE := 320.0   # ...beside the buttons on a wide page
var _kind_btn: Control     # 1.7: line or candles
var _ath: Label            # coins: the all-time high and how far under it
var _alert_row: Row        # coins: price alerts
var _dk_ath: Label
var _dk_alert: Button


func _fit_cols(_l := false) -> void:
	## Side by side only when both columns fit (TwoCol alone flips at
	## Kit.wide, which is too tight for the buttons and what you own).
	_tc.vertical = not Plain.two_cols()
	_tc.add_theme_constant_override("separation", 12 if _tc.vertical else 20)
	# Side by side, the chart grows to meet the column beside it (no empty half).
	if _chart != null:
		_chart.custom_minimum_size.y = _chart_fit() if _tc.vertical else (CHART_H_WIDE if not Kit.short else CHART_H)


func _chart_fit() -> float:
	## One column: the chart gives up height so Buy and Sell show whole above
	## the tab bar when the page opens (an open fold, a 360 x 640 phone at big
	## text). Where even the least chart wouldn't bring them up, it stays full.
	if _sell == null or not _sell.is_inside_tree() or _margin == null or size.y < 1.0:
		return CHART_H
	var foot := _sell.get_global_rect().end.y - _margin.get_global_rect().position.y   # (from the content's top: the same scrolled or not)
	var rest := foot - _chart.size.y
	var room := size.y - float(_margin.get_theme_constant("margin_bottom")) - rest
	# (28 clear of the tab bar, out of its fade; at the least chart, 12 will do.)
	return clampf(floorf(room), CHART_LEAST, CHART_H) if room + 16.0 >= CHART_LEAST else CHART_H


func _init(k := "share", s := "") -> void:
	kind = k
	sym = s
	var a := _asset()
	super(a[1] if not a.is_empty() else sym, true)
	wide = true   # wide screens: the chart left; buttons and what you own right (TwoCol)


func _asset() -> Array:
	return Game._stock(sym) if kind == "share" else Game._coin(sym)


func _book() -> Dictionary:
	return Game.shares if kind == "share" else Game.coins


func build() -> void:
	if Kit.desktop:
		Plain.top_fade(self)   # a soft edge under the header once scrolled
		_build_desk()
		return
	var info := info_line(kind, sym)
	var il := UI.label(info, UI.FS_SECONDARY, UI.SUB)
	il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(il)
	# Header: the badge beside the price and how it moved.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	body.add_child(head)
	var tile := AssetTile.new(sym, 56.0)
	tile.cut = UI.BG
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tile)
	SecretSpot.over(tile, "coin", 8)   # a secret
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	_price = UI.display("", 40)
	hv.add_child(_price)
	_change = UI.label("", UI.FS_SECONDARY)
	hv.add_child(_change)
	# Narrow: one column. Wide (Plain.two_cols()): the chart on the left; Buy and
	# Sell, what you own, locking and news on the right.
	var tc := TwoCol.new()
	body.add_child(tc)
	_tc = tc
	_fit_cols()
	Kit.layout_changed.connect(_fit_cols)
	resized.connect(_fit_cols.bind(false), CONNECT_DEFERRED)   # a resize within one size class
	var lcol := tc.left
	var rcol := tc.right
	_chart = PriceChart.new(sym, "1H", true)
	_chart.show_range = true
	_chart.custom_minimum_size = Vector2(0, CHART_H)
	_chart.scrub.connect(_on_scrub)
	lcol.add_child(_chart)
	_fit_cols()
	_seg = Segmented.new(RANGE_WORDS, "bare")
	var r := clampi(int(Game.ui.get("range", 1)), 0, RANGES.size() - 1)  # default 1D, the lists' window
	_seg.select(r)
	_chart.set_range(RANGES[r])
	_chart.set_candles(bool(Game.ui.get("chart_candles", false)))
	_seg.changed.connect(func(i: int):
		Kit.haptic("selection")
		Game.ui["range"] = i
		_chart.set_range(RANGES[i])
		refresh())
	# The range words, and on the right the switch between line and candles.
	var rr := HBoxContainer.new()
	rr.add_theme_constant_override("separation", 0)
	lcol.add_child(rr)
	_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr.add_child(_seg)
	var kb := IconButton.new("stats", 48.0)
	kb.name = "CandleSwitch"
	kb.pressed.connect(_toggle_candles)
	rr.add_child(kb)
	_kind_btn = kb
	_paint_kind()
	if kind == "coin":
		_ath = UI.label("", UI.FS_CAPTION, UI.SUB)
		_ath.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_ath.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lcol.add_child(_ath)
	# Buy (the main action) and Sell sit right under the chart, so the tab bar
	# never hides them; wide, they head the right column, beside the chart.
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 8)
	rcol.add_child(bv)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	bv.add_child(h)
	_sell = button("Sell", false, _on_sell)
	_sell.set_meta("why", func():
		if not _blocked_sell():
			Kit.toast("Nothing to sell yet")
		return "")
	_sell.custom_minimum_size.y = UI.BTN_PRIMARY_H
	h.add_child(_sell)
	var buy := button("Buy", true, _on_buy)
	buy.custom_minimum_size.y = UI.BTN_PRIMARY_H
	h.add_child(buy)
	# Shares: what one pays; or why there is nothing to sell yet.
	_why = UI.label("", UI.FS_SECONDARY, UI.SUB)
	_why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bv.add_child(_why)

	# What you own, in one card on one three-column grid: hidden when you own none.
	var c := card(rcol)
	_own_card = c.get_parent()
	var cols := _cols(c, ["Shares" if kind == "share" else "Coins", "Value", "Earns"], [] if kind == "share" or Kit.desktop else [1.0, 1.0, 1.6])   # "+£5.31K /h" on one line
	_own_qty = cols[0]
	_own_val = cols[1]
	_own_earn = cols[2]
	separator(c)
	var third := "Dividend" if kind == "share" else "Mines"
	var pc := _cols(c, ["Profit", "Paid each", third], [] if kind == "share" or Kit.desktop else [1.0, 1.0, 1.6])
	_profit = pc[0]
	_profit_cap = _profit.get_parent().get_child(0)
	_avg = pc[1]
	if kind == "share":
		_div_pct = pc[2]
	else:
		_mine_rate = pc[2]
		_mine_line = pc[2].get_parent()
		# "214 AVAX /h" at Extra text on 320 is wider than its third: it wraps
		# there, never widening the page.
		_mine_rate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_own_earn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if kind == "coin":
		# What you can do with them, under what you own: lock (it pays), then
		# convert and alerts as quieter rows on the same card.
		var lc := card(rcol)
		_lock_row = Row.new("lock", "", true)
		InvestPage._wrap(_lock_row)
		_lock_row.pressed.connect(_on_stake)
		lc.add_child(_lock_row)
		separator(lc, 50)
		_convert = Row.new("update", "", true)
		InvestPage._wrap(_convert)   # a narrow column wraps it, never "..."
		_convert.set_texts("Convert", "%s%% fee" % str(snappedf(Data.SELL_SPREAD * 100.0, 0.1)))
		_convert.pressed.connect(func():
			Kit.tick()
			_on_convert())
		lc.add_child(_convert)
		# 1.7: price alerts, a quiet line in the news when the price crosses.
		separator(lc, 50)
		_alert_row = Row.new("news", "", true)
		_alert_row.name = "AlertRow"
		InvestPage._wrap(_alert_row)
		_alert_row.pressed.connect(func():
			Kit.tick()
			_on_alert())
		lc.add_child(_alert_row)
	_news_title = UI.label("News", UI.FS_BODY, UI.TEXT, true)
	rcol.add_child(_news_title)
	_news_box = card(rcol)
	h.resized.connect(_fit_cols, CONNECT_DEFERRED)   # the buttons are placed: now the chart knows its room
	head.resized.connect(_fit_cols, CONNECT_DEFERRED)


func _cols(c: Control, caps: Array, ratios: Array = []) -> Array:
	## Labelled columns: a small caption over each value. Returns the value labels.
	## Two-column rows use 2:1, so their second column lines up with the third above.
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 16)
	for side in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	c.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	m.add_child(h)
	var out: Array = []
	for k in caps.size():
		var cap: String = caps[k]
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.size_flags_stretch_ratio = float(ratios[k]) if k < ratios.size() else 1.0
		h.add_child(v)
		v.add_child(UI.label(String(cap), UI.FS_CAPTION, UI.SUB))
		var l := UI.label("", UI.FS_BODY, UI.TEXT, true)
		v.add_child(l)
		out.append(l)
	return out


static func info_line(k: String, s: String) -> String:
	## Under the title. Shares: ticker, sector, risk. Coins: the ticker (news
	## names it; left out when it is the name), the risk and its daily swing.
	var a: Array = Game._stock(s) if k == "share" else Game._coin(s)
	if k == "share":
		return "%s · %s · %s risk" % [s, a[4], InvestPage.risk_name(k, s)]
	var t := "%s risk · Swings about %d%% a day" % [InvestPage.risk_name(k, s), int(round(Game.coin_day_swing(s)))]
	return t if String(a[1]) == s else s + " · " + t


static func price_text(p: float) -> String:
	if p <= 0.0:
		return Game.CUR + "0.00"
	if Kit.desktop and p < 1.0:
		# A computer: one rule under £1, three significant figures with no
		# trailing zeros (but always pence): £0.60, £0.145, £0.000008.
		var dec := clampi(int(floor(-log(p) / log(10.0))) + 3, 2, 12)
		var t := ("%." + str(dec) + "f") % p
		while t.ends_with("0") and t.length() - t.find(".") - 1 > 2:
			t = t.left(t.length() - 1)
		return Game.CUR + t
	if p < 0.01:
		# Tiny prices (Shiba Inu, Pepe): three significant figures.
		var dec := clampi(int(ceil(-log(p) / log(10.0))) + 2, 3, 12)
		return Game.CUR + ("%." + str(dec) + "f") % p
	if p < 1.0:
		return Game.CUR + "%.3f" % p
	return Game.money(p)


static func qty_text(q: float) -> String:
	if q >= 1000.0:
		return Game.group(int(q))
	if q >= 1.0:
		return "%.2f" % q
	if q < 1e-9:
		return "0"
	if q < 0.001:
		# Two figures: £1 of Bitcoin once read "0.0000 BTC".
		return ("%." + str(mini(10, int(ceil(-log(q) / log(10.0))) + 1)) + "f") % q
	return "%.4f" % q


static func div_pct_day(s: String) -> float:
	## A share's dividend as a % a day at today's price (the pay per share is
	## set; as a % it moves with the price).
	return Game.dividend_rate(s) * 24.0 / maxf(Game.price(s), 0.0001) * 100.0


static func pct_text(v: float) -> String:
	## A % that reads well at any size: 24%, 5.8%, 0.30%.
	if v >= 10.0:
		return "%d%%" % int(round(v))
	if v >= 1.0:
		return "%.1f%%" % v
	if v > 0.0 and v < 0.01:
		return "under 0.01%"   # a lock deep past the limit: never "0.00%"
	return "%.2f%%" % v


static func lock_after(s: String, extra: float) -> Dictionary:
	## What a coin's lock really pays once `extra` more coins are locked, after
	## the limit on all locks together (Game.stake_rate_day()).
	## {day: % a day, hour: money an hour, capped: paid less than the coin's full rate}
	var full := Game.stake_rate(s) * 24.0 * 100.0
	var p := Game.price(s)
	if not Game.coins.has(s) or p <= 0.0:
		return {"day": full, "hour": 0.0, "capped": false}
	var keep := Game.staked(s)
	var amt := keep + maxf(0.0, extra)
	# The game's own preview (a % a day, after the shared limit).
	var day := Game.stake_rate_day(s, maxf(0.0, extra))
	return {"day": day, "hour": amt * p * day / 100.0 / 24.0, "capped": day < full * 0.999}


static func lock_earn_text(la: Dictionary, who := "Earns") -> String:
	## "Earns 0.30% a day (+144 /h)." from lock_after(); the £ an hour is for
	## the whole lock, so a preview names it (who: "All your locked XRP then earns").
	var t := "%s %s a day" % [who, pct_text(float(la["day"]))]
	if float(la["hour"]) >= 0.01:
		t += " (%s)" % UI.per_h(float(la["hour"]))
	return t + "."


const LOCK_LEFT := "Lock room left"


static func hold_rule() -> String:
	## The share hold bonus in one plain phrase, from Data.
	return "+%d%% dividends for each day you keep it, up to +%d%%" % [int(round(Data.SHARE_HOLD_STEP * 100.0)), int(round(Data.SHARE_HOLD_STEP * Data.SHARE_HOLD_DAYS * 100.0))]


static func sector_rule() -> String:
	## The sector bonus in one plain phrase, from Data.
	return "+%d%% for each extra sector you own, so own shares in more sectors" % int(round(Data.SHARE_SECTOR_STEP * 100.0))


static func bonus_text(v: float) -> String:
	## A dividend bonus in one style everywhere: whole percents, "+0%".
	return "+%d%%" % int(round(maxf(0.0, v) * 100.0))


static func lock_label(s: String) -> String:
	## One name for the lock button in every place, for the same state:
	## nothing locked "Lock to earn", a lock running "Lock more", a lock that
	## has ended "Unlock".
	var locked := Game.staked(s)
	if locked <= 0.0:
		return "Lock to earn"
	return "Lock more" if Game.stake_left(s) > 0.0 else "Unlock"


static func lock_left_tip() -> String:
	## What "Lock earnings left" means, and why it matters.
	return "What more locks can still earn an hour. %s" % lock_limit_text()


static func qty_sum(parts: Array) -> String:
	## A count made of parts shown beside it (free + locked, owned + bought),
	## so it agrees with them: each part is floored like qty_text does, then
	## added (9,523 free + 28,571 locked reads 38,094, never 38,095). Negative
	## parts take away (what is left after a sale).
	var total := 0.0
	for v in parts:
		total += float(v)
	if total < 1000.0 or total >= 1.0e6:
		return InvestPage.qty_short(maxf(0.0, total))
	var n := 0
	for v in parts:
		var f := float(v)
		n += int(f) if f >= 0.0 else -int(-f)
	return InvestPage.qty_short(float(maxi(0, n)))


static func qty_pair(base: float, add: float) -> String:
	return qty_sum([base, add])


static func lock_limit_text() -> String:
	## Why a lock can pay less than the coin's own rate, in plain words.
	## 1.4: measured against company income and rent (Game.cap_income()).
	return "All locks pay at most %d%% of company and rent income (%s now)." % [int(round(Data.STAKE_CAP * 100.0)), UI.per_h(maxf(Game.cap_income(), 200.0) * Data.STAKE_CAP)]


static func change_text(pct: float) -> String:
	return Plain.change(pct)


var _chart_key := 0


func _redraw_chart() -> void:
	## Pages refresh up to 4 times a second; the chart only changes with the
	## price, a market step or a new range (a new chart), so redraw only then.
	var k := hash([Game.price(sym), Game.counters.get("market_ticks", 0), _seg.index, _chart.get_instance_id()])
	if k != _chart_key:
		_chart_key = k
		_chart.queue_redraw()


func _on_scrub(p: float, i: int, n: int) -> void:
	_scrubbing = p >= 0.0
	if _scrubbing:
		_price.text = price_text(p)
		var steps := n - 1 - i
		var unit: int = int(PriceChart.STEP_MIN.get(RANGES[_seg.index], 1))
		_change.text = "now" if steps == 0 else "%s ago" % Plain.dur(float(steps * unit * 60))
		_change.add_theme_color_override("font_color", UI.SUB)
	else:
		_chart_key = 0   # the scrub line goes: draw the chart afresh
		refresh()


func refresh() -> void:
	if _price == null:
		return
	if Kit.desktop:
		_refresh_desk()
		return
	if not _scrubbing:
		_price.text = price_text(Game.price(sym))
		var move := Game.change_pct(sym, RANGE_MIN[_seg.index])
		_change.text = "%s · %s" % [change_text(move), RANGE_PAST[_seg.index]]
		_change.add_theme_color_override("font_color", UI.change_color(move))
		_redraw_chart()
	var book := _book()
	var free := Game.holding(book, sym)
	var locked := Game.staked(sym) if kind == "coin" else 0.0
	var total := free + locked
	var worth := total * Game.price(sym)
	var paid: float = float(book[sym]["cost"]) if book.has(sym) else 0.0
	var avg := Game.avg_price(book, sym) if total > 0.0 else 0.0
	_chart.avg_price = avg
	_own_card.visible = total > 0.0
	var earn := free * Game.dividend_rate(sym) if kind == "share" else Game.stake_earn_per_hour(sym) + Game.mine_per_hour(sym) * Game.price(sym)
	_own_qty.text = qty_sum([free, locked])
	_own_val.text = Game.money_short(worth)
	_own_earn.text = "+%s /h" % Game.money_short(earn) if earn > 0.0 else Game.CUR + "0 /h"
	var gain := worth - paid
	var pct := gain / paid * 100.0 if paid > 0.0 else 0.0
	# The money in the value, the % in its caption, so all three columns fit.
	_profit.text = "%s%s" % ["+" if gain >= 0 else "−", Game.money_short(absf(gain))]
	_profit_cap.text = "Profit (%s%.1f%%)" % ["+" if gain >= 0 else "−", absf(pct)] if paid > 0.0 and absf(pct) >= 0.05 else "Profit"
	_profit.add_theme_color_override("font_color", UI.change_color(gain))
	_avg.text = price_text(avg) if paid > 0.0 else "Mined"
	if paid <= 0.0 and worth > 0.0:
		_profit.text = "+" + Game.money_short(worth)
		_profit.add_theme_color_override("font_color", UI.UP)
	elif absf(pct) < 0.05:
		_profit.text = "No change"
		_profit.add_theme_color_override("font_color", UI.TEXT)
	var div_line := ""
	if kind == "share":
		# A set amount per share each hour; as a % it moves with the price.
		var dp := div_pct_day(sym)
		_div_pct.text = "%s a day" % pct_text(dp)
		div_line = "Pays %s a day" % pct_text(dp)
	if kind == "coin":
		var nr := Game.rig_count(sym)
		# The column stays, so the three columns line up with the row above.
		# With the coin's ticker, kept short (123K) so it fits its third of the row.
		var mq := Game.mine_per_hour(sym)
		var mt := Game.money_short(mq).substr(Game.CUR.length()) if mq >= 1000.0 else InvestPage.qty_short(mq)
		_mine_rate.text = "%s %s /h" % [mt, sym] if nr > 0 else "-"
		_lock_row.get_parent().get_parent().visible = true   # 1.7: alerts are on this card too
		_lock_row.visible = total > 0.0   # nothing to lock until you own some
		_lock_row.get_parent().get_child(_lock_row.get_index() + 1).visible = total > 0.0   # its line
		_convert.visible = total > 0.0
		_convert.get_parent().get_child(_convert.get_index() + 1).visible = total > 0.0
		_alert_row.set_texts("Price alerts", alerts_text(sym), "")
		_ath.text = ath_text(sym)
		var left := Game.stake_left(sym)
		# The real % a day (after the limit on all locks): for what is locked,
		# or, before any lock, for locking all you hold.
		var la := lock_after(sym, 0.0 if locked > 0.0 else free)
		var rate := "%s a day" % pct_text(float(la["day"]))
		var pd := Game.stake_payback_days(sym)
		if pd != INF and pd < 1000.0 and not Kit.narrow():
			rate += " · Earns back in %dd" % int(ceil(pd))   # days a lock takes to earn its value again in coins
		if locked <= 0.0:
			_lock_row.set_texts(lock_label(sym), rate if rate.contains("back in") else "%s · %d hours" % [rate, int(Data.STAKE_LOCK_H)], "")
		elif left > 0.0:
			_lock_row.set_texts("Locked " + InvestPage.qty_short(locked), rate.get_slice(" · Earns back", 0) + (" · Free %s" % InvestPage.qty_short(free) if free > 0.0 else ""), Plain.dur(left))   # the timer sits beside it: no second time
		else:
			_lock_row.set_texts("Locked " + InvestPage.qty_short(locked), "Earning · Can unlock", "Unlock")
		# All locked: the row says so in words, not a faded grey row.
		_convert.set_texts("Convert", "%s%% fee" % str(snappedf(Data.SELL_SPREAD * 100.0, 0.1)) if free > 0.0 else "All locked")
	Page.set_enabled(_sell, free > 0.0, false)
	# Why Sell can't be used goes on the button itself, so it can't be missed.
	var sell_t := "Sell"
	if free <= 0.0 and locked > 0.0:
		sell_t = "Sell · Locked" if Game.stake_left(sym) > 0.0 else "Sell · Unlock first"   # the time left is on the Locked row
	if _sell.text != sell_t:
		_sell.text = sell_t
	var why := ""
	if total <= 0.0:
		why = div_line if div_line != "" else "Nothing to sell yet"
	elif kind == "share":
		# 1.4: dividends grow the longer you keep a holding (the pay shown includes it).
		var hd := int(Game.share_held_days(sym))
		# Plain words (a3 M13): "Kept 3 days +3%", "More sectors +8%".
		# Nothing yet (day 0, no bonus) says nothing: "Kept 0 days +0%" was noise.
		var parts: Array = []
		if hd > 0 or bonus_text(Game.hold_bonus(sym)) != "+0%":
			var kept := "under a day" if hd == 0 else "%d day%s" % [hd, "" if hd == 1 else "s"]   # never "Kept 0 days +7%"
			parts.append("Kept %s %s" % [kept, bonus_text(Game.hold_bonus(sym))])
		if bonus_text(Game.portfolio_bonus()) != "+0%":
			parts.append("More sectors %s" % bonus_text(Game.portfolio_bonus()))
		why = " · ".join(parts)
	_why.text = why
	_why.visible = why != ""
	var news_n := int(Game.counters.get("news_total", 0))
	if news_n != _news_count:
		_news_count = news_n
		_fill_news()


func _toggle_candles() -> void:
	## Line or candles (remembered for every chart page).
	Kit.haptic("selection")
	var on := not bool(Game.ui.get("chart_candles", false))
	Game.ui["chart_candles"] = on
	_chart.set_candles(on)
	_paint_kind()


func _paint_kind() -> void:
	## The switch shows what a tap gives: candles from the line, the line from candles.
	var on := bool(Game.ui.get("chart_candles", false))
	if _kind_btn is IconButton:
		var ic: Icon = (_kind_btn as IconButton)._icon
		ic.kind = "invest" if on else "stats"
		ic.queue_redraw()
		_kind_btn.tooltip_text = "Show a line" if on else "Show candles"
	elif _kind_btn is Button:
		(_kind_btn as Button).text = "Line" if on else "Candles"


static func ath_text(s: String) -> String:
	## "All-time high £98.2K · 12.5% under" (the high and the gap the game keeps).
	var under := Game.ath_under_pct(s)
	if under < 0.05:
		return "All-time high %s · at it now" % price_text(Game.ath(s))
	return "All-time high %s · %s under" % [price_text(Game.ath(s)), pct_text(under)]


static func alerts_text(s: String) -> String:
	## This coin's alerts in words: "Over £82.6K · Under £67.6K", or how to set one.
	var parts: Array = []
	for al in Game.alerts_for(s):
		parts.append(("Over " if bool(al["above"]) else "Under ") + Game.alert_money(float(al["at"])))
	return " · ".join(parts) if not parts.is_empty() else "Tell me when it crosses a price"


func _on_alert() -> void:
	## A pick list: the alerts set (tap to remove), then prices to set one at
	## (today's price and the steps in Data.ALERT_STEPS; what a line shows is
	## exactly what it sets).
	var opts: Array = []
	for al in Game.alerts_for(sym):
		var at := float(al["at"])
		opts.append([["del", at], "Remove: %s %s" % ["over" if bool(al["above"]) else "under", Game.alert_money(at)]])
	var why := Game.alert_block_reason()
	if why == "":
		for pct in Data.ALERT_STEPS:
			var at := Game.alert_price(sym, float(pct))
			opts.append([["add", at, float(pct) > 0.0], "%s %s" % ["Over" if pct > 0.0 else "Under", Game.alert_money(at)], null, "%s%d%%" % ["+" if pct > 0.0 else "−", int(absf(pct))]])
	var body := "A quiet line in the news when %s crosses it. Now %s." % [sym, Game.alert_money(Game.price(sym))]
	if why != "":
		body += " " + why + "."
	Kit.pick("Price alerts", opts, null, func(v):
		var a: Array = v
		if String(a[0]) == "del":
			Game.remove_alert(sym, float(a[1]))
		elif bool(a[2]) != (float(a[1]) > Game.price(sym)):   # the price passed it with the list open
			Kit.toast("%s is already %s %s" % [sym, "over" if bool(a[2]) else "under", Game.alert_money(float(a[1]))])
		elif Game.add_alert(sym, float(a[1])):
			Kit.toast("Alert set: %s %s" % [sym, Game.alert_money(float(a[1]))])
		refresh(), body)


func _fill_news() -> void:
	for ch in _news_box.get_children():
		ch.queue_free()
	var items := Game.news_for(sym)
	# No news: no empty section at all.
	_news_title.visible = not items.is_empty()
	_news_box.get_parent().visible = not items.is_empty()
	if items.is_empty():
		return
	for i in range(mini(items.size(), 3)):
		if i > 0:
			separator(_news_box)
		_news_box.add_child(NewsPage.news_row(items[i], false))


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and _scrubbing:
		_scrubbing = false
		if _chart:
			_chart.set_range(_chart.range_name)
	if what == NOTIFICATION_PREDELETE:
		for l in _dk_heads:   # headlines out of the news table go with the page
			if is_instance_valid(l) and (l as Node).get_parent() == null:
				(l as Node).free()


func _needs_app() -> bool:
	## 1.7: buying, swapping and locking need the Stocks or Coin Wallet app
	## (a link from the news or Earn can open this page without it). Says
	## why and opens the way there: the app's row in App Installer, or the PC.
	var why := Game.trade_block_reason(kind)
	if why == "":
		return false
	Kit.haptic("error")
	Kit.toast(why)
	PcRoute.open(self, PcRoute.app_for(kind))
	return true


func _on_buy() -> void:
	if not BusinessPage.once(self):
		return   # one sheet per tap; its button guards the second tap too (TradeSheet.GO_GUARD_MS)
	if _needs_app():
		return
	if Game.cash < 0.01:
		Kit.toast("No cash to spend")
		return
	TradeSheet.open(kind, sym, "buy")


func _blocked_sell() -> bool:
	## True (with a reason shown) when there are no free coins or shares to move.
	if Game.holding(_book(), sym) > 0.0:
		return false
	Kit.haptic("error")
	if kind == "coin" and Game.staked(sym) > 0.0 and Game.stake_left(sym) > 0.0:
		Kit.toast("All locked · Free in " + Plain.dur(Game.stake_left(sym)))
	elif kind == "coin" and Game.staked(sym) > 0.0:
		Kit.toast("Unlock first")
	else:
		Kit.toast("None owned yet")
	return true


func _on_sell() -> void:
	if not BusinessPage.once(self):
		return
	if not _blocked_sell():
		TradeSheet.open(kind, sym, "sell")


func _on_convert() -> void:
	if not _blocked_sell() and not _needs_app():
		TradeSheet.open(kind, sym, "convert")


func _on_stake() -> void:
	## One sheet for locking and unlocking.
	Kit.tick()
	var free := Game.holding(Game.coins, sym)
	var locked := Game.staked(sym)
	var actions: Array = []
	if locked > 0.0 and Game.stake_left(sym) <= 0.0:
		actions.append({"text": "Unlock " + qty_text(locked), "style": "primary", "call": _on_unstake})
	var matured := locked > 0.0 and Game.stake_left(sym) <= 0.0
	if free > 0.0 and not matured:   # unlock first, so ready coins are never re-locked by mistake
		# Any amount: slider, chips or a typed amount.
		if _needs_app():
			return
		TradeSheet.open(kind, sym, "lock")
		return
	actions.append({"text": "Close", "style": "plain"})
	var la := lock_after(sym, 0.0)
	var body_t := "%s Locked %d hours." % [lock_earn_text(la), int(Data.STAKE_LOCK_H)]
	if bool(la["capped"]):
		body_t += "\n" + lock_limit_text()
	if free <= 0.0 and locked <= 0.0:
		body_t = "Buy some %s first." % sym
	elif locked > 0.0 and Game.stake_left(sym) > 0.0:
		body_t += "\nUnlocks in " + Plain.dur(Game.stake_left(sym)) + "."
	Kit.sheet("Lock " + sym, body_t, actions)


func _on_unstake() -> void:
	if Game.unstake(sym):
		Kit.haptic("success")
		Kit.toast("Unlocked " + sym, true)


# ---- desktop (Kit.desktop) ---------------------------------------------------
# The inspector beside the market: the quote and a big chart (hover reads a
# price), an order ticket (the figures a trade needs, Buy and Sell, and for a
# coin Lock and Convert, each opening the trade dialog), your position, and
# the news for this name.

var _dk_hi: Label
var _dk_lo: Label
var _dk_cash: Label
var _dk_own: Label
var _dk_pays: Label
var _dk_pays_cap: Label
var _dk_fee: Label
var _dk_buy: Button
var _dk_lock: Button
var _dk_conv: Button
var _dk_pos: DeskPanel
var _dk_news: DeskPanel
var _dk_news_t: DeskTable
var _dk_heads: Array = []    # the news table's headline labels (two lines, reused)
var _dk_info: Label
var _dk_held: DeskPanel.Stat   # shares: how long kept, and the two dividend bonuses
var _dk_hold: DeskPanel.Stat
var _dk_sect: DeskPanel.Stat
var _dk_rules: Label
const DK_CHART_ROOM := 550.0   # the inspector's height less this is the chart's (the rest of the quote and the trade ticket)


func _build_desk() -> void:
	# The quote: logo, price and move, the facts, the range switch, the chart.
	var q := DeskPanel.new("")
	body.add_child(q)
	var head := Plain.desk_row(12)
	q.body.add_child(head)
	var tile := AssetTile.new(sym, 44.0)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tile)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	_price = UI.display("", Kit.fs_title())
	hv.add_child(_price)
	_change = UI.label("", Kit.fs_secondary())
	hv.add_child(_change)
	_seg = Plain.DeskTabs.new(RANGES, true)
	_seg.tooltip_text = "Last hour, day, week or month"
	var r := clampi(int(Game.ui.get("range", 1)), 0, RANGES.size() - 1)
	_seg.select(r)
	_seg.changed.connect(func(i: int):
		Game.ui["range"] = i
		_chart.set_range(RANGES[i])
		refresh())
	var kbd := DeskUI.button("Candles", "plain", "Show the price as candles or a line")
	kbd.name = "CandleSwitch"
	kbd.custom_minimum_size.y = 32
	kbd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kbd.pressed.connect(_toggle_candles)
	_kind_btn = kbd
	var info := info_line(kind, sym)
	_dk_info = UI.label(info, Kit.fs_caption(), Plain.sub_col())
	q.body.add_child(_dk_info)
	# 1.7: the four ranges and the line or candles switch on a line of their
	# own (four ranges beside the price were too wide for the inspector).
	var rr := Plain.desk_row(8)
	q.body.add_child(rr)
	rr.add_child(_seg)
	var rgap := Control.new()
	rgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr.add_child(rgap)
	rr.add_child(kbd)
	_chart = PriceChart.new(sym, RANGES[r], true)
	_chart.show_range = true
	_chart.set_candles(bool(Game.ui.get("chart_candles", false)))
	_paint_kind()
	_chart.custom_minimum_size = Vector2(0, 240)
	_chart.scrub.connect(_on_scrub)
	q.body.add_child(_chart)
	resized.connect(_dk_fit_chart)
	Kit.layout_changed.connect(func(_l: bool): _dk_fit_chart())
	_dk_fit_chart.call_deferred()
	var hl := Plain.desk_row(16)
	q.body.add_child(hl)
	_dk_hi = _dk_fig(hl, "High", "The highest price in this range")
	_dk_lo = _dk_fig(hl, "Low", "The lowest price in this range")
	_avg = _dk_fig(hl, "Your average", "What you paid for each one, on average (the dashed line)")
	if kind == "coin":
		# 1.7: the all-time high, one quiet line (a fourth figure made the column too wide).
		_dk_ath = UI.label("", Kit.fs_caption(), Plain.sub_col())
		_dk_ath.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_dk_ath.tooltip_text = "The highest price this coin has reached, and how far under it it is now"
		_dk_ath.mouse_filter = Control.MOUSE_FILTER_PASS
		q.body.add_child(_dk_ath)
	# The order ticket: what you have, what it pays, and the trades.
	var t := DeskPanel.new("Trade")
	body.add_child(t)
	_dk_fee = UI.label("", Kit.fs_caption(), Plain.sub_col())
	t.header_right.add_child(DeskUI.tip(_dk_fee, "Selling (or converting) keeps this part of the value"))
	_dk_cash = Plain.desk_line("Cash")[1]
	_dk_own = Plain.desk_line("You own")[1]
	var pl: Array = Plain.desk_line("Pays")
	_dk_pays = pl[1]
	_dk_pays_cap = (pl[0] as HBoxContainer).get_child(0)
	for row in [_dk_cash.get_parent(), _dk_own.get_parent(), pl[0]]:
		t.body.add_child(row)
	var bh := Plain.desk_row(8)
	t.body.add_child(bh)
	_dk_buy = DeskUI.button("Buy", "primary", "Buy with your cash")
	_dk_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dk_buy.pressed.connect(_on_buy)
	bh.add_child(_dk_buy)
	_sell = DeskUI.button("Sell", "secondary")
	_sell.custom_minimum_size.y = Kit.primary_h()
	_sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell.pressed.connect(func():
		if _sell.get_meta("blocked", false):
			_blocked_sell()
			return
		_on_sell())
	bh.add_child(_sell)
	if kind == "coin":
		var ch := Plain.desk_row(8)
		t.body.add_child(ch)
		_dk_lock = DeskUI.button(lock_label(sym), "secondary")
		_dk_lock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_dk_lock.pressed.connect(_on_stake)
		ch.add_child(_dk_lock)
		_dk_conv = DeskUI.button("Convert", "secondary", "Swap into another coin at the usual %s%% fee" % str(snappedf(Data.SELL_SPREAD * 100.0, 0.1)))
		_dk_conv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_dk_conv.pressed.connect(_on_convert)
		ch.add_child(_dk_conv)
		_dk_alert = DeskUI.button("Price alert", "secondary", "A quiet line in the news when the price crosses yours")
		_dk_alert.name = "AlertButton"
		_dk_alert.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_dk_alert.pressed.connect(_on_alert)
		t.body.add_child(_dk_alert)   # its own line: three buttons in a row are too wide for the inspector
	_why = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.body.add_child(_why)
	# Your position: hidden until you own some.
	_dk_pos = DeskPanel.new("Your position")
	body.add_child(_dk_pos)
	_own_card = _dk_pos
	var third := "Dividend" if kind == "share" else "Mines"
	var specs: Array = [["Shares" if kind == "share" else "Coins"], ["Value"], ["Earns"], ["Profit"], ["Avg buy"], [third]]
	if kind == "share":
		# 1.4 fix round: the two dividend bonuses on this holding, with the rules.
		specs.append_array([["Held", "How long you have kept these shares"], ["Hold bonus", ""], ["Sector bonus", ""]])
	var st: Array = Plain.desk_stats(_dk_pos.body, specs, 3)
	_own_qty = st[0].val
	_own_val = st[1].val
	_own_earn = st[2].val
	_profit = st[3].val
	_profit_cap = st[3].cap
	var avg_l: Label = st[4].val
	_dk_pos.set_meta("avg", avg_l)
	if kind == "share":
		_div_pct = st[5].val
		_dk_held = st[6]
		_dk_hold = st[7]
		_dk_sect = st[8]
		_dk_rules = UI.label("", Kit.fs_caption(), Plain.sub_col())
		_dk_rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_dk_pos.body.add_child(_dk_rules)
	else:
		_mine_rate = st[5].val
	# News for this name.
	_dk_news = DeskPanel.new("News", true)
	body.add_child(_dk_news)
	_dk_news_t = DeskTable.new([
		{"key": "when", "title": "When", "width": 52, "sortable": false},
		{"key": "head", "title": "Headline", "sortable": false},
		{"key": "move", "title": "Move", "width": 92, "align": "right", "sortable": false},
	])
	_dk_news_t.selectable = false
	_dk_news_t.row_height = 60   # a headline wraps to two lines instead of an ellipsis
	_dk_news.body.add_child(_dk_news_t)
	_news_title = _dk_news
	_news_box = VBoxContainer.new()   # (the phone's list; unused here)
	_news_box.visible = false
	add_child(_news_box)   # owned by the page, so it is freed with it (no orphan per visit)


func _dk_fit_chart() -> void:
	## The chart gives up height on a short window (a 768 laptop), so the
	## trade buttons stay on screen without scrolling: 240 when there is room,
	## never under 132.
	if _chart == null or not is_inside_tree():
		return
	var room := size.y if size.y > 0.0 else Kit.units.y - Kit.TOPBAR_H
	var h := clampf(room - DK_CHART_ROOM, 132.0, 240.0)
	if absf(_chart.custom_minimum_size.y - h) >= 1.0:
		_chart.custom_minimum_size.y = h


func _dk_fig(parent: Control, cap: String, tip: String) -> Label:
	var s := DeskPanel.Stat.new(cap, tip, false, Kit.fs_body())
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return s.val


func _refresh_desk() -> void:
	if not _scrubbing:
		_price.text = price_text(Game.price(sym))
		_price.add_theme_font_override("font", UI.caps_font(_price.text))
		var move := Game.change_pct(sym, RANGE_MIN[_seg.index])
		_change.text = "%s · %s" % [change_text(move), RANGES[_seg.index]]
		_change.add_theme_color_override("font_color", UI.change_color(move))
		_redraw_chart()
	var vals := _chart.values()
	if vals.size() > 1:
		_dk_hi.text = price_text(float(vals.max()))
		_dk_lo.text = price_text(float(vals.min()))
	if _dk_ath != null:
		_dk_ath.text = ath_text(sym)
		var al := Game.alerts_for(sym)
		_dk_alert.text = "Price alert" if al.is_empty() else "Alerts (%d)" % al.size()
		_dk_alert.tooltip_text = "A quiet line in the news when the price crosses yours" + ("" if al.is_empty() else ": " + alerts_text(sym))
	var book := _book()
	var free := Game.holding(book, sym)
	var locked := Game.staked(sym) if kind == "coin" else 0.0
	var total := free + locked
	var p := Game.price(sym)
	var worth := total * p
	var paid: float = float(book[sym]["cost"]) if book.has(sym) else 0.0
	var avg := Game.avg_price(book, sym) if total > 0.0 else 0.0
	_chart.avg_price = avg
	_avg.text = price_text(avg) if paid > 0.0 else ("Mined" if total > 0.0 else "-")
	_dk_fee.text = "Sell fee %s%%" % str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))
	_dk_cash.text = Game.money(Game.cash)
	var unit := " shares" if kind == "share" else " " + sym
	_dk_own.text = ("%s free · %s locked" % [InvestPage.qty_short(free), InvestPage.qty_short(locked)]) if locked > 0.0 else InvestPage.qty_short(total) + unit
	var left := Game.stake_left(sym) if kind == "coin" else 0.0
	if kind == "share":
		_dk_pays_cap.text = "Pays"
		_dk_pays.text = "%s a share/h · %s a day" % [price_text(Game.dividend_rate(sym)), AssetDetail.pct_text(div_pct_day(sym))]
		var tip := "Bonuses included: hold %s, sectors %s." % [bonus_text(Game.hold_bonus(sym)), bonus_text(Game.portfolio_bonus())]
		tip += "\nHold bonus: %s.\nSector bonus: %s." % [hold_rule(), sector_rule()]
		(_dk_pays.get_parent() as Control).tooltip_text = tip
	else:
		# The lock's time shows here only: the buttons say what they do and
		# their tooltips say why not.
		var la := lock_after(sym, 0.0 if locked > 0.0 else free)
		_dk_pays_cap.text = "Locked earns" if locked > 0.0 else "Lock pays"
		var when := "%s lock" % Plain.hours(Data.STAKE_LOCK_H)
		if locked > 0.0:
			when = ("Unlocks in " + Plain.dur(left)) if left > 0.0 else "Unlocked"
		_dk_pays.text = "%s a day · %s" % [pct_text(float(la["day"])), when]
		(_dk_pays.get_parent() as Control).tooltip_text = lock_earn_text(la) + (("\n" + lock_limit_text()) if bool(la["capped"]) else "")
	# Sell: the button keeps its name; why it can't be used is in its tooltip.
	Plain.desk_enabled(_sell, free > 0.0)
	if _sell.text != "Sell":
		_sell.text = "Sell"
	var sell_tip := "Sell for cash, less the %s%% fee" % str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))
	if free <= 0.0:
		sell_tip = "Nothing to sell yet"
		if locked > 0.0:
			sell_tip = ("All locked: unlocks in " + Plain.dur(left)) if left > 0.0 else "Unlock them first"
	_sell.tooltip_text = sell_tip
	Plain.desk_enabled(_dk_buy, Game.cash >= 0.01, true)
	_dk_buy.tooltip_text = "Buy with your cash" if Game.cash >= 0.01 else "No cash to spend"
	if kind == "coin":
		var lt := lock_label(sym)
		var ltip := "Lock coins for %s to earn more" % Plain.hours(Data.STAKE_LOCK_H)
		if locked > 0.0 and left <= 0.0:
			ltip = "Free %s %s to sell or convert" % [InvestPage.qty_short(locked), sym]
		elif locked > 0.0:
			ltip = "Add free coins to the lock" if free > 0.0 else "Nothing free to lock"
		elif free <= 0.0:
			ltip = "Buy some first"
		if _dk_lock.text != lt:
			_dk_lock.text = lt
		_dk_lock.tooltip_text = ltip
		Plain.desk_enabled(_dk_lock, free > 0.0 or (locked > 0.0 and left <= 0.0))
		Plain.desk_enabled(_dk_conv, free > 0.0)
	_why.visible = false   # each button's tooltip says why it is off
	# Your position.
	_dk_pos.visible = total > 0.0
	var earn := free * Game.dividend_rate(sym) if kind == "share" else Game.stake_earn_per_hour(sym) + Game.mine_per_hour(sym) * p
	_own_qty.text = qty_sum([free, locked])
	_own_val.text = Game.money_short(worth)
	_own_earn.text = UI.per_h(earn, true) if earn > 0.0 else UI.per_h(0.0)
	var gain := worth - paid
	var pct := gain / paid * 100.0 if paid > 0.0 else 0.0
	_profit.text = "%s%s" % ["+" if gain >= 0 else "−", Game.money_short(absf(gain))]
	_profit_cap.text = "Profit (%s%.1f%%)" % ["+" if gain >= 0 else "−", absf(pct)] if paid > 0.0 and absf(pct) >= 0.05 else "Profit"
	_profit.add_theme_color_override("font_color", UI.change_color(gain))
	if paid <= 0.0 and worth > 0.0:
		_profit.text = "+" + Game.money_short(worth)
		_profit.add_theme_color_override("font_color", UI.UP)
	elif absf(pct) < 0.05:
		_profit.text = "No change"
		_profit.add_theme_color_override("font_color", UI.TEXT)
	(_dk_pos.get_meta("avg") as Label).text = price_text(avg) if paid > 0.0 else "Mined"
	if kind == "share":
		_div_pct.text = "%s a day" % pct_text(div_pct_day(sym))
		var hd := Game.share_held_days(sym)
		_dk_held.set_value(UI.dur(hd * 86400.0) if hd * 24.0 >= 1.0 else "Under 1h")
		_dk_hold.set_value(bonus_text(Game.hold_bonus(sym)))
		_dk_hold.tooltip_text = "Hold bonus: %s." % hold_rule()
		_dk_sect.set_value(bonus_text(Game.portfolio_bonus()))
		_dk_sect.tooltip_text = "Sector bonus: %s. It counts for all your shares." % sector_rule()
		# The rules are in the two bonus tooltips; the line only for the cap.
		var rt := InvestPage.div_cap_note() if InvestPage.div_capped() else ""
		if _dk_rules.text != rt:
			_dk_rules.text = rt
		_dk_rules.visible = rt != ""
	else:
		var mq := Game.mine_per_hour(sym)
		var mt := Game.money_short(mq).substr(Game.CUR.length()) if mq >= 1000.0 else InvestPage.qty_short(mq)
		_mine_rate.text = "%s %s/h" % [mt, sym] if Game.rig_count(sym) > 0 else "-"
	var news_n := int(Game.counters.get("news_total", 0))
	if news_n != _news_count:
		_news_count = news_n
		var items := Game.news_for(sym)
		_dk_news.visible = not items.is_empty()
		var rows: Array = []
		for i in range(mini(items.size(), 5)):
			var it: Dictionary = items[i]
			var pc := float(it.get("pct", 0.0))
			var mv := change_text(pc)
			if it.has("mine"):
				mv = "Mining ×%s" % str(snappedf(1.0 + pc / 100.0, 0.1))
			while _dk_heads.size() <= i:
				var hl := UI.label("", Kit.fs_body(), UI.TEXT)
				hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				hl.max_lines_visible = 2
				hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_dk_heads.append(hl)
			(_dk_heads[i] as Label).text = String(it.get("text", ""))
			rows.append({"id": str(i), "tip": String(it.get("text", "")),
				"cells": {"when": NewsPage.ago(float(it.get("t", 0.0))), "head": _dk_heads[i], "move": mv},
				"colors": {"move": UI.change_color(pc), "when": Plain.sub_col()}})
		_dk_news_t.set_rows(rows)
