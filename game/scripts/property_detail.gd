class_name PropertyDetail
extends Page
## An owned property: rent, upgrades and selling (12% tax).

var index := 0
var _place: Label
var _rent: Label
var _sell: Button
var _imps: Array = []
var _tenant: Label
var _tc: TwoCol


func _init(i := 0) -> void:
	index = i
	super(Data.property(i)[0], true)
	wide = true   # landscape: the picture and rent on the left, upgrades on the right


func build() -> void:
	if Kit.desktop:
		Plain.top_fade(self)   # a soft edge under the header once scrolled
		_build_desk()
		return
	var p: Array = Data.property(index)
	_place = UI.label(p[1], UI.FS_SECONDARY, UI.SUB)
	body.add_child(_place)
	var tc := TwoCol.new(0.45, 0.55)
	_tc = tc
	body.add_child(tc)
	var sc := Art.Scene.new(p[3], 16.0)
	sc.seed_id = String(p[0])
	sc.custom_minimum_size = Vector2(0, 140)   # compact, so Sell sits above the bottom bar
	tc.left.add_child(sc)
	# The rent, big: what this home earns you.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	tc.left.add_child(row)
	_rent = UI.display("", 28)
	row.add_child(_rent)
	var ph := UI.label("rent /h", UI.FS_SECONDARY, UI.SUB)
	ph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ph)
	# 1.4: how the tenants have settled (rent and worth grow after you buy).
	_tenant = UI.label("", UI.FS_CAPTION, UI.SUB)
	_tenant.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tc.left.add_child(_tenant)
	var uh := UI.label("Upgrades", UI.FS_BODY, UI.TEXT, true)
	tc.right.add_child(uh)
	var c := card(tc.right)
	for k in range(Data.IMPROVEMENTS.size()):
		if k > 0:
			separator(c)
		var r := Row.new("", "", false)
		r.value_l.custom_minimum_size.x = 92   # every price pill the same width, right-aligned
		r.value_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var kk := k
		r.pressed.connect(func():
			if Game.improve_property(index, kk):
				Kit.tick(20)
				Kit.toast(String(Data.IMPROVEMENTS[kk][0]) + " done", true)
				Game.flush_changes()
			elif not Game.props[str(index)]["imps"][kk]:
				var need := Game.prop_price(index) * float(Data.IMPROVEMENTS[kk][1]) - Game.cash
				if need > 0.0:
					Kit.toast("Need %s more" % Game.money_short(need))
					Motion.shake(r))
		c.add_child(r)
		r.wrap_sub()   # the rent before, after and the gain: wraps, never "..."
		_imps.append(r)
	# Selling is quiet and last (it asks first); it says what you'd get.
	_sell = UI.text_btn("Sell property")
	_sell.pressed.connect(_on_sell)
	Kit.press_fx(_sell)
	tc.right.add_child(_sell)
	Kit.layout_changed.connect(func(_l: bool): _place_sell.call_deferred())
	_place_sell.call_deferred()


func _place_sell() -> void:
	## Upright: Sell is quiet and last, under the upgrades. Side by side it
	## joins the home it sells, under the rent on the left, as an outlined button.
	if not is_instance_valid(_sell) or _tc == null:
		return
	var to: Control = _tc.right if _tc.vertical else _tc.left
	if _sell.get_parent() == to:
		return
	_sell.get_parent().remove_child(_sell)
	to.add_child(_sell)
	if _tc.vertical:
		UI.paint(_sell, Color(0, 0, 0, 0), UI.SUB, 24)   # UI.text_btn's look
	else:
		UI.paint_outline(_sell, UI.TEXT, 24)


func refresh() -> void:
	if Kit.desktop and _rent != null:
		_refresh_desk()
		return
	if _rent == null or not Game.prop_owned(index):
		return
	_rent.text = Game.money_short(Game.prop_rent(index))
	# Side by side the column is narrow: two set lines, never a lone "10h" wrapped under.
	_tenant.text = ("%s\nPays back in %s" if not _tc.vertical else "%s · Pays back in %s") % [_tenant_short(), Plain.dur(Game.prop_payback_h(index) * 3600.0)]
	var st := "Sell for " + Game.money_short(Game.sell_property_value(index))
	if _sell.text != st:
		_sell.text = st
	_place_sell()
	var imps: Array = Game.props[str(index)]["imps"]
	var pick := pick_imp()
	for k in range(_imps.size()):
		var imp: Array = Data.IMPROVEMENTS[k]
		var r: Row = _imps[k]
		var cost := Game.prop_price(index) * float(imp[1])
		# Every row keeps its sub-line, so done rows don't shrink the rhythm.
		# Not bought yet: what it does to this home's rent, before -> after.
		if imps[k]:
			r.set_texts(imp[0], BusinessPage.change_text(_rent_without(k), Game.prop_rent(index)))
		else:
			r.set_texts(imp[0], BusinessPage.change_text(Game.prop_rent(index), _rent_with(k)))
		if imps[k]:
			BusinessPage.plain_value(r, "Done")
			r.value_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT   # one right edge with the waits
		else:
			var can := Game.cash >= cost
			var cst := PriceChip.state(can, k == pick)
			PriceChip.row(r, Game.money_short(cost) if can else PriceChip.wait_text(Game.money_short(cost), cost), cst)
			# A chip sits centred in its pill; plain words (a wait) line up on the right.
			r.value_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if cst == PriceChip.WAIT else HORIZONTAL_ALIGNMENT_CENTER


func _tenant_short() -> String:
	## The phone's tenant line, short enough to sit on one line at 320 units
	## beside the payback ("Rent +4%, rises 23 more days"); the full sentence is in
	## Game.prop_tenant_text() (the tooltip on a computer).
	var days := int(Data.PROP_GROW_DAYS)
	var d := Game.prop_held_days(index)
	var g := int(round(Game.property_rent_growth(index) * 100.0))
	if d >= Data.PROP_GROW_DAYS - 0.001:
		return "Rent +%d%%, at its top" % g
	var left := days - int(d)
	return "Rent +%d%%, rises %d more day%s" % [g, left, "" if left == 1 else "s"]   # plain words (a3 M13)


func pick_imp() -> int:
	## The one filled chip here: the improvement you can pay for now that adds
	## the most rent for its price. -1 when none is in reach.
	var imps: Array = Game.props[str(index)]["imps"]
	var best := -1
	var best_v := 0.0
	var rent := Game.prop_rent(index)
	for k in range(imps.size()):
		var cost := Game.prop_price(index) * float(Data.IMPROVEMENTS[k][1])
		if imps[k] or cost > Game.cash or cost <= 0.0:
			continue
		var v := (_rent_with(k) - rent) / cost
		if best < 0 or v > best_v:
			best = k
			best_v = v
	return best


func _rent_without(k: int) -> float:
	## This home's rent per hour without done improvement k (the same sum as
	## Game.prop_rent), so a done row reads "£248K → £268K /h (+8%)" like the rest.
	var imps: Array = Game.props[str(index)]["imps"]
	var extra := 0.0
	for j in range(imps.size()):
		if imps[j]:
			extra += float(Data.IMPROVEMENTS[j][2])
	var now := Game.prop_rent(index) - Game.prop_lease()   # the lease (1.12.x) never grows with improvements
	return now / (1.0 + extra) * (1.0 + extra - float(Data.IMPROVEMENTS[k][2])) + Game.prop_lease()


func _rent_with(k: int) -> float:
	## This home's rent per hour if improvement k were done as well (the same
	## sum as Game.prop_rent: base rent x (1 + every improvement done)).
	var imps: Array = Game.props[str(index)]["imps"]
	var extra := 0.0
	for j in range(imps.size()):
		if imps[j]:
			extra += float(Data.IMPROVEMENTS[j][2])
	var now := Game.prop_rent(index) - Game.prop_lease()
	return now / (1.0 + extra) * (1.0 + extra + float(Data.IMPROVEMENTS[k][2])) + Game.prop_lease()


func _on_sell() -> void:
	var v := Game.prop_value(index)
	var you_get := Game.money_short(v - v * Data.SELL_TAX)
	Kit.alert("Sell %s?" % Data.property(index)[0],
		"You get %s. Tax %d%%." % [you_get, int(round(Data.SELL_TAX * 100.0))],
		[
			{"text": "Keep", "style": "primary"},
			{"text": "Sell · " + you_get, "style": "secondary", "guard_ms": Kit.LOSS_GUARD_MS, "call": func():
				Game.sell_property(index)
				Kit.toast("Sold")
				pop_page.emit()},
		])


# ---- desktop (Kit.desktop) ---------------------------------------------------
# In the inspector: the picture, the figures, and either the upgrades as a
# table with a buy button on each line (yours) or a buy ticket (not yet
# yours, opened from the market table). Selling sits in the page header.

var _dk_stats: Array = []
var _dk_owned: Control
var _dk_buy_box: Control
var _dk_buy: Button
var _dk_need: Label
var _dk_ups: DeskTable
var _dk_up_btns: Array = []


func _build_desk() -> void:
	var p: Array = Data.property(index)
	var sc := Art.Scene.new(p[3], float(Kit.radius()))
	sc.seed_id = String(p[0])
	sc.custom_minimum_size = Vector2(0, 168)
	body.add_child(sc)
	var fig := DeskPanel.new("")
	body.add_child(fig)
	fig.body.add_child(DeskUI.caption(String(p[1])))
	_dk_stats = Plain.desk_stats(fig.body, [["Rent", "", true], ["Worth", ""], ["Pays back", ""]])
	_rent = _dk_stats[0].val
	_tenant = DeskUI.caption("")
	_tenant.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fig.body.add_child(_tenant)
	_sell = DeskUI.button("Sell", "plain")
	_sell.pressed.connect(_on_sell)
	header_right.add_child(_sell)
	# Yours: the upgrades.
	var up := DeskPanel.new("Upgrades", true)
	body.add_child(up)
	_dk_owned = up
	_dk_ups = DeskTable.new([
		{"key": "name", "title": "Upgrade", "min": 122, "sortable": false},
		{"key": "eff", "title": "Rent/h", "min": 64, "ratio": 1.6, "align": "right", "sortable": false, "tip": "This home's rent an hour now, then with the upgrade"},
		{"key": "buy", "title": "", "width": 112, "align": "right", "sortable": false},
	])
	_dk_ups.selectable = false
	up.body.add_child(_dk_ups)
	for k in range(Data.IMPROVEMENTS.size()):
		var kk := k
		var b := DeskUI.button("", "secondary")
		b.custom_minimum_size = Vector2(112, 32)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func(): _dk_improve(kk, b))
		_dk_up_btns.append(b)
	# Not yours yet: a buy ticket.
	var bt := DeskPanel.new("Buy")
	body.add_child(bt)
	_dk_buy_box = bt
	_dk_buy = DeskUI.button("", "primary")
	_dk_buy.pressed.connect(func():
		if _dk_buy.get_meta("blocked", false):
			Motion.shake(_dk_buy)
			Kit.toast("Need %s more" % Game.money_short(Game.prop_price(index) - Game.cash))
			return
		if Game.buy_property(index):
			Kit.toast("You own " + String(Data.property(index)[0]), true)
			Game.flush_changes())
	bt.body.add_child(_dk_buy)
	_dk_need = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_need.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bt.body.add_child(_dk_need)


func _dk_improve(k: int, b: Button) -> void:
	if Game.improve_property(index, k):
		Kit.tick(20)
		Kit.toast(String(Data.IMPROVEMENTS[k][0]) + " done", true)
		Game.flush_changes()
	elif not Game.props[str(index)]["imps"][k]:
		var need := Game.prop_price(index) * float(Data.IMPROVEMENTS[k][1]) - Game.cash
		if need > 0.0:
			Kit.toast("Need %s more" % Game.money_short(need))
			Motion.shake(b)


func _refresh_desk() -> void:
	var own := Game.prop_owned(index)
	_dk_owned.visible = own
	_sell.visible = own
	_dk_buy_box.visible = not own
	var price := Game.prop_price(index)
	if not own:
		var rent := Game.rent_quote(index)
		_dk_stats[0].cap.text = "Rent"
		_dk_stats[0].set_value(UI.per_h(rent))
		_dk_stats[1].cap.text = "Price"
		_dk_stats[1].set_value(Game.money_short(price))
		_dk_stats[2].set_value(Plain.dur(Game.prop_payback_h(index) * 3600.0))
		_dk_stats[2].tooltip_text = "Price divided by rent, before upgrades"
		_tenant.text = "Rent +%d%% a day once owned, up to +%d%%" % [int(round(Data.PROP_RENT_GROW * 100.0)), int(round(Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS * 100.0))]
		var can := Game.cash >= price
		var bt := ("Buy · " + Game.money_short(price)) if can else ("Need " + Game.money_short(price - Game.cash))
		if _dk_buy.text != bt:
			_dk_buy.text = bt
		Plain.desk_enabled(_dk_buy, can, true)
		var wait := Plain.wait_fix(ItemsPage.wait_text(price))
		_dk_need.text = "Sell tax %d%%" % int(round(Data.SELL_TAX * 100.0)) if can else ("Afford in " + wait if wait != "" else "")
		return
	var rent_now := Game.prop_rent(index)
	_dk_stats[0].cap.text = "Rent"
	_dk_stats[0].set_value(UI.per_h(rent_now))
	_dk_stats[0].tooltip_text = "Rent an hour with the upgrades done"
	_dk_stats[1].cap.text = "Worth"
	_dk_stats[1].set_value(Game.money_short(Game.prop_value(index)))
	_dk_stats[1].tooltip_text = "Sells for %s after %d%% tax" % [Game.money_short(Game.sell_property_value(index)), int(round(Data.SELL_TAX * 100.0))]
	_dk_stats[2].set_value(Plain.dur(Game.prop_payback_h(index) * 3600.0))
	_dk_stats[2].tooltip_text = "Price divided by today's rent"
	_tenant.text = "%s · Worth +%d%%" % [_tenant_short(), int(round(Game.property_value_growth(index) * 100.0))]
	_tenant.tooltip_text = "%s. Worth +%d%% since you bought it." % [Game.prop_tenant_text(index), int(round(Game.property_value_growth(index) * 100.0))]
	_tenant.mouse_filter = Control.MOUSE_FILTER_PASS
	var st := "Sell for " + Game.money_short(Game.sell_property_value(index))
	if _sell.text != st:
		_sell.text = st
	var imps: Array = Game.props[str(index)]["imps"]
	var pick := pick_imp()
	var rows: Array = []
	for k in range(_dk_up_btns.size()):
		var imp: Array = Data.IMPROVEMENTS[k]
		var cost := price * float(imp[1])
		var b: Button = _dk_up_btns[k]
		var cell = b
		var eff := BusinessPage.change_text(_rent_without(k), rent_now, "", false)
		if imps[k]:
			cell = "Done"
			if size.x < 440.0:
				eff = "+" + Game.money_short(rent_now - _rent_without(k))
		else:
			eff = BusinessPage.change_text(rent_now, _rent_with(k), "", false) if size.x >= 440.0 else "+" + Game.money_short(_rent_with(k) - rent_now)   # a small window: the gain alone fits
			var t := "Buy · " + Game.money_short(cost)   # the one price button form
			if b.text != t:
				b.text = t
			PriceChip.paint(b, PriceChip.state(Game.cash >= cost, k == pick), false)
			b.tooltip_text = "Buy for %s: +%d%% rent on this home" % [Game.money(cost), int(float(imp[2]) * 100)]
		rows.append({"id": str(k), "cells": {"name": imp[0], "eff": eff, "buy": cell}, "colors": {"buy": Plain.sub_col(), "eff": UI.TEXT if not imps[k] else Plain.sub_col()}})
	_dk_ups.set_rows(rows)


func _notification(what: int) -> void:
	# Upgrade buttons out of the table (a done upgrade shows "Done") go with the page.
	if what == NOTIFICATION_PREDELETE:
		for b in _dk_up_btns:
			if is_instance_valid(b) and (b as Node).get_parent() == null:
				(b as Node).free()
