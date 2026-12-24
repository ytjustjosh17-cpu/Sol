class_name HeadOfficePage
extends Page
## Head office: one-off upgrades that change how the game works, in four
## small groups so the list never reads as a wall.

var _rows := {}
var _away: Row   # Away time: +1 h a step (1.3.x), not a one-off upgrade
var _dv: DeskView   # desktop: the upgrades table, Away time and a summary
var _cols: TwoColMove   # wide: the groups in two balanced columns
const ICONS := {"tap": "earn", "deals": "coins", "fast1": "level", "sun": "star",
	"lock": "lock", "mine": "cpu", "fast2": "gauge", "mgr": "profile"}
const GROUPS := [
	["Taps and luck", ["tap", "deals", "sun"]],
	["While away", ["away"]],
	["Companies", ["fast1", "fast2", "mgr"]],
	["Crypto", ["lock", "mine"]],
]


func _init() -> void:
	super("Head office", true)
	wide = true   # wide screens: the groups stand in two columns across the width


func build() -> void:
	if Kit.desktop:
		_dv = DeskView.new()
		body.add_child(_dv)
		return
	var plan := Game.plan_note("office")
	var hint := UI.label("Lasts until you rebirth." + ("\n" + plan if plan != "" else ""), UI.FS_SECONDARY, UI.SUB)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	# Each group (heading and card) is one block; blocks go one under another
	# on a phone. Wide: two balanced columns (Taps and luck over While away,
	# beside Companies over Crypto), each column as tall as its own groups.
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", int(Kit.gap()))
	body.add_child(list)
	var placed := {}
	var blocks := {}
	for g in GROUPS:
		var c := _group(list, g[0])
		blocks[g[0]] = c.get_parent().get_parent()
		var first := true
		for uid in g[1]:
			if uid == "away":
				_away = Row.new("clock", "", false)
				wrap_row(_away)
				_away.pressed.connect(_on_away)
				c.add_child(_away)
				first = false
				continue
			if Game.upgrade(uid).is_empty():
				continue
			if not first:
				separator(c, 50)
			first = false
			_add_row(c, uid)
			placed[uid] = true
	# Anything added later without a group still shows, at the end.
	var others: Array = []
	for u in Data.UPGRADES:
		if not placed.has(u[0]):
			others.append(u[0])
	var left: Array = [blocks["Taps and luck"], blocks["While away"]]
	if not others.is_empty():
		var c2 := _group(list, "More")
		left.append(c2.get_parent().get_parent())
		for i in range(others.size()):
			if i > 0:
				separator(c2, 50)
			_add_row(c2, others[i])
	_cols = TwoColMove.new(list, left, [blocks["Companies"], blocks["Crypto"]], 0.5)
	_cols.apply(Kit.wide)


func _group(cols: Container, head: String) -> VBoxContainer:
	## A heading and its card in one block (the same look as section() + card()).
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # columns share the width evenly
	v.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cols.add_child(v)
	var h: Control = section(head).get_parent()
	body.remove_child(h)
	v.add_child(h)
	return card(v)


static func wrap_row(r: Row, title := true) -> void:
	## A long name or line wraps and the row grows with it, never "..." (Extra
	## text on a 320 phone cut "Better managers" and "Manager cut 10% → 0%").
	if title:
		r.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.sub_l.clip_text = false
	r.sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	r.sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.set_meta("fixed_h", true)
	var fit := func():
		if is_instance_valid(r):
			r.custom_minimum_size.y = maxf(Kit.row_h(r.sub_l.visible), r._m.get_combined_minimum_size().y + (6.0 if Kit.desktop else 16.0))
	r._m.minimum_size_changed.connect(fit)
	fit.call_deferred()


func _add_row(c: Control, uid: String) -> void:
	var r := Row.new(ICONS.get(uid, "sparkle"), "", false)
	if not Kit.desktop:
		wrap_row(r)
	r.pressed.connect(func(): _on_tap(uid))
	c.add_child(r)
	_rows[uid] = r


func refresh() -> void:
	if _dv != null:
		_dv.refresh()
		return
	var pick := pick_id()
	if _away != null:
		var st := Game.away_steps()
		var hn := float(st["hours_now"])
		_away.set_texts("Away time", "Up to %s" % hrs(hn))
		if int(st["level"]) >= int(st["max"]):
			BusinessPage.plain_value(_away, "Full", UI.TEXT)   # the line under says how many hours
		else:
			var price := float(st["next_price"])
			var step := "+%s · %s" % [hrs(float(st["next_hours"]) - hn), Game.money_short(price)]
			PriceChip.row(_away, step, PriceChip.state(Game.cash >= price, pick == "away"))
	for u in Data.UPGRADES:
		var r: Row = _rows.get(u[0])
		if r == null:
			continue
		var cost := float(u[3])
		if Game.has_up(u[0]):
			r.set_texts(u[1], u[2])
			BusinessPage.plain_value(r, "Owned")
		elif moot(String(u[0])):
			r.set_texts(u[1], "Managers are already free")
			BusinessPage.plain_value(r, "Not needed")
		else:
			var uid := String(u[0])
			r.set_texts(u[1], (String(PHONE_LINE[uid]) % _pct(uid)) if PHONE_LINE.has(uid) else change_line(uid, String(u[2])))
			var can := Game.cash >= cost
			PriceChip.row(r, Game.money_short(cost) if can else PriceChip.wait_text(Game.money_short(cost), cost), PriceChip.state(can, pick == String(u[0])))


# Short lines on a phone, so they fit a 320 wide row without "..." (the sheet
# says the whole sentence).
const PHONE_LINE := {"deals": "Deals %d%% sooner", "lock": "Locked coins +%d%%"}


static func moot(uid: String) -> bool:
	## Better managers does nothing once the tree's managers are free (manager_cut is 0).
	return uid == "mgr" and not Game.has_up(uid) and Game.rb("mgr0") > 0.0


static func mine_full(uid: String) -> bool:
	## r7: at the mining limit Card coolers adds nothing until your companies
	## earn more. It can still be bought, but it is never the suggested buy.
	if uid != "mine" or Game.has_up(uid):
		return false
	var m := Game.mining_value_per_hour()
	return m > 0.0 and _with_up(uid, func(): return Game.mining_value_per_hour()) <= m * (1.0 + 1e-9)


static func _pct(uid: String) -> int:
	return int((Data.UP_DEALS if uid == "deals" else Data.UP_LOCK) * 100.0 + 0.5)


static func pick_id() -> String:
	## The one filled chip on Head office: the cheapest thing you can pay for
	## now (an upgrade's id, or "away" for the next away step), as Smart
	## spend buys office upgrades cheapest first. "" when nothing is in reach.
	var best := ""
	var best_cost := INF
	for u in Data.UPGRADES:
		var c := float(u[3])
		if not Game.has_up(u[0]) and not moot(String(u[0])) and c <= Game.cash and c < best_cost and not mine_full(String(u[0])):
			best = String(u[0])
			best_cost = c
	var st := Game.away_steps()
	if int(st["level"]) < int(st["max"]):
		var p := float(st["next_price"])
		if p <= Game.cash and p < best_cost:
			best = "away"
	return best


static func hrs(n: float) -> String:
	## Away hours: "8h" on a computer (UI.dur, the one style), "8 h" on phones;
	## with minutes (the tree's quarter hours) "10h 15m" on both.
	if Kit.desktop or roundi(n * 60.0) % 60 != 0:
		return UI.dur(n * 3600.0)
	return "%d h" % roundi(n)


static func change_line(uid: String, fallback: String) -> String:
	## What buying this would change for you now, before -> after, where it can
	## be worked out ("£379 → £569 a tap"). Otherwise the plain description.
	match uid:
		"tap":
			return BusinessPage.change_text(Game.tap_value(), _with_up(uid, func(): return Game.tap_value()), " a tap", Kit.desktop)   # phone: no (+50%), it is cut at 320 wide
		"mine":
			var m := Game.mining_value_per_hour()
			if mine_full(uid):
				return "Mining is at its limit now"
			if m > 0.0:
				return "Mining " + BusinessPage.change_text(m, _with_up(uid, func(): return Game.mining_value_per_hour()))
		"fast2":
			return "Another %d%% quicker" % int(round(Data.UP_FAST * 100.0))
		"mgr":
			return "Manager cut %d%% → %d%%" % [int(round(Game.manager_cut() * 100.0)), int(round(_with_up(uid, func(): return Game.manager_cut()) * 100.0))]
	return fallback


static func _with_up(uid: String, f: Callable) -> float:
	## Works a value out as if this upgrade were owned, then puts things back.
	if Game.has_up(uid):
		return float(f.call())
	Game.upgrades[uid] = true
	var v := float(f.call())
	Game.upgrades.erase(uid)
	return v


static func _on_tap(id: String) -> void:
	Kit.tick()
	if Game.has_up(id):
		return
	var u := Game.upgrade(id)
	if moot(id):
		Kit.sheet(u[1], "Not needed: your managers are already free.", [{"text": "Close", "style": "plain"}])
		return
	var cost := float(u[3])
	var can := Game.cash >= cost
	var wait := BusinessPage.eta(cost)
	Kit.sheet(u[1], String(u[2]) + (".\nMining is at its limit now, so this adds nothing yet. Stays until you rebirth." if mine_full(id) else ". Stays until you rebirth."), [
		{"text": ("Buy · " + Game.money_short(cost)) if can else ("Need %s more" % Game.money_short(cost - Game.cash)) + (" · " + wait if wait != "" else ""), "style": "primary", "disabled": not can, "call": func():
			if Game.buy_upgrade(id):
				Kit.haptic("success")
				Kit.toast(String(u[1]) + " · Done", true)
				Game.flush_changes()},
		{"text": "Close", "style": "plain"},
	])


static func away_step(st: Dictionary) -> String:
	## What the next Away time step adds, from Game.away_steps(): "+1 h".
	return "+" + hrs(float(st["next_hours"]) - float(st["hours_now"]))


static func _on_away() -> void:
	## Away time: each step lets companies earn one more hour while you're away.
	Kit.tick()
	var st := Game.away_steps()
	var hn := float(st["hours_now"])
	if int(st["level"]) >= int(st["max"]):
		Kit.sheet("Away time", "Full: earn while away for up to %s.\nResets when you rebirth." % hrs(hn),
			[{"text": "Close", "style": "plain"}])
		return
	var price := float(st["next_price"])
	var can := Game.cash >= price
	var wait := BusinessPage.eta(price)
	Kit.sheet("Away time", "Earn while away for up to %s.\nNext: %s. Resets when you rebirth." % [hrs(hn), hrs(float(st["next_hours"]))], [
		{"text": ("Buy %s · %s" % [away_step(st), Game.money_short(price)]) if can else ("Need %s more" % Game.money_short(price - Game.cash)) + (" · " + wait if wait != "" else ""), "style": "primary", "disabled": not can, "call": func():
			if Game.buy_away_step():
				Kit.haptic("success")
				Kit.toast("Away time %s" % hrs(float(Game.away_steps()["hours_now"])), true)
				Game.flush_changes()},
		{"text": "Close", "style": "plain"},
	])


# ---- desktop (Kit.desktop) ----------------------------------------------------

class DeskView extends VBoxContainer:
	## Head office on a computer: one sortable table of every upgrade (group,
	## what it does for you now, price), with Away time and a short summary
	## in a column beside it when there is room, above it in the inspector.
	## A row opens the same confirm as on a phone. Used by HeadOfficePage and
	## by BusinessPage's Head office tab.
	const SIDE_AT := 760.0
	const SIDE_W := 340.0
	var _split: HBoxContainer
	var _side: VBoxContainer
	var _list_panel: DeskPanel
	var _table: DeskTable
	var _set := ""
	var _icons := {}             # uid -> Icon (the table's row leads)
	var _cells := {}             # uid -> [box, name, does]: the narrow table's two-line cell
	var _sum: DeskPanel
	var _owned: DeskPanel.Stat
	var _left: DeskPanel.Stat
	var _away: DeskPanel
	var _away_val: Label
	var _away_bar: ProgressBar
	var _away_btn: Button

	func _init() -> void:
		add_theme_constant_override("separation", 12)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_split = HBoxContainer.new()
		_split.add_theme_constant_override("separation", 16)
		add_child(_split)
		_side = VBoxContainer.new()
		_side.add_theme_constant_override("separation", 12)
		_list_panel = DeskPanel.new("Upgrades", true)
		_list_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_list_panel.tooltip_text = "Each stays until you rebirth"
		# Summary: how many you have, and what the rest cost.
		_sum = DeskPanel.new("Head office")
		var g := HBoxContainer.new()
		g.add_theme_constant_override("separation", 20)
		_sum.body.add_child(g)
		_owned = DeskPanel.Stat.new("Owned", "One-off upgrades bought this run")
		_owned.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(_owned)
		g.add_child(DeskUI.hairline(true))
		_left = DeskPanel.Stat.new("The rest cost", "Every upgrade you don't own yet, together")
		_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(_left)
		_side.add_child(_sum)
		# Away time: a ladder of steps, not a one-off.
		_away = DeskPanel.new("Away time")
		_away_val = UI.label("", Kit.fs_body(), UI.SUB_DESK)
		_away.header_right.add_child(_away_val)
		_away_bar = ProgressBar.new()
		_away_bar.show_percentage = false
		_away_bar.custom_minimum_size.y = 4
		_away_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_away_bar.add_theme_stylebox_override("background", UI.box(UI.TRACK, 2))
		_away_bar.add_theme_stylebox_override("fill", UI.box(UI.TEXT, 2))
		_away.body.add_child(_away_bar)
		_away.tooltip_text = "Companies earn while you're away, up to this many hours. Each step adds one"
		_away_btn = DeskUI.button("", "secondary")
		_away_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_away_btn.pressed.connect(func(): HeadOfficePage._on_away())
		_away.body.add_child(_away_btn)
		_side.add_child(_away)
		resized.connect(_fit, CONNECT_DEFERRED)   # never move children mid-sort
		_make_table("small")

	func _fit() -> void:
		var side := size.x >= SIDE_AT
		var want_parent: Container = _split if side else self
		for n in [_list_panel, _side]:
			if n.get_parent() != want_parent:
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				want_parent.add_child(n)
		if side:
			_split.move_child(_list_panel, 0)
		else:
			move_child(_list_panel, 0)   # the inspector: the upgrades first
		_side.custom_minimum_size.x = SIDE_W if side else 0.0
		_side.size_flags_horizontal = Control.SIZE_FILL if side else Control.SIZE_EXPAND_FILL
		_split.visible = side
		var tw := size.x - (SIDE_W + 16.0 if side else 0.0)
		var want := "full" if tw >= 620.0 else "small"
		if want != _set:
			_set = want
			_make_table.call_deferred(want)

	func _make_table(set_name: String) -> void:
		var key := ""
		var asc := true
		if _table != null:
			key = _table.sort_key
			asc = _table.sort_asc
			for k in _icons.keys():
				var ic: Control = _icons[k]
				if ic.get_parent() != null:
					ic.get_parent().remove_child(ic)
			for k in _cells.keys():
				var bx: Control = _cells[k][0]
				if bx.get_parent() != null:
					bx.get_parent().remove_child(bx)
			_table.queue_free()
		_set = set_name
		var cols: Array = []
		if set_name == "full":
			cols.append({"key": "name", "title": "Upgrade", "semibold": true, "min": 100, "tip": "Click to buy"})
			cols.append({"key": "group", "title": "For", "width": 110})
			cols.append({"key": "does", "title": "Effect", "min": 60, "ratio": 1.6, "tip": "What it does for you now, where it can be worked out"})
		else:
			# Narrow (the inspector): the name with what it does under it, so
			# neither is cut short.
			cols.append({"key": "name", "title": "Upgrade", "min": 100, "tip": "What it does for you now, worked out from your game. Click to buy"})
		cols.append({"key": "cost", "title": "Cost", "width": 88, "align": "right"})
		if key == "does" or key == "group":
			key = ""
		_table = DeskTable.new(cols, key, asc)
		if set_name != "full":
			_table.row_height = 54
		_table.row_clicked.connect(func(id): HeadOfficePage._on_tap(String(id)))
		_list_panel.body.add_child(_table)
		refresh()

	func _cell(uid: String) -> Array:
		if not _cells.has(uid):
			var bx := VBoxContainer.new()
			bx.add_theme_constant_override("separation", 0)
			bx.alignment = BoxContainer.ALIGNMENT_CENTER
			bx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bx.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var nm := UI.label("", Kit.fs_body(), UI.TEXT, true)
			var dl := UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
			for l in [nm, dl]:
				(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
				bx.add_child(l)
			_cells[uid] = [bx, nm, dl]
		return _cells[uid]

	func _icon(uid: String) -> Control:
		if not _icons.has(uid):
			var ic := Icon.new(String(HeadOfficePage.ICONS.get(uid, "sparkle")), UI.SUB_DESK, 16.0)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_icons[uid] = ic
		return _icons[uid]

	func refresh() -> void:
		if _table == null:
			return
		var group_of := {}
		for g in HeadOfficePage.GROUPS:
			for uid in g[1]:
				group_of[uid] = String(g[0])
		var rows: Array = []
		var owned := 0
		var rest := 0.0
		for u in Data.UPGRADES:
			var uid := String(u[0])
			var cost := float(u[3])
			var has := Game.has_up(uid)
			var not_needed := HeadOfficePage.moot(uid)
			if has:
				owned += 1
			elif not not_needed:
				rest += cost
			var does := String(u[2]) if has else ("Managers are already free" if not_needed else HeadOfficePage.change_line(uid, String(u[2])))
			var wait := BusinessPage.eta(cost)
			var tip := String(u[2]) + "."
			if has:
				tip += "\nOwned until you rebirth"
			elif not_needed:
				tip += "\nNot needed: your managers are free"
			elif Game.cash < cost:
				tip += "\nNeed %s more" % Game.money_short(cost - Game.cash) + ("" if wait == "" else " · " + wait)
			else:
				tip += "\nClick to buy for " + Game.money_short(cost)
			var name_cell = String(u[1])
			if _set != "full":
				var c := _cell(uid)
				(c[1] as Label).text = String(u[1])
				(c[1] as Label).add_theme_color_override("font_color", UI.SUB_DESK if has or not_needed else UI.TEXT)
				(c[2] as Label).text = does
				name_cell = c[0]
			rows.append({"id": uid, "lead": _icon(uid), "dim": has or not_needed, "tip": tip,
				"cells": {"name": name_cell, "group": String(group_of.get(uid, "More")), "does": does, "cost": "Owned" if has else ("Not needed" if not_needed else Game.money_short(cost))},
				"sort": {"name": String(u[1]), "cost": cost if not (has or not_needed) else -1.0},
				"colors": {"does": UI.SUB_DESK, "cost": UI.TEXT if Game.cash >= cost else UI.SUB_DESK}})
		_table.set_rows(rows)
		_owned.set_value("%d of %d" % [owned, Data.UPGRADES.size()])
		_left.set_value(Game.money_short(rest) if rest > 0.0 else "Nothing left", UI.TEXT if rest > 0.0 else UI.SUB_DESK)
		var st := Game.away_steps()
		var hn := float(st["hours_now"])
		var full := int(st["level"]) >= int(st["max"])
		_away_val.text = "Up to " + HeadOfficePage.hrs(hn)
		_away_bar.max_value = float(maxi(1, int(st["max"])))
		_away_bar.value = float(st["level"])
		if full:
			_away_btn.text = "Full: %s" % HeadOfficePage.hrs(hn)
			PriceChip.paint(_away_btn, PriceChip.WAIT, false)
			_away_btn.tooltip_text = "Every step bought. Resets when you rebirth"
		else:
			var price := float(st["next_price"])
			_away_btn.text = "+%s · %s" % [HeadOfficePage.hrs(float(st["next_hours"]) - hn), Game.money_short(price)]
			PriceChip.paint(_away_btn, PriceChip.state(Game.cash >= price), false)
			_away_btn.tooltip_text = "Next step: %s. Resets when you rebirth" % HeadOfficePage.hrs(float(st["next_hours"]))
