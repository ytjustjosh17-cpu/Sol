class_name TowerPage
extends CasinoGame
## Tower: bet once, then climb. Each row has a bad box (or two on Hard); pick
## a safe one to go up a row, cash out between rows, or lose the stake on a
## bad one. The whole tower is laid out when you bet (TowerMath) and kept in
## Game.ui["tower_round"] with the stake and your picks, so leaving the page
## or closing the app never re-rolls it: the round waits for you to come back.
## Money: stake when you start, pay when you cash out (or reach the top).

const DESK_MAX := Vector2(1240, 1100)   # a computer: the tower cabinet fills the stage

var _tm := TowerMath.new()
var _board: Board
var _bet: BetBar
var _go: Button
var _seg: Segmented
var _mode := "easy"
const HINT_LEAST_H := 620.0   # a phone shorter than this has no hint line
var _hint: Label   # above the tower: what to do, or the row you're on and the next prize


func _init() -> void:
	super("Tower", true)


func play_button() -> Button:
	return _go


func build_game() -> void:
	add_results_strip("tower")
	_hint = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	_hint.clip_text = true
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	area.add_child(_hint)
	_board = Board.new()
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not Kit.desktop:
		_board.custom_minimum_size.y = 264.0   # eight floors never smear on a short phone at Extra text: the page scrolls instead
	_board.picked.connect(_on_pick)
	area.add_child(_board)
	if Kit.desktop:
		results.visible = false   # a computer's rail keeps to money and buttons
	_bet = BetBar.new()
	_bet.key = game_id()
	_bet.pay_x = full_pay_x()
	dock.add_child(_bet)
	_seg = Segmented.new(["Easy", "Medium", "Hard"])
	_seg.index = clampi(int(Game.ui.get("tower_mode", 0)), 0, 2)
	_seg.select(_seg.index)
	_seg.changed.connect(func(i: int):
		if _live():
			_seg.select(TowerMath.ORDER.find(_mode))
			Kit.toast("Finish this climb first")
			return
		Game.ui["tower_mode"] = i
		_mode = TowerMath.ORDER[i]
		_board.show_empty(_mode)
		refresh())
	dock.add_child(_seg)
	_mode = TowerMath.ORDER[_seg.index]
	_go = primary("Start", _on_go)
	dock.add_child(_go)
	# A climb left open (page closed or app restarted) carries on where it was.
	if _live():
		var r: Dictionary = Game.ui["tower_round"]
		_mode = String(r["mode"])
		_bet.value = float(r.get("stake", 0.0))   # r13: the bar shows this climb's bet, not a default for the chips left
		_seg.select(TowerMath.ORDER.find(_mode))
		_board.show_round(r, false)
	else:
		_board.show_empty(_mode)


func desk_board_max() -> Vector2:
	return DESK_MAX


func go_word() -> String:
	return "start, cash out"


func is_busy() -> bool:
	## The rail waits while the tower reveals itself at the end of a climb.
	return _board != null and _board.revealing()


func desk_keys_text() -> String:
	var t: String = super()
	var keys := "1-%d box" % _board.boxes_n() if _board != null else "1-3 box"
	if t.contains("Up/Down bet"):
		return t.replace("Up/Down bet", keys + "  ·  Up/Down bet")
	return t + "  ·  " + keys


func desk_key(code: Key) -> bool:
	## A computer: 1, 2, 3 pick a box on the row you're on (left to right).
	var k := -1
	if code >= KEY_1 and code <= KEY_9:
		k = int(code - KEY_1)
	elif code >= KEY_KP_1 and code <= KEY_KP_9:
		k = int(code - KEY_KP_1)
	if k >= 0 and _board != null and k < _board.boxes_n():
		if not _live():
			Motion.shake(_go)
			Kit.toast("Start first, then pick a box")
			return true
		_on_pick(k)
		return true
	return super(code)

func game_id() -> String:
	return "tower"


func details_text(_extra := "") -> String:
	return super("The tower is set when you bet. A climb you leave waits for you.")


func info_content() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(how_to(["Pick a safe box to climb. The prize grows.", "Each row hides a bad box (two on Hard).", "Cash out any time. A bad box loses the bet."]))
	if Kit.desktop:
		box.add_child(_mode_table())
		return box
	for m in TowerMath.ORDER:
		var d := TowerMath.mode(m)
		box.add_child(pay_line(String(d["name"]), "%d rows · %d of %d boxes safe · top %s×" % [int(d["rows"]), int(d["boxes"]) - int(d["bad"]), int(d["boxes"]), _num(paid_x(m, int(d["rows"])))], m == _mode))
	return box


var _mode_cells := {}   # a computer: mode -> its row's labels in the rules table (the chosen one lit)


func _mode_table() -> GridContainer:
	## A computer: the three modes as a small table (rows, safe boxes, top
	## prize) instead of one long line each.
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 4)
	for t in ["Mode", "Rows", "Safe boxes", "Top prize"]:
		var h := UI.label(t, Kit.fs_caption(), UI.SUB)
		if t != "Mode":
			h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(h)
	for m in TowerMath.ORDER:
		var d := TowerMath.mode(m)
		var cells: Array = []
		for t in [String(d["name"]), "%d" % int(d["rows"]), "%d of %d" % [int(d["boxes"]) - int(d["bad"]), int(d["boxes"])], _num(paid_x(m, int(d["rows"]))) + "×"]:
			var l := UI.label(t, Kit.fs_secondary(), UI.TEXT, cells.size() == 0)
			if cells.size() == 0:
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			else:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			g.add_child(l)
			cells.append(l)
		# The rail's table and the Rules sheet's both stay lit (a sheet's labels go when it closes).
		_mode_cells[m] = (_mode_cells.get(m, []) as Array).filter(func(x): return is_instance_valid(x)) + cells
	_light_mode()
	return g


func _light_mode() -> void:
	## The chosen mode's row in gold (the rest in TEXT and SUB).
	for m in _mode_cells.keys():
		var on := String(m) == _mode
		var k := 0
		for l in _mode_cells[m]:
			if is_instance_valid(l):
				(l as Label).add_theme_color_override("font_color", UI.GOLD if on else (UI.TEXT if k % 4 == 0 else UI.SUB))
			k += 1


static func _num(x: float) -> String:
	return ("%.2f" % x) if x < 10.0 else ("%.1f" % x if x < 100.0 else "%d" % int(x))


static func paid_x(m: String, step: int) -> float:
	## What cashing out after `step` rows really pays per £1: the multiplier
	## after the jackpot's share, as Game.casino_pay pays it.
	return Game.casino_net(TowerMath.mult(m, step))


func _live() -> bool:
	return Game.ui.has("tower_round") and typeof(Game.ui["tower_round"]) == TYPE_DICTIONARY and not bool(Game.ui["tower_round"].get("over", false))


func _round() -> Dictionary:
	return Game.ui["tower_round"] if _live() else {}


func refresh() -> void:
	if _go == null:
		return
	var live := _live()
	_bet.locked = live
	_bet.refresh()
	_seg.modulate.a = 0.4 if live else 1.0
	if not _mode_cells.is_empty():
		_light_mode()
	status.set_chips(Game.chips())
	var stake := float(_round().get("stake", _bet.value)) if live else _bet.value
	_board.stake = stake
	_board.queue_redraw()
	if not live:
		_hint.text = "Start, then pick a bottom box"
		_hint.add_theme_color_override("font_color", UI.SUB)
		_go.text = "Start · " + Game.money_short(_bet.value)
		set_go(_go, true)
		return
	var step := int(_round()["step"])
	var rows := int(TowerMath.mode(_mode)["rows"])
	var nxt := TowerMath.mult(_mode, mini(step + 1, rows))
	_hint.text = "Row %d/%d · next %s× · %s" % [step + 1, rows, _num(paid_x(_mode, mini(step + 1, rows))), Game.money_short(Game.casino_net(stake * nxt, stake))]
	_hint.add_theme_color_override("font_color", UI.TEXT)
	if step <= 0:
		_go.text = "Pick a box"
		set_go(_go, false)
	else:
		_go.text = "Cash out · " + Game.money_short(Game.casino_net(stake * TowerMath.mult(_mode, step), stake))
		set_go(_go, true, true)
		if not Kit.desktop:
			UI.paint(_go, UI.TEXT, UI.INK, rad(28), UI.RED)   # a phone: pale like every main button, a red edge


func _on_go() -> void:
	if _live():
		if int(_round()["step"]) <= 0:
			Kit.toast("Pick a box first")
			Motion.shake(_go)
			return
		_cash_out()
		return
	_bet.refresh()
	var bet := _bet.value
	if bet > Game.chips() + 0.001:
		Kit.toast("Not enough chips")
		Motion.shake(_go)
		offer_chips()
		return
	var layout := _tm.roll_layout(_mode)
	var r := {"mode": _mode, "stake": bet, "layout": layout, "step": 0, "picks": [], "over": false}
	Game.ui["tower_round"] = r   # saved with the stake, so it can't re-roll
	if not Game.casino_stake(bet):
		Game.ui.erase("tower_round")
		Kit.toast("That bet isn't allowed")
		Motion.shake(_go)
		return
	Kit.sound("tap")
	hold_taps()   # a double tap on Start doesn't also say "pick a box"
	status.clear_win()
	_board.show_round(r, false)
	refresh()


func _on_pick(box: int) -> void:
	if not _live() or box < 0:
		if taps_held():
			return   # a second tap on the board right after a bust or the top row
		if _go != null:
			Motion.shake(_go)
			Kit.toast("Bet first, then pick a box")
		return
	var r: Dictionary = Game.ui["tower_round"]
	var row := int(r["step"])
	var picks: Array = r["picks"]
	picks.append(box)
	Game._guard_strict()   # r14: no older copy brings this climb back to pick again
	r["picks"] = picks
	if TowerMath.is_safe(r["layout"], row, box):
		r["step"] = row + 1
		Kit.haptic("selection")
		Kit.sound("card_flip")
		Kit.sound("coin")   # a gem
		_board.pop(row, box)
		if int(r["step"]) >= int(TowerMath.mode(_mode)["rows"]):
			_cash_out()   # the top: cash out for you
			return
		Game.save_game()
		_board.show_round(r, false)
	else:
		r["over"] = true
		hold_taps()
		Game.save_game()
		Kit.sound("card_flip")
		Kit.sound("reel_stop")   # a dull thud: the bad box
		_board.pop(row, box)
		_board.show_round(r, true)
		win_fx(0.0, float(r["stake"]))
		record_result(float(r["stake"]), 0.0)
		Game.ui.erase("tower_round")
		Game.save_game()
		Game.flush_changes()
	refresh()


func _cash_out() -> void:
	var r: Dictionary = Game.ui["tower_round"]
	var stake := float(r["stake"])
	var got := Game.casino_pay(stake * TowerMath.mult(String(r["mode"]), int(r["step"])), true, stake)
	r["over"] = true
	Game._guard_strict()   # nor to cash it out twice
	hold_taps()   # Cash out becomes Start under the finger: no new climb on a double tap
	Game.ui.erase("tower_round")
	Game.save_game()
	_board.show_round(r, true)
	Kit.sound("chip_pay")
	if is_real_win(got, stake) and got < stake * CONFETTI_X and Game.jackpot_pending() <= 0.0:
		Kit.sound("win_small")   # a big win gets win_fx's fanfare instead
	win_fx(got, stake)
	record_result(stake, got)
	Game.flush_changes()
	refresh()


func finish_for_test() -> void:
	## Tests: one safe pick (from the known layout) and cash out.
	if _live():
		var r: Dictionary = Game.ui["tower_round"]
		var bad: Array = r["layout"][int(r["step"])]
		for b in int(TowerMath.mode(String(r["mode"]))["boxes"]):
			if not bad.has(b):
				_on_pick(b)
				break
		if _live():
			_on_go()
	await get_tree().create_timer(0.2).timeout


func layout_compact(on: bool) -> void:
	## A short phone: a shorter tower (it fills what is left of the page).
	if _board != null and not Kit.desktop:
		_board.custom_minimum_size.y = 150.0 if on else 264.0


func _fit_side() -> void:
	## The very shortest screens drop the line above the tower: its own column
	## says the next pay, and the button says what to do.
	super()
	if _hint == null or Kit.desktop:
		return
	_hint.visible = not (side_short or (compact and Kit.screen().y < HINT_LEAST_H))
	if compact:
		_board.custom_minimum_size.y = 150.0 if _hint.visible else 138.0
	if not beside:
		results.visible = not compact


func layout_changed_game(land: bool) -> void:
	## Sideways the last results and the hint move to the side column, under
	## the chips, so the tower gets the whole height.
	if _board == null:
		return
	if land:
		for n in [results, _hint]:
			_move(n, side)
		side.move_child(results, status.get_index() + 1)
		if Kit.desktop:   # what to do next, right above the button that does it
			_move(_hint, dock)
			dock.move_child(_hint, _go.get_index() if _hint.get_index() > _go.get_index() else _go.get_index() - 1)
		else:
			side.move_child(_hint, status.get_index() + 2)
	else:
		for n in [results, _hint]:
			_move(n, area)
		area.move_child(results, 0)
		area.move_child(_hint, 1)
	_board.queue_redraw()


class Board extends Control:
	## The tower: rows from the bottom up, the row you're on lit, picked boxes
	## shown, and the prize ladder down the right side with your step in gold.
	## The row that takes taps is at least 56 px high; the others share the rest.
	## A computer: a lit cabinet, the shaft centred with near-square bevelled
	## tiles in brass, a hover wash on the row to pick. When a climb ends the
	## bad boxes turn over row by row (revealing() is true meanwhile).
	signal picked(box: int)
	const LADDER_W := 96.0
	const GAP := 8.0
	const ACTIVE_H := 56.0
	const TILE_ASPECT := 1.7   # a computer: a tile is at most this much wider than tall
	const REVEAL_ROW_S := 0.07
	const DOUBLE_PX := 16.0   # a second tap this near the last one, this soon, is the same finger
	var _last_at := Vector2.INF
	var _last_ms := 0
	var mode := "easy"
	var rnd := {}          # the round being shown (layout, picks, step)
	var reveal := false    # show every bad box (the round is over)
	var stake := 0.0
	var _down := Vector2.INF
	var _hover := -1       # a computer: the box under the mouse on the row to pick
	var _rev := 1.0:       # how far the end-of-climb reveal has got (rows, bottom up)
		set(v):
			var was := int(floor(_rev * float(_rows())))
			_rev = v
			var now := int(floor(_rev * float(_rows())))
			if now > was and now <= _rows() and _row_has_hidden_bad(now - 1):
				Kit.sound("card_flip")
			queue_redraw()
	var _rev_tw: Tween
	var _pop := {}         # {row, box, t}: the box you just turned, popping

	func _init() -> void:
		mouse_exited.connect(func():
			if _hover != -1:
				_hover = -1
				queue_redraw())

	func boxes_n() -> int:
		return _boxes()

	func revealing() -> bool:
		return _rev < 1.0

	func show_empty(m: String) -> void:
		mode = m
		rnd = {}
		reveal = false
		_end_reveal()
		queue_redraw()

	func show_round(r: Dictionary, show_all: bool) -> void:
		var start := show_all and not reveal
		mode = String(r["mode"])
		rnd = r
		reveal = show_all
		_end_reveal()
		if start and is_inside_tree() and not Motion.reduced():
			_rev = 0.0
			_rev_tw = create_tween()
			_rev_tw.tween_property(self, "_rev", 1.0, Motion.d(REVEAL_ROW_S * float(_rows()) + 0.15))
		queue_redraw()

	func _end_reveal() -> void:
		if _rev_tw != null and _rev_tw.is_valid():
			_rev_tw.kill()
		_rev_tw = null
		if _rev < 1.0:
			_rev = 1.0

	func pop(row: int, box: int) -> void:
		## The box you just turned pops a little (none with Reduce Motion).
		if Motion.reduced() or not is_inside_tree():
			return
		_pop = {"row": row, "box": box, "t": 1.0}
		var tw := create_tween()
		tw.tween_method(func(v: float):
			if not _pop.is_empty():
				_pop["t"] = v
			queue_redraw(), 1.0, 0.0, Motion.d(0.35)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	func _row_has_hidden_bad(row: int) -> bool:
		var layout: Array = rnd.get("layout", [])
		return row >= 0 and row < layout.size() and not (layout[row] as Array).is_empty()

	func _row_shown(row: int) -> bool:
		## During the end reveal: has this row turned over yet?
		return _rev >= 1.0 or float(row + 1) <= _rev * float(_rows()) + 0.001

	func _rows() -> int:
		return int(TowerMath.mode(mode)["rows"])

	func _boxes() -> int:
		return int(TowerMath.mode(mode)["boxes"])

	func inset() -> float:
		## A computer: the walnut and brass case round the tower. A phone: none.
		if not Kit.desktop:
			return 0.0
		return clampf(minf(size.x, size.y) * 0.03, 14.0, 26.0)

	func _inner() -> Rect2:
		## Where the floors and the ladder sit (inside the case).
		var k := inset()
		return Rect2(Vector2.ZERO, size).grow(-k - (6.0 if k > 0.0 else 0.0))

	func _ladder_w() -> float:
		return LADDER_W if not Kit.desktop else clampf(_inner().size.x * 0.13, LADDER_W, 150.0)

	func _grid() -> Rect2:
		var inn := _inner()
		var gw := maxf(60.0, inn.size.x - _ladder_w() - GAP)
		if not Kit.desktop:
			return Rect2(inn.position, Vector2(gw, inn.size.y))
		# A computer: tiles no wider than TILE_ASPECT x their row, and the
		# shaft and its ladder centred in the cabinet.
		var row_h := inn.size.y / float(_rows())
		gw = minf(gw, row_h * TILE_ASPECT * float(_boxes()))
		var total := gw + GAP + _ladder_w()
		return Rect2(Vector2(inn.position.x + (inn.size.x - total) * 0.5, inn.position.y), Vector2(gw, inn.size.y))

	func _ladder_x() -> float:
		if not Kit.desktop:
			return _inner().end.x - _ladder_w()
		return _grid().end.x + GAP

	func _active() -> int:
		## The row that takes the next tap: the one you're on, or the bottom
		## row before a bet. None once the round is over.
		if reveal:
			return -1
		return int(rnd.get("step", 0)) if not rnd.is_empty() else 0

	const FIG_LEAST_H := 16.0   # a row's least height for its figure

	func _row_span(row: int) -> Vector2:
		## Row 0 is at the bottom. Returns (top y, height).
		var inn := _inner()
		var hh := inn.size.y
		var n := _rows()
		var even := hh / float(n)
		var a := _active()
		if a < 0 or a >= n or even >= ACTIVE_H:
			return Vector2(inn.end.y - even * float(row + 1), even)
		var ha := minf(ACTIVE_H, hh)
		var ho := (hh - ha) / float(n - 1)
		var below := 0.0   # height of the rows under this one
		for k in row:
			below += ha if k == a else ho
		var h := ha if row == a else ho
		return Vector2(inn.end.y - below - h, h)

	func _cell(row: int, box: int) -> Rect2:
		var g := _grid()
		var sp := _row_span(row)
		var bw := g.size.x / float(_boxes())
		var m := 5.0 if not Kit.desktop else 8.0
		return Rect2(Vector2(g.position.x + bw * float(box) + m, sp.x + 4.0 + (2.0 if Kit.desktop else 0.0)), Vector2(bw - m * 2.0, sp.y - 8.0 - (4.0 if Kit.desktop else 0.0)))

	func _box_at(p: Vector2) -> int:
		## The box on the row to pick under p (the whole slot, gaps included), or -1.
		if rnd.is_empty() or reveal:
			return -1
		var row := int(rnd["step"])
		var g := _grid()
		var sp := _row_span(row)
		var bw := g.size.x / float(_boxes())
		for b in _boxes():
			if Rect2(Vector2(g.position.x + bw * float(b), sp.x), Vector2(bw, sp.y)).has_point(p):
				return b
		return -1

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion and Kit.desktop:
			var hb := _box_at(e.position)
			if hb != _hover:
				_hover = hb
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hb >= 0 else Control.CURSOR_ARROW
				queue_redraw()
			return
		if not (e is InputEventMouseButton) or e.button_index != MOUSE_BUTTON_LEFT:
			return
		if e.pressed:
			_down = e.position
			return
		if _down == Vector2.INF or e.position.distance_to(_down) > 14.0:
			_down = Vector2.INF
			return   # a drag, not a tap
		_down = Vector2.INF
		if rnd.is_empty() or reveal:
			picked.emit(-1)   # no climb going: the page says "bet first"
			return
		var b := _box_at(e.position)
		if b >= 0:
			# The whole slot takes the tap, gaps included (56 px high).
			accept_event()
			# On a short board the rows move up after a pick, so the next row
			# can land under the same finger: a double tap climbs one row only.
			var ms := Time.get_ticks_msec()
			if ms - _last_ms < CasinoGame.TAP_HOLD_MS and e.position.distance_to(_last_at) < DOUBLE_PX:
				return
			_last_at = e.position
			_last_ms = ms
			picked.emit(b)

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0:
			return   # not laid out yet (a first frame)
		var f: Font = UI.SEMI
		var desk := Kit.desktop
		var step := int(rnd.get("step", 0))
		var picks: Array = rnd.get("picks", [])
		var layout: Array = rnd.get("layout", [])
		var live := not rnd.is_empty() and not reveal
		var g := _grid()
		var lw := _ladder_w()
		var inn := _inner()
		var lx := _ladder_x()
		if desk:
			_case(g, lx + lw)
		# The tower itself: a recessed panel the boxes sit in.
		draw_colored_polygon(UI.rounded_rect_poly(g, 14.0 if not desk else 8.0), UI.SIDE if not desk else UI.VIGNETTE)
		draw_polyline(UI.rounded_rect_poly(g.grow(-0.5), 13.5 if not desk else 7.5), Color(UI.TEXT, 0.06), 1.0, true)
		if desk:
			# Lit from within: a teal glow up the shaft.
			CasinoDecor.light_pool(self, Vector2(g.get_center().x, g.end.y - g.size.y * 0.25), g.size.x * 0.55, 0.05)
		var sp0 := _row_span(step)
		if live:
			# The row you're on: a soft band across the tower and its prize;
			# on a computer a warm glow, the floor lit.
			if desk:
				draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(g.position.x, sp0.x), Vector2(lx + lw - g.position.x, sp0.y)), 8.0), Color(UI.BULB_ON, 0.08))
				CasinoDecor.light_pool(self, Vector2(g.get_center().x, sp0.x + sp0.y * 0.5), g.size.x * 0.55, 0.22)
			else:
				draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(0, sp0.x), Vector2(size.x, sp0.y)), 12.0), Color(UI.TEXT, 0.06))
		for row in _rows():
			if desk:
				# Each floor sits on a brass beam.
				var sp := _row_span(row)
				var beam_y := sp.x + sp.y - 1.0
				draw_line(Vector2(g.position.x + 4.0, beam_y + 1.5), Vector2(g.end.x - 4.0, beam_y + 1.5), Color(UI.INK, 0.6), 2.0)
				draw_line(Vector2(g.position.x + 4.0, beam_y), Vector2(g.end.x - 4.0, beam_y), UI.BRASS_LO.lerp(UI.BRASS, 0.5), 2.0)
			var shown := _row_shown(row)
			for b in _boxes():
				var c := _cell(row, b)
				var picked_here := row < picks.size() and int(picks[row]) == b
				var bad_here := row < layout.size() and (layout[row] as Array).has(b)
				var mark := ""
				if picked_here and not bad_here:
					mark = "safe"
				elif picked_here and bad_here:
					mark = "bad"
				elif reveal and bad_here and shown:
					mark = "mine"
				var popk := 0.0
				if not _pop.is_empty() and int(_pop["row"]) == row and int(_pop["box"]) == b:
					popk = float(_pop["t"])
				if popk > 0.0:
					c = c.grow(popk * 4.0)
				if desk:
					_desk_box(c, row, b, mark, live, step)
				else:
					_phone_box(c, row, mark, live, step)
				var mid := c.get_center()
				var r := minf(c.size.x, c.size.y) * 0.18
				if live and row == step:
					var qs := (17 if c.size.y >= 34.0 else 13) if not desk else int(clampf(c.size.y * 0.42, 17.0, 30.0))
					draw_string(f if not desk else UI.DISPLAY, Vector2(c.position.x, mid.y + qs * 0.36), "?", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, qs, UI.TEXT if not desk else UI.BRASS_HI)
				if mark == "safe":
					if desk:
						draw_circle(mid, r * 2.6, Color(UI.NEON_TEAL, 0.08 + 0.1 * popk))
						draw_circle(mid, r * 1.8, Color(UI.NEON_TEAL, 0.1 + 0.1 * popk))
					_gem(mid, r * (1.3 + 0.3 * popk))
				elif mark == "bad":
					# A cracked tile: a jagged split and a red X.
					draw_polyline(PackedVector2Array([c.position + Vector2(c.size.x * 0.3, 2), mid + Vector2(-r * 0.3, -r * 0.4),
						mid + Vector2(r * 0.2, r * 0.1), Vector2(c.position.x + c.size.x * 0.62, c.end.y - 2)]), Color(UI.INK, 0.6), 2.0, true)
					if desk:
						draw_circle(mid, r * 2.2, Color(UI.NEON, 0.12 + 0.15 * popk))
						draw_line(mid - Vector2(r, r), mid + Vector2(r, r), UI.NEON, 4.0, true)
						draw_line(mid + Vector2(-r, r), mid + Vector2(r, -r), UI.NEON, 4.0, true)
						draw_line(mid - Vector2(r, r), mid + Vector2(r, r), UI.NEON_CORE, 1.5, true)
						draw_line(mid + Vector2(-r, r), mid + Vector2(r, -r), UI.NEON_CORE, 1.5, true)
					else:
						draw_line(mid - Vector2(r, r), mid + Vector2(r, r), UI.TEXT, 3.0, true)
						draw_line(mid + Vector2(-r, r), mid + Vector2(r, -r), UI.TEXT, 3.0, true)
				elif mark == "mine":
					if desk:
						# A small red mark on the dark tile: the box that was bad.
						var d := r * 0.55
						draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -d), mid + Vector2(d, 0), mid + Vector2(0, d), mid + Vector2(-d, 0)]), Color(UI.NEON, 0.85))
						draw_circle(mid, d * 1.9, Color(UI.NEON, 0.08))
					else:
						draw_line(mid - Vector2(r, r), mid + Vector2(r, r), Color(UI.TEXT, 0.5), 2.0, true)
						draw_line(mid + Vector2(-r, r), mid + Vector2(r, -r), Color(UI.TEXT, 0.5), 2.0, true)
		# The ladder: each row's cash-out (as paid), your step in gold, the
		# next one bright, on its own recessed panel with rungs between the steps.
		var lp := Rect2(Vector2(lx - 2.0, inn.position.y), Vector2(lw + 2.0, inn.size.y))
		draw_colored_polygon(UI.rounded_rect_poly(lp, 12.0 if not desk else 8.0), UI.SIDE if not desk else UI.WALNUT_DARK.darkened(0.3))
		if desk:
			CasinoDecor.brass_rect(self, lp, 8.0, 2.0)
		else:
			draw_polyline(UI.rounded_rect_poly(lp.grow(-0.5), 11.5), Color(UI.TEXT, 0.06), 1.0, true)
		for row in range(1, _rows()):
			var ry := _row_span(row).x + _row_span(row).y
			draw_line(Vector2(lx + 10.0, ry), Vector2(lx + lw - 10.0, ry), Color(UI.TEXT, 0.06) if not desk else Color(UI.BRASS_LO, 0.6), 1.0)
		for row in _rows():
			var k := row + 1
			var sp := _row_span(row)
			var rh := sp.y
			var r2 := Rect2(Vector2(lx, sp.x + 3.0), Vector2(lw, rh - 6.0))
			var reached := not rnd.is_empty() and k <= step
			var next := live and k == step + 1
			if reached and k == step:
				draw_colored_polygon(UI.rounded_rect_poly(r2.grow(-4.0 if desk else -2.0), 9.0), Color(UI.GOLD, 0.18))
				draw_polyline(UI.rounded_rect_poly(r2.grow(-4.0 if desk else -2.0), 9.0), Color(UI.GOLD, 0.6), 1.2, true)
			# Rows too low for a line of text each: every other one is named, and
			# always the top, your step and the next.
			if rh < FIG_LEAST_H and k != step and not next and ((_rows() - k) % 2 == 1 or (reached and k == step - 1)):
				continue
			var t := TowerPage._num(TowerPage.paid_x(mode, k)) + "×"
			var tc: Color = UI.GOLD if reached else (UI.TEXT if next else UI.SUB)
			if desk:
				var lfs := int(clampf(rh * 0.36, 15.0, 28.0))
				var lc: Color = UI.BULB_ON if reached else (UI.IVORY if next else UI.SUB)
				if reached or next:
					draw_string_outline(UI.DISPLAY, Vector2(lx, r2.get_center().y + lfs * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, lw, lfs, 6, Color(UI.BULB_ON, 0.15 if reached else 0.07))
				draw_string(UI.DISPLAY, Vector2(lx, r2.get_center().y + lfs * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, lw, lfs, lc)
				continue
			var fs := 15 if rh >= 34.0 else 13   # never under 13
			draw_string(f, Vector2(lx, r2.get_center().y + fs * 0.35), t, HORIZONTAL_ALIGNMENT_CENTER, lw, fs, tc)

	func _case(g: Rect2, right: float) -> void:
		## A computer: the cabinet round the tower, walnut with a brass bezel
		## and a deep back; either side of the shaft a fluted brass pillar.
		var r := Rect2(Vector2.ZERO, size)
		var k := inset()
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 6), r.size), 18.0), Color(UI.INK, 0.6))
		draw_colored_polygon(UI.rounded_rect_poly(r, 18.0), UI.WALNUT_DARK)
		CasinoDecor.wood_rail(self, r, 18.0, k * 0.55)
		CasinoDecor.brass_rect(self, r.grow(-k * 0.55), maxf(6.0, 18.0 - k * 0.55), maxf(3.0, k * 0.22))
		var face := r.grow(-k)
		draw_colored_polygon(UI.rounded_rect_poly(face, 10.0), UI.FELT_EDGE.darkened(0.4))
		CasinoDecor.light_pool(self, Vector2(face.get_center().x, face.position.y + face.size.y * 0.2), face.size.x * 0.5, 0.05)
		for side in [Rect2(Vector2(face.position.x + 10.0, face.position.y + 10.0), Vector2(g.position.x - face.position.x - 24.0, face.size.y - 20.0)),
				Rect2(Vector2(right + 14.0, face.position.y + 10.0), Vector2(face.end.x - right - 24.0, face.size.y - 20.0))]:
			var p := side as Rect2
			if p.size.x < 36.0:
				continue
			# A pillar: dark wood, brass flutes, a lamp on top and a base.
			var pw := minf(p.size.x, 90.0)
			var pr := Rect2(Vector2(p.get_center().x - pw * 0.5, p.position.y), Vector2(pw, p.size.y))
			draw_colored_polygon(UI.rounded_rect_poly(pr, 6.0), UI.WALNUT.darkened(0.25))
			CasinoDecor.brass_rect(self, pr, 6.0, 1.5)
			var flutes := maxi(2, int(pw / 14.0))
			for i in flutes:
				var fx := pr.position.x + pw * (float(i) + 0.5) / float(flutes)
				draw_line(Vector2(fx, pr.position.y + 26.0), Vector2(fx, pr.end.y - 26.0), Color(UI.BRASS_LO, 0.55), 2.0)
				draw_line(Vector2(fx + 1.5, pr.position.y + 26.0), Vector2(fx + 1.5, pr.end.y - 26.0), Color(UI.INK, 0.35), 1.0)
			for cap in [Rect2(pr.position, Vector2(pw, 18.0)), Rect2(Vector2(pr.position.x, pr.end.y - 18.0), Vector2(pw, 18.0))]:
				draw_colored_polygon(UI.rounded_rect_poly(cap as Rect2, 4.0), UI.BRASS_LO)
				draw_line((cap as Rect2).position + Vector2(4, 2), Vector2((cap as Rect2).end.x - 4, (cap as Rect2).position.y + 2), Color(UI.BRASS_GLINT, 0.6), 1.0)
			var lamp := Vector2(pr.get_center().x, pr.position.y + 9.0)
			draw_circle(lamp, 26.0, Color(UI.BULB_ON, 0.08))
			draw_circle(lamp, 5.0, UI.BULB_ON)

	func _desk_box(c: Rect2, row: int, b: int, mark: String, live: bool, step: int) -> void:
		## A computer: a bevelled glass tile in a brass frame. Lit on the row
		## to pick (washed under the mouse), dark once turned bad, glowing safe.
		var ready := rnd.is_empty() and not reveal
		var on_row := (live and row == step) or (ready and row == 0)
		var face: Color = UI.PANEL.lerp(UI.SIDE, 0.5)
		if mark == "safe":
			face = UI.TRACK
		elif mark == "bad" or mark == "mine":
			face = UI.INK.lerp(UI.SIDE, 0.35)
		elif on_row:
			face = UI.RAISED
		elif live and row < step:
			face = UI.PANEL
		elif ready:
			face = UI.PANEL.lerp(UI.RAISED, 0.3)
		var rad := 9.0
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(c.position + Vector2(0, 4), c.size), rad), Color(UI.INK, 0.5))
		draw_colored_polygon(UI.rounded_rect_poly(c, rad), face.darkened(0.35))
		# The face: lighter at the top, a bevel all round.
		var inner := c.grow(-3.0)
		var hi := face.lightened(0.12)
		draw_polygon(UI.rounded_rect_poly(inner, rad - 2.0), _vgrad(UI.rounded_rect_poly(inner, rad - 2.0), inner, hi, face.darkened(0.1)))
		draw_line(inner.position + Vector2(rad, 1.5), Vector2(inner.end.x - rad, inner.position.y + 1.5), Color(UI.TEXT, 0.35 if on_row else 0.14), 1.2, true)
		if on_row and _hover == b and live:
			draw_colored_polygon(UI.rounded_rect_poly(inner, rad - 2.0), Color(UI.BULB_ON, 0.16))
		if on_row or mark == "safe":
			CasinoDecor.brass_rect(self, c, rad, 2.0 if on_row else 1.2)
		else:
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(c, rad)), UI.BRASS_LO.lerp(UI.SIDE, 0.35), 1.2, true)
		if mark == "":
			_emblem(inner.get_center(), minf(inner.size.x, inner.size.y) * 0.2, on_row)

	func _emblem(p: Vector2, r: float, lit: bool) -> void:
		## A closed box: a small sun stamped in brass on its glass (brighter on
		## the row to pick), so the tower reads as made, not as empty boxes.
		var col := Color(UI.BRASS_HI if lit else UI.BRASS_LO, 0.75 if lit else 0.45)
		draw_arc(p, r, 0.0, TAU, 28, col, 1.4, true)
		draw_circle(p, r * 0.42, Color(col, col.a * 0.8), true, -1.0, true)
		for i in 8:
			var a := TAU * float(i) / 8.0
			draw_line(p + Vector2(cos(a), sin(a)) * r * 1.3, p + Vector2(cos(a), sin(a)) * r * 1.65, col, 1.4, true)

	static func _vgrad(poly: PackedVector2Array, r: Rect2, top: Color, bottom: Color) -> PackedColorArray:
		var cols := PackedColorArray()
		for p in poly:
			cols.append(top.lerp(bottom, clampf((p.y - r.position.y) / maxf(1.0, r.size.y), 0.0, 1.0)))
		return cols

	func _phone_box(c: Rect2, row: int, mark: String, live: bool, step: int) -> void:
		## A phone: the glassy box as it always was.
		var col: Color = UI.PANEL
		if mark == "safe":
			col = UI.TRACK
		elif mark == "bad":
			col = Color(UI.RED, 0.85)
		elif mark == "mine":
			col = Color(UI.RED, 0.25)
		elif live and row == step:
			col = UI.RAISED
		elif live and row > step:
			col = UI.PANEL.lerp(UI.SIDE, 0.5)   # rows still to climb sit back
		_tile(c, col, live and row == step, live and row < step)

	func _tile(c: Rect2, col: Color, lit: bool, cleared := false) -> void:
		## A glassy box: shadow, a darker base, the face, and a lit top lip.
		## The row to pick has a bright edge; rows you've cleared a thin gold one.
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(c.position + Vector2(0, 3), c.size), 10.0), Color(UI.INK, 0.45))
		draw_colored_polygon(UI.rounded_rect_poly(c, 10.0), col.darkened(0.25))
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(c.position, c.size - Vector2(0, 3)), 10.0), col)
		draw_line(c.position + Vector2(8, 2), Vector2(c.end.x - 8, c.position.y + 2), Color(UI.TEXT, 0.16 if not lit else 0.4), 1.2, true)
		if lit:
			draw_polyline(UI.rounded_rect_poly(c, 10.0), Color(UI.TEXT, 0.85), 2.0, true)
		elif cleared:
			draw_polyline(UI.rounded_rect_poly(c, 10.0), Color(UI.GOLD, 0.55), 1.2, true)

	func _gem(p: Vector2, r: float) -> void:
		## A small cut gem: crown and pavilion facets with one bright face.
		if r < 1.0:   # popping in from nothing: too small to fill ("Invalid polygon data")
			return
		var top := p + Vector2(0, -r * 0.55)
		var l := p + Vector2(-r, -r * 0.1)
		var rr := p + Vector2(r, -r * 0.1)
		var bot := p + Vector2(0, r * 0.95)
		draw_circle(p + Vector2(0, r * 0.2), r * 1.4, Color(UI.GOLD, 0.15))
		draw_colored_polygon(PackedVector2Array([l, p + Vector2(-r * 0.55, -r * 0.55), p + Vector2(r * 0.55, -r * 0.55), rr]), UI.GOLD.lightened(0.15))
		draw_colored_polygon(PackedVector2Array([l, rr, bot]), UI.GOLD.darkened(0.1))
		draw_colored_polygon(PackedVector2Array([l, p + Vector2(0, -r * 0.1), bot]), UI.GOLD)
		draw_line(top + Vector2(-r * 0.3, 0), top + Vector2(r * 0.1, 0), Color(UI.TEXT, 0.8), 1.2, true)
