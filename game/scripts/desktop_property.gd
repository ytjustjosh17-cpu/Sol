class_name DeskProperty
extends InvestPage
## A computer's Property section (InvestPage.desk_section("property")), built
## only with Kit.desktop.
##
## Reading order: the figures; your homes as picture cards (rent, worth, the
## next upgrade on a button); beside them the one to buy next, with its
## picture and the page's one main action (Buy), and the upgrades still to
## do; under them every property as a table. A click on a table row shows it
## in the "next to buy" card; a double click or a card opens its page in the
## inspector. The cards' scenes use the quiet sun, so the page keeps one red
## sun: the one on the card you could buy.
##
## E1 (economy, 1.4) slots: _extra_stats() adds figures to the summary and
## _card_line(i) a line on a home's card (tenants, value growth). Both read
## Game functions only when the game has them (Game.has_method).

var _sum_p: DeskPanel
var _tabs: Plain.DeskTabs   # Buy | My properties
var _extra_nodes: Array = []
var _split: BoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _homes_p: DeskPanel
var _grid: GridContainer
var _cards := {}          # property index -> HomeCard
var _empty_l: Label
var _next_p: DeskPanel
var _n_scene: Art.Scene
var _n_name: Label
var _n_place: Label
var _n_figs: Array = []
var _n_buy: Button
var _n_more: Button
var _n_note: Label
var _n_i := -1            # the property in the "next to buy" card
var _n_pinned := false    # picked in the table (else the game's own pick)
var _list_p: DeskPanel
var _cols2 := -1
var _list_w := -1.0
var _grid_w := -1.0

const SIDE_W := 400.0
const SIDE_WIDE := 460.0
const TWO_MIN := 1000.0
const CARD_MIN := 240.0


func _init() -> void:
	super()
	title = "Property"
	_seg = null


func _fit_column() -> void:
	if Kit.desktop:
		Plain.desk_fit(self)
		_arrange()
		return
	super()


func _build_desk() -> void:
	Game.unlock_seen("property")   # C1: looked at, so no more New
	_seg = Plain.DeskTabs.new(["x"])   # never shown; the base page's refresh() needs one
	_seg.select(0)
	_seg.visible = false
	add_child(_seg)   # 1.11.2: in the tree (hidden), so it goes with the page: it was 3 orphan nodes
	visibility_changed.connect(func():
		if is_visible_in_tree():
			_dk_frozen.clear())
	# ---- the figures ----
	_sum_p = DeskPanel.new("")
	body.add_child(_sum_p)
	var sb := VBoxContainer.new()
	_sum_p.body.add_child(sb)
	_dk_stats = Plain.desk_stats(sb, [["", "", true], ["", ""], ["", ""], ["", ""], ["", ""]], 5)
	_dk_hint = UI.label("Rent pays every hour.", Kit.fs_caption(), Plain.sub_col())
	_dk_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sum_p.body.add_child(_dk_hint)
	_hint = _dk_hint
	# ---- Buy | My properties: what you could buy, or what you own and can improve ----
	_tabs = Plain.DeskTabs.new(["Buy", "My properties"])
	_tabs.name = "PropTabs"
	_tabs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_tabs.changed.connect(func(_i: int):
		_dk_frozen.clear()
		refresh())
	body.add_child(_tabs)
	# ---- columns ----
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 16)
	body.add_child(_split)
	_left = Plain.desk_col(16)
	_split.add_child(_left)
	_right = Plain.desk_col(16)
	_split.add_child(_right)
	# Your homes.
	_homes_p = DeskPanel.new("Your homes")
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_homes_p.body.add_child(_grid)
	_empty_l = UI.label("None yet. Pick one in Buy.", Kit.fs_secondary(), Plain.sub_col())
	_empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_homes_p.body.add_child(_empty_l)
	# The one to buy next.
	_next_p = DeskPanel.new("Next to buy")
	_next_p.name = "NextBuy"
	_n_scene = Art.Scene.new("terrace", float(Kit.radius()) - 2.0)
	_n_scene.custom_minimum_size = Vector2(0, 150)
	_next_p.body.add_child(_n_scene)
	var nh := Plain.desk_row(8)
	_next_p.body.add_child(nh)
	_n_name = UI.label("", Kit.fs_section(), UI.TEXT, true)
	_n_name.clip_text = true
	_n_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_n_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(_n_name)
	_n_place = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_n_place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nh.add_child(_n_place)
	var fr := Plain.desk_row(16)
	_next_p.body.add_child(fr)
	for spec in [["Price", ""], ["Rent", "What it pays every hour"], ["Pays back", "Price divided by rent, before upgrades"]]:
		var s := DeskPanel.Stat.new(String(spec[0]), String(spec[1]), false, Kit.fs_body() + 1)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fr.add_child(s)
		_n_figs.append(s)
	var bh := Plain.desk_row(8)
	_next_p.body.add_child(bh)
	_n_buy = DeskUI.button("Buy", "primary")
	_n_buy.name = "BuyButton"
	_n_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_n_buy.pressed.connect(_on_buy_next)
	bh.add_child(_n_buy)
	_n_more = DeskUI.button("Details", "plain", "Its page, beside this one")
	_n_more.custom_minimum_size.y = Kit.primary_h()
	_n_more.pressed.connect(func(): _open_prop(_n_i))
	bh.add_child(_n_more)
	_n_note = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_n_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next_p.body.add_child(_n_note)
	# Upgrades still to do (the base page's table and its refresh).
	_dk_pups = DeskPanel.new("Upgrades to do", true)
	_dk_pups_t = DeskTable.new([
		{"key": "name", "title": "Upgrade", "min": 120, "sortable": false},
		{"key": "gain", "title": "Rent/h", "width": 64, "align": "right", "sortable": false, "tip": "What it adds to that home's rent an hour"},
		{"key": "cost", "title": "Cost", "width": 64, "align": "right", "sortable": false},
	])
	_dk_pups_more = DeskUI.button("Show all", "plain")
	_dk_pups_more.custom_minimum_size.y = 28
	_dk_pups_more.pressed.connect(func():
		_dk_pups_all = not _dk_pups_all
		_dk_refresh_pups())
	_dk_pups.header_right.add_child(_dk_pups_more)
	_dk_pups_t.name = "UpgradeTable"
	_dk_pups_t.selectable = false
	_dk_pups_t.row_clicked.connect(func(id): _open_prop(_dk_prop(String(id).get_slice(":", 0))))
	_dk_pups.body.add_child(_dk_pups_t)
	# Every property.
	_list_p = DeskPanel.new("Buy property", true)
	_prop_pill = Kit.drop_pill("")
	_prop_pill.tooltip_text = "All, the ones you can buy now, or the ones still out of reach"
	_prop_pill.pressed.connect(func():
		Kit.pick("Show", [[0, "All"], [1, "Can buy"], [2, "Locked"]], _prop_filter, func(v):
			_prop_filter = int(v)
			_dk_frozen.clear()
			_paint_prop_pill()
			refresh()))
	_list_p.header_right.add_child(_prop_pill)
	_paint_prop_pill()
	_tabs.select(default_tab())   # My properties when you own one, else Buy
	Kit.layout_changed.connect(func(_l: bool): _arrange())


func _make_table(w: float) -> void:
	var level := 3 if w >= 1000.0 else (2 if w >= 820.0 else (1 if w >= 640.0 else 0))
	if _dk_table != null and int(_dk_table.get_meta("level", -1)) == level:
		return
	var key := "price"
	var asc := true
	if _dk_table != null:
		key = _dk_table.sort_key
		asc = _dk_table.sort_asc
		_dk_table.get_parent().remove_child(_dk_table)
		_dk_table.queue_free()
	var cols := _dk_cols(1, level)
	var has := false
	for c in cols:
		has = has or String(c["key"]) == key
	if not has:
		key = "price"
	_dk_table = DeskTable.new(cols, key, asc)
	_dk_table.set_meta("level", level)
	_dk_table.name = "MarketTable"
	_dk_table.row_clicked.connect(func(id):
		var i := _dk_prop(id)
		if i < 0:
			return
		Kit.tick()
		if Game.prop_owned(i):
			_open_prop(i)
		else:
			_n_i = i
			_n_pinned = true
			refresh())
	_dk_table.row_double_clicked.connect(func(id): _open_prop(_dk_prop(id)))
	_dk_table.row_context.connect(_dk_context)
	_dk_table.sort_changed.connect(func(_k: String, _a: bool):
		_dk_frozen.clear()
		refresh())
	_dk_table.set_empty_text("Nothing to show with this filter")
	_list_p.body.add_child(_dk_table)


func _open_prop(i: int) -> void:
	if i < 0:
		return
	Kit.tick()
	push_page.emit(PropertyDetail.new(i))


func _dk_open_row(id) -> void:
	_open_prop(_dk_prop(id))


func _on_buy_next() -> void:
	var i := _n_i
	if i < 0:
		return
	if Game.prop_owned(i):
		_open_prop(i)
		return
	var price := Game.prop_price(i)
	if Game.cash < price:
		Motion.shake(_n_buy)
		Kit.toast("Need %s more" % Game.money_short(price - Game.cash))
		return
	if Game.buy_property(i):
		Kit.tick(20)
		Kit.toast("You own " + String(Data.property(i)[0]), true)
		_n_pinned = false
		Game.flush_changes()


# ---- layout -------------------------------------------------------------------

func _arrange() -> void:
	## Two columns from TWO_MIN of content: your homes and the list on the
	## left, the next buy and the upgrades on the right. Else one column with
	## the next buy first.
	if _split == null:
		return
	var cw := Plain.desk_width()
	var two := cw >= TWO_MIN
	var sw := SIDE_WIDE if cw >= 1360.0 else SIDE_W
	_right.custom_minimum_size.x = sw if two else 0.0
	_right.size_flags_horizontal = Control.SIZE_FILL if two else Control.SIZE_EXPAND_FILL
	(_dk_stats[0].get_parent() as GridContainer).columns = 5 if cw >= 760.0 else 3
	if int(two) != _cols2:
		_cols2 = int(two)
		_split.vertical = not two
		var left: Array = [_homes_p, _list_p] if two else []
		var right: Array = [_next_p, _dk_pups] if two else [_next_p, _homes_p, _dk_pups, _list_p]
		for n in left:
			_place_in(n, _left)
		for n in right:
			_place_in(n, _right)
		_left.visible = two
	var lw := (cw - sw - 16.0) if two else cw
	if absf(lw - _list_w) >= 1.0:
		_list_w = lw
		_make_table(lw)
	# Cards: as many across as fit at CARD_MIN, sharing the row.
	var inner := lw - 2.0 * DeskPanel.PAD
	var cols := clampi(int((inner + 12.0) / (CARD_MIN + 12.0)), 1, 6)
	if _grid.columns != cols:
		_grid.columns = cols
	if absf(inner - _grid_w) >= 1.0:
		_grid_w = inner
		refresh()


func _place_in(n: Control, to: VBoxContainer) -> void:
	if n.get_parent() != to:
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		to.add_child(n)
	to.move_child(n, -1)


# ---- refresh ------------------------------------------------------------------

static func next_upgrade(i: int) -> Dictionary:
	## The cheapest upgrade a home can still take, with the same sums its own
	## page charges (Game.improve_property) and shows: {k, name, cost, gain},
	## or {} when every one is done.
	if not Game.prop_owned(i):
		return {}
	var imps: Array = Game.props[str(i)]["imps"]
	var extra := 0.0
	for k in range(imps.size()):
		if imps[k]:
			extra += float(Data.IMPROVEMENTS[k][2])
	var base := (Game.prop_rent(i) - Game.prop_lease()) / (1.0 + extra)   # the lease never grows with improvements
	var best := {}
	for k in range(imps.size()):
		if imps[k]:
			continue
		var imp: Array = Data.IMPROVEMENTS[k]
		var cost := Game.prop_price(i) * float(imp[1])
		if best.is_empty() or cost < float(best["cost"]):
			best = {"k": k, "name": String(imp[0]), "cost": cost, "gain": base * float(imp[2])}
	return best


static func upgrades_done(i: int) -> int:
	if not Game.prop_owned(i):
		return 0
	var n := 0
	for d in Game.props[str(i)]["imps"]:
		n += 1 if d else 0
	return n


func _pick_next() -> int:
	## The best you can buy now (the dearest in reach), else the cheapest one
	## not yet yours; a pick in the table wins while it is still for sale.
	if _n_pinned and _n_i >= 0 and _n_i < Game.property_count() and not Game.prop_owned(_n_i):
		return _n_i
	_n_pinned = false
	var best := -1
	var cheap := -1
	for i in range(Game.property_count()):
		if Game.prop_owned(i):
			continue
		var p := Game.prop_price(i)
		if Game.cash >= p and (best < 0 or p > Game.prop_price(best)):
			best = i
		if cheap < 0 or p < Game.prop_price(cheap):
			cheap = i
	return best if best >= 0 else cheap


func refresh() -> void:
	if not Kit.desktop or _dk_table == null:
		return
	var todo := 0
	var todo_gain := 0.0
	for i in range(Game.property_count()):
		var nu := next_upgrade(i)
		if not nu.is_empty():
			todo += Data.IMPROVEMENTS.size() - upgrades_done(i)
			todo_gain += float(nu["gain"])
	_dk_stat(0, "My property", Game.money(Game.props_value()), "What your homes and offices are worth now")
	_dk_stat(1, "Rent", UI.per_h(Game.rent_per_hour()), "Paid every hour, as part of your income")
	_dk_stat(2, "Owned", "%d of %d" % [Game.props_owned(), Game.property_count()], "Island estates join the list once the Rebirth tree opens them")
	_dk_stat(3, "Upgrades to do", str(todo) if Game.props_owned() > 0 else "-", ("The cheapest on each home adds %s rent together" % UI.per_h(todo_gain, true)) if todo > 0 else "Every upgrade is done")
	var sell_all := 0.0
	for i in range(Game.property_count()):
		if Game.prop_owned(i):
			sell_all += Game.sell_property_value(i)
	_dk_stat(4, "Sells for", Plain.money(sell_all) if sell_all > 0.0 else "-", "All of it sold today, after %d%% tax" % int(round(Data.SELL_TAX * 100.0)))
	_dk_hint.visible = Game.props.is_empty()
	_refresh_extra()
	_refresh_cards()
	_refresh_next()
	_refresh_list()
	_dk_refresh_pups()
	_apply_tab()


func _apply_tab() -> void:
	## Buy: the one to buy next and the list of what is for sale. My
	## properties: your homes and their upgrades. A bought home leaves one and
	## joins the other on the same refresh.
	var mine: bool = _tabs.index == 1
	_next_p.visible = not mine and _n_i >= 0
	_list_p.visible = not mine
	_homes_p.visible = mine
	_dk_pups.visible = mine and _dk_pups.visible


func _extra_stats() -> Array:
	## E1 slot: more figures for the summary, [[caption, value, tip], ...].
	var out: Array = []
	if Game.props_owned() > 0:
		var g := Game.props_value_growth()
		out.append(["Value growth", UI.per_h(g, true) if g > 0.0 else "Fully grown", "What your homes gain in worth an hour: +%d%% a day for %s after you buy, up to +%d%%" % [int(round(Data.PROP_VALUE_GROW * 100.0)), UI.dur(Data.PROP_GROW_DAYS * 86400.0), int(round(Data.PROP_VALUE_GROW * Data.PROP_GROW_DAYS * 100.0))]])
		var growing := 0
		for i in range(Game.property_count()):
			if Game.prop_owned(i) and Game.property_rent_growth(i) < Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS - 0.0001:
				growing += 1
		out.append(["Rent still growing", "%d of %d homes" % [growing, Game.props_owned()], "Tenants settle in: rent grows +%d%% a day, up to %s" % [int(round(Data.PROP_RENT_GROW * 100.0)), HomeCard.grow_word()]])
	return out


func _refresh_extra() -> void:
	## E1's figures join the summary's own grid, so they line up with the rest.
	var ex := _extra_stats()
	var grid: Control = _dk_stats[0].get_parent()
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


func _card_line(_i: int) -> String:
	## E1 slot: one more line on a home's card (its tenants, how its worth
	## grows). Empty until the game has it.
	return Game.prop_tenant_text(_i)


func _refresh_cards() -> void:
	var owned: Array = []
	for i in range(Game.property_count()):
		if Game.prop_owned(i):
			owned.append(i)
	_empty_l.visible = owned.is_empty()
	_grid.visible = not owned.is_empty()
	_homes_p.set_title("Your homes · %d" % owned.size() if not owned.is_empty() else "Your homes")
	# Cards for homes you own, in the order of the list (cheapest first).
	for i in _cards.keys():
		if not owned.has(i):
			var c: Control = _cards[i]
			_cards.erase(i)
			c.queue_free()
	var at := 0
	for i in owned:
		var c: HomeCard = _cards.get(i, null)
		if c == null:
			c = HomeCard.new(i)
			c.open.connect(_open_prop)
			_cards[i] = c
			_grid.add_child(c)
		_grid.move_child(c, at)
		at += 1
		c.update(_card_line(i))


func _refresh_next() -> void:
	_n_i = _pick_next()
	_next_p.visible = _n_i >= 0 and _tabs.index == 0
	if _n_i < 0:
		return
	var p: Array = Data.property(_n_i)
	_n_scene.kind = String(p[3])
	_n_scene.seed_id = String(p[0])
	_n_scene.queue_redraw()
	_n_name.text = String(p[0])
	_n_place.text = String(p[1])
	var price := Game.prop_price(_n_i)
	var rent := Game.rent_quote(_n_i)
	var can := Game.cash >= price
	_n_figs[0].set_value(Plain.money(price), Plain.afford_col(can))
	_n_figs[1].set_value(UI.per_h(rent))
	_n_figs[2].set_value(UI.dur(Game.prop_payback_h(_n_i) * 3600.0))
	var bt := ("Buy · " + Plain.money(price)) if can else ("Need " + Plain.money(price - Game.cash))
	if _n_buy.text != bt:
		_n_buy.text = bt
	Plain.desk_enabled(_n_buy, can, true)
	var wait := Plain.wait_fix(ItemsPage.wait_text(price))
	# One short line: how rent grows (from Data) and the sell tax, or the wait.
	var note := "Rent +%d%% a day, up to +%d%% · Sell tax %d%%" % [int(round(Data.PROP_RENT_GROW * 100.0)), int(round(Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS * 100.0)), int(round(Data.SELL_TAX * 100.0))]
	if not can:
		note = ("Afford in " + wait) if wait != "" else "Out of reach"
	_n_note.text = note
	_n_note.tooltip_text = Game.prop_tenant_text(_n_i) + ". Sells back for its worth, less %d%% tax." % int(round(Data.SELL_TAX * 100.0))
	_n_note.mouse_filter = Control.MOUSE_FILTER_PASS
	_next_p.set_title("Next to buy" if not _n_pinned else "Your pick")
	if _dk_table.row_button("p%d" % _n_i) != null and _dk_table.selected != "p%d" % _n_i:
		_dk_table.select("p%d" % _n_i)


func _refresh_list() -> void:
	var rows: Array = []
	for i in range(Game.property_count()):
		var p: Array = Data.property(i)
		var own := Game.prop_owned(i)
		var price := Game.prop_value(i) if own else Game.prop_price(i)
		var rent := Game.prop_rent(i) if own else Game.rent_quote(i)
		var can := Game.cash >= Game.prop_price(i)
		if own:
			continue   # Buy lists only what is for sale; your homes are in My properties
		if not (_prop_filter == 0 or (_prop_filter == 1 and can) or (_prop_filter == 2 and not can)):
			continue
		var back_h := Game.prop_payback_h(i)
		var state := "Owned" if own else ("Can buy" if can else Plain.money(Game.prop_price(i) - Game.cash) + " to go")
		var tip := "%s, %s\n%s for %s rent: pays for itself in about %s" % [p[0], p[1], Plain.money(Game.prop_price(i)), UI.per_h(rent), UI.dur(back_h * 3600.0)]
		tip += "\nClick to open it" if own else "\nClick to show it above, double click for its page"
		rows.append({"id": "p%d" % i, "tip": tip,
			"cells": {"name": p[0], "place": p[1], "price": Plain.money(price), "rent": Plain.money(rent), "back": UI.dur(back_h * 3600.0), "state": state},
			"sort": _dk_sort("p%d" % i, {"name": String(p[0]), "place": String(p[1]), "price": price, "rent": rent, "back": back_h, "state": 0 if own else (1 if can else 2)}),
			"colors": {"state": UI.TEXT if own or can else Plain.sub_col(), "price": UI.TEXT if own or can else Plain.sub_col()}})
	_dk_table.set_rows(rows)
	var for_sale := Game.property_count() - Game.props_owned()
	_dk_table.set_empty_text("You own every property" if for_sale <= 0 else "Nothing to show with this filter")
	_list_p.set_title("Buy property · %d" % for_sale if for_sale > 0 else "Buy property")


class HomeCard extends PanelContainer:
	## One home you own: its picture (the quiet sun), name and place, rent
	## and worth, its upgrades as five short bars, and the next upgrade on a
	## button. A click anywhere else opens the home's page.
	signal open(i: int)
	var index := 0
	var _scene: Art.Scene
	var _rent: Label
	var _worth: Label
	var _pips: Control
	var _ups: Label
	var _line: Label
	var _grow: Control
	var _grow_f := -1.0
	var _btn: Button
	var _done := 0
	var _base: StyleBoxFlat
	var _hover: StyleBoxFlat

	func _init(i: int) -> void:
		index = i
		var p: Array = Data.property(i)
		_base = UI.box(UI.BG, Kit.radius())
		_base.set_border_width_all(1)
		_base.border_color = UI.DESK_LINE
		_hover = _base.duplicate()
		_hover.bg_color = UI.BG.lerp(UI.TEXT, 0.05)
		add_theme_stylebox_override("panel", _base)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "%s, %s. Click to open it." % [p[0], p[1]]
		mouse_entered.connect(func(): add_theme_stylebox_override("panel", _hover))
		mouse_exited.connect(func(): add_theme_stylebox_override("panel", _base))
		var m := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]:
			m.add_theme_constant_override("margin_" + side, 8)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(m)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(v)
		_scene = Art.Scene.new(String(p[3]), maxf(4.0, float(Kit.radius()) - 4.0))
		_scene.seed_id = String(p[0])
		_scene.muted = true
		_scene.custom_minimum_size = Vector2(0, 112)
		v.add_child(_scene)
		var tm := MarginContainer.new()
		tm.add_theme_constant_override("margin_left", 6)
		tm.add_theme_constant_override("margin_right", 6)
		tm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(tm)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 6)
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tm.add_child(tv)
		var nh := HBoxContainer.new()
		nh.add_theme_constant_override("separation", 8)
		nh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(nh)
		var n := UI.label(String(p[0]), Kit.fs_body(), UI.TEXT, true)
		n.clip_text = true
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nh.add_child(n)
		var pl := UI.label(String(p[1]), Kit.fs_caption(), UI.sub())
		pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nh.add_child(pl)
		var fh := HBoxContainer.new()
		fh.add_theme_constant_override("separation", 16)
		fh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(fh)
		var a := DeskPanel.Stat.new("Rent", "", false, Kit.fs_body() + 1)
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fh.add_child(a)
		_rent = a.val
		var b := DeskPanel.Stat.new("Worth", "", false, Kit.fs_body() + 1)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fh.add_child(b)
		_worth = b.val
		var uh := HBoxContainer.new()
		uh.add_theme_constant_override("separation", 10)
		uh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(uh)
		_pips = Control.new()
		_pips.custom_minimum_size = Vector2(0, 6)
		_pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pips.draw.connect(_draw_pips)
		_pips.resized.connect(_pips.queue_redraw)
		uh.add_child(_pips)
		_ups = UI.label("", Kit.fs_caption(), UI.sub())
		uh.add_child(_ups)
		# Rent growth: a thin bar from bought to fully grown, and its words.
		var gh := HBoxContainer.new()
		gh.add_theme_constant_override("separation", 10)
		gh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(gh)
		_grow = Control.new()
		_grow.custom_minimum_size = Vector2(48, 4)
		_grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_grow.draw.connect(_draw_grow)
		_grow.resized.connect(_grow.queue_redraw)
		gh.add_child(_grow)
		_line = UI.label("", Kit.fs_caption(), UI.sub())
		_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gh.add_child(_line)
		_btn = DeskUI.button("", "secondary")
		_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_btn.clip_text = true
		_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_btn.pressed.connect(_on_up)
		tv.add_child(_btn)
		var gap := Control.new()
		gap.custom_minimum_size.y = 2
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(gap)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			accept_event()
			open.emit(index)

	func update(extra: String) -> void:
		if not Game.prop_owned(index):
			return
		_rent.text = UI.per_h(Game.prop_rent(index))
		_worth.text = Plain.money(Game.prop_value(index))
		var done := DeskProperty.upgrades_done(index)
		if done != _done:
			_done = done
			_pips.queue_redraw()
		_ups.text = "%d of %d upgrades" % [done, Data.IMPROVEMENTS.size()]
		var g := Game.property_rent_growth(index)
		var gmax := Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS
		var f := clampf(g / maxf(gmax, 0.0001), 0.0, 1.0)
		if absf(f - _grow_f) >= 0.002:
			_grow_f = f
			_grow.queue_redraw()
		var lt := ("Rent +%d%% · Grows to %s" % [int(round(g * 100.0)), grow_word()]) if f < 0.999 else "Rent +%d%% · Fully grown" % int(round(g * 100.0))
		if _line.text != lt:
			_line.text = lt
		_line.get_parent().tooltip_text = "%s\nWorth +%d%% since you bought it. Pays back in %s." % [extra, int(round(Game.property_value_growth(index) * 100.0)), UI.dur(Game.prop_payback_h(index) * 3600.0)]
		(_line.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		var nu := DeskProperty.next_upgrade(index)
		if nu.is_empty():
			_btn.text = "Every upgrade done"
			Plain.desk_enabled(_btn, false)
			_btn.tooltip_text = "Nothing left to add here"
			return
		var t := "%s · %s" % [nu["name"], Plain.money(float(nu["cost"]))]
		if _btn.text != t:
			_btn.text = t
		var can := Game.cash >= float(nu["cost"])
		Plain.desk_enabled(_btn, can)
		_btn.tooltip_text = "%s: %s rent for %s. Pays for itself in about %s." % [nu["name"], UI.per_h(float(nu["gain"]), true), Plain.money(float(nu["cost"])), UI.dur(float(nu["cost"]) / maxf(float(nu["gain"]), 0.0001) * 3600.0)]
		if not can:
			_btn.tooltip_text += "\nNeed %s more" % Plain.money(float(nu["cost"]) - Game.cash)

	func _on_up() -> void:
		var nu := DeskProperty.next_upgrade(index)
		if nu.is_empty():
			return
		if Game.cash < float(nu["cost"]):
			Motion.shake(_btn)
			Kit.toast("Need %s more" % Game.money_short(float(nu["cost"]) - Game.cash))
			return
		if Game.improve_property(index, int(nu["k"])):
			Kit.tick(20)
			Kit.toast(String(nu["name"]) + " done", true)
			Game.flush_changes()

	static func grow_word() -> String:
		## Where rent growth stops: "double" at +100%, else "+X%".
		var m := Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS
		return "double" if absf(m - 1.0) < 0.01 else "+%d%%" % int(round(m * 100.0))

	func _draw_grow() -> void:
		var w := _grow.size.x
		var h := _grow.size.y
		_grow.draw_rect(Rect2(0, 0, w, h), UI.track())
		_grow.draw_rect(Rect2(0, 0, w * maxf(0.0, _grow_f), h), UI.UP if _grow_f >= 0.999 else UI.TEXT)

	func _draw_pips() -> void:
		var n := Data.IMPROVEMENTS.size()
		var gap := 4.0
		var w := (_pips.size.x - gap * float(n - 1)) / float(n)
		for k in n:
			_pips.draw_rect(Rect2(float(k) * (w + gap), 0, w, _pips.size.y), UI.TEXT if k < _done else UI.track())
