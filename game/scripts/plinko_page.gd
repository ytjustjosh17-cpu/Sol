class_name PlinkoPage
extends CasinoGame
## Plinko: drop a ball through 12 rows of pegs into a slot. Each drop is bet,
## worked out (PlinkoMath) and paid at once; the ball then falls along that
## path. Several balls can be in the air; the chips shown catch up as they land.
## Drops can be spammed (1.11.x): every tap drops a ball at once, up to
## MAX_BALLS in the air; past that a drop is paid and shown at once.

const RISKS := ["low", "medium", "high"]
const RISK_NAMES := ["Low", "Medium", "High"]
const MAX_BALLS := 300   # in the air at once; more drops land at once (still bet and paid)
const CROWD := 12        # more balls than this in the air: lighter drawing and feedback
const SOUND_GAP_MS := 60 # landing sounds closer than this play once
const DESK_MAX := Vector2(1500, 1100)   # a computer: the cabinet fills the stage

var _pm := PlinkoMath.new()
var _board: Board
var _bet: BetBar
var _go: Button
var _seg: Segmented
var _hidden_win := 0.0
var _snd_ms := -1000


func _init() -> void:
	super("Plinko", true)
	key_repeat = true   # hold Space to keep dropping


func play_button() -> Button:
	return _go


func build_game() -> void:
	add_results_strip("plinko")
	_board = Board.new()
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not Kit.desktop:
		_keep_board()
		resized.connect(_keep_board)
	_board.landed.connect(_on_landed)
	area.add_child(_board)
	tree_exiting.connect(_book_balls)
	pin_results(_board.pins, true)   # the last five stacked down the glass's right edge
	if not Kit.desktop:
		results.sort_children.connect(func(): Kit.layout_soon(_clear_pins))
	_bet = BetBar.new()
	_bet.key = game_id()
	_bet.pay_x = full_pay_x()
	dock.add_child(_bet)
	_seg = Segmented.new(RISK_NAMES)
	_seg.index = clampi(int(Game.ui.get("plinko_risk", 1)), 0, 2)
	_seg.select(_seg.index)
	_seg.changed.connect(func(i: int):
		if not _board.balls.is_empty():
			# The buckets would change under balls already paid: wait for them.
			_seg.select(RISKS.find(_board.risk))
			Motion.shake(_seg)
			Kit.toast("Wait for the balls to land")
			return
		Game.ui["plinko_risk"] = i
		_board.set_risk(RISKS[i]))
	dock.add_child(_seg)
	_board.set_risk(RISKS[_seg.index])
	_go = primary("Drop", _on_drop)
	dock.add_child(_go)


func go_word() -> String:
	return "drop"


func game_id() -> String:
	return "plinko"


func is_busy() -> bool:
	## The rail waits while balls are still falling.
	return _board != null and not _board.balls.is_empty()


func desk_board_max() -> Vector2:
	return DESK_MAX


func info_content() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(how_to(["Drop a ball. Each drop is one bet.", "It pays the slot it lands in.", "Drop more while balls still fall."]))
	box.add_child(_pays())
	return box


func _pays() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	for i in RISKS.size():
		var t: Array = PlinkoMath.TABLES[RISKS[i]]
		box.add_child(pay_line(RISK_NAMES[i], "edge ×%s · middle ×%s" % [_num(float(t[0])), _num(float(t[6]))], i == _seg.index))
	return box


static func _num(m: float) -> String:
	return ("%d" % int(m)) if m >= 10.0 or is_equal_approx(m, roundf(m)) else str(m)


func _keep_board() -> void:
	## Split screen: the page scrolls and the board keeps a playable height
	## (it shrank to nothing). Taller pages fit everything without a scroll.
	var h := 170.0 if _page_size().y < 480.0 else 0.0
	if _board.custom_minimum_size.y != h:
		_board.custom_minimum_size.y = h


func _clear_pins() -> void:
	## The very shortest phones: the board is so low that its pins spread
	## under the last results. Only what stands clear of every pin shows: the
	## newest result, without "Last" over it, and nothing before a round.
	if results == null:
		return
	var last := results.get_child(0) as Control
	var kids := results.get_children().filter(func(c): return c.visible or c == last)
	if very_short() and _hits_pins(kids):
		kids.erase(last)
		while not kids.is_empty() and _hits_pins(kids):
			kids.pop_back()
	# Only what changes is set: a child shown or hidden lays the strip out again.
	for c: Control in results.get_children():
		if (c.visible or c == last) and c.visible != kids.has(c):
			c.visible = kids.has(c)


func _hits_pins(kids: Array) -> bool:
	## True when these results, stacked down the right edge, touch a pin.
	var g := _board._geo()
	var r := _board.peg_r(g) + 2.0
	var at := _board.pins.position + Vector2(_board.pins.size.x - 12.0, 12.0)
	for c: Control in kids:
		var m := c.get_combined_minimum_size()
		var box := Rect2(at - Vector2(m.x, 0.0), m).grow(r)
		for row in PlinkoMath.ROWS:
			for k in row + 3:
				if box.has_point(_board._peg(row, k, g)):
					return true
		at.y += m.y + float(results.get_theme_constant("separation"))
	return false


static func slot_num(m: float, gap: float) -> String:
	## On a pay slot: ".6" where the slot is too narrow for "0.6" (a fold's
	## cover: the middle ones ran together).
	var t := _num(m)
	return t.trim_prefix("0") if gap < 22.0 and t.begins_with("0.") else t


func refresh() -> void:
	if _go == null:
		return
	_bet.refresh()
	status.set_chips(Game.chips() - _hidden_win)
	_go.text = "Drop · " + Game.money_short(_bet.value)
	_seg.modulate.a = 0.4 if not _board.balls.is_empty() else 1.0


func _on_drop() -> void:
	_bet.refresh()
	var bet := _bet.value
	if bet > Game.chips() + 0.001:
		Kit.toast("Not enough chips")
		Motion.shake(_go)
		offer_chips()
		return
	var waiting := Game.jackpot_pending() > 0.0
	if not Game.casino_stake(bet):
		Kit.toast("That bet isn't allowed")
		Motion.shake(_go)
		return
	var risk: String = RISKS[_seg.index]
	var d := _pm.drop()
	var m := PlinkoMath.mult(risk, int(d["slot"]))
	var paid := Game.casino_pay(bet * m, true, bet) if m > 0.0 else 0.0   # paid and saved before it falls
	var gold := not waiting and Game.jackpot_pending() > 0.0   # this ball's bet rolled the jackpot
	Kit.sound("tap")
	_hidden_win += paid   # (_on_landed takes it off again, so an at-once drop adds it too)
	if Motion.reduced() or _board.balls.size() >= MAX_BALLS:
		_on_landed(int(d["slot"]), paid, bet, gold)   # (a full board: this one lands at once)
		return
	_board.add_ball(d["path"], int(d["slot"]), paid, bet, gold)
	refresh()


func _book_balls() -> void:
	## r13: balls still falling as you leave were paid when dropped; they go
	## on the "Last" strip too, as they would have landing.
	if Kit.moving_pages:
		return
	for b in _board.balls:
		record_result(float(b["bet"]), float(b["paid"]))


func _on_landed(slot: int, paid: float, bet: float, gold := false) -> void:
	_hidden_win = maxf(0.0, _hidden_win - paid)
	# A jackpot waits for its own ball: an earlier one landing doesn't show it.
	hold_jackpot = not gold and _board.gold_in_air()
	_win_feedback(slot, paid, bet)
	record_result(bet, paid)   # after win_fx, so a jackpot it paid counts in the net
	hold_jackpot = false
	refresh()


func _win_feedback(slot: int, paid: float, bet: float) -> void:
	## Everything a landing shows and plays, in one place: the bucket pulses,
	## the win counts up, big multipliers burst. Never blocks taps.
	var m := paid / maxf(bet, 0.0001)
	var ms := Time.get_ticks_msec()
	var due := Game.jackpot_pending() > 0.0 and not hold_jackpot
	if ms - _snd_ms >= SOUND_GAP_MS:   # a stream of balls: one sound per moment, not one each
		_snd_ms = ms
		Kit.sound("ball_drop")
		if is_real_win(paid, bet) and paid < bet * 10.0 and not due:
			Kit.sound("win_small")   # a big win gets win_fx's fanfare instead
	_board.flash(slot, m >= 10.0)
	# Balls land quickly one after another: only a real win gets a buzz.
	status.set_win(paid, paid > bet * 1.001)
	# A jackpot is paid even on a losing bucket.
	if paid > bet * 1.01 or due:
		# A crowd of balls: no confetti for each big one (it would pile up);
		# the bucket still flares and the win still shows.
		win_fx(paid, bet, 10.0 if _board.balls.size() <= CROWD else INF, _board.slot_center(slot))
	else:
		_note_round(bet, paid - bet)   # r7: a loss (or a tiny win) is a round on the rail's "This visit" too


class Board extends Control:
	## The cabinet: brass pegs in a triangle on a deep back panel, lit pay
	## slots at the foot, balls falling, a glass front over it all. The panel,
	## pegs and slots are drawn once (Back, behind); the glass once (Glass, in
	## front); this node draws only what moves: struck pegs, lit slots, balls.
	signal landed(slot: int, paid: float, bet: float, gold: bool)
	const STEP_S := 0.13
	const TICK_GAP_MS := 55   # peg ticks closer than this (several balls) play once
	var risk := "medium"
	var balls: Array = []     # {path, slot, paid, bet, t}
	var _flash := {}          # slot -> time left
	var _big := {}            # slot -> true when a big multiplier was hit (a wider burst)
	var _hits := {}           # "row:k" -> time left: a peg glows briefly when the ball strikes it
	var _tick_ms := 0
	var _back: Back
	var _fx: Fx        # the lit slots and their ripples, clipped to the back panel
	var _glass: Glass
	var pins: Control   # inside the case: where the last results ride

	func _init() -> void:
		set_process(false)
		_back = Back.new(self)
		_back.show_behind_parent = true
		add_child(_back)
		_fx = Fx.new(self)
		_fx.show_behind_parent = true   # under the balls
		add_child(_fx)
		_glass = Glass.new()
		add_child(_glass)
		pins = Control.new()
		add_child(pins)
		for c in [_back, _fx, _glass, pins]:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			(c as Control).set_anchors_preset(Control.PRESET_FULL_RECT)
		resized.connect(func():
			var k := inset() if Kit.desktop else 0.0   # a phone: where it always was
			pins.offset_left = k
			pins.offset_top = k
			pins.offset_right = -k
			pins.offset_bottom = -k
			var fk := inset()
			_fx.offset_left = fk
			_fx.offset_top = fk
			_fx.offset_right = -fk
			_fx.offset_bottom = -fk)

	func set_risk(r: String) -> void:
		risk = r
		_back.queue_redraw()
		queue_redraw()

	func gold_in_air() -> bool:
		return balls.any(func(b): return bool(b.get("gold", false)))

	func add_ball(path: Array, slot: int, paid: float, bet: float, gold := false) -> void:
		balls.append({"path": path, "slot": slot, "paid": paid, "bet": bet, "t": 0.0, "gold": gold})
		_place(balls[-1])
		set_process(true)

	func _place(b: Dictionary) -> void:
		## Where the ball's next hop starts and leans, in gaps from the middle:
		## worked out as it strikes a peg, not for every ball every frame.
		var path: Array = b["path"]
		var step := int(float(b["t"]) / STEP_S)
		var rights := 0
		for i in mini(step, path.size()):
			rights += int(path[i])
		b["at"] = float(rights) - float(mini(step, path.size())) * 0.5
		b["dir"] = 0.0 if step >= path.size() else (0.5 if int(path[step]) == 1 else -0.5)
		b["rights"] = rights

	func flash(slot: int, big := false) -> void:
		_flash[slot] = 0.9 if big else 0.6
		if big:
			_big[slot] = true
		set_process(true)
		queue_redraw()
		_fx.queue_redraw()

	func slot_center(slot: int) -> Vector2:
		return global_position + slot_rect(slot, _geo()).get_center()

	func _process(delta: float) -> void:
		var done: Array = []
		var over := STEP_S * float(PlinkoMath.ROWS + 1)
		for b in balls:
			var t0: float = b["t"]
			var t1 := t0 + delta
			b["t"] = t1
			var before := int(t0 / STEP_S)
			var now_step := int(t1 / STEP_S)
			if now_step != before:
				if before < PlinkoMath.ROWS and now_step <= PlinkoMath.ROWS:
					# The ball just struck the peg of row `before`: light it for a moment.
					_hits["%d:%d" % [before, int(b["rights"]) + 1]] = 0.25
					var ms := Time.get_ticks_msec()
					if ms - _tick_ms >= TICK_GAP_MS:   # one tick for all the balls at once
						_tick_ms = ms
						Kit.sound("ball_tick")
				_place(b)
			if t1 >= over:
				done.append(b)
		for b in done:
			balls.erase(b)
			landed.emit(int(b["slot"]), float(b["paid"]), float(b["bet"]), bool(b.get("gold", false)))
		for k in _flash.keys():
			_flash[k] = float(_flash[k]) - delta
			if float(_flash[k]) <= 0.0:
				_flash.erase(k)
				_big.erase(k)
		for k in _hits.keys():
			_hits[k] = float(_hits[k]) - delta
			if float(_hits[k]) <= 0.0:
				_hits.erase(k)
		if balls.is_empty() and _flash.is_empty() and _hits.is_empty():
			set_process(false)
		queue_redraw()
		_fx.queue_redraw()

	func inset() -> float:
		## From the edge to the back panel: the walnut and brass case on a
		## computer, the thin brass rim on a phone.
		if not Kit.desktop:
			return 5.0
		return clampf(minf(size.x, size.y) * 0.03, 14.0, 26.0)

	func _geo() -> Dictionary:
		## gap: horizontal spacing, gy: vertical. In landscape the board is short,
		## so it may be wider than tall (up to 1.8x), which keeps every bucket
		## label at a readable 13 px. A computer keeps clear of its case.
		var slots := PlinkoMath.ROWS + 1
		var side := 18.0 if not Kit.desktop else inset() + 18.0
		var vtop := 22.0 if not Kit.desktop else inset() + 26.0
		var vroom := 76.0 if not Kit.desktop else vtop + inset() + 20.0
		# 18 px each side: the outer pegs and buckets clear the cabinet frame.
		var gy := minf((size.x - side * 2.0) / float(slots), (size.y - vroom) / float(PlinkoMath.ROWS + 1))
		var gx := minf((size.x - side * 2.0) / float(slots), maxf(gy * 1.8, 24.0))   # never too narrow for "30×" (a split screen's low board)
		var top := vtop + maxf(0.0, (size.y - vroom - gy * float(PlinkoMath.ROWS + 1)) * 0.5)
		return {"gap": gx, "gy": gy, "top": top, "cx": size.x * 0.5}

	func _peg(row: int, k: int, g: Dictionary) -> Vector2:
		## Row `row` has row + 3 pegs, centred.
		var n := row + 3
		return Vector2(float(g["cx"]) + (float(k) - float(n - 1) * 0.5) * float(g["gap"]), float(g["top"]) + float(row) * float(g["gy"]))

	func peg_r(g: Dictionary) -> float:
		return clampf(minf(float(g["gap"]), float(g["gy"])) * 0.13, 2.5, 4.5 if not Kit.desktop else 6.5)

	func slot_rect(k: int, g: Dictionary) -> Rect2:
		var slots := PlinkoMath.ROWS + 1
		var gap := float(g["gap"])
		var sp := 1.0 if Kit.desktop else 2.0   # a phone: a clear gap between the narrow slots
		var x := float(g["cx"]) + (float(k) - float(slots - 1) * 0.5) * gap - gap * 0.5 + sp
		var sy := float(g["top"]) + float(PlinkoMath.ROWS) * float(g["gy"]) + 8.0
		var h := 36.0 if not Kit.desktop else clampf(float(g["gy"]) * 0.8, 40.0, 58.0)
		return Rect2(Vector2(x, sy), Vector2(gap - sp * 2.0, h))

	static func slot_cols(m: float) -> Array:
		## [lamp colour, label colour] by what the slot pays: the big edges
		## burn warm, the middling ones brass, the losing middle stays dark.
		if m >= 10.0:
			return [UI.BULB_ON, UI.INK]
		if m >= 2.0:
			return [UI.BRASS, UI.INK]
		if m >= 1.0:
			return [UI.FELT_LAMP, UI.TEXT]
		return [UI.RAISED.lerp(UI.SIDE, 0.4), UI.SUB]

	func _ball_pos(b: Dictionary, g: Dictionary) -> Vector2:
		var t := float(b["t"]) / STEP_S
		var step := int(t)
		var frac := t - float(step)
		var path: Array = b["path"]
		# Horizontal position after `step` bounces: count of rights so far.
		var rights := 0
		for i in mini(step, path.size()):
			rights += int(path[i])
		var x0 := float(g["cx"]) + (float(rights) - float(mini(step, path.size())) * 0.5) * float(g["gap"])
		var dir := 0.0
		if step < path.size():
			dir = 0.5 if int(path[step]) == 1 else -0.5
		var x := x0 + dir * float(g["gap"]) * frac
		var y := float(g["top"]) - float(g["gy"]) * 0.6 + float(g["gy"]) * (float(step) + frac)
		y -= sin(frac * PI) * float(g["gy"]) * 0.35   # a small hop off each peg
		# It drops into the slot's mouth and no further: the number stays clear.
		var mouth := float(g["top"]) + float(PlinkoMath.ROWS) * float(g["gy"]) + 8.0 - ball_r(g) * 0.6
		return Vector2(x, minf(y, mouth))

	func ball_r(g: Dictionary) -> float:
		return minf(float(g["gap"]), float(g["gy"])) * 0.24

	func ball_fade(b: Dictionary) -> float:
		## 1 while it falls; fades out over the last half step, in the slot's mouth.
		var t := float(b["t"]) / STEP_S
		return clampf((float(PlinkoMath.ROWS + 1) - t) * 2.0, 0.0, 1.0)

	func _draw() -> void:
		## Only what moves (the case, pegs and slots are Back's).
		if size.x < 40.0 or size.y < 40.0:
			return
		var g := _geo()
		var gap := float(g["gap"])
		var gy := float(g["gy"])
		var pr := peg_r(g)
		# Struck pegs flare gold for a moment.
		for key in _hits.keys():
			var rk: PackedStringArray = String(key).split(":")
			var p := _peg(int(rk[0]), int(rk[1]), g)
			var h := float(_hits[key]) / 0.25
			draw_circle(p, pr * (2.4 + h), Color(UI.BULB_ON, 0.2 * h))
			draw_circle(p, pr, UI.BRASS.lerp(UI.BRASS_GLINT, h))
		# Balls with a fading trail and a little squash as they strike each peg.
		var br_r := ball_r(g)
		var light := balls.size() > PlinkoPage.CROWD   # many balls: no trails or squash, one circle each
		if light:
			_draw_crowd(g, br_r)
			return
		for b in balls:
			var fade := ball_fade(b)
			if fade <= 0.0:
				continue
			for i in range(4, 0, -1):
				var tb: Dictionary = b.duplicate()
				tb["t"] = maxf(0.0, float(b["t"]) - float(i) * 0.03)
				draw_circle(_ball_pos(tb, g), br_r * (1.0 - float(i) * 0.15), Color(UI.IVORY, 0.12 * fade * float(5 - i) / 4.0))
			var bp := _ball_pos(b, g)
			var frac := fmod(float(b["t"]) / STEP_S, 1.0)
			var sq := maxf(0.0, 0.18 - frac) * 1.2   # squashed right after a strike, round again in a blink
			draw_set_transform(bp, 0.0, Vector2(1.0 + sq, 1.0 - sq))
			if bool(b.get("gold", false)):   # the jackpot ball: gold with a halo
				draw_circle(Vector2.ZERO, br_r * 2.2, Color(UI.GOLD, 0.25 * fade))
				draw_circle(Vector2.ZERO, br_r, Color(UI.GOLD, fade))
				draw_circle(Vector2(-br_r * 0.3, -br_r * 0.3), br_r * 0.35, Color(UI.TEXT, 0.9 * fade))
			elif fade >= 1.0:
				CasinoGame.draw_ball(self, Vector2.ZERO, br_r, UI.IVORY)
			else:
				draw_circle(Vector2.ZERO, br_r, Color(UI.IVORY, fade))
			draw_set_transform(Vector2.ZERO, 0.0)

	var _crowd: MultiMesh   # many balls: one job for the graphics chip
	var _crowd_buf := PackedFloat32Array()

	func _draw_crowd(g: Dictionary, br_r: float) -> void:
		## Every ball as draw_circle(_ball_pos(b, g), br_r, ...) draws it, at once.
		if _crowd == null:
			var pts := PackedVector2Array()
			var idx := PackedInt32Array()
			for i in 64:
				var a := float(i) * (TAU / 64.0)
				pts.append(Vector2(cos(a), sin(a)))
				if i > 1:
					idx.append_array([0, i - 1, i])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = pts
			arr[Mesh.ARRAY_INDEX] = idx
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			_crowd = MultiMesh.new()
			_crowd.use_colors = true
			_crowd.mesh = mesh
		if _crowd.instance_count < balls.size():
			_crowd.instance_count = maxi(balls.size(), PlinkoPage.MAX_BALLS)
		var n := _draw_crowd_fill(g, br_r)
		if _crowd_buf.size() != _crowd.instance_count * 12:
			_crowd_buf.resize(_crowd.instance_count * 12)
		_crowd.buffer = _crowd_buf
		_crowd.visible_instance_count = n
		draw_multimesh(_crowd, null)

	func _draw_crowd_fill(g: Dictionary, br_r: float) -> int:
		## _ball_pos for every ball, the shared parts taken out of the loop
		## (speed_same_test compares them). Returns how many still show.
		if _crowd_buf.size() < balls.size() * 12:
			_crowd_buf.resize(maxi(balls.size(), PlinkoPage.MAX_BALLS) * 12)   # two rows of a transform, then a colour
		var cx := float(g["cx"])
		var gap := float(g["gap"])
		var gy := float(g["gy"])
		var top := float(g["top"]) - gy * 0.6
		var mouth := float(g["top"]) + float(PlinkoMath.ROWS) * gy + 8.0 - ball_r(g) * 0.6
		var last := float(PlinkoMath.ROWS + 1)
		var k := 0
		for b in balls:
			var t: float = float(b["t"]) / STEP_S
			var fade := (last - t) * 2.0
			if fade <= 0.0:
				continue
			var frac := t - floorf(t)
			var c: Color = UI.GOLD if b["gold"] else UI.IVORY
			_crowd_buf[k] = br_r
			_crowd_buf[k + 3] = cx + float(b["at"]) * gap + float(b["dir"]) * gap * frac
			_crowd_buf[k + 5] = br_r
			_crowd_buf[k + 7] = minf(top + gy * t - sin(frac * PI) * gy * 0.35, mouth)
			_crowd_buf[k + 8] = c.r
			_crowd_buf[k + 9] = c.g
			_crowd_buf[k + 10] = c.b
			_crowd_buf[k + 11] = minf(fade, 1.0)
			k += 12
		return k / 12

	func draw_flashes(ci: CanvasItem) -> void:
		## The lit slots (drawn by Fx, clipped to the back panel).
		var g := _geo()
		var gap := float(g["gap"])
		# Lit slots: the lamp flares, the label brightens, a ring rises.
		var f: Font = UI.SEMI
		for k in _flash.keys():
			var fl := float(_flash[k])
			var big := _big.has(k)
			var pulse := clampf(fl / 0.6, 0.0, 1.0)
			var m := PlinkoMath.mult(risk, int(k))
			var cols := slot_cols(m)
			var br := slot_rect(int(k), g)
			var lamp: Color = cols[0]
			ci.draw_colored_polygon(UI.rounded_rect_poly(br.grow(6.0 + 4.0 * pulse), 12.0), Color(lamp.lerp(UI.BULB_ON, 0.5), 0.3 * pulse))
			ci.draw_colored_polygon(UI.rounded_rect_poly(br, 6.0), Color(lamp.lerp(UI.BRASS_GLINT, 0.55), 0.75 * pulse))
			ci.draw_string(f, Vector2(br.get_center().x - gap * 0.5, br.position.y + br.size.y * 0.5 + _lfs(gap) * 0.36), PlinkoPage.slot_num(m, gap), HORIZONTAL_ALIGNMENT_CENTER, gap, _lfs(gap), UI.INK)
			var life := 1.0 - fl / (0.9 if big else 0.6)
			var rad := (gap * 0.55) + life * gap * (1.0 if big else 0.5)
			ci.draw_arc(br.get_center(), rad, 0.0, TAU, 40, Color(UI.BULB_ON if m >= 1.0 else UI.SUB, 0.45 * (1.0 - life)), 1.5, true)


	static func _lfs(gap: float) -> int:
		## The slot labels: never under 13; bigger on a computer's wide slots.
		if Kit.desktop and gap >= 56.0:
			return 20
		return 15 if gap >= 24.0 else 13


class Back extends Control:
	## The still part of the cabinet, drawn once (and on a resize or a new
	## risk): the case, the deep back panel under a lamp, brass pegs and the
	## pay slots with their lamps off.
	var board: Board

	func _init(b: Board) -> void:
		board = b
		resized.connect(queue_redraw)

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0:
			return   # not laid out yet (a first frame)
		var r := Rect2(Vector2.ZERO, size)
		var k := board.inset()
		var rad := 18.0 if Kit.desktop else 16.0
		if Kit.desktop:
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 6), r.size), rad), Color(UI.INK, 0.6))
			draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.WALNUT_DARK)
			CasinoDecor.wood_rail(self, r, rad, k * 0.55)
			CasinoDecor.brass_rect(self, r.grow(-k * 0.55), maxf(6.0, rad - k * 0.55), maxf(3.0, k * 0.22))
		else:
			draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.SIDE)
			CasinoDecor.brass_rect(self, r, rad, 3.0)
		var face := r.grow(-k)
		var fr := maxf(4.0, rad - k * 0.7)
		var poly := UI.rounded_rect_poly(face, fr)
		draw_colored_polygon(poly, UI.FELT_EDGE.darkened(0.35))
		var uv := PackedVector2Array()
		for p in poly:
			uv.append((p - face.position) / face.size)
		draw_colored_polygon(poly, Color(UI.FELT_MID, 0.8), uv, CasinoDecor.radial_texture(0.8))
		# A lamp above the pegs: a warm pool high on the panel.
		CasinoDecor.light_pool(self, Vector2(face.get_center().x, face.position.y + face.size.y * 0.28), face.size.x * 0.42, 0.07)
		var g := board._geo()
		var gap := float(g["gap"])
		var gy := float(g["gy"])
		var pr := board.peg_r(g)
		# A soft wash of light behind the peg triangle.
		var apex := board._peg(0, 1, g) + Vector2(0, -gy * 0.8)
		var base_y := float(g["top"]) + float(PlinkoMath.ROWS - 1) * gy + gy * 0.6
		var half := minf((float(PlinkoMath.ROWS + 2) * 0.5 + 0.6) * gap, face.size.x * 0.5 - 6.0)   # stays inside the frame
		draw_polygon(PackedVector2Array([apex + Vector2(-gap, 0), apex + Vector2(gap, 0),
			Vector2(float(g["cx"]) + half, base_y), Vector2(float(g["cx"]) - half, base_y)]),
			PackedColorArray([Color(UI.FELT_LAMP, 0.45), Color(UI.FELT_LAMP, 0.45), Color(UI.FELT_LAMP, 0.12), Color(UI.FELT_LAMP, 0.12)]))
		# Brass pegs: a shadow on the panel, a dark rim, the lit body, a glint.
		for row in PlinkoMath.ROWS:
			for j in row + 3:
				var p := board._peg(row, j, g)
				draw_circle(p + Vector2(pr * 0.4, pr * 0.7), pr * 1.15, Color(UI.INK, 0.55))
				draw_circle(p, pr, UI.BRASS_LO)
				draw_circle(p + Vector2(-pr * 0.15, -pr * 0.15), pr * 0.78, UI.BRASS)
				draw_circle(p + Vector2(-pr * 0.38, -pr * 0.38), pr * 0.32, UI.BRASS_GLINT)
		# The pay slots: a brass sill, then each slot a lamp behind its number.
		var slots := PlinkoMath.ROWS + 1
		var first := board.slot_rect(0, g)
		var last := board.slot_rect(slots - 1, g)
		var sill := Rect2(first.position - Vector2(6, 6), Vector2(last.end.x - first.position.x + 12.0, first.size.y + 12.0))
		draw_colored_polygon(UI.rounded_rect_poly(sill, 10.0), UI.WALNUT_DARK.darkened(0.3))
		CasinoDecor.brass_rect(self, sill, 10.0, 2.0)
		var f: Font = UI.SEMI
		for j in slots:
			var br := board.slot_rect(j, g)
			var m := PlinkoMath.mult(board.risk, j)
			var cols := Board.slot_cols(m)
			var lamp: Color = cols[0]
			var sp := UI.rounded_rect_poly(br, 6.0)
			draw_colored_polygon(sp, lamp.darkened(0.35))
			var suv := PackedVector2Array()
			for p in sp:
				suv.append((p - br.position) / br.size)
			draw_colored_polygon(sp, Color(lamp, 0.9), suv, CasinoDecor.radial_texture(0.7))
			draw_line(br.position + Vector2(4, 1.5), Vector2(br.end.x - 4, br.position.y + 1.5), Color(UI.BRASS_GLINT, 0.35 if m >= 2.0 else 0.12), 1.0, true)   # lit top lip
			if m >= 10.0:
				draw_colored_polygon(UI.rounded_rect_poly(br.grow(3.0), 9.0), Color(UI.BULB_ON, 0.12))   # the big edges glow even at rest
			var lfs := Board._lfs(gap)
			draw_string(f, Vector2(br.get_center().x - gap * 0.5, br.position.y + br.size.y * 0.5 + lfs * 0.36), PlinkoPage.slot_num(m, gap), HORIZONTAL_ALIGNMENT_CENTER, gap, lfs, cols[1])


class Fx extends Control:
	## The lit slots and their rising rings, clipped to the back panel so a
	## ripple never spills over the case.
	var board: Board

	func _init(b: Board) -> void:
		board = b
		clip_contents = true

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0 or board._flash.is_empty():
			return
		draw_set_transform(-position)   # the board's coordinates
		board.draw_flashes(self)
		draw_set_transform(Vector2.ZERO)


class Glass extends Control:
	## The glass front, over the balls: two soft diagonal sheens and a lit
	## top edge. Drawn once.

	func _init() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		if size.x < 60.0 or size.y < 60.0:
			return
		var b := get_parent() as Board
		var k := b.inset() if b != null else 5.0
		var face := Rect2(Vector2.ZERO, size).grow(-k - 2.0)
		var hi := Color(UI.TEXT, 0.045)
		var lo := Color(UI.TEXT, 0.0)
		var w := face.size.x
		for band in [[0.05, 0.3], [0.36, 0.44]]:
			var x0 := face.position.x + w * float(band[0])
			var x1 := face.position.x + w * float(band[1])
			var drop := face.size.y * 0.55
			draw_polygon(PackedVector2Array([Vector2(x0, face.position.y), Vector2(x1, face.position.y),
				Vector2(maxf(face.position.x, x1 - drop), face.position.y + drop), Vector2(maxf(face.position.x, x0 - drop), face.position.y + drop)]),
				PackedColorArray([hi, hi, lo, lo]))
