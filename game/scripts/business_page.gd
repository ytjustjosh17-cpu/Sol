class_name BusinessPage
extends Page
## Business tab: income, the free double-income boost and your companies.

var _income: CountLabel
var _income_row: HBoxContainer
var _boost: Button   # ×2 income: a pill beside the income
var _count: Label
var _list: AdaptiveCols   # one column on phones, two or three when wide
var _cards := {}
var _empty: Control
var _actions: HBoxContainer
var _svc_btn: Button   # 1.11.2: Service all, shown while a company needs it
var _more: Button
var _office_row: Row
var _office_card: Control
var _compare_row: Row   # 1.12.x: Compare
var _deal_row: Row
var _deal_card: Control
var _mega_row: Row          # C3: megaprojects
var _mega_card: Control

signal deal_open


var _head: HBoxContainer      # income (left) and, sideways, New and More (right)
var _income_box: VBoxContainer


func _init() -> void:
	super("Business")
	wide = true   # wide screens: companies in two or three columns across the width


func _ready() -> void:
	super()
	Kit.layout_changed.connect(func(_l: bool): _arrange())
	_arrange()


func _arrange() -> void:
	## One column: income (×2 beside it), New/More, then one column of companies.
	## Wide: income with New/More beside it, and companies two or three
	## across (AdaptiveCols reflows itself).
	if _head == null:
		return
	var land := Kit.wide
	if land and _actions.get_parent() != _head:
		_actions.get_parent().remove_child(_actions)
		_actions.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
		_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_head.add_child(_actions)
	elif not land and _actions.get_parent() == _head:
		_head.remove_child(_actions)
		_actions.size_flags_horizontal = Control.SIZE_FILL
		body.add_child(_actions)
		body.move_child(_actions, _head.get_index() + 1)
	_boost.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if land else Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	# Wide: two buttons of a set width at the right, not two 300 px slabs.
	for ch in _actions.get_children():
		(ch as Control).size_flags_horizontal = Control.SIZE_FILL if land else Control.SIZE_EXPAND_FILL
		(ch as Control).custom_minimum_size.x = ACTION_W if land else 0.0


const ACTION_W := 168.0   # + New and More beside the income on a wide screen


func build() -> void:
	if Kit.desktop:
		_build_desk()
		return
	# Income: the big Tanker number with "/h" beside it (the "/h" says what it is).
	_head = HBoxContainer.new()
	_head.add_theme_constant_override("separation", 24)
	body.add_child(_head)
	_income_box = VBoxContainer.new()
	_income_box.add_theme_constant_override("separation", 0)
	_head.add_child(_income_box)
	_income_row = HBoxContainer.new()
	_income_row.add_theme_constant_override("separation", 6)
	_income_box.add_child(_income_row)
	_income = CountLabel.new(Game.money_short)
	_income.add_theme_font_size_override("font_size", UI.FS_FIGURE)   # 28, so it doesn't fight the cash pill
	_income.add_theme_font_override("font", UI.DISPLAY)
	_income.add_theme_color_override("font_color", UI.TEXT)
	_income_row.add_child(_income)
	var ph := UI.label("/h", UI.FS_SECONDARY, UI.sub())
	ph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_income_row.add_child(ph)
	# ×2 income sits beside the income it doubles, not in a card of its own.
	_boost = UI.pill("", UI.RAISED, UI.TEXT, UI.FS_SECONDARY, 24)
	_boost.name = "BoostPill"
	_boost.custom_minimum_size = Vector2(0, 48)
	_boost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_boost.pressed.connect(_on_boost)
	Kit.press_fx(_boost)
	_head.add_child(_boost)
	# One row of actions: New, and everything else in a drop-down.
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	body.add_child(_actions)
	_actions.add_child(button("+ New", true, func(): push_page.emit(StartBusinessPage.new())))
	_more = Kit.drop_pill("More")
	_more.add_theme_font_size_override("font_size", UI.FS_BODY)
	_more.custom_minimum_size = Vector2(0, 48)
	outline(_more, UI.TEXT)   # one filled button here: + New
	_more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_more.pressed.connect(_on_more)
	Kit.press_fx(_more)
	_actions.add_child(_more)
	_svc_btn = button("", false, _on_service_all)
	_svc_btn.name = "ServiceAll"
	body.add_child(_svc_btn)
	# A deal waiting quietly (when deal pop-ups are turned off).
	var dc := card()
	_deal_row = Row.new("sparkle")
	_deal_row.pressed.connect(func():
		Kit.tick()
		deal_open.emit())
	dc.add_child(_deal_row)
	_deal_card = dc.get_parent()
	# C3: megaprojects, once every company is owned.
	var mc := card()
	_mega_row = Row.new("star")
	_mega_row.name = "MegaRow"
	_mega_row.pressed.connect(func():
		Kit.tick()
		push_page.emit(MegaPage.new()))
	mc.add_child(_mega_row)
	_mega_card = mc.get_parent()
	# What to buy, in one card. Head office, always in view (1.12.x, the
	# owner: "I can never seem to find it"; it lived only in More).
	var oc := card()
	_office_row = Row.new("business")
	_office_row.name = "OfficeRow"
	_office_row.pressed.connect(func():
		Kit.tick()
		push_page.emit(HeadOfficePage.new()))
	oc.add_child(_office_row)
	_office_card = oc.get_parent()
	# 1.12.x: Compare, the best buys side by side by payback.
	separator(oc, 52)
	_compare_row = Row.new("stats")
	_compare_row.name = "CompareRow"
	_compare_row.pressed.connect(func():
		Kit.tick()
		push_page.emit(ComparePage.new()))
	oc.add_child(_compare_row)
	_count = section("My companies")
	_list = AdaptiveCols.new(3)
	body.add_child(_list)
	# Empty state: one clear way forward.
	var first: Dictionary = Data.BUSINESSES[0]
	var er := Row.new("business")
	er.custom_minimum_size = Vector2(0, 72)
	er.set_texts("Open a company", "", Game.money_short(float(first["cost"])))
	er.pressed.connect(func():
		Kit.tick()
		push_page.emit(StartBusinessPage.new()))
	var ec := card(_list)
	ec.add_child(er)
	_empty = ec.get_parent()
	(_empty as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL


func refresh() -> void:
	if _desk:
		_d_refresh()
		return
	if _income == null:
		return
	_income.set_value(Game.business_per_hour())
	var has := Game.companies() > 0
	_head.visible = has
	_actions.visible = has
	_paint_service(_svc_btn, has)
	_count.get_parent().visible = has
	_boost.text = boost_text()
	_boost.disabled = false   # a tap while it waits says when it is ready
	_boost.modulate.a = 1.0 if Game.ibost_active() or Game.ibost_ready() else 0.6
	_count.text = "%d of %d" % [Game.companies(), Game.businesses().size()]
	_deal_card.visible = not Game.deal.is_empty()   # deals wait here, never pop up
	_mega_card.visible = Game.mega_open()
	if _mega_card.visible:
		_mega_row.set_texts("Megaprojects", MegaPage.status_line())
	_office_card.visible = has
	if has:
		_paint_office()
	if has:
		_compare_row.set_texts("Compare", ComparePage.status_line())
		plain_value(_compare_row, "", UI.TEXT)
	if _deal_card.visible:
		_deal_row.set_texts(String(Game.deal.get("title", "Deal")), String(Game.deal.get("text", "")))
		plain_value(_deal_row, "Deal", UI.TEXT)
	_empty.visible = not has
	for b in Game.businesses():
		var id: String = b["id"]
		if Game.owns(id) and not _cards.has(id):
			var bc := BizCard.new(id)
			bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bc.pressed.connect(func():
				Kit.tick()
				push_page.emit(BusinessDetail.new(id)))
			Kit.press_fx(bc)
			_list.add_child(bc)
			_cards[id] = bc
		if _cards.has(id):
			(_cards[id] as BizCard).refresh()



func _fill_plan() -> Array:
	## Dry run of Fill all (cheapest first): [units, total cost].
	var units := {}
	for id in Game.biz.keys():
		units[id] = int(Game.biz[id]["units"])
	var cash := Game.cash
	var n := 0
	var total := 0.0
	while n < 1000:
		var best := ""
		var best_p := INF
		for id in units.keys():
			if int(units[id]) < Game.capacity(id):
				var p := Data.unit_price(Data.business(id), int(units[id]) - 1) * float(Data.MODELS[Game.model_of(id)][0])  # same model price as Game.fill_all
				if p < best_p:
					best = id
					best_p = p
		if best == "" or cash < best_p:
			break
		cash -= best_p
		total += best_p
		units[best] = int(units[best]) + 1
		n += 1
	return [n, total]


func _expand_plan() -> Array:
	## Dry run of Expand all (cheapest first): [count, total cost].
	var ids := Game.expandable()
	ids.sort_custom(func(a, b): return Game.expansion_cost(a) < Game.expansion_cost(b))
	var cash := Game.cash
	var n := 0
	var total := 0.0
	for id in ids:
		var c := Game.expansion_cost(id)
		if cash < c:
			continue
		cash -= c
		total += c
		n += 1
	return [n, total]


static func office_next() -> Array:
	## The cheapest Head office upgrade not bought yet ([] when all are).
	var best: Array = []
	for u in Data.UPGRADES:
		if not Game.has_up(String(u[0])) and (best.is_empty() or float(u[3]) < float(best[3])):
			best = u
	return best


func _paint_office() -> void:
	var nx := office_next()
	var done := "%d of %d bought" % [Game.upgrades.size(), Data.UPGRADES.size()]
	if nx.is_empty():
		_office_row.set_texts("Head office", "Every upgrade bought", "")
		plain_value(_office_row, "", UI.TEXT)
	elif Game.cash >= float(nx[3]):
		_office_row.set_texts("Head office", String(nx[1]), "")   # the next upgrade, its price in the chip
		price_pill(_office_row, Game.money_short(float(nx[3])), true)
	else:
		_office_row.set_texts("Head office", done, "")
		plain_value(_office_row, "Next " + Game.money_short(float(nx[3])))


func _on_more() -> void:
	Kit.tick()
	var opts: Array = []
	var fill := _fill_plan()
	if int(fill[0]) > 0:
		opts.append(["fill", "Fill all · " + Game.money_short(float(fill[1]))])
	var ex := _expand_plan()
	if int(ex[0]) > 0:
		opts.append(["expand", "Expand %d · %s" % [ex[0], Game.money_short(float(ex[1]))]])
	opts.append(["mergers", "Mergers"])
	if Game.mega_open():
		opts.append(["mega", "Megaprojects"])
	opts.append(["office", "Head office · %d/%d" % [Game.upgrades.size(), Data.UPGRADES.size()]])
	Kit.pick("More", opts, "", _on_more_pick)


func _on_more_pick(v) -> void:
	if v == "fill":
		_on_fill()
	elif v == "expand":
		_on_expand_all()
	elif v == "mergers":
		push_page.emit(MergersPage.new())
	elif v == "office":
		push_page.emit(HeadOfficePage.new())
	elif v == "mega":
		push_page.emit(MegaPage.new())


func _on_fill() -> void:
	var n := Game.fill_all()
	if n > 0:
		Kit.haptic("success")
		Kit.toast("Bought %d unit%s" % [n, "" if n == 1 else "s"], true)
		Game.flush_changes()


func _on_expand_all() -> void:
	var n := Game.expand_all()
	if n > 0:
		Kit.haptic("success")
		Kit.toast("%d expanding" % n, true)
		Game.flush_changes()


func _on_boost() -> void:
	if Game.start_ibost():
		Kit.tick(20)
		Kit.toast("×2 income for " + _boost_len(), true)
	elif Game.companies() == 0:
		Kit.toast("Open a company first")
	elif not Game.ibost_active():
		Kit.toast("Ready in " + clk(Game.ibost_cooldown_left()))


static func boost_text() -> String:
	## The ×2 pill: what a tap starts, or how long is left.
	if Game.ibost_active():
		return "×2 on · " + clk(Game.ibost_left())
	if Game.ibost_ready():
		return "Start ×2 · " + _boost_len()
	return "×2 in " + clk(Game.ibost_cooldown_left())


static func _boost_len() -> String:
	## How long ×2 income lasts, from the game's own number ("4 h"; "4h" on a computer).
	return UI.dur(Game.IBOOST_LEN_S) if Kit.desktop else "%d h" % int(round(Game.IBOOST_LEN_S / 3600.0))


# ---- one-shot buttons -------------------------------------------------------

const ONCE_MS := 450   # a second tap this soon is the same tap (a fast double tap)


static func once(n: Object, ms := ONCE_MS) -> bool:
	## For a button that should act once per tap (buy the next upgrade, merge,
	## start): true for the first tap, false for another within ms, so a fast
	## double tap can't do it twice before the page has redrawn.
	var t := Time.get_ticks_msec()
	if n.has_meta("once_ms") and t - int(n.get_meta("once_ms")) < ms:
		return false
	n.set_meta("once_ms", t)
	return true


static func once_key(n: Object, key: String, ms := ONCE_MS) -> bool:
	## once() for one action of one row: a different row or action is never held back.
	var k := "once_" + key
	var t := Time.get_ticks_msec()
	if n.has_meta(k) and t - int(n.get_meta(k)) < ms:
		return false
	n.set_meta(k, t)
	return true


# ---- price pills (shared by the Business and Items pages) ------------------

static func price_pill(r: Row, text: String, can: bool) -> void:
	## A row's price drawn as a pill: TEXT fill when you can pay, RAISED when
	## not. The pill is only a picture; the whole row stays the one tap target.
	var l := r.value_l
	l.text = text
	var key := "pill|%s" % can
	if l.get_meta("look", "") != key and Kit.desktop:
		# A computer: a small tag with 6 px corners, at the secondary size.
		l.set_meta("look", key)
		l.add_theme_stylebox_override("normal", UI.box(UI.TEXT if can else UI.RAISED, 6, 10, 3))
		l.add_theme_color_override("font_color", UI.INK if can else UI.TEXT)
		l.add_theme_font_override("font", UI.SEMI)
		l.add_theme_font_size_override("font_size", Kit.fs_secondary())
	if l.get_meta("look", "") != key:
		l.set_meta("look", key)
		l.add_theme_stylebox_override("normal", UI.box(UI.TEXT if can else UI.RAISED, 16, 14, 6))
		l.add_theme_color_override("font_color", UI.INK if can else UI.TEXT)
		l.add_theme_font_override("font", UI.SEMI)
		l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)


static func outline(b: Button, fg: Color) -> void:
	## A second action drawn as a 1 px line with no fill, so the one filled
	## button on a screen stays the main action (the shared UI look).
	if Kit.desktop:
		UI.paint_outline(b, fg, 8)   # a computer: the 8 px corners of every control
		return
	UI.paint_outline(b, fg, 24)

static func plain_value(r: Row, text: String, color: Color = UI.SUB) -> void:
	## Back to a plain value (Owned, Done, Sell ...).
	var l := r.value_l
	l.text = text
	var key := "plain|%s" % color.to_html()
	if l.get_meta("look", "") != key:
		l.set_meta("look", key)
		l.remove_theme_stylebox_override("normal")
		l.add_theme_color_override("font_color", color)
		l.add_theme_font_override("font", UI.REG)
		l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
		if Kit.desktop:
			l.add_theme_font_size_override("font_size", Kit.fs_secondary())


# ---- before -> after (what an upgrade changes) --------------------------------

static func change_text(before: float, after: float, unit := " /h", pct := true) -> String:
	## "£2.4K → £3.5K /h (+45%)": what a purchase changes, short enough for a
	## row's sub-line on a phone. Only presentation: the numbers come from the game.
	## A computer writes rates without the space ("/h", see UI.per_h()).
	if Kit.desktop and unit == " /h":
		unit = "/h"
	var s := "%s → %s%s" % [Game.money_short(before), Game.money_short(after), unit]
	if pct and before > 0.0 and absf(after - before) >= before * 0.005:
		var p := (after - before) / before * 100.0
		s += " (%s%d%%)" % ["+" if p >= 0.0 else "−", int(round(absf(p)))]
	return s


static func clk(s: float) -> String:
	## A time left or a length of time: the one computer style ("3h 59m",
	## UI.dur) on a computer, Game.clock's on phones (as it always was).
	return UI.dur(s) if Kit.desktop else Game.clock(s)


static func eta(cost: float) -> String:
	## Roughly how long until you can afford something (Game.eta's words);
	## on a computer its time in the one style ("3h", "4m of tapping"),
	## from the same plan Game.eta reads.
	if not Kit.desktop:
		return Game.eta(cost)
	var plan: Dictionary = Game.afford_plan(cost)
	var s := float(plan["s"])
	if s <= 0.0 or s == INF:
		return ""
	return ("%s of tapping" if bool(plan["tap"]) else "%s") % UI.dur(s)


static func unit_gain(id: String, n: int) -> float:
	## This company's income per hour with n more units (milestones included),
	## from the game's own sum (Game.unit_gain): the game is unchanged.
	return Game.biz_income(id) + Game.unit_gain(id, n)


# ---- desktop (Kit.desktop) ----------------------------------------------------
# The section page on a computer. The header holds the boost, More and New
# (the boost folds into More when the page is narrow, beside the inspector).
# Under it a strip: company income, how many companies, and the best next
# step as the page's one pale button (the quickest payback of all the next
# buys). Then tabs: Companies (a sortable table whose rows each have their
# own buy), Mergers and Head office (their desktop views). Under the table,
# side by side: Income split (each company's share) and Key (what the
# columns and marks mean); neither sells anything. A row opens the company
# in the inspector; right-click offers Open, Buy, Service and Expand.

const DESK_TABS := ["Companies", "Mergers", "Head office"]
const MEDAL := 16.0        # the stage medal before a company's name
const SPLIT_N := 6         # companies with their own line in Income split
const NARROW_HEAD := 820.0 # page width under which the boost button folds into More
const ACT_W := 84.0        # a row's buy button: "Expand"

var _desk := false
var _d_boost_btn: Button
var _d_more: Button
var _d_svc_btn: Button   # 1.11.2: Service all in the header
var _d_new: Button
var _d_strip_panel: DeskPanel
var _d_strip: HBoxContainer
var _d_income: DeskPanel.Stat
var _d_count: DeskPanel.Stat
var _d_next_cap: Label         # the strip's best next step: whose, and its payback
var _d_next_pay: Label
var _d_next_btn: Button
var _d_next_id := ""
var _d_deal: DeskPanel
var _d_deal_l: Label
var _d_tabs: HBoxContainer
var _d_tab_btns: Array = []    # [Button, underline]
var _d_view := 0
var _d_views: Array = [null, null, null]
var _d_panel: DeskPanel        # the companies table
var _d_home: HBoxContainer     # the Companies view
var _d_left: VBoxContainer
var _d_table: DeskTable
var _d_set := ""               # the table's column set: "full", "mid" or "small"
var _d_medals := {}            # id -> the stage medal before its name (the table reuses them)
var _d_detail: Control         # the company open in the inspector; the selection follows it
var _d_empty: VBoxContainer
var _d_first_btn: Button
# Under the table.
var _d_extras: GridContainer
var _d_split_panel: DeskPanel
var _d_split_cap: Label
var _d_split_bar: SplitBar
var _d_split_rows: VBoxContainer
var _d_key_panel: DeskPanel
var _d_act_btns := {}          # id -> its row's buy button (reused)
var _d_held_sort := {}         # id -> its row's sort values, kept while the mouse is over the table
var _d_worn: Array = []        # Game.needs_service(), once per refresh


func _build_desk() -> void:
	_desk = true
	# Header actions: the boost, More, then New (the one filled button).
	_d_boost_btn = DeskUI.button("×2 income", "secondary")
	_d_boost_btn.pressed.connect(_on_boost)
	header_right.add_child(_d_boost_btn)
	_d_svc_btn = DeskUI.button("", "secondary", "Services every company whose upkeep is due (under %d%%), as far as your cash goes" % roundi(Data.SERVICE_AT * 100.0))
	_d_svc_btn.name = "ServiceAll"
	_d_svc_btn.pressed.connect(func():
		Kit.tick()
		_on_service_all())
	header_right.add_child(_d_svc_btn)
	_d_more = Kit.drop_pill("More")
	UI.paint_outline(_d_more, UI.TEXT, 8)
	_d_more.custom_minimum_size = Vector2(88, Kit.ctrl_h())
	_d_more.tooltip_text = "Fill all, Expand all, Mergers, Head office"
	_d_more.pressed.connect(_d_on_more)
	header_right.add_child(_d_more)
	_d_new = DeskUI.button("New company", "secondary", "Open another kind of company")
	_d_new.pressed.connect(func(): push_page.emit(StartBusinessPage.new()))
	header_right.add_child(_d_new)
	resized.connect(_d_fit_head)
	# The strip: company income and how many, then the best next step (the
	# page's one pale button). The boost lives in the header.
	_d_strip_panel = DeskPanel.new()
	body.add_child(_d_strip_panel)
	_d_strip = HBoxContainer.new()
	_d_strip.add_theme_constant_override("separation", 20)
	_d_strip_panel.body.add_child(_d_strip)
	_d_income = _d_stat("Company income", true)
	_d_count = _d_stat("Companies")
	_d_count.size_flags_horizontal = Control.SIZE_FILL
	_d_count.custom_minimum_size.x = 96
	_d_strip.add_child(DeskUI.hairline(true))
	var nx := VBoxContainer.new()
	nx.add_theme_constant_override("separation", 4)
	nx.custom_minimum_size.x = 360   # a button, not a bar: the income keeps the room
	nx.alignment = BoxContainer.ALIGNMENT_CENTER
	_d_strip.add_child(nx)
	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 8)
	nx.add_child(nh)
	_d_next_cap = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	_d_next_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_next_cap.clip_text = true
	_d_next_cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nh.add_child(_d_next_cap)
	_d_next_pay = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	nh.add_child(_d_next_pay)
	_d_next_btn = DeskUI.button("", "primary")
	_d_next_btn.name = "BestNextStep"
	_d_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_next_btn.pressed.connect(func():
		if _d_next_id != "":
			_d_buy_next(_d_next_id))
	nx.add_child(_d_next_btn)
	# A deal waiting quietly (deals never pop up when they're turned off).
	_d_deal = DeskPanel.new("Deal waiting")
	var open_deal := DeskUI.button("Open", "secondary")
	open_deal.pressed.connect(func():
		Kit.tick()
		deal_open.emit())
	_d_deal.header_right.add_child(open_deal)
	_d_deal_l = UI.label("", Kit.fs_body(), UI.SUB_DESK)
	_d_deal_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_deal.body.add_child(_d_deal_l)
	body.add_child(_d_deal)
	# Tabs, then the chosen view.
	_d_tabs = HBoxContainer.new()
	_d_tabs.add_theme_constant_override("separation", 8)
	body.add_child(_d_tabs)
	for i in DESK_TABS.size():
		_d_tabs.add_child(_d_tab(i))
	# The Companies view: the table, then Income split and Key under it.
	_d_home = HBoxContainer.new()
	_d_home.add_theme_constant_override("separation", 16)
	_d_home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_d_home)
	_d_views[0] = _d_home
	_d_left = VBoxContainer.new()
	_d_left.add_theme_constant_override("separation", 16)
	_d_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_home.add_child(_d_left)
	_d_panel = DeskPanel.new("", true)
	_d_left.add_child(_d_panel)
	_d_panel.resized.connect(_d_fit_table)
	# No companies yet: one clear way forward.
	_d_empty = VBoxContainer.new()
	_d_empty.add_theme_constant_override("separation", 12)
	var em := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		em.add_theme_constant_override("margin_" + side, 16)
	em.add_child(_d_empty)
	_d_panel.body.add_child(em)
	var first: Dictionary = Data.BUSINESSES[0]
	_d_empty.add_child(UI.label("No companies yet", Kit.fs_section(), UI.TEXT, true))
	var et := UI.label("The first costs %s." % Game.money_short(float(first["cost"])), Kit.fs_body(), UI.SUB_DESK)
	et.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_empty.add_child(et)
	_d_first_btn = DeskUI.button("Choose a company", "secondary")
	_d_first_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_d_first_btn.pressed.connect(func(): push_page.emit(StartBusinessPage.new()))
	_d_empty.add_child(_d_first_btn)
	_d_build_extras()
	_d_make_table("small")


func _d_stat(cap: String, big := false) -> DeskPanel.Stat:
	if _d_strip.get_child_count() > 0:
		_d_strip.add_child(DeskUI.hairline(true))
	var st := DeskPanel.Stat.new(cap, "", big, Kit.fs_figure() if big else -1)
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_strip.add_child(st)
	return st


func _d_tab(i: int) -> Control:
	var t: Array = desk_tab(DESK_TABS[i], func(): _d_show(i))
	_d_tab_btns.append([t[1], t[2]])
	return t[0]


static func desk_tab(text: String, on_press: Callable) -> Array:
	## One tab on a computer: the words on a row-high target, a 2 px bar under
	## the chosen one (paint_tab). Business and a company's groups share it.
	## Returns [the tab, its button, its bar].
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.custom_minimum_size.y = Kit.row_h()
	b.set_meta("own_hover", true)
	b.add_theme_font_override("font", UI.SEMI)
	b.add_theme_font_size_override("font_size", Kit.fs_body())
	for st in ["normal", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, UI.box(Color(0, 0, 0, 0), 6, 12, 0))
	b.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 6, 12, 0))
	b.add_theme_color_override("font_hover_color", UI.TEXT)
	b.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
	b.pressed.connect(on_press)
	v.add_child(b)
	var bar := ColorRect.new()
	bar.custom_minimum_size.y = 2
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bar)
	return [v, b, bar]


static func paint_tab(b: Button, bar: ColorRect, on: bool) -> void:
	for k in ["font_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, UI.TEXT if on else UI.SUB_DESK)
	bar.color = UI.TEXT if on else Color(0, 0, 0, 0)


func _d_show(i: int) -> void:
	## Shows one tab's view (made the first time it opens).
	if i != _d_view:
		Kit.tick()
	_d_view = i
	if _d_views[i] == null:
		var v: Control = MergersPage.DeskView.new() if i == 1 else HeadOfficePage.DeskView.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(v)
		_d_views[i] = v
	refresh()


func _d_narrow() -> bool:
	## Beside the inspector: the header keeps only More and New.
	return size.x > 0.0 and size.x < NARROW_HEAD


func _d_fit_head() -> void:
	if _d_boost_btn != null:
		_d_boost_btn.visible = Game.companies() > 0 and not _d_narrow()
	if _d_svc_btn != null:
		_d_svc_btn.visible = Game.companies() > 0 and not _d_narrow()   # beside the inspector: the boost and this make way for the title
	if _d_count != null:
		# Beside the inspector the strip keeps income and the next step (the
		# table lists the companies).
		_d_count.visible = not _d_narrow()
		(_d_strip.get_child(_d_count.get_index() - 1) as Control).visible = _d_count.visible


func _d_make_table(set_name: String) -> void:
	## The companies table for this width (columns can't change in place:
	## a new set is a new table, keeping the sort and the selection).
	var key := "inc"
	var asc := false
	var sel = null
	if _d_table != null:
		key = _d_table.sort_key
		asc = _d_table.sort_asc
		sel = _d_table.selected
		for md in _d_medals.values() + _d_act_btns.values():   # the medals and buy buttons move to the new table
			if (md as Control).get_parent() != null:
				(md as Control).get_parent().remove_child(md)
		_d_table.queue_free()
	_d_set = set_name
	var cols := _desk_columns(set_name)
	var has_key := false
	for c in cols:
		has_key = has_key or String(c["key"]) == key
	if not has_key:
		key = "inc"
		asc = false
	_d_table = DeskTable.new(cols, key, asc)
	_d_table.row_height = 44
	_d_table.row_clicked.connect(func(id): _d_open(String(id)))
	_d_table.row_context.connect(func(id, at: Vector2): _d_context(String(id), at))
	_d_panel.body.add_child(_d_table)
	_d_panel.body.move_child(_d_table, 0)
	_d_table.selected = sel
	_d_refresh()


static func _desk_columns(set_name: String) -> Array:
	## Company, then the numbers, then the row's own buy. Narrower pages drop
	## Stage and Payback (the full set only), then Type and Condition (the
	## small set; each is still in the row's tooltip). Every column shares
	## the spare room (the name a little more), so on a wide page the numbers
	## spread evenly instead of leaving a gap after the name.
	var small := set_name == "small"
	var cols: Array = [{"key": "name", "title": "Company", "semibold": true, "min": 110 if small else 150, "ratio": 1.3,
		"tip": "Click to open a company · Right-click for more"}]
	if not small:
		cols.append({"key": "type", "title": "Type", "min": 128, "ratio": 1.0,
			"tip": "Kind of company"})
	if set_name == "full":
		cols.append({"key": "stage", "title": "Stage", "min": 52, "ratio": 0.6, "align": "right", "tip": "Stage of %d. A badge at %s" % [Data.MAX_STAGE, ", ".join(CompanyBadge.STAGES.map(func(v): return str(v)))]})
	cols.append({"key": "units", "title": "Units", "min": 70 if small else 84, "align": "right", "tip": "Units filled of the room this stage has"})
	if not small:
		cols.append({"key": "cond", "title": "Condition", "min": 90, "align": "right",
			"tip": "%d%% is normal pay. Service: up to +%d%% (Well kept), fading. Amber ▼: fading" % [int(round(Data.SERVICE_AT * 100.0)), int(round(Data.WELL_KEPT * 100.0))]})
	cols.append({"key": "inc", "title": "Income/h", "min": 84, "align": "right", "semibold": true, "tip": "What it earns an hour now, every bonus in"})
	cols.append({"key": "next", "title": "Next buy", "min": 90 if small else 112, "ratio": 1.1, "align": "right", "tip": "The next unit, or the expansion once it's full"})
	cols.append({"key": "act", "title": "", "width": ACT_W, "align": "right", "sortable": false, "tip": "Buy it here"})
	if set_name == "full":
		cols.append({"key": "pay", "title": "Payback", "min": 72, "align": "right", "tip": "How long the next buy takes to earn back its price"})
	return cols


static func _set_min(set_name: String) -> float:
	## The narrowest a column set lays out: its columns, the gaps, the row
	## padding and the medal before the name.
	var cols := _desk_columns(set_name)
	var w := 12.0 * float(cols.size() - 1) + 32.0 + MEDAL + 12.0
	for c in cols:
		w += float(c.get("width", c.get("min", 80)))
	return w


func _d_fit_table() -> void:
	## The widest set the panel has room for. Each set needs its own
	## minimum and some room to spare, so a set never holds the panel open
	## at its own width (the page beside the inspector steps down a set).
	var w := _d_panel.size.x
	var want := "small"
	for set_name in ["full", "mid"]:
		if w >= _set_min(set_name) + 40.0:
			want = set_name
			break
	if want != _d_set:
		_d_set = want
		_d_make_table.call_deferred(want)


static func next_buy(id: String) -> Dictionary:
	## The company's next purchase, from the game's own numbers:
	## {what: "unit" | "expand" | "building" | "max", cost, gain (per hour), left}
	if not Game.biz.has(id):
		return {"what": "max", "cost": 0.0, "gain": 0.0, "left": 0.0}
	var s: Dictionary = Game.biz[id]
	var inc := Game.biz_income(id)
	if int(s["units"]) < Game.capacity(id):
		return {"what": "unit", "cost": Game.bulk_cost(id, 1), "gain": unit_gain(id, 1) - inc, "left": 0.0}
	if Game.expanding(id):
		return {"what": "building", "cost": 0.0, "gain": 0.0, "left": Game.expansion_left(id)}
	if int(s["stage"]) < Data.MAX_STAGE:
		return {"what": "expand", "cost": Game.expansion_cost(id), "gain": Game.expand_gain(id), "left": 0.0}
	return {"what": "max", "cost": 0.0, "gain": 0.0, "left": 0.0}


static func payback_text(cost: float, gain: float) -> String:
	## "40 min", "6.5 h", "3.2 d": how long a buy takes to earn back its price.
	if gain <= 0.0 or cost <= 0.0:
		return ""
	var h := cost / gain
	if Kit.desktop:
		return UI.dur(h * 3600.0)   # the one computer style ("21h", "2d 3h")
	if h < 1.0:
		return "%d min" % maxi(1, int(round(h * 60.0)))
	if h < 10.0:
		return "%s h" % str(snappedf(h, 0.1))
	if h < 48.0:
		return "%d h" % int(round(h))
	var d := h / 24.0
	return ("%s d" % str(snappedf(d, 0.1))) if d < 10.0 else ("%d d" % int(round(d)))


static func cond_worn(c: float) -> bool:
	## Below the level where the well-kept bonus is gone: shown in UI.WARN
	## on a computer. A company that was never serviced sits at exactly
	## Data.SERVICE_AT and earns what it always did, so it is never flagged
	## (rewards only: ignoring service costs nothing).
	return c < Data.SERVICE_AT - 0.0005


static func _need_text(cost: float) -> String:
	## "Need £12K more · ~3 h": what's missing for a buy, and how long that takes.
	if Game.cash >= cost:
		return ""
	var wait := eta(cost)
	return "Need %s more" % Game.money_short(cost - Game.cash) + ("" if wait == "" else " · " + wait)


func _d_medal(id: String) -> Control:
	## The stage medal before the name: a fixed slot, so names line up when
	## a company has none yet. (The old picture thumbnails were too small to read.)
	if _d_medals.has(id):
		return _d_medals[id]
	var c := Control.new()
	c.custom_minimum_size = Vector2(MEDAL, MEDAL)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bd := CompanyBadge.new(MEDAL)
	bd.name = "Badge"
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(bd)
	_d_medals[id] = c
	return c


func _d_refresh() -> void:
	if _d_table == null:
		return
	var has := Game.companies() > 0
	# Header.
	_d_fit_head()
	_d_more.visible = has
	_paint_service(_d_svc_btn, has)
	var boost_tip := "Doubles every company's income for %s, then rests %s" % [UI.dur(Game.IBOOST_LEN_S), UI.dur(Game.IBOOST_COOLDOWN_S)]
	if Game.ibost_active():
		_d_boost_btn.text = "×2 on · %s" % clk(Game.ibost_left())
		UI.paint_off(_d_boost_btn, 8)
	elif Game.ibost_ready():
		_d_boost_btn.text = "Start ×2"
		UI.paint_outline(_d_boost_btn, UI.TEXT, 8)
	else:
		_d_boost_btn.text = "×2 in %s" % clk(Game.ibost_cooldown_left())
		UI.paint_off(_d_boost_btn, 8)
	_d_boost_btn.tooltip_text = boost_tip
	# Strip.
	_d_strip_panel.visible = has
	var per_hour := Game.business_per_hour()
	_d_income.set_value(UI.per_h(per_hour))
	var away := int(Game.away_steps()["hours_now"])
	_d_income.tooltip_text = "All companies, per hour, bonuses in\n%s a day · Away: up to %s\n\n%s" % [Game.money_short(per_hour * 24.0), UI.dur(away * 3600.0), _d_income_parts()]
	var building := 0
	var mgrs := 0
	var can_mgr := 0
	for id in Game.biz.keys():
		if Game.expanding(id):
			building += 1
		if Game.has_manager(id):
			mgrs += 1
		if int(Game.biz[id]["stage"]) < Data.MAX_STAGE:
			can_mgr += 1
	_d_count.set_value("%d of %d" % [Game.companies(), Game.businesses().size()])
	_d_count.tooltip_text = (("%d expanding now" % building) if building > 0 else "None expanding now") + "\nManagers: %d of %d%s" % [mgrs, Game.companies(),
		(" (%d could still use one)" % (can_mgr - mgrs)) if can_mgr > mgrs else ""]
	# Deal.
	_d_deal.visible = not Game.deal.is_empty()
	if _d_deal.visible:
		_d_deal.set_title(String(Game.deal.get("title", "Deal")))
		_d_deal_l.text = String(Game.deal.get("text", ""))
	# Tabs: Mergers and Head office say how far along they are.
	_d_tabs.visible = has
	if not has:
		_d_view = 0
	var labels := ["Companies", "Mergers  %d/%d" % [Game.mergers.size(), Data.MERGERS.size()], "Head office  %d/%d" % [Game.upgrades.size(), Data.UPGRADES.size()]]
	for i in _d_tab_btns.size():
		var b: Button = _d_tab_btns[i][0]
		var on := i == _d_view
		b.text = labels[i]
		paint_tab(b, _d_tab_btns[i][1], on)
	for i in _d_views.size():
		if _d_views[i] != null:
			(_d_views[i] as Control).visible = i == _d_view
	_d_fit_shown()
	if _d_view != 0 and _d_views[_d_view] != null:
		_d_views[_d_view].refresh()
		return
	# Companies.
	_d_empty.get_parent().visible = not has
	_d_table.visible = has
	if _d_detail != null and (not is_instance_valid(_d_detail) or not _d_detail.is_inside_tree() or _d_detail.is_queued_for_deletion()):
		_d_detail = null
		_d_table.select(null)
	_d_worn = Game.needs_service()
	var rows: Array = []
	for b in Game.businesses():
		var id: String = b["id"]
		if not Game.owns(id):
			if _d_medals.has(id):   # sold: its medal goes too
				(_d_medals[id] as Control).queue_free()
				_d_medals.erase(id)
			if _d_act_btns.has(id):
				(_d_act_btns[id] as Control).queue_free()
				_d_act_btns.erase(id)
			continue
		rows.append(_d_row(id))
	# The rows hold their order while the mouse is over the table: a buy
	# changes the numbers, and the next click must land on the same company.
	var over := _d_table.is_visible_in_tree() and _d_table.get_global_rect().has_point(_d_table.get_global_mouse_position())
	for r in rows:
		if over and _d_held_sort.has(r["id"]):
			r["sort"] = _d_held_sort[r["id"]]
		else:
			_d_held_sort[r["id"]] = r["sort"]
	_d_table.set_rows(rows)
	if has:
		_d_refresh_extras()


func _d_row(id: String) -> Dictionary:
	var s: Dictionary = Game.biz[id]
	var b := Data.business(id)
	var stage := int(s["stage"])
	var units := int(s["units"])
	var cap := Game.capacity(id)
	var inc := Game.biz_income(id)
	var cond := Game.condition(id)
	var bonus := int(round(Data.WELL_KEPT * Game.well_kept(id) * 100.0))
	var unit_word := "units"   # one word everywhere (a3 M14)
	var nb := next_buy(id)
	var md := _d_medal(id)
	(md.get_node("Badge") as CompanyBadge).set_stage(stage)
	var units_t := "%d / %d" % [units, cap]
	var next_t := ""
	var next_sort := 0.0
	var pay_t := ""
	var pay_sort := INF
	var can := false
	var tip_next := ""
	match String(nb["what"]):
		"unit":
			can = Game.cash >= float(nb["cost"])
			next_t = Game.money_short(float(nb["cost"]))
			next_sort = float(nb["cost"])
			pay_t = payback_text(float(nb["cost"]), float(nb["gain"]))
			tip_next = "Next unit %s adds %s" % [Game.money_short(float(nb["cost"])), UI.per_h(float(nb["gain"]))]
		"expand":
			can = Game.cash >= float(nb["cost"])
			next_t = Game.money_short(float(nb["cost"]))
			next_sort = float(nb["cost"])
			pay_t = payback_text(float(nb["cost"]), float(nb["gain"]))
			tip_next = "Expand to stage %d for %s: +%s at once" % [stage + 1, Game.money_short(float(nb["cost"])), UI.per_h(float(nb["gain"]))]
		"building":
			units_t = "Building"
			next_t = clk(float(nb["left"]))
			next_sort = -1.0
			tip_next = "Expanding to stage %d · %s left" % [stage + 1, clk(float(nb["left"]))]
		_:
			next_t = "Max"
			next_sort = -2.0
			tip_next = "Fully expanded"
	if pay_t != "":
		pay_sort = float(nb["cost"]) / float(nb["gain"])
		tip_next += ", paid back in " + pay_t
	if not can and String(nb["what"]) in ["unit", "expand"]:
		tip_next += "\n" + _need_text(float(nb["cost"]))
	# Condition: quiet unless it means something. The well-kept bonus shows
	# when there is one; a company you've serviced whose bonus is fading
	# (Game.needs_service, the same list Earn's Service button uses) is
	# marked ▼. Never serviced is never flagged (ignoring it costs nothing).
	var fading := _d_worn.has(id)
	var cond_t := "%d%%" % int(round(cond * 100.0))
	var cond_col := UI.SUB_DESK
	if fading:
		cond_t = "▼ " + cond_t
	if cond_worn(cond) or fading:
		cond_col = UI.WARN   # a serviced company's bonus is fading: a service would pay
	elif bonus > 0:
		cond_col = UI.TEXT
	var notes: Array = []
	if Game.merger_mult(id) > 1.0:
		notes.append("Merger ×%s" % str(snappedf(Game.merger_mult(id), 0.1)))
	if Game.has_manager(id):
		notes.append("Manager " + ("on" if Game.manager_on(id) else "off"))
	var tier := CompanyBadge.tier_for(stage)
	var medal_t := (" · %s" % String(CompanyBadge.NAMES[tier])) if tier >= 0 else ""
	var cond_line := "Condition %d%%" % int(round(cond * 100.0)) + ((" · Well kept +%d%%" % bonus) if bonus > 0 else "") + (", fading: service it" if fading else "")
	var all := Game.business_per_hour()
	var share_t := (" (%d%% of company income)" % int(round(inc / all * 100.0))) if all > 0.0 else ""
	var tip := "%s (%s) · Stage %d of %d%s · %d/%d %s\n%s%s · %s\n%s" % [String(s["name"]), String(b["name"]), stage, Data.MAX_STAGE, medal_t, units, cap, unit_word,
		UI.per_h(inc), share_t, cond_line, tip_next]
	if not notes.is_empty():
		tip += "\n" + " · ".join(notes)
	tip += "\nRight-click to buy, service or expand"
	var kind := String(b["name"])
	return {"id": id, "lead": md, "tip": tip,
		"cells": {"name": String(s["name"]), "type": kind, "stage": str(stage), "units": units_t, "cond": cond_t,
			"inc": Game.money_short(inc), "next": next_t, "act": _d_act(id, nb, can), "pay": pay_t},
		"sort": {"stage": stage, "units": float(stage) + float(units) / float(maxi(cap, 1)), "cond": cond, "inc": inc, "next": next_sort, "pay": pay_sort},
		"colors": {"type": UI.SUB_DESK, "cond": cond_col, "next": UI.TEXT if can else UI.SUB_DESK, "pay": UI.SUB_DESK,
			"units": UI.SUB_DESK if String(nb["what"]) == "building" else UI.TEXT}}


func _d_act(id: String, nb: Dictionary, can: bool):
	## The row's own buy: "Buy" for the next unit, "Expand" once it's full
	## (the price is the Next buy beside it). Building or fully expanded:
	## no button, the Next buy cell says why.
	var what := String(nb["what"])
	if not what in ["unit", "expand"]:
		if _d_act_btns.has(id):
			var gone: Button = _d_act_btns[id]
			if gone.get_parent() != null:
				gone.get_parent().remove_child(gone)
			gone.queue_free()
			_d_act_btns.erase(id)
		return ""
	var btn: Button = _d_act_btns.get(id)
	if btn == null:
		btn = DeskUI.button("", "secondary")
		btn.name = "RowBuy"
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.custom_minimum_size = Vector2(ACT_W, 30)
		btn.pressed.connect(func(): _d_buy_next(id))
		_d_act_btns[id] = btn
	var t := "Buy" if what == "unit" else "Expand"
	if btn.text != t:
		btn.text = t
	PriceChip.paint(btn, PriceChip.state(can), false)   # one chip look for Buy and Expand alike
	var cost := float(nb["cost"])
	var does := ("Buy 1 %s for %s: +%s" % ["unit", Game.money_short(cost), UI.per_h(float(nb["gain"]))]) if what == "unit" \
		else ("Expand to stage %d for %s: +%s once built" % [int(Game.biz[id]["stage"]) + 1, Game.money_short(cost), UI.per_h(float(nb["gain"]))])
	btn.tooltip_text = does + ("" if can else "\n" + _need_text(cost))
	return btn


func _d_income_parts() -> String:
	## How company income sits in all income (the status bar's figure):
	## companies + share dividends + property rent, from the game's own sums.
	var parts: Dictionary = Game._income_parts
	var lines: Array = ["Companies %s" % UI.per_h(float(parts.get("biz", 0.0)))]
	if float(parts.get("div", 0.0)) > 0.0:
		lines.append("Share dividends %s" % UI.per_h(float(parts.get("div", 0.0))))
	if float(parts.get("rent", 0.0)) > 0.0:
		lines.append("Property rent %s" % UI.per_h(float(parts.get("rent", 0.0))))
	lines.append("All income %s (the status bar)" % UI.per_h(Game.income_per_hour))
	return "\n".join(lines)


# ---- under the table: where the income comes from, and the key ------------------

func _d_build_extras() -> void:
	## Under the table, side by side when there is room: Income split (one
	## bar, each company's share of company income) and Key (what Condition,
	## the medals and the units mean). Neither sells anything: the table's
	## rows and the strip's best next step are the only buys on the page.
	_d_extras = GridContainer.new()
	_d_extras.columns = 2
	_d_extras.add_theme_constant_override("h_separation", 16)
	_d_extras.add_theme_constant_override("v_separation", 16)
	_d_extras.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_left.add_child(_d_extras)
	_d_home.resized.connect(_d_fit_extras, CONNECT_DEFERRED)   # never move children mid-sort
	# A tall window: company income over the past week fills the foot (a4 #7).
	_d_left.add_child(SpareChart.new(self, 2, "All income · past 7 days", 7.0 * 86400.0))
	# Income split: one bar, then a line per company (the biggest first).
	_d_split_panel = DeskPanel.new("Income split", true)
	_d_split_cap = DeskUI.caption("")
	_d_split_panel.header_right.add_child(_d_split_cap)
	var sm := MarginContainer.new()
	for side in ["left", "right"]:
		sm.add_theme_constant_override("margin_" + side, 16)
	sm.add_theme_constant_override("margin_bottom", 14)
	_d_split_panel.body.add_child(sm)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 14)
	sm.add_child(sv)
	_d_split_bar = SplitBar.new()
	sv.add_child(_d_split_bar)
	_d_split_rows = VBoxContainer.new()
	_d_split_rows.add_theme_constant_override("separation", 10)
	sv.add_child(_d_split_rows)
	# Key: the table's words and marks, in plain words.
	_d_key_panel = DeskPanel.new("Key", true)
	var km := MarginContainer.new()
	for side in ["left", "right"]:
		km.add_theme_constant_override("margin_" + side, 16)
	km.add_theme_constant_override("margin_bottom", 14)
	_d_key_panel.body.add_child(km)
	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 10)
	km.add_child(kv)
	var bonus := int(round(Data.WELL_KEPT * 100.0))
	var base := int(round(Data.SERVICE_AT * 100.0))
	# Only the marks: the columns explain themselves in their tooltips.
	var warn := UI.label("▼ Fading", Kit.fs_secondary(), UI.WARN, true)
	var wl := _d_key_line(warn, "", "Well kept bonus: service it")
	wl.tooltip_text = "%d%% is normal pay. Service: up to +%d%% (Well kept), fading" % [base, bonus]
	kv.add_child(wl)
	var medals := HBoxContainer.new()
	medals.add_theme_constant_override("separation", 4)
	for i in CompanyBadge.STAGES.size():
		var bd := CompanyBadge.new(16.0)
		bd.set_stage(int(CompanyBadge.STAGES[i]))
		bd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		medals.add_child(bd)
	var tiers: Array = []
	for i in CompanyBadge.STAGES.size():
		tiers.append(str(int(CompanyBadge.STAGES[i])))
	kv.add_child(_d_key_line(medals, "", "Badges at stage " + (", ".join(tiers.slice(0, tiers.size() - 1)) + " and " if tiers.size() > 1 else "") + String(tiers[-1])))
	for p in [_d_split_panel, _d_key_panel]:
		(p as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(p as Control).size_flags_vertical = Control.SIZE_FILL
		_d_extras.add_child(p)


func _d_key_line(mark: Control, word: String, text: String) -> Control:
	## One line of the key: a mark or a word in a fixed slot, then what it means.
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var slot := HBoxContainer.new()
	slot.custom_minimum_size = Vector2(84, 20)
	slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # level with the first line of a wrapped meaning
	h.add_child(slot)
	if mark != null:
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.add_child(mark)
	else:
		slot.add_child(UI.label(word, Kit.fs_secondary(), UI.TEXT, true))
	var l := UI.label(text, Kit.fs_secondary(), UI.SUB_DESK)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


func _d_fit_extras() -> void:
	## Two across from 800 wide, else one above the other (beside the
	## inspector on a small window).
	var w := _d_home.size.x
	var cols := 2 if w >= 800.0 else 1
	if _d_extras.columns != cols:
		_d_extras.columns = cols
	_d_fit_shown()


func _d_fit_shown() -> void:
	_d_extras.visible = Game.companies() > 0


func _d_refresh_extras() -> void:
	_d_refresh_hero()
	_d_refresh_split()


func _d_picks() -> Array:
	## Every company's next buy, quickest payback first: [hours, id, next buy].
	var picks: Array = []
	for id in Game.biz.keys():
		var nb := next_buy(String(id))
		if String(nb["what"]) in ["unit", "expand"] and float(nb["gain"]) > 0.0 and float(nb["cost"]) > 0.0:
			picks.append([float(nb["cost"]) / float(nb["gain"]), String(id), nb])
	picks.sort_custom(func(a, b): return float(a[0]) < float(b[0]) if float(a[0]) != float(b[0]) else String(a[1]) < String(b[1]))
	return picks


func _d_refresh_hero() -> void:
	_d_refresh_next(_d_picks())


func _d_refresh_split() -> void:
	## Each company's share of company income, biggest first. The bar's
	## shades are TEXT at falling strengths (red stays for the sun).
	var all := Game.business_per_hour()
	var parts: Array = []   # [income, id]
	for id in Game.biz.keys():
		parts.append([Game.biz_income(String(id)), String(id)])
	parts.sort_custom(func(a, b): return float(a[0]) > float(b[0]) if float(a[0]) != float(b[0]) else String(a[1]) < String(b[1]))
	var n := mini(parts.size(), SPLIT_N)
	var segs: Array = []   # [share, colour]
	var rest := 0.0
	for i in parts.size():
		if i < n:
			segs.append([float(parts[i][0]) / all if all > 0.0 else 0.0, split_col(i)])
		else:
			rest += float(parts[i][0])
	if rest > 0.0 and all > 0.0:
		segs.append([rest / all, split_col(SPLIT_N)])
	_d_split_bar.set_parts(segs)
	_d_split_cap.text = UI.per_h(all)
	var lines := n + (1 if rest > 0.0 else 0)
	while _d_split_rows.get_child_count() < lines:
		_d_split_rows.add_child(SplitRow.new())
	for i in _d_split_rows.get_child_count():
		var r: SplitRow = _d_split_rows.get_child(i)
		r.visible = i < lines
		if not r.visible:
			continue
		if i < n:
			var id: String = parts[i][1]
			var v := float(parts[i][0])
			r.fill(split_col(i), String(Game.biz[id]["name"]), String(Data.business(id)["name"]),
				"%d%%" % int(round(v / all * 100.0)) if all > 0.0 else "0%", UI.per_h(v))
		else:
			r.fill(split_col(SPLIT_N), "%d more" % (parts.size() - n), "", "%d%%" % int(round(rest / all * 100.0)), UI.per_h(rest))
	_d_split_panel.tooltip_text = "How company income splits between your companies, every bonus in"


func _d_refresh_next(picks: Array) -> void:
	## The strip's best next step: the quickest payback of every company's
	## next buy (the same sum as the table's Next buy). It holds
	## still while the mouse is on it, so a click never buys for another company.
	var held := _d_next_btn.is_visible_in_tree() and _d_next_btn.get_global_rect().has_point(_d_next_btn.get_global_mouse_position())
	var pick: Array = []
	for pk in picks:
		if held and String(pk[1]) == _d_next_id:
			pick = pk
			break
	if pick.is_empty() and not picks.is_empty() and not (held and _d_next_id != ""):
		pick = picks[0]
	var box: Control = _d_next_btn.get_parent()
	box.visible = not pick.is_empty()
	if pick.is_empty():
		_d_next_id = ""
		return
	var id: String = pick[1]
	var nb: Dictionary = pick[2]
	_d_next_id = id
	var cost := float(nb["cost"])
	var unit := String(nb["what"]) == "unit"
	var stage := int(Game.biz[id]["stage"])
	var can := Game.cash >= cost
	_d_next_cap.text = String(Game.biz[id]["name"])
	_d_next_pay.text = "Pays back in " + payback_text(cost, float(nb["gain"]))
	var t := ("Buy 1 %s · %s" % ["unit", Game.money_short(cost)]) if unit \
		else ("Expand to stage %d · %s" % [stage + 1, Game.money_short(cost)])
	if _d_next_btn.text != t:
		_d_next_btn.text = t
	Plain.desk_enabled(_d_next_btn, can, true)
	_d_next_btn.tooltip_text = "Best next step · %s: +%s%s" % [String(Game.biz[id]["name"]), UI.per_h(float(nb["gain"])), "" if can else "\n" + _need_text(cost)]


func _d_buy_next(id: String) -> void:
	## A row's buy button and the strip's: whatever the company's next buy is now.
	if not Game.owns(id):
		return
	var nb := next_buy(id)
	var cost := float(nb["cost"])
	if Game.cash < cost:
		Kit.toast(_need_text(cost))
		return
	match String(nb["what"]):
		"unit":
			_d_buy_unit(id)   # a repeatable spend: every click buys, as taps do on the phone
		"expand":
			if once_key(_d_table, "expand_" + id):   # a double click starts it once; other rows are unaffected
				_d_expand(id)


static func split_col(i: int) -> Color:
	## The i-th company's shade in Income split: TEXT, then fainter steps.
	return Color(UI.TEXT, clampf(0.92 - 0.14 * float(i), 0.2, 0.92))


class SplitBar extends Control:
	## One bar cut into each company's share (2 px gaps, rounded ends).
	var _parts: Array = []   # [share, colour]

	func _init() -> void:
		custom_minimum_size.y = 14
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func set_parts(p: Array) -> void:
		if p == _parts:
			return
		_parts = p
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := StyleBoxFlat.new()
		bg.bg_color = UI.TRACK
		bg.set_corner_radius_all(4)
		draw_style_box(bg, r)
		var x := 0.0
		for i in _parts.size():
			var w := floorf(size.x * float(_parts[i][0]))
			if w < 1.0:
				continue
			var sb := StyleBoxFlat.new()
			sb.bg_color = _parts[i][1]
			sb.corner_radius_top_left = 4 if i == 0 else 0
			sb.corner_radius_bottom_left = 4 if i == 0 else 0
			var last := i == _parts.size() - 1
			sb.corner_radius_top_right = 4 if last else 0
			sb.corner_radius_bottom_right = 4 if last else 0
			draw_style_box(sb, Rect2(x, 0.0, maxf(1.0, w - (0.0 if last else 2.0)), size.y))
			x += w


class SplitRow extends HBoxContainer:
	## One company in Income split: its shade, name and type, share, income.
	var _dot: ColorRect
	var _name: Label
	var _type: Label
	var _pct: Label
	var _inc: Label

	func _init() -> void:
		add_theme_constant_override("separation", 10)
		_dot = ColorRect.new()
		_dot.custom_minimum_size = Vector2(10, 10)
		_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(_dot)
		_name = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
		add_child(_name)
		_type = UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
		_type.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_type.clip_text = true
		_type.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(_type)
		_pct = UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
		_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_pct.custom_minimum_size.x = 44
		add_child(_pct)
		_inc = UI.label("", Kit.fs_secondary(), UI.TEXT)
		_inc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_inc.custom_minimum_size.x = 76
		add_child(_inc)

	func fill(c: Color, nm: String, kind: String, pct: String, inc: String) -> void:
		_dot.color = c
		_name.text = nm
		_type.text = kind
		_pct.text = pct
		_inc.text = inc


func _d_open(id: String) -> void:
	## The company in the inspector (a new pick replaces what it shows).
	if not Game.owns(id):
		return
	Kit.tick()
	_d_detail = BusinessDetail.new(id)
	push_page.emit(_d_detail)
	_d_table.select(id)


func _d_buy_unit(id: String) -> bool:
	## One unit, with the milestone fanfare the phone gives.
	var m0 := Game.milestone_mult(id)
	if Game.buy_units(id, 1) <= 0:
		return false
	Kit.haptic("light")
	if Game.milestone_mult(id) > m0 + 0.0001:
		Kit.sound("fanfare")
		Kit.toast("%s · Income ×%s" % [String(Game.biz[id]["name"]), str(snappedf(Game.milestone_mult(id) / m0, 0.01))], true)
	else:
		Kit.sound("buy")
	Game.flush_changes()
	return true


func _d_expand(id: String) -> bool:
	var stage := int(Game.biz[id]["stage"])
	if not Game.start_expansion(id):
		return false
	Kit.haptic("success")
	Kit.toast("Expanding to stage %d" % (stage + 1), true)
	Game.flush_changes()
	return true


func _d_context(id: String, at: Vector2) -> void:
	## Right-click on a company: Open, and its quick buys, each with its
	## price or the reason it can't be done.
	if not Game.owns(id):
		return
	var s: Dictionary = Game.biz[id]
	var items: Array = [{"text": "Open", "call": func(): _d_open(id)}, {"sep": true}]
	# One unit.
	var room := Game.capacity(id) - int(s["units"])
	var uc := Game.bulk_cost(id, 1)
	var u_tip := ""
	if room <= 0:
		u_tip = "Full: expand it for more room"
	elif Game.cash < uc:
		u_tip = _need_text(uc)
	items.append({"text": ("Buy 1 unit · " + Game.money_short(uc)) if room > 0 else "Buy 1 unit · Full",
		"disabled": u_tip != "", "tip": u_tip, "call": func(): _d_buy_unit(id)})
	# Service.
	var sc := Game.service_cost(id)
	var cond := Game.condition(id)
	var svc_tip := ""
	if cond >= 0.995:
		svc_tip = "Condition is 100%"
	elif Game.cash < sc:
		svc_tip = _need_text(sc)
	items.append({"text": ("Service · " + Game.money_short(sc)) if cond < 0.995 else "Service · 100%",
		"disabled": svc_tip != "", "tip": svc_tip, "call": func():
			var before := Game.condition(id)
			if Game.service(id):
				Kit.haptic("success")
				Kit.toast("Serviced: back to 100%% (was %d%%)" % int(before * 100.0))
				Game.flush_changes()})
	# Expand.
	var stage := int(s["stage"])
	var ec := Game.expansion_cost(id)
	var ex_t := "Expand · " + Game.money_short(ec)
	var ex_tip := ""
	if stage >= Data.MAX_STAGE:
		ex_t = "Expand · Fully expanded"
		ex_tip = "Stage %d is the last" % Data.MAX_STAGE
	elif Game.expanding(id):
		ex_t = "Expanding · %s left" % clk(Game.expansion_left(id))
		ex_tip = "One expansion at a time"
	elif Game.cash < ec:
		ex_tip = _need_text(ec)
	items.append({"text": ex_t, "disabled": ex_tip != "", "tip": ex_tip, "call": func(): _d_expand(id)})
	ContextMenu.open(at, items, 230.0)


func _d_on_more() -> void:
	## More: the boost when the header has no room for it, the bulk buys,
	## then the two other tabs.
	Kit.tick()
	var fill := _fill_plan()
	var ex := _expand_plan()
	var items: Array = []
	if _d_narrow():
		var can_start := Game.ibost_ready() and not Game.ibost_active()
		items.append({"text": _d_boost_btn.text, "disabled": not can_start, "tip": _d_boost_btn.tooltip_text, "call": _on_boost})
		items.append({"sep": true})
	items.append_array([
		{"text": ("Fill all · %d for %s" % [fill[0], Game.money_short(float(fill[1]))]) if int(fill[0]) > 0 else "Fill all", "disabled": int(fill[0]) == 0,
			"tip": "Buys units, cheapest first, while cash lasts" if int(fill[0]) > 0 else "No room, or not enough cash for a unit", "call": _on_fill},
		{"text": ("Expand all · %d for %s" % [ex[0], Game.money_short(float(ex[1]))]) if int(ex[0]) > 0 else "Expand all", "disabled": int(ex[0]) == 0,
			"tip": "Starts every expansion the cash covers, cheapest first" if int(ex[0]) > 0 else "Nothing to expand that cash covers", "call": _on_expand_all},
		{"sep": true},
		{"text": "Mergers", "call": func(): _d_show(1)},
		{"text": "Head office", "call": func(): _d_show(2)},
		{"text": "Compare", "tip": ComparePage.status_line(), "call": func(): push_page.emit(ComparePage.new())},
	])
	if Game.mega_open():   # C3
		items.append({"text": "Megaprojects", "tip": MegaPage.status_line(), "call": func(): push_page.emit(MegaPage.new())})
	var r := _d_more.get_global_rect()
	ContextMenu.open(Vector2(r.end.x - 250.0, r.end.y + 4.0), items, 250.0)


class BizCard extends Button:
	## One compact row: picture, name and status, income, and a thin bar
	## (units filled, or time left on an expansion). "Can expand" under the
	## income says when a bigger step is ready; "Well kept" shows the bonus.
	const ART_W := 72.0
	const ART_H := 56.0
	const TALL_H := 104.0   # three lines on a very narrow card
	var id := ""
	var _scene: Art.Scene
	var _name: Label
	var _status: Label
	var _income: Label
	var _hint: Label
	var _track: ColorRect
	var _fill: ColorRect
	var _bar_tw: Tween
	var _badge: CompanyBadge

	func _init(biz_id: String) -> void:
		id = biz_id
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 84)
		var bg := UI.box(UI.PANEL, 16)
		for st in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(st, bg)
		var b := Data.business(id)
		_scene = Art.Scene.new(b["kind"], 8.0)
		_scene.seed_id = id
		_scene.muted = true
		add_child(_scene)
		_name = UI.label("", UI.FS_BODY, UI.TEXT, true)
		_name.clip_text = true
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_status = UI.label("", UI.FS_CAPTION, UI.sub())
		_income = UI.label("", UI.FS_BODY, UI.TEXT, true)
		_income.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_hint = UI.label("", UI.FS_CAPTION, UI.TEXT, true)
		_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_track = ColorRect.new()
		_track.color = UI.TRACK
		_fill = ColorRect.new()
		_fill.color = UI.TEXT
		for n in [_name, _status, _income, _hint, _track, _fill]:
			(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(n)
		# 1.3: bronze / silver / gold medal on the picture's corner by stage.
		_badge = CompanyBadge.new(20.0)
		add_child(_badge)
		resized.connect(_layout)

	func _layout() -> void:
		_scene.position = Vector2(12, (size.y - ART_H) / 2.0)
		_scene.size = Vector2(ART_W, ART_H)
		_badge.position = _scene.position + Vector2(ART_W - 22.0, ART_H - 22.0)   # inside the picture's corner, 2 px in
		_badge.size = Vector2(20, 20)
		var x := ART_W + 26.0
		var right := size.x - 16.0
		_income.size = Vector2(110, 24)
		_income.position = Vector2(right - 110, 16)
		_name.position = Vector2(x, 16)
		_name.size = Vector2(maxf(40.0, right - 116 - x), 24)
		_status.position = Vector2(x, 42)
		_hint.size = Vector2(110, 18)
		_hint.position = Vector2(right - 110, 43)
		_track.position = Vector2(x, size.y - 16)
		_track.size = Vector2(right - x, 3)
		_fill.position = _track.position
		_fit_key = ""   # positions were reset: fit the name again
		refresh()

	var _fit_key := ""
	var _st_key := ""
	var _st_short := false

	func refresh() -> void:
		if not Game.biz.has(id):
			return
		var s: Dictionary = Game.biz[id]
		_name.text = s["name"]
		_income.text = Game.money_short(Game.biz_income(id)) + " /h"
		_scene.lit = 1 + int(s["stage"]) / 4
		_badge.set_stage(int(s["stage"]))
		var cap := Game.capacity(id)
		var units := int(s["units"])
		var frac := float(units) / float(maxi(1, cap))
		var unit_word := "units"   # one word everywhere (a3 M14)
		if Game.expanding(id):
			_status.text = "Expanding · %s" % BusinessPage.clk(Game.expansion_left(id))
			frac = 1.0 - Game.expansion_left(id) / maxf(1.0, Game.expansion_seconds(id))
			_hint.text = ""
		elif units >= cap and int(s["stage"]) < Data.MAX_STAGE:
			_status.text = "Stage %d · Full" % s["stage"]
			_hint.text = "Can expand" if Game.can_expand(id) else ""
		elif units >= cap:
			_status.text = "Stage %d · Max" % s["stage"]
			_hint.text = ""
		else:
			_status.text = "Stage %d · %d/%d %s" % [s["stage"], units, cap, unit_word]
			_hint.text = ""   # the bar already says there's room; words only for bigger news
		if _hint.text == "":
			_hint.text = Game.demand_tag(id)   # 1.12.x: in demand or quiet for these few hours
		if _hint.text == "" and Game.well_kept(id) > 0.0:
			_hint.text = "Well kept +%d%%" % int(round(Data.WELL_KEPT * Game.well_kept(id) * 100.0))   # 1.3: a reward, never a warning
		# The bar glides to its new length instead of jumping.
		var want := _track.size.x * clampf(frac, 0.0, 1.0)
		_fill.size.y = 3
		if absf(_fill.size.x - want) > 1.5 and is_visible_in_tree():
			if _bar_tw != null and _bar_tw.is_valid():
				_bar_tw.kill()
			_bar_tw = create_tween()
			_bar_tw.tween_property(_fill, "size:x", want, Motion.d(0.35)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			_fill.size.x = want
		# 1.11.4 (visual QA, 320 dp): the status and the Well kept hint share
		# a line; when both don't fit, the status drops its "units" word.
		if _hint.text != "" and _status.text.ends_with(" " + unit_word) and size.x > 1.0:
			var sk := "%s|%s|%d" % [_status.text, _hint.text, int(size.x)]
			if sk != _st_key:   # measured only when the words or the width change
				_st_key = sk
				var cf := _status.get_theme_font("font")
				var cs := _status.get_theme_font_size("font_size")
				var need := cf.get_string_size(_status.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x + cf.get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x + 12.0
				_st_short = need > size.x - 16.0 - (ART_W + 26.0)
			if _st_short:
				_status.text = _status.text.trim_suffix(" " + unit_word)
		# Name gets all the room the income doesn't need.
		# Measuring text is slow: only when the income text or width changed.
		var key := "%s|%s|%d" % [_income.text, _name.text, int(size.x)]
		if key != _fit_key:
			_fit_key = key
			var f := _income.get_theme_font("font")
			var iw := f.get_string_size(_income.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			var x := ART_W + 26.0
			var room := size.x - 16.0 - iw - 12.0 - x
			# A very narrow card (a fold's cover): the name gets its own line
			# and the income and hint go on a third, so nothing is cut off.
			var tall := size.x > 1.0 and f.get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x > room
			custom_minimum_size.y = TALL_H if tall else 84.0
			_name.size.x = (size.x - 16.0 - x) if tall else maxf(40.0, room)
			_name.position.y = 12.0 if tall else 16.0
			_status.position.y = 38.0 if tall else 42.0
			_income.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if tall else HORIZONTAL_ALIGNMENT_RIGHT
			_income.position = Vector2(x, 60.0) if tall else Vector2(size.x - 16.0 - 110.0, 16.0)
			_hint.position.y = 63.0 if tall else 43.0


# ---- Service all (1.11.2) -----------------------------------------------------------
# The same as Earn's: Game.service_all() services every company that needs it
# (Game.needs_service) as far as cash goes; the price shown is
# Game.service_all_cost(), what that costs. On a phone it comes up over the
# companies as soon as one needs it and goes when none does; a computer keeps
# it in the header, greyed (the owner serviced one by one).

static func service_text() -> String:
	if Game.needs_service().is_empty():
		return "All serviced"
	return "Service all · " + Game.money_short(Game.service_all_cost())


func _paint_service(b: Button, has: bool) -> void:
	if b == null:
		return
	if b != _d_svc_btn:
		# A phone shows it only when a company needs it: "All serviced" was a
		# dead button over the companies. (A computer: _d_fit_head() decides.)
		b.visible = has and not Game.needs_service().is_empty()
	if not has:
		return
	var due := not Game.needs_service().is_empty()
	var t := service_text()
	if b.text != t:
		b.text = t
	b.disabled = not due
	b.modulate.a = 1.0 if due else 0.5


func _on_service_all() -> void:
	if Game.needs_service().is_empty():
		return
	var due := Game.needs_service().size()
	var n := Game.service_all()
	var short := maxf(0.0, Game.service_all_cost() - Game.cash)   # D12: what the rest would still need
	if n > 0:
		Kit.haptic("success")
		if n < due and short > 0.0:
			Kit.toast("Serviced %d of %d · need %s more" % [n, due, Game.money_short(short)])
		else:
			Kit.toast("Serviced %d compan%s" % [n, "y" if n == 1 else "ies"])
		Game.flush_changes()
	else:
		Kit.toast("Serviced 0 of %d · need %s more" % [due, Game.money_short(short)] if short > 0.0 else "Not enough cash")
	refresh()
