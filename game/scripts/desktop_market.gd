class_name DeskMarket
extends InvestPage
## A computer's Shares or Crypto section (InvestPage.desk_section("shares") or
## ("crypto")): its own sidebar section, built only with Kit.desktop.
##
## Reading order, left to right and top to bottom:
##   the figures for what you own (one panel);
##   the market as a sortable table (sector filters on Shares, the 7-day line)
##   beside the chosen name's chart with its one main action, Buy;
##   under the chart what you own, then (Shares) the sector split or (Crypto)
##   your locks; the news. (Mining is the Crypto Miner app's since 1.7.)
## A click on a row picks it for the chart; a double click (or Details) opens
## its full page in the inspector; a right click trades. Narrow (the inspector
## open on a laptop): one column, the chart first.
##
## E1 (economy, 1.4) slots: _extra_stats() adds figures to the summary,
## _hold_note(sym) a line under the chart (hold bonuses, streaks). Both read
## Game functions only when the game has them (Game.has_method).

var kind := "share"          # "share" or "coin"
var _sel := ""               # the name the chart shows
var _sum_stats: Array = []   # the summary's DeskPanel.Stat figures
var _sum_p: DeskPanel
var _sum_row: HBoxContainer
var _extra_nodes: Array = []   # E1's extra figures, when there are any
var _split: BoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _mkt: DeskPanel
var _filter_box: MarginContainer
var _sec_tabs: Plain.DeskTabs
var _chart_p: DeskPanel
var _c_tile: AssetTile
var _c_name: Label
var _c_info: Label
var _c_price: Label
var _c_move: Label
var _c_range: Plain.DeskTabs
var _c_chart: PriceChart
var _c_figs: Array = []      # three Stat figures under the chart
var _c_note: Label
var _c_buy: Button
var _c_sell: Button
var _c_lock: Button
var _c_more: Button
var _scrub := false
var _mine_p: DeskPanel       # your shares / your coins
var _mine_tbl: DeskTable
var _split_p: DeskPanel      # Shares: what you own by sector
var _bars: SectorBars
var _stake_p: DeskPanel      # Crypto: your locks
var _stake_t: DeskTable
var _unlock_btns := {}       # sym -> Unlock button
var _stake_note: Label
var _mkt_w := -1.0
var _bot_p: DeskPanel        # Shares (1.8): the Bot Trader's panel; 1.9: a small link to Pip (the base page's _pip_link)
var _cols2 := -1
var _all_news: Button
var _mkt_cue: Button         # a hosted window in one column: the way down to the Market list

const RANGES := AssetDetail.RANGES      # 1.7: 1H, 1D, 1W and 1M
const RANGE_MIN := AssetDetail.RANGE_MIN
const SIDE_W := 420.0         # the chart column beside the market
const SIDE_WIDE := 460.0      # ...on a roomy page
const TWO_MIN := 1000.0       # content this wide gets two columns
const REINVEST_AT := 620.0    # the Market panel this wide: Reinvest dividends sits on its title line
const HOSTED_GUTTER := 16.0   # each side, in an app window


func _init(k := "share") -> void:
	super()
	kind = k
	title = "Shares" if k == "share" else "Crypto"


func _coins() -> bool:
	return kind == "coin"


func _list() -> Array:
	return Data.COINS if _coins() else Data.STOCKS


func _book() -> Dictionary:
	return Game.coins if _coins() else Game.shares


func _held(sym: String) -> float:
	return Game.holding(_book(), sym) + (Game.staked(sym) if _coins() else 0.0)


func _fit_column() -> void:
	if Kit.desktop:
		if hosted():
			# In the Stocks or Coin Wallet window (1.7): its own width, a
			# 16 gutter each side, whatever the frame is.
			_margin.add_theme_constant_override("margin_left", int(HOSTED_GUTTER))
			_margin.add_theme_constant_override("margin_right", int(HOSTED_GUTTER))
			_margin.add_theme_constant_override("margin_bottom", 24)
			if header != null:
				header.offset_left = HOSTED_GUTTER
				header.offset_right = -HOSTED_GUTTER
		else:
			Plain.desk_fit(self)
		_arrange()
		return
	super()


func _content_w() -> float:
	## The content's width: a section's from the frame (Plain.desk_width),
	## a hosted page's from its own window.
	if hosted():
		return maxf(0.0, size.x - HOSTED_GUTTER * 2.0 - 12.0)   # 12: the scroll bar's room
	return Plain.desk_width()


func _build_desk() -> void:
	_seg = Plain.DeskTabs.new(["x"])   # the base page's refresh() needs a tab bar; never shown
	_seg.visible = false
	add_child(_seg)   # 1.11.2: in the tree (hidden), so it is never counted as an orphan
	_sector = String(Game.ui.get("sector", ""))
	if _sector != "" and not Data.SECTORS.has(_sector):
		_sector = ""
	_all_news = DeskUI.button("All news", "plain", "Every headline that moved a price")
	_all_news.pressed.connect(func(): push_page.emit(NewsPage.new(2 if _coins() else 1)))
	header_right.add_child(_all_news)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			_dk_frozen.clear())
	# ---- the figures ----
	_sum_p = DeskPanel.new("")
	body.add_child(_sum_p)
	_sum_row = Plain.desk_row(24)
	_sum_p.body.add_child(_sum_row)
	var sb := VBoxContainer.new()
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sum_row.add_child(sb)
	_sum_stats = Plain.desk_stats(sb, [["", "", true], ["", ""], ["", ""], ["", ""], ["", ""]], 5)
	_dk_stats = _sum_stats
	if not _coins():
		_dk_reinvest = Plain.desk_row(10)
		_dk_reinvest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_sum_p.body.add_child(_dk_reinvest)   # (_arrange: on the Market's own line when it has room)
		var rl := UI.label("Reinvest dividends", Kit.fs_secondary(), UI.TEXT)
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_dk_reinvest.add_child(DeskUI.tip(rl, "Each payout buys more of the same share"))
		_reinvest_sw = Switch.new(Game.div_reinvest)
		_reinvest_sw.name = "ReinvestSwitch"
		_reinvest_sw.custom_minimum_size = Vector2(56, 32)
		_reinvest_sw.flat = false
		_reinvest_sw.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 16))
		_reinvest_sw.set_meta("own_hover", true)
		_reinvest_sw.toggled_on.connect(func(on: bool):
			Game.div_reinvest = on
			Game.save_game()
			Kit.toast("Dividends now buy more shares" if on else "Dividends now pay cash"))
		_dk_reinvest.add_child(_reinvest_sw)
	_dk_hint = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sum_p.body.add_child(_dk_hint)
	_hint = _dk_hint
	# ---- two columns ----
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 16)
	body.add_child(_split)
	_left = Plain.desk_col(16)
	_split.add_child(_left)
	_right = Plain.desk_col(16)
	_right.size_flags_horizontal = Control.SIZE_FILL
	_split.add_child(_right)
	_build_market()
	_build_chart()
	_build_mine()
	if _coins():
		_build_stakes()
	else:
		_split_p = DeskPanel.new("By sector")
		_bars = SectorBars.new()
		_split_p.body.add_child(_bars)
		_split_p.header_right.add_child(DeskUI.tip(DeskUI.caption("of your shares"), "What your shares are worth, sector by sector"))
		_bot_p = DeskPanel.new("Trading bot")
		_pip_link = BotPage.PipLink.new()
		_bot_p.body.add_child(_pip_link)
	_build_news()
	_pick_default()
	Kit.layout_changed.connect(func(_l: bool): _arrange())


func _build_market() -> void:
	_mkt = DeskPanel.new("Market", true)
	_sector_pill = Kit.drop_pill("")
	_sector_pill.tooltip_text = "Show one sector"
	_sector_pill.pressed.connect(func():
		var opts: Array = [["", "All sectors"]]
		for sec in Data.SECTORS:
			opts.append([sec, sec])
		Kit.pick("Sector", opts, _sector, func(v): _set_sector(String(v))))
	_mkt.header_right.add_child(_sector_pill)
	_paint_chips()
	_sector_pill.visible = false
	if not _coins():
		# The sector filters as tabs over the table when there is room.
		_filter_box = MarginContainer.new()
		_filter_box.add_theme_constant_override("margin_left", 16)
		_filter_box.add_theme_constant_override("margin_right", 16)
		_filter_box.add_theme_constant_override("margin_bottom", 4)
		var labels: Array = ["All"]
		labels.append_array(Data.SECTORS)
		_sec_tabs = Plain.DeskTabs.new(labels, true)
		_sec_tabs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_sec_tabs.select(maxi(0, Data.SECTORS.find(_sector) + 1))
		_sec_tabs.changed.connect(func(i: int): _set_sector("" if i == 0 else String(Data.SECTORS[i - 1])))
		_filter_box.add_child(_sec_tabs)
		_mkt.body.add_child(_filter_box)
	_left.add_child(_mkt)


func _set_sector(s: String) -> void:
	_sector = s
	Game.ui["sector"] = s
	_dk_frozen.clear()
	_paint_chips()
	if _sec_tabs != null:
		_sec_tabs.select(maxi(0, Data.SECTORS.find(s) + 1))
	refresh()


func _market_cols(w: float) -> Array:
	## The market's columns for its width: the name, the 7-day line, price,
	## the day's move, what it pays (or its risk), and what yours are worth.
	var c: Array = []
	var lst := _list()
	c.append({"key": "name", "title": "Coin" if _coins() else "Company", "min": _dk_name_w(lst) - 8.0, "ratio": 2.0, "semibold": true, "width": _dk_name_w(lst) if w >= 760.0 else 0})   # names are never cut
	if w >= 900.0:
		c.append({"key": "tick", "title": "Ticker", "width": 70})
	if not _coins() and w >= 1000.0 and _sector == "":
		c.append({"key": "sector", "title": "Sector", "width": 96})
	if w >= 600.0:
		c.append({"key": "spark", "title": "7 days", "min": 70, "align": "right", "tip": "The price over the last 7 days. Click to sort by the week's move."})
	c.append({"key": "price", "title": "Price", "width": 110 if _coins() else 102, "align": "right"})
	c.append({"key": "ch", "title": "1D", "width": ch_col_w(), "align": "right", "tip": "How far the price moved in the last day"})
	if w >= 520.0:
		if _coins():
			c.append({"key": "risk", "title": "Risk", "width": _text_w("Medium 99%", 80.0), "align": "right", "tip": "How much the price typically moves in a day"})
		else:
			c.append({"key": "pays", "title": "Pays/day", "width": 92, "align": "right", "tip": "Dividends a day as a share of today's price, paid every hour"})
	if w >= 1120.0:
		c.append({"key": "held", "title": "Holding", "width": 96, "align": "right"})
	c.append({"key": "val", "title": "Value", "width": 96, "align": "right", "tip": "What yours are worth now"})
	# Drop the extras until the table fits its room (it never pushes the page wider).
	for k in ["held", "tick", "sector", "pays", "risk", "spark", "val"]:
		if cols_min(c) <= w:
			break
		c = c.filter(func(x): return String(x["key"]) != k)
	if cols_min(c) > w:   # beside the inspector on a small window: a tighter price
		for x in c:
			if String(x["key"]) == "price":
				x["width"] = _text_w("£99,999" if _coins() else "£9,999.99", 60.0)
	return c


static func ch_col_w() -> float:
	## The 1D column: room for the widest move it can show ("▲ +999.99%"),
	## in the table's own type, so a big day never ends in "...".
	return maxf(_text_w(AssetDetail.change_text(999.99), 78.0), _text_w(AssetDetail.change_text(-999.99), 78.0))


static func _text_w(t: String, least: float) -> float:
	## A fixed column just wide enough for `t` in the table's cell type.
	return maxf(least, ceilf(UI.REG.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_body()).x) + 4.0)


static func cols_min(cols: Array, lead := true) -> float:
	## The narrowest a DeskTable with these columns can be: its cells, the 12
	## between them, its 16 padding each side and the 24 logo with its gap.
	var w := 32.0 + (36.0 if lead else 0.0) - 6.0   # (n - 1 gaps, and a little for rounding)
	for c in cols:
		var cw := float(c.get("width", 0))
		w += (cw if cw > 0.0 else float(c.get("min", 80))) + 12.0
	return w


func _make_table(w: float) -> void:
	## (Re)makes the market table when its width class changes; keeps the
	## sort and the chosen row.
	var cols := _market_cols(w)
	var sig := ""
	for c in cols:
		sig += String(c["key"]) + (":%d" % int(c["width"]) if String(c["key"]) == "price" else "") + ","   # (a tighter price is a new table too)
	if _dk_table != null and String(_dk_table.get_meta("sig", "")) == sig:
		return
	var key := "val"
	var asc := false
	if _dk_table != null:
		key = _dk_table.sort_key
		asc = _dk_table.sort_asc
		_dk_table.get_parent().remove_child(_dk_table)
		_dk_table.queue_free()
	var has := false
	for c in cols:
		has = has or String(c["key"]) == key
	if not has:
		key = "val"
		asc = false
	# Spark lines only when the column is there (the base page asks _dk_level).
	_dk_level = 3 if sig.contains("spark") else 0
	_dk_table = PinTable.new(cols, key, asc)
	_dk_table.set_meta("sig", sig)
	_dk_table.name = "MarketTable"
	_dk_table.selected = _sel if _sel != "" else null
	_dk_table.row_clicked.connect(_pick)
	_dk_table.row_double_clicked.connect(func(id): _details(String(id)))
	_dk_table.row_context.connect(_dk_context)
	_dk_table.sort_changed.connect(func(_k: String, _a: bool):
		_dk_frozen.clear()
		refresh())
	_dk_table.set_empty_text("No shares in this sector")
	_mkt.body.add_child(_dk_table)


func _build_chart() -> void:
	## The chosen name: logo, name, price and move, the trades, the range, the
	## chart and three figures. Buy is the page's one main action.
	_chart_p = DeskPanel.new("Chart")
	_chart_p.name = "ChartPanel"
	var head := Plain.desk_row(12)
	_chart_p.body.add_child(head)
	_c_tile = AssetTile.new("", 40.0)
	_c_tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_c_tile)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	var nr := Plain.desk_row(8)
	hv.add_child(nr)
	_c_name = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_c_name.clip_text = true
	_c_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_c_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nr.add_child(_c_name)
	_c_info = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_c_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nr.add_child(_c_info)
	var pr := Plain.desk_row(10)
	hv.add_child(pr)
	_c_price = UI.display("", Kit.fs_figure())
	pr.add_child(_c_price)
	_c_move = UI.label("", Kit.fs_secondary())
	_c_move.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pr.add_child(_c_move)
	# The trades right under the price: in sight in every window, however tall the chart is.
	var bh := Plain.desk_row(8)
	_chart_p.body.add_child(bh)
	_c_buy = DeskUI.button("Buy", "primary", "Buy with your cash")
	_c_buy.name = "BuyButton"
	_c_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_buy.pressed.connect(func():
		if Game.cash < 0.01:
			Motion.shake(_c_buy)
			Kit.toast("No cash to spend")
			return
		TradeSheet.open(kind, _sel, "buy"))
	bh.add_child(_c_buy)
	_c_sell = DeskUI.button("Sell", "secondary")
	_c_sell.custom_minimum_size.y = Kit.primary_h()
	_c_sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_sell.pressed.connect(func():
		if _c_sell.get_meta("blocked", false):
			Kit.toast(_c_sell.tooltip_text)
			return
		TradeSheet.open(kind, _sel, "sell"))
	bh.add_child(_c_sell)
	if _coins():
		_c_lock = DeskUI.button("Lock to earn", "secondary")
		_c_lock.custom_minimum_size.y = Kit.primary_h()
		_c_lock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_c_lock.pressed.connect(_on_lock)
		bh.add_child(_c_lock)
	_c_range = Plain.DeskTabs.new(RANGES, true)
	_c_range.tooltip_text = "Last hour, day, week or month"
	_c_range.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_c_range.select(clampi(int(Game.ui.get("range", 1)), 0, RANGES.size() - 1))
	_c_range.changed.connect(func(i: int):
		Game.ui["range"] = i
		_c_chart.set_range(RANGES[i])
		refresh())
	_c_chart = PriceChart.new("", RANGES[_c_range.index], true)
	_c_chart.show_range = true
	_c_chart.set_candles(bool(Game.ui.get("chart_candles", false)))
	# 1.7: the four ranges and the line or candles switch on a line of their
	# own above the chart (four ranges beside the price were too wide at 1366).
	var rr := Plain.desk_row(8)
	_chart_p.body.add_child(rr)
	rr.add_child(_c_range)
	var rgap := Control.new()
	rgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr.add_child(rgap)
	# 1.7: line or candles, beside the ranges (remembered for every chart).
	var kb := DeskUI.button("Line" if _c_chart.candles else "Candles", "plain", "Show the price as candles or a line")
	kb.name = "CandleSwitch"
	kb.custom_minimum_size.y = 32
	kb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kb.pressed.connect(func():
		var on := not _c_chart.candles
		Game.ui["chart_candles"] = on
		_c_chart.set_candles(on)
		kb.text = "Line" if on else "Candles")
	rr.add_child(kb)
	_c_chart.custom_minimum_size = Vector2(0, 200)
	_c_chart.scrub.connect(_on_chart_scrub)
	_chart_p.body.add_child(_c_chart)
	var figs := Plain.desk_row(16)
	_chart_p.body.add_child(figs)
	for i in 3:
		var s := DeskPanel.Stat.new("", "", false, Kit.fs_body())
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		figs.add_child(s)
		_c_figs.append(s)
	_c_note = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_c_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chart_p.body.add_child(_c_note)
	_c_more = DeskUI.button("Details", "plain", "Its full page, with its news, beside this one")
	_c_more.custom_minimum_size.y = 32
	_c_more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_c_more.pressed.connect(func(): _details(_sel))
	_chart_p.header_right.add_child(_c_more)
	_right.add_child(_chart_p)


func _build_mine() -> void:
	_mine_p = DeskPanel.new("Your coins" if _coins() else "Your shares", true)
	var mc: Array = [{"key": "name", "title": "Name", "min": 104, "semibold": true}]
	if _coins():
		mc.append({"key": "lock", "title": "Locked", "width": 70, "align": "right", "tip": "Coins locked to earn more (the rest are free to sell)"})
	else:
		mc.append({"key": "held_d", "title": "Held", "width": 64, "align": "right", "tip": "How long you have kept it, and its hold bonus"})
		mc.append({"key": "earn", "title": "Pays/h", "width": 70, "align": "right", "tip": "What these shares pay you an hour, bonuses included"})
	mc.append({"key": "val", "title": "Value", "width": 78, "align": "right"})
	mc.append({"key": "pl", "title": "Profit", "width": 88, "align": "right", "tip": "What it is worth now, less what you paid"})
	_mine_tbl = DeskTable.new(mc, "val", false)
	_mine_tbl.name = "MineTable"
	_mine_tbl.set_empty_text("No coins yet" if _coins() else "No shares yet")
	_mine_tbl.row_clicked.connect(_pick)
	_mine_tbl.row_double_clicked.connect(func(id): _details(String(id)))
	_mine_tbl.row_context.connect(_dk_context)
	_mine_tbl.sort_changed.connect(func(_k: String, _a: bool):
		_dk_frozen.clear()
		refresh())
	_mine_p.body.add_child(_mine_tbl)
	_dk_mine_t = _mine_tbl


func _build_stakes() -> void:
	## Your locks: how much, the rate, what it earns, and when it opens.
	_stake_p = DeskPanel.new("Locked to earn", true)
	_stake_t = DeskTable.new([
		{"key": "name", "title": "Coin", "min": 84, "semibold": true, "sortable": false},
		{"key": "amt", "title": "Locked", "width": 78, "align": "right", "sortable": false, "tip": "What the locked coins are worth now"},
		{"key": "rate", "title": "A day", "width": 60, "align": "right", "sortable": false, "tip": "What the lock pays a day, after the limit on all locks together"},
		{"key": "earn", "title": "Earns", "width": 78, "align": "right", "sortable": false},
		{"key": "open", "title": "Opens", "width": 88, "align": "right", "sortable": false},
	])
	_stake_t.selectable = false
	_stake_t.row_clicked.connect(_pick)
	_stake_t.set_empty_text("Nothing locked yet")
	_stake_p.body.add_child(_stake_t)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	_stake_note = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_stake_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.add_child(_stake_note)
	_stake_p.body.add_child(m)


func _build_news() -> void:
	_dk_news = DeskPanel.new("News", true)
	_dk_news_t = DeskTable.new([
		{"key": "head", "title": "Headline", "sortable": false},
		{"key": "move", "title": "Move", "width": 106, "align": "right", "sortable": false},
	])
	_dk_news_t.selectable = false
	_dk_news_t.set_header_visible(false)
	_dk_news_t.row_clicked.connect(func(id):
		var s := String(id).get_slice("|", 0)
		var named := not Game._stock(s).is_empty() or not Game._coin(s).is_empty()
		if named:
			_pick(s))
	_dk_news.body.add_child(_dk_news_t)


func _pick_default() -> void:
	## The chart starts on your biggest holding, else the first in the market.
	var best := ""
	var bv := 0.0
	for it in _list():
		var s := String(it[0])
		var v := _held(s) * Game.price(s)
		if v > bv:
			bv = v
			best = s
	_set_sel(best if best != "" else String(_list()[0][0]))


func _set_sel(sym: String) -> void:
	if sym == "" or sym == _sel:
		return
	_sel = sym
	_c_tile.sym = sym
	_c_tile.col = UI.asset_color(sym)
	_c_tile.queue_redraw()
	_c_chart.sym = sym
	_c_chart.set_range(RANGES[_c_range.index])
	if _dk_table != null:
		_dk_table.select(sym)


func _pick(id) -> void:
	## A click on a row: the chart shows it (the inspector stays as it was).
	if id == null:
		return
	var s := String(id)
	if Game._stock(s).is_empty() and Game._coin(s).is_empty():
		return
	Kit.tick()
	if Kit.pane_open:
		_details(s)   # the chart steps aside while a page is open: that page follows the pick
		return
	_set_sel(s)
	refresh()


func _details(sym: String) -> void:
	if sym == "":
		return
	_set_sel(sym)
	Kit.tick()
	push_page.emit(AssetDetail.new(kind, sym))


func _dk_open_row(id) -> void:
	## The base page's "Open" (right-click menu): the full page in the inspector.
	if id != null:
		_details(String(id))


func _on_lock() -> void:
	var free := Game.holding(Game.coins, _sel)
	var locked := Game.staked(_sel)
	if locked > 0.0 and Game.stake_left(_sel) <= 0.0:
		if Game.unstake(_sel):
			Kit.toast("Unlocked " + InvestPage.qty_short(locked) + " " + _sel, true)
			Game.flush_changes()
		return
	if free <= 0.0:
		Motion.shake(_c_lock)
		Kit.toast(_c_lock.tooltip_text)
		return
	TradeSheet.open("coin", _sel, "lock")


func _on_chart_scrub(p: float, i: int, n: int) -> void:
	_scrub = p >= 0.0
	if _scrub:
		_c_price.text = AssetDetail.price_text(p)
		_c_price.add_theme_font_override("font", UI.caps_font(_c_price.text))
		var steps := n - 1 - i
		_c_move.text = "now" if steps == 0 else "%s ago" % UI.dur(float(steps * int(PriceChart.STEP_MIN.get(RANGES[_c_range.index], 1)) * 60))
		_c_move.add_theme_color_override("font_color", Plain.sub_col())
	else:
		refresh()


# ---- layout -------------------------------------------------------------------

func _arrange() -> void:
	## Two columns from TWO_MIN of content: the market on the
	## left, the chart and what you own on the right. Else one column, the
	## chart first, so the main action is near the top.
	if _split == null:
		return
	if hosted() and _all_news.get_parent() == header_right:
		_dress_hosted()
	var cw := _content_w()
	var two := cw >= TWO_MIN
	var sw := SIDE_WIDE if cw >= 1360.0 else SIDE_W
	# With a name's page open in the inspector, its chart is there: this one steps aside.
	_chart_p.visible = not Kit.pane_open
	if _stake_t != null:
		_stake_t.set_column_visible("amt", not two or sw >= SIDE_WIDE)
		_stake_t.set_column_visible("rate", two or cw >= 480.0)   # beside the inspector on a small window: in the tooltip
	if _coins() and _mine_tbl != null:
		_mine_tbl.set_column_visible("lock", two or cw >= 460.0)   # the same: in the tooltip and "Locked" below
	if not _coins() and _mine_tbl != null:
		_mine_tbl.set_column_visible("held_d", not two and cw >= 460.0)   # beside the market: in the tooltip and under the chart
		# A narrow side panel keeps the full company name (the chart shows what it pays).
		_mine_tbl.set_column_visible("earn", sw >= SIDE_WIDE if two else cw >= 460.0)
	_right.custom_minimum_size.x = sw if two else 0.0
	_right.size_flags_horizontal = Control.SIZE_FILL if two else Control.SIZE_EXPAND_FILL
	_fit_sum()
	if _dk_reinvest != null:
		# The switch on the Market's title line when it fits there, else under the figures.
		var mkt_w := (cw - sw - 16.0) if two else cw
		var to: Control = _mkt.header_right if mkt_w >= REINVEST_AT else _sum_p.body
		if _dk_reinvest.get_parent() != to:
			_dk_reinvest.get_parent().remove_child(_dk_reinvest)
			to.add_child(_dk_reinvest)
			to.move_child(_dk_reinvest, 1 if to == _sum_p.body else 0)
	if int(two) != _cols2:
		_cols2 = int(two)
		_split.vertical = not two
		var left: Array = [_mkt]
		var right: Array = [_chart_p, _mine_p]
		if _coins():
			right.append(_stake_p)
		else:
			right.append(_bot_p)
			right.append(_split_p)
		right.append(_dk_news)
		if not two:
			# One column: chart, market, yours, the rest.
			right.insert(1, _mkt)
			left = []
		for n in left:
			_place_in(n, _left)
		for n in right:
			_place_in(n, _right)
		_left.visible = not left.is_empty()
	# A narrow app window shows the chart first and the Market list far below:
	# say so, and one click goes there.
	if hosted() and not two:
		if _mkt_cue == null:
			_mkt_cue = DeskUI.button("Market below", "plain", "Go to the list of names to pick from")
			_mkt_cue.name = "MarketCue"
			_mkt_cue.pressed.connect(func():
				if scroll != null and is_instance_valid(_mkt):
					scroll.ensure_control_visible(_mkt)
					scroll.scroll_vertical = int(_mkt.global_position.y - scroll.global_position.y + scroll.scroll_vertical - 8.0))
			# On the chart's own title line, before Details: no row of its own.
			_mkt_cue.custom_minimum_size.y = 32
			_mkt_cue.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_chart_p.header_right.add_child(_mkt_cue)
			_chart_p.header_right.move_child(_mkt_cue, 0)
	if _mkt_cue != null:
		_mkt_cue.visible = hosted() and not two and not Kit.pane_open   # a name's page is open: the chart is away, the list is next
	var mw := (cw - sw - 16.0) if two else cw
	if absf(mw - _mkt_w) >= 1.0:
		_mkt_w = mw
		_make_table(mw)
		if _sec_tabs != null:
			# The sector tabs when they fit across the panel, else a drop-down.
			var fits := _sec_tabs.get_combined_minimum_size().x + 32.0 <= mw
			_filter_box.visible = fits
			_sector_pill.visible = not fits
		refresh()


func _fit_sum() -> void:
	## The figures on one line: a column for each one shown, so none is left
	## alone on a second row. (A narrow page: three a row.)
	var g := _sum_stats[0].get_parent() as GridContainer
	var n := 0
	for st in g.get_children():
		n += 1 if (st as Control).visible else 0
	var cols := maxi(1, n) if _content_w() >= 760.0 else 3
	if g.columns != cols:
		g.columns = cols


func _dress_hosted() -> void:
	## In an app window the title bar is the title, and the window is the
	## frame: no strip that held only "All news" (it sits in the Market's
	## header) and no second border round every panel.
	header_right.remove_child(_all_news)
	_mkt.header_right.add_child(_all_news)
	header.visible = false
	if scroll != null:
		scroll.offset_top = 0.0
	for p in [_sum_p, _mkt, _chart_p, _mine_p, _split_p, _bot_p, _stake_p, _dk_news]:
		if p is DeskPanel:
			(p as DeskPanel).add_theme_stylebox_override("panel", UI.box(UI.PANEL, Kit.radius()))


func _place_in(n: Control, to: VBoxContainer) -> void:
	if n == null:
		return
	if n.get_parent() != to:
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		to.add_child(n)
	to.move_child(n, -1)


# ---- refresh ------------------------------------------------------------------

func refresh() -> void:
	if not Kit.desktop or _dk_table == null:
		return
	var book := _book()
	var v := Game.book_value(book)
	var cost := Game.book_cost(book)
	var today := _today(book, _coins())
	if _coins():
		_refresh_coin_sum(v, cost, today)
	else:
		_refresh_share_sum(v, cost, today)
	_refresh_extra()
	_refresh_market()
	_refresh_chart()
	_refresh_mine()
	if _coins():
		_refresh_stakes()
	else:
		_refresh_split()
		if _pip_link != null:
			_pip_link.refresh()
	_dk_refresh_news(_coins())


func _refresh_share_sum(v: float, cost: float, today: float) -> void:
	var dph := Game.dividends_per_hour()
	var paid_out := float(Game.counters.get("dividends_earned", 0.0))
	_dk_stat(0, "My shares", Game.money(v), "What all your shares are worth at today's prices")
	_dk_stat(1, "Today", _dk_move(v, today), "How your shares moved in the last day: %s%s" % ["+" if today >= 0.0 else "−", Plain.money(absf(today))], UI.change_color(today) if v > 0.0 else Plain.sub_col())
	_dk_stat(2, "Profit", _dk_gain(v, cost), "Worth %s, paid %s. Prices only: dividends are counted apart." % [Plain.money(v), Plain.money(cost)], UI.change_color(v - cost) if v > 0.0 and gain_moved(v, cost) else UI.TEXT)
	# What they have paid and the hold bonus are in the tooltip: one line of figures.
	var tip := "Paid on the hour. Next in %s." % UI.dur(Game.next_dividend_in())
	if paid_out >= 0.01:
		tip += "\nPaid so far: %s" % Plain.money(paid_out)
	var best := 0.0
	for sym in Game.shares.keys():
		best = maxf(best, Game.hold_bonus(sym))
	if AssetDetail.bonus_text(best) != AssetDetail.bonus_text(0.0):
		tip += "\nBest hold bonus: %s. %s (full after %s)." % [AssetDetail.bonus_text(best), AssetDetail.hold_rule(), UI.dur(Data.SHARE_HOLD_DAYS * 86400.0)]
	_dk_stat(3, "Dividends", UI.per_h(dph), tip + (("\n" + div_cap_note()) if div_capped() else ""))
	(_dk_stats[4] as Control).visible = false
	_dk_reinvest.visible = dph > 0.0
	# The bonus rules sit in the Sector bonus and Dividends tooltips;
	# the line shows only the dividend cap, or a start hint with no shares.
	var cap := div_cap_note()
	_dk_hint.text = cap if cap != "" else ("Shares pay every hour. Pick one, then Buy." if Game.shares.is_empty() else "")
	_dk_hint.visible = _dk_hint.text != ""


func _refresh_coin_sum(v: float, cost: float, today: float) -> void:
	var sph := Game.staking_per_hour()
	var mph := Game.mining_value_per_hour()
	_dk_stat(0, "My crypto", Game.money(v), "Free and locked coins at today's prices")
	_dk_stat(1, "Today", _dk_move(v, today), "How your coins moved in the last day: %s%s" % ["+" if today >= 0.0 else "−", Plain.money(absf(today))], UI.change_color(today) if v > 0.0 else Plain.sub_col())
	_dk_stat(2, "Profit", _dk_gain(v, cost), "Worth %s, paid %s. Mined coins cost nothing." % [Plain.money(v), Plain.money(cost)], UI.change_color(v - cost) if v > 0.0 and gain_moved(v, cost) else UI.TEXT)
	_dk_stat(3, "Earns", UI.per_h(sph + mph), "Locks %s, mining %s" % [UI.per_h(sph), UI.per_h(mph)])
	_dk_stat(4, "Mood", mood_line(), Game.mood_blurb(), mood_color(Game.coin_mood()))   # 1.7: the crypto mood
	_dk_hint.text = "Prices swing. Lock coins to earn." if Game.coins.is_empty() else alert_line()   # 1.7: a crossed price alert, for a while
	_dk_hint.visible = _dk_hint.text != ""


func _extra_stats() -> Array:
	## E1 slot: more figures for the summary, [[caption, value, tip], ...],
	## from Game functions the economy pass adds (hold bonus, portfolio bonus,
	## sector streak, mining or staking totals). Empty until they exist.
	var out: Array = []
	if not _coins() and not Game.shares.is_empty():
		var secs: Array = Game.share_sectors_held()
		var pb := Game.portfolio_bonus()
		var tip := "Sector bonus: %s. A sector counts once it is %d%% of your shares." % [AssetDetail.sector_rule(), int(round(Data.SHARE_SECTOR_MIN * 100.0))]
		tip += ("\nYou hold: " + ", ".join(secs)) if not secs.is_empty() else ""
		var zero := AssetDetail.bonus_text(0.0)   # a bonus shows once it reads as more than nothing
		if AssetDetail.bonus_text(pb) != zero:
			out.append(["Sector bonus", "%s · %d sector%s" % [AssetDetail.bonus_text(pb), secs.size(), "" if secs.size() == 1 else "s"], tip])
	elif _coins():
		var room := Game.stake_room_left()
		out.append([AssetDetail.LOCK_LEFT, UI.per_h(room) if room > 0.0 else "None left", AssetDetail.lock_left_tip()])
	return out


func _refresh_extra() -> void:
	## E1's figures join the summary's own grid, so they line up with the rest.
	var ex := _extra_stats()
	var grid: Control = _sum_stats[0].get_parent()
	while _extra_nodes.size() < ex.size():
		var st := DeskPanel.Stat.new("", "")
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(st)
		_extra_nodes.append(st)
	for i in _extra_nodes.size():
		var st: DeskPanel.Stat = _extra_nodes[i]
		st.visible = i < ex.size()
		if i < ex.size():
			st.cap.text = String(ex[i][0])
			st.set_value(String(ex[i][1]))
			st.tooltip_text = String(ex[i][2])
	_fit_sum()


func _held_text(sym: String) -> String:
	## What you hold of one name, counted the same way as its free and locked
	## parts are shown (AssetDetail.qty_sum).
	if _coins():
		return AssetDetail.qty_sum([Game.holding(Game.coins, sym), Game.staked(sym)])
	return qty_short(_held(sym))


func _refresh_market() -> void:
	var rows: Array = []
	for it in _list():
		var sym: String = it[0]
		if not _coins() and _sector != "" and String(it[4]) != _sector:
			continue
		var held := _held(sym)
		var p := Game.price(sym)
		var ch := Game.change_pct(sym, 1440)
		var val := held * p
		var cells := {"name": it[1], "tick": sym, "spark": _dk_spark(sym), "price": AssetDetail.price_text(p), "ch": AssetDetail.change_text(ch),
			"held": _held_text(sym) if held > 0.0 else "", "val": Plain.money(val) if held > 0.0 else ""}
		var sort := {"name": String(it[1]), "tick": sym, "spark": PriceChart.Spark.week_change(sym) if _dk_level >= 3 else 0.0, "price": p, "ch": ch, "held": held, "val": val}
		var tip := ""
		if _coins():
			cells["risk"] = risk_swing(sym)
			sort["risk"] = ["Low", "Medium", "High"].find(risk_name("coin", sym))
			tip = "%s (%s), %s risk: typically moves about %d%% a day; news can move it more" % [it[1], sym, risk_name("coin", sym), int(round(Game.coin_day_swing(sym)))]
		else:
			var pays := AssetDetail.div_pct_day(sym)
			cells["pays"] = AssetDetail.pct_text(pays)
			cells["sector"] = String(it[4])
			sort["pays"] = pays
			sort["sector"] = String(it[4])
			tip = "%s (%s), %s, %s risk\nPays %s a share an hour: %s a day at today's price" % [it[1], sym, it[4], risk_name("share", sym), AssetDetail.price_text(Game.dividend_rate(sym)), AssetDetail.pct_text(pays)]
		if held > 0.0:
			tip += "\nYou hold %s, worth %s" % [_held_text(sym), Plain.money(val)]
		tip += "\nClick to see its chart, double click for its page"
		rows.append({"id": sym, "lead": _dk_lead("m", sym), "tip": tip, "pin": held > 0.0, "cells": cells,
			"sort": _dk_sort(sym, sort), "colors": {"ch": UI.change_color(ch), "sector": Plain.sub_col()}})
	_dk_table.set_rows(rows)
	if _dk_table.selected != _sel and _dk_table.row_button(_sel) != null:
		_dk_table.select(_sel)


func _refresh_chart() -> void:
	var sym := _sel
	var a: Array = Game._coin(sym) if _coins() else Game._stock(sym)
	if a.is_empty():
		return
	_c_name.text = String(a[1])
	_c_info.text = sym   # the sector is in the filter tabs and the tooltip: "Brightwave Media" was cut off at 1366 and 1440
	_c_name.tooltip_text = ("%s, %s risk: typically moves about %d%% a day; news can move it more" % [a[1], risk_name(kind, sym), int(round(Game.coin_day_swing(sym)))]) if _coins() else "%s, %s, %s risk" % [a[1], a[4], risk_name(kind, sym)]
	if not _scrub:
		_c_price.text = AssetDetail.price_text(Game.price(sym))
		_c_price.add_theme_font_override("font", UI.caps_font(_c_price.text))
		var mv := Game.change_pct(sym, RANGE_MIN[_c_range.index])
		_c_move.text = "%s · %s" % [AssetDetail.change_text(mv), RANGES[_c_range.index]]
		_c_move.add_theme_color_override("font_color", UI.change_color(mv))
		_c_chart.queue_redraw()
	var book := _book()
	var free := Game.holding(book, sym)
	var locked := Game.staked(sym) if _coins() else 0.0
	var total := free + locked
	var p := Game.price(sym)
	var paid: float = float(book[sym]["cost"]) if book.has(sym) else 0.0
	_c_chart.avg_price = Game.avg_price(book, sym) if total > 0.0 and paid > 0.0 else 0.0
	_fig(0, "You own", (Plain.money(total * p)) if total > 0.0 else "-", ("%s, %s" % [AssetDetail.qty_sum([free, locked]), "paid " + Plain.money(paid) if paid > 0.0 else "mined"]) if total > 0.0 else "None yet")
	var gain := total * p - paid
	var pt := "-" if total <= 0.0 else ("Mined" if paid <= 0.0 else _dk_gain(total * p, paid))
	_fig(1, "Profit", pt, "Worth now, less what you paid", UI.change_color(gain) if paid > 0.0 and gain_moved(total * p, paid) else UI.TEXT)
	if _coins():
		var la := AssetDetail.lock_after(sym, 0.0 if locked > 0.0 else free)
		_fig(2, "Lock pays", "%s a day" % AssetDetail.pct_text(float(la["day"])), AssetDetail.lock_earn_text(la) + (("\n" + AssetDetail.lock_limit_text()) if bool(la["capped"]) else ""))
	else:
		_fig(2, "Pays", "%s a day" % AssetDetail.pct_text(AssetDetail.div_pct_day(sym)), "%s a share an hour, at today's price.\nHold bonus: %s.\nSector bonus: %s." % [AssetDetail.price_text(Game.dividend_rate(sym)), AssetDetail.hold_rule(), AssetDetail.sector_rule()])
	var note := _hold_note(sym)
	_c_note.text = note
	_c_note.visible = note != ""
	# The trades.
	Plain.desk_enabled(_c_buy, Game.cash >= 0.01, true)
	var bt := "Buy " + sym
	if _c_buy.text != bt:
		_c_buy.text = bt
	_c_buy.tooltip_text = "Buy with your cash" if Game.cash >= 0.01 else "No cash to spend"
	Plain.desk_enabled(_c_sell, free > 0.0)
	var left := Game.stake_left(sym) if _coins() else 0.0
	var stip := "Sell for cash, less the %s%% fee" % str(snappedf(Data.SELL_SPREAD * 100.0, 0.1))
	if free <= 0.0:
		stip = "Nothing to sell yet"
		if locked > 0.0:
			stip = ("All locked: opens in " + UI.dur(left)) if left > 0.0 else "Unlock them first"
	_c_sell.tooltip_text = stip
	if _coins():
		var lt := AssetDetail.lock_label(sym)
		var ltip := "Lock coins for %s to earn more of them" % Plain.hours(Data.STAKE_LOCK_H)
		if locked > 0.0 and left <= 0.0:
			ltip = "Free %s %s to sell or convert" % [qty_short(locked), sym]
		elif locked > 0.0:
			ltip = "Add free coins to the lock (starts its %s again)" % Plain.hours(Data.STAKE_LOCK_H) if free > 0.0 else "Nothing free to lock"
		elif free <= 0.0:
			ltip = "Buy some first"
		if _c_lock.text != lt:
			_c_lock.text = lt
		_c_lock.tooltip_text = ltip
		Plain.desk_enabled(_c_lock, free > 0.0 or (locked > 0.0 and left <= 0.0))


func _fig(i: int, cap: String, val: String, tip: String, col: Color = UI.TEXT) -> void:
	var s: DeskPanel.Stat = _c_figs[i]
	s.cap.text = cap
	s.set_value(val, col)
	s.tooltip_text = tip


func _hold_note(_sym: String) -> String:
	## E1 slot: one line under the chart about holding this name (a dividend
	## that grows the longer you hold, a sector streak). Empty until the game
	## has it.
	if _coins():
		# The swing is in the Risk column; only the lock's payback here.
		var pd := Game.stake_payback_days(_sym)
		var ath := AssetDetail.ath_text(_sym)   # 1.7: the all-time high and how far under it
		return ("Lock earns back in %s · %s" % [UI.dur(pd * 86400.0), ath]) if pd != INF else ath
	if Game.holding(Game.shares, _sym) <= 0.0:
		return ""   # the rule is in the Best hold bonus tooltip
	return "Hold bonus %s" % AssetDetail.bonus_text(Game.hold_bonus(_sym))


func _refresh_mine() -> void:
	var rows: Array = []
	var book := _book()
	for it in _list():
		var sym: String = it[0]
		var free := Game.holding(book, sym)
		var locked := Game.staked(sym) if _coins() else 0.0
		var held := free + locked
		if held <= 0.0:
			continue
		var p := Game.price(sym)
		var val := held * p
		var paid: float = float(book[sym]["cost"]) if book.has(sym) else 0.0
		var gain := val - paid
		var pl := "Mined"
		if paid > 0.0:
			pl = _dk_gain(val, paid)
		var cells := {"name": it[1], "val": Plain.money(val), "pl": pl}
		var sort := {"name": String(it[1]), "val": val, "pl": gain}
		if _coins():
			cells["lock"] = qty_short(locked) if locked > 0.0 else "-"
			sort["lock"] = locked
		else:
			var e := free * Game.dividend_rate(sym)
			cells["earn"] = Plain.money(e)
			sort["earn"] = e
			var hd := Game.share_held_days(sym)
			cells["held_d"] = UI.dur(hd * 86400.0) if hd * 24.0 >= 1.0 else "<1h"
			sort["held_d"] = hd
		var tip := "%s: %s, worth %s" % [it[1], AssetDetail.qty_sum([free, locked]), Plain.money(val)]
		if _coins():
			tip += "\nFree %s, locked %s" % [qty_short(free), qty_short(locked)]
		if paid > 0.0:
			tip += "\nPaid " + Plain.money(paid)
		if not _coins():
			tip += "\nPays %s" % UI.per_h(free * Game.dividend_rate(sym))
			tip += "\nHeld %s: hold bonus %s" % [UI.dur(Game.share_held_days(sym) * 86400.0), AssetDetail.bonus_text(Game.hold_bonus(sym))]
		rows.append({"id": sym, "lead": _dk_lead("y", sym), "tip": tip,
			"cells": cells, "sort": _dk_sort("y:" + sym, sort),
			"colors": {"pl": UI.change_color(gain) if paid > 0.0 and gain_moved(val, paid) else Plain.sub_col(), "free": UI.TEXT, "lock": Plain.sub_col()}})
	_mine_tbl.set_rows(rows)
	_mine_p.set_title(("Your coins · %d" if _coins() else "Your shares · %d") % rows.size() if not rows.is_empty() else ("Your coins" if _coins() else "Your shares"))


func _refresh_split() -> void:
	var by := {}
	var total := 0.0
	for st in Data.STOCKS:
		var v := Game.holding(Game.shares, st[0]) * Game.price(st[0])
		if v > 0.0:
			by[st[4]] = float(by.get(st[4], 0.0)) + v
			total += v
	var parts: Array = []
	for sec in Data.SECTORS:
		if by.has(sec):
			parts.append([sec, float(by[sec])])
	parts.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	_split_p.visible = not parts.is_empty()
	_bars.set_parts(parts, total)


func _refresh_stakes() -> void:
	var rows: Array = []
	var any_free := false
	for c in Data.COINS:
		var sym: String = c[0]
		any_free = any_free or Game.holding(Game.coins, sym) > 0.0
		var q := Game.staked(sym)
		if q <= 0.0:
			continue
		var left := Game.stake_left(sym)
		var earn := Game.stake_earn_per_hour(sym)
		var open_cell = UI.dur(left)
		if left <= 0.0:
			var b: Button = _unlock_btns.get(sym, null)
			if b == null or not is_instance_valid(b):
				b = DeskUI.button("Unlock", "secondary", "Free them to sell or convert")
				b.custom_minimum_size = Vector2(80, 32)
				b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var s := sym
				b.pressed.connect(func():
					if Game.unstake(s):
						Kit.toast("Unlocked " + s, true)
						Game.flush_changes())
				_unlock_btns[sym] = b
			open_cell = b
		rows.append({"id": sym, "lead": _dk_lead("s", sym), "tip": "%s %s locked, worth %s. Earns %s (%s a day), opens %s.\nEarns its value again in coins in about %s (price moves aside)." % [qty_short(q), sym, Plain.money(q * Game.price(sym)), UI.per_h(earn), AssetDetail.pct_text(Game.stake_rate_day(sym)), ("in " + UI.dur(left)) if left > 0.0 else "now", UI.dur(Game.stake_payback_days(sym) * 86400.0) if Game.stake_payback_days(sym) != INF else "never"],
			"cells": {"name": c[1], "amt": Plain.money(q * Game.price(sym)), "rate": AssetDetail.pct_text(Game.stake_rate_day(sym)), "earn": UI.per_h(earn), "open": open_cell},
			"colors": {"earn": UI.TEXT, "open": Plain.sub_col()}})
	_stake_t.set_rows(rows)
	var sph := Game.staking_per_hour()
	_stake_p.set_title("Locked to earn · %s" % UI.per_h(sph) if sph > 0.0 else "Locked to earn")
	var room := Game.stake_room_left()
	# Room left sits in the summary; here only the cap, or nothing left.
	var note := "Locks pay at most %d%% of company and rent income" % int(round(Data.STAKE_CAP * 100.0)) if room > 0.0 else "Cap reached: more locks add nothing"
	if rows.is_empty() and not any_free:
		note = "Buy a coin, then Lock it."
	_stake_note.text = note
	_stake_note.tooltip_text = "Lock coins for %s and they earn more of the same coin. %s" % [Plain.hours(Data.STAKE_LOCK_H), AssetDetail.lock_limit_text()]
	_stake_note.mouse_filter = Control.MOUSE_FILTER_PASS


func _notification(what: int) -> void:
	# (Godot calls the base page's _notification too: its logos go with it.)
	if what == NOTIFICATION_PREDELETE:
		for b in _unlock_btns.values():
			if is_instance_valid(b) and (b as Node).get_parent() == null:
				(b as Node).free()
		# The tab bar the base page's refresh() reads is never shown: it goes
		# too (1.7: an app window opens and closes this page many times).
		if _seg is Node and is_instance_valid(_seg) and (_seg as Node).get_parent() == null:
			(_seg as Node).free()


class SectorBars extends VBoxContainer:
	## What you own by sector: one bar split in each sector's own tone, then a
	## line per sector with its share and worth. Rebuilt only when the set of
	## sectors changes; figures update in place.
	var _bar: Control
	var _lines: GridContainer
	var _parts: Array = []
	var _total := 0.0
	var _sig := ""

	func _init() -> void:
		add_theme_constant_override("separation", 10)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bar = Control.new()
		_bar.custom_minimum_size = Vector2(0, 10)
		_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar.draw.connect(_draw_bar)
		_bar.resized.connect(_bar.queue_redraw)
		add_child(_bar)
		_lines = GridContainer.new()
		_lines.columns = 4
		_lines.add_theme_constant_override("h_separation", 12)
		_lines.add_theme_constant_override("v_separation", 4)
		add_child(_lines)

	func set_parts(parts: Array, total: float) -> void:
		_parts = parts
		_total = total
		var sig := ""
		for p in parts:
			sig += String(p[0]) + ","
		if sig != _sig:
			_sig = sig
			for ch in _lines.get_children():
				_lines.remove_child(ch)
				ch.queue_free()
			for p in parts:
				var sw := ColorRect.new()
				sw.custom_minimum_size = Vector2(10, 10)
				sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sw.color = UI.SECTOR_COL.get(String(p[0]), UI.TEXT)
				sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_lines.add_child(sw)
				var n := UI.label(String(p[0]), Kit.fs_secondary(), UI.TEXT)
				n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_lines.add_child(n)
				for k in 2:
					var v := UI.label("", Kit.fs_secondary(), UI.TEXT if k == 1 else Plain.sub_col(), k == 1)
					v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
					v.custom_minimum_size.x = 44 if k == 0 else 72
					_lines.add_child(v)
		for i in parts.size():
			var pct := float(parts[i][1]) / maxf(total, 0.01) * 100.0
			(_lines.get_child(i * 4 + 2) as Label).text = "%d%%" % int(round(pct)) if pct >= 1.0 else "<1%"
			(_lines.get_child(i * 4 + 3) as Label).text = Plain.money(float(parts[i][1]))
		_bar.queue_redraw()

	func _draw_bar() -> void:
		var w := _bar.size.x
		var h := _bar.size.y
		_bar.draw_rect(Rect2(0, 0, w, h), UI.track())
		var x := 0.0
		for p in _parts:
			var pw := w * float(p[1]) / maxf(_total, 0.01)
			if pw >= 1.0:
				_bar.draw_rect(Rect2(x, 0, maxf(1.0, pw - 2.0), h), UI.SECTOR_COL.get(String(p[0]), UI.TEXT))
			x += pw
