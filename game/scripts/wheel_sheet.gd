class_name WheelSheet
extends BoxContainer
## The free daily wheel: eight segments from Data.WHEEL, each showing the money
## it pays now. The prize is worked out and paid by Game.spin_wheel() first;
## the wheel then spins to it.

const PRIZE_DESK := 32     # a computer's prize line (off the scale, named: R19)
const VIEW_MIN := 252.0    # the smallest wheel whose thinnest slice holds its money
const VIEW_MAX := 320.0
const COL_MIN := 140.0     # the least room for the column beside the wheel
var _view: WheelView
var _btn: Button
var _prize: Label
var _where: Label   # after a spin: chips, cash or savings
var _where_row: HBoxContainer
var _where_key: Swatch
var _won := {}      # the last spin's result (Game.spin_wheel), shown once the wheel stops
var _spinning := false
var _right: VBoxContainer
var _cap: HBoxContainer
# Beside the wheel the card's own title and Close sit in the column, so a
# phone on its side shows the whole wheel; the sheet's are hidden meanwhile.
var _title: Label
var _close: Button
var _card := {}     # {"panel", "title", "close"}: the sheet around it (open())
var _beside := false
var _col_w := 0.0   # the column's width, for the size of the prize


static func open() -> void:
	var ws := WheelSheet.new()
	if _side_by_side():
		ws.set_meta("wide_sheet", true)   # room for the wheel and a column
	var root := Kit.sheet("Daily wheel", "", [{"text": "Close", "style": "plain"}], true, ws)
	if not ws.is_inside_tree() or not root.is_ancestor_of(ws):
		return   # it was open already
	var it: Dictionary = Kit._stack.back()
	var card := {"panel": it["panel"]}
	for c in (it["col"] as Control).get_children():
		if c is Label:
			card["title"] = c
		elif c is Button:
			card["close"] = c
	ws._card = card
	ws._layout()


static func _side_by_side() -> bool:
	## Wheel on the left, a column beside it: always on a computer; on a phone
	## when it is too short for the tall card and wide enough for both.
	if Kit.desktop:
		return true
	return Kit.screen().y < 620.0 and Kit.sheet_width(true) - 40.0 - VIEW_MIN - 20.0 >= COL_MIN


static func prize(i: int) -> float:
	## What slice i pays now: its minutes of income, as Game.spin_wheel()
	## works it out (casino12_test checks the two agree).
	var seg: Array = Data.WHEEL[i]
	return hour_value() * float(seg[1]) / 60.0


static func share(i: int) -> float:
	## Slice i's real chance (its weight in Data.WHEEL): the face draws it that wide.
	var total := 0.0
	for seg in Data.WHEEL:
		total += float(seg[2])
	return float(Data.WHEEL[i][2]) / total


static func start_of(i: int) -> float:
	## Where slice i begins, as a share of a full turn clockwise from the top
	## (with the wheel unturned).
	var f := 0.0
	for k in i:
		f += share(k)
	return f


static func land_angle(seg: int) -> float:
	## The turn that puts the middle of slice seg under the pointer.
	return -TAU * (start_of(seg) + share(seg) * 0.5)


static func under_pointer(angle: float) -> int:
	## The slice under the pointer when the wheel is turned by angle.
	var f := fposmod(-angle / TAU, 1.0)
	var acc := 0.0
	for i in Data.WHEEL.size():
		acc += share(i)
		if f < acc:
			return i
	return Data.WHEEL.size() - 1


static func hour_value() -> float:
	## One hour of income, as the wheel counts it.
	return Game.wheel_hour()


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_view = WheelView.new()
	add_child(_view)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 12)
	_right.alignment = BoxContainer.ALIGNMENT_CENTER
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_right)
	if not Kit.desktop:
		_title = UI.label("Daily wheel", UI.FS_SHEET_TITLE, UI.TEXT, true)
		_title.size_flags_vertical = Control.SIZE_EXPAND
		_right.add_child(_title)
	# After the spin: the money, then one word for where it went.
	_prize = UI.display("", UI.FS_TITLE, UI.GOLD)
	_prize.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prize.visible = false
	_right.add_child(_prize)
	_where_row = HBoxContainer.new()
	_where_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_where_row.add_theme_constant_override("separation", 8)
	_where_row.visible = false
	_right.add_child(_where_row)
	_where_key = Swatch.new(false)
	_where_row.add_child(_where_key)
	_where = UI.label("", UI.FS_BODY, UI.TEXT)
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_where_row.add_child(_where)
	# The key: green slices with a chip pay chips, the others cash.
	_cap = HBoxContainer.new()
	_cap.alignment = BoxContainer.ALIGNMENT_CENTER
	_cap.add_theme_constant_override("separation", 8)
	for chips in [true, false]:
		if not chips:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(8, 0)
			_cap.add_child(gap)
		_cap.add_child(Swatch.new(chips))
		_cap.add_child(UI.label("Chips" if chips else "Cash", Kit.fs_body(), UI.TEXT))
	_right.add_child(_cap)
	_btn = UI.pill("", UI.TEXT, UI.INK, 17, 24)
	_btn.custom_minimum_size = Vector2(0, 52)
	_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # "Next spin in 23 h 38 min" beside the wheel pushed the column off the card
	if Kit.desktop:
		# A computer: a desktop-sized button; Space or Enter spins.
		_btn.custom_minimum_size = Vector2(0, Kit.primary_h())
		_btn.add_theme_font_size_override("font_size", Kit.fs_body())
		_btn.tooltip_text = "Space or Enter"
	_btn.pressed.connect(_spin)
	_btn.set_meta("pin_go", true)   # a short window: Spin stays in view above Close
	Kit.press_fx(_btn)
	_right.add_child(_btn)
	if Kit.desktop:
		_right.move_child(_cap, -1)   # a computer: the key under the button
	else:
		_close = Kit._action_button({"text": "Close", "style": "plain"})
		_close.pressed.connect(func():
			if _card.has("close") and is_instance_valid(_card["close"]):
				(_card["close"] as Button).pressed.emit())
		_right.add_child(_close)
	_layout()
	Kit.layout_changed.connect(func(_l: bool): _layout())
	get_viewport().size_changed.connect(_layout)   # a window resize within one size class
	_show()
	var tick := Timer.new()   # r13: left open over midnight it went on saying "Spun today"
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(_tick)
	add_child(tick)


func _tick() -> void:
	if _spinning:
		return
	if Game.wheel_ready() and bool(_btn.get_meta("blocked", false)):
		_won = {}   # a new day: a fresh wheel, its slices live again
		_view.clear()
		_show()
		_refit()
	elif not Game.wheel_ready() and _btn.text != next_words():
		_btn.text = next_words()
	if _won.is_empty():
		_view.hour = hour_value()   # the slices follow your income until you spin


func _exit_tree() -> void:
	Game.wheel_reveal()   # closed mid-spin: the figures behind catch up at once


func _layout() -> void:
	## Upright: wheel, result, key and button down the card. A phone or small
	## tablet on its side: the wheel on the left, the rest beside it. A
	## computer: always side by side, with a bigger wheel. Never under VIEW_MIN: the
	## thinnest slice has to hold its money. (A window too short for even that
	## scrolls; Spin and Close stay pinned.)
	var scr := Kit.screen()
	_beside = _side_by_side()
	if _card.has("panel") and is_instance_valid(_card["panel"]):
		(_card["panel"] as Control).set_meta("wide_sheet", _beside)   # Kit sizes the card by it when the phone turns
	vertical = not _beside
	var inner := Kit.sheet_width(_beside) - (48.0 if Kit.desktop else 40.0)
	var gap := 24 if Kit.desktop else (20 if _beside else 12)
	add_theme_constant_override("separation", gap)
	var dim := VIEW_MIN
	if Kit.desktop:
		dim = 440.0 if scr.x >= 1920.0 and scr.y >= 900.0 else (360.0 if scr.y >= 700.0 else 300.0)
		dim = minf(dim, maxf(VIEW_MIN, inner - gap - 200.0))
	elif _beside:
		# The card's 24 margin, 42 padding and 16 under the wheel come off.
		dim = clampf(scr.y - Kit.top_inset - Kit.bottom_inset - 82.0, VIEW_MIN, minf(VIEW_MAX, inner - gap - COL_MIN))
	else:
		dim = clampf(scr.y - 390.0, VIEW_MIN, maxf(VIEW_MIN, minf(VIEW_MAX, inner)))
	_view.custom_minimum_size = Vector2(dim if _beside else 0.0, dim)
	_col_w = inner - dim - gap if _beside else inner
	var own := _beside and _card.has("close")
	for c in [_title, _close]:
		if c != null:
			(c as Control).visible = own
	if not Kit.desktop:
		for k in ["title", "close"]:
			if _card.has(k) and is_instance_valid(_card[k]):
				(_card[k] as Control).visible = not own
	_fit_words()


func _show() -> void:
	var ready := Game.wheel_ready()
	if _won.is_empty():
		_view.hour = hour_value()
	_btn.text = "Spin" if ready else next_words()
	Page.set_enabled(_btn, ready)
	if Kit.desktop and ready:
		UI.paint(_btn, UI.TEXT, UI.INK, 8)
	elif Kit.desktop:
		UI.paint_off(_btn, 8)
	_fit_words()


func _fit_words() -> void:
	## The result: "+£X" as big as the column holds, then where it went.
	if _where == null:
		return
	var won := not _won.is_empty()
	_prize.visible = won
	_where_row.visible = won
	if not Kit.desktop and not _beside and _card.has("title") and is_instance_valid(_card["title"]):
		# A small phone upright: the title makes room, so the whole result shows.
		(_card["title"] as Control).visible = not won or Kit.screen().y - Kit.top_inset - Kit.bottom_inset >= 590.0
	_cap.visible = not won   # the result has its own word and mark: never "Chips" twice
	if not won:
		return
	UI.set_display(_prize, won_words(_won))
	var f := _prize.get_theme_font("font")
	for fs in ([PRIZE_DESK, UI.FS_FIGURE, UI.FS_SHEET_TITLE] if Kit.desktop else [UI.FS_TITLE, UI.FS_FIGURE, UI.FS_SHEET_TITLE]):
		_prize.add_theme_font_size_override("font_size", fs)   # size-ok: one of the named sizes above
		if f.get_string_size(_prize.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= _col_w:
			break
	_where.text = where_words(_won)
	_where_key.set_chips(String(_won.get("kind", "")) == "chips")
	var tw := UI.REG.get_string_size(_where.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.FS_BODY).x
	var long := tw + 34.0 > _col_w   # "Cash, £1.2M into savings" in a narrow column takes two lines
	_where_key.visible = not long
	_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	_where.size_flags_horizontal = Control.SIZE_EXPAND_FILL if long else Control.SIZE_FILL


func _refit() -> void:
	Kit._refit_sheets.call_deferred()   # the card's lines changed: size it again, so Close stays on screen


static func won_words(res: Dictionary) -> String:
	## "+£1.2M": the amount Game.spin_wheel() paid, as the slice shows it.
	return "+%s" % Game.money_short(float(res.get("amount", 0.0)))


static func where_words(res: Dictionary) -> String:
	## What the prize is: chips, cash, or savings (Auto deposit).
	if String(res.get("kind", "")) == "chips":
		return "Chips"
	var amount := float(res.get("amount", 0.0))
	var banked := float(res.get("banked", 0.0))
	if banked >= amount - 0.005 and banked > 0.0:
		return "Savings"
	if banked > 0.0:
		return "Cash, %s into savings" % Game.money_short(banked)
	return "Cash"


static func next_words() -> String:
	## "Next spin in 3 h 12 min" (at local midnight).
	return "Next spin in %s" % Game.wait_words(Game.wheel_next_s())


func _input(e: InputEvent) -> void:
	## A computer: Space or Enter spins while this is the top pop-up (Enter
	## would otherwise go to its Close).
	if not Kit.desktop or not is_visible_in_tree() or not Kit.has_open() or not (Kit._stack.back()["root"] as Node).is_ancestor_of(self):
		return
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo or not k.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		return
	if not Game.wheel_ready() or _spinning:
		return
	get_viewport().set_input_as_handled()
	_spin()


func _spin() -> void:
	var res := Game.spin_wheel(true)   # paid and saved before the wheel turns, shown when it stops
	if res.is_empty():
		Motion.shake(_btn)
		return
	Kit.haptic("medium")
	Kit.sound("tap")
	_spinning = true
	_won = {}
	_show()   # the button says when the next spin comes; the old result goes
	var seg := int(res["index"])
	_view.freeze(seg, float(res["amount"]))
	# Land with the chosen segment under the pointer at the top.
	_view.angle = fposmod(_view.angle, TAU)   # a second spin (left open over midnight) turns as far as the first
	var target := TAU * 5.0 + land_angle(seg)
	Kit.sound("wheel_spin")
	var t := create_tween()
	t.tween_property(_view, "angle", target, Motion.d(3.2)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		_spinning = false
		_view.win(seg)
		_won = res
		Kit.haptic("success")
		Kit.sound("fanfare")
		_show()
		Game.wheel_reveal()
		_refit())


class Swatch extends Control:
	## A swatch in a slice's own colours: green with a chip's edge and mark for
	## chips, plain ivory for cash.
	var chips := false

	func _init(c: bool) -> void:
		chips = c
		custom_minimum_size = Vector2(24, 24)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_chips(c: bool) -> void:
		chips = c
		queue_redraw()

	func _draw() -> void:
		var m := size * 0.5
		draw_circle(m, 12.0, UI.FELT if chips else UI.IVORY, true, -1.0, true)
		if chips:
			for k in 12:
				var a := TAU * float(k) / 12.0
				draw_arc(m, 10.5, a, a + TAU / 24.0, 4, UI.IVORY, 3.0, true)
			WheelView.chip(self, m, 5.5, UI.BRASS_HI)


class WheelView extends Control:
	## A carnival wheel: a brass rim of chase bulbs, slices coloured by what
	## they pay, brass pegs between them and a brass pointer that clicks
	## against the pegs. A win flashes the bulbs and its slice, and the other
	## slices go dim. Reduce Motion: the bulbs stay lit and still, nothing blinks.
	## The face is drawn only when it turns or wins; the bulbs (Bulbs) and the
	## pointer (Pointer) are children that redraw on their own.
	const KICK_MS := 140.0   # how long the pointer takes to fall back after a peg
	# At rest the pointer sits in the middle of a slice, not on a peg.
	var angle := WheelSheet.land_angle(0):
		set(v):
			angle = v
			# One tick a peg: the pegs sit where the slices change.
			var idx := int(floor(v / TAU)) * Data.WHEEL.size() + WheelSheet.under_pointer(v)
			if idx != _peg_i:
				_peg_i = idx
				var ms := Time.get_ticks_msec()
				if ms - _tick_ms >= 40:   # never a buzz of ticks at full speed
					Kit.sound("ball_tick")
				_tick_ms = ms
			queue_redraw()
			if _pointer != null:
				_pointer.queue_redraw()
	# One hour of income: what the slices' money is worked out from. The sheet
	# keeps it live until a spin, then freeze() holds it at what the spin paid.
	var hour := 0.0:
		set(v):
			if v != hour:
				hour = v
				_measure()
	var words := PackedStringArray()   # each slice's money, as drawn
	var fs := UI.FS_CAPTION            # the one text size all eight fit at
	var _paid_seg := -1   # the slice this spin paid, and what it paid
	var _paid := 0.0
	var _peg_i := -1
	var _tick_ms := -100000
	var _phase := 0
	var _flash_left := 0.0
	var _win_seg := -1
	var _timer: Timer
	var _bulbs: Bulbs
	var _pointer: Pointer

	func _ready() -> void:
		_bulbs = Bulbs.new(self)
		_pointer = Pointer.new(self)
		for c in [_bulbs, _pointer]:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			(c as Control).set_anchors_preset(Control.PRESET_FULL_RECT)
			add_child(c)
		_timer = Timer.new()
		_timer.wait_time = 1.0 / 12.0
		_timer.timeout.connect(_tick)
		add_child(_timer)
		visibility_changed.connect(_run)
		resized.connect(_measure)
		_run()

	func freeze(seg: int, amount: float) -> void:
		## The spin is paid: every slice stays at that spin's hour, and the one
		## it lands on shows exactly the amount paid.
		_win_seg = -1
		_paid_seg = seg
		_paid = amount
		hour = amount * 60.0 / float(Data.WHEEL[seg][1])
		_measure()

	func _measure() -> void:
		var now := PackedStringArray()
		for i in Data.WHEEL.size():
			now.append(Game.money_short(_paid if i == _paid_seg else hour * float(Data.WHEEL[i][1]) / 60.0))
		var best := label_fs(now, float(geo()[1]))
		if now != words or best != fs:
			words = now
			fs = best
			queue_redraw()

	func _run() -> void:
		if _timer == null or not _timer.is_inside_tree():
			return
		if is_visible_in_tree() and not Motion.reduced():
			_timer.start()
		else:
			_timer.stop()
		_bulbs.queue_redraw()

	func _tick() -> void:
		## The chase moves on (only the bulbs redraw); while a win flashes the
		## lit slice blinks with them.
		var was_on := _flash_left > 0.0
		if was_on:
			_flash_left -= _timer.wait_time
		_phase += 1
		_bulbs.queue_redraw()
		if was_on:
			queue_redraw()

	func flashing() -> bool:
		return _flash_left > 0.0 and not Motion.reduced()

	func blink() -> bool:
		return flashing() and (_phase / 2) % 2 == 0

	func win(seg: int) -> void:
		## The prize slice and the bulbs flash for a moment (not with Reduce
		## Motion), and the other slices go dim.
		_win_seg = seg
		_flash_left = 1.8
		_run()
		queue_redraw()

	func clear() -> void:
		## A new day: no slice lit, none dimmed.
		_win_seg = -1
		_paid_seg = -1
		_flash_left = 0.0
		_measure()
		queue_redraw()

	func geo() -> Array:
		## [centre, radius]: leaves room for the bulb rim and the pointer.
		return [size * 0.5, rad_for(minf(size.x, size.y))]

	static func rad_for(dim: float) -> float:
		return maxf(1.0, dim * 0.5 - 23.0)

	func _get_tooltip(at: Vector2) -> String:
		## A computer, resting on a slice: "£17.2M in chips. 12 in 100."
		var gg := geo()
		var v: Vector2 = at - (gg[0] as Vector2)
		if not Kit.desktop or v.length() > float(gg[1]) or words.is_empty():
			return ""
		var i := WheelSheet.under_pointer(angle - v.angle() - PI / 2.0)
		return "%s in %s. %d in 100." % [words[i], "chips" if is_chips(i) else "cash", roundi(WheelSheet.share(i) * 100.0)]

	static func is_chips(i: int) -> bool:
		return String(Data.WHEEL[i][0]) == "chips"

	static func top_cash() -> int:
		## The biggest cash prize: the gold slice.
		var best := -1
		for i in Data.WHEEL.size():
			if not is_chips(i) and (best < 0 or float(Data.WHEEL[i][1]) > float(Data.WHEEL[best][1])):
				best = i
		return best

	static func slice_col(i: int) -> Array:
		## [face, label] for slice i, by what it pays: chips felt green, cash
		## ivory, the biggest cash prize gold.
		if is_chips(i):
			return [UI.FELT, UI.IVORY]
		return [UI.BRASS_HI if i == top_cash() else UI.IVORY, UI.INK]

	static func chip(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
		## A casino chip: a disc with an ivory inlay ring and edge notches,
		## so a chips slice reads as chips, not as a dot.
		ci.draw_circle(c, r, col, true, -1.0, true)
		for k in 6:
			var a := TAU * float(k) / 6.0
			ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.72, c + Vector2(cos(a), sin(a)) * r, UI.IVORY, maxf(1.2, r * 0.22), true)
		ci.draw_arc(c, r * 0.55, 0.0, TAU, 16, Color(UI.IVORY, 0.9), maxf(1.0, r * 0.16), true)

	# A slice's money runs along it. It has to clear the pointer's tip at the
	# rim end, and at the hub end the slice must be wider than the text is high.
	const CAP := 0.72   # a figure's height against the text size

	static func sizes() -> Array:
		## The text sizes a slice may use, biggest first.
		if Kit.desktop:
			return [19, 17, 15, 14]
		return [UI.FS_BODY, UI.FS_SECONDARY, UI.FS_CAPTION]

	static func mark_r(rad: float) -> float:
		return 7.0 if rad >= 120.0 else 5.0

	static func label_len(i: int, text: String, at_fs: int, rad: float) -> float:
		## The length of slice i's money, its chip mark included.
		var mark := mark_r(rad) * 2.0 + 3.0 if is_chips(i) else 0.0
		return UI.SEMI.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, at_fs).x + mark

	static func label_out(rad: float) -> float:
		## The farthest from the centre a label goes: 4 short of the pointer's tip.
		return rad - Pointer.reach(rad) - 4.0

	static func label_in(i: int, at_fs: int, rad: float) -> float:
		## The nearest: clear of the hub, where the slice is still wide enough.
		return maxf(rad * 0.2 + 1.0, (CAP * at_fs + 2.0) / (2.0 * tan(PI * WheelSheet.share(i))))

	static func label_fs(texts: PackedStringArray, rad: float) -> int:
		## The biggest size at which all the slices' money fits.
		for s in sizes():
			var ok := true
			for i in texts.size():
				if label_in(i, s, rad) + label_len(i, texts[i], s, rad) > label_out(rad):
					ok = false
					break
			if ok:
				return s
		return sizes().back()

	static func label_at(i: int, text: String, at_fs: int, rad: float) -> float:
		## How far from the centre the middle of slice i's label sits.
		var half := label_len(i, text, at_fs, rad) * 0.5
		return minf(maxf(rad * 0.6, label_in(i, at_fs, rad) + half), label_out(rad) - half)

	func _draw() -> void:
		var gg := geo()
		var c: Vector2 = gg[0]
		var rad: float = gg[1]
		var n := Data.WHEEL.size()
		var f: Font = UI.SEMI
		# The rim: a brass ring the bulbs sit in (Bulbs draws them).
		draw_circle(c + Vector2(0, 5), rad + 14.0, Color(UI.INK, 0.5))
		CasinoDecor.brass_ring(self, c, rad, rad + 14.0)
		draw_circle(c, rad + 1.0, UI.WALNUT_DARK)
		for i in n:
			var a0 := angle + TAU * WheelSheet.start_of(i) - PI / 2.0
			var a1 := a0 + TAU * WheelSheet.share(i)
			var pts := PackedVector2Array([c])
			for k in 13:
				pts.append(c + Vector2.from_angle(lerpf(a0, a1, float(k) / 12.0)) * rad)
			var chips := is_chips(i)
			var cols := slice_col(i)
			draw_colored_polygon(pts, cols[0])
			if chips:
				# A chip's edge: ivory notches along the rim.
				var many := maxi(2, roundi((a1 - a0) / deg_to_rad(8.0)))
				var step := (a1 - a0) / float(many)
				for k in many:
					var m := a0 + (float(k) + 0.5) * step
					draw_arc(c, rad - 3.6, m - step * 0.25, m + step * 0.25, 4, UI.IVORY, 6.0, true)
			if i == _win_seg and blink():
				draw_colored_polygon(pts, Color(UI.BULB_ON, 0.45))   # it blinks with the bulbs, then stays plain
			# Label: the money along the slice, never upside down.
			if i < words.size():
				var mid := (a0 + a1) * 0.5
				var tw := f.get_string_size(words[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var full := label_len(i, words[i], fs, rad)
				var flip := cos(mid) < -0.001
				draw_set_transform(c + Vector2.from_angle(mid) * label_at(i, words[i], fs, rad), mid + (PI if flip else 0.0))
				# The chip sits at the rim end of the words.
				draw_string(f, Vector2(full * 0.5 - tw if flip else -full * 0.5, fs * CAP * 0.5), words[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, cols[1])
				if chips:
					var mr := mark_r(rad)
					chip(self, Vector2((mr - full * 0.5) if flip else (full * 0.5 - mr), 0.0), mr, UI.BRASS_HI)
				draw_set_transform(Vector2.ZERO, 0.0)
			if _win_seg >= 0 and i != _win_seg:
				draw_colored_polygon(pts, Color(UI.INK, 0.45))   # the rest step back
		for i in n:
			var a := angle + TAU * WheelSheet.start_of(i) - PI / 2.0
			draw_line(c, c + Vector2.from_angle(a) * rad, UI.BRASS_LO, 2.0, true)
		# Brass pegs on the rim between the slices: the pointer clicks on them.
		for i in n:
			var a := angle + TAU * WheelSheet.start_of(i) - PI / 2.0
			var pp := c + Vector2(cos(a), sin(a)) * (rad - 4.0)
			draw_circle(pp + Vector2(0.8, 1.2), 3.4, Color(UI.INK, 0.5))
			draw_circle(pp, 3.2, UI.BRASS)
			draw_circle(pp + Vector2(-1, -1), 1.2, UI.BRASS_GLINT)
		# The hub: a brass boss in a ring.
		CasinoDecor.brass_ring(self, c, rad * 0.12, rad * 0.2)
		CasinoGame.draw_ball(self, c, rad * 0.13, UI.BRASS_HI)


class Bulbs extends Control:
	## The chase bulbs round the rim: the only part that redraws at rest.
	var wheel: WheelView

	func _init(w: WheelView) -> void:
		wheel = w

	func _draw() -> void:
		var gg := wheel.geo()
		var c: Vector2 = gg[0]
		var rad: float = gg[1]
		var n := Data.WHEEL.size() * 3
		var br := clampf(rad * 0.022, 2.2, 3.6)
		var still := Motion.reduced()
		for k in n:
			var ba := TAU * float(k) / float(n) - PI / 2.0
			var bp := c + Vector2(cos(ba), sin(ba)) * (rad + 7.0)
			var lit := still or (k + wheel._phase) % 3 == 0
			if wheel.flashing():
				lit = wheel.blink()
			if lit:
				draw_circle(bp, br * 2.4, Color(UI.BULB_ON, 0.2))
				draw_circle(bp, br, UI.BULB_ON)
				draw_circle(bp + Vector2(-br * 0.3, -br * 0.3), br * 0.4, Color(UI.BRASS_GLINT, 0.9))
			else:
				draw_circle(bp, br, UI.BULB_OFF)


class Pointer extends Control:
	## The pointer at the top: a brass flap with an ivory edge, on a pin; a
	## peg knocks it aside and it falls back.
	var wheel: WheelView

	const PIN := 16.0   # the pin sits this far outside the face

	func _init(w: WheelView) -> void:
		wheel = w

	static func reach(rad: float) -> float:
		## How far the tip comes into the face: less on a small wheel.
		return 14.0 if rad >= 120.0 else 7.0

	func _draw() -> void:
		var gg := wheel.geo()
		var c: Vector2 = gg[0]
		var rad: float = gg[1]
		var tip := PIN + reach(rad)
		var since := float(Time.get_ticks_msec() - wheel._tick_ms)
		var kick := 0.0
		if since < WheelView.KICK_MS and not Motion.reduced():
			kick = -0.32 * (1.0 - since / WheelView.KICK_MS)
		var pin := c + Vector2(0, -rad - PIN)
		draw_set_transform(pin, kick)
		var tri := PackedVector2Array([Vector2(-12, 0), Vector2(12, 0), Vector2(0, tip)])
		var sh := PackedVector2Array()
		for q in tri:
			sh.append(q + Vector2(2, 3))
		draw_colored_polygon(sh, Color(UI.INK, 0.5))
		draw_polygon(tri, PackedColorArray([UI.BRASS_HI, UI.BRASS_LO, UI.BRASS]))
		draw_line(Vector2(-12, 0), Vector2(0, tip), Color(UI.BRASS_GLINT, 0.6), 1.2, true)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), UI.IVORY, 1.5, true)   # an ivory edge: it reads on every slice
		draw_set_transform(Vector2.ZERO, 0.0)
		CasinoGame.draw_ball(self, pin, 6.5, UI.BRASS_HI)
		# Let the flap fall back: one redraw a frame from _process. (This once
		# asked for the next redraw from inside _draw, deferred, which ran in
		# the same frame again and again until the kick was over: up to 140 ms
		# a frame after every peg, the wheel's lag on a PC.)
		set_process(since < WheelView.KICK_MS)

	func _ready() -> void:
		set_process(false)

	func _process(_dt: float) -> void:
		queue_redraw()
