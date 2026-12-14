class_name RoulettePage
extends CasinoGame
## European roulette. The mat has two tabs, so the whole of each fits on
## screen with no scrolling (no wobbly taps):
##   Numbers: zero, then the numbers as two blocks of three columns side by
##     side (1-18 and 19-36, so each column still reads down). Sideways, zero
##     is a tall cell on the left of six rows.
##   Outside: dozens, columns, then the six even-money bets.
## Each tab shows the chips on it. Chips and Clear, then Undo, Spin and Rebet
## or Double, in thumb reach. When you spin, the wheel (real pocket order, a
## ball that orbits, drops and settles) rises over the mat, then steps aside.
## A computer (Kit.desktop, beside its rail) has no tabs: one real table fills
## the stage (_full). A walnut rail round the felt; at the head the wheel (a
## wooden bowl, brass frets, an ivory ball that runs, drops, hops a few frets
## and settles), the chip rack on its left and the number board on its right;
## under them the printed layout (zero, three rows of twelve, the columns at
## the row ends, the dozens, then the six even bets). Chips slide onto the
## felt; after a spin the losing chips are swept to the rack and winners get
## a short fan of chips. All of it is art: the maths decided first.
##
## Money: the whole table is staked with one Game.casino_stake() and the
## result paid with Game.casino_pay() BEFORE the wheel spins, so both are
## saved at once and closing the app mid-spin can't undo a loss. The chips
## shown on screen lag behind until the ball settles.

const ROW_H := 48.0
const GAP := 3.0
const ROW_MAX := 64.0   # rows grow to fill the felt, up to this
const MAT_COLS := 6
const HISTORY := 12
const WHEEL_SIDE := 260.0

var _math := RouletteMath.new()
var _wheel: WheelView
var _over: Control        # the wheel over the mat while it spins
var _win_l: Label
var _hist_box: HBoxContainer
var _top: HBoxContainer   # the result line and the last numbers
var _trim: Label          # "Wins pay 98%": under the mat, or in the side column sideways
var _tabs: Segmented      # Numbers | Outside
var _status: Label        # the chips shown (status row)
var _mat_scroll: ScrollContainer
var _mat: Control
var _chip_row: HBoxContainer
var _undo_b: Button
var _clear_b: Button
var _again_b: Button
var _spin_b: Button

var _cells := {}          # bet key -> Button
var _marks := {}          # bet key -> ChipMark
var _bets := {}           # bet key -> {type, arg, amount}
var _undo: Array = []     # snapshots of _bets before each change
var _last_bets := {}      # for Rebet
var _chip := 0.0          # chosen chip value
var _denoms: Array = []
var _spinning := false
var _again_until := 0   # Rebet's own double-tap hold (it turns into ×2)
var _shown_chips := -1.0  # what the screen shows while the ball is moving
var _winners: Array = []  # keys that won last spin (gold edge until the next bet)
var _history: Array = []
var _hide_t: Tween
# A computer beside its rail: the whole mat and the wheel above it.
var _full := false
var _board: Control       # the felt the mat sits on
var _wheel_slot: Control  # the head of the table: rack, wheel, number board
var _mat_panel: PanelContainer
var _hboard: NumberBoard  # the lit board beside the wheel: the last number and the ones before
var _fx: Control          # throwaway chips for the sweep and the pay fan (never takes a click)
var _rack_rect := Rect2() # the chip rack, in the area's space (sweeps go here, pays come from here)
var _fx_gen := 0         # bumped by _clear_fx
var _dolly := -1          # the number the dolly marks on the felt until the next bet
var _fx_until := 0        # msec: the sweep and the pay fan run until then (is_busy)
var _tip_sig := ""        # the chip and the win cap the cells' tooltips were written for
const FULL_COLS := 14     # zero, twelve numbers, the column bets
const WHEEL_MAX := 660.0
const MAT_MAX_W := 1320.0 # the printed layout's widest; the felt round it stays plain


func _init() -> void:
	super("Roulette", true)


func build_game() -> void:
	_status = status.chips_l
	# One slim row: what happened (or "Place your bets"), then the numbers
	# that came up before, newest first. This is roulette's results strip.
	var top := HBoxContainer.new()
	_top = top
	top.add_theme_constant_override("separation", 8)
	top.custom_minimum_size = Vector2(0, 30)
	area.add_child(top)
	_win_l = UI.label("Place your bets", UI.FS_SECONDARY, UI.TEXT, true)
	_win_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_win_l)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	_hist_box = HBoxContainer.new()
	_hist_box.add_theme_constant_override("separation", 4)
	_hist_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_hist_box)
	# Numbers | Outside: each tab fits the screen, so the mat never scrolls.
	_tabs = Segmented.new(["Numbers", "Outside"], "tabs")
	_tabs.changed.connect(func(_i: int): _layout_mat())
	area.add_child(_tabs)
	# The mat, in a scroll area only as a safety net on a very short screen
	# (a wobbly tap still places a chip), with the wheel drawn over it during
	# a spin (never takes a tap).
	if Kit.desktop:
		_build_wheel_slot()
		# Only the width can change (the inspector opens or closes beside the
		# game): switch between the whole mat and the tabs then too.
		resized.connect(func():
			if _top != null and beside and _wants_full(true) != _full:
				_set_full(not _full))
	var board := Control.new()
	_board = board
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.mouse_filter = Control.MOUSE_FILTER_PASS
	area.add_child(board)
	var mp := PanelContainer.new()
	_mat_panel = mp
	mp.add_theme_stylebox_override("panel", UI.box(UI.FELT, 16, 0, 0))
	mp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.add_child(mp)
	_mat_scroll = ScrollContainer.new()
	_mat_scroll.scroll_deadzone = 10
	_mat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mat_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	mp.add_child(_mat_scroll)
	_mat = Control.new()
	_mat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mat.mouse_filter = Control.MOUSE_FILTER_PASS
	_mat.resized.connect(_layout_mat)
	# The layout sits on its own felt with a printed gold line, like a real table.
	_mat.draw.connect(func():
		var r := Rect2(Vector2.ZERO, _mat.size)
		if r.size.x < 24.0 or r.size.y < 24.0:
			return   # not laid out yet
		if _full:
			_draw_print()   # a computer: the layout printed on the table's felt
			return
		_mat.draw_colored_polygon(UI.rounded_rect_poly(r, 10.0), UI.FELT.darkened(0.2))
		_mat.draw_colored_polygon(UI.rounded_rect_poly(r.grow(-1.0), 9.0), UI.FELT.darkened(0.08))
		_mat.draw_polyline(UI.rounded_rect_poly(r.grow(-1.0), 9.0), Color(UI.GOLD, 0.35), 1.0, true))
	_mat_scroll.add_child(_mat)
	_mat_scroll.resized.connect(_layout_mat)
	_build_mat()
	# A slim bar, only if a very short screen needs one.
	var vb := _mat_scroll.get_v_scroll_bar()
	vb.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	vb.add_theme_stylebox_override("grabber", UI.box(Color(UI.TEXT, 0.35), 3))
	vb.add_theme_stylebox_override("grabber_highlight", UI.box(Color(UI.TEXT, 0.5), 3))
	vb.add_theme_stylebox_override("grabber_pressed", UI.box(Color(UI.TEXT, 0.5), 3))
	vb.custom_minimum_size.x = 5
	_over = Control.new()
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.visible = false
	_over.draw.connect(func(): _over.draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2.ZERO, _over.size), 16.0), Color(UI.INK, 0.72)))
	board.add_child(_over)
	_trim = trim_line()   # the mat's pays are before the jackpot's share
	area.add_child(_trim)
	# Tighter gaps upright, so the line costs the felt no height: the numbers
	# tab still fits with no scrolling (no wobbly taps).
	area.add_theme_constant_override("separation", 6)
	_wheel = WheelView.new()
	_wheel.custom_minimum_size = Vector2(WHEEL_SIDE, WHEEL_SIDE)
	_wheel.size = Vector2(WHEEL_SIDE, WHEEL_SIDE)
	_over.add_child(_wheel)
	_over.resized.connect(func():
		if _wheel.get_parent() == _over:   # a computer's table holds it at its head
			_wheel.position = (_over.size - _wheel.size) * 0.5)
	if Kit.desktop:
		# The table under everything (walnut rail, felt, lamps, the rack) and a
		# layer over the mat for the sweep and the pay fan.
		area.draw.connect(_draw_table)
		area.resized.connect(area.queue_redraw)
		_fx = Control.new()
		_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx.z_index = 2
		board.add_child(_fx)
	# Dock, two rows: the chips and Clear, then [Undo][Spin][Rebet].
	var rail := HBoxContainer.new()
	rail.add_theme_constant_override("separation", 8)
	rail.custom_minimum_size = Vector2(0, 52)
	dock.add_child(rail)
	_chip_row = HBoxContainer.new()
	_chip_row.add_theme_constant_override("separation", 4)
	_chip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_chip_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail.add_child(_chip_row)
	_clear_b = quiet("Clear", _on_clear)
	_clear_b.size_flags_horizontal = Control.SIZE_FILL
	_clear_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear_b.custom_minimum_size = Vector2(64, 48)
	rail.add_child(_clear_b)
	_undo_b = quiet("Undo", _on_undo)
	_again_b = quiet("Rebet", _on_again)
	_spin_b = primary("Spin", _on_spin)
	for b in [_undo_b, _again_b]:
		(b as Button).size_flags_horizontal = Control.SIZE_FILL
		(b as Button).custom_minimum_size = Vector2(72, PRIMARY_H)
	dock_row([_undo_b, _spin_b, _again_b])
	if Kit.desktop:
		_undo_b.tooltip_text = "Undo the last chip  (Backspace)"
		_clear_b.tooltip_text = "Take every chip off  (C)"
		_again_b.tooltip_text = "Rebet the last spin, or double the table  (R)"


func layout_changed_game(land: bool) -> void:
	## Sideways the result line and the tabs go to the side column, under the
	## chips, so the mat gets the whole height.
	if _top == null:
		return
	_set_full(_wants_full(land))
	if land:
		for n in [_top, _tabs, _trim]:
			_move(n, side)
		side.move_child(_top, status.get_index() + 1)
		side.move_child(_tabs, status.get_index() + 2)
		side.move_child(_trim, status.get_index() + 3)
	else:
		for n in [_top, _tabs, _trim]:
			_move(n, area)
		area.move_child(_top, 0)
		area.move_child(_tabs, 1)
		area.move_child(_trim, area.get_child_count() - 1)
	_layout_mat()


func _tab_of(key: String) -> int:
	return 0 if key.begins_with("straight:") else 1


func show_bet(key: String) -> void:
	## Opens the tab that holds this bet (the whole mat shows every bet).
	if _full:
		return
	if _tabs.index != _tab_of(key):
		_tabs.select(_tab_of(key))
		_layout_mat()


func go_word() -> String:
	return "spin"


func desk_board_max() -> Vector2:
	## A computer: the whole mat across, the wheel in the height above it.
	return FULL_MAX


const FULL_MAX := Vector2(1800, 1400)   # the table fills the stage
const FULL_MIN_W := 520.0   # the whole mat needs this (cells about 34 wide); else the tabs
const TABS_MAX := Vector2(880, 7.0 * ROW_MAX + 8.0 * GAP + 24.0)   # the tabbed mat: wide and low


func _wants_full(land: bool) -> bool:
	## The whole mat beside the rail, when the board gets the width for it
	## (the inspector open beside the game can leave it too little).
	if not Kit.desktop or not land or _stage == null:
		return false
	return _frame_w() - DESK_GAP - DESK_RAIL_W >= FULL_MIN_W


func desk_keys_text() -> String:
	## The rail's one line shows Space, I, M and Esc; the rest go in its
	## tooltip. The frame adds M and Esc (desk_keys_full), so not here.
	return "Space spin  ·  I rules  ·  Left/Right chip  ·  Backspace undo  ·  C clear  ·  R rebet or ×2"


func desk_key(code: Key) -> bool:
	## A computer: chips with Left and Right, the mat's halves with Tab,
	## Backspace undoes, C clears, R rebets (or doubles).
	match code:
		KEY_LEFT, KEY_RIGHT:
			var i := _denoms.find(_chip)
			var j := clampi(i + (1 if code == KEY_RIGHT else -1), 0, _denoms.size() - 1)
			if j != i and j < _chip_row.get_child_count():
				press_key(_chip_row.get_child(j) as BaseButton)
			return true
		KEY_TAB:
			if not _tabs.is_visible_in_tree():
				return false   # the whole mat shows: nothing to switch
			_tabs.select(1 - _tabs.index)
			_layout_mat()
			return true
		KEY_BACKSPACE:
			return press_key(_undo_b)
		KEY_C, KEY_DELETE:
			return press_key(_clear_b)
		KEY_R:
			if not _again_b.visible:
				_on_again()   # the main button is the Rebet: R puts the bets down
				return true
			return press_key(_again_b)
	return super(code)


func game_id() -> String:
	return "roulette"


func details_text(_extra := "") -> String:
	return super("One zero. Pays include your bet. With chips down, Rebet doubles them.")


func info_content() -> Control:
	return _info(not _full)   # the halves only where the mat has tabs (phones, a game in the inspector)


func _info(halves: bool) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var lines := ["Pick a chip, tap the table, spin."]
	if halves:
		lines.append("Numbers and Outside: the two halves.")
	lines.append("Rebet: your last bets again.")
	box.add_child(how_to(lines))
	var gap := Control.new()   # a small gap before the pays
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	box.add_child(_pays())
	return box


static func pays_x(type: String, arg) -> int:
	## What a bet pays per chip, bet included: 36 over the numbers it covers.
	return int(round(36.0 / float(maxi(1, RouletteMath.covered(type, arg).size()))))


func _pays() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	for p in [["A number", "straight", 7], ["Dozen or column", "dozen", 1], ["Red, black, odd, even", "red", null], ["1-18 or 19-36", "low", null]]:
		box.add_child(pay_line(p[0], "%d×" % pays_x(p[1], p[2])))
	return box


# ---- the mat ----------------------------------------------------------------

func _build_mat() -> void:
	## Every bet's cell; _layout_mat() places them once the width is known.
	_cell("straight:0", "0", green_tone(), 20, "straight", 0)
	for n in range(1, 37):
		var col: Color = red_tone() if RouletteMath.color(n) == "red" else UI.ROUL_BLACK
		_cell("straight:%d" % n, str(n), col, 20, "straight", n)
	for d in range(3):
		_cell("dozen:%d" % (d + 1), ["1-12", "13-24", "25-36"][d], UI.FELT, 13, "dozen", d + 1)
	for c in range(3):
		_cell("column:%d" % (c + 1), "Col %d" % (c + 1), UI.FELT, 13, "column", c + 1)
	var evens := [["low", "1-18", UI.FELT], ["even", "Even", UI.FELT], ["red", "Red", red_tone()],
		["black", "Black", UI.ROUL_BLACK], ["odd", "Odd", UI.FELT], ["high", "19-36", UI.FELT]]
	for e in evens:
		_cell(String(e[0]), String(e[1]), e[2], 13, String(e[0]), null)


var _cols := MAT_COLS
var _row_h := ROW_H
var _pad_y := 0.0   # a short tab (Outside) sits in the middle of the felt


func _grid_rect(c: int, r: int, wc := 1, hr := 1) -> Rect2:
	var cw := (_mat.size.x - GAP * float(_cols + 1)) / float(_cols)
	return Rect2(GAP + float(c) * (cw + GAP), _pad_y + GAP + float(r) * (_row_h + GAP),
		float(wc) * cw + float(wc - 1) * GAP, float(hr) * _row_h + float(hr - 1) * GAP)


func _set_grid(cols: int, rows: int) -> void:
	## Rows share the felt's height (48 to 64 px); the mat is never shorter
	## than 48 px rows, so a very short screen scrolls rather than squashes.
	_cols = cols
	var room := _mat_scroll.size.y
	_row_h = clampf((room - GAP * float(rows + 1)) / float(rows), ROW_H, ROW_MAX)
	var need := float(rows) * _row_h + float(rows + 1) * GAP
	_pad_y = maxf(0.0, floorf((room - need) * 0.5))
	if absf(_mat.custom_minimum_size.y - need) > 0.5:
		_mat.custom_minimum_size.y = need


func _layout_mat() -> void:
	## Numbers: six columns, 1-18 on the left (rows of three), 19-36 on the
	## right, so a column bet ("Col 1" = 1, 4, 7 ...) is the same column in
	## both blocks; zero across the top, or a tall cell on the left sideways.
	## Outside: dozens, columns, then the even-money bets in two rows of three.
	if _mat == null or _tabs == null or _mat.size.x < 60.0:
		return
	if _full:
		_layout_full()
		_mat.queue_redraw()
		return
	var nums := _tabs.index == 0
	for k in _cells.keys():
		(_cells[k] as Button).visible = (_tab_of(k) == 0) == nums
	if nums:
		var land := beside
		var x0 := 1 if land else 0
		var y0 := 0 if land else 1
		_set_grid(MAT_COLS + x0, 6 + y0)
		_put("straight:0", _grid_rect(0, 0, 1, 6) if land else _grid_rect(0, 0, MAT_COLS, 1))
		for n in range(1, 37):
			var half := 0 if n <= 18 else 1
			var m := n - 18 * half
			_put("straight:%d" % n, _grid_rect(x0 + (m - 1) % 3 + 3 * half, y0 + (m - 1) / 3))
	else:
		_set_grid(MAT_COLS, 4)
		for d in range(3):
			_put("dozen:%d" % (d + 1), _grid_rect(d * 2, 0, 2))
		for c in range(3):
			_put("column:%d" % (c + 1), _grid_rect(c * 2, 1, 2))
		var ev := ["low", "even", "odd", "red", "black", "high"]
		for i in range(ev.size()):
			_put(ev[i], _grid_rect((i % 3) * 2, 2 + i / 3, 2))
	_mat.queue_redraw()


func _put(key: String, r: Rect2) -> void:
	var b: Button = _cells[key]
	b.position = r.position
	b.size = r.size
	b.custom_minimum_size = r.size
	var m: ChipMark = _marks[key]
	m.z_index = 0
	m.size = Vector2(26, 26)
	m.home = Vector2(r.size.x - 28.0, r.size.y * 0.5 - 13.0)
	if r.size.y > 120.0:   # the tall zero: the chip sits under the number
		m.home = Vector2(r.size.x * 0.5 - 13.0, r.size.y * 0.5 + 18.0)
	elif _full:
		# The whole table: the chips sit in the cell's lower right, so the
		# printed number or word stays readable.
		var d := floorf(clampf(minf(r.size.x, r.size.y) * 0.44, 20.0, 34.0))
		m.size = Vector2(d, d)
		m.home = r.size - Vector2(d + 3.0, d + 5.0)
		m.z_index = 1
	m.stack = _full
	m.position = m.home


# ---- a computer: the whole table ---------------------------------------------------

static func red_tone() -> Color:
	## The red numbers. A computer takes the sun's own red, deepened toward
	## the ink, so the mat reads as Sol's and not a stock table.
	return UI.RED.lerp(UI.INK, 0.5) if Kit.desktop else UI.ROUL_RED


static func green_tone() -> Color:
	## Zero: a computer's a shade deeper, closer to the felt.
	return UI.ROUL_GREEN.lerp(UI.FELT, 0.35) if Kit.desktop else UI.ROUL_GREEN


func _build_wheel_slot() -> void:
	## The head of the table: the wheel in the middle (it spins here, never
	## over the mat), the number board on its right. The rack on its left is
	## drawn with the table (_draw_table).
	_wheel_slot = Control.new()
	_wheel_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wheel_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel_slot.visible = false
	_wheel_slot.resized.connect(_place_wheel)
	area.add_child(_wheel_slot)
	_hboard = NumberBoard.new(self)
	_wheel_slot.add_child(_hboard)


func _set_full(on: bool) -> void:
	## Moves the wheel between the phone's place (over the mat) and the head
	## of the whole table, and swaps the mat's look (cells or printed felt).
	if _wheel_slot == null or on == _full:
		return
	_full = on
	_clear_fx()
	_stage.cap = FULL_MAX if on else TABS_MAX
	_stage.queue_sort()
	_tabs.visible = not on
	_top.visible = not on
	_wheel_slot.visible = on
	if on:
		_move(_wheel, _wheel_slot)
		_wheel_slot.move_child(_wheel, 0)
		_wheel.custom_minimum_size = Vector2.ZERO
		_over.visible = false
		_board.size_flags_vertical = Control.SIZE_FILL
		_mat_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		_move(_wheel, _over)
		_wheel.visible = true
		_wheel.custom_minimum_size = Vector2(WHEEL_SIDE, WHEEL_SIDE)
		_wheel.size = Vector2(WHEEL_SIDE, WHEEL_SIDE)
		_wheel.position = (_over.size - _wheel.size) * 0.5
		_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_board.custom_minimum_size.y = 0.0
		_mat_panel.add_theme_stylebox_override("panel", UI.box(UI.FELT, 16, 0, 0))
	for k in _cells.keys():
		var b: Button = _cells[k]
		b.add_theme_font_size_override("font_size", int(b.get_meta("fs")))
		b.text = "" if on else String(b.get_meta("label"))   # the felt prints it
		_paint_cell(b, b.get_meta("bg"), _winners.has(k))
	_update_marks()
	_draw_history()
	_layout_mat()
	area.queue_redraw()
	_relayout_soon()


func _relayout_soon() -> void:
	## Lays the mat out again once the stage has sorted to its new size (a
	## switch comes mid-resize, before the felt has its new width).
	if not is_inside_tree():
		return   # not shown yet: the first layout sizes it
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(self) and is_inside_tree():
		_layout_mat()


func _rail_w() -> float:
	## The walnut rail round the whole table.
	return floorf(clampf(area.size.x * 0.02, 16.0, 30.0))


func _pad() -> float:
	## Felt between the rail and what sits on it.
	return floorf(clampf(area.size.x * 0.022, 14.0, 30.0))


func _place_wheel() -> void:
	## The head of the table: the wheel as big as the room allows (up to
	## WHEEL_MAX), centred; the number board on its right and the chip rack
	## on its left, each about a fifth of the width.
	if not _full or _wheel_slot == null:
		return
	var s := _wheel_slot.size
	if s.x < 10.0 or s.y < 10.0:
		return
	var inset := _rail_w() + _pad()
	var band := Rect2(Vector2(inset, _rail_w() + _pad() * 0.6), Vector2(s.x - inset * 2.0, s.y - _rail_w() - _pad() * 0.6 - 4.0))
	var side_w := floorf(clampf(band.size.x * 0.2, 130.0, 300.0))
	var gap := floorf(clampf(band.size.x * 0.03, 16.0, 48.0))
	var d := floorf(minf(minf(band.size.y, band.size.x - 2.0 * (side_w + gap)), WHEEL_MAX))
	_wheel.visible = d >= 120.0   # a very short window: the board alone
	if not _wheel.visible:
		d = 0.0
	var cx := band.position.x + band.size.x * 0.5
	_wheel.size = Vector2(d, d)
	_wheel.position = Vector2(floorf(cx - d * 0.5), floorf(band.position.y + (band.size.y - d) * 0.5))
	# The board: a tall lit panel, as high as the wheel (or the band).
	var bh := floorf(clampf(maxf(d, band.size.y * 0.8) * 0.8, 120.0, band.size.y))   # a little shorter than the wheel
	var bw := floorf(minf(side_w, bh * 0.62))
	var bx := band.end.x - bw if d <= 0.0 else floorf(minf(band.end.x - bw, cx + d * 0.5 + gap + (side_w - bw) * 0.5))
	_hboard.size = Vector2(bw, bh)
	_hboard.position = Vector2(bx, floorf(band.position.y + (band.size.y - bh) * 0.5))
	_hboard.queue_redraw()
	# The rack: a tray of chip tubes, mirrored on the left.
	var rw := floorf(minf(side_w, bh * 0.75))
	var rh := floorf(clampf(rw * 0.95, 90.0, bh))
	var rx := floorf(maxf(band.position.x, cx - d * 0.5 - gap - rw - (side_w - rw) * 0.5))
	_rack_rect = Rect2(_wheel_slot.position + Vector2(rx, band.position.y + (band.size.y - rh) * 0.5), Vector2(rw, rh))
	_wheel.queue_redraw()
	area.queue_redraw()


func _layout_full() -> void:
	## The whole mat: zero on the left down three rows; the numbers in twelve
	## columns of three (3 at the top, 1 at the bottom); each row's column bet
	## at its end; under them the dozens, then the six even bets. Where each
	## outside bet goes comes from the numbers it covers. The layout is printed
	## on the table's felt: the panel round it only keeps it off the rail.
	var inset := _rail_w() + _pad()
	var bottom := _rail_w() + _pad() * 0.8
	var mm := _mat_panel.get_theme_stylebox("panel") as StyleBoxEmpty
	if mm == null or absf(mm.content_margin_left - inset) > 0.5 or absf(mm.content_margin_bottom - bottom) > 0.5:
		mm = StyleBoxEmpty.new()
		mm.content_margin_left = inset
		mm.content_margin_right = inset
		mm.content_margin_top = 4.0
		mm.content_margin_bottom = bottom
		_mat_panel.add_theme_stylebox_override("panel", mm)
	var w := _mat.size.x
	var mw := minf(w, MAT_MAX_W)
	_ox = floorf((w - mw) * 0.5)
	var cw := (mw - GAP * float(FULL_COLS + 1)) / float(FULL_COLS)
	var rh := floorf(clampf(cw * 0.95, 36.0, 78.0))
	var oh := floorf(clampf(rh * 0.66, 30.0, 52.0))
	var need := 3.0 * rh + 2.0 * oh + 6.0 * GAP + 10.0
	var board_h := need + 4.0 + bottom
	if absf(_board.custom_minimum_size.y - board_h) > 0.5:
		_board.custom_minimum_size.y = board_h
		_mat.custom_minimum_size.y = need
	for k in _cells.keys():
		(_cells[k] as Button).visible = true
	var out_y := _full_y(3, rh)
	_put("straight:0", _full_rect(0, 0, _full_y(0, rh), 3.0 * rh + 2.0 * GAP, cw))
	for n in range(1, 37):
		var c := 1 + (n - 1) / 3
		_put("straight:%d" % n, _full_rect(c, c, _full_y(2 - (n - 1) % 3, rh), rh, cw))
	for c in range(1, 4):
		var first: int = RouletteMath.covered("column", c)[0]
		_put("column:%d" % c, _full_rect(FULL_COLS - 1, FULL_COLS - 1, _full_y(2 - (first - 1) % 3, rh), rh, cw))
	for d in range(1, 4):
		var nums: Array = RouletteMath.covered("dozen", d)
		_put("dozen:%d" % d, _full_rect(1 + (int(nums.min()) - 1) / 3, 1 + (int(nums.max()) - 1) / 3, out_y, oh, cw))
	var ev := ["low", "even", "red", "black", "odd", "high"]
	for i in ev.size():
		_put(ev[i], _full_rect(1 + 2 * i, 2 + 2 * i, out_y + oh + GAP, oh, cw))


var _ox := 0.0   # the whole mat's left edge in the felt (it is centred)


func _full_y(r: int, rh: float) -> float:
	return 5.0 + GAP + float(r) * (rh + GAP)


func _full_rect(c0: int, c1: int, y: float, h: float, cw: float) -> Rect2:
	## Columns c0 to c1 of the whole mat, at y, h high.
	var x0 := _ox + GAP + float(c0) * (cw + GAP)
	return Rect2(x0, y, _ox + GAP + float(c1) * (cw + GAP) + cw - x0, h)


func _cell(key: String, text: String, bg: Color, fsize: int, type: String, arg) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.clip_text = false
	b.add_theme_font_override("font", UI.SEMI)
	b.add_theme_font_size_override("font_size", fsize)
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # lets the mat scroll; a still tap still presses
	b.set_meta("bg", bg)
	b.set_meta("fs", fsize)
	b.set_meta("label", text)
	_paint_cell(b, bg, false)
	if Kit.desktop:
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND   # its tooltip: _tip_cells()
	b.pressed.connect(func(): _place(key, type, arg))
	_mat.add_child(b)
	_cells[key] = b
	var m := ChipMark.new()
	m.visible = false
	b.add_child(m)
	_marks[key] = m


func _paint_cell(b: Button, bg: Color, win: bool) -> void:
	if _full:
		# Printed on the felt (_draw_print): the button is only a light under
		# the mouse, and a brass edge on a winner.
		for st in ["normal", "hover", "pressed", "disabled"]:
			var a := {"normal": 0.0, "hover": 0.12, "pressed": 0.2, "disabled": 0.0}[st] as float
			var sb := UI.box(Color(UI.LAMP_WARM, a), 4)
			if win:
				sb.bg_color = Color(UI.BRASS_HI, 0.14 + a * 0.5)
				sb.border_color = UI.BRASS_HI
				sb.set_border_width_all(2)
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		return
	for st in ["normal", "hover", "pressed", "disabled"]:
		var fill := bg.lerp(UI.INK, 0.2) if st == "pressed" else bg
		if st == "hover" and Kit.desktop:
			fill = bg.lightened(0.12)   # a computer: the cell under the mouse lifts
		var sb := UI.box(fill, 8)
		sb.border_color = UI.GOLD if win else bg.lightened(0.18).lerp(UI.FELT_LINE, 0.5)
		sb.set_border_width_all(3 if win else 1)
		if not win:
			sb.border_color = bg.lightened(0.14)   # a lit edge; the shadow below lifts it off the felt
		sb.shadow_color = Color(UI.INK, 0.4)
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, 2)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, UI.TEXT)


func _tip_cells() -> void:
	## A computer: each cell's tooltip says what the chosen chip there pays,
	## the jackpot's share already taken (Game.casino_net: what is paid).
	if not Kit.desktop or _chip <= 0.0:
		return
	var sig := "%s|%s" % [_chip, Game.casino_max_win()]
	if sig == _tip_sig:
		return
	_tip_sig = sig
	for k in _cells.keys():
		var key := String(k)
		var b: Button = _cells[key]
		var type := key.get_slice(":", 0)
		var label := String(b.get_meta("label"))
		var what := ("Number %s" % label) if type == "straight" else label
		var back := Game.casino_net(_chip * float(pays_x(type, _arg_of(key))))
		b.tooltip_text = "%s · %s pays %s" % [what, Game.money_short(_chip), Game.money_short(back)]


# ---- a computer: the table's art -----------------------------------------------------

func _draw_table() -> void:
	## Under the whole table (area.draw): the walnut rail, the felt, a warm
	## downlight over the wheel and one over the layout, and the chip rack.
	if not _full:
		return
	var r := Rect2(Vector2.ZERO, area.size)
	if r.size.x < 200.0 or r.size.y < 200.0:
		return
	var rw := _rail_w()
	var rad := floorf(clampf(r.size.x * 0.035, 24.0, 56.0))
	CasinoDecor.wood_rail(area, r, rad, rw)
	var felt := r.grow(-rw)
	CasinoDecor.felt(area, felt, rad - rw)
	area.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(felt.grow(0.5), rad - rw + 0.5)), Color(UI.BRASS_LO, 0.9), 1.4, true)
	if _wheel.visible and _wheel.size.x > 0.0:
		var wc := _wheel_slot.position + _wheel.position + _wheel.size * 0.5
		CasinoDecor.light_pool(area, wc, _wheel.size.x * 0.75, 0.1)
	var mat_c := _board.position + _board.size * 0.5
	CasinoDecor.light_pool(area, mat_c, minf(_board.size.x * 0.5, 700.0), 0.06)
	_draw_rack()


func _draw_rack() -> void:
	## The dealer's chip rack: a walnut tray with a brass lip and tubes of
	## chips standing on their edges, each tube rounded like a cylinder.
	var rr := _rack_rect
	if rr.size.x < 60.0 or rr.size.y < 60.0:
		return
	var rad := 10.0
	area.draw_colored_polygon(UI.rounded_rect_poly(rr.grow(3.0), rad + 3.0), Color(UI.INK, 0.35))   # its shadow on the felt
	CasinoDecor.wood_rail(area, rr, rad, 8.0)
	var inner := rr.grow(-8.0)
	area.draw_colored_polygon(UI.rounded_rect_poly(inner, rad - 6.0), UI.WALNUT_DARK.darkened(0.45))
	var n := 5
	var gap := 5.0
	var th := (inner.size.y - gap * float(n + 1)) / float(n)
	for i in n:
		var tube := Rect2(inner.position + Vector2(gap, gap + float(i) * (th + gap)), Vector2(inner.size.x - gap * 2.0, th))
		var tier := 1 + (n - 1 - i) % (UI.CHIP_COL.size() - 1)   # every colour but the white
		var col: Color = UI.CHIP_COL[tier]
		area.draw_colored_polygon(UI.rounded_rect_poly(tube, th * 0.5), Color(UI.INK, 0.7))   # the empty groove
		var fill := tube.size.x * (0.6 + 0.35 * float((i * 3) % 4) / 3.0)   # not every tube full
		var cw := clampf(th * 0.3, 5.0, 10.0)
		var x := tube.position.x + 1.0
		var k := 0
		while x + cw <= tube.position.x + fill:
			var c := Rect2(Vector2(x, tube.position.y + 1.0), Vector2(cw - 1.0, th - 2.0))
			area.draw_rect(c, col.darkened(0.1 if k % 2 == 0 else 0.0))
			if k % 2 == 0:   # an inlay spot on every other edge
				area.draw_rect(Rect2(c.position + Vector2(0, c.size.y * 0.4), Vector2(c.size.x, c.size.y * 0.2)), Color(UI.IVORY, 0.75))
			x += cw
			k += 1
		# Round: light along the top of the tube, shade along the bottom.
		var lit := Rect2(tube.position + Vector2(0, 1), Vector2(x - tube.position.x, th * 0.22))
		var dark := Rect2(tube.position + Vector2(0, th * 0.7), Vector2(x - tube.position.x, th * 0.3 - 1.0))
		area.draw_rect(lit, Color(UI.BRASS_GLINT, 0.22))
		area.draw_rect(dark, Color(UI.INK, 0.4))
	CasinoDecor.brass_rect(area, rr.grow(-5.0), rad - 4.0, 2.0)


func _draw_print() -> void:
	## The layout printed on the felt (_mat.draw on a computer): cream ink
	## round every box, the numbers on red and black, zero a pointed green
	## end, words in the big type, red and black as diamonds, and the dolly
	## on the last winning number. The cells over it are clear buttons.
	var ink: Color = UI.FELT_INK
	var all := Rect2()
	var first := true
	for k in _cells.keys():
		var r := (_cells[k] as Control).get_rect()
		all = r if first else all.merge(r)
		first = false
	if all.size.x < 40.0:
		return
	var f: Font = UI.DISPLAY
	var nfs := int(clampf((_cells["straight:1"] as Control).size.y * 0.42, 15.0, 34.0))
	var ofs := int(clampf((_cells["red"] as Control).size.y * 0.42, 13.0, 24.0))
	for k in _cells.keys():
		var b: Control = _cells[k]
		var r := b.get_rect()
		var line := r.grow(GAP * 0.5)
		var key := String(k)
		if key == "straight:0":
			# Zero: a long box with a pointed end, green.
			var tip := Vector2(line.position.x - minf(18.0, line.size.x * 0.35), line.get_center().y)
			var pts := PackedVector2Array([Vector2(line.position.x + line.size.x, line.position.y), line.end, Vector2(line.position.x, line.end.y), tip, line.position])
			var fill := PackedVector2Array([Vector2(r.end.x - 3.0, r.position.y + 3.0), r.end - Vector2(3, 3), Vector2(r.position.x + 1.0, r.end.y - 3.0), tip + Vector2(5, 0), r.position + Vector2(1, 3)])
			_mat.draw_colored_polygon(fill, Color(green_tone(), 0.95))
			_mat.draw_polyline(CasinoDecor.closed(pts), ink, 1.5, true)
			_print_text(f, "0", r, nfs + 4, UI.IVORY)
			continue
		_mat.draw_polyline(CasinoDecor.closed(UI.rect_poly(line)), ink, 1.5, true)
		if key.begins_with("straight:"):
			var n := int(key.get_slice(":", 1))
			var col: Color = red_tone() if RouletteMath.color(n) == "red" else UI.ROUL_BLACK
			_mat.draw_colored_polygon(UI.rounded_rect_poly(r.grow(-3.0), 4.0), Color(col, 0.92))
			_mat.draw_polyline(_top_line(r.grow(-3.0)), Color(UI.IVORY, 0.12), 1.0, true)
			_print_text(f, str(n), r, nfs, UI.IVORY)
		elif key == "red" or key == "black":
			# Red and black as diamonds, the way a real felt prints them.
			var c := r.get_center()
			var hw := minf(r.size.x * 0.3, r.size.y * 0.75)
			var hh := r.size.y * 0.3
			var dia := PackedVector2Array([c + Vector2(-hw, 0), c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh)])
			_mat.draw_colored_polygon(dia, red_tone() if key == "red" else UI.ROUL_BLACK)
			_mat.draw_polyline(CasinoDecor.closed(dia), ink, 1.2, true)
		elif key.begins_with("column:"):
			_print_text(UI.SEMI, "%d×" % pays_x("column", 1), r, ofs, ink)
		else:
			_print_text(f, String(b.get_meta("label")).to_upper(), r, ofs, ink)
	if _dolly >= 0 and _cells.has("straight:%d" % _dolly):
		_draw_dolly((_cells["straight:%d" % _dolly] as Control).get_rect())


func _print_text(f: Font, t: String, r: Rect2, fs: int, col: Color) -> void:
	var asc := f.get_ascent(fs) - f.get_descent(fs) * 0.2
	_mat.draw_string(f, Vector2(r.position.x, r.get_center().y + asc * 0.42), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


static func _top_line(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([Vector2(r.position.x + 4.0, r.position.y + 0.5), Vector2(r.end.x - 4.0, r.position.y + 0.5)])


func _draw_dolly(r: Rect2) -> void:
	## The dealer's marker on the winning number: a short brass cylinder with
	## a clear cap, small in the cell's top right corner (the number stays
	## readable; the chips sit lower right).
	var d := clampf(minf(r.size.x, r.size.y) * 0.13, 4.5, 8.5)
	var c := Vector2(r.end.x - d - 4.0, r.position.y + d + 4.0)
	_mat.draw_circle(c + Vector2(d * 0.15, d * 0.35), d * 1.05, Color(UI.INK, 0.5))
	CasinoDecor.brass_ring(_mat, c, d * 0.55, d)
	_mat.draw_circle(c, d * 0.55, Color(UI.IVORY, 0.85))
	_mat.draw_circle(c + Vector2(-d * 0.2, -d * 0.2), d * 0.2, Color(UI.BRASS_GLINT, 0.9))


func _table_total() -> float:
	return bets_total(_bets)


func _bets_list() -> Array:
	var out: Array = []
	for k in _bets.keys():
		out.append(_bets[k])
	return out


func _place(key: String, type: String, arg) -> void:
	if _spinning:
		return
	var b: Button = _cells[key]
	var total := _table_total()
	var mx := Game.casino_max_bet()
	if total + _chip > mx + 0.001:
		Kit.toast("That's all your chips")
		Motion.shake(b)
		return
	if total + _chip > Game.chips() + 0.001:
		Kit.toast("Not enough chips · tap Buy")
		Motion.shake(b)
		return
	_clear_winners()
	_undo.append(_bets.duplicate(true))
	var fresh := not _bets.has(key)
	if fresh:
		_bets[key] = {"type": type, "arg": arg, "amount": 0.0}
	_bets[key]["amount"] = float(_bets[key]["amount"]) + _chip
	Kit.haptic("selection")
	_update_marks()
	if _full:
		_slide_chip(key, fresh)   # the chip slides from your stack (its own sound)
	else:
		Kit.sound("chip")
	refresh()


func _slide_chip(key: String, fresh: bool) -> void:
	## A computer: a new bet's chip slides out of the chosen chip in the rail
	## (a copy on the unclipped layer; the real one shows as it lands);
	## another chip on a bet drops onto its stack.
	var m: ChipMark = _marks[key]
	m.position = m.home
	var src: Control = null
	for o in _chip_row.get_children():
		if o is ChipButton and (o as ChipButton).selected:
			src = o
	if not fresh or src == null or Motion.reduced():   # reduced-checked (chip_slide just places it)
		m.position = m.home - Vector2(0, 10)
		CasinoDecor.chip_slide(m, m.home, 0.0, "chip" if fresh else "chip_stack")
		return
	var g := FlyChip.new(_chip, m.size.x * 0.5)
	g.single = true
	g.position = src.get_global_rect().get_center() - _fx.global_position - g.size * 0.5
	_fx.add_child(g)
	m.modulate.a = 0.0
	CasinoDecor.chip_slide(g, m.global_position - _fx.global_position, 0.0, "chip")
	var gen := _fx_gen
	_after(Motion.d(0.33), func():
		if gen == _fx_gen:
			m.modulate.a = 1.0
			g.queue_free())


func _update_marks() -> void:
	var on := [0.0, 0.0]
	for k in _marks.keys():
		var m: ChipMark = _marks[k]
		var amt := float(_bets[k]["amount"]) if _bets.has(k) else 0.0
		m.visible = amt > 0.0
		m.set_amount(amt)
		on[_tab_of(k)] += amt
	# Each tab says what's on it, so chips on the other half are never forgotten.
	var names := ["Numbers", "Outside"]
	for i in 2:
		var b: Button = _tabs._buttons[i]
		b.text = names[i] + ((" · " + Game.money_short(on[i])) if on[i] > 0.0 else "")


func _clear_winners() -> void:
	for k in _winners:
		if _cells.has(k):
			var b: Button = _cells[k]
			_paint_cell(b, b.get_meta("bg"), false)
	_winners = []
	_clear_fx()
	if _dolly >= 0:
		_dolly = -1   # the dealer lifts the dolly: bets are open again
		_mat.queue_redraw()


func _clear_fx() -> void:
	## Ends the sweep and the pay fan at once (a new bet, a spin, a resize).
	_fx_gen += 1   # late sounds and reveals of the old fx do nothing
	_fx_until = 0
	for k in _marks.keys():
		(_marks[k] as Control).modulate.a = 1.0
	if _fx == null:
		return
	for ch in _fx.get_children():
		ch.queue_free()


func _on_undo() -> void:
	if _spinning or _undo.is_empty():
		Motion.shake(_undo_b)
		return
	Kit.tick()
	_bets = _undo.pop_back()
	_update_marks()
	refresh()


func _on_clear() -> void:
	if _spinning or _bets.is_empty():
		Motion.shake(_clear_b)
		return
	Kit.tick()
	_undo.append(_bets.duplicate(true))
	_bets = {}
	_update_marks()
	refresh()


func _on_again() -> void:
	## Rebet the last spin's bets on an empty table, or double what's there.
	## Rebet turns into ×2 under the finger: a double tap only rebets.
	if _spinning or Time.get_ticks_msec() < _again_until:
		return
	var next := again_bets(_bets, _last_bets, _again_b)
	if next.is_empty():
		return
	Kit.tick()
	_again_until = Time.get_ticks_msec() + TAP_HOLD_MS   # its own hold: Spin right after stays quick
	_clear_winners()
	_undo.append(_bets.duplicate(true))
	_bets = next
	_update_marks()
	refresh()


func is_busy() -> bool:
	## From the spin until the ball rests and the chips have moved, so the
	## rail never tells the result before the table does.
	return _spinning or Time.get_ticks_msec() < _fx_until


func _rebet_total() -> float:
	## A computer with an empty table: the last spin's bets again, if they can go down now.
	return rebet_total(_bets, _last_bets, _spinning)


func _on_spin() -> void:
	if _spinning:
		# A computer: Space or a click mid-spin puts the ball in its pocket.
		if Kit.desktop and _wheel.skip():
			hold_taps(TAP_HOLD_MS * 2)   # the same key again never starts a paid spin
		return
	if _table_total() <= 0.0 and _rebet_total() > 0.0:
		_on_again()   # the last bets back (its own checks), then spin them
	var total := _table_total()
	if total <= 0.0:
		Kit.toast("Place a bet first")
		Motion.shake(_spin_b)
		return
	if total > Game.chips() + 0.001:
		Kit.toast("Not enough chips · tap Buy")
		Motion.shake(_spin_b)
		return
	var before := Game.chips()
	# Take the bet and pay the result now (both saved), then show it.
	if not Game.casino_stake(total):
		Kit.toast("That's all your chips")
		Motion.shake(_spin_b)
		return
	var n := _math.spin()
	var paid := Game.casino_pay(RouletteMath.settle(_bets_list(), n))
	GameLog.info("casino", "Roulette %d: bet %s, back %s" % [n, Game.money(total), Game.money(paid)])
	_last_bets = _bets.duplicate(true)
	_shown_chips = before - total
	_spinning = true
	_clear_winners()
	hold_taps()
	Kit.haptic("medium")
	status.clear_win()
	_win_l.text = "No more bets"
	_win_l.add_theme_color_override("font_color", UI.SUB)
	_show_wheel(true)
	refresh()
	_wheel.spin_to(n, func(): _finish(n, paid, total))


func _show_wheel(on: bool) -> void:
	## The wheel rises over the mat for the spin and fades after the result.
	if _hide_t and _hide_t.is_valid():
		_hide_t.kill()
	if Motion.reduced() or _full:   # the whole mat: the wheel stands above it, never over it
		_over.visible = false
		return
	if on:
		_over.visible = true
		_over.modulate.a = 0.0
		_over.queue_redraw()
		_hide_t = create_tween()
		_hide_t.tween_property(_over, "modulate:a", 1.0, 0.2)
		return
	_hide_t = create_tween()
	_hide_t.tween_interval(1.1)
	_hide_t.tween_property(_over, "modulate:a", 0.0, 0.3)
	_hide_t.tween_callback(func(): _over.visible = false)


func _finish(n: int, paid: float, total: float) -> void:
	if not is_instance_valid(self):
		return
	_spinning = false
	hold_taps()   # a late tap on Spin mustn't land on Rebet's twin or a new spin
	_shown_chips = -1.0
	_history.push_front(n)
	if _history.size() > HISTORY:
		_history.resize(HISTORY)
	_show_wheel(false)
	# Winning bets get a gold edge until the next chip goes down.
	_winners = []
	var losers: Array = []
	for k in _bets.keys():
		var bt: Dictionary = _bets[k]
		if RouletteMath.payout(String(bt["type"]), bt["arg"], n) > 0.0:
			_winners.append(k)
		else:
			losers.append(k)
	if _full:
		_sweep_and_pay(losers, _winners.duplicate(), n)
		_dolly = n
		_mat.queue_redraw()
	if not _winners.has("straight:%d" % n):
		_winners.append("straight:%d" % n)
	for k in _winners:
		if _cells.has(k):
			var b: Button = _cells[k]
			_paint_cell(b, b.get_meta("bg"), true)
	_bets = {}
	_undo = []
	_update_marks()
	# Stay on this tab if a bet on it won; otherwise show the number.
	var here := false
	for k in _winners:
		if _tab_of(k) == _tabs.index and k != "straight:%d" % n:
			here = true
	if not here:
		show_bet("straight:%d" % n)
	var col := RouletteMath.color(n)
	var said := "%d %s" % [n, col] if n != 0 else "Zero"
	if Game.jackpot_pending() > 0.0:   # win_fx pays it just below
		_win_l.text = said + ", jackpot"
		_win_l.add_theme_color_override("font_color", UI.GOLD)
	elif paid > total + 0.001:
		_win_l.text = said + ", you win"
		_win_l.add_theme_color_override("font_color", UI.GOLD)
	elif paid > 0.0:
		_win_l.text = said + ", some back"
		_win_l.add_theme_color_override("font_color", UI.TEXT)
	else:
		_win_l.text = said + ", no win"
		_win_l.add_theme_color_override("font_color", UI.SUB)
	var at := _wheel.get_global_rect().get_center() if _wheel.is_visible_in_tree() else Vector2.INF
	if is_real_win(paid, total) and paid < total * 10.0 and Game.jackpot_pending() <= 0.0:
		Kit.sound("win_small")   # a big win gets win_fx's fanfare instead
	if paid > 0.0 and not _full:
		Kit.sound("chip_pay")    # a computer's pay fan plays it as the chips land
	win_fx(paid, total, 10.0, at)
	_draw_history()
	refresh()


func _pocket_col(n: int) -> Color:
	match RouletteMath.color(n):
		"red": return red_tone()
		"black": return UI.ROUL_BLACK
	return green_tone()


func _draw_history() -> void:
	## The last numbers, newest first and a little bigger (as many as fit). A
	## computer's table shows them on its number board instead.
	for ch in _hist_box.get_children():
		ch.queue_free()
	if _hboard != null:
		_hboard.queue_redraw()
	for i in range(0, mini(_history.size(), 6)):
		var n: int = _history[i]
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(32, 28) if i == 0 else Vector2(26, 22)
		p.add_theme_stylebox_override("panel", UI.box(_pocket_col(n), 12))
		var l := UI.label(str(n), UI.FS_CAPTION, UI.TEXT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(l)
		_hist_box.add_child(p)


func _sweep_and_pay(losers: Array, winners: Array, n: int) -> void:
	## A computer, after the ball settles: copies of the chips play it out
	## while the real table is already clear for the next bet. Losing chips
	## slide to the rack and fade; a winning stack stays and a short fan of
	## chips slides out of the rack to it. Clicks pass through; the next bet
	## or spin ends it (_clear_fx). Less motion: the chips simply go.
	_clear_fx()
	if Motion.reduced():   # reduced-checked
		if not winners.is_empty():
			Kit.sound("chip_pay")
		return
	var rack := area.global_position + _rack_rect.get_center() - _fx.global_position
	var swept := false
	for k in losers + winners:
		var m: ChipMark = _marks[k]
		if not m.visible:
			continue
		var g := FlyChip.new(m.amount, m.size.x * 0.5)
		g.position = m.global_position - _fx.global_position
		_fx.add_child(g)
		if losers.has(k):
			swept = true
			var t := g.create_tween().set_parallel(true)
			t.tween_property(g, "position", rack - g.size * 0.5, Motion.d(0.5)).set_delay(Motion.d(0.35)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_property(g, "modulate:a", 0.0, Motion.d(0.2)).set_delay(Motion.d(0.65))
			t.chain().tween_callback(g.queue_free)
			continue
		# A winner: its stack stays lit, the pay fans in beside it.
		g.won = true
		var x := RouletteMath.payout(String(k.get_slice(":", 0)), _arg_of(k), n)
		var fan := clampi(int(round(sqrt(x))) + 1, 2, 6)
		for i in fan:
			var c := FlyChip.new(m.amount, m.size.x * 0.5)
			c.position = rack - c.size * 0.5
			c.modulate.a = 0.0   # still in the rack until its turn
			_fx.add_child(c)
			var to := g.position + Vector2(-(float(i) + 1.0) * m.size.x * 0.42, -float(i % 2) * 3.0)
			CasinoDecor.chip_slide(c, to, Motion.d(0.55 + float(i) * 0.04), "")
			c.create_tween().tween_property(c, "modulate:a", 1.0, Motion.d(0.06)).set_delay(Motion.d(0.55 + float(i) * 0.04))
	var gen := _fx_gen
	_fx_until = Time.get_ticks_msec() + int(Motion.d(1.2) * 1000.0)   # the last pay chip has landed
	if swept:
		_after(Motion.d(0.4), func():
			if gen == _fx_gen:
				Kit.sound("chip"))
	if not winners.is_empty():
		_after(Motion.d(0.75), func():
			if gen == _fx_gen:
				Kit.sound("chip_pay"))
	# Everything on the felt fades after a moment.
	var keep := _fx.get_children()
	_after(Motion.d(2.2), func():
		if gen != _fx_gen:
			return
		for c in keep:
			if is_instance_valid(c):
				var t := (c as Control).create_tween()
				t.tween_property(c, "modulate:a", 0.0, Motion.d(0.3))
				t.tween_callback((c as Node).queue_free))


func _arg_of(key: String):
	## A bet key's argument: "straight:17" is 17, "dozen:2" is 2, "red" none.
	return int(key.get_slice(":", 1)) if key.contains(":") else null


func _after(s: float, call: Callable) -> void:
	## Runs call after s seconds if this page is still here.
	get_tree().create_timer(s).timeout.connect(func():
		if is_instance_valid(self) and is_inside_tree():
			call.call())


# ---- chips --------------------------------------------------------------------

func _rebuild_chips() -> void:
	var d := CasinoGame.denoms(Game.casino_ref_bet())
	if d == _denoms:
		return
	_denoms = d
	_chip = fill_chip_row(_chip_row, _denoms, _chip, "roulette_chip", "", func(v: float):
		_chip = v
		_tip_cells())


func refresh() -> void:
	if _spin_b == null:
		return
	_rebuild_chips()
	var shown := _shown_chips if _shown_chips >= 0.0 else Game.chips()
	status.set_chips(shown)
	_again_b.text = "Rebet" if _bets.is_empty() else "×2"
	var total := _table_total()
	var again := _rebet_total() if total <= 0.0 else 0.0
	if _spinning:
		_spin_b.text = "Spinning"
	elif again > 0.0:
		_spin_b.text = "Rebet · " + Game.money_short(again)
	else:
		_spin_b.text = "Spin · " + Game.money_short(total) if total > 0.0 else "Place a bet to spin"
	set_go(_spin_b, not _spinning and (total > 0.0 or again > 0.0))
	# A computer: while the main button says "Rebet · £X" it is the one
	# Rebet on screen (R still rebets, see desk_key).
	_again_b.visible = not (Kit.desktop and again > 0.0 and not _spinning)
	_tip_cells()
	for b in [_undo_b, _clear_b, _again_b]:
		(b as Control).modulate.a = 0.4 if _spinning else 1.0


# ---- pieces ---------------------------------------------------------------------


class ChipMark extends Control:
	## The chips sitting on a bet, showing how much is on it. On a computer's
	## table a short stack (more chips for more on it).
	var amount := 0.0
	var tier := 0
	var home := Vector2.ZERO   # where it sits in its cell (a slide ends here)
	var stack := false

	func _init() -> void:
		size = Vector2(26, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_amount(a: float) -> void:
		amount = a
		tier = CasinoGame.chip_tier(a)
		queue_redraw()

	func _draw() -> void:
		if amount <= 0.0:
			return
		var c := size * 0.5
		var r := size.x * 0.5   # 13 (a smaller one on a computer's whole mat)
		if stack:
			var ds := CasinoGame.denoms(Game.casino_ref_bet())
			var unit := float(ds[mini(tier, ds.size() - 1)]) if not ds.is_empty() else amount
			CasinoGame.draw_chip_stack(self, c, r, tier, CasinoGame.chip_text(amount), clampi(int(amount / maxf(unit, 0.01)), 1, 4))
			return
		draw_circle(c + Vector2(0, 3), r, Color(UI.INK, 0.5))
		CasinoGame.draw_chip(self, c, r, tier, CasinoGame.chip_text(amount))


class FlyChip extends Control:
	## A copy of a stack for the sweep and the pay fan: art only, never a click.
	var amount := 0.0
	var tier := 0
	var won := false
	var single := false   # one chip in flight, not a stack
	var r := 13.0

	func _init(a: float, rad: float) -> void:
		amount = a
		tier = CasinoGame.chip_tier(a)
		r = rad
		size = Vector2(rad, rad) * 2.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		if won:
			draw_circle(c, r + 3.0, Color(UI.BRASS_HI, 0.9))
		if single:
			draw_circle(c + Vector2(r * 0.2, r * 0.5), r, Color(UI.INK, 0.35))   # lifted: a softer, longer shadow
			CasinoGame.draw_chip(self, c, r, tier, CasinoGame.chip_text(amount))
			return
		CasinoGame.draw_chip_stack(self, c, r, tier, CasinoGame.chip_text(amount), 2)


class NumberBoard extends Control:
	## The lit board beside the wheel, as on a real table: the last number
	## big in its pocket's colour, what it meant, then the numbers before it
	## in three lanes (black left, zero in the middle, red right).
	var page: RoulettePage

	func _init(p: RoulettePage) -> void:
		page = p
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 60.0 or r.size.y < 100.0:
			return
		CasinoDecor.wood_rail(self, r, 12.0, 8.0)
		var g := r.grow(-8.0)
		draw_colored_polygon(UI.rounded_rect_poly(g, 5.0), UI.VIGNETTE)
		CasinoDecor.brass_rect(self, g, 5.0, 2.0)
		var inner := g.grow(-10.0)
		var hist: Array = page._history
		var top_h := floorf(inner.size.y * 0.34)
		var cc := Vector2(inner.get_center().x, inner.position.y + top_h * 0.5)
		var rad := floorf(minf(inner.size.x * 0.34, top_h * 0.44))
		var f: Font = UI.DISPLAY
		if hist.is_empty():
			CasinoDecor.brass_ring(self, cc, rad - 2.0, rad + 1.0)
			draw_circle(cc, rad - 2.0, UI.FELT_EDGE)
			CasinoGame.draw_ball(self, cc, maxf(4.0, rad * 0.16), UI.IVORY)
		else:
			var n: int = hist[0]
			var col := page._pocket_col(n)
			draw_circle(cc, rad + 8.0, Color(col.lightened(0.3), 0.12))   # the lit glass round it
			CasinoDecor.brass_ring(self, cc, rad - 2.0, rad + 1.0)
			draw_circle(cc, rad - 2.0, col)
			var fs := int(rad * 1.05)
			draw_string(f, Vector2(cc.x - rad, cc.y + float(fs) * 0.36), str(n), HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0, fs, UI.IVORY)
		# What it meant (or the croupier's call), in one short line.
		var say := page._win_l.text
		var sc := page._win_l.get_theme_color("font_color")
		var sfs := int(clampf(inner.size.x * 0.09, 12.0, 19.0))
		while sfs > 10 and UI.SEMI.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x > inner.size.x:
			sfs -= 1
		var y := inner.position.y + top_h + float(sfs) * 1.1
		draw_string(UI.SEMI, Vector2(inner.position.x, y), say, HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, sfs, sc)
		y += float(sfs) * 0.9
		draw_line(Vector2(inner.position.x + 6.0, y), Vector2(inner.end.x - 6.0, y), Color(UI.BRASS_LO, 0.9), 1.0)
		y += 8.0
		# The numbers before it, newest at the top: a scoreboard of the last
		# ones (HISTORY in all), its rows ruled before any spin.
		var lane := inner.size.x / 3.0
		var rows := RoulettePage.HISTORY - 1
		var row_h := floorf(clampf((inner.end.y - y - 14.0) / float(rows), 14.0, 30.0))
		var nfs := int(row_h * 0.62)
		# Lane marks: which colour runs down each lane, faint in the glass.
		for k in 3:
			var lc: Color = [UI.ROUL_BLACK, RoulettePage.green_tone(), RoulettePage.red_tone()][k]
			var lx := inner.position.x + lane * (float(k) + 0.5)
			draw_circle(Vector2(lx, y + 4.0), 3.5, lc)
			draw_arc(Vector2(lx, y + 4.0), 3.5, 0.0, TAU, 12, Color(UI.IVORY, 0.3), 1.0, true)
		y += 14.0
		for i in rows:
			var ry := y + float(i + 1) * row_h - 2.0
			if ry > inner.end.y:
				break
			draw_line(Vector2(inner.position.x + 6.0, ry), Vector2(inner.end.x - 6.0, ry), Color(UI.IVORY, 0.06), 1.0)
		for i in range(1, hist.size()):
			if y + row_h > inner.end.y + 0.5:
				break
			var n: int = hist[i]
			var k := 1 if n == 0 else (2 if RouletteMath.color(n) == "red" else 0)
			var pr := Rect2(Vector2(inner.position.x + lane * float(k) + lane * 0.12, y), Vector2(lane * 0.76, row_h - 4.0))
			var a := clampf(1.0 - float(i - 1) * 0.06, 0.45, 1.0)   # older numbers dim a little
			draw_colored_polygon(UI.rounded_rect_poly(pr, pr.size.y * 0.5), Color(page._pocket_col(n), a))
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(pr, pr.size.y * 0.5)), Color(UI.IVORY, 0.3 * a), 1.0, true)
			draw_string(f, Vector2(pr.position.x, pr.get_center().y + float(nfs) * 0.36), str(n), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, nfs, Color(UI.IVORY, a))
			y += row_h


class WheelView extends Control:
	## The wheel in real European order, in layers so a spin redraws only the
	## ball: the bowl (still), the rotor (pockets, frets, numbers; turned by
	## its rotation), the still brass rings and cone, the turret's arms
	## (turned) and the ball. spin_to() turns the rotor one way and runs the
	## ball the other along the track; it spirals down, knocks a diamond,
	## hops a few frets and rests in the pocket the maths already chose.
	const TRACK := 0.875      # radii as a share of the wheel's radius
	const DEFLECT := 0.79
	const RIM_IN := 0.735     # the rotor's edge
	const NUM_IN := 0.6
	const POCKET_IN := 0.47
	const POCKET := 0.535     # the ball at rest
	const LEN := 4.7          # seconds (the tests wait 5.4 s for the result)
	const U_DROP := 0.5       # leaves the track
	const U_HIT := 0.6        # knocks a diamond
	const U_CATCH := 0.7      # lands among the pockets
	const HOPS := 3           # frets it hops before it rests
	const HOP_LEN := [0.3, 0.26, 0.2]   # shares of the time after the catch
	const PW := TAU / 37.0    # one pocket
	const LIGHT := -PI * 0.75 # lit from the top left, like all the brass

	var wheel_ang := 0.0
	var ball_ang := 0.0
	var ball_r := POCKET      # 0 = no ball shown, else a share of the radius
	var _t := 0.0
	var _w0 := 0.0
	var _w_total := 0.0
	var _b0 := 0.0
	var _b_total := 0.0
	var _pocket := 0.0
	var _done: Callable
	var _running := false
	var _whirr: AudioStreamPlayer   # the wheel's run: Sfx's looping player (P10), quieter as it slows
	var _ticks := 0
	var _trail := 0.0         # the ball's last step, for its blur
	var _rotor := Control.new()
	var _fixed := Control.new()
	var _arms := Control.new()
	var _ball := Control.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)
		for l in [_rotor, _fixed, _arms, _ball]:
			(l as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)
		_rotor.draw.connect(_draw_rotor)
		_fixed.draw.connect(_draw_fixed)
		_arms.draw.connect(_draw_arms)
		_ball.draw.connect(_draw_ball)
		resized.connect(_fit)

	func _notification(what: int) -> void:
		## A size set before the wheel is on screen sends no resized signal.
		if what == NOTIFICATION_READY or what == NOTIFICATION_ENTER_TREE:
			_fit()
		elif what == NOTIFICATION_EXIT_TREE:
			_whirr_level(0.0)

	func _whirr_level(a: float) -> void:
		## The run's loop at a (0 stops it). Sfx's loop follows the volume,
		## the casino's mute, focus and you being away; a scales it.
		if a <= 0.0 or Kit.sfx == null:
			if _whirr != null and Kit.sfx != null:
				Kit.sfx.loop_stop(_whirr)
			_whirr = null
			return
		if _whirr == null or not is_instance_valid(_whirr):
			_whirr = Kit.sfx.loop_player("wheel_spin")
			if _whirr == null:
				return
		Kit.sfx.loop_gain(_whirr, a)

	func skip() -> bool:
		## Space or a click mid-spin: the ball is in its pocket now (true if
		## a spin was running). The result was decided before it started.
		if not _running:
			return false
		_t = LEN
		_process(0.0)
		return true

	func _fit() -> void:
		for l in [_rotor, _fixed, _arms, _ball]:
			var c := l as Control
			c.position = Vector2.ZERO
			c.size = size
			c.pivot_offset = size * 0.5
			c.queue_redraw()
		_sync()

	func _sync() -> void:
		if _rotor.size != size:
			_fit()
			return
		_rotor.rotation = wheel_ang
		_arms.rotation = wheel_ang
		_ball.queue_redraw()

	static func pocket_ang(i: int) -> float:
		return TAU * float(i) / 37.0

	func _wheel_at(u: float) -> float:
		return _w0 + _w_total * (1.0 - pow(1.0 - u, 2.0))

	func spin_to(n: int, done: Callable) -> void:
		var idx := RouletteMath.pocket_index(n)
		_done = done
		_pocket = pocket_ang(idx)
		_w0 = wheel_ang
		_w_total = TAU * (1.1 + randf() * 0.5)
		if Motion.reduced():   # reduced-checked: the ball is simply in its pocket
			wheel_ang = _w0 + _w_total
			ball_ang = wheel_ang + _pocket
			ball_r = POCKET
			_sync()
			Kit.sound("ball_drop")
			_done.call()
			return
		# Planned backwards: where it must be when it lands among the pockets
		# (a few frets short of its own), then four or five turns before that
		# against the rotor, slowing all the way.
		var b_catch := _wheel_at(U_CATCH) + _pocket + float(HOPS) * PW
		_b0 = ball_ang
		_b_total = _b0 - b_catch
		while _b_total < TAU * 4.5:
			_b_total += TAU
		while _b_total > TAU * 5.5:
			_b_total -= TAU
		_t = 0.0
		_ticks = 0
		_trail = 0.0
		ball_r = TRACK
		_running = true
		set_process(true)

	func _process(delta: float) -> void:
		if not _running:
			set_process(false)
			return
		_t = minf(LEN, _t + delta)
		var u := _t / LEN
		var before := ball_ang
		wheel_ang = _wheel_at(u)
		if u < U_CATCH:
			var x := u / U_CATCH
			ball_ang = _b0 - _b_total * (1.0 - pow(1.0 - x, 2.0))
			if u < U_DROP:
				ball_r = TRACK
			elif u < U_HIT:
				ball_r = lerpf(TRACK, DEFLECT, smoothstep(0.0, 1.0, (u - U_DROP) / (U_HIT - U_DROP)))
			else:   # knocked off a diamond, then down the cone of the apron
				var v := (u - U_HIT) / (U_CATCH - U_HIT)
				ball_r = lerpf(DEFLECT, RIM_IN - 0.02, v) + sin(PI * minf(1.0, v * 1.6)) * 0.045 * (1.0 - v)
				_tick_at(1)
		else:
			var v := (u - U_CATCH) / (1.0 - U_CATCH)
			var rel := _pocket
			var start := 0.0
			var hopped := false
			for j in HOPS:
				var l: float = HOP_LEN[j]
				if v < start + l:
					var t := (v - start) / l
					rel = _pocket + PW * (float(HOPS - j) - smoothstep(0.0, 1.0, t))
					var base := lerpf(RIM_IN - 0.02, POCKET, t) if j == 0 else POCKET
					ball_r = base + sin(PI * t) * [0.075, 0.05, 0.03][j]
					_tick_at(1 + j)
					hopped = true
					break
				start += l
			if not hopped:   # rocks once in its pocket and lies still
				_tick_at(1 + HOPS)
				var t2 := (v - start) / maxf(0.01, 1.0 - start)
				rel = _pocket + PW * 0.14 * sin(t2 * TAU) * (1.0 - t2)
				ball_r = POCKET
			ball_ang = wheel_ang + rel
		_trail = clampf(ball_ang - before, -0.35, 0.35)
		_whirr_level(clampf(1.0 - u * 0.85, 0.0, 1.0) if u < 1.0 else 0.0)   # fades as it slows, stops as it lands
		_sync()
		if _t >= LEN:
			_running = false
			_whirr_level(0.0)
			ball_ang = wheel_ang + _pocket
			ball_r = POCKET
			_trail = 0.0
			_sync()
			Kit.sound("ball_drop")
			if _done.is_valid():
				_done.call()

	func _tick_at(k: int) -> void:
		## A click as the ball lands (each fret hop, the diamond): once each.
		if _ticks < k:
			_ticks = k
			Kit.sound("ball_tick")

	# ---- art -------------------------------------------------------------------

	func _geo() -> Array:
		return [size * 0.5, minf(size.x, size.y) * 0.5]

	static func _band(ci: CanvasItem, c: Vector2, ri: float, ro: float, cin: Color, cout: Color) -> void:
		## A ring from ri to ro shading from cin (inside) to cout.
		var n := maxi(2, int((ro - ri) / 1.5))
		var w := (ro - ri) / float(n)
		var seg := clampi(int(ro * 0.6), 48, 160)
		for i in n:
			var t := (float(i) + 0.5) / float(n)
			ci.draw_arc(c, ri + w * (float(i) + 0.5), 0.0, TAU, seg, cin.lerp(cout, t), w + 0.8, true)

	static func _arc_poly(c: Vector2, ri: float, ro: float, a0: float, a1: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var k := 4
		for i in k + 1:
			pts.append(c + Vector2.from_angle(lerpf(a0, a1, float(i) / float(k))) * ro)
		for i in k + 1:
			pts.append(c + Vector2.from_angle(lerpf(a1, a0, float(i) / float(k))) * ri)
		return pts

	func _draw() -> void:
		## The bowl, drawn once: its shadow on the felt, the walnut rim, a
		## brass bead, the polished ball track with its one sharp highlight,
		## the sloped apron and its eight brass diamonds.
		var g := _geo()
		var c: Vector2 = g[0]
		var R: float = g[1]
		if R < 20.0:
			return
		draw_circle(c + Vector2(R * 0.02, R * 0.05), R * 1.015, Color(UI.INK, 0.55))
		# The rim: walnut rings with a grain, lit on the top left.
		var n := maxi(3, int(R * 0.075))
		var seg := clampi(int(R * 0.6), 48, 160)
		for i in n:
			var gi := float(i)
			var t := 0.5 + 0.5 * sin(gi * 0.9 + sin(gi * 0.23) * 3.0)
			var prof := sin(PI * (gi + 0.5) / float(n))
			var col := UI.WALNUT_DARK.lerp(UI.WALNUT, minf(1.0, prof * 1.2)).lerp(UI.WALNUT_GRAIN, t * 0.45 * prof)
			draw_arc(c, R * (1.0 - 0.075 * (gi + 0.5) / float(n)), 0.0, TAU, seg, col, R * 0.075 / float(n) + 0.8, true)
		draw_arc(c, R * 0.965, LIGHT - 1.1, LIGHT + 1.1, 40, Color(UI.BRASS_GLINT, 0.16), R * 0.04, true)
		draw_arc(c, R * 0.965, LIGHT + PI - 1.0, LIGHT + PI + 1.0, 40, Color(UI.INK, 0.3), R * 0.05, true)
		draw_arc(c, R * 0.997, LIGHT - 0.8, LIGHT + 0.8, 30, Color(UI.BRASS_GLINT, 0.35), 1.2, true)
		for k in 6:   # grain rings: fine light and dark lines round the turned rim
			var rr := R * (0.937 + 0.0095 * float(k))
			var gc: Color = UI.WALNUT_GRAIN.lightened(0.12) if k % 2 == 0 else UI.WALNUT_DARK.darkened(0.2)
			draw_arc(c, rr, 0.0, TAU, seg, Color(gc, 0.2), 1.0, true)
		var h := 7
		for k in 26:   # grain: streaks along the rings, the same every time
			h = (h * 1103515245 + 12345) & 0x7fffffff
			var a := float(h % 6283) / 1000.0
			var rr := R * (0.935 + float((h >> 6) % 55) / 1000.0)
			var gc: Color = UI.WALNUT_GRAIN.lightened(0.18) if k % 3 != 0 else UI.WALNUT_DARK.darkened(0.25)
			draw_arc(c, rr, a, a + 0.2 + float((h >> 3) % 50) / 100.0, 12, Color(gc, 0.26), 1.0, true)
		CasinoDecor.brass_ring(self, c, R * 0.912, R * 0.93)
		# The ball track: lighter, polished, a sharp highlight stripe.
		_band(self, c, R * 0.84, R * 0.912, UI.WALNUT.darkened(0.2), UI.WALNUT_GRAIN.darkened(0.1))
		draw_arc(c, R * 0.893, LIGHT - 1.0, LIGHT + 1.0, 40, Color(UI.BRASS_GLINT, 0.45), maxf(1.0, R * 0.006), true)
		draw_arc(c, R * 0.893, LIGHT + PI - 1.2, LIGHT + PI + 1.2, 40, Color(UI.INK, 0.25), maxf(1.0, R * 0.02), true)
		draw_arc(c, R * 0.84, 0.0, TAU, seg, Color(UI.INK, 0.55), 1.5, true)
		# The apron: slopes down to the rotor, dark at its foot.
		_band(self, c, R * RIM_IN, R * 0.84, UI.WALNUT_DARK.darkened(0.4), UI.WALNUT.darkened(0.3))
		# Eight diamonds, alternately long and flat, lit on their top-left faces.
		for k in 8:
			var a := TAU * float(k) / 8.0 + PI / 8.0
			var d := Vector2.from_angle(a)
			var e := d.orthogonal()
			var p := c + d * R * DEFLECT
			var lo := R * (0.045 if k % 2 == 0 else 0.02)
			var wi := R * (0.015 if k % 2 == 0 else 0.035)
			var pts := PackedVector2Array([p - d * lo, p + e * wi, p + d * lo, p - e * wi])
			var sh := Vector2(R * 0.006, R * 0.012)
			draw_colored_polygon(PackedVector2Array([pts[0] + sh, pts[1] + sh, pts[2] + sh, pts[3] + sh]), Color(UI.INK, 0.5))
			draw_colored_polygon(pts, UI.BRASS)
			# The two faces nearer the light are bright, the other two dark.
			var lit := Vector2.from_angle(LIGHT)
			for f in 4:
				var q0 := pts[f]
				var q1 := pts[(f + 1) % 4]
				var mid := (q0 + q1) * 0.5 - p
				var face := PackedVector2Array([p, q0, q1])
				draw_colored_polygon(face, UI.BRASS_HI if mid.dot(lit) > 0.0 else UI.BRASS_LO)
			draw_line(pts[0], pts[2], Color(UI.BRASS_GLINT, 0.5), 1.0, true)

	func _draw_rotor() -> void:
		## The rotor, drawn once and turned: number band, pockets (deeper at
		## their foot), brass frets between them and the numbers in cream.
		var g := _geo()
		var c: Vector2 = g[0]
		var R: float = g[1]
		if R < 20.0:
			return
		var ci := _rotor
		var f: Font = UI.DISPLAY
		var fs := int(clampf(R * 0.08, 9.0, 30.0))
		for i in 37:
			var n: int = RouletteMath.WHEEL[i]
			var am := pocket_ang(i) - PI / 2.0
			var a0 := am - PW * 0.5
			var a1 := am + PW * 0.5
			var col: Color = RoulettePage.green_tone() if n == 0 else (RoulettePage.red_tone() if RouletteMath.color(n) == "red" else UI.ROUL_BLACK)
			ci.draw_colored_polygon(_arc_poly(c, R * NUM_IN, R * RIM_IN, a0, a1), col)
			# The pocket: its colour, deeper towards the cone.
			ci.draw_colored_polygon(_arc_poly(c, R * 0.535, R * NUM_IN, a0, a1), col.darkened(0.3))
			ci.draw_colored_polygon(_arc_poly(c, R * POCKET_IN, R * 0.535, a0, a1), col.darkened(0.55))
			# The number, its foot toward the middle (it turns with the wheel).
			ci.draw_set_transform(c + Vector2.from_angle(am) * R * 0.668, am + PI / 2.0)
			ci.draw_string(f, Vector2(-R * 0.1, float(fs) * 0.36), str(n), HORIZONTAL_ALIGNMENT_CENTER, R * 0.2, fs, UI.IVORY)
			ci.draw_set_transform(Vector2.ZERO, 0.0)
			# The fine line between numbers, then the fret: a raised brass wall.
			var u := Vector2.from_angle(a0)
			ci.draw_line(c + u * R * NUM_IN, c + u * R * RIM_IN, Color(UI.BRASS_LO, 0.9), 1.0, true)
			var o := u.orthogonal() * maxf(0.8, R * 0.006)
			ci.draw_line(c + u * R * POCKET_IN - o, c + u * R * NUM_IN - o, Color(UI.INK, 0.55), maxf(1.0, R * 0.008), true)
			ci.draw_line(c + u * R * POCKET_IN, c + u * R * NUM_IN, UI.BRASS, maxf(1.4, R * 0.012), true)
			ci.draw_line(c + u * R * POCKET_IN + o * 0.6, c + u * R * NUM_IN + o * 0.6, Color(UI.BRASS_GLINT, 0.5), 1.0, true)

	func _draw_fixed() -> void:
		## Still over the rotor: the brass rings (round, so they look the same
		## turning), the pockets' shade and the walnut cone lit from the top left.
		var g := _geo()
		var c: Vector2 = g[0]
		var R: float = g[1]
		if R < 20.0:
			return
		var ci := _fixed
		var seg := clampi(int(R * 0.6), 48, 160)
		ci.draw_arc(c, R * (POCKET_IN + 0.02), 0.0, TAU, seg, Color(UI.INK, 0.35), R * 0.04, true)   # depth at the pockets' foot
		ci.draw_arc(c, R * (RIM_IN - 0.012), LIGHT + PI - 1.2, LIGHT + PI + 1.2, 40, Color(UI.INK, 0.3), R * 0.03, true)
		CasinoDecor.brass_ring(ci, c, R * (RIM_IN - 0.006), R * (RIM_IN + 0.012))
		CasinoDecor.brass_ring(ci, c, R * (NUM_IN - 0.008), R * (NUM_IN + 0.006))
		CasinoDecor.brass_ring(ci, c, R * (POCKET_IN - 0.022), R * POCKET_IN)
		# The cone: walnut, rising to the turret, the light on its upper left.
		var cr := R * (POCKET_IN - 0.022)
		for k in 14:
			var t := float(k) / 13.0
			var off := Vector2.from_angle(LIGHT) * cr * 0.18 * t
			ci.draw_circle(c + off, cr * (1.0 - t * 0.72), UI.WALNUT_DARK.lerp(UI.WALNUT_GRAIN, t * 0.85))
		var hl := c + Vector2.from_angle(LIGHT) * cr * 0.45
		ci.draw_texture_rect(CasinoDecor.radial_texture(1.6), Rect2(hl - Vector2(cr, cr) * 0.5, Vector2(cr, cr)), false, Color(UI.BRASS_GLINT, 0.16))
		CasinoDecor.brass_ring(ci, c, R * 0.1, R * 0.15)

	func _draw_arms() -> void:
		## The turret's four arms, turning with the rotor.
		var g := _geo()
		var c: Vector2 = g[0]
		var R: float = g[1]
		if R < 20.0:
			return
		var ci := _arms
		for k in 4:
			var d := Vector2.from_angle(TAU * float(k) / 4.0)
			var tip := c + d * R * 0.3
			ci.draw_line(c + Vector2(R * 0.01, R * 0.02), tip + Vector2(R * 0.01, R * 0.02), Color(UI.INK, 0.45), maxf(2.0, R * 0.03), true)
			ci.draw_line(c, tip, UI.BRASS_LO, maxf(2.0, R * 0.028), true)
			ci.draw_line(c, tip, UI.BRASS, maxf(1.2, R * 0.016), true)
			ci.draw_circle(tip, R * 0.034, UI.BRASS_LO)
			ci.draw_circle(tip, R * 0.027, UI.BRASS)

	func _draw_ball() -> void:
		## Still: the turret's cap and the glints on the arms' knobs (so the
		## light stays put), then the ivory ball with its contact shadow and,
		## while it runs fast, a faint blur behind it.
		var g := _geo()
		var c: Vector2 = g[0]
		var R: float = g[1]
		if R < 20.0:
			return
		var ci := _ball
		for k in 4:
			var tip := c + Vector2.from_angle(TAU * float(k) / 4.0 + wheel_ang) * R * 0.3
			ci.draw_circle(tip + Vector2(-R * 0.008, -R * 0.009), R * 0.011, Color(UI.BRASS_GLINT, 0.8))
		CasinoGame.draw_ball(ci, c, R * 0.085, UI.BRASS_HI)
		# The turret's glint: a bright point and a soft four-way star on its cap.
		var gl := c + Vector2(-R * 0.03, -R * 0.033)
		var star := Color(UI.IVORY.lightened(0.6), 0.55)
		ci.draw_line(gl - Vector2(R * 0.045, 0), gl + Vector2(R * 0.045, 0), star, maxf(1.0, R * 0.004), true)
		ci.draw_line(gl - Vector2(0, R * 0.045), gl + Vector2(0, R * 0.045), star, maxf(1.0, R * 0.004), true)
		ci.draw_circle(gl, maxf(1.5, R * 0.013), Color(UI.IVORY.lightened(0.6), 0.95))
		if ball_r <= 0.0:
			return
		var br := maxf(3.5, R * 0.036)
		var a := ball_ang - PI / 2.0
		for j in range(3, 0, -1):
			if absf(_trail) < 0.03:
				break
			var p := c + Vector2.from_angle(a - _trail * float(j) * 0.7) * R * ball_r
			ci.draw_circle(p, br * 0.9, Color(UI.IVORY, 0.1 / float(j)))
		var bp := c + Vector2.from_angle(a) * R * ball_r
		ci.draw_circle(bp + Vector2(br * 0.35, br * 0.55), br * 1.05, Color(UI.INK, 0.55))
		ci.draw_circle(bp, br, UI.IVORY.darkened(0.3))
		ci.draw_circle(bp + Vector2(-br * 0.1, -br * 0.1), br * 0.86, UI.IVORY)
		ci.draw_circle(bp + Vector2(-br * 0.36, -br * 0.38), br * 0.3, Color(UI.IVORY.lightened(0.6), 0.95))
