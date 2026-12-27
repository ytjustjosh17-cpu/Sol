class_name StartBusinessPage
extends Page
## Pick a kind of company to open. Names are picked for you (no keyboard needed).

var _cash: Label
var _grid: GridContainer        # can open now
var _grid_lock: GridContainer   # not yet
var _can_head: Label
var _lock_head: Label
var _owned_row: Row
var _owned_list: Label
var _owned_open := false
var _tiles := {}
var _name_index := {}


func _init() -> void:
	super("New company", true)


func build() -> void:
	if Kit.desktop:
		_build_desk()
		return
	# Cash is in the pill at the top; this line only shows when nothing is left.
	_cash = UI.label("You own every kind of company.", UI.FS_SECONDARY, UI.SUB)
	body.add_child(_cash)
	body.resized.connect(_fit_cols)
	# Two groups with a heading each: what you can open now, then the rest.
	_can_head = UI.label("Can open", UI.FS_BODY, UI.TEXT, true)
	body.add_child(_can_head)
	_grid = _new_grid()
	_lock_head = UI.label("Not yet", UI.FS_BODY, UI.TEXT, true)
	body.add_child(_lock_head)
	_grid_lock = _new_grid()
	for b in Game.businesses():
		var id: String = b["id"]
		var t := Button.new()
		t.focus_mode = Control.FOCUS_NONE
		t.custom_minimum_size = Vector2(0, 132)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sc := Art.Scene.new(b["kind"], 8.0)
		sc.seed_id = String(b["id"])
		sc.muted = true
		sc.position = Vector2(8, 8)
		t.add_child(sc)
		# Not affordable yet: a lock on the picture (the art itself stays clear).
		var lk := PanelContainer.new()
		lk.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.7), 12, 6, 6))
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lk.add_child(Icon.new("lock", UI.TEXT, 16.0))
		t.add_child(lk)
		var n := UI.label(b["name"], UI.FS_BODY, UI.TEXT, true)
		var c := UI.label(Game.money_short(float(b["cost"])), UI.FS_CAPTION, UI.SUB)
		t.add_child(n)
		t.add_child(c)
		t.resized.connect(func():
			sc.size = Vector2(t.size.x - 16, 62)
			lk.position = Vector2(t.size.x - 44, 14)
			var tx := 8.0 if Kit.narrow() else 12.0
			n.position = Vector2(tx, 78)
			c.position = Vector2(tx, 102))
		t.pressed.connect(func(): _pick(id))
		Kit.press_fx(t)
		_grid_lock.add_child(t)
		_tiles[id] = [t, n, c, sc, lk]
		_name_index[id] = 0
	# Owned kinds fold into one line, so the grid only shows what's left to open.
	var oc := card()
	_owned_row = Row.new("check", "", false)
	_owned_row.pressed.connect(func():
		Kit.tick()
		_owned_open = not _owned_open
		refresh())
	oc.add_child(_owned_row)
	var om := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		om.add_theme_constant_override("margin_" + side, 16)
	oc.add_child(om)
	_owned_list = UI.label("", UI.FS_CAPTION, UI.SUB)
	_owned_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	om.add_child(_owned_list)


func refresh() -> void:
	if _desk:
		_d_refresh()
		return
	if _cash == null:
		return
	# Affordable first, then the rest by price, owned ones last.
	var order: Array = Game.businesses().duplicate()
	order.sort_custom(func(a, b):
		var ka := _rank(a)
		var kb := _rank(b)
		return ka < kb if ka != kb else float(a["cost"]) < float(b["cost"]))
	var n_can := 0
	var n_lock := 0
	for i in range(order.size()):
		var tid: String = order[i]["id"]
		var tile: Button = _tiles[tid][0]
		var want: GridContainer = _grid if Game.cash >= float(order[i]["cost"]) else _grid_lock
		if tile.get_parent() != want:
			tile.get_parent().remove_child(tile)
			want.add_child(tile)
		want.move_child(tile, -1)
		if not Game.owns(tid):
			if want == _grid:
				n_can += 1
			else:
				n_lock += 1
	_can_head.visible = n_can > 0
	_grid.visible = n_can > 0
	_lock_head.visible = n_lock > 0
	_grid_lock.visible = n_lock > 0
	var owned_names: Array = []
	for b in Game.businesses():
		if Game.owns(b["id"]):
			owned_names.append(String(b["name"]))
	_cash.visible = owned_names.size() == Game.businesses().size()
	_owned_row.get_parent().get_parent().visible = not owned_names.is_empty()
	_owned_row.set_texts("Owned · %d" % owned_names.size(), "", "Hide" if _owned_open else "Show")
	_owned_list.text = ", ".join(owned_names)
	_owned_list.get_parent().visible = _owned_open
	for b in Game.businesses():
		var id: String = b["id"]
		var parts: Array = _tiles[id]
		var t: Button = parts[0]
		var owned := Game.owns(id)
		t.visible = not owned
		var can := Game.cash >= float(b["cost"])
		var look := "%s|%s" % [can, owned]
		if t.get_meta("look", "") != look:
			t.set_meta("look", look)
			var bg := UI.box(UI.RAISED if can and not owned else UI.PANEL, 16)
			for st in ["normal", "hover", "pressed", "focus"]:
				t.add_theme_stylebox_override(st, bg)
		(parts[1] as Label).add_theme_color_override("font_color", UI.TEXT)
		(parts[4] as Control).visible = not can and not owned
		if owned:
			(parts[2] as Label).text = "Owned"
		elif can:
			(parts[2] as Label).text = Game.money_short(float(b["cost"]))
		else:
			# How far: what's still missing (the time to afford it is in the sheet).
			(parts[2] as Label).text = "%s · %s to go" % [Game.money_short(float(b["cost"])), Game.money_short(float(b["cost"]) - Game.cash)]
	_pad(_grid)
	_pad(_grid_lock)


func _pick(id: String) -> void:
	var b := Data.business(id)
	if Game.owns(id):
		Kit.toast("Already owned")
		return
	if Game.cash < float(b["cost"]):
		var wait := BusinessPage.eta(float(b["cost"]))
		Kit.toast("Need %s more" % Game.money_short(float(b["cost"]) - Game.cash) + ("" if wait == "" else " · " + wait))
		return
	var names: Array = b["names"]
	var nm: String = names[int(_name_index[id]) % names.size()]
	var per_h := open_income(id)   # the number it really pays once open
	Kit.sheet(
		"Open %s?" % nm,
		("1 unit · %s/h" if Kit.desktop else "1 unit · %s /h") % Game.money_short(per_h),
		[
			{"text": "Open · " + Game.money_short(float(b["cost"])), "style": "primary", "call": func(): _open(id, nm)},
			{"text": "New name", "style": "secondary", "call": func():
				_name_index[id] = int(_name_index[id]) + 1
				_pick(id)},
		])


static func open_income(id: String) -> float:
	## What a new company pays an hour the moment it opens: the game's own
	## number (Game.open_income_preview()).
	return Game.open_income_preview(id)


func _open(id: String, nm: String) -> void:
	if Game.open_business(id, nm):
		Kit.tick(30)
		Kit.toast("Opened", true)
		pop_page.emit()
	else:
		Kit.toast("Need %s more" % Game.money_short(float(Data.business(id)["cost"]) - Game.cash))


func _rank(b: Dictionary) -> int:
	if Game.owns(b["id"]):
		return 2
	return 0 if Game.cash >= float(b["cost"]) else 1


func _new_grid() -> GridContainer:
	var gr := GridContainer.new()
	gr.columns = 2
	gr.add_theme_constant_override("h_separation", 8)
	gr.add_theme_constant_override("v_separation", 8)
	body.add_child(gr)
	return gr


const TILE_MIN := 170.0   # a tile's narrowest: picture, name and price still fit


func _fit_cols() -> void:
	if _desk:
		return
	## As many tiles across as the column fits: two on a phone, three or four
	## on a wider column. Follows the width, so turning, folding or resizing
	## the window reflows it.
	var n := clampi(int((body.size.x + 8.0) / (TILE_MIN + 8.0)), 2, 4)
	for gr in [_grid, _grid_lock]:
		if gr != null and gr.columns != n:
			gr.columns = n
	_pad(_grid)
	_pad(_grid_lock)


func _pad(gr: GridContainer) -> void:
	## Empty cells after the last tile fill a short last row, so its tiles
	## (or the one "Not yet" tile) keep the width of the columns above
	## instead of stretching. Hidden tiles (owned) take no cell.
	if gr == null:
		return
	if not gr.has_meta("pads"):
		var made: Array = []
		for i in range(3):   # at most 4 across, so 3 empty cells at most
			var sp := Control.new()
			sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gr.add_child(sp)
			made.append(sp)
		gr.set_meta("pads", made)
	var pads: Array = gr.get_meta("pads")
	var shown := 0
	for ch in gr.get_children():
		if ch is Button and (ch as Control).visible:
			shown += 1
	var need := (gr.columns - shown % gr.columns) % gr.columns if shown > 0 else 0
	var at := gr.get_child_count() - pads.size()
	var last := true
	for i in range(pads.size()):
		last = last and gr.get_child(at + i) == pads[i]
	for i in range(pads.size()):
		var sp: Control = pads[i]
		if not last:
			gr.move_child(sp, -1)   # after the tiles (refresh moves tiles to the end)
		if sp.visible != (i < need):
			sp.visible = i < need


# ---- desktop (Kit.desktop) ----------------------------------------------------
# A sortable table of every kind not owned yet: name, price, what it pays an
# hour once open and how long that takes to pay back. No thumbnails: at row
# size the pictures were too small to read (the confirm shows the big one).
# A click opens the same confirm as on a phone. Owned kinds are one line
# under the table.

var _desk := false
var _d_table: DeskTable
var _d_set := ""
var _d_owned: Label
var _d_panel: DeskPanel
var _d_inc := {}          # id -> income an hour once open (worked out once a second)
var _d_pay := {}          # company id -> Game.open_payback(), worked out with it
var _d_inc_ms := -100000


func _build_desk() -> void:
	_desk = true
	for b in Game.businesses():
		_name_index[b["id"]] = 0   # New name in the confirm steps through these
	_d_panel = DeskPanel.new("", true)
	body.add_child(_d_panel)
	_d_panel.resized.connect(_d_fit)
	_d_owned = UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
	_d_owned.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_d_owned)
	_d_make("small")


func _d_fit() -> void:
	var want := "full" if _d_panel.size.x >= 530.0 else "small"
	if want != _d_set:
		_d_set = want
		_d_make.call_deferred(want)


func _d_make(set_name: String) -> void:
	var key := "cost"
	var asc := true
	if _d_table != null:
		key = _d_table.sort_key
		asc = _d_table.sort_asc
		_d_table.queue_free()
	_d_set = set_name
	var cols: Array = [{"key": "name", "title": "Company", "semibold": true, "min": 116, "tip": "Click to open one; a name is picked for you"},
		{"key": "cost", "title": "Cost", "width": 88, "align": "right", "tip": "What it costs to open"},
		{"key": "inc", "title": "Income/h", "width": 106, "align": "right", "tip": "What it earns an hour once open, every bonus in"}]
	if set_name == "full":
		cols.append({"key": "pay", "title": "Payback, %d units" % Data.UNITS_PER_STAGE, "width": 150, "align": "right", "tip": "How long it takes to pay for itself with its first %d units, as Compare says it" % Data.UNITS_PER_STAGE})
	if key == "pay" and set_name != "full":
		key = "cost"
		asc = true
	_d_table = DeskTable.new(cols, key, asc)
	_d_table.selectable = false
	_d_table.set_empty_text("You own every kind of company.")
	_d_table.row_clicked.connect(func(id): _pick(String(id)))
	_d_panel.body.add_child(_d_table)
	_d_refresh()


func _d_refresh() -> void:
	if _d_table == null:
		return
	# What a company pays once open moves with bonuses: worked out once a
	# second, not on every redraw.
	var now := Time.get_ticks_msec()
	if now - _d_inc_ms > 1000:
		_d_inc_ms = now
		for b in Game.businesses():
			if not Game.owns(b["id"]):
				_d_inc[b["id"]] = open_income(String(b["id"]))
				_d_pay[b["id"]] = Game.open_payback(String(b["id"]))
	var rows: Array = []
	var owned_names: Array = []
	for b in Game.businesses():
		var id: String = b["id"]
		if Game.owns(id):
			owned_names.append(String(b["name"]))
			continue
		var cost := float(b["cost"])
		var inc := float(_d_inc.get(id, 0.0))
		var can := Game.cash >= cost
		var up: Dictionary = _d_pay.get(id, {})
		var hours := float(up.get("hours", INF))
		var pay := BusinessPage.hours_text(hours)
		var wait := BusinessPage.eta(cost)
		var tip := "%s · 1 unit · %s once open" % [String(b["name"]), UI.per_h(inc)]
		if pay != "":
			tip += "\nWith %d units: %s in all, paid back in %s" % [int(up["units"]), Game.money_short(float(up["price"])), pay]
		tip += ("\nClick to open it" if can else "\nNeed %s more" % Game.money_short(cost - Game.cash) + ("" if wait == "" else " · " + wait))
		rows.append({"id": id, "tip": tip,
			"cells": {"name": String(b["name"]), "cost": Game.money_short(cost), "inc": Game.money_short(inc), "pay": pay},
			"sort": {"cost": cost, "inc": inc, "pay": hours},
			"colors": {"cost": UI.TEXT if can else UI.SUB_DESK, "pay": UI.SUB_DESK, "name": UI.TEXT if can else UI.SUB_DESK}})
	_d_table.set_rows(rows)
	_d_owned.visible = not owned_names.is_empty()
	_d_owned.text = "Owned (%d): %s" % [owned_names.size(), ", ".join(owned_names)]
