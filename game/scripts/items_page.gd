class_name ItemsPage
extends Page
## Items tab: your home and the collections. What they do, in plain words:
## a full set (every item in it) adds its bonus to all income for good, each
## move up the home ladder adds +1%, and any item sells back for 80%.

var _sum_pct: Label
var _sum_cash: Label
var _total: Label
var _casino_row: Row
var _casino_lock: Icon
var _casino_chev: Control
var _cols: TwoColMove
var _relic_sep: Control
var _rows := {}
var _home_art: Control
var _home_kind := ""
var _home_name: Label
var _home_sub: Label
var _steps: Label
var _move: Button
var _next: Label
var _ladder: Array = []


func _init() -> void:
	super("Items")
	wide = true   # wide screens (Plain.two_cols()): the summary on the left, the collections on the right


static func gain_h(delta: float) -> float:
	## Extra income an hour if `delta` were added to the income bonus (full
	## sets and the home add to the same bonus, which the Holding doubles).
	var k := 2.0 if Game.mergers.has("holding") else 1.0
	# r8: of the income the headline shows, an x2 or the well-kept bonus
	# included; it read base_income() and showed two thirds of what was paid.
	return Game.income_per_hour * delta * k / maxf(Game.global_mult(), 0.01)


static func bonus_now() -> float:
	## Income bonus from your home and full sets together.
	var b := Data.HOME_BONUS * float(Game.home)
	for c in Game.collections():
		if Game.collection_done(String(c["id"])):
			b += float(c["bonus"])
	return b


static func wait_text(cost: float) -> String:
	## Roughly how long until you can afford it. Game.afford_text() counts
	## tapping too (day 1: "a few minutes of tapping").
	if Kit.desktop:
		# A computer: the one duration style (UI.dur), "1d 5h", "45m of tapping".
		var plan: Dictionary = Game.afford_plan(cost)
		var s := float(plan.get("s", 0.0))
		if s <= 0.0 or s == INF:
			return ""
		# An estimate reads rounded: whole days from 2 days, whole hours from 2 hours.
		if s >= 2.0 * 86400.0:
			s = roundf(s / 86400.0) * 86400.0
		elif s >= 2.0 * 3600.0:
			s = roundf(s / 3600.0) * 3600.0
		if s > 60.0 * 86400.0:
			return Plain.long_wait(s)   # "4.5 years", not "1636d"
		return UI.dur(s) + (" of tapping" if bool(plan.get("tap", false)) else "")
	return Game.afford_text(cost)


static func pct(v: float) -> String:
	return "+%d%%" % int(round(v * 100.0))


func build() -> void:
	if Kit.desktop:
		_build_desk()
		return
	# What all of this does for you, before anything asks for money.
	var sc := card()
	var sp := padded(sc, 16, 14)
	sp.add_theme_constant_override("separation", 4)
	sp.add_child(UI.label("Items bonus · Sells back %d%%" % int(round(Data.ITEM_RESALE * 100.0)), UI.FS_CAPTION, UI.SUB))
	var sh := HBoxContainer.new()
	sp.add_child(sh)
	_sum_pct = UI.display("+0%", 28)
	_sum_pct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(_sum_pct)
	_sum_cash = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	_sum_cash.size_flags_vertical = Control.SIZE_SHRINK_END   # sits on the big number's baseline
	sh.add_child(_sum_cash)

	# Home: where you live, and the next step up.
	var hc := card()
	# The home picture is a button: tap it to look inside (1.2).
	var hb := Button.new()
	hb.focus_mode = Control.FOCUS_NONE
	hb.flat = true
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		hb.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	hb.custom_minimum_size = Vector2(0, 76)
	hb.clip_contents = true
	hb.pressed.connect(_look_inside)
	Kit.press_fx(hb)
	hc.add_child(hb)
	_home_art = Control.new()
	_home_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_child(_home_art)
	# Name and bonus, with "Look inside" as a clear row of its own (never
	# text over the art).
	var hp := padded(hc, 16, 4)
	var nh := HBoxContainer.new()
	hp.add_child(nh)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 2)
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(nv)
	_home_name = UI.label("", UI.FS_BODY, UI.TEXT, true)
	nv.add_child(_home_name)
	_home_sub = UI.label("", UI.FS_CAPTION, UI.SUB)
	_home_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # one line on phones; two on a fold's cover
	nv.add_child(_home_sub)
	var inside := UI.pill("Look inside", UI.RAISED, UI.TEXT, 15, 24)
	Plain.outline(inside)   # Move is the filled one; this is a way in, not a purchase
	inside.custom_minimum_size = Vector2(0, UI.BTN_H)
	inside.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.pressed.connect(_look_inside)
	Kit.press_fx(inside)
	nh.add_child(inside)
	# The ladder: one small step mark per home, lit up to where you are.
	var lad := HBoxContainer.new()
	lad.add_theme_constant_override("separation", 4)
	lad.custom_minimum_size = Vector2(0, 28)
	hp.add_child(lad)
	for i in range(Data.HOMES.size()):   # the first home included, as on the home page
		var sq := ColorRect.new()
		sq.custom_minimum_size = Vector2(0, 6)
		sq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sq.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lad.add_child(sq)
		_ladder.append(sq)
	_steps = UI.label("", UI.FS_CAPTION, UI.SUB)
	_steps.custom_minimum_size = Vector2(40, 0)
	_steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lad.add_child(_steps)
	# A normal-height button: lit when you can move, a quiet row with the
	# wait inside it when you can't (never a big greyed-out call to action).
	_move = button("", true, _on_move)
	_move.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # r7: at Large and Extra text the wait pushed the page off the right
	hp.add_child(_move)
	_next = UI.label("", UI.FS_CAPTION, UI.SUB)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # one line on phones; two on a fold's cover
	hp.add_child(_next)

	# The casino lives with your lifestyle.
	var cc := card()
	_casino_row = Row.new()
	_casino_row.set_lead(Lazy.Later.new(Lazy.casino_art.bind("roulette", 44.0), 44.0))   # the casino compiles when first shown
	# Locked: a lock where the value goes, and the art dimmed.
	_casino_lock = Icon.new("lock", UI.SUB, 18.0)
	_casino_lock.size_flags_horizontal = Control.SIZE_SHRINK_END
	_casino_row.value_l.get_parent().add_child(_casino_lock)
	_casino_chev = _casino_row._h.get_child(_casino_row._h.get_child_count() - 1)   # no chevron while locked
	_casino_row.pressed.connect(func():
		Kit.tick()
		if Game.night_offered() and not Game.night_start():
			return   # C5: the Casino night starts here too
		push_page.emit(Lazy.casino_page()))
	cc.add_child(_casino_row)
	# The Casino comes first on the tab, so it is easy to find (a3 H4).
	body.move_child(cc.get_parent(), sc.get_parent().get_index())

	_total = section("Collections")   # right: "Complete 2 / 6"
	var list := card()
	var all_cols: Array = Data.COLLECTIONS + [Data.RELICS]   # relics show once unlocked in the tree
	for i in range(all_cols.size()):
		if i > 0:
			separator(list)
			if i == all_cols.size() - 1:
				_relic_sep = list.get_child(list.get_child_count() - 1)
		var col: Dictionary = all_cols[i]
		var r := Row.new()
		var cid: String = col["id"]
		r.set_lead(ItemArt.new(cid, 5, 44.0))   # each set shows its top item
		r.pressed.connect(func():
			Kit.tick()
			push_page.emit(CollectionPage.new(cid)))
		list.add_child(r)
		_rows[cid] = r
	# Wide: casino, summary and home on the left; the collections on the right.
	_cols = TwoColMove.new(body, [cc.get_parent(), sc.get_parent(), hc.get_parent()], [_total.get_parent(), list.get_parent()], 0.5)
	_fit_cols.call_deferred()
	Kit.layout_changed.connect(_fit_cols)   # after TwoColMove's own Kit.wide
	resized.connect(_fit_cols.bind(false), CONNECT_DEFERRED)   # a resize within one size class


func _fit_cols(_l := false) -> void:
	_cols.apply(Plain.two_cols())


func refresh() -> void:
	if _total == null:
		return
	if Kit.desktop:
		_dk_refresh()
		return
	var night := Game.night_offered()   # C5: a free visit waits: the row opens it
	var open := Game.casino_open() or night
	if night:
		_casino_row.set_texts("Casino night", "A free pile of chips, one visit", "")
	elif open:
		# A very narrow row (a fold's cover): the amount without "Chips".
		# So does a small phone with scientific numbers: "Free spin ready" was cut (r18).
		var narrow := Kit.narrow()
		var long := Kit.screen().x < 380.0 and Game.money_short(Game.chips()).length() > 7
		_casino_row.set_texts("Casino", "Free spin ready" if Game.wheel_ready() else "", (("" if narrow or (long and Game.wheel_ready()) else "Chips ") + Game.money_short(Game.chips())) if Game.chips() >= 0.01 else "")
		_casino_row.sub_l.add_theme_color_override("font_color", UI.GOLD if Game.wheel_ready() else UI.SUB)
		_casino_row.sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if narrow else TextServer.AUTOWRAP_OFF
		# A clipped wrapping label is 1 px high: narrow rows wrap and grow instead.
		_casino_row.sub_l.clip_text = not narrow
		_casino_row.sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if narrow else TextServer.OVERRUN_TRIM_ELLIPSIS
		if narrow:
			_casino_row.grow_to_fit()
	else:
		_casino_row.set_texts("Casino", Game.casino_lock_words(), "")
		if not Kit.desktop:
			_casino_row.wrap_sub()
	_casino_row.lead.modulate.a = 1.0 if open else 0.35
	_casino_chev.visible = open
	_casino_row.title_l.add_theme_color_override("font_color", UI.TEXT if open else UI.SUB)
	_casino_lock.visible = not open
	_casino_row.value_l.visible = open
	var now := bonus_now()
	_sum_pct.text = pct(now)
	_sum_cash.text = ("+" + Game.money_short(gain_h(now)) + " /h") if now > 0.0 and Game.base_income() > 0.0 else ""
	var h: Array = Data.HOMES[Game.home]
	if _home_kind != String(h[3]):
		_home_kind = h[3]
		for ch in _home_art.get_children():
			ch.queue_free()
		var sc := Art.Scene.new(h[3], 16.0)
		sc.seed_id = String(h[0])
		sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_home_art.add_child(sc)
	_home_name.text = h[0]
	var step := int(round(Data.HOME_BONUS * 100.0))
	_home_sub.text = ("+%d%% income per move" % step) if Game.home == 0 else ("+%d%% income" % (step * Game.home))
	for i in range(_ladder.size()):
		_ladder[i].color = UI.TEXT if i <= Game.home else UI.RAISED
	_steps.text = "%d / %d" % [Game.home + 1, _ladder.size()]
	var nc := Game.next_home_cost()
	_move.visible = nc > 0.0
	if nc > 0.0:
		var can := Game.cash >= nc
		var wait := wait_text(nc)
		if can:
			_move.text = "Move up · " + Game.money_short(nc)
		else:
			_move.text = Game.money_short(nc) + ((" · Afford in " + wait) if wait != "" else "")
		Page.set_enabled(_move, can)
		var g := gain_h(Data.HOME_BONUS)
		_next.text = "Next: %s +%d%%" % [String(Data.HOMES[Game.home + 1][0]), step] + ((" · +" + Game.money_short(g) + " /h") if g >= 1.0 else "")
	else:
		_next.text = "Top home"
	var done := 0
	var relics := Game.rb("u_relics") > 0.0
	_rows["relics"].visible = relics
	if _relic_sep:
		_relic_sep.visible = relics
	for col in Game.collections():
		var cid: String = col["id"]
		var n := Game.collection_count(cid)
		var total: int = col["items"].size()
		var b := float(col["bonus"])
		var sub := ""
		if n == total:
			done += 1
			sub = "Done · %s" % pct(b)
		else:
			sub = "%s income" % pct(b)   # the £ an hour lives on the set's page
		var r: Row = _rows[cid]
		r.set_texts(col["name"], sub, "%d / %d" % [n, total])
	_total.text = "%d/%d done" % [done, Game.collections().size()]


class CollectionPage extends Page:
	## One set: what finishing it gives, how far you are, and each item with
	## what buying it does.
	var cid := ""
	var _hero_art: ItemArt
	var _bonus: Label
	var _gain: Label
	var _bar: ProgressBar
	var _have: Label
	var _left: Label
	var _rows: Array = []
	var _bought_at := {}  # row index -> ms; a quick second tap must not offer to sell
	var _two: TwoColMove

	func _init(c := "") -> void:
		cid = c
		super(Game.collection(c)["name"], true)
		wide = true   # wide screens (Plain.two_cols()): the set card on the left, the items on the right

	func build() -> void:
		if Kit.desktop:
			_build_desk()
			return
		var col := Game.collection(cid)
		# The reward, first and big.
		var hc := card()
		var hp := padded(hc, 16, 14)
		hp.add_theme_constant_override("separation", 10)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 14)
		hp.add_child(top)
		_hero_art = ItemArt.new(cid, col["items"].size() - 1, 72.0)
		_hero_art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(_hero_art)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(tv)
		tv.add_child(UI.label("Full set bonus", UI.FS_CAPTION, UI.SUB))
		_bonus = UI.display("", 28)
		tv.add_child(_bonus)
		_gain = UI.label("", UI.FS_CAPTION, UI.SUB)
		tv.add_child(_gain)
		# How far through the set you are, and what's left to pay.
		_bar = ProgressBar.new()
		_bar.show_percentage = false
		_bar.max_value = col["items"].size()
		_bar.custom_minimum_size = Vector2(0, 6)
		_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar.add_theme_stylebox_override("background", UI.box(UI.TRACK, 3))
		_bar.add_theme_stylebox_override("fill", UI.box(UI.TEXT, 3))
		hp.add_child(_bar)
		var lh := HBoxContainer.new()
		hp.add_child(lh)
		_have = UI.label("", UI.FS_CAPTION, UI.SUB)
		_have.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lh.add_child(_have)
		_left = UI.label("", UI.FS_CAPTION, UI.SUB)
		lh.add_child(_left)
		var list := card()
		for i in range(col["items"].size()):
			if i > 0:
				separator(list)
			var r := Row.new("", "", false)
			var idx := i
			r.set_lead(ItemArt.new(cid, i, 48.0))   # each item has its own picture
			r.set_meta("fixed_h", true)   # set_texts would reset it to 56 or 60 by its sub-line
			r.custom_minimum_size.y = 64   # every row the same height, with or without a sub-line (as tall as the 48 px art needs)
			r.pressed.connect(func(): _tap(idx))
			list.add_child(r)
			_rows.append(r)
		_two = TwoColMove.new(body, [hc.get_parent()], [list.get_parent()])
		_fit_cols.call_deferred()
		Kit.layout_changed.connect(_fit_cols)   # after TwoColMove's own Kit.wide
		resized.connect(_fit_cols.bind(false), CONNECT_DEFERRED)   # a resize within one size class

	func _fit_cols(_l := false) -> void:
		_two.apply(Plain.two_cols())

	func _bonus_text() -> String:
		return ItemsPage.pct(float(Game.collection(cid)["bonus"])) + " income"

	func refresh() -> void:
		if Kit.desktop:
			if _dk_t != null:
				_refresh_desk()
			return
		var col := Game.collection(cid)
		var total: int = col["items"].size()
		var have := Game.collection_count(cid)
		var done := Game.collection_done(cid)
		var b := float(col["bonus"])
		# The set's top piece, always drawn properly; faded until the set is done.
		_hero_art.set_owned(true)
		_hero_art.modulate.a = 1.0 if done else 0.55
		_bonus.text = _bonus_text()
		var g := ItemsPage.gain_h(b)
		if done:
			_gain.text = "Until you rebirth" + ((" · +" + Game.money_short(g) + " /h") if g >= 1.0 else "")
		else:
			_gain.text = ("+" + Game.money_short(g) + " /h now") if g >= 1.0 else "Adds to all income"
		_bar.value = have
		_have.text = "%d/%d" % [have, total]
		var cost_left := 0.0
		for i in range(total):
			if not Game.item_owned(cid, i):
				cost_left += float(col["items"][i][1])
		_left.text = "" if done else Game.money_short(cost_left) + " left"
		var next := -1
		for i in range(_rows.size()):
			var it: Array = col["items"][i]
			var r: Row = _rows[i]
			(r.lead as ItemArt).set_owned(Game.item_owned(cid, i))
			var price := float(it[1])
			if Game.item_owned(cid, i):
				r.set_texts(it[0], "Owned")
				# Plain text: selling is there if you want it, never a call to action.
				BusinessPage.plain_value(r, "Sell " + Game.money_short(price * Data.ITEM_RESALE), UI.SUB)
				continue
			var can := Game.cash >= price
			# Only the next one to buy says what it does (repeating it on
			# every row was noise); the last missing one says it finishes.
			var sub := "Last one" if have == total - 1 else ""
			if next < 0:
				next = i
				var wait := ItemsPage.wait_text(price)
				if sub == "":
					sub = "Next"
				if not can and wait != "":
					sub = "Afford in " + wait   # one idea per line, so "4 min of tapping" fits
			r.set_texts(it[0], sub)
			# Only the next one is a chip, filled when you can pay (the list's one
			# best buy, PriceChip); every other price is plain text, dimmer when
			# out of reach. Its wait is already on the row's sub-line.
			if i == next:
				PriceChip.row(r, Game.money_short(price), PriceChip.state(can, true))
			else:
				Plain.price(r, Game.money_short(price), UI.TEXT if can else UI.SUB)

	# ---- desktop (Kit.desktop) -----------------------------------------------
	# In the inspector: the reward and progress in one panel, then the items
	# as a table with a Buy (or Sell) button on each line.

	var _dk_t: DeskTable
	var _dk_btns: Array = []

	func _build_desk() -> void:
		var col := Game.collection(cid)
		var hp := DeskPanel.new("")
		body.add_child(hp)
		var top := Plain.desk_row(14)
		hp.body.add_child(top)
		_hero_art = ItemArt.new(cid, col["items"].size() - 1, 64.0)
		_hero_art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(_hero_art)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(tv)
		tv.add_child(DeskUI.caption("Full set bonus"))
		_bonus = UI.display("", Kit.fs_figure())
		tv.add_child(_bonus)
		_gain = DeskUI.caption("")
		tv.add_child(_gain)
		_bar = Plain.desk_bar(4.0)
		_bar.max_value = col["items"].size()
		hp.body.add_child(_bar)
		var lh := Plain.desk_row(8)
		hp.body.add_child(lh)
		_have = DeskUI.caption("")
		_have.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lh.add_child(_have)
		_left = DeskUI.caption("")
		lh.add_child(_left)
		var ip := DeskPanel.new("Items", true)
		body.add_child(ip)
		_dk_t = DeskTable.new([
			{"key": "name", "title": "Item", "min": 100, "semibold": true, "sortable": false},
			{"key": "price", "title": "Price", "width": 64, "align": "right", "sortable": false},
			{"key": "act", "title": "", "width": 66, "align": "right", "sortable": false},
		])
		_dk_t.selectable = false
		_dk_t.row_height = 48
		ip.body.add_child(_dk_t)
		for i in range(col["items"].size()):
			var idx := i
			var art := ItemArt.new(cid, i, 40.0)   # 40 and up draws the fine marks that tell the six apart
			art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_rows.append(art)
			var b := DeskUI.button("", "secondary")
			b.custom_minimum_size = Vector2(68, 28)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.pressed.connect(func(): _tap(idx))
			_dk_btns.append(b)

	func _refresh_desk() -> void:
		var col := Game.collection(cid)
		var items: Array = col["items"]
		var total: int = items.size()
		var have := Game.collection_count(cid)
		var done := Game.collection_done(cid)
		var b := float(col["bonus"])
		_hero_art.set_owned(true)
		_hero_art.modulate.a = 1.0 if done else 0.55
		_bonus.text = _bonus_text()
		var g := ItemsPage.gain_h(b)
		if done:
			_gain.text = "Until you rebirth" + ((" · " + UI.per_h(g, true)) if g >= 1.0 else "")
		else:
			_gain.text = (UI.per_h(g, true) + " now") if g >= 1.0 else "Adds to all income"
		_bar.value = have
		_have.text = "%d/%d" % [have, total]
		var cost_left := 0.0
		for i in range(total):
			if not Game.item_owned(cid, i):
				cost_left += float(items[i][1])
		_left.text = "" if done else Game.money_short(cost_left) + " left"
		var rows: Array = []
		var next := -1
		for i in range(total):
			var it: Array = items[i]
			var price := float(it[1])
			var own := Game.item_owned(cid, i)
			(_rows[i] as ItemArt).set_owned(own)
			var bt: Button = _dk_btns[i]
			var tip := ""
			if own:
				bt.text = "Sell"
				Page.set_enabled(bt, true, false)   # the same outlined button as Buy, so it reads as one
				bt.tooltip_text = "Sell for %s (%d%%)" % [Game.money_short(price * Data.ITEM_RESALE), int(round(Data.ITEM_RESALE * 100.0))]
				tip = "Owned"
			else:
				if next < 0:
					next = i
				var can := Game.cash >= price
				bt.text = "Buy"
				PriceChip.paint(bt, PriceChip.state(can, i == next))   # filled only for the next one you can pay
				var wait := ItemsPage.wait_text(price)
				bt.tooltip_text = ("Buy for " + Game.money(price)) if can else ("Need %s more" % Game.money_short(price - Game.cash) + (" · Afford in " + wait if wait != "" else ""))
				tip = "Last one" if have == total - 1 else ("Next" if i == next else "")
			rows.append({"id": str(i), "lead": _rows[i], "tip": (String(it[0]) + ("\n" + tip if tip != "" else "")),
				"cells": {"name": it[0], "price": "Owned" if own else Game.money_short(price), "act": bt},
				"colors": {"price": Plain.sub_col() if own or Game.cash < price else UI.TEXT}})
		_dk_t.set_rows(rows)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			for n in _dk_btns + _rows:
				if is_instance_valid(n) and (n as Node).get_parent() == null:
					(n as Node).free()

	func _tap(i: int) -> void:
		var it: Array = Game.collection(cid)["items"][i]
		if Game.item_owned(cid, i):
			if Time.get_ticks_msec() - int(_bought_at.get(i, -100000)) < 600:
				return  # double tap after buying: ignore, don't offer to sell
			var note := "The set bonus stops." if Game.collection_done(cid) else ""
			Kit.alert("Sell for %s (%d%%)?" % [Game.money_short(float(it[1]) * Data.ITEM_RESALE), int(round(Data.ITEM_RESALE * 100.0))], note, [
				{"text": "Keep", "style": "primary"},
				{"text": "Sell", "style": "secondary", "call": func():
					Game.sell_item(cid, i)
					Kit.toast("Sold")},
			])
		elif Game.buy_item(cid, i):
			_bought_at[i] = Time.get_ticks_msec()
			Kit.tick(20)
			if Game.collection_done(cid):
				Kit.haptic("success")
				Kit.toast("Set done · " + _bonus_text() + " until you rebirth", true)
			else:
				Kit.toast("Bought %s · %d of %d" % [String(it[0]), Game.collection_count(cid), Game.collection(cid)["items"].size()], true)
		else:
			Kit.toast("Need " + Game.money_short(float(it[1]) - Game.cash) + " more")


func _look_inside() -> void:
	Kit.tick()
	push_page.emit(HomePage.new())


func _on_move() -> void:
	var nc := Game.next_home_cost()
	if nc <= 0.0:
		return
	var nh: Array = Data.HOMES[Game.home + 1]
	Kit.sheet(nh[0], "+%d%% income until you rebirth" % int(round(Data.HOME_BONUS * 100.0)), [
		{"text": "Move for " + Game.money_short(nc), "style": "primary", "call": func():
			if Game.move_home():
				Kit.haptic("success")
				Motion.pop(_home_name, 1.08)
				Kit.toast("Moved to " + String(nh[0]), true)},
		{"text": "Not yet", "style": "plain"},
	])


# ---- desktop (Kit.desktop) ---------------------------------------------------
# The bonus in figures across the top; the collections as a grid of tiles
# (full rows: 6, 3 or 2 across for six sets; hover for what is in the set,
# click to open it in the inspector) and under it the next item to buy in
# each set (its price, and when you can afford it); your home and the casino
# in a column beside them, or above them when the page is narrow. Panels end
# at their content.

const DK_TILE_W := 280.0
const DK_ART := 112.0          # a set's art on its card
const DK_LEFT_W := 340.0
var _dk_stats: Array = []
var _dk_how: Label   # the line under the figures: the bonus's base, how sets work
var _dk_top_line: Control
var _dk_top: BoxContainer     # the strip: the figures beside the next buy
var _dk_split: BoxContainer
var _dk_left: VBoxContainer
var _dk_grid: GridContainer
var _dk_sets: DeskPanel
var _dk_tiles := {}       # collection id -> {btn, bar, count, bonus, art}
var _dk_home: DeskPanel
var _dk_casino: DeskPanel
var _dk_main: VBoxContainer   # the sets and the next buys
var _dk_n := -1              # how many sets the grid was tiled for
var _dk_buy: Button           # the strip's next item: the page's one pale button
var _dk_buy_cap: Label
var _dk_nx: VBoxContainer     # its corner of the strip (narrower beside the side panel)
var _dk_buy_key := ""         # "cid:i" the button buys
var _dk_cas_sub: Label
var _dk_cas_btn: Button
var _dk_cas_art: Control
var _dk_wide := -1


func _fit_column() -> void:
	if Kit.desktop:
		Plain.desk_fit(self)
		_dk_arrange()
		return
	super()


func _build_desk() -> void:
	# The strip: the bonus, what it adds, and the next item to buy (the
	# cheapest one you don't own in any set) as the page's one pale button.
	var sp := DeskPanel.new("")
	body.add_child(sp)
	var row := BoxContainer.new()   # stacked beside an open inspector (_dk_arrange)
	row.add_theme_constant_override("separation", 24)
	sp.body.add_child(row)
	_dk_top = row
	var stats := Plain.desk_row(24)
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(stats)
	for spec in [["Items bonus", "Sets and home, until you rebirth", true], ["Adds", "", false]]:
		var st := DeskPanel.Stat.new(String(spec[0]), String(spec[1]), bool(spec[2]))
		st.custom_minimum_size.x = 120
		stats.add_child(st)
		_dk_stats.append(st)
	_sum_pct = _dk_stats[0].val
	_dk_how = DeskUI.caption("")   # its words are the bonus's tooltip
	_dk_how.visible = false
	sp.body.add_child(_dk_how)
	_dk_top_line = DeskUI.hairline(true)
	row.add_child(_dk_top_line)
	var nx := VBoxContainer.new()
	nx.add_theme_constant_override("separation", 4)
	_dk_nx = nx
	nx.custom_minimum_size.x = 260
	nx.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(nx)
	_dk_buy_cap = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_buy_cap.clip_text = true
	_dk_buy_cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nx.add_child(_dk_buy_cap)
	_dk_buy = DeskUI.button("", "primary")
	_dk_buy.name = "NextItem"
	_dk_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dk_buy.pressed.connect(_dk_on_buy)
	nx.add_child(_dk_buy)
	_dk_split = BoxContainer.new()
	_dk_split.add_theme_constant_override("separation", 16)
	body.add_child(_dk_split)
	_dk_main = Plain.desk_col(16)
	_dk_left = Plain.desk_col(16)
	_dk_left.size_flags_horizontal = Control.SIZE_FILL
	_dk_left.custom_minimum_size.x = DK_LEFT_W
	# Collections: one large card per set, its art first.
	_dk_sets = DeskPanel.new("Collections")
	_total = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_sets.header_right.add_child(_total)
	_dk_grid = GridContainer.new()
	_dk_grid.add_theme_constant_override("h_separation", 12)
	_dk_grid.add_theme_constant_override("v_separation", 12)
	_dk_sets.body.add_child(_dk_grid)
	for col in Data.COLLECTIONS + [Data.RELICS]:
		_dk_grid.add_child(_dk_tile(col))
	_dk_main.add_child(_dk_sets)
	_dk_split.add_child(_dk_main)
	_dk_split.add_child(_dk_left)
	# Home: the picture, the ladder, the next move.
	_dk_home = DeskPanel.new("Home")
	_dk_left.add_child(_dk_home)
	var inside := DeskUI.button("Look inside", "plain")
	inside.custom_minimum_size.y = 28
	inside.pressed.connect(_look_inside)
	_dk_home.header_right.add_child(inside)
	var hb := Button.new()
	hb.focus_mode = Control.FOCUS_NONE
	hb.tooltip_text = "Look inside"
	for st in ["normal", "pressed", "focus", "disabled"]:
		hb.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var ring := UI.box(Color(0, 0, 0, 0), Kit.radius())
	ring.draw_center = false
	ring.set_border_width_all(1)
	ring.border_color = Plain.sub_col()
	hb.add_theme_stylebox_override("hover", ring)   # the picture is a way in: a thin edge on hover
	hb.set_meta("own_hover", true)
	hb.custom_minimum_size = Vector2(0, 112)
	hb.clip_contents = true
	hb.pressed.connect(_look_inside)
	_dk_home.body.add_child(hb)
	_home_art = Control.new()
	_home_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_child(_home_art)
	_home_name = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_dk_home.body.add_child(_home_name)
	_home_sub = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_home.body.add_child(_home_sub)
	var lad := Plain.desk_row(3)
	_dk_home.body.add_child(lad)
	for i in range(Data.HOMES.size()):   # one mark per home, the first included (home 7 of 9, as its page says)
		var sq := ColorRect.new()
		sq.custom_minimum_size = Vector2(0, 4)
		sq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sq.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lad.add_child(sq)
		_ladder.append(sq)
	_steps = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_steps.custom_minimum_size = Vector2(40, 0)
	_steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lad.add_child(_steps)
	_move = DeskUI.button("", "primary")
	_move.pressed.connect(func():
		if _move.get_meta("blocked", false):
			Motion.shake(_move)
			return
		_on_move())
	_dk_home.body.add_child(_move)
	_next = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dk_home.body.add_child(_next)
	# The casino: a line and a way in.
	_dk_casino = DeskPanel.new("Casino")
	_dk_left.add_child(_dk_casino)
	var ch := Plain.desk_row(12)
	_dk_casino.body.add_child(ch)
	_dk_cas_art = Lazy.Later.new(Lazy.casino_art.bind("roulette", 36.0), 36.0)   # the casino compiles when first shown
	_dk_cas_art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(_dk_cas_art)
	_dk_cas_sub = UI.label("", Kit.fs_secondary(), Plain.sub_col())
	_dk_cas_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dk_cas_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_cas_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ch.add_child(_dk_cas_sub)
	_dk_cas_btn = DeskUI.button("Open", "secondary")
	_dk_cas_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_cas_btn.pressed.connect(func():
		Kit.tick()
		if Game.night_offered() and not Game.night_start():
			return   # C5: the Casino night starts here too
		push_page.emit(Lazy.casino_page()))
	ch.add_child(_dk_cas_btn)


func _dk_tile(col: Dictionary) -> Control:
	## One set as a large card: its top item drawn big on a quiet stage, the
	## name with how many you own, a bar, the bonus and the next item.
	## Hover for every item in the set; a click opens it in the inspector.
	var cid: String = col["id"]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(DK_TILE_W, 0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := UI.box(UI.BG, Kit.radius())
	n.set_border_width_all(1)
	n.border_color = UI.DESK_LINE
	var hv := n.duplicate() as StyleBoxFlat
	hv.bg_color = UI.BG.lerp(UI.TEXT, 0.06)
	hv.border_color = UI.DIM
	var pr := n.duplicate() as StyleBoxFlat
	pr.bg_color = UI.BG.lerp(UI.TEXT, 0.1)
	for st in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.set_meta("own_hover", true)
	b.pressed.connect(func():
		Kit.tick()
		push_page.emit(CollectionPage.new(cid)))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	b.add_child(v)
	# The stage: the art centred on a panel-toned band across the top.
	var stage := PanelContainer.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UI.box(UI.BG.lerp(UI.TEXT, 0.035), Kit.radius() - 1)   # a step up from the card, so the art sits on its own stage
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	stage.add_theme_stylebox_override("panel", sb)
	stage.custom_minimum_size.y = DK_ART + 32.0
	v.add_child(stage)
	var art := ItemArt.new(cid, (col["items"] as Array).size() - 1, DK_ART)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stage.add_child(art)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 16)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 14)
	v.add_child(m)
	var tv := VBoxContainer.new()
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_theme_constant_override("separation", 8)
	m.add_child(tv)
	var h1 := Plain.desk_row(8)
	tv.add_child(h1)
	var name_l := UI.label(String(col["name"]), Kit.fs_section(), UI.TEXT, true)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h1.add_child(name_l)
	var cnt := UI.label("", Kit.fs_secondary(), Plain.sub_col())
	cnt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h1.add_child(cnt)
	var bar := Plain.desk_bar(4.0)
	bar.max_value = (col["items"] as Array).size()
	tv.add_child(bar)
	var h2 := Plain.desk_row(8)
	tv.add_child(h2)
	var bon := UI.label("", Kit.fs_secondary(), Plain.sub_col(), true)
	bon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(bon)
	var nxt := UI.label("", Kit.fs_secondary(), Plain.sub_col())
	nxt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	nxt.clip_text = true
	nxt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(nxt)
	# The layout needs the card's own height: the column sizes the button.
	v.resized.connect(func(): b.custom_minimum_size.y = v.get_combined_minimum_size().y + 2.0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 1   # inside the card's 1 px edge
	v.offset_top = 1
	v.offset_right = -1
	v.offset_bottom = -1
	_dk_tiles[cid] = {"btn": b, "bar": bar, "count": cnt, "bonus": bon, "art": art, "next": nxt}
	return b


func _dk_arrange() -> void:
	if _dk_split == null:
		return
	var cw := Plain.desk_width()
	var tight := cw < 620.0   # the inspector is open on a small window
	if _dk_top.vertical != tight:
		_dk_top.vertical = tight
		_dk_top.add_theme_constant_override("separation", 12 if tight else 24)
		_dk_top_line.visible = not tight
	var wide := cw >= DK_LEFT_W + 16.0 + 2.0 * DK_TILE_W + 12.0 + 32.0
	_dk_nx.custom_minimum_size.x = 260.0 if cw >= 640.0 else 160.0   # r7: at 1024 the side panel covered the page's buttons
	if int(wide) != _dk_wide:
		_dk_wide = int(wide)
		_dk_split.vertical = not wide
		_dk_left.custom_minimum_size.x = DK_LEFT_W if wide else 0.0
		# Narrow: home and the casino first (as on phones), then the sets.
		_dk_split.move_child(_dk_left, 0 if not wide else 1)
	var gw := (cw - (DK_LEFT_W + 16.0 if wide else 0.0)) - 32.0
	_dk_n = Game.collections().size()
	_dk_grid.columns = full_rows(_dk_n, clampi(int((gw + 12.0) / (DK_TILE_W + 12.0)), 1, 4))
static func full_rows(n: int, most: int) -> int:
	## Tiles a row so the grid has no half-empty last row where it can: the
	## most columns (up to `most`) that leave the fewest gaps (6 sets: 6, 3
	## or 2 across; 7: 7, else 4 and 3).
	var best := clampi(most, 1, maxi(1, n))
	var gaps := 1 << 20
	for c in range(clampi(most, 1, maxi(1, n)), 1, -1):
		var g := (c - n % c) % c
		if g < gaps:
			gaps = g
			best = c
	return best


func _dk_refresh() -> void:
	var now := bonus_now()
	_dk_stats[0].set_value(pct(now))
	_dk_stats[1].set_value(UI.per_h(gain_h(now), true) if now > 0.0 and Game.base_income() > 0.0 else "-")
	# Name the base: the bonus is a % of income without this kind of bonus (gain_h).
	var before := gain_h(1.0)
	var based := now > 0.0 and before > 0.0
	_dk_stats[1].tooltip_text = ("%s of %s (income without sets, home and medals)" % [pct(now), UI.per_h(before)]) if based else "Per hour, at your income now"
	var ht := ("%s of %s (income without sets, home and medals)\n" % [pct(now), UI.per_h(before)] if based else "") + "Items sell back for %d%%" % int(round(Data.ITEM_RESALE * 100.0))
	if _dk_how.text != ht:
		_dk_how.text = ht
		_dk_stats[0].tooltip_text = "Sets and home, until you rebirth\n" + ht
	# Home.
	var h: Array = Data.HOMES[Game.home]
	if _home_kind != String(h[3]):
		_home_kind = h[3]
		for c in _home_art.get_children():
			c.queue_free()
		var sc := Art.Scene.new(h[3], float(Kit.radius()))
		sc.seed_id = String(h[0])
		sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_home_art.add_child(sc)
	_home_name.text = h[0]
	var step := int(round(Data.HOME_BONUS * 100.0))
	_home_sub.text = ("+%d%% income per move" % step) if Game.home == 0 else ("+%d%% income" % (step * Game.home))
	for i in range(_ladder.size()):
		_ladder[i].color = UI.TEXT if i <= Game.home else UI.RAISED
	_steps.text = "%d / %d" % [Game.home + 1, _ladder.size()]
	var nc := Game.next_home_cost()
	_move.visible = nc > 0.0
	if nc > 0.0:
		var can := Game.cash >= nc
		var wait := wait_text(nc)
		var t := ("Move up · " + Game.money_short(nc)) if can else Game.money_short(nc) + ((" · Afford in " + wait) if wait != "" else "")
		if _move.text != t:
			_move.text = t
		Plain.desk_enabled(_move, can, true)
		var g := gain_h(Data.HOME_BONUS)
		_next.text = "Next: %s +%d%%" % [String(Data.HOMES[Game.home + 1][0]), step] + ((" · " + UI.per_h(g, true)) if g >= 1.0 else "")
	else:
		_next.text = "Top home"
	# Casino.
	var night := Game.night_offered()   # C5: a free visit waits
	var open := Game.casino_open() or night
	_dk_cas_sub.text = "Casino night: free chips" if night else ((("Chips " + Game.money_short(Game.chips())) if Game.chips() >= 0.01 else "Slots and tables") if open else Game.casino_lock_words())
	_dk_cas_art.modulate.a = 1.0 if open else 0.35
	_dk_cas_btn.visible = open
	_dk_casino.visible = night   # the sidebar has the casino; a free night (its section is still shut) starts here
	# Sets.
	var done := 0
	(_dk_tiles["relics"]["btn"] as Control).visible = Game.rb("u_relics") > 0.0
	for col in Game.collections():
		var cid: String = col["id"]
		var t: Dictionary = _dk_tiles[cid]
		var items: Array = col["items"]
		var n := Game.collection_count(cid)
		var total := items.size()
		var b := float(col["bonus"])
		var full := n == total
		if full:
			done += 1
		(t["bar"] as ProgressBar).value = n
		(t["count"] as Label).text = "Done" if full else "%d of %d" % [n, total]
		(t["bonus"] as Label).text = pct(b) + " income"
		(t["bonus"] as Label).add_theme_color_override("font_color", UI.TEXT if full else Plain.sub_col())
		(t["art"] as ItemArt).set_owned(true)
		(t["art"] as Control).modulate.a = 1.0 if full else (0.8 if n > 0 else 0.6)
		var tip := "%s: %s income" % [String(col["name"]), pct(b)]
		var g := gain_h(b)
		if g >= 1.0:
			tip += " (%s now)" % UI.per_h(g)
		tip += "\n"
		var left := 0.0
		for i in total:
			var own := Game.item_owned(cid, i)
			tip += "\n%s  %s" % [String(items[i][0]), "owned" if own else Game.money_short(float(items[i][1]))]
			if not own:
				left += float(items[i][1])
		if left > 0.0:
			tip += "\n\n%s left" % Game.money_short(left)
		(t["btn"] as Control).tooltip_text = tip
	_total.text = "%d/%d done" % [done, Game.collections().size()]
	if _dk_n != Game.collections().size():
		_dk_arrange()   # relics joined: tile the rows again
	_dk_refresh_next()


func _dk_refresh_next() -> void:
	## Each card's next item (the cheapest you don't own in that set, the price
	## the set's page charges), and the strip's button: the cheapest of them all.
	var best: Array = []   # [price, cid, index, set name]
	for col in Game.collections():
		var cid: String = col["id"]
		var items: Array = col["items"]
		var pick := -1
		for i in items.size():
			if not Game.item_owned(cid, i) and (pick < 0 or float(items[i][1]) < float(items[pick][1])):
				pick = i
		var nl: Label = _dk_tiles[cid]["next"]
		if pick < 0:
			nl.text = "Set done"
			nl.add_theme_color_override("font_color", UI.TEXT)
			continue
		var price := float(items[pick][1])
		var can := Game.cash >= price
		nl.text = "Next " + Game.money_short(price)
		nl.add_theme_color_override("font_color", Plain.afford_col(can))
		if best.is_empty() or price < float(best[0]):
			best = [price, cid, pick, String(col["name"])]
	var box: Control = _dk_buy.get_parent()
	box.visible = not best.is_empty()
	if best.is_empty():
		_dk_buy_key = ""
		return
	var cid2: String = best[1]
	var idx: int = best[2]
	var price2 := float(best[0])
	var it: Array = Game.collection(cid2)["items"][idx]
	_dk_buy_key = "%s:%d" % [cid2, idx]
	var can2 := Game.cash >= price2
	_dk_buy_cap.text = "Next: %s, %s" % [String(it[0]), String(best[3]).to_lower()]
	_dk_buy_cap.tooltip_text = _dk_buy_cap.text
	_dk_buy_cap.mouse_filter = Control.MOUSE_FILTER_PASS
	if _dk_buy_cap.get_theme_font("font").get_string_size(_dk_buy_cap.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _dk_buy_cap.get_theme_font_size("font_size")).x > _dk_nx.custom_minimum_size.x:
		_dk_buy_cap.text = "Next: " + String(it[0])   # beside the side panel: the item whole, its collection in the tip
	var t := "Buy · " + Game.money_short(price2)
	if _dk_buy.text != t:
		_dk_buy.text = t
	Plain.desk_enabled(_dk_buy, can2, true)
	var left := (Game.collection(cid2)["items"] as Array).size() - Game.collection_count(cid2)
	var wait := wait_text(price2)
	_dk_buy.tooltip_text = ("Last one in the set" if left == 1 else "%d left in the set" % left) + ("" if can2 else "\nNeed %s more%s" % [Game.money_short(price2 - Game.cash), (", afford in " + wait) if wait != "" else ""])


func _dk_on_buy() -> void:
	## The strip's button: buys the item it names (the price shown is the price paid).
	if _dk_buy_key == "" or not BusinessPage.once(_dk_buy):
		return
	var cid := _dk_buy_key.get_slice(":", 0)
	var i := int(_dk_buy_key.get_slice(":", 1))
	var it: Array = Game.collection(cid)["items"][i]
	if Game.item_owned(cid, i):
		return
	if not Game.buy_item(cid, i):
		Motion.shake(_dk_buy)
		Kit.toast("Need " + Game.money_short(float(it[1]) - Game.cash) + " more")
		return
	Kit.tick(20)
	if Game.collection_done(cid):
		Kit.haptic("success")
		Kit.toast("Set done · %s income until you rebirth" % pct(float(Game.collection(cid)["bonus"])), true)
	else:
		Kit.toast("Bought %s · %d of %d" % [String(it[0]), Game.collection_count(cid), (Game.collection(cid)["items"] as Array).size()], true)
	refresh()
