class_name RivalsPage
extends Page
## Made-up rival tycoons ranked by fortune, with you placed among them.

var _list: VBoxContainer   # the rows (phone: one card) or, when wide, the parts below
var _rank: Label
var _of: Label
var _next: Label
var _me: Row
var _key := ""
var _open := false


var _top_open := false


func _init() -> void:
	super("Rivals", true)
	compact_title_land = true
	wide = true   # wide screens: rivals in two columns


func build() -> void:
	if Kit.desktop:
		_build_desk()
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	body.add_child(h)
	_rank = UI.display("", 44, UI.TEXT)
	h.add_child(_rank)
	_of = UI.label("", UI.FS_SECONDARY, UI.SUB)
	_of.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(_of)
	_next = UI.label("", UI.FS_SECONDARY, UI.SUB)
	_next.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(_next)
	# (No podium on a phone: the list opens on the people around you, with
	# the top three up under "Show N richer".)
	# What the big short units mean, once the page shows them (a3 M13).
	_units_key = UI.label("", UI.FS_CAPTION, UI.sub())
	_units_key.name = "UnitsKey"
	_units_key.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_units_key.visible = false
	body.add_child(_units_key)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 12)
	body.add_child(_list)
	var under_pin := Control.new()   # the last rivals scroll clear of the pinned "You" row (1.11.12)
	under_pin.custom_minimum_size.y = 68.0
	under_pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(under_pin)
	# One card on a phone, a grid of rows when wide. Only the rows are
	# rebuilt; which groups are open stays as it was.
	Kit.layout_changed.connect(func(_l: bool):
		_key = ""
		refresh())
	# Your own row, pinned above the tab bar while the real one is scrolled away.
	_pin = PanelContainer.new()
	# A floating band: an edge and a soft shadow so the rows passing under it
	# read as under it, not overlapped.
	var pin_box := UI.box(UI.RAISED, 16)
	pin_box.set_border_width_all(1)
	pin_box.border_color = UI.TRACK
	pin_box.shadow_color = UI.BG
	pin_box.shadow_size = 14
	_pin.add_theme_stylebox_override("panel", pin_box)
	_pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin.visible = false
	add_child(_pin)
	_pin_row = Row.new("", "", false)
	_pin_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num := UI.display("", 22, UI.TEXT)   # no red here: the tab is the red
	num.custom_minimum_size = Vector2(28, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pin_row.set_lead(num)
	_pin_num = num
	_pin_row.title_l.add_theme_font_override("font", UI.SEMI)
	_pin.add_child(_pin_row)
	scroll.get_v_scroll_bar().value_changed.connect(func(_v): _place_pin())
	resized.connect(_place_pin)
	Kit.layout_changed.connect(func(_l): _place_pin.call_deferred())


var _podium: Podium
var _pin: PanelContainer
var _pin_row: Row
var _pin_num: Label


func _place_pin() -> void:
	## Shows the pinned row only while your real row is out of sight, in the
	## same column as the list, just above the tab bar (or the bottom when the rail is on the left).
	if _pin == null or _list == null:
		return
	# The list's own edges, so the pin follows whatever width the page has.
	var lr := _list.get_global_rect()
	var pr := get_global_rect()
	var left := lr.position.x - pr.position.x
	var right := pr.end.x - lr.end.x
	if lr.size.x < 2.0:
		left = Kit.margin()
		right = Kit.margin()
	var low := 16.0 if Kit.rail else 92.0   # just above the tab bar, if it is at the bottom
	# The guide's slim line stands in that same band: the pin sits above it.
	for gd in get_tree().get_nodes_in_group("guide"):
		var gc = gd.get("_card")
		if gc is Control and (gc as Control).is_visible_in_tree() and gd.get("_slim") == true and not Kit.rail:
			low = maxf(low, pr.end.y - (gc as Control).get_global_rect().position.y + 6.0)
	_pin.anchor_left = 0.0
	_pin.anchor_right = 1.0
	_pin.anchor_top = 1.0
	_pin.anchor_bottom = 1.0
	_pin.offset_left = left
	_pin.offset_right = -right
	_pin.offset_bottom = -low
	_pin.offset_top = _pin.offset_bottom - 60.0
	var show := false
	if is_instance_valid(_me) and _me.size.y > 0.0 and not _me.is_queued_for_deletion():
		var r := _me.get_global_rect()
		var view := scroll.get_global_rect()
		view.size.y -= low   # D10: what shows above the tab bar; the pin only stands in while the real row is wholly out of it
		# Just below the fold (less than the rival above you is tall) the pin would
		# lie over that rival: a little scrolling shows your own row instead.
		show = r.position.y >= view.end.y + _me.size.y + 16.0 or r.end.y <= view.position.y + 2.0
		var pin_top_y := view.end.y - 60.0   # the pin covers this band
		# Never over the rank at the top (a short landscape view would
		# otherwise lay the pin across it): wait until it scrolls away.
		var pin_top := pin_top_y
		if show and is_instance_valid(_next) and _next.get_global_rect().end.y > pin_top - 4.0:
			show = false
	_pin.visible = show


func _sorted(nw: float) -> Array:
	## Richest first, you included. The rank and the rows both come from this.
	var rows: Array = []
	for r in Data.RIVALS:
		rows.append({"name": r[0], "sub": r[1], "worth": float(r[2]), "me": false})
	rows.append({"name": "You", "sub": "", "worth": nw, "me": true})
	rows.sort_custom(func(a, b):
		if float(a["worth"]) == float(b["worth"]):
			return bool(a["me"])  # a tie counts as passed
		return float(a["worth"]) > float(b["worth"]))
	return rows


func refresh() -> void:
	if Kit.desktop:
		_refresh_desk()
		return
	if _list == null:
		return
	var nw := Game.net_worth()
	var rows := _sorted(nw)
	var me := 0
	for i in range(rows.size()):
		if rows[i]["me"]:
			me = i
	_rank.text = "#%d" % (me + 1)
	_of.text = "of %d" % rows.size()
	var key_t := units_key(rows.slice(0 if _top_open else maxi(0, me - 3), me + 4))   # the units on show
	_units_key.text = key_t
	_units_key.visible = key_t != ""
	_pin_num.text = str(me + 1)
	_pin_row.set_texts("You", "", worth_text(nw))
	_place_pin.call_deferred()
	if me > 0:
		var nx: Dictionary = rows[me - 1]
		_next.text = "Next: %s · %s to pass" % [nx["name"], Game.money_short(float(nx["worth"]) - nw)]
	else:
		_next.text = "Richest of all"
	# Rebuild only when your place changes; just update your money otherwise.
	var key := "%d:%s:%s" % [me, _open, _top_open]
	if key == _key and is_instance_valid(_me):
		_me.value_l.text = worth_text(nw)
		return
	_key = key
	_me = null
	for ch in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	var first := true
	var grid: AdaptiveCols = null
	var phone: VBoxContainer = null if Kit.wide else card(_list)
	# You in the middle: three rivals above you and three below, the rest
	# folded behind one quiet row at each end ("Show 20 richer", "Show 4 passed").
	var start := 0 if _top_open else maxi(0, me - 3)
	var stop := rows.size() - 1 if _open else mini(rows.size() - 1, me + 3)
	if me > 3:
		var t := _toggle("Hide richer" if _top_open else "Show %d richer" % (me - 3), _top_open)
		t.pressed.connect(func():
			Kit.tick()
			_top_open = not _top_open
			# After the tap: the rebuild frees this row, and the tap's input
			# still walks up from it ("!is_inside_tree" errors).
			refresh.call_deferred())
		_put(t, phone)
		first = false
	if phone == null:
		grid = AdaptiveCols.new(2)
		_list.add_child(grid)
	for i in range(start, stop + 1):
		if phone != null and not first:
			separator(phone, 56)
		first = false
		_add_row(rows[i], i, i > me, phone if phone != null else grid)
	var below := rows.size() - 1 - me
	if below > 3:
		if phone != null:
			separator(phone, 56)
		_add_toggle(below - 3, phone)


func _put(r: Control, phone: VBoxContainer, grid: Control = null, raised := false) -> void:
	## Phone: into the one card. Wide: a card of its own, in the grid or
	## across the full width (the Show/Hide rows).
	if phone != null:
		phone.add_child(r)
		return
	var c := card(grid if grid != null else _list)
	var pc := c.get_parent() as PanelContainer
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if raised:
		pc.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 16))
	c.add_child(r)


func _add_row(it: Dictionary, i: int, passed: bool, into: Control) -> void:
	var r := Row.new("", "", false)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num := UI.display(str(i + 1), 22, UI.TEXT if it["me"] else UI.sub())
	num.custom_minimum_size = Vector2(28, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.set_lead(num)
	if Kit.text_scale() > 1.15:
		# Extra text: a long name ("The Vantmoor Trust") wraps on a second line
		# in a taller row instead of ending in "...".
		r.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.set_meta("fixed_h", true)
		r.custom_minimum_size.y = float(Kit.row_h(true)) + float(Kit.fs_body()) + 4.0
	r.set_texts(it["name"], it["sub"], worth_text(it["worth"]))
	if it["me"]:
		_me = r
		r.title_l.add_theme_font_override("font", UI.SEMI)
		if into is VBoxContainer:
			r.add_theme_stylebox_override("normal", UI.box(UI.RAISED, 0))
	else:
		SecretSpot.over(r, "rival", 5)   # a secret: tap the names
	if passed and not it["me"]:
		r.title_l.add_theme_color_override("font_color", UI.sub())   # already passed: quieter, never faded
	if into is VBoxContainer:
		into.add_child(r)
	else:
		_put(r, null, into, bool(it["me"]))


func _toggle(text: String, open: bool) -> Row:
	## A quiet row that folds or unfolds a group; the chevron turns when open.
	var t := Row.new("", "", false)
	t.set_texts(text)
	t.title_l.add_theme_color_override("font_color", UI.SUB)
	var chev := Icon.new("chevron", UI.DIM, 16.0)
	chev.custom_minimum_size = Vector2(16, 16)
	chev.pivot_offset = Vector2(8, 8)
	chev.rotation = -PI / 2.0 if open else PI / 2.0
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A plain holder: containers reset a child's rotation, so turn it inside.
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(16, 16)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(chev)
	t._h.add_child(holder)   # in the row itself, so it centres on the text (not under an empty value line)
	return t


func _add_toggle(n: int, phone: VBoxContainer) -> void:
	var t := _toggle("Hide passed" if _open else "Show %d passed" % n, _open)
	t.pressed.connect(func():
		Kit.tick()
		_open = not _open
		refresh.call_deferred())   # after the tap (the rebuild frees this row)
	_put(t, phone)


class Podium extends PanelContainer:
	## The three richest, flat: three blocks with #1 tallest in the middle,
	## name and fortune under each. No glow; the house teal with one TEXT accent.
	var _cols: Array = []   # [block, rank, name, worth] for places 2, 1, 3

	func _init() -> void:
		add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16, 12, 12))
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not Kit.desktop:
			resized.connect(func():
				if absf(size.x - _w) > 1.0:
					_w = size.x
					Kit.layout_soon(_even_names))   # a new width can wrap a name differently
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		add_child(row)
		for place in [2, 1, 3]:
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_theme_constant_override("separation", 2)
			row.add_child(col)
			var nm := UI.label("", UI.FS_CAPTION, UI.TEXT, true)
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if Kit.desktop:
				nm.clip_text = true
				nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			else:
				# A long name wraps to two lines on a small phone, never "...".
				nm.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
				nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				nm.max_lines_visible = 2
				nm.custom_minimum_size.x = 40
			col.add_child(nm)
			var w := UI.label("", UI.FS_CAPTION, UI.SUB)
			w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(w)
			# Names share one baseline; the gap below them takes up the height
			# difference, so the blocks still stand on one floor.
			var gap := Control.new()
			gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(gap)
			var blk := PanelContainer.new()
			blk.add_theme_stylebox_override("panel", UI.box(UI.RAISED if place != 1 else UI.TEXT, 10))
			blk.custom_minimum_size = Vector2(0, ([0, 64, 46, 34] if Kit.desktop else [0, 72, 52, 34])[place])
			col.add_child(blk)
			var rk := UI.display(str(place), 22, UI.INK if place == 1 else UI.TEXT)
			rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			blk.add_child(rk)
			_cols.append([blk, rk, nm, w])

	func set_rows(top: Array) -> void:
		var order := [1, 0, 2]   # columns show places 2, 1, 3
		for k in range(3):
			var c: Array = _cols[k]
			var i: int = order[k]
			if i >= top.size():
				(c[2] as Label).text = ""
				(c[3] as Label).text = ""
				continue
			var it: Dictionary = top[i]
			(c[2] as Label).text = String(it["name"])
			(c[3] as Label).text = Game.money_short(float(it["worth"]))
			if Kit.desktop:
				# As wide as its longest word: a name wraps between words, never inside one.
				var word := 0.0
				for t in String(it["name"]).split(" "):
					word = maxf(word, UI.SEMI.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, (c[2] as Label).get_theme_font_size("font_size")).x)
				(c[2] as Label).custom_minimum_size.x = ceilf(word) + 2.0
				(c[3] as Label).tooltip_text = "Net worth " + RivalsPage.long_worth(float(it["worth"]))
				(c[3] as Label).mouse_filter = Control.MOUSE_FILTER_PASS
			(c[2] as Label).add_theme_color_override("font_color", UI.TEXT)
		var names := "|".join(_cols.map(func(c): return (c[2] as Label).text))
		if not Kit.desktop and names != _names:
			_names = names
			_even_names.call_deferred()

	var _names := ""
	var _w := 0.0

	func _even_names() -> void:
		## Names keep one baseline: each takes the height of the tallest
		## (a two-line name), sitting at the bottom of it.
		if not is_inside_tree():
			return
		var h := 0.0
		for c in _cols:
			(c[2] as Label).custom_minimum_size.y = 0.0
		await get_tree().process_frame
		if not is_inside_tree():
			return
		for c in _cols:
			h = maxf(h, (c[2] as Label).get_minimum_size().y)
		for c in _cols:
			(c[2] as Label).custom_minimum_size.y = h


var _units_key: Label


static func units_key(rows: Array) -> String:
	## "Qa is a quadrillion, Qi a quintillion": the units from a quadrillion
	## up that the rivals' fortunes use, biggest last, at most two.
	if Game.sci:
		return ""   # r6: scientific numbers show no Qa or Qi to explain
	var seen: Array = []
	for it in rows:
		var a := absf(float(it["worth"]))
		for u in Game.BIG_UNITS:
			if a >= float(u[0]) * 0.9995:
				if float(u[0]) >= 1e15 and not seen.has(String(u[1])):
					seen.append(String(u[1]))
				break
	if seen.is_empty():
		return ""
	seen.reverse()
	seen = seen.slice(maxi(0, seen.size() - 2))
	var parts: Array = []
	for i in seen.size():
		parts.append("%s %s %s" % [seen[i], "is a" if i == 0 else "a", String(_LONG.get(String(seen[i]), ""))])
	return ", ".join(parts) + "."


const _LONG := {"K": "thousand", "M": "million", "B": "billion", "T": "trillion", "Qa": "quadrillion",
	"Qi": "quintillion", "Sx": "sextillion", "Sp": "septillion", "Oc": "octillion", "No": "nonillion", "Dc": "decillion"}


static func long_worth(v: float) -> String:
	## A fortune in words for a tooltip, from a trillion up: £2.37Qi reads
	## "£2.37Qi (2.37 quintillion, 2.37e18)", so the short units still read.
	var a := absf(v)
	if a < 1e12:
		return Game.money_short(v)
	var short := Game.money_short(v)
	var ex := int(floor(log(a) / log(10.0) + 1e-9))
	var sci := str(snappedf(a / pow(10.0, float(ex)), 0.01)).trim_suffix(".0") + "e%d" % ex
	for u in Game.BIG_UNITS:
		if a >= float(u[0]) * 0.9995:
			var x := str(snappedf(a / float(u[0]), 0.01)).trim_suffix(".0")
			return "%s (%s %s, %s)" % [short, x, String(_LONG.get(String(u[1]), "")), sci]
	return short


static func worth_text(v: float) -> String:
	## Short, like the podium (£131M): exact pounds blur the gaps between ranks.
	return Game.money_short(v)


# ---- desktop (Kit.desktop) ----------------------------------------------------
# The rivals around you in a sortable table with your row marked (all of
# them on Show all), and the podium and your standing beside it. Your row is
# always in the table you see first: 37 rows put it far below the fold.
# No Gap column: next to fortunes of Qa and Qi it only repeated Net worth;
# To pass says the one gap that matters, the tooltip the rest.

static var desk_sort := ["rank", true]
static var desk_all := false   # Show all rivals, not just the ones near you
const NEAR_ABOVE := 5           # rivals shown above you (the podium has the top three)
const NEAR_BELOW := 3           # and below you
const NEAR_MAX := 17            # a tall window shows more of them, up to this many rows
const NEXT_UP := 3              # rivals in "Next up" (the ones you pass next)

var _dt: DeskTable
var _dbox: BoxContainer
var _side: BoxContainer
var _s_place: Label
var _s_of: Label
var _s_next: Label
var _s_gap: DeskPanel.Stat
var _s_passed: DeskPanel.Stat
var _s_best: DeskPanel.Stat
var _scrolled := false


func _build_desk() -> void:
	_dbox = BoxContainer.new()
	_dbox.add_theme_constant_override("separation", 16)
	body.add_child(_dbox)
	_side = BoxContainer.new()
	_side.vertical = true
	_side.add_theme_constant_override("separation", 16)
	_dbox.add_child(_side)
	var sp := DeskPanel.new("Your place")
	_side.add_child(sp)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 8)
	sp.body.add_child(ph)
	_s_place = UI.display("", 44)
	ph.add_child(_s_place)
	_s_of = UI.label("", Kit.fs_body(), UI.SUB)
	_s_of.size_flags_vertical = Control.SIZE_SHRINK_END
	ph.add_child(_s_of)
	_s_next = UI.label("", Kit.fs_secondary(), UI.SUB)
	_s_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sp.body.add_child(_s_next)
	sp.body.add_child(DeskUI.hairline())
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 16)
	sp.body.add_child(sr)
	_s_gap = DeskPanel.Stat.new("To pass", "Net worth to pass the next rival")
	_s_passed = DeskPanel.Stat.new("Passed", "This run")
	_s_best = DeskPanel.Stat.new("Most passed", "Any run")
	for st in [_s_gap, _s_passed, _s_best]:
		(st as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sr.add_child(st)
	var pp := DeskPanel.new("Top three")
	_side.add_child(pp)
	_podium = Podium.new()
	_podium.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	for c in _podium._cols:
		# Long names take two lines here instead of an ellipsis.
		(c[2] as Label).clip_text = false
		(c[2] as Label).text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		(c[2] as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pp.body.add_child(_podium)
	_build_next_up()
	var tp := DeskPanel.new("Near you", true)
	tp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_dbox.add_child(tp)
	_tpanel = tp
	_all_b = DeskUI.button("", "secondary")
	_all_b.pressed.connect(func():
		Kit.tick()
		desk_all = not desk_all
		_scrolled = false   # Show all: your row comes into view again
		refresh())
	tp.header_right.add_child(_all_b)
	_tbox = tp.body
	resized.connect(_desk_fit)
	_desk_fit()


var _tbox: VBoxContainer
var _tpanel: DeskPanel
var _all_b: Button
var _narrow := false
var _tiny := false


func _fit_column() -> void:
	super()
	if Kit.desktop:
		ProfilePage.desk_fit(self)


func _desk_fit() -> void:
	## Standing and podium beside the table when there is room; above it in
	## the inspector, where Known for folds into the tooltip.
	if _dbox == null:
		return
	var narrow := size.x > 0.0 and size.x < 1100.0
	_dbox.vertical = narrow
	_side.custom_minimum_size.x = 0.0 if narrow else 336.0
	# A middle width (a small window): standing and podium side by side over the table.
	_side.vertical = not narrow or size.x < 700.0
	var tiny := size.x > 0.0 and size.x < 560.0   # the inspector on a small window
	if _dt != null and near_rows() != _shown_n and is_inside_tree():
		refresh.call_deferred()   # a taller or shorter window: more or fewer rows
	if _dt != null and narrow == _narrow and tiny == _tiny:
		return
	_narrow = narrow
	_tiny = tiny
	if _dt != null:
		_dt.queue_free()
	var cols: Array = [
		{"key": "rank", "title": "#", "width": 42, "align": "right"},
		{"key": "name", "title": "Rival", "min": 138, "semibold": true},
	]
	if not narrow:
		cols.append({"key": "sub", "title": "Known for", "ratio": 1.2})
	if not tiny:
		cols.append({"key": "worth", "title": "Net worth", "width": 120, "align": "right", "tip": "Rivals stand still; you climb"})
	if not ["rank", "name", "sub", "worth"].has(String(desk_sort[0])):
		desk_sort = ["rank", true]   # a sort on the old Gap column
	_dt = DeskTable.new(cols, String(desk_sort[0]), bool(desk_sort[1]))
	_dt.sort_changed.connect(func(k: String, asc: bool): desk_sort = [k, asc])
	_dt.row_clicked.connect(func(_id): _dt.select("me"))   # your row stays marked
	_tbox.add_child(_dt)
	if is_inside_tree():
		refresh()


func _refresh_desk() -> void:
	if _dt == null:
		return
	var nw := Game.net_worth()
	var rows := _sorted(nw)
	var me := 0
	for i in range(rows.size()):
		if rows[i]["me"]:
			me = i
	_s_place.text = "#%d" % (me + 1)
	_s_of.text = "of %d" % rows.size()
	_podium.set_rows(rows.slice(0, 3))
	var live := rows.size() - 1 - me
	var best := Game.rivals_beaten()
	_s_passed.set_value(Game.group(live))
	_s_best.set_value(Game.group(maxi(best, live)))
	if me > 0:
		var nx: Dictionary = rows[me - 1]
		_s_next.text = "Next: %s, %s" % [nx["name"], String(nx["sub"]).to_lower()] if String(nx["sub"]) != "" else "Next: %s" % nx["name"]
		_s_gap.set_value(Game.money_short(float(nx["worth"]) - nw))
		_s_gap.tooltip_text = long_worth(float(nx["worth"]) - nw)
	else:
		_s_next.text = "Richest of all"
		_s_gap.set_value("None", UI.SUB)
	_refresh_next_up(rows, me, nw)
	var lo := 0 if desk_all else maxi(0, me - NEAR_ABOVE)
	var hi := rows.size() if desk_all else mini(rows.size(), me + NEAR_BELOW + 1)
	var n := near_rows()
	_shown_n = n
	if not desk_all and n > NEAR_ABOVE + NEAR_BELOW + 1:
		# A tall window: fill the table's height, about two above you for each below.
		var below := maxi(NEAR_BELOW, int((n - 1) / 3.0))
		hi = mini(rows.size(), me + below + 1)
		lo = maxi(0, hi - n)
		hi = mini(rows.size(), lo + n)
	_tpanel.title_l.text = "All rivals" if desk_all else "Near you"
	_all_b.text = "Near you" if desk_all else "Show all %d" % rows.size()
	_all_b.visible = hi - lo < rows.size() or desk_all
	var out: Array = []
	for i in range(lo, hi):
		var it: Dictionary = rows[i]
		var w := float(it["worth"])
		var gap := w - nw
		var tip := ("You\nNet worth %s" % long_worth(w)) if it["me"] else "%s%s\nNet worth %s\n%s" % [it["name"], (", " + String(it["sub"]).to_lower()) if String(it["sub"]) != "" else "", long_worth(w),
			("%s ahead of you" % long_worth(gap)) if gap > 0.0 else "Passed by %s" % long_worth(-gap)]
		out.append({"id": "me" if it["me"] else String(it["name"]), "tip": tip, "dim": i > me,
			"cells": {"rank": str(i + 1), "name": String(it["name"]), "sub": String(it["sub"]), "worth": worth_text(w)},
			"sort": {"rank": i, "worth": w},
			"colors": {"sub": UI.SUB}})
	_dt.set_rows(out)
	_dt.select("me")
	if not _scrolled and (_tiny or desk_all):
		_scrolled = true
		_scroll_to_me.call_deferred()


func near_rows() -> int:
	## How many rows "Near you" shows: 9, or more on a tall window (side by
	## side only), so the table runs down the page instead of stopping halfway.
	if _narrow or size.y <= 0.0:
		return NEAR_ABOVE + NEAR_BELOW + 1
	var fit := int((size.y - 110.0) / float(Kit.row_h()))
	return clampi(fit, NEAR_ABOVE + NEAR_BELOW + 1, NEAR_MAX)


var _next_p: DeskPanel
var _shown_n := 0
var _next_t: DeskTable
var _next_bars := {}


func _build_next_up() -> void:
	## The next few rivals to pass, each with how far your net worth has
	## come towards theirs: the climb ahead, beside the table.
	_next_p = DeskPanel.new("Next up", true)
	_next_p.name = "NextUp"
	_side.add_child(_next_p)
	_next_t = DeskTable.new([
		{"key": "name", "title": "Rival", "min": 132, "semibold": true},   # names stay whole
		{"key": "prog", "title": "", "min": 14, "ratio": 0.5},
		{"key": "gap", "title": "", "width": 66, "align": "right", "sortable": false},
	])
	_next_t.selectable = false
	_next_t.set_header_visible(false)
	_next_p.body.add_child(_next_t)


func _refresh_next_up(rows: Array, me: int, nw: float) -> void:
	if _next_t == null:
		return
	var out: Array = []
	for k in range(1, NEXT_UP + 1):
		var i := me - k
		if i < 0:
			break
		var it: Dictionary = rows[i]
		var w := float(it["worth"])
		var frac := clampf(nw / w, 0.0, 1.0) if w > 0.0 else 1.0
		var nm := String(it["name"])
		if not _next_bars.has(nm) or not is_instance_valid(_next_bars[nm]):
			var b := EarnDesk.Bar.new()
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_next_bars[nm] = b
		(_next_bars[nm] as EarnDesk.Bar).set_value(frac, UI.TEXT)
		out.append({"id": nm, "cells": {"name": nm, "prog": _next_bars[nm], "gap": Game.money_short(w - nw)},
			"sort": {"name": k}, "tip": "%s\nYou have %d%% of their net worth: %s to go." % [nm, int(floor(frac * 100.0)), long_worth(w - nw)]})
	_next_t.set_rows(out)
	_next_p.visible = not out.is_empty()


func _scroll_to_me() -> void:
	## Opens with your row in view (the table is longer than the page).
	await get_tree().process_frame
	var b := _dt.row_button("me")
	if b == null or not is_instance_valid(scroll):
		return
	var y := b.global_position.y - scroll.global_position.y + scroll.scroll_vertical
	if y + b.size.y > scroll.scroll_vertical + scroll.size.y:
		scroll.scroll_vertical = int(maxf(0.0, y - scroll.size.y * 0.5))
