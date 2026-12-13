class_name PcPip
extends AppWindow
## Pip (1.9 Part B, docs/archive/PLAN_1.9.md): the Bot Trader's own app. Pip trades
## shares for you while you're away. Useful first, cute second:
##   Home: Pip in the middle with its mood word, today's trading day as one
##   big number (UP green, or grey; never red), the balance, a line on what
##   happened while you were away, the 7-day balance chart, then Deposit and
##   Withdraw (or Get Starter). Pip speaks (a short bubble) only when
##   something happened: a trade, a new best, you came back. Never with
##   Pip's bubbles off (Game.pip_quiet).
##   Then the strategies, upgrades and bots as small cards with icons, the
##   last trades, Pip's looks and the bubbles switch.
## The rules are Game's "the Bot Trader"; the buttons are BotPage's (the
## same sheets, toasts and checks as 1.8), every number read from Game or
## Data. Moods and looks are pure functions of Game (mood(), looks()) so the
## tests can check them.

const THINK_S := 90.0   # Pip looks busy this long after a trade

var face: PipFace
var _cols: BoxContainer   # Pip and its money on the left, the cards on the right (a wide window), else one column
var _lcol: VBoxContainer
var _rcol: VBoxContainer
var _bubble: Bubble
var _mood_l: Label
var _today_cap: Label
var _today_l: Label
var _bal_l: Label
var _report_l: Label
var _status_l: Label
var _chart: BotPage.BotChart
var _chart_box: Control
var _btns: HBoxContainer
var _in: Button
var _out: Button
var _get: Button
var _strat_cards: Array = []
var _up_cards := {}
var _bot_cards: Array = []
var _grids: Array = []
var _trades_box: VBoxContainer
var _trade_rows: Array = []
var _looks_l: Label
var _looks_sub: Label
var _quiet: Switch
var _foot: Label
var _away := {}
var _last_t := -1.0
var _got_ms := -100000
var said := ""   # the last thing Pip said (tests read it)


func _init() -> void:
	super()
	pref_size = Vector2(900, 720) if Kit.desktop else Vector2(440, 760)


# ---- who Pip is (pure: read from Game) ----------------------------------------

static func mood() -> String:
	## One of Data.PIP_MOODS: sleepy (no bot or no cash in), oops (the safety
	## net paused it, or the day is down 2% or more), thinking (a trade in the
	## last 90 seconds), happy (the day is up), else idle.
	if not Game.bot_owned() or Game.bot_value() < 0.01:
		return "sleepy"
	if Game.bot_paused():
		return "oops"
	var tr: Array = Game.bot_trades()
	if not tr.is_empty() and Game.now() - float((tr.back() as Dictionary).get("t", 0.0)) < THINK_S:
		return "thinking"
	var pc := Game.bot_day_pct()
	if pc <= -2.0:
		return "oops"
	if pc >= 0.1 and Game.bot_day_change() >= 0.01:
		return "happy"
	return "idle"


static func mood_word(m: String) -> String:
	return String(Data.PIP_MOODS.get(m, Data.PIP_MOODS["idle"]))


static func _level_of(up: String) -> int:
	return Game.bot_tier() if up == "tier" else Game.bot_up_level(up)


static func looks() -> Array:
	## What Pip wears now, from the bot's upgrades: the best hat it has, then
	## the rest in Data.PIP_LOOKS order. Looks only.
	var out: Array = []
	var hat := ""
	for l in Data.PIP_LOOKS:
		if _level_of(String(l["up"])) < int(l["lv"]):
			continue
		var id := String(l["id"])
		if Data.PIP_HATS.has(id):
			hat = id
		else:
			out.append(id)
	if hat != "":
		out.push_front(hat)
	return out


static func look_name(id: String) -> String:
	for l in Data.PIP_LOOKS:
		if String(l["id"]) == id:
			return String(l["name"])
	return id


static func next_look() -> String:
	## "Monocle with Research 1": the first look Pip hasn't got, and what
	## brings it. "" once it has them all.
	for l in Data.PIP_LOOKS:
		var up := String(l["up"])
		var lv := int(l["lv"])
		if _level_of(up) >= lv:
			continue
		var what := ("the %s bot" % Game.bot_name(lv)) if up == "tier" else "%s %d" % [String(Data.BOT_UPS[up]["name"]), lv]
		return "%s with %s" % [String(l["name"]), what]
	return ""


static func pip_line(moment: String, key: int, arg := "") -> String:
	## One of Pip's lines for a moment (Data.PIP_LINES), picked by the moment
	## itself (key: its time or amount), so it varies and never uses the
	## game's shared random numbers.
	var arr: Array = Data.PIP_LINES.get(moment, [])
	if arr.is_empty():
		return ""
	var s := String(arr[posmod(hash([moment, key]), arr.size())])
	return s % arg if s.contains("%s") else s


static func trade_moment(it: Dictionary) -> Array:
	## [moment, arg] for a trade Pip saw: a buy or a sale, the safety net
	## (humble), or nothing worth a word.
	if it.has("text"):
		return ["oops", ""] if String(it["text"]).begins_with("Safety net") else ["", ""]
	return ["buy" if bool(it.get("buy", false)) else "sell", InvestPage.qty_short(float(it.get("qty", 0.0)))]


static func away_text(a: Dictionary) -> String:
	## "+£2.1M while you were away" (a loss: "−£40K while you were away").
	if a.is_empty():
		return ""
	var p := float(a.get("profit", 0.0))
	if absf(p) < 0.01:
		return "A quiet time while you were away"
	return "%s while you were away" % BotPage.signed(p)


# ---- building -------------------------------------------------------------------

func build_app() -> void:
	_cols = BoxContainer.new()
	_cols.vertical = true
	_cols.add_theme_constant_override("separation", 12)
	content.add_child(_cols)
	for k in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 12 if not Kit.desktop else 10)
		_cols.add_child(col)
		if k == 0:
			_lcol = col
		else:
			_rcol = col
	var tr: Array = Game.bot_trades()
	_last_t = float((tr.back() as Dictionary).get("t", 0.0)) if not tr.is_empty() else -1.0
	var hero := VBoxContainer.new()
	hero.name = "Home"
	hero.add_theme_constant_override("separation", 2)
	_lcol.add_child(hero)
	_bubble = Bubble.new()
	hero.add_child(_bubble)
	face = PipFace.new(124.0 if Kit.desktop else 132.0)
	hero.add_child(face)
	_mood_l = _centred(UI.label("", Kit.fs_caption(), UI.sub(), true))
	_mood_l.name = "Mood"
	hero.add_child(_mood_l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	hero.add_child(gap)
	_today_cap = _centred(UI.label("Today", Kit.fs_caption(), UI.sub()))
	hero.add_child(_today_cap)
	_today_l = _centred(UI.display("", UI.FS_TITLE))
	_today_l.name = "Today"
	hero.add_child(_today_l)
	_bal_l = _centred(UI.label("", Kit.fs_secondary(), UI.TEXT))
	_bal_l.name = "Balance"
	hero.add_child(_bal_l)
	_report_l = _centred(UI.label("", Kit.fs_secondary(), UI.TEXT, true))
	_report_l.name = "Report"
	_report_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero.add_child(_report_l)
	_report_l.visible = false
	# The chart and what it is doing now, then the money buttons.
	var cc := _card()
	_lcol.add_child(cc)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	cc.add_child(cv)
	_chart_box = cv
	cv.add_child(UI.label("Balance, 7 days", Kit.fs_caption(), UI.sub()))
	_chart = BotPage.BotChart.new()
	_chart.custom_minimum_size = Vector2(0, 110 if Kit.desktop else 120)
	cv.add_child(_chart)
	_status_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	_status_l.name = "Status"
	_lcol.add_child(_status_l)
	_btns = HBoxContainer.new()
	_btns.add_theme_constant_override("separation", 8)
	_lcol.add_child(_btns)
	_in = _btn("Deposit", true)
	_in.name = "Deposit"
	_in.pressed.connect(func():
		if BusinessPage.once(_in) and _calm():
			BotPage.on_move("bot_in", _in))
	_out = _btn("Withdraw", false)
	_out.name = "Withdraw"
	_out.pressed.connect(func():
		if BusinessPage.once(_out) and _calm():
			BotPage.on_move("bot_out", _out))
	_get = _btn("", true)
	_get.name = "GetStarter"
	_get.pressed.connect(_on_get)
	# Strategy, upgrades and bots: small cards with icons.
	_rcol.add_child(_head("Strategy"))
	var sg := _grid(3)
	for i in Data.BOT_STRATS.size():
		var idx := i
		var t := Tile.new(String(BotPage.STRAT_ICON[mini(i, BotPage.STRAT_ICON.size() - 1)]))
		t.name = "Strat_%d" % i
		t.tapped.connect(func():
			if BusinessPage.once(t):
				BotPage.on_strat(idx))
		sg.add_child(t)
		_strat_cards.append(t)
	_rcol.add_child(_head("Upgrades"))
	var ug := _grid(3)
	for k in Data.BOT_UP_ORDER:
		if k == "strat":
			continue   # bought from the strategy cards
		var kk: String = k
		var t := Tile.new(String(BotPage.UP_ICON.get(k, "sparkle")))
		t.name = "Up_" + kk
		t.tapped.connect(func():
			if BusinessPage.once(t):
				BotPage.on_up(kk))
		ug.add_child(t)
		_up_cards[kk] = t
	_rcol.add_child(_head("Bots"))
	var bg := _grid(2)
	for i in Data.BOTS.size():
		var tier := i + 1
		var t := Tile.new("cpu")
		t.name = "Bot_%d" % tier
		t.tapped.connect(func():
			if BusinessPage.once(t):
				BotPage.on_bot(tier))
		bg.add_child(t)
		_bot_cards.append(t)
	# The last trades, a plain list.
	_rcol.add_child(_head("Last trades"))
	var tc := _card()
	_rcol.add_child(tc)
	_trades_box = VBoxContainer.new()
	_trades_box.add_theme_constant_override("separation", 0)
	tc.add_child(_trades_box)
	for i in Data.BOT_TRADES:
		var r := Row.new("", "", false)
		r.focus_mode = Control.FOCUS_NONE
		r.mouse_filter = Control.MOUSE_FILTER_PASS   # a list, not buttons: scrolling over it stays easy
		_trades_box.add_child(r)
		BotPage._fit(r)
		_trade_rows.append(r)
	# Pip's looks and its bubbles switch.
	_rcol.add_child(_head("Pip"))
	var pc := _card()
	_rcol.add_child(pc)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 4)
	pc.add_child(pv)
	_looks_l = AppWindow.line("", UI.TEXT)
	_looks_l.name = "Looks"
	pv.add_child(_looks_l)
	_looks_sub = AppWindow.line("", UI.sub(), Kit.fs_caption())
	pv.add_child(_looks_sub)
	var qh := HBoxContainer.new()
	qh.add_theme_constant_override("separation", 8)
	pv.add_child(qh)
	var ql := AppWindow.line("Speech bubbles", UI.TEXT)
	ql.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qh.add_child(ql)
	_quiet = Switch.new(not Game.pip_quiet())
	_quiet.name = "Bubbles"
	_quiet.toggled_on.connect(func(on: bool):
		Game.set_pip_quiet(not on)
		if not on:
			_bubble.hide_now())
	qh.add_child(_quiet)
	_foot = AppWindow.line(BotPage.foot_text(), UI.sub(), Kit.fs_caption())
	_rcol.add_child(_foot)
	content.resized.connect(_fit)
	_fit.call_deferred()


static func _centred(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _head(text: String) -> Label:
	var l := AppWindow.heading(text)
	l.name = "Head_" + text.replace(" ", "")
	return l


static func _card() -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6 if Kit.desktop else 10, 14, 12))
	return c


func _grid(most: int) -> GridContainer:
	var g := GridContainer.new()
	g.set_meta("most", most)
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rcol.add_child(g)
	_grids.append(g)
	return g


func _fit() -> void:
	## Card columns from this window's own width: all three side by side when
	## they fit, the four bots two by two, else one card a line.
	var w := content.size.x
	if w < 10.0:
		return
	var two := Kit.desktop and w >= 720.0
	if _cols.vertical == two:
		_cols.vertical = not two
		_cols.add_theme_constant_override("separation", 28 if two else 12)
	if two:
		w = (w - 28.0) * 0.5
	var least := 104.0 if Kit.desktop else 96.0
	for g in _grids:
		var n: int = (g as GridContainer).get_child_count()
		var most: int = int(g.get_meta("most", 2))
		var fit := clampi(int(floor((w + 8.0) / (least + 8.0))), 1, most)
		var cols := n if fit >= n else (2 if fit >= 2 and n % 2 == 0 else 1)
		if (g as GridContainer).columns != cols:
			(g as GridContainer).columns = cols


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


# ---- taps ---------------------------------------------------------------------------

func _calm() -> bool:
	## Deposit and Withdraw appear where Get Starter was: a fast second tap
	## on the bot just bought mustn't open them.
	return Time.get_ticks_msec() - _got_ms > 500


func _on_get() -> void:
	Kit.tick()
	if not BusinessPage.once(_get):
		return
	var why := Game.bot_block_reason()
	if why != "":
		AppWindow.no(_get, why)
		return
	if Game.cash < Game.bot_price():
		AppWindow.no(_get, "Need %s more" % Game.money_short(Game.bot_price() - Game.cash))
		return
	if Game.buy_bot():
		_got_ms = Time.get_ticks_msec()
		Kit.haptic("success")
		Kit.toast("%s bot · Done" % Game.bot_name(), true)
		Game.flush_changes()
		refresh_app()


# ---- speaking -------------------------------------------------------------------

func say(moment: String, key: int, arg := "") -> void:
	## A short bubble, only when something happened, and never with Pip's
	## bubbles off.
	var t := pip_line(moment, key, arg)
	if t == "" or Game.pip_quiet():
		return
	said = t
	_bubble.show_text(t)


# ---- refresh ------------------------------------------------------------------------

func refresh_app() -> void:
	if face == null:
		return
	# Back after a while (the app opened, or its window shown again): what
	# the bot made meanwhile, and one word from Pip. Then Pip has seen it.
	var aw := Game.pip_away()
	var spoke := false
	if not aw.is_empty():
		spoke = true
		_away = aw
		_report_l.text = away_text(aw)
		_report_l.visible = true
		say("back", int(float(Game.pip.get("seen_t", 0.0))))
	Game.pip_seen()
	var owned := Game.bot_owned()
	# Something happened since the last look: a trade, or a new best.
	var tr: Array = Game.bot_trades()
	if not tr.is_empty():
		var last: Dictionary = tr.back()
		var t := float(last.get("t", 0.0))
		if t > _last_t:
			_last_t = t
			var mo := trade_moment(last)
			if String(mo[0]) != "" and not spoke:
				say(String(mo[0]), int(t), String(mo[1]))
				spoke = true
	if Game.pip_new_best() and not spoke:
		say("best", int(Game.bot_profit()))
	var m := mood()
	face.set_state(m, looks())
	face.sync_motion()
	_mood_l.text = mood_word(m)
	# Today, the balance, the chart.
	_today_cap.visible = owned
	_today_l.visible = owned
	if owned:
		var dc := Game.bot_day_change()
		_today_l.text = BotPage.signed(dc) if absf(dc) >= 0.01 else Game.money_short(0.0)
		_today_l.add_theme_color_override("font_color", UI.UP if dc >= 0.01 else UI.sub())
		_bal_l.text = "Balance %s · Profit %s" % [Game.money_short(Game.bot_value()), BotPage.signed(Game.bot_profit())]
	else:
		_bal_l.text = "Pip trades shares for you while you're away. About %s a paid day." % BotPage.pct(Game.bot_avg_day(1, 0, 0))
	_bal_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chart_box.get_parent().visible = owned and Game.bot_hist().size() >= 2
	_chart.queue_redraw()
	_status_l.text = Game.bot_status() if owned else ""
	_status_l.visible = owned
	_in.visible = owned
	_out.visible = owned
	_get.visible = not owned
	if owned:
		var why := Game.bot_deposit_reason()
		if Kit.desktop:
			Plain.desk_enabled(_in, why == "", true)
		else:
			Page.set_enabled(_in, why == "", true)
		_in.tooltip_text = why if why != "" else "Cash into the bot, up to %s" % Game.money_short(Game.bot_cap())
	else:
		_get.text = "Get Starter · " + Game.money_short(Game.bot_price())
		if Kit.desktop:
			Plain.desk_enabled(_get, Game.cash >= Game.bot_price(), true)
		else:
			Page.set_enabled(_get, Game.cash >= Game.bot_price(), true)
	_refresh_cards(owned)
	_refresh_trades(owned)
	var lk := looks()
	var names: Array = []
	for id in lk:
		names.append(look_name(String(id)))
	_looks_l.text = ("Wearing: " + ", ".join(names)) if not names.is_empty() else "No looks yet"
	var nx := next_look()
	_looks_sub.text = ("Next look: " + nx) if nx != "" else "Every look. Looking sharp!"
	_quiet.on = not Game.pip_quiet()
	_quiet.queue_redraw()
	_foot.text = BotPage.foot_text()


func _refresh_cards(owned: bool) -> void:
	for i in _strat_cards.size():
		var t: Tile = _strat_cards[i]
		var s: Dictionary = Data.BOT_STRATS[i]
		t.set_texts(String(s["name"]), "%s a day\n%d%% shares" % [BotPage.pct(Game.bot_avg_day(-1, i)), int(round(float(s["invest"]) * 100.0))])
		if i <= Game.bot_up_level("strat"):
			t.set_state("In use" if i == Game.bot_strat() and owned else ("Use" if owned else ""), i == Game.bot_strat() and owned)
		elif i == Game.bot_up_level("strat") + 1 and owned:
			var pr := Game.bot_up_price("strat")
			t.set_price(Game.money_short(pr), Game.cash >= pr)
		else:
			t.set_state("Later")
	for k in _up_cards.keys():
		var t: Tile = _up_cards[k]
		var lv := Game.bot_up_level(k)
		t.set_texts(String(Data.BOT_UPS[k]["name"]), BotPage.up_change(k))
		var pr := Game.bot_up_price(k)
		if not owned:
			t.set_state("")
		elif pr <= 0.0:
			t.set_state("Top level")
		else:
			t.set_price(Game.money_short(pr), Game.cash >= pr)
		t.tooltip_text = "%s · level %d of %d" % [BotPage.up_line(k), lv, Game.bot_up_max(k)]
	for i in _bot_cards.size():
		var tier := i + 1
		var t: Tile = _bot_cards[i]
		t.set_texts(Game.bot_name(tier), "Edge %s\nEvery %s" % [BotPage.pct(Game.bot_edge_day(tier, 0)), UI.dur(float(Data.BOTS[i]["every_h"]) * 3600.0)])
		if tier <= Game.bot_tier():
			t.set_state("Yours" if tier == Game.bot_tier() else "Had", tier == Game.bot_tier())
		elif tier == Game.bot_tier() + 1:
			var pr := Game.bot_price(tier)
			t.set_price(Game.money_short(pr), Game.cash >= pr and Game.bot_block_reason() == "")
		else:
			t.set_state(Game.money_short(Game.bot_price(tier)))


func _refresh_trades(owned: bool) -> void:
	var tr: Array = Game.bot_trades()
	_trades_box.get_parent().visible = owned
	for i in _trade_rows.size():
		var r: Row = _trade_rows[i]
		var k := tr.size() - 1 - i
		r.visible = k >= 0 or i == 0
		if k >= 0:
			var it: Dictionary = tr[k]
			var ago := NewsPage.ago(float(it.get("t", 0.0)))
			r.set_texts(BotPage.trade_text(it), (ago + " ago") if ago != "now" else "Now", Game.money_short(float(it.get("amt", 0.0))))
		elif i == 0:
			r.set_texts("No trades yet", "", "")


## A strategy, upgrade or bot: a small card with an icon, its name, one short
## line and its state (a price chip, or a quiet word). The whole card is the
## tap target (at least 48 high).
class Tile:
	extends PanelContainer
	signal tapped
	var btn: Button
	var icon_n: Icon
	var name_l: Label
	var sub_l: Label
	var state_l: Label
	var _key := ""

	func _init(icon_kind: String) -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size.y = 48
		add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6 if Kit.desktop else 10, 0, 0))
		btn = Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.flat = true
		for s in ["normal", "focus", "disabled"]:
			btn.add_theme_stylebox_override(s, StyleBoxEmpty.new())
		var r := 6 if Kit.desktop else 10
		btn.add_theme_stylebox_override("hover", UI.box(UI.HOVER, r) if Kit.desktop else StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, r))
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
		btn.pressed.connect(func():
			Kit.tick()
			tapped.emit())
		add_child(btn)
		var m := MarginContainer.new()
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for k in ["margin_left", "margin_right"]:
			m.add_theme_constant_override(k, 12)
		for k in ["margin_top", "margin_bottom"]:
			m.add_theme_constant_override(k, 10)
		add_child(m)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 4)
		m.add_child(v)
		icon_n = Icon.new(icon_kind, UI.SUB, 20.0 if Kit.desktop else 22.0)
		icon_n.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(icon_n)
		name_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(name_l)
		sub_l = UI.label("", Kit.fs_caption(), UI.sub())
		sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sub_l)
		state_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
		state_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		state_l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(state_l)

	func set_texts(t: String, s: String) -> void:
		name_l.text = t
		sub_l.text = s

	func set_state(word: String, on := false) -> void:
		## A quiet word ("In use", "Later", "Top level"); on: the one in use,
		## its icon lit.
		state_l.text = word
		state_l.visible = word != ""
		icon_n.set_style(UI.TEXT if on else UI.SUB, on)
		_look("word|%s" % on, UI.TEXT if on else UI.sub(), null)

	func set_price(text: String, can: bool) -> void:
		## What the next one costs, as a PriceChip (ready, or a quiet wait).
		state_l.text = text
		state_l.visible = true
		icon_n.set_style(UI.SUB, false)
		var st := PriceChip.state(can)
		_look("chip|%d" % st, PriceChip.colors(st)[1], PriceChip.box(st, 12, 4) if st != PriceChip.WAIT else null)

	func _look(key: String, col: Color, box: StyleBox) -> void:
		if key == _key:
			return
		_key = key
		state_l.add_theme_color_override("font_color", col)
		state_l.add_theme_stylebox_override("normal", box if box != null else StyleBoxEmpty.new())


## Pip's speech bubble: a short line in a soft card with a small tail
## pointing down at Pip. It keeps its room when hidden, so nothing jumps;
## it fades in and out (no slide), and goes by itself after a few seconds.
class Bubble:
	extends Control
	var panel: PanelContainer
	var label: Label
	var _until := 0
	const TAIL := 8.0

	func _init() -> void:
		name = "Bubble"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel = PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", UI.box(UI.TEXT, 16, 14, 8))
		add_child(panel)
		label = UI.label("", Kit.fs_secondary(), UI.INK, true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		panel.add_child(label)
		modulate.a = 0.0
		custom_minimum_size.y = _h()
		resized.connect(_place)
		panel.resized.connect(_place)

	func _h() -> float:
		return float(Kit.fs_secondary()) * 1.4 + 16.0 + TAIL + 2.0

	func _place() -> void:
		var ps := panel.get_combined_minimum_size()
		ps.x = minf(ps.x, size.x)
		panel.size = ps
		panel.position = Vector2(roundf((size.x - ps.x) * 0.5), size.y - TAIL - ps.y)
		queue_redraw()

	func _draw() -> void:
		if label.text == "":
			return
		var bx := size.x * 0.5
		var by := size.y - TAIL - 1.0
		draw_colored_polygon(PackedVector2Array([Vector2(bx - 7, by), Vector2(bx + 7, by), Vector2(bx + 1, size.y)]), UI.TEXT)

	func show_text(t: String) -> void:
		label.text = t
		_place()
		_until = Time.get_ticks_msec() + int(Data.PIP_BUBBLE_S * 1000.0)
		var tw := Motion.tween(self, "bubble")
		tw.tween_property(self, "modulate:a", 1.0, Motion.QUICK)
		tw.tween_interval(Data.PIP_BUBBLE_S)
		tw.tween_property(self, "modulate:a", 0.0, Motion.STANDARD)

	func hide_now() -> void:
		var tw := Motion.tween(self, "bubble")
		tw.tween_property(self, "modulate:a", 0.0, Motion.QUICK)

	func showing() -> bool:
		return modulate.a > 0.01 and Time.get_ticks_msec() < _until + 400
