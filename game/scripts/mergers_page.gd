class_name MergersPage
extends Page
## Join companies into bigger groups for income bonuses (kept until you
## rebirth). At the top, the open merger's companies as overlapping
## pictures. One list: only the next one is open, the rest are one row each.

var _cards: Array = []  # [m, row, panel, need_rows, button, chip, reason]
var _open = null  # merger id shown open; null = the next one not merged
var _hero: Stack
var _merged_ms := -100000   # when the last merge went through
var _dv: DeskView           # desktop: the table and the chosen merger's panel
var _pins: Array = []       # the pictures and intro: a fixed left column on a phone held sideways


func _init() -> void:
	super("Mergers", true)


func build() -> void:
	if Kit.desktop:
		_dv = DeskView.new()
		body.add_child(_dv)
		return
	_hero = Stack.new()
	body.add_child(_hero)
	var intro := UI.label("Bonuses last until you rebirth.", UI.FS_SECONDARY, UI.SUB)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(intro)
	_pins = [_hero, intro]   # sideways: pictures and intro stand on the left, the list scrolls
	# One list, like Head office: the open merger unfolds in place.
	var c := card()
	for m in Data.MERGERS:
		var id: String = m["id"]
		if not _cards.is_empty():
			separator(c)
		var row := Row.new("check")   # the chevron says it opens
		HeadOfficePage.wrap_row(row, false)   # the second line only: the name sits beside the bonus chip; "Lifts Taxi company and 1 more" wraps, never "..."
		row.pressed.connect(func():
			if Time.get_ticks_msec() - _merged_ms < BusinessPage.ONCE_MS:
				return   # the second half of a double tap on Merge
			Kit.tick()
			_open = "" if _current_open() == id else id
			refresh())
		c.add_child(row)
		row.title_l.add_theme_font_override("font", UI.SEMI)
		# The bonus as plain text after the name; the price is the one value.
		row.title_l.size_flags_horizontal = Control.SIZE_FILL
		var chip := UI.label("", UI.FS_SECONDARY, UI.SUB, true)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.title_l.get_parent().add_child(chip)
		var p := padded(c, 16, 6)
		p.get_parent().add_theme_constant_override("margin_top", 0)
		# Every company it lifts, by name (the row line only has room for one).
		var lifts := UI.label(lifts_text(m), UI.FS_SECONDARY, UI.SUB)
		lifts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.add_child(lifts)
		var rows: Array = []
		for n in m["needs"]:
			var r := HBoxContainer.new()
			r.custom_minimum_size = Vector2(0, 36)
			r.add_theme_constant_override("separation", 10)
			p.add_child(r)
			var tick := Tick.new()
			tick.ring = false   # a phone: a dash for "not yet", so it never reads as a radio button
			tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.add_child(tick)
			# Both wrap and share the row (Extra text on 320: "Not owned · Need stage 3"
			# beside a name once pushed the whole card wider than the screen).
			var l := UI.label("", UI.FS_SECONDARY)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r.add_child(l)
			var have := UI.label("", UI.FS_SECONDARY, UI.SUB)
			have.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			have.size_flags_stretch_ratio = 1.6   # the longer words
			have.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			have.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			have.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r.add_child(have)
			rows.append([n, tick, l, have])
		var btn := button("Merge", true, func(): _merge(id))
		p.add_child(btn)
		# Why it can't merge yet, right under the button (never a silent grey).
		var reason := UI.label("", UI.FS_SECONDARY, UI.TEXT)
		reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.add_child(reason)
		_cards.append([m, row, p.get_parent(), rows, btn, chip, reason])


func _apply_split() -> void:
	## Only a phone held sideways (Kit.short) pins the pictures and intro on
	## the left: there the height is what's short. A tablet or a big window
	## keeps one column (the list alone on the right left the left side empty).
	if Kit.short and _left_nodes.is_empty():
		for n in _pins:
			pin_left(n)
	elif not Kit.short and not _left_nodes.is_empty():
		var back: Array = _left_nodes.duplicate()
		back.sort_custom(func(a, b): return int(a[1]) < int(b[1]))
		for it in back:
			var n: Control = it[0]
			if _left_box != null and n.get_parent() == _left_box:
				_left_box.remove_child(n)
				body.add_child(n)
				if int(it[1]) >= 0:
					body.move_child(n, mini(int(it[1]), body.get_child_count() - 1))
		_left_nodes.clear()
		if _left_box != null:
			_left_box.visible = false
		scroll.offset_left = 0.0
	super()


func _effect(m: Dictionary) -> String:
	if m["boost"].is_empty():
		return "Lifts everything"
	var names: Array = []
	for bid in m["boost"]:
		names.append(String(Data.business(bid)["name"]))
	# Short enough for one line: one name, then how many more.
	if names.size() == 1:
		return "Lifts " + names[0]
	return "Lifts %s and %d more" % [names[0], names.size() - 1]


static func _need(n: Array) -> Array:
	## Short label and "have / need" text for one requirement.
	var st: Array = Game.need_status(n)
	match n[0]:
		"biz":
			if not Game.biz.has(n[1]):
				return [String(Data.business(n[1])["name"]), "Not owned · Need stage %d" % int(n[2])]
			return [String(Data.business(n[1])["name"]), "Stage %d / %d" % [int(Game.biz[n[1]]["stage"]), n[2]]]
		"props":
			return ["Properties", "%d / %d" % [Game.props_owned(), n[1]]]
		"shares":
			return ["Shares", "%s / %s" % [st[2], Game.money_short(float(n[1]))]]
		"crypto":
			return ["Crypto", "%s / %s" % [st[2], Game.money_short(float(n[1]))]]
		"collection":
			return [String(Game.collection(n[1])["name"]), String(st[2]).replace(" of ", " / ")]
		"mergers":
			return ["Other mergers", "%d / %d" % [mini(Game.mergers.size(), int(n[1])), n[1]]]
	return [String(st[1]), String(st[2])]


func _current_open() -> String:
	if _open != null:
		return _open
	for m in Data.MERGERS:
		if not Game.mergers.has(m["id"]):
			return m["id"]
	return ""


func refresh() -> void:
	if _dv != null:
		_dv.refresh()
		return
	var open := _current_open()
	_hero.set_kinds(_hero_kinds(open))   # r14: every time (it skips the same ones): one may be bought, or gone in a rebirth
	for entry in _cards:
		var m: Dictionary = entry[0]
		var row: Row = entry[1]
		var done := Game.mergers.has(m["id"])
		(row.lead as Icon).visible = done
		(entry[5] as Label).text = "×" + str(snappedf(float(m["mult"]), 0.1))
		# Open, the card under it names every company: the row's line goes.
		row.set_texts(m["name"], "" if m["id"] == open else _effect(m), "Merged" if done else Game.money_short(float(m["cost"])))
		row.title_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING   # short names; the chip sits right after
		row.value_l.add_theme_color_override("font_color", UI.SUB if done else UI.TEXT)
		(entry[2] as Control).visible = m["id"] == open
		for r in entry[3]:
			var ok: bool = Game.need_status(r[0])[0] or done
			var txt := _need(r[0])
			(r[1] as Tick).set_done(ok)
			(r[2] as Label).text = txt[0]
			(r[2] as Label).add_theme_color_override("font_color", UI.TEXT if ok else UI.SUB)
			(r[3] as Label).text = "Done" if done else txt[1]
		var btn: Button = entry[4]
		btn.visible = not done
		btn.text = "Merge · " + Game.money_short(float(m["cost"]))
		Page.set_enabled(btn, Game.merger_ready(m) and Game.cash >= float(m["cost"]))
		var reason: Label = entry[6]
		reason.text = _short_reason(m) if not done else ""
		reason.visible = reason.text != ""


static func _short_reason(m: Dictionary) -> String:
	## Why Merge is off, in a few words: the ticks above list what is
	## missing (a tooltip or toast spells it out), else the cash still needed.
	for n in m["needs"]:
		if not Game.need_status(n)[0]:
			return "Meet every need first"
	return BusinessPage._need_text(float(m["cost"]))


static func _reasons(m: Dictionary) -> Array:
	var out: Array = []
	for n in m["needs"]:
		if not Game.need_status(n)[0]:
			out.append(_todo(n))
	if out.is_empty() and Game.cash < float(m["cost"]):
		out.append(BusinessPage._need_text(float(m["cost"])))
	return out


static func lifts_text(m: Dictionary) -> String:
	## Every company the merger lifts, by name: "Income ×1.5 for Shop, Taxi and Gym."
	var x := "×" + str(snappedf(float(m["mult"]), 0.1))
	if m["boost"].is_empty():
		return "Income %s for every company." % x
	var names: Array = []
	for bid in m["boost"]:
		names.append(String(Data.business(bid)["name"]))
	var list := String(names[0])
	if names.size() > 1:
		list = ", ".join(names.slice(0, names.size() - 1)) + " and " + String(names[-1])
	return "Income %s for %s." % [x, list]


static func _todo(n: Array) -> String:
	## One missing need as a short instruction: "Open Car dealer and get it to stage 3".
	match n[0]:
		"biz":
			var nm := String(Data.business(n[1])["name"])
			if not Game.biz.has(n[1]):
				return "Open %s and get it to stage %d" % [nm, int(n[2])]
			return "Get %s to stage %d" % [nm, int(n[2])]
		"props":
			return "Own %d properties (you have %d)" % [int(n[1]), Game.props_owned()]
		"shares":
			return "Hold %s in shares (you have %s)" % [Game.money_short(float(n[1])), String(Game.need_status(n)[2])]
		"crypto":
			return "Hold %s in crypto (you have %s)" % [Game.money_short(float(n[1])), String(Game.need_status(n)[2])]
		"collection":
			return "Finish the %s set" % String(Game.collection(n[1])["name"])
		"mergers":
			return "Make %d other mergers first" % int(n[1])
	return String(Game.need_status(n)[1])


static func _hero_kinds(mid: String) -> Array:
	## The companies a merger joins: the ones it needs, then the ones it lifts.
	## None open (all merged): the last one.
	var m: Dictionary = Data.MERGERS[-1]
	for x in Data.MERGERS:
		if x["id"] == mid:
			m = x
	var ids: Array = []
	for n in m["needs"]:
		if n[0] == "biz" and not ids.has(n[1]):
			ids.append(n[1])
	for bid in m["boost"]:
		if not ids.has(bid):
			ids.append(bid)
	var out: Array = []
	for bid in ids.slice(0, 4):
		out.append([String(Data.business(bid)["kind"]), String(bid), not Game.biz.has(bid)])
	return out


func _merge(id: String) -> void:
	# A fast double tap merges once: the next merger opens in its place, and
	# the second tap mustn't land on it (or say "more to go" for this one).
	if not BusinessPage.once(self):
		return
	if Game.merge(id):
		_merged_ms = Time.get_ticks_msec()
		Kit.tick(40)
		Kit.toast("Merged", true)
		_open = null
		Game.flush_changes()
		refresh()
	else:
		var m: Dictionary = {}
		for x in Data.MERGERS:
			if x["id"] == id:
				m = x
		var why := _reasons(m)
		if not why.is_empty():
			Kit.toast(String(why[0]))   # a toast stays short; the card lists the rest


class Tick extends Control:
	## Done: a filled TEXT check. Not yet: an empty ring. Easy to tell apart.
	var done := false
	var ring := true   # not yet: an empty ring (computer) or a short dash (phone)

	func _init() -> void:
		custom_minimum_size = Vector2(20, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_done(d: bool) -> void:
		if d != done:
			done = d
			queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		if done:
			draw_circle(c, 10.0, UI.TEXT)
			draw_polyline(PackedVector2Array([c + Vector2(-4.5, 0.5), c + Vector2(-1.2, 3.8), c + Vector2(5.0, -3.2)]), UI.INK, 2.2, true)
		elif ring:
			draw_arc(c, 9.0, 0.0, TAU, 40, UI.SUB, 1.5, true)
		else:
			draw_line(c + Vector2(-5.0, 0.0), c + Vector2(5.0, 0.0), UI.SUB, 2.0, true)


class Stack extends Control:
	## The open merger's companies as pictures that overlap, left to right,
	## each with a thin page-coloured edge so they read as separate cards.
	## Ones you don't own yet have a quieter sun.
	var _kinds: Array = []   # [kind, id, muted]

	func _init() -> void:
		custom_minimum_size = Vector2(0, 104)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(_place)

	func set_kinds(k: Array) -> void:
		if k == _kinds:
			return
		_kinds = k
		for ch in get_children():
			ch.queue_free()
		for i in range(k.size()):
			var edge := UI.panel(UI.BG, 19)
			edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(edge)
			var sc := Art.Scene.new(String(k[i][0]), 16.0)
			sc.seed_id = String(k[i][1])
			sc.muted = bool(k[i][2])
			sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(sc)
		_place()

	func _place() -> void:
		var n := _kinds.size()
		if n == 0 or get_child_count() < n * 2:
			return
		var h := size.y - 6.0
		var w := minf(h * 1.45, size.x)
		var step := 0.0 if n == 1 else minf(w * 0.72, (size.x - 6.0 - w) / float(n - 1))
		for i in range(n):
			var x := 3.0 + step * float(i)
			var edge: Control = get_child(i * 2)
			var sc: Control = get_child(i * 2 + 1)
			edge.position = Vector2(x - 3.0, 0.0)
			edge.size = Vector2(w + 6.0, h + 6.0)
			sc.position = Vector2(x, 3.0)
			sc.size = Vector2(w, h)


# ---- desktop (Kit.desktop) ----------------------------------------------------

class DeskView extends VBoxContainer:
	## Mergers on a computer: a table of every merger and a panel for the
	## chosen one (its companies, what it needs, Merge). Side by side when
	## there is room (the Business section's Mergers tab), one above the
	## other in the inspector. Used by MergersPage and by BusinessPage.
	const SIDE_AT := 760.0      # own width from which the panel stands beside the table
	const PANEL_W := 380.0
	var _split: HBoxContainer
	var _list_panel: DeskPanel
	var _table: DeskTable
	var _set := ""
	var _chosen := ""           # merger id in the panel ("" = the next one not merged)
	var _detail: DeskPanel
	var _hero: Art.Scene        # one picture, one sun, the card's full width
	var _hero_id := "-"
	var _lifts: Label
	var _needs: VBoxContainer
	var _need_rows: Array = []  # [need or null, Tick or null, Label, Label]: one list, the needs then the companies only lifted
	var _need_sig := ""
	var _btn: Button
	var _reason: Label
	var _merged_ms := -100000
	var _count: Label           # "1 of 6 merged": says how long the list is
	const HERO_MIN_H := 820.0   # stacked (inspector): the pictures only on a window this tall, so the whole list shows

	func _init() -> void:
		add_theme_constant_override("separation", 12)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_split = HBoxContainer.new()
		_split.add_theme_constant_override("separation", 16)
		add_child(_split)
		_list_panel = DeskPanel.new("Mergers", true)
		_list_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_count = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
		DeskUI.tip(_count, "Bonuses stay until you rebirth")
		_list_panel.header_right.add_child(_count)
		_detail = DeskPanel.new("")
		_detail.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_detail.custom_minimum_size.x = PANEL_W
		_hero = Art.Scene.new("shop", float(Kit.radius()))
		_hero.custom_minimum_size.y = 112
		_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_detail.body.add_child(_hero)
		_lifts = UI.label("", Kit.fs_body(), UI.SUB_DESK)
		_lifts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.body.add_child(_lifts)
		_needs = VBoxContainer.new()
		_needs.add_theme_constant_override("separation", 0)
		_detail.body.add_child(_needs)
		_btn = DeskUI.button("Merge", "primary")
		_btn.pressed.connect(_on_merge)
		_detail.body.add_child(_btn)
		_reason = UI.label("", Kit.fs_secondary(), UI.TEXT)
		_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.body.add_child(_reason)
		resized.connect(_fit, CONNECT_DEFERRED)   # never move children mid-sort
		_make_table("small")

	func _fit() -> void:
		## Side by side when wide, else the panel above the table; the table
		## takes more columns when it has the room.
		var side := size.x >= SIDE_AT
		var want_parent: Container = _split if side else self
		for n in [_detail, _list_panel]:
			if n.get_parent() != want_parent:
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				want_parent.add_child(n)
		if side:
			_split.move_child(_list_panel, 0)
		else:
			move_child(_detail, 0)
			move_child(_list_panel, 1)
		_detail.custom_minimum_size.x = PANEL_W if side else 0.0
		_detail.size_flags_horizontal = Control.SIZE_FILL if side else Control.SIZE_EXPAND_FILL
		_split.visible = side
		# Stacked on a short window the pictures give way, so the table's
		# last row is on screen instead of cut off at the bottom edge.
		_hero.visible = side or get_viewport_rect().size.y >= HERO_MIN_H
		var tw := size.x - (PANEL_W + 16.0 if side else 0.0)
		var want := "full" if tw >= 640.0 else "small"
		if want != _set:
			_set = want
			_make_table.call_deferred(want)

	func _make_table(set_name: String) -> void:
		var key := ""
		var asc := true
		if _table != null:
			key = _table.sort_key
			asc = _table.sort_asc
			_table.queue_free()
		_set = set_name
		var cols: Array = [{"key": "name", "title": "Merger", "semibold": true, "min": 110, "tip": "Click to see what it needs"}]
		cols.append({"key": "mult", "title": "Bonus", "width": 52, "align": "right", "tip": "Income multiplier for the companies it lifts"})
		if set_name == "full":
			cols.append({"key": "lifts", "title": "Lifts", "min": 120, "ratio": 1.3, "tip": "The companies it lifts"})
		cols.append({"key": "needs", "title": "Needs", "width": 60, "align": "right", "tip": "Requirements met"})
		cols.append({"key": "cost", "title": "Cost", "width": 84, "align": "right", "tip": "One payment when you merge"})
		_table = DeskTable.new(cols, key, asc)
		_table.row_clicked.connect(func(id):
			if Time.get_ticks_msec() - _merged_ms < BusinessPage.ONCE_MS:
				return
			Kit.tick()
			_chosen = String(id)
			refresh())
		_list_panel.body.add_child(_table)
		refresh()

	func _current() -> String:
		if _chosen != "":
			return _chosen
		for m in Data.MERGERS:
			if not Game.mergers.has(m["id"]):
				return m["id"]
		return String(Data.MERGERS[-1]["id"])

	static func _merger(id: String) -> Dictionary:
		for m in Data.MERGERS:
			if m["id"] == id:
				return m
		return {}

	func refresh() -> void:
		if _table == null:
			return
		var cur := _current()
		var rows: Array = []
		for m in Data.MERGERS:
			var id: String = m["id"]
			var done := Game.mergers.has(id)
			var met := 0
			for n in m["needs"]:
				if done or Game.need_status(n)[0]:
					met += 1
			var ready := not done and met == (m["needs"] as Array).size()
			var lifts := "Every company" if (m["boost"] as Array).is_empty() else ", ".join((m["boost"] as Array).map(func(b): return String(Data.business(b)["name"])))
			var reasons := MergersPage._reasons(m) if not done else []
			rows.append({"id": id, "dim": done,
				"tip": MergersPage.lifts_text(m) + ("\nMerged" if done else ("\n" + "\n".join(reasons) if not reasons.is_empty() else "\nReady to merge")),
				"cells": {"name": String(m["name"]), "mult": "×" + str(snappedf(float(m["mult"]), 0.1)), "lifts": lifts,
					"needs": "Done" if done else "%d of %d" % [met, (m["needs"] as Array).size()],
					"cost": "Merged" if done else Game.money_short(float(m["cost"]))},
				"sort": {"mult": float(m["mult"]), "needs": (2.0 if done else float(met) / float(maxi(1, (m["needs"] as Array).size()))), "cost": float(m["cost"])},
				"colors": {"needs": UI.TEXT if ready else UI.SUB_DESK, "cost": UI.TEXT if ready and Game.cash >= float(m["cost"]) else UI.SUB_DESK}})
		_table.set_rows(rows)
		_table.select(cur)
		_count.text = "%d of %d merged" % [Game.mergers.size(), Data.MERGERS.size()]
		_refresh_detail(_merger(cur))

	func _refresh_detail(m: Dictionary) -> void:
		if m.is_empty():
			return
		var id: String = m["id"]
		var done := Game.mergers.has(id)
		_detail.set_title("%s  ×%s" % [String(m["name"]), str(snappedf(float(m["mult"]), 0.1))])
		var kinds := MergersPage._hero_kinds(id)
		if id + str(kinds) != _hero_id:
			_hero_id = id + str(kinds)
			if not kinds.is_empty():
				_hero.kind = String(kinds[0][0])
				_hero.seed_id = String(kinds[0][1])
				_hero.muted = bool(kinds[0][2])
				_hero.queue_redraw()
		var x := "×" + str(snappedf(float(m["mult"]), 0.1))
		_lifts.text = ("Income %s for every company" % x) if (m["boost"] as Array).is_empty() else ("Income %s for the marked ones" % x)
		var sig := id
		if sig != _need_sig:
			_need_sig = sig
			for ch in _needs.get_children():
				ch.queue_free()
			_need_rows.clear()
			# One list: what it needs (a tick each), then the companies it
			# lifts without needing them. A company it needs and lifts says
			# both on one row.
			var needed := {}
			for n in m["needs"]:
				if n[0] == "biz":
					needed[String(n[1])] = true
				_need_rows.append(_list_row(n, "biz" == String(n[0]) and (m["boost"] as Array).has(n[1]), x))
			for bid in m["boost"]:
				if not needed.has(String(bid)):
					_need_rows.append(_list_row(["lift", String(bid)], true, x))
		for r in _need_rows:
			var n: Array = r[0]
			if String(n[0]) == "lift":
				(r[2] as Label).text = String(Data.business(n[1])["name"])
				(r[3] as Label).text = "Bonus only"
				DeskUI.tip(r[2] as Label, "Not needed to merge; earns %s once merged" % x)
				continue
			var ok: bool = done or Game.need_status(n)[0]
			var txt := MergersPage._need(n)
			(r[1] as MergersPage.Tick).set_done(ok)
			(r[2] as Label).text = txt[0]
			(r[2] as Label).add_theme_color_override("font_color", UI.TEXT if ok else UI.SUB_DESK)
			(r[3] as Label).text = "Done" if done else txt[1]
			DeskUI.tip(r[2] as Label, "" if ok else MergersPage._todo(n))
		_btn.visible = not done
		_btn.text = "Merge · " + Game.money_short(float(m["cost"]))
		var can := Game.merger_ready(m) and Game.cash >= float(m["cost"])
		Page.set_enabled(_btn, can)
		_btn.tooltip_text = "Pay once; the bonus stays until you rebirth" if can else ""
		_reason.text = "Merged" if done else MergersPage._short_reason(m)
		_reason.add_theme_color_override("font_color", UI.SUB_DESK if done else UI.TEXT)
		_reason.visible = _reason.text != ""

	func _list_row(n: Array, lifted: bool, x: String) -> Array:
		## One line of the merger's list: a tick (needs only), the name, how
		## far along, and the bonus mark when it lifts that company.
		var r := HBoxContainer.new()
		r.custom_minimum_size.y = 32
		r.add_theme_constant_override("separation", 10)
		_needs.add_child(r)
		var tick: MergersPage.Tick = null
		if String(n[0]) == "lift":
			var gap := Control.new()   # lifted only: no tick, the names still line up
			gap.custom_minimum_size = Vector2(20, 20)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.add_child(gap)
		else:
			tick = MergersPage.Tick.new()
			tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.add_child(tick)
		var l := UI.label("", Kit.fs_body(), UI.TEXT if String(n[0]) != "lift" else UI.SUB_DESK)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		r.add_child(l)
		var have := UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
		have.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(have)
		var mark := UI.label(x if lifted else "", Kit.fs_secondary(), UI.TEXT, true)
		mark.custom_minimum_size.x = 40
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(mark)
		return [n, tick, l, have]

	func _on_merge() -> void:
		var id := _current()
		if not BusinessPage.once(self):
			return
		if Game.merge(id):
			_merged_ms = Time.get_ticks_msec()
			Kit.tick(40)
			Kit.toast("Merged", true)
			_chosen = ""
			Game.flush_changes()
			refresh()
		else:
			Motion.shake(_btn)
			var why := MergersPage._reasons(_merger(id))
			if not why.is_empty():
				Kit.toast(String(why[0]))
