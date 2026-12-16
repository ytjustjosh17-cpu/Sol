class_name NewsPage
extends Page
## Market news: what moved prices, newest first.

var _list: VBoxContainer
var _count := -1
var _seg: Segmented
var _filter := 0   # 0 all, 1 shares, 2 crypto


func _init(start_filter := 0) -> void:
	super("News", true)
	_filter = start_filter


func build() -> void:
	if Kit.desktop:
		Plain.top_fade(self)   # a soft edge under the header once scrolled
		_build_desk()
		return
	_seg = Segmented.new(["All", "Shares", "Crypto"], "tabs")
	_seg.changed.connect(func(i: int):
		_filter = i
		_count = -1
		refresh())
	body.add_child(_seg)
	_seg.select(_filter)
	_list = card()


func refresh() -> void:
	if Kit.desktop:
		_refresh_desk()
		return
	var n := int(Game.counters.get("news_total", 0))
	if _list == null or n == _count:
		return
	_count = n
	for ch in _list.get_children():
		ch.queue_free()
	var shown: Array = []
	for i in range(Game.news.size() - 1, -1, -1):
		var is_coin := Game.news_is_coin(Game.news[i])   # 1.7: the crypto mood too
		if _filter == 0 or (_filter == 1 and not is_coin) or (_filter == 2 and is_coin):
			shown.append(Game.news[i])
	if shown.is_empty():
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 16)
		m.custom_minimum_size = Vector2(0, 56)
		_list.add_child(m)
		var l := UI.label("No news yet" if _filter == 0 else ("No share news yet" if _filter == 1 else "No crypto news yet"), UI.FS_SECONDARY, UI.SUB)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		m.add_child(l)
		return
	for i in range(shown.size()):
		if i > 0:
			separator(_list)
		var item: Dictionary = shown[i]
		var target := String(item.get("sym", ""))
		var opens := not Game._stock(target).is_empty() or not Game._coin(target).is_empty()
		var r := news_row(item, opens, true)
		r.pressed.connect(func():
			var k := "share" if not Game._stock(target).is_empty() else ("coin" if not Game._coin(target).is_empty() else "")
			if k != "":
				Kit.tick()
				push_page.emit(AssetDetail.new(k, target)))
		_list.add_child(r)


static func ago(t: float) -> String:
	var s := maxf(0.0, Game.now() - t)
	if s < 60.0:
		return "now"
	if s < 3600.0:
		return "%dm" % int(s / 60.0)
	if s < 86400.0:
		return "%dh" % int(s / 3600.0)
	return "%dd" % int(s / 86400.0)


static func move_text(item: Dictionary) -> String:
	## A headline's right-hand side: what it did to the price; mining news its
	## change in mining speed; 1.7: a mood change the mood, an alert "Alert".
	if item.has("alert"):
		return "Alert"
	if item.has("mood"):
		return Game.mood_name(String(item["mood"]))
	var pct := float(item.get("pct", 0.0))
	if item.has("mine"):
		# Mining news changes how fast coins are mined, not the price.
		return "Mining ×%s" % str(snappedf(1.0 + pct / 100.0, 0.1))
	return AssetDetail.change_text(pct)


static func move_color(item: Dictionary) -> Color:
	if item.has("alert"):
		return UI.SUB
	if item.has("mood"):
		return InvestPage.mood_color(String(item["mood"]))
	return UI.change_color(float(item.get("pct", 0.0)))


static func sub_text(item: Dictionary) -> String:
	## Ticker ("Crypto" for the mood), the age when it says something ("now"
	## says nothing), and 1.7's size tag: Small, Big or Huge.
	var sym := String(item.get("sym", ""))
	if sym == "" and item.has("mood"):
		sym = "Crypto"
	var parts: Array = [sym]
	var age := ago(float(item.get("t", 0.0)))
	if age != "now":
		parts.append(age)
	var tag := Game.news_size(item)
	if tag != "":
		parts.append(tag)
	return " · ".join(parts)


static func news_row(item: Dictionary, chevron: bool, keep_gap := false) -> Row:
	## Headline (wraps), ticker and age under it; the move on the right, level
	## with the headline's first line, with an arrow so colour isn't the only signal.
	var pct := float(item.get("pct", 0.0))
	var r := Row.new("", "", chevron)
	r.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.title_l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
	r.value_l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
	r.align_top(10)
	var move := move_text(item)
	# The company's or coin's logo at the start, so a headline is easy to place.
	var sym := String(item.get("sym", ""))
	if not Game._stock(sym).is_empty() or not Game._coin(sym).is_empty() or UI.SECTOR_COL.has(sym):
		# Sector-wide news gets a disc in its sector's tone with the first letter, never a blank hole.
		r.set_lead(AssetTile.new(sym, 32.0))
	else:
		# The crypto mood has no mark: an empty space keeps the headlines in line.
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(32, 32)
		r.set_lead(sp)
	r.set_texts(String(item.get("text", "")), sub_text(item), move)
	r.value_l.add_theme_color_override("font_color", move_color(item))
	if not chevron:
		# Read-only row: no press highlight.
		r.disabled = true
		r.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		if keep_gap:
			# Where other rows have a chevron, leave its room so the moves line up.
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(16, 0)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r._h.add_child(gap)
	return r


# ---- desktop (Kit.desktop) ----------------------------------------------------
# A feed table: newest first, sortable by time, headline, ticker or move, the
# filter in the header. A click opens the share or coin beside it.

static var desk_sort := ["when", false]

var _d_tabs: ProfilePage.DeskTabs
var _dt: DeskTable
var _dbox: VBoxContainer
var _narrow := false
var _tiny := false
var _heads := {}   # row key -> headline Label (the inspector wraps headlines)
var _tiles := {}   # row key -> AssetTile (each row keeps its own)


func _build_desk() -> void:
	_d_tabs = ProfilePage.DeskTabs.new(["All", "Shares", "Crypto"], _filter)
	_d_tabs.changed.connect(func(i: int):
		_filter = i
		_count = -1
		refresh())
	header_right.add_child(_d_tabs)
	var tp := DeskPanel.new("", true)
	body.add_child(tp)
	_dbox = tp.body
	_list = _dbox   # marks the page built for the shared refresh guard
	resized.connect(_desk_fit)
	_desk_fit()


func _fit_column() -> void:
	super()
	if Kit.desktop:
		ProfilePage.desk_fit(self)


func _desk_fit() -> void:
	## The inspector is narrow: the ticker folds into the tooltip there.
	var narrow := size.x > 0.0 and size.x < 640.0
	var tiny := size.x > 0.0 and size.x < 480.0
	if _dt != null and narrow == _narrow and tiny == _tiny:
		return
	_narrow = narrow
	_tiny = tiny
	if _dt != null:
		for t in _tiles.values():
			if (t as Control).get_parent() != null:
				(t as Control).get_parent().remove_child(t)
		for h in _heads.values():
			(h as Node).queue_free()
		_heads.clear()
		desk_sort = [_dt.sort_key, _dt.sort_asc]
		_dt.queue_free()
	var cols: Array = [{"key": "text", "title": "Headline", "min": 110 if tiny else 160}]
	if not narrow:
		cols.append({"key": "sym", "title": "Ticker", "width": 64, "semibold": true})
	cols.append({"key": "move", "title": "Move", "width": 84 if tiny else 104, "align": "right", "tip": "What the news did to the price (mining news changes how fast coins are mined)"})
	if not tiny:
		cols.append({"key": "size", "title": "Size", "width": 56, "tip": "How big the news was: Small, Big or Huge"})
	# "When" keeps its whole name with the sort arrow beside it ("▼  When").
	var when_w := ceilf(UI.SEMI.get_string_size("▼  When", HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_caption()).x) + 4.0
	cols.append({"key": "when", "title": "When", "width": maxf(52.0, when_w), "align": "right"})
	_dt = DeskTable.new(cols, String(desk_sort[0]), bool(desk_sort[1]))
	_dt.selectable = false
	if narrow:
		_dt.row_height = 56
	_dt.sort_changed.connect(func(k: String, asc: bool): desk_sort = [k, asc])
	_dt.row_clicked.connect(_desk_open)
	_dbox.add_child(_dt)
	_count = -1
	if is_inside_tree():
		refresh()


func _refresh_desk() -> void:
	if _dt == null:
		return
	_dt.set_empty_text(["No news yet", "No share news yet", "No crypto news yet"][_filter])
	var rows: Array = []
	var keep := {}
	for i in range(Game.news.size() - 1, -1, -1):
		var item: Dictionary = Game.news[i]
		var sym := String(item.get("sym", ""))
		var is_coin := not Game._coin(sym).is_empty()
		var crypto := Game.news_is_coin(item)   # 1.7: the crypto mood too
		if not (_filter == 0 or (_filter == 1 and not crypto) or (_filter == 2 and crypto)):
			continue
		var t := float(item.get("t", 0.0))
		var key := "%d|%s|%s" % [int(t), sym, String(item.get("text", ""))]
		while keep.has(key):
			key += "+"   # the same headline twice in one second
		keep[key] = true
		if not _tiles.has(key):
			var lead: Control
			if not Game._stock(sym).is_empty() or is_coin:
				lead = AssetTile.new(sym, 24.0)
			else:
				lead = Control.new()   # sector news: no logo, the headlines stay in line
				lead.custom_minimum_size = Vector2(24, 24)
			_tiles[key] = lead
		var head: Variant = String(item.get("text", ""))
		if _narrow:
			# The inspector: a headline takes two lines instead of an ellipsis.
			if not _heads.has(key):
				var hl := UI.label(String(head), Kit.fs_body(), UI.TEXT)
				hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				hl.max_lines_visible = 2
				hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_heads[key] = hl
			head = _heads[key]
		var pct := float(item.get("pct", 0.0))
		var move := move_text(item)
		var opens := not Game._stock(sym).is_empty() or is_coin
		var age := ago(t)
		rows.append({"id": key, "lead": _tiles[key],
			"tip": String(item.get("text", "")) + ("\n%s · %s" % [sym, "just now" if age == "now" else age + " ago"]) + ("\nClick to open %s" % sym if opens else ""),
			"cells": {"text": head, "sym": sym if sym != "" or not crypto else "Crypto", "move": move, "when": age, "size": Game.news_size(item)},
			"sort": {"when": t, "move": pct, "text": String(item.get("text", "")), "size": ["", "Small", "Big", "Huge"].find(Game.news_size(item))},
			"colors": {"move": move_color(item), "when": UI.SUB, "size": UI.SUB}})
	for d in [_tiles, _heads]:
		for k in (d as Dictionary).keys():
			if not keep.has(k):
				((d as Dictionary)[k] as Node).queue_free()
				(d as Dictionary).erase(k)
	_dt.set_rows(rows)


func _desk_open(key) -> void:
	var sym := String(key).get_slice("|", 1)
	var k := "share" if not Game._stock(sym).is_empty() else ("coin" if not Game._coin(sym).is_empty() else "")
	if k != "":
		Kit.tick()
		push_page.emit(AssetDetail.new(k, sym))
