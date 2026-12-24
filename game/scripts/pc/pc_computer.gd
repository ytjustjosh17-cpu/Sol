class_name PcComputer
extends AppWindow
## My Computer: the inside of the case, every part drawn in place. A part
## glows more and looks better as it levels up; the fans spin faster while
## the PC mines. Tap a part (or its row) to see its level, what the next
## level adds (from the real numbers, PcApi.part_gain_text) and Buy.

var case_art: CaseArt
var sel := "gpu"
var name_l: Label
var level_l: Label
var gain_l: Label
var buy_b: Button
var _part_btns := {}   # id -> row Button


func _init() -> void:
	super()
	pref_size = Vector2(500, 640)


func build_app() -> void:
	case_art = CaseArt.new()
	case_art.picked.connect(pick)
	content.add_child(case_art)
	# The chosen part: name, level, what the next one adds, Buy.
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6 if Kit.desktop else 10, 14, 12))
	content.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	name_l = UI.label("", Kit.fs_body(), UI.TEXT, true)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(name_l)
	level_l = UI.label("", Kit.fs_secondary(), UI.sub(), true)
	head.add_child(level_l)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	gain_l = AppWindow.line("", UI.TEXT)
	gain_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(gain_l)
	buy_b = PriceChip.make("")
	buy_b.name = "BuyPart"
	buy_b.custom_minimum_size.x = 84.0 if not Kit.desktop else 72.0
	buy_b.pressed.connect(_buy)
	foot.add_child(buy_b)
	# Every part as a row: the same choice without aiming at the picture.
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	content.add_child(list)
	for id in PcApi.part_ids():
		var b := _part_row(id)
		list.add_child(b)
		_part_btns[id] = b


func _part_row(id: String) -> Button:
	var b := UI.flat_button()
	b.name = "Part_" + id
	b.custom_minimum_size = Vector2(0, 40 if Kit.desktop else 48)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var n := UI.label(PcApi.part_name(id), Kit.fs_secondary(), UI.TEXT)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.size_flags_vertical = Control.SIZE_FILL
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(n)
	var v := UI.label("", Kit.fs_secondary(), UI.sub())
	v.name = "Level"
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.size_flags_vertical = Control.SIZE_FILL
	row.add_child(v)
	b.pressed.connect(func():
		Kit.tick()
		pick(id))
	return b


func pick(id: String) -> void:
	sel = id
	case_art.sel = id
	case_art.queue_redraw()
	refresh_app()


func _buy() -> void:
	if not BusinessPage.once(buy_b):
		return   # a fast double tap buys one level (DESIGN.md Motion)
	var why := PcApi.part_block_reason(sel)
	if why == "" and Game.cash < PcApi.part_price(sel):
		why = "Not enough cash"
	if why != "":
		AppWindow.no(buy_b, why)
		return
	if PcApi.buy_part(sel):
		AppWindow.bought()
		Motion.pop(case_art, 1.02)
		refresh_app()
	else:
		AppWindow.no(buy_b, "Can't buy that now")


static func level_text(id: String) -> String:
	var lv := PcApi.part_level(id)
	if lv <= 0:
		return "None yet"
	return "Level %d of %d" % [lv, PcApi.part_max(id)]


func refresh_app() -> void:
	if name_l == null:
		return
	if not PcApi.parts().has(sel):
		sel = String(PcApi.part_ids()[0]) if not PcApi.part_ids().is_empty() else ""
	name_l.text = PcApi.part_name(sel)
	level_l.text = level_text(sel)
	var why := PcApi.part_block_reason(sel)
	var top := PcApi.part_level(sel) >= PcApi.part_max(sel) or why == "Top level" or why == "Coming soon"
	if top:
		gain_l.text = why if why != "" else "Top level"
	elif why != "":
		gain_l.text = why   # what stops it (a wait for cash is the chip's)
	else:
		gain_l.text = PcApi.part_gain_text(sel)
	buy_b.visible = not top
	if not top:
		var price := PcApi.part_price(sel)
		var can := Game.cash >= price and why == ""
		buy_b.text = Game.money_short(price) if (can or why != "") else PriceChip.wait_text(Game.money_short(price), price)   # blocked by something else: the price alone (as the installer)
		PriceChip.paint(buy_b, PriceChip.state(can))
	for id in _part_btns:
		var b: Button = _part_btns[id]
		var lv_l := b.find_child("Level", true, false) as Label
		if lv_l != null:
			lv_l.text = "Level %d" % PcApi.part_level(id) if PcApi.part_level(id) > 0 else "None"
		b.add_theme_stylebox_override("normal", UI.box(Color(UI.TEXT, 0.08), 4) if id == sel else StyleBoxEmpty.new())
	case_art.queue_redraw()


## The inside of the case, drawn on a 300 x 340 plan and scaled to fit the
## width. Each part has a tap area (a real button, 48 units at least on a
## phone) over it.
class CaseArt:
	extends Control
	signal picked(id: String)
	const PLAN := Vector2(300, 340)
	# Each part's place on the plan.
	const SPOT := {
		"cam": Rect2(232, 0, 52, 30),
		"cpu": Rect2(96, 54, 64, 64),
		"ram": Rect2(172, 48, 40, 100),
		"storage": Rect2(228, 54, 52, 92),
		"gpu": Rect2(36, 168, 186, 40),
		"cool": Rect2(232, 160, 50, 110),
		"psu": Rect2(30, 268, 150, 56),
	}
	var sel := ""
	var t := 0.0
	var _hits := {}

	func _init() -> void:
		name = "CaseArt"
		mouse_filter = Control.MOUSE_FILTER_PASS
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 220)
		resized.connect(_fit)
		for id in SPOT:
			var b := Button.new()
			b.name = "Hit_" + id
			b.flat = true
			b.focus_mode = Control.FOCUS_NONE
			for s in ["normal", "hover", "pressed", "disabled", "focus"]:
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(UI.TEXT, 0.06) if s == "hover" and Kit.desktop else Color(0, 0, 0, 0)
				b.add_theme_stylebox_override(s, sb)
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
			b.pressed.connect(func():
				Kit.tick()
				picked.emit(id))
			if Kit.desktop:
				DeskUI.tip(b, PcApi.part_name(id))
			add_child(b)
			_hits[id] = b

	func _enter_tree() -> void:
		AppWindow.watch_art(self, _fit)

	func scale_k() -> float:
		# A phone: at most half the window high, so a part's card shows under it.
		# Never under 0.8 (a phone held sideways): smaller, the 48 unit tap
		# areas overlapped and RAM, the CPU and the camera took the wrong taps.
		return minf(minf(size.x / PLAN.x, 1.5), maxf(AppWindow.art_cap(self, 0.5) / PLAN.y, 0.8))

	func origin() -> Vector2:
		return Vector2((size.x - PLAN.x * scale_k()) * 0.5, 0.0)

	func _fit() -> void:
		var k := scale_k()
		var h := PLAN.y * k
		if absf(custom_minimum_size.y - h) > 0.5:
			custom_minimum_size.y = h
		var o := origin()
		var tap := 0.0 if Kit.desktop else 48.0
		for id in _hits:
			var r: Rect2 = SPOT[id]
			var rr := Rect2(o + r.position * k, r.size * k)
			var grow := Vector2(maxf(0.0, tap - rr.size.x) * 0.5, maxf(0.0, tap - rr.size.y) * 0.5)
			rr = rr.grow_individual(grow.x, grow.y, grow.x, grow.y)
			rr.position.y = maxf(0.0, rr.position.y)
			(_hits[id] as Button).position = rr.position
			(_hits[id] as Button).size = rr.size
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or Motion.reduced():
			return
		# Fans: idle slowly, quicker while mining, quicker still when hot.
		t += delta * (0.6 + (2.2 if PcApi.mining() else 0.0) + PcApi.heat())
		queue_redraw()

	func share(id: String) -> float:
		var m := maxi(1, PcApi.part_max(id))
		return clampf(float(PcApi.part_level(id)) / float(m), 0.0, 1.0)

	func _draw() -> void:
		var k := scale_k()
		var o := origin()
		draw_set_transform(o, 0.0, Vector2(k, k))
		var lw := 1.0 / k   # a 1 px line at any scale
		# The case: a bevelled shell with a dark inside.
		var shell := Rect2(4, 30, 292, 306)
		PcLook.bevel(self, shell, true)
		draw_rect(shell.grow(-8.0), UI.BG, true)
		# The board: a dark plate with faint traces.
		var board := Rect2(22, 44, 200, 216)
		draw_rect(board, UI.FAR, true)
		for i in 9:
			draw_rect(Rect2(board.position.x + 8.0, board.position.y + 18.0 + i * 22.0, board.size.x - 16.0, lw), Color(UI.HAZE, 0.9), true)
		for i in 6:
			draw_rect(Rect2(board.position.x + 14.0 + i * 32.0, board.position.y + 8.0, lw, board.size.y - 16.0), Color(UI.HAZE, 0.6), true)
		_cpu(SPOT["cpu"])
		_ram(SPOT["ram"])
		_storage(SPOT["storage"])
		_gpu(SPOT["gpu"])
		_cool(SPOT["cool"])
		_psu(SPOT["psu"])
		_cam(SPOT["cam"])
		# The cables: a couple of soft loops from the power supply.
		draw_polyline(_curve(Vector2(150, 268), Vector2(206, 230), Vector2(214, 160)), UI.INK, 3.0, true)
		draw_polyline(_curve(Vector2(120, 268), Vector2(80, 236), Vector2(120, 210)), UI.INK, 3.0, true)
		if sel != "" and SPOT.has(sel):
			var r: Rect2 = SPOT[sel]
			draw_rect(r.grow(4.0), UI.TEXT, false, 2.0 * lw)
		draw_set_transform(Vector2.ZERO)

	func _curve(a: Vector2, c: Vector2, b: Vector2) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 13:
			var s := float(i) / 12.0
			pts.append(a.lerp(c, s).lerp(c.lerp(b, s), s))
		return pts

	func _glow(r: Rect2, g: float) -> void:
		## A soft light round a part that grows with its level.
		if g <= 0.0:
			return
		for i in 4:
			draw_rect(r.grow(2.0 + i * 2.5), Color(UI.TEXT, 0.045 * g), true)

	func _lit(g: float) -> Color:
		## The part's light: from a dim teal to bright as it levels up.
		return UI.HAZE.lerp(UI.TEXT, 0.25 + 0.75 * g)

	func _empty(r: Rect2) -> void:
		## A slot with nothing in it yet: a thin outline.
		draw_rect(r, UI.TRACK, false, 1.0)

	func _fan(c: Vector2, rad: float, spin: float, g: float) -> void:
		draw_circle(c, rad + 1.5, UI.INK)
		draw_arc(c, rad + 1.5, 0.0, TAU, 28, _lit(g * 0.8), 1.2, true)
		for bl in 5:
			var a := spin + TAU * float(bl) / 5.0
			var tip := c + Vector2(cos(a), sin(a)) * rad * 0.92
			var side := c + Vector2(cos(a + 0.5), sin(a + 0.5)) * rad * 0.55
			draw_colored_polygon(PackedVector2Array([c, side, tip]), UI.DIM.lerp(UI.SUB, g))
		draw_circle(c, rad * 0.22, UI.SUB)

	func _cpu(r: Rect2) -> void:
		var g := share("cpu")
		_glow(r, g)
		draw_rect(r, UI.RAISED, true)
		draw_rect(r.grow(-4.0), UI.DIM, true)
		_fan(r.get_center(), r.size.x * 0.36, t * 6.0, g)

	func _ram(r: Rect2) -> void:
		var g := share("ram")
		var n := 4
		var have := int(ceil(float(n) * g)) if PcApi.part_level("ram") > 0 else 0
		var w := (r.size.x - 3.0 * 3.0) / float(n)
		for i in n:
			var s := Rect2(r.position.x + i * (w + 3.0), r.position.y, w, r.size.y)
			if i < have:
				draw_rect(s, UI.RAISED, true)
				draw_rect(Rect2(s.position.x + 1.0, s.position.y + 4.0, w - 2.0, 3.0), _lit(g), true)
				for c in 5:
					draw_rect(Rect2(s.position.x + 1.5, s.position.y + 16.0 + c * 15.0, w - 3.0, 10.0), UI.SUB.lerp(UI.DIM, 0.6), true)
			else:
				_empty(s)

	func _storage(r: Rect2) -> void:
		var lv := PcApi.part_level("storage")
		var g := share("storage")
		var n := 4
		var hh := (r.size.y - 3.0 * 4.0) / float(n)
		var have := int(ceil(float(n) * g)) if lv > 0 else 0
		for i in n:
			var d := Rect2(r.position.x, r.position.y + i * (hh + 4.0), r.size.x, hh)
			if i < have:
				PcLook.bevel(self, d, true, UI.DIM.lerp(UI.SUB, 0.5))
				draw_circle(Vector2(d.end.x - 7.0, d.get_center().y), 2.0, _lit(g))
			else:
				_empty(d)

	func _gpu(r: Rect2) -> void:
		var g := share("gpu")
		if PcApi.part_level("gpu") <= 0:
			_empty(r)
			return
		_glow(r, g)
		draw_rect(r, UI.RAISED, true)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 4.0), _lit(g), true)   # the light strip along its top
		var fr := r.size.y * 0.36
		for fx in [0.28, 0.68]:
			_fan(Vector2(r.position.x + r.size.x * fx, r.get_center().y + 2.0), fr, t * 9.0 + fx * 3.0, g)
		draw_rect(Rect2(r.position.x + 10.0, r.end.y, 70.0, 4.0), UI.GOLD.lerp(UI.SUB, 0.55), true)   # the gold fingers

	func _cool(r: Rect2) -> void:
		var g := share("cool")
		var lv := PcApi.part_level("cool")
		var fans := 1 if lv <= 2 else 2
		var step := r.size.y / 2.0
		for i in 2:
			var c := Vector2(r.get_center().x, r.position.y + step * (i + 0.5))
			if i < fans and lv > 0:
				_fan(c, minf(r.size.x, step) * 0.44, t * 7.0 + i, g)
			else:
				draw_arc(c, minf(r.size.x, step) * 0.44, 0.0, TAU, 24, UI.TRACK, 1.0, true)

	func _psu(r: Rect2) -> void:
		var g := share("psu")
		draw_rect(r, UI.RAISED, true)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3.0), _lit(g * 0.8), true)
		_fan(Vector2(r.position.x + r.size.y * 0.55, r.get_center().y), r.size.y * 0.34, t * 5.0, g)
		for i in 6:
			draw_rect(Rect2(r.position.x + r.size.y + 8.0 + i * 12.0, r.position.y + 14.0, 6.0, r.size.y - 26.0), UI.INK, true)

	func _cam(r: Rect2) -> void:
		var g := share("cam")
		if PcApi.part_level("cam") <= 0:
			_empty(r)
			draw_rect(Rect2(r.get_center().x - 4.0, r.end.y, 8.0, 4.0), UI.TRACK, true)   # its empty mount on the case
			return
		PcLook.bevel(self, r, true)
		var c := r.get_center()
		draw_circle(c, r.size.y * 0.32, UI.INK)
		draw_circle(c, r.size.y * 0.22, UI.HAZE.lerp(UI.SUB, g))
		draw_circle(c + Vector2(-2, -2), 1.6, UI.TEXT)
		draw_rect(Rect2(c.x - 4.0, r.end.y, 8.0, 4.0), UI.DIM, true)
