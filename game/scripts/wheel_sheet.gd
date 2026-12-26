class_name WheelSheet
extends BoxContainer
## The free daily wheel: eight segments from Data.WHEEL. The prize is worked
## out and paid by Game.spin_wheel() first; the wheel then spins to it.

const PRIZE_FS := 32   # the prize once the wheel stops (off the scale, named: R19)
var _view: WheelView
var _btn: Button
var _prize: Label
var _where: Label   # after a spin: where the prize went
var _won := {}      # the last spin's result (Game.spin_wheel), shown once the wheel stops


static func open() -> void:
	Kit.sheet("Daily wheel", "", [{"text": "Close", "style": "plain"}], true, WheelSheet.new())


var _right: VBoxContainer
var _cap: HBoxContainer
var _rate: Label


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
	# Prize and button together, so a short screen can put them beside the wheel.
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 12)
	_right.alignment = BoxContainer.ALIGNMENT_CENTER
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_right)
	_prize = UI.display("", 32)
	_prize.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prize.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(_prize)
	_where = UI.label("", UI.FS_BODY, UI.TEXT)
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_where.visible = false
	_right.add_child(_where)
	# What the slices mean, as a small key: a slice wins that much time of
	# your income, paid as cash, or as casino chips where it shows a chip.
	var cap := HBoxContainer.new()
	cap.alignment = BoxContainer.ALIGNMENT_CENTER
	cap.add_theme_constant_override("separation", 6)
	cap.add_child(_Key.new(false))
	cap.add_child(UI.label("Cash", UI.FS_CAPTION, UI.SUB))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	cap.add_child(gap)
	cap.add_child(_Key.new(true))
	cap.add_child(UI.label("Casino chips", UI.FS_CAPTION, UI.SUB))
	_cap = cap
	_right.add_child(cap)
	# And what a slice is worth, in money: "1 h of income: £321K".
	_rate = UI.label("", UI.FS_CAPTION, UI.SUB)
	_rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(_rate)
	_btn = UI.pill("", UI.TEXT, UI.INK, 17, 24)
	_btn.custom_minimum_size = Vector2(0, 52)
	_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # "Next free spin in 5 h 1 min" beside the wheel pushed the column off the card
	if Kit.desktop:
		# A computer: a desktop-sized button; Space or Enter spins.
		_btn.custom_minimum_size = Vector2(0, Kit.primary_h())
		_btn.add_theme_font_size_override("font_size", Kit.fs_body())
		_btn.tooltip_text = "Space or Enter"
	_btn.pressed.connect(_spin)
	_btn.set_meta("pin_go", true)   # a short window: Spin stays in view above Close
	Kit.press_fx(_btn)
	_right.add_child(_btn)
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
	if _btn.text == "Spinning...":
		return
	if Game.wheel_ready() and bool(_btn.get_meta("blocked", false)):
		_won = {}
		_where.visible = false
		_prize.text = ""
		_prize.remove_theme_color_override("font_color")
		_show()
	elif not Game.wheel_ready() and _btn.text != next_words():
		_btn.text = next_words()


func _exit_tree() -> void:
	Game.wheel_reveal()   # closed mid-spin: the figures behind catch up at once


func _layout() -> void:
	## Tall screens: wheel, prize, button down the card (about 560 high with
	## the sheet's title and Close). Shorter ones (a phone or a small tablet on
	## its side): the wheel on the left, prize and button beside it. Height
	## decides, not width: a tablet held upright keeps the tall card.
	var short := Kit.screen().y < 620.0
	# Beside the wheel only when the card is wide enough for the prize column
	# too (a 320 unit phone at Extra text ran the result off the right edge):
	# else the wheel sits above, smaller, and the sheet scrolls.
	var beside := short and Kit.sheet_width() >= 380.0
	vertical = not beside
	# (200 at least: the thinnest slice still has to hold its label.)
	_view.custom_minimum_size = Vector2(190, 190) if beside else (Vector2(0, 200) if short else Vector2(0, 260))
	if Kit.desktop and Kit.screen().y >= 900.0:
		_view.custom_minimum_size = Vector2(0, 360)   # a computer: a bigger wheel on a tall window
	# Beside the wheel the key takes the room there (a fixed 240 ran off the card).
	_cap.custom_minimum_size.x = 0.0 if short else 240.0
	_rate.custom_minimum_size.x = 0.0 if short else 240.0
	_prize.custom_minimum_size.x = 0.0


func _show() -> void:
	var ready := Game.wheel_ready()
	_rate.text = "Each slice pays that much of your income.\nBigger slices come up more often.\n1 h is %s" % Game.money_short(hour_value())
	_btn.text = "Spin for free" if ready else next_words()
	Page.set_enabled(_btn, ready)
	if Kit.desktop and ready:
		UI.paint(_btn, UI.TEXT, UI.INK, 8)
	elif Kit.desktop:
		UI.paint_off(_btn, 8)
	if not _won.is_empty():
		# The result, once: the prize big, where it went under it, and the
		# button says when the next free spin comes.
		_prize.add_theme_font_size_override("font_size", PRIZE_FS)
		_prize.add_theme_color_override("font_color", UI.GOLD)
		_prize.text = won_words(_won)
		_where.text = where_words(_won)
		_where.visible = true
	elif _prize.text == "":
		_prize.text = "Free spin ready" if ready else "Spun today"
		_prize.add_theme_font_size_override("font_size", UI.FS_BODY)   # a quiet line, not a second title


static func won_words(res: Dictionary) -> String:
	## "You won £1.2M": the amount Game.spin_wheel() paid.
	return "You won %s" % Game.money_short(float(res.get("amount", 0.0)))


static func where_words(res: Dictionary) -> String:
	## Where the prize went: chips, cash, or savings (Auto deposit).
	if String(res.get("kind", "")) == "chips":
		return "Added to your casino chips"
	var amount := float(res.get("amount", 0.0))
	var banked := float(res.get("banked", 0.0))
	if banked >= amount - 0.005 and banked > 0.0:
		return "Paid into your savings (Auto deposit)"
	if banked > 0.0:
		return "Added to your cash, %s into savings" % Game.money_short(banked)
	return "Added to your cash"


static func next_words() -> String:
	## "Next free spin in 3 h 12 min" (at local midnight).
	return "Next free spin in %s" % Game.wait_words(Game.wheel_next_s())


func _input(e: InputEvent) -> void:
	## A computer: Space or Enter spins while this is the top pop-up (Enter
	## would otherwise go to its Close).
	if not Kit.desktop or not is_visible_in_tree():
		return
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo or not k.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		return
	if not Game.wheel_ready() or _btn.text == "Spinning...":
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
	Page.set_enabled(_btn, false)
	if Kit.desktop:
		UI.paint_off(_btn, 8)
	_btn.text = "Spinning..."
	var seg := int(res["index"])
	# Land with the chosen segment under the pointer at the top.
	var target := TAU * 5.0 + land_angle(seg)
	Kit.sound("wheel_spin")
	var t := create_tween()
	t.tween_property(_view, "angle", target, Motion.d(3.2)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		_view.win(seg)
		_won = res
		Kit.haptic("success")
		Kit.sound("fanfare")
		_show()
		Game.wheel_reveal()
		Kit._refit_sheets.call_deferred())   # the result lines made it taller: size the card again, so Close stays on screen


class _Key extends Control:
	## The key's swatch: a cream and green slice for income, a brass dot for chips.
	var chips := false

	func _init(c: bool) -> void:
		chips = c
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var m := size * 0.5
		if chips:
			WheelView.chip(self, m, 6.5, UI.BRASS_HI)
			return
		draw_circle(m, 7.0, UI.IVORY)
		draw_colored_polygon(PackedVector2Array([m, m + Vector2(7, 0), m + Vector2(0, 7)]), UI.FELT)
		draw_arc(m, 7.0, 0.0, TAU, 20, UI.BRASS_LO, 1.0, true)


class WheelView extends Control:
	## A carnival wheel: a brass rim of chase bulbs, slices in cream and
	## felt green with the top prize in gold, brass pegs between the slices
	## and a brass pointer that clicks against them. A win flashes the bulbs
	## and lights the slice. Reduce Motion: the bulbs stay lit and still, and
	## a win just lights its slice.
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
		_run()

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
		## The prize slice lights up and the bulbs flash for a moment (with
		## Reduce Motion: the slice stays lit, nothing blinks).
		_win_seg = seg
		_flash_left = 1.8
		_run()
		queue_redraw()

	func geo() -> Array:
		## [centre, radius]: leaves room for the bulb rim and the pointer.
		return [size * 0.5, minf(size.x, size.y) * 0.41]

	func _slice_col(i: int) -> Array:
		## [face, label] for slice i: the top prize gold, the rest cream and
		## felt green in turn, like a fairground wheel.
		var seg: Array = Data.WHEEL[i]
		if float(seg[1]) >= 180.0:
			return [UI.BRASS_HI, UI.INK]
		return [UI.IVORY, UI.INK] if i % 2 == 0 else [UI.FELT, UI.IVORY]

	static func chip(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
		## A casino chip: a disc with an ivory inlay ring and edge notches,
		## so a chips slice reads as chips, not as a dot.
		ci.draw_circle(c, r, col, true, -1.0, true)
		for k in 6:
			var a := TAU * float(k) / 6.0
			ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.72, c + Vector2(cos(a), sin(a)) * r, UI.IVORY, maxf(1.2, r * 0.22), true)
		ci.draw_arc(c, r * 0.55, 0.0, TAU, 16, Color(UI.IVORY, 0.9), maxf(1.0, r * 0.16), true)

	static func time_parts(mins: int) -> Array:
		## ["5", "min"] or ["1", "h"]: the number and its unit, never "5m"
		## (which reads as five million).
		if mins >= 60 and mins % 60 == 0:
			return ["%d" % (mins / 60), "h"]
		return ["%d" % mins, "min"]

	static func label_fs(rad: float) -> int:
		if Kit.desktop and rad >= 140.0:
			return 19
		return 15 if rad >= 100.0 else 13

	static func label_half(i: int, rad: float) -> float:
		## Half the length of slice i's words, its chip included.
		var tp := time_parts(int(Data.WHEEL[i][1]))
		var tw: float = UI.SEMI.get_string_size("%s %s" % [tp[0], tp[1]], HORIZONTAL_ALIGNMENT_LEFT, -1, label_fs(rad)).x
		return (tw + (14.0 if String(Data.WHEEL[i][0]) == "chips" else 0.0)) * 0.5

	static func label_at(i: int, rad: float) -> float:
		## How far from the centre slice i's words sit: their rim end stays
		## clear of the pointer's tip (on a small wheel it covered the number).
		return minf(rad * 0.59, rad - Pointer.reach(rad) - 2.0 - label_half(i, rad))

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
		var lit_win := _win_seg >= 0 and (Motion.reduced() or not flashing() or blink())
		for i in n:
			var a0 := angle + TAU * WheelSheet.start_of(i) - PI / 2.0
			var a1 := a0 + TAU * WheelSheet.share(i)
			var pts := PackedVector2Array([c])
			for k in 13:
				var a := lerpf(a0, a1, float(k) / 12.0)
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			var seg: Array = Data.WHEEL[i]
			var chips := String(seg[0]) == "chips"
			var cols := _slice_col(i)
			var col: Color = cols[0]
			draw_colored_polygon(pts, col)
			# Shade towards the hub and a light edge along the outer rim: a bevel.
			var inner := PackedVector2Array([c])
			for k in 13:
				var a := lerpf(a0, a1, float(k) / 12.0)
				inner.append(c + Vector2(cos(a), sin(a)) * rad * 0.45)
			draw_colored_polygon(inner, Color(UI.INK, 0.14))
			if i == _win_seg:
				# The prize slice: blinking while the bulbs flash, then lit and still.
				draw_colored_polygon(pts, Color(UI.BULB_ON, 0.45 if lit_win and flashing() else (0.3 if lit_win else 0.15)))
			draw_line(c, c + Vector2(cos(a0), sin(a0)) * rad, UI.BRASS_LO, 2.0, true)
			# Label: the time of income along the slice, so even the thinnest
			# holds it, and never upside down; a chip for chips.
			var mid := (a0 + a1) * 0.5
			var tp := time_parts(int(seg[1]))
			var words := "%s %s" % [tp[0], tp[1]]
			var fs := label_fs(rad)
			var tw := f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var cw := 14.0 if chips else 0.0
			var flip := cos(mid) < 0.0
			draw_set_transform(c + Vector2(cos(mid), sin(mid)) * label_at(i, rad), mid + (PI if flip else 0.0))
			var x0 := -(tw + cw) * 0.5
			# The chip sits at the rim end of the words.
			draw_string(f, Vector2(x0 + (cw if flip else 0.0), fs * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, cols[1])
			if chips:
				chip(self, Vector2(x0 + 5.0 if flip else x0 + tw + 9.0, 0.0), 5.0, UI.BRASS if col != UI.FELT else UI.BRASS_HI)
			draw_set_transform(Vector2.ZERO, 0.0)
		# Brass pegs on the rim between the slices: the pointer clicks on them.
		for i in n:
			var a := angle + TAU * WheelSheet.start_of(i) - PI / 2.0
			var pp := c + Vector2(cos(a), sin(a)) * (rad - 4.0)
			draw_circle(pp + Vector2(0.8, 1.2), 3.4, Color(UI.INK, 0.5))
			draw_circle(pp, 3.2, UI.BRASS)
			draw_circle(pp + Vector2(-1, -1), 1.2, UI.BRASS_GLINT)
		# A soft sheen across the top left of the face.
		draw_arc(c, rad * 0.8, PI * 1.08, PI * 1.45, 24, Color(UI.TEXT, 0.07), rad * 0.3, true)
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
		return 14.0 if rad >= 100.0 else 6.0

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
