class_name RacePage
extends CasinoGame
## Races: six made-up cars with odds that change every race. Pick one, bet,
## and watch. The finishing order is drawn at the start (RaceMath) and a win
## is paid at once; the race then plays out to match. Leaving early changes
## nothing (the result was already settled).
## Cars are tonal and numbered; only your pick is red.

const DESK_MAX := Vector2(1500, 1100)   # a computer: the track and tote fill the stage

var _rm := RaceMath.new()
var _track: Track
var _tote: PanelContainer
var _list: GridContainer
var _rows: Array = []
var _result: Label
var _bet: BetBar
var _go: Button
var _pick := 0
var _racing := false
var _hidden_win := 0.0
var _stake := 0.0


func _init() -> void:
	super("Races", true)


func play_button() -> Button:
	return _go


func build_game() -> void:
	_track = Track.new()
	_track.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_track.finished.connect(_on_finished)
	area.add_child(_track)
	_result = UI.label("Pick a car", UI.FS_SECONDARY, UI.SUB, true)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	area.add_child(_result)
	# The odds board. A computer: a lit tote board in a brass frame.
	var pc: PanelContainer = Tote.new() if Kit.desktop else PanelContainer.new()
	if not Kit.desktop:
		pc.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16))
	_tote = pc
	area.add_child(pc)
	_list = GridContainer.new()
	_list.columns = 2
	_list.add_theme_constant_override("h_separation", 0)
	_list.add_theme_constant_override("v_separation", 0)
	pc.add_child(_list)
	for i in RaceMath.RUNNERS.size():
		var b := RunnerRow.new(i)
		b.pressed.connect(func():
			if _racing:
				Motion.shake(b)
				return
			Kit.haptic("selection")
			_pick = b.index
			refresh())   # the button's car and the cap note follow the pick at once
		_list.add_child(b)
		_rows.append(b)
	_bet = BetBar.new()
	_bet.key = game_id()
	_bet.pay_x = full_pay_x()
	if Kit.desktop:
		_bet.mx.tooltip_text = "The biggest bet whose win on your car is paid in full"
	dock.add_child(_bet)
	_go = primary("Race", _on_go)
	dock.add_child(_go)
	if not Kit.desktop:
		area.resized.connect(func(): Kit.layout_soon(_fit_short))
	_paint_rows()


func layout_compact(on: bool) -> void:
	## A short phone: lower rows (still a full tap), so the track can be seen.
	for b in _rows:
		b.custom_minimum_size.y = 48.0 if on else 56.0
	_fit_short()


const TRACK_MIN := 55.0   # lower than this the cars can't be told apart


func _fit_short() -> void:
	## The very shortest phones have no room for the track above the odds: it
	## takes their place while the race runs. Till then the odds fill the
	## room (a sliver of track sat there under a blank gap).
	if _tote == null or Kit.desktop:
		return
	var gap := float(area.get_theme_constant("separation"))
	var room := area.size.y - _result.get_combined_minimum_size().y - _tote.get_combined_minimum_size().y - gap * 2.0
	# (A page that scrolls keeps the track's own least height: _fit_board.)
	var hide_track := very_short() and not _racing and room < TRACK_MIN and _track.custom_minimum_size.y < 1.0
	_track.visible = not hide_track
	_tote.visible = not (_racing and very_short())
	var grow := Control.SIZE_EXPAND_FILL if hide_track else Control.SIZE_FILL
	_tote.size_flags_vertical = grow
	for b in _rows:
		(b as Control).size_flags_vertical = grow


func short_board() -> Control:
	return _track


func board_least() -> float:
	return 100.0   # six lanes


func layout_changed_game(land: bool) -> void:
	## Sideways the runners sit three across (two short rows), so the track
	## keeps most of the height; upright they are two across.
	if _list != null:
		_list.columns = 3 if land or _wide_list() else 2


func _wide_list() -> bool:
	## A short, wide split screen: three across too, a row less.
	return not Kit.desktop and _page_size().y < SHORT_H and _frame_w() >= 480.0


func full_pay_x() -> float:
	## The picked car's pay, not even money: a long shot reaches the round
	## cap on a far smaller bet, and the bet bar must say so.
	return shown_odds(float(_rm.odds[_pick]))


func desk_board_max() -> Vector2:
	return DESK_MAX


func go_word() -> String:
	return "race, skip"


func is_busy() -> bool:
	## The rail waits while the race runs (the result is drawn, not shown yet).
	return _racing


func desk_keys_text() -> String:
	var t: String = super()
	if t.contains("Up/Down bet"):
		return t.replace("Up/Down bet", "Left/Right car  ·  Up/Down bet")
	return t + "  ·  Left/Right car"


func desk_key(code: Key) -> bool:
	## A computer: Left and Right pick the car.
	if code == KEY_LEFT or code == KEY_RIGHT:
		if _racing:
			return true
		var n := RaceMath.RUNNERS.size()
		_pick = (_pick + (1 if code == KEY_RIGHT else -1) + n) % n
		Kit.haptic("selection")
		_paint_rows()
		refresh()
		return true
	return super(code)


func game_id() -> String:
	return "races"


func details_text(_extra := "") -> String:
	return super("Cars that pay less win more often. Over many races every car is as good as the next. The order is drawn when you bet.")


func info_content() -> Control:
	return how_to(["Back a car.", "If it wins, you get your bet times its odds.", "The odds change every race."])


func _paint_rows() -> void:
	for r in _rows:
		var rr := r as RunnerRow
		rr.odds = shown_odds(float(_rm.odds[rr.index]))
		rr.win = Game.casino_net(_bet.value * float(_rm.odds[rr.index]), _bet.value) if _bet != null else 0.0
		rr.picked = rr.index == _pick
		rr.queue_redraw()
	if _tote != null:
		_tote.queue_redraw()
	_track.pick = _pick
	_track.queue_redraw()


func refresh() -> void:
	if _go == null:
		return
	_bet.locked = _racing
	_bet.pay_x = full_pay_x()   # before refresh: the cap note and Max follow the car's odds
	_bet.refresh()
	status.set_chips(Game.chips() - _hidden_win)
	_go.text = "Skip" if _racing else "Back car %d · %s" % [_pick + 1, Game.money_short(_bet.value)]
	set_go(_go, true)
	_fit_short()
	_paint_rows()


func _on_go() -> void:
	if _racing:
		_track.skip()   # straight to the finish (the result was drawn at the start)
		return
	_bet.refresh()
	var bet := _bet.value
	if bet > Game.chips() + 0.001:
		Kit.toast("Not enough chips")
		Motion.shake(_go)
		offer_chips()
		return
	if not Game.casino_stake(bet):
		Kit.toast("That bet isn't allowed")
		Motion.shake(_go)
		return
	var order := _rm.run()
	var odds := float(_rm.odds[_pick])
	var won: bool = int(order[0]) == _pick
	var paid := Game.casino_pay(bet * odds, true, bet) if won else 0.0   # paid and saved before the race runs
	Kit.sound("tap")
	hold_taps()
	_racing = true
	_hidden_win = paid
	_stake = bet
	status.clear_win()
	_result.text = "They're off"
	_result.add_theme_color_override("font_color", UI.SUB)
	see_table()
	_track.run(order, Motion.reduced())
	_track.set_meta("res", [won, paid, order])
	refresh()


func _on_finished() -> void:
	var res: Array = _track.get_meta("res", [false, 0.0, []])
	_racing = false
	hold_taps()   # with Less motion the race ends at once: a double tap is one race
	_hidden_win = 0.0
	var order: Array = res[2]
	var winner: String = RaceMath.RUNNERS[int(order[0])][0]
	if Game.jackpot_pending() > 0.0:   # win_fx pays it just below
		_result.text = "1st %s · Jackpot" % winner
		_result.add_theme_color_override("font_color", UI.GOLD)
	elif bool(res[0]):
		_result.text = "1st %s · You win" % winner
		_result.add_theme_color_override("font_color", UI.GOLD)
	else:
		# Your car's place, in plain words, beside the winner.
		var place := order.find(_pick)
		_result.text = "1st %s · Yours %s" % [winner, place_text(place)]
		_result.add_theme_color_override("font_color", UI.TEXT)
	var paid := float(res[1])
	if paid > 0.0:
		Kit.sound("chip_pay")
	if is_real_win(paid, _stake) and paid < _stake * 5.0 and Game.jackpot_pending() <= 0.0:
		Kit.sound("win_small")   # a big win gets win_fx's fanfare instead
	win_fx(paid, _stake, 5.0)
	_rm.new_form()   # new odds for the next race
	_paint_rows()
	Game.flush_changes()
	refresh()


static func shown_odds(odds: float) -> float:
	## What a car really pays per £1 backed: the odds after the jackpot's
	## share (Game.casino_net, as the win is paid).
	return Game.casino_net(odds)


static func odds_text(odds: float) -> String:
	## "13.16×": two decimals, never rounded up (what is shown is what is paid).
	return "%.2f×" % (floorf(odds * 100.0 + 1e-6) / 100.0)


static func place_text(place: int) -> String:
	## 0 -> "1st", 1 -> "2nd" ... (six cars, so no teens to worry about).
	return str(place + 1) + (["st", "nd", "rd"][place] if place < 3 else "th")


static func car_color(i: int, picked := false) -> Color:
	## A phone: tonal cars, told apart by their numbers; your pick is the red
	## one. A computer: each car its own livery (livery()).
	if Kit.desktop:
		return livery(i)[0]
	if picked:
		return UI.RED
	var cols := [UI.TEXT, UI.GOLD, UI.SUB, UI.FELT_LINE, UI.UP, UI.DIM]
	return cols[i % cols.size()]


static func livery(i: int) -> Array:
	## A computer: [body, stripe and number] for each car, so all six read
	## apart at a glance (your pick is marked by its lane, not its colour).
	var all := [
		[UI.IVORY, UI.INK],
		[UI.GOLD, UI.INK],
		[UI.NEON_TEAL, UI.INK],
		[UI.FELT_LAMP, UI.IVORY],
		[UI.SUB, UI.BRASS_HI],
		[UI.ROUL_BLACK, UI.GOLD],
	]
	return all[i % all.size()]


static func draw_car(ci, p: Vector2, s: float, col: Color, n := 0, stripe := Color(0, 0, 0, 0)) -> void:
	## A low racing car seen from the side, nose to the right; p = middle of its
	## base. Shadow, two-tone body with a lit top line, a spoiler, the driver's
	## helmet in the cockpit, a number roundel and wheels with rims. A livery
	## stripe (a computer) runs nose to tail.
	var w := 46.0 * s
	var h := 12.0 * s
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-w * 0.52, h * 0.25), p + Vector2(w * 0.55, h * 0.25),
		p + Vector2(w * 0.45, h * 0.45), p + Vector2(-w * 0.45, h * 0.45)]), Color(UI.INK, 0.45))   # shadow on the track
	# Spoiler at the back.
	var wing := stripe if stripe.a > 0.0 else col.darkened(0.3)
	ci.draw_rect(Rect2(p + Vector2(-w * 0.52, -h * 1.25), Vector2(w * 0.13, h * 0.22)), wing)
	ci.draw_line(p + Vector2(-w * 0.46, -h * 1.05), p + Vector2(-w * 0.44, -h * 0.7), col.darkened(0.3), maxf(1.0, s * 2.0))
	var body := PackedVector2Array([
		p + Vector2(-w * 0.5, 0), p + Vector2(-w * 0.5, -h * 0.7), p + Vector2(-w * 0.15, -h * 0.8),
		p + Vector2(0, -h * 1.5), p + Vector2(w * 0.22, -h * 1.5), p + Vector2(w * 0.32, -h * 0.8),
		p + Vector2(w * 0.5, -h * 0.5), p + Vector2(w * 0.5, 0)])
	ci.draw_colored_polygon(body, col)
	if stripe.a > 0.0:
		# The livery: a band along the flank and a nose cone in the second colour.
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-w * 0.5, -h * 0.62), p + Vector2(w * 0.36, -h * 0.72),
			p + Vector2(w * 0.5, -h * 0.5), p + Vector2(w * 0.5, -h * 0.36), p + Vector2(-w * 0.5, -h * 0.42)]), stripe)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(w * 0.42, -h * 0.55), p + Vector2(w * 0.5, -h * 0.5),
			p + Vector2(w * 0.5, 0), p + Vector2(w * 0.42, 0)]), stripe)
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-w * 0.5, 0), p + Vector2(-w * 0.5, -h * 0.3),
		p + Vector2(w * 0.5, -h * 0.25), p + Vector2(w * 0.5, 0)]), col.darkened(0.3))   # darker sill
	ci.draw_polyline(PackedVector2Array([p + Vector2(-w * 0.48, -h * 0.7), p + Vector2(-w * 0.15, -h * 0.8),
		p + Vector2(w * 0.32, -h * 0.8), p + Vector2(w * 0.5, -h * 0.5)]), Color(UI.TEXT, 0.45), maxf(1.0, s * 1.2), true)   # lit top line
	# Cockpit glass and the driver's helmet.
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(w * 0.02, -h * 1.42), p + Vector2(w * 0.2, -h * 1.42),
		p + Vector2(w * 0.27, -h * 0.9), p + Vector2(w * 0.02, -h * 0.9)]), UI.INK)
	ci.draw_circle(p + Vector2(w * 0.1, -h * 1.12), h * 0.24, UI.TEXT.lerp(col, 0.3))
	# Number roundel on the side (only when the car is big enough to read it).
	if n > 0 and h >= 10.0:
		var rr := h * (0.36 if stripe.a <= 0.0 else 0.42)
		var rc := p + Vector2(-w * 0.2, -h * 0.5)
		ci.draw_circle(rc, rr, UI.TEXT if stripe.a <= 0.0 else UI.IVORY)
		if stripe.a > 0.0:
			ci.draw_arc(rc, rr, 0.0, TAU, 24, UI.INK, maxf(1.0, s * 0.8), true)
		var nfs := int(clampf(h * 0.6, 7.0, 11.0 if stripe.a <= 0.0 else 26.0))
		ci.draw_string(UI.SEMI if stripe.a <= 0.0 else UI.DISPLAY, rc + Vector2(-rr, nfs * 0.36), str(n), HORIZONTAL_ALIGNMENT_CENTER, rr * 2.0, nfs, UI.INK)
	for wx in [-0.3, 0.3]:
		var wc := p + Vector2(w * float(wx), 0)
		ci.draw_circle(wc, h * 0.44, UI.INK)
		ci.draw_circle(wc, h * 0.28, UI.SIDE.lerp(UI.SUB, 0.6))
		ci.draw_circle(wc, h * 0.12, UI.INK)
		ci.draw_arc(wc, h * 0.4, PI * 1.1, PI * 1.6, 6, Color(UI.TEXT, 0.35), 1.0, true)


static func draw_num(ci: CanvasItem, c: Vector2, n: int, lit: bool) -> void:
	## The car's number in a small disc with a rim (lane and list match).
	## A computer: the disc wears the car's livery, a lit brass ring for your pick.
	ci.draw_circle(c + Vector2(0, 1.5), 11.5, Color(UI.INK, 0.4))
	if Kit.desktop:
		var lv := livery(n - 1)
		if lit:
			ci.draw_circle(c, 15.0, Color(UI.BULB_ON, 0.2))
			CasinoDecor.brass_ring(ci, c, 11.0, 13.5)
		ci.draw_circle(c, 11.0, lv[0])
		ci.draw_string(UI.SEMI, c + Vector2(-11, 5), str(n), HORIZONTAL_ALIGNMENT_CENTER, 22, 13, lv[1])
		return
	ci.draw_circle(c, 11.0, UI.RED if lit else UI.RAISED)
	ci.draw_arc(c, 10.0, PI * 1.1, PI * 1.7, 8, Color(UI.TEXT, 0.3), 1.0, true)
	ci.draw_string(UI.SEMI, c + Vector2(-11, 5), str(n), HORIZONTAL_ALIGNMENT_CENTER, 22, 13, UI.TEXT)


class RunnerRow extends Button:
	var index := 0
	var odds := 1.0     # as paid (after the jackpot's share)
	var win := 0.0      # what this car pays at the bet now
	var picked := false
	var shown_name := ""   # a computer: the name as the board drew it (a test reads it)

	func _init(i := 0) -> void:
		index = i
		focus_mode = Control.FOCUS_NONE
		flat = true
		custom_minimum_size = Vector2(0, 56)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func _draw() -> void:
		if size.x < 30.0 or size.y < 30.0:
			return   # not laid out yet (a first frame)
		if Kit.desktop:
			_draw_tote()
			return
		if picked:
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(4, 4), size - Vector2(8, 8)), 12.0), UI.RAISED)
		# Narrow rows (sideways, three across) tuck the number in to give the name room.
		var narrow := size.x < 150.0
		var tx := 32.0 if narrow else 42.0
		RacePage.draw_num(self, Vector2(17.0 if narrow else 22.0, size.y * 0.5), index + 1, picked)
		var f: Font = UI.SEMI
		# A long name that still can't fit ends in "...".
		var nm := String(RaceMath.RUNNERS[index][0])
		var room := size.x - tx - 4.0
		# A narrow row tries the names a size smaller (never under 13): all six
		# rows use one size, so no name looks smaller than the rest.
		var fs := 15
		for rn in RaceMath.RUNNERS:
			if f.get_string_size(String(rn[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x > room:
				fs = 13
		var odds_t := RacePage.odds_text(odds) if narrow else "pays " + RacePage.odds_text(odds)   # narrow: the odds alone
		if " " in nm and f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			# Extra text sideways: the name on two lines, the odds under it.
			var cut := nm.find(" ")
			draw_string(f, Vector2(tx, size.y * 0.32), nm.left(cut), HORIZONTAL_ALIGNMENT_LEFT, room, 13, UI.TEXT)
			draw_string(f, Vector2(tx, size.y * 0.58), nm.substr(cut + 1), HORIZONTAL_ALIGNMENT_LEFT, room, 13, UI.TEXT)
			draw_string(UI.REG, Vector2(tx, size.y * 0.86), odds_t, HORIZONTAL_ALIGNMENT_LEFT, room, 13, UI.GOLD if picked else UI.SUB)
			return
		if f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			while nm.length() > 1 and f.get_string_size(nm + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
				nm = nm.substr(0, nm.length() - 1)
			nm = nm.strip_edges() + "..."
		draw_string(f, Vector2(tx, size.y * 0.45), nm, HORIZONTAL_ALIGNMENT_LEFT, room, fs, UI.TEXT)
		draw_string(UI.REG, Vector2(tx, size.y * 0.8), odds_t, HORIZONTAL_ALIGNMENT_LEFT, room, 13, UI.GOLD if picked else UI.SUB)


	func _draw_tote() -> void:
		## A computer: one cell of the tote board. The car's livery plate, its
		## name, and its odds (as paid) in lit figures; your pick framed in
		## brass, with what it pays at your bet.
		var cell := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		draw_colored_polygon(UI.rounded_rect_poly(cell, 6.0), UI.VIGNETTE)
		# A faint grid of unlit dots behind the figures, like a lamp board.
		var dx := cell.end.x - 14.0
		while dx > cell.position.x + cell.size.x * 0.55:
			var dy := cell.position.y + 7.0
			while dy < cell.end.y - 5.0:
				draw_rect(Rect2(Vector2(dx, dy), Vector2(1.5, 1.5)), Color(UI.BULB_OFF, 0.5))
				dy += 5.0
			dx -= 5.0
		if picked:
			draw_colored_polygon(UI.rounded_rect_poly(cell, 6.0), Color(UI.BULB_ON, 0.08))
			CasinoDecor.brass_rect(self, cell, 6.0, 2.0)
		else:
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(cell, 6.0)), Color(UI.BRASS_LO, 0.6), 1.0, true)
		# The livery plate: the car's colours down the left edge, its number big.
		var lv := RacePage.livery(index)
		# A narrow cell (the smallest window): a slim plate and the name over
		# the odds, so no car reads "Red C...".
		var tight := size.x < 215.0
		var plate := Rect2(cell.position + Vector2(6, 6), Vector2(26.0 if tight else minf(46.0, cell.size.y - 12.0), cell.size.y - 12.0))
		draw_colored_polygon(UI.rounded_rect_poly(plate, 5.0), lv[0])
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(plate.position + Vector2(0, plate.size.y * 0.72), Vector2(plate.size.x, plate.size.y * 0.28)), 4.0), lv[1])
		var nfs := int(clampf(plate.size.y * 0.55, 16.0, 30.0))
		draw_string(UI.DISPLAY, Vector2(plate.position.x, plate.position.y + plate.size.y * 0.42 + nfs * 0.36), str(index + 1), HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, nfs, lv[1])
		var odds_t := RacePage.odds_text(odds)
		var ofs := 18 if tight else int(clampf(size.y * 0.5, 22.0, 34.0))
		var ow := UI.DISPLAY.get_string_size(odds_t, HORIZONTAL_ALIGNMENT_LEFT, -1, ofs).x
		var low := not tight and UI.SEMI.get_string_size(String(RaceMath.RUNNERS[index][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > cell.end.x - 20.0 - ow - plate.end.x - 12.0
		if low:
			ofs = 18
			ow = UI.DISPLAY.get_string_size(odds_t, HORIZONTAL_ALIGNMENT_LEFT, -1, ofs).x
		var ox := cell.end.x - 12.0 - ow
		var oy := cell.end.y - 7.0 if tight else (cell.end.y - 8.0 if low else size.y * 0.5 + ofs * 0.36)   # (a narrow row: the odds under the name)
		# Lit figures: a soft amber bloom, then the digits.
		draw_string_outline(UI.DISPLAY, Vector2(ox, oy), odds_t, HORIZONTAL_ALIGNMENT_LEFT, -1, ofs, 6, Color(UI.BULB_ON, 0.14 if picked else 0.08))
		draw_string(UI.DISPLAY, Vector2(ox, oy), odds_t, HORIZONTAL_ALIGNMENT_LEFT, -1, ofs, UI.BULB_ON if picked else UI.BULB_ON.lerp(UI.SUB, 0.3))
		var tx := plate.end.x + (7.0 if tight else 12.0)
		var room := (cell.end.x - 4.0 if tight else ox - 8.0) - tx
		var nm := String(RaceMath.RUNNERS[index][0])
		var fs := 13 if tight else 16
		var f: Font = UI.SEMI
		if low:
			# A small window: the name on top, the odds under it.
			shown_name = nm if f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= cell.end.x - 6.0 - tx else ""
			draw_string(f, Vector2(tx, cell.position.y + 18.0), nm, HORIZONTAL_ALIGNMENT_LEFT, cell.end.x - 6.0 - tx, 13, UI.IVORY if picked else UI.TEXT)
			if picked and win > 0.0:
				draw_string(UI.REG, Vector2(tx, cell.end.y - 9.0), Game.money_short(win), HORIZONTAL_ALIGNMENT_LEFT, ox - 8.0 - tx, 13, UI.BRASS_HI)
			return
		if f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs = 13 if tight else 14
		if f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			while nm.length() > 1 and f.get_string_size(nm + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
				nm = nm.substr(0, nm.length() - 1)
			nm = nm.strip_edges() + "..."
		var two := not tight and picked and win > 0.0 and size.y >= 52.0
		var ny := cell.position.y + 17.0 if tight else size.y * (0.42 if two else 0.5) + fs * 0.36
		shown_name = nm
		draw_string(f, Vector2(tx, ny), nm, HORIZONTAL_ALIGNMENT_LEFT, room, fs, UI.IVORY if picked else UI.TEXT)
		if two:
			draw_string(UI.REG, Vector2(tx, ny + 18.0), "Wins " + Game.money_short(win), HORIZONTAL_ALIGNMENT_LEFT, room, 13, UI.BRASS_HI)


class Tote extends PanelContainer:
	## A computer: the odds board, a dark panel in walnut and brass with a
	## small lit heading. Its rows (RunnerRow) are the picks.

	func _init() -> void:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 34
		sb.content_margin_bottom = 12
		add_theme_stylebox_override("panel", sb)
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if size.x < 60.0 or size.y < 40.0:
			return
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 4), r.size), 14.0), Color(UI.INK, 0.5))
		draw_colored_polygon(UI.rounded_rect_poly(r, 14.0), UI.WALNUT_DARK)
		CasinoDecor.wood_rail(self, r, 14.0, 6.0)
		CasinoDecor.brass_rect(self, r.grow(-6.0), 9.0, 2.0)
		draw_colored_polygon(UI.rounded_rect_poly(r.grow(-9.0), 7.0), UI.INK)
		CasinoDecor.neon_text(self, UI.DISPLAY, Vector2(24, 27), "WIN ODDS", 16, UI.BULB_ON, 0.8)
		draw_string(UI.SEMI, Vector2(0, 26), "Pays per £1", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 26.0, 13, UI.SUB)


class Track extends Control:
	## Six lanes; each car's finishing time follows the drawn order. The
	## scene (grass, lanes, rails, start and finish) is TrackBack, drawn
	## once; this draws the cars, the running order, the result and the
	## photo-finish flash.
	signal finished
	const BASE_S := 5.0
	var pick := 0:
		set(v):
			pick = v
			if _back != null:
				_back.queue_redraw()   # the lane plates light your pick
	var _order: Array = []
	var _finish_t: Array = []
	var _t := 0.0
	var _running := false
	var _phase: Array = []
	var _back: Control
	var flash := 0.0:
		set(v):
			flash = v
			queue_redraw()

	func _init() -> void:
		set_process(false)
		var back := TrackBack.new(self)
		back.show_behind_parent = true
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(back)
		_back = back

	func run(order: Array, instant: bool) -> void:
		_order = order
		_finish_t = []
		_phase = []
		flash = 0.0
		for i in 6:
			_finish_t.append(0.0)
			_phase.append(randf() * TAU)
		for place in order.size():
			_finish_t[int(order[place])] = BASE_S + float(place) * 0.28 + randf() * 0.1
		_t = 0.0
		_running = true
		set_process(true)
		if instant:
			_t = BASE_S + 2.0
			_running = false
			queue_redraw()
			finished.emit.call_deferred()

	func skip() -> void:
		## Straight to the finish: every car on its place, the result now.
		## Only while it runs, so `finished` fires once.
		if not _running:
			return
		var last := 0.0
		for v in _finish_t:
			last = maxf(last, float(v))
		_t = last + 0.4
		_running = false
		set_process(false)
		queue_redraw()
		finished.emit()

	func _process(delta: float) -> void:
		if not _running:
			set_process(false)
			return
		var before := _t
		_t += delta
		var first := BASE_S + 1.0
		var last := 0.0
		for v in _finish_t:
			last = maxf(last, float(v))
			first = minf(first, float(v))
		if before < first and _t >= first:
			_photo()   # the winner crosses the line
		if _t >= last + 0.4:
			_running = false
			finished.emit()
		queue_redraw()

	func _photo() -> void:
		## The photo-finish camera fires as the winner crosses: a white flash
		## that fades (none with Reduce Motion).
		if Motion.reduced() or not is_inside_tree():
			return
		flash = 1.0
		var tw := create_tween()
		tw.tween_property(self, "flash", 0.0, Motion.d(0.6)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	func geo() -> Dictionary:
		## The scene's measures, shared with TrackBack: the face inside the
		## case, the lanes' top and height, start x0 and finish x1. A
		## computer adds a strip of grass above and below the lanes and a
		## row of starting stalls.
		var k := clampf(minf(size.x, size.y) * 0.03, 14.0, 26.0) if Kit.desktop else 5.0
		var face := Rect2(Vector2.ZERO, size).grow(-k)
		var verge := clampf(face.size.y * 0.07, 14.0, 52.0) if Kit.desktop else 0.0
		var top := face.position.y + 6.0 + verge
		var lane_h := (face.size.y - 12.0 - verge * 2.0) / 6.0
		var cs := car_scale(lane_h)
		var stall := 0.0
		if Kit.desktop:
			stall = face.position.x + 56.0   # the stalls' back wall, past the lane plates
		var x0 := (stall + 6.0 + 23.0 * cs) if Kit.desktop else 64.0   # a computer: the car sits in its stall
		var x1 := (face.end.x - 40.0) if Kit.desktop else size.x - 30.0
		return {"k": k, "face": face, "verge": verge, "top": top, "lane_h": lane_h, "x0": x0, "x1": x1, "stall": stall, "cs": cs}

	func car_scale(lane_h: float) -> float:
		## A computer: big cars that nearly fill their lane (a phone: as always).
		return clampf(lane_h / 52.0 * 1.6, 0.7, 3.4) if Kit.desktop else 0.7

	func _progress(i: int) -> float:
		if _finish_t.is_empty():
			return 0.0
		var T := float(_finish_t[i])
		var x := clampf(_t / T, 0.0, 1.0)
		# Uneven pace (surges and fades) that still ends at the finish on time.
		return clampf(x + sin(x * PI) * 0.06 * sin(_t * 1.7 + float(_phase[i])), 0.0, 1.0)

	func _car_x(i: int, g: Dictionary) -> float:
		var car_w := 46.0 * float(g["cs"])
		var x1 := float(g["x1"])
		return lerpf(float(g["x0"]), x1 - (car_w * 0.5 + 2.0 if Kit.desktop else 20.0), _progress(i))

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0:
			return   # not laid out yet (a first frame)
		var g := geo()
		var face: Rect2 = g["face"]
		var top := float(g["top"])
		var lane_h := float(g["lane_h"])
		var x0 := float(g["x0"])
		var x1 := float(g["x1"])
		var cs := float(g["cs"])
		var car_w := 46.0 * cs
		var desk := Kit.desktop
		var done := not _running and not _order.is_empty()
		if desk:
			# Your lane lit warm from end to end.
			var py := top + lane_h * float(pick)
			draw_rect(Rect2(Vector2(face.position.x + 2, py + 1), Vector2(face.size.x - 4, lane_h - 2)), Color(UI.BULB_ON, 0.05))
		for i in 6:
			var y := top + lane_h * float(i)
			if done and int(_order[0]) == i:
				draw_rect(Rect2(Vector2(face.position.x + 2, y + 1), Vector2(face.size.x - 4, lane_h - 2)), Color(UI.GOLD, 0.14))
			var px := _car_x(i, g)
			var cp := Vector2(px, y + lane_h * (0.74 if desk else 0.78))
			if _running and px > x0 + 4.0:   # speed streaks behind a moving car
				for k in 3:
					var sy := cp.y - lane_h * (0.15 + 0.15 * float(k)) * (0.8 if desk else 1.0)
					var u := cs / 0.7   # a phone: 26 and 18 px behind, as always
					if desk:
						var xe := px - car_w * 0.55 - float(k) * 3.0 * u
						draw_line(Vector2(xe - (8.0 + float(k) * 5.0) * u, sy), Vector2(xe, sy), Color(UI.TEXT, 0.16), 1.5)
					else:
						draw_line(Vector2(px - 26.0 * u - float(k) * 6.0 * u, sy), Vector2(px - 18.0 * u - float(k) * 3.0 * u, sy), Color(UI.TEXT, 0.18), 1.0)
			if desk:
				if i == pick:
					# Your car: a warm pool of light under it.
					draw_set_transform(cp + Vector2(0, -lane_h * 0.05), 0.0, Vector2(1.0, 0.32))
					draw_circle(Vector2.ZERO, car_w * 0.62, Color(UI.BULB_ON, 0.12))
					draw_set_transform(Vector2.ZERO, 0.0)
				var lv := RacePage.livery(i)
				RacePage.draw_car(self, cp, cs, lv[0], i + 1, lv[1])
			else:
				RacePage.draw_car(self, cp, cs, RacePage.car_color(i, i == pick), i + 1)
		if desk and _running:
			_running_order(g)
		if done:
			# The finishing order, big, in each lane just behind its car: 1st
			# in gold, 2nd and 3rd in white, the rest quiet.
			var fs := int(clampf(lane_h * 0.62, 13.0, 24.0 if not desk else 40.0))
			for place in _order.size():
				var i := int(_order[place])
				var y := top + lane_h * float(i)
				var cx := _car_x(i, g)
				var tx := RacePage.place_text(place)
				var col: Color = UI.GOLD if place == 0 else (UI.TEXT if place < 3 else UI.SUB)
				var tw := UI.DISPLAY.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var bx := cx - car_w * 0.5 - 10.0 - tw
				var pill := Rect2(Vector2(bx - 8.0, y + lane_h * 0.5 - fs * 0.62), Vector2(tw + 16.0, fs * 1.24))
				draw_colored_polygon(UI.rounded_rect_poly(pill, pill.size.y * 0.5), Color(UI.INK, 0.55))
				draw_string(UI.DISPLAY, Vector2(bx, y + lane_h * 0.5 + fs * 0.36), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			if desk:
				_running_order(g)
		if flash > 0.0:
			# The photo finish: the scene goes white for a blink, the line burns.
			draw_rect(face, Color(UI.IVORY, 0.45 * flash))
			draw_line(Vector2(x1 + 2.0, top), Vector2(x1 + 2.0, top + lane_h * 6.0), Color(UI.BRASS_GLINT, flash), 3.0)

	func order_end(g: Dictionary) -> float:
		## Where the running order row on the grass ends (the distance boards start past it).
		var r := clampf(float(g["verge"]) * 0.3, 9.0, 14.0)
		return (g["face"] as Rect2).position.x + 90.0 + 6.0 * (r * 2.0 + 10.0)

	func _running_order(g: Dictionary) -> void:
		## A computer: the order as it stands (the result once it's over), as a
		## row of livery discs on the grass above the track, leader first.
		var verge := float(g["verge"])
		if verge < 24.0:
			return
		var face: Rect2 = g["face"]
		var ids: Array = []
		if not _running and not _order.is_empty():
			ids = _order.duplicate()
		else:
			for i in 6:
				ids.append(i)
			ids.sort_custom(func(a, b): return _progress(int(a)) > _progress(int(b)))
		var r := clampf(verge * 0.3, 9.0, 14.0)
		var y := face.position.y + 4.0 + verge * 0.5
		var x := face.position.x + 20.0
		draw_string(UI.SEMI, Vector2(x, y + 5.0), "Order" if _running else "Result", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.IVORY)
		x += 70.0
		for k in ids.size():
			var i := int(ids[k])
			var lv := RacePage.livery(i)
			var c := Vector2(x + r, y)
			draw_circle(c + Vector2(0, 1.5), r + 1.0, Color(UI.INK, 0.5))
			if i == pick:
				CasinoDecor.brass_ring(self, c, r, r + 2.5)
			draw_circle(c, r, lv[0])
			draw_string(UI.SEMI, c + Vector2(-r, r * 0.4), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.1), lv[1])
			x += r * 2.0 + 10.0


class TrackBack extends Control:
	## The still scene, drawn once (and on a resize): the case, grass, the
	## lanes, white rails with posts, the start line, lane plates and the
	## chequered finish with its post. A computer adds starting stalls,
	## lane numbers painted on the tarmac, distance boards and a finish gantry.
	var track: Track

	func _init(t: Track) -> void:
		track = t
		resized.connect(queue_redraw)

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0:
			return
		var g := track.geo()
		var face: Rect2 = g["face"]
		var k := float(g["k"])
		var verge := float(g["verge"])
		var top := float(g["top"])
		var lane_h := float(g["lane_h"])
		var x0 := float(g["x0"])
		var x1 := float(g["x1"])
		var desk := Kit.desktop
		var r := Rect2(Vector2.ZERO, size)
		if desk:
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 6), r.size), 18.0), Color(UI.INK, 0.6))
			draw_colored_polygon(UI.rounded_rect_poly(r, 18.0), UI.WALNUT_DARK)
			CasinoDecor.wood_rail(self, r, 18.0, k * 0.55)
			CasinoDecor.brass_rect(self, r.grow(-k * 0.55), maxf(6.0, 18.0 - k * 0.55), maxf(3.0, k * 0.22))
		else:
			draw_colored_polygon(UI.rounded_rect_poly(r, 16.0), UI.SIDE)
			CasinoDecor.brass_rect(self, r, 16.0, 3.0)
		draw_rect(face, UI.SIDE)
		if verge > 0.0:
			# Grass above and below the lanes, mown in stripes.
			for band in [Rect2(face.position, Vector2(face.size.x, verge + 4.0)), Rect2(Vector2(face.position.x, top + lane_h * 6.0 + 2.0), Vector2(face.size.x, face.end.y - top - lane_h * 6.0 - 2.0))]:
				var b := band as Rect2
				draw_rect(b, UI.FELT_MID)
				var sx := b.position.x
				var n := 0
				while sx < b.end.x:
					if n % 2 == 0:
						draw_rect(Rect2(Vector2(sx, b.position.y), Vector2(minf(36.0, b.end.x - sx), b.size.y)), Color(UI.FELT_LAMP, 0.25))
					sx += 36.0
					n += 1
		# Tarmac lanes in two close tones, with dashed white dividers.
		for i in 6:
			var y := top + lane_h * float(i)
			draw_rect(Rect2(Vector2(face.position.x + 2, y), Vector2(face.size.x - 4, lane_h)), UI.SIDE.lerp(UI.PANEL, 0.75 if i % 2 == 0 else 0.35))
		if desk:
			# Lane numbers painted on the tarmac, big and worn, a third of the way down.
			var pfs := int(clampf(lane_h * 0.7, 20.0, 90.0))
			for i in 6:
				var y := top + lane_h * float(i)
				var px := lerpf(x0, x1, 0.36)
				draw_string(UI.DISPLAY, Vector2(px - pfs, y + lane_h * 0.5 + pfs * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, pfs * 2.0, pfs, Color(UI.IVORY, 0.07))
				draw_string(UI.DISPLAY, Vector2(lerpf(x0, x1, 0.72) - pfs, y + lane_h * 0.5 + pfs * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, pfs * 2.0, pfs, Color(UI.IVORY, 0.05))
		for i in 5:
			var y := top + lane_h * float(i + 1)
			var dx := face.position.x + 35.0
			while dx < x1 - 4.0:
				draw_line(Vector2(dx, y), Vector2(dx + 8.0, y), Color(UI.TEXT, 0.2), 1.0)
				dx += 16.0
		if desk:
			# Floodlit: a warm pool down the middle, the ends falling dark.
			CasinoDecor.light_pool(self, face.get_center(), face.size.x * 0.45, 0.06)
			CasinoDecor.vignette(self, face, 0.35)
		# Rails top and bottom: a white bar on posts, its shadow on the ground.
		var rail_w := 3.0 if desk else 2.0
		for ry in [top - 3.0, top + lane_h * 6.0 + 1.0]:
			var y := float(ry)
			draw_rect(Rect2(Vector2(face.position.x + 4, y + rail_w + 1.0), Vector2(face.size.x - 8, rail_w)), Color(UI.INK, 0.35))
			draw_rect(Rect2(Vector2(face.position.x + 4, y), Vector2(face.size.x - 8, rail_w)), Color(UI.IVORY, 0.8 if desk else 0.55))
			var px := face.position.x + 10.0
			while px < face.end.x - 6.0:
				draw_rect(Rect2(Vector2(px, y - 1.0), Vector2(2, rail_w + 4.0)), Color(UI.IVORY, 0.45))
				px += 22.0 if not desk else 30.0
		if desk:
			_distance_boards(g)
		# Start line and the finish: a chequer and its post.
		draw_line(Vector2(x0 - 6.0, top), Vector2(x0 - 6.0, top + lane_h * 6.0), Color(UI.TEXT, 0.25), 2.0)
		var sq := 6.0 if not desk else clampf(lane_h / 8.0, 6.0, 12.0)
		var cols := 2 if not desk else 3
		var rows := int(lane_h * 6.0 / sq)
		for q in rows:
			for c2 in cols:
				var dark := (q + c2) % 2 == 1
				draw_rect(Rect2(Vector2(x1 + 2.0 + float(c2) * sq, top + float(q) * sq), Vector2(sq, sq)), UI.SIDE if dark else UI.TEXT)
		if verge > 0.0:
			_gantry(g, sq * float(cols))
		if desk:
			_stalls(g)
			return
		# Lane plates at the start: the car's number on a dark plate.
		for i in 6:
			var y := top + lane_h * float(i)
			# Thin lanes (an open fold at Extra text): smaller discs, never one over the next.
			var disc := num_scale(lane_h)
			draw_set_transform(Vector2(22.0, y + lane_h * 0.5), 0.0, Vector2(disc, disc))
			RacePage.draw_num(self, Vector2.ZERO, i + 1, i == track.pick)
			draw_set_transform(Vector2.ZERO)

	static func num_scale(lane_h: float) -> float:
		return clampf((lane_h - 1.0) / 23.0, 0.55, 1.0)

	func _stalls(g: Dictionary) -> void:
		## A computer: the starting stalls, one per lane, with the lane's
		## plate in the car's livery on the back wall (your pick lit).
		var face: Rect2 = g["face"]
		var top := float(g["top"])
		var lane_h := float(g["lane_h"])
		var stall := float(g["stall"])
		var gate := float(g["x0"]) + 23.0 * float(g["cs"]) + 8.0   # the open front of the stalls
		# The back wall: dark, a brass edge.
		var wall := Rect2(Vector2(face.position.x + 2.0, top - 6.0), Vector2(stall - face.position.x + 2.0, lane_h * 6.0 + 12.0))
		draw_rect(wall, UI.WALNUT_DARK)
		draw_line(Vector2(wall.end.x, wall.position.y), Vector2(wall.end.x, wall.end.y), UI.BRASS, 3.0)
		for i in 7:
			# Partitions between the stalls: a brass bar with a padded end.
			var y := top + lane_h * float(i)
			draw_line(Vector2(stall, y + 1.5), Vector2(gate, y + 1.5), Color(UI.INK, 0.5), 4.0)
			draw_line(Vector2(stall, y), Vector2(gate, y), UI.BRASS_LO.lerp(UI.BRASS, 0.6), 3.0)
			draw_circle(Vector2(gate, y), 4.0, UI.BRASS_HI)
		for i in 6:
			var y := top + lane_h * float(i)
			var lit := i == track.pick
			var lv := RacePage.livery(i)
			var ph := clampf(lane_h * 0.62, 26.0, 60.0)
			var pr := Rect2(Vector2(face.position.x + 8.0, y + (lane_h - ph) * 0.5), Vector2(stall - face.position.x - 14.0, ph))
			if lit:
				draw_colored_polygon(UI.rounded_rect_poly(pr.grow(4.0), 8.0), Color(UI.BULB_ON, 0.25))
			draw_colored_polygon(UI.rounded_rect_poly(pr, 6.0), lv[0])
			CasinoDecor.brass_rect(self, pr, 6.0, 2.0 if lit else 1.2)
			var nfs := int(clampf(ph * 0.62, 16.0, 40.0))
			draw_string(UI.DISPLAY, Vector2(pr.position.x, pr.get_center().y + nfs * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, nfs, lv[1])

	func _distance_boards(g: Dictionary) -> void:
		## A computer: small boards on the far rail, the metres left to the finish.
		var top := float(g["top"])
		var x0 := float(g["x0"])
		var x1 := float(g["x1"])
		var verge := float(g["verge"])
		if verge < 24.0:
			return
		for q in [[0.25, "300"], [0.5, "200"], [0.75, "100"]]:
			var x := lerpf(x0, x1, float(q[0]))
			if x - 20.0 < track.order_end(g) + 16.0:
				continue   # a narrow track: the running order has this stretch of grass
			var b := Rect2(Vector2(x - 20.0, top - verge * 0.78), Vector2(40.0, verge * 0.5))
			draw_line(Vector2(x, b.end.y), Vector2(x, top - 2.0), UI.IVORY, 2.0)
			draw_colored_polygon(UI.rounded_rect_poly(b, 4.0), UI.IVORY)
			var fs := int(clampf(b.size.y * 0.8, 12.0, 22.0))
			draw_string(UI.SEMI, Vector2(b.position.x, b.get_center().y + fs * 0.36), String(q[1]), HORIZONTAL_ALIGNMENT_CENTER, b.size.x, fs, UI.INK)

	func _gantry(g: Dictionary, cw: float) -> void:
		## The finish: a post on each rail, a brass beam over the grass with
		## the word on it, and the red disc of the photo-finish camera.
		var face: Rect2 = g["face"]
		var top := float(g["top"])
		var lane_h := float(g["lane_h"])
		var verge := float(g["verge"])
		var x1 := float(g["x1"])
		var post := x1 + 2.0 + cw * 0.5
		var low := top + lane_h * 6.0
		draw_line(Vector2(post, face.position.y + 4.0), Vector2(post, top - 3.0), UI.BRASS, 3.0)
		draw_line(Vector2(post, low + 3.0), Vector2(post, face.end.y - 4.0), UI.BRASS, 3.0)
		if Kit.desktop and verge >= 30.0:
			var bw := 110.0
			var beam := Rect2(Vector2(post - bw - 14.0, face.position.y + verge * 0.18), Vector2(bw, verge * 0.56))
			draw_colored_polygon(UI.rounded_rect_poly(beam, 5.0), UI.INK)
			CasinoDecor.brass_rect(self, beam, 5.0, 1.5)
			var fs := int(clampf(beam.size.y * 0.62, 12.0, 22.0))
			draw_string(UI.DISPLAY, Vector2(beam.position.x, beam.get_center().y + fs * 0.36), "FINISH", HORIZONTAL_ALIGNMENT_CENTER, beam.size.x, fs, UI.BRASS_HI)
			draw_line(Vector2(beam.end.x, beam.get_center().y), Vector2(post, beam.get_center().y), UI.BRASS, 2.0)
		var disc := Vector2(post, face.position.y + 4.0 + verge * 0.35)
		draw_circle(disc, verge * 0.3, UI.NEON)   # the finish disc, the one red
		draw_circle(disc + Vector2(-verge * 0.08, -verge * 0.07), verge * 0.09, Color(UI.FLASH, 0.8))
