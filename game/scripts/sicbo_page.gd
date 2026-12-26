class_name SicBoPage
extends CasinoGame
## Sic Bo: three dice under a glass dome. Bet on boxes printed on the felt,
## then roll. Rules and pays live in SicBoMath (every label reads them).
##
## A computer (Kit.desktop, beside its rail): one whole table, as in Macau.
## The SIC BO sign hangs on the wall above the rail. The top band holds the
## last roll (and what the box under the mouse pays), the dome on its brass
## plinth, and the history rail; below it five printed rows:
##   Small · Odd · Even · Big
##   six doubles · any triple · six triples
##   ten totals (4 to 8, 13 to 17)
##   fifteen two-face boxes
##   six single numbers
## A phone (and a game in the inspector): the result line, then three tabs
## (Main, Totals, Triples) so each fits with no scrolling; the dome rises
## over the felt while it rolls, then steps aside (like roulette's wheel).
##
## Money: the whole table is staked with one Game.casino_stake() and the
## result paid with Game.casino_pay() BEFORE the dice are shown, so both are
## saved at once and closing the app mid-roll can't undo a loss.
##
## Art: the shared CasinoDecor look (walnut rail, felt, brass, the neon
## marquee and its bulbs) in the UI casino tokens; on a computer the frame's
## room (CasinoGame.Room) gives the vignette and the downlight.

const BAND_TOTAL_FS := 56   # the last roll's total on the band (display art, named: R19)
const ROW_H := 48.0
const GAP := 4.0
const ROW_MAX := 72.0
const HISTORY := 12
const DOME_SIDE := 230.0          # the phone's dome over the felt
const BIG_X := 20.0               # a win this many times the stake lights the sign
const FULL_MAX := Vector2(1240, 980)
const FULL_MIN_W := 640.0         # the whole table needs this; else the tabs
const TABS_MAX := Vector2(760, 5.0 * ROW_MAX + 6.0 * GAP + 24.0)
const TAB_NAMES := ["Main", "Totals", "Triples"]
const SIGN_BULBS := 14.0          # bulb spacing round the SIC BO sign
const SIGN_INSET := 8.0           # the bulbs sit this far inside its brass frame

var _math := SicBoMath.new()
var _top: HBoxContainer       # phone: last roll and the history
var _last_dice: DiceRow
var _win_l: Label
var _hist_box: HBoxContainer
var _tabs: Segmented
var _trim: Label
var _board: Control           # the table: felt, print, cells (and on a computer the band)
var _table: _Table
var _mat_scroll: ScrollContainer
var _mat: Control
var _over: Control            # phone: the dome over the felt while it rolls
var _dome: DomeView
var _chip_row: HBoxContainer
var _undo_b: Button
var _clear_b: Button
var _again_b: Button
var _roll_b: Button
# A computer's top band.
var _band_box: VBoxContainer  # the last roll in words
var _band_total: Label
var _band_tags: Label
var _band_cap: Label
var _band_hover: Label        # what the box under the mouse pays, at once (no tooltip wait)
var _rail_hist: HistoryRail
var _foot_fade: Control            # phone: a soft fade at the felt's foot while more boxes are below

var _cells := {}              # bet key -> Cell
var _marks := {}              # bet key -> ChipMark
var _bets := {}               # bet key -> {type, arg, amount}
var _undo: Array = []
var _last_bets := {}
var _chip := 0.0
var _denoms: Array = []
var _rolling := false
var _again_until := 0
var _shown_chips := -1.0
var _winners: Array = []      # keys that won last roll (lit until the next bet)
var _paid := {}               # winning bet key -> what it paid (its chip stays, gold)
var _history: Array = []      # newest first: [d1, d2, d3]
var _last: Array = []         # the last roll's dice
var _full := false
var _sweep_t: Tween
var _over_t: Tween
var _fx_until := 0            # msec: the losing chips are still sliding off (is_busy)
var _said_cap := false        # "Wins capped" said for the table as it is
var _tip_sig := ""            # the chip and the win cap the tooltips were written for


func _init() -> void:
	super("Sic Bo", true)


func game_id() -> String:
	return "sicbo"


func go_word() -> String:
	return "roll"


# ---- build ------------------------------------------------------------------

func build_game() -> void:
	area.add_theme_constant_override("separation", 6)
	# The last roll and the history (a phone's result line).
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 8)
	_top.custom_minimum_size = Vector2(0, 32)
	area.add_child(_top)
	_last_dice = DiceRow.new()
	_last_dice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top.add_child(_last_dice)
	_win_l = UI.label("Place your bets", UI.FS_SECONDARY, UI.TEXT, true)
	_win_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top.add_child(_win_l)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(sp)
	_hist_box = HBoxContainer.new()
	_hist_box.add_theme_constant_override("separation", 4)
	_hist_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top.add_child(_hist_box)
	_tabs = Segmented.new(TAB_NAMES, "tabs")
	_tabs.changed.connect(func(_i: int): _layout())
	area.add_child(_tabs)
	# The table: walnut rail, felt, the printed boxes.
	_board = Control.new()
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board.mouse_filter = Control.MOUSE_FILTER_PASS
	_board.clip_contents = false
	area.add_child(_board)
	_table = _Table.new(self)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.add_child(_table)
	_mat_scroll = ScrollContainer.new()
	_mat_scroll.scroll_deadzone = 10
	_mat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mat_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_board.add_child(_mat_scroll)
	_mat = Control.new()
	_mat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mat.mouse_filter = Control.MOUSE_FILTER_PASS
	_mat.resized.connect(_layout)
	_mat_scroll.add_child(_mat)
	_mat_scroll.resized.connect(_layout)
	_board.resized.connect(_layout)
	var vb := _mat_scroll.get_v_scroll_bar()
	vb.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	vb.add_theme_stylebox_override("grabber", UI.box(Color(UI.TEXT, 0.5), 3))
	vb.add_theme_stylebox_override("grabber_highlight", UI.box(Color(UI.TEXT, 0.65), 3))
	vb.add_theme_stylebox_override("grabber_pressed", UI.box(Color(UI.TEXT, 0.65), 3))
	vb.custom_minimum_size.x = 5
	for b in SicBoMath.all_bets():
		_cell(String(b[0]), b[1])
	# A short phone: the felt scrolls, and its foot fades while more is below.
	_foot_fade = Control.new()
	_foot_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot_fade.draw.connect(_draw_fade)
	_board.add_child(_foot_fade)
	vb.value_changed.connect(func(_v: float): _foot_fade.queue_redraw())
	vb.changed.connect(_foot_fade.queue_redraw)
	# The dome: over the felt on a phone, in the top band on a computer.
	_over = Control.new()
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.visible = false
	_over.draw.connect(func(): _over.draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2.ZERO, _over.size), 16.0), Color(UI.VIGNETTE, 0.74)))
	_board.add_child(_over)
	_dome = DomeView.new()
	_dome.size = Vector2(DOME_SIDE, DOME_SIDE)
	_over.add_child(_dome)
	_over.resized.connect(func():
		if _dome.get_parent() == _over:
			_dome.position = ((_over.size - _dome.size) * 0.5).floor())
	if Kit.desktop:
		_build_band()
		resized.connect(func():
			if _top != null and beside and _wants_full(true) != _full:
				_set_full(not _full))
	_trim = trim_line()   # the printed pays are before the jackpot's share
	area.add_child(_trim)
	# Dock: the chips and Clear, then [Undo][Roll][Rebet].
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
	RoulettePage.tight(_clear_b)   # its padding made it wider than the 64 the chips are sized round
	if Kit.screen().x < 340.0 and not Kit.desktop:
		# The narrowest phones: five chips and Clear ran 6 units past the page.
		rail.add_theme_constant_override("separation", 4)
		_chip_row.add_theme_constant_override("separation", 2)
	_undo_b = quiet("Undo", _on_undo)
	_again_b = quiet("Rebet", _on_again)
	_roll_b = primary("Roll", _on_roll)
	for b in [_undo_b, _again_b]:
		(b as Button).size_flags_horizontal = Control.SIZE_FILL
		(b as Button).custom_minimum_size = Vector2(60, PRIMARY_H)
		RoulettePage.tight(b)
	_roll_b.clip_text = true   # three buttons on the narrowest phone at Extra text: Roll never widens the row
	dock_row([_undo_b, _roll_b, _again_b])
	if Kit.desktop:
		_undo_b.tooltip_text = "Undo the last chip  (Backspace)"
		_clear_b.tooltip_text = "Take every chip off  (C)"
		_again_b.tooltip_text = "Rebet the last roll, or double the table  (R)"
	_draw_history()


func _build_band() -> void:
	## A computer's top band: the last roll in words on the left, the history
	## rail on the right (the dome sits between them).
	_band_box = VBoxContainer.new()
	_band_box.add_theme_constant_override("separation", 2)
	_band_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band_box.visible = false
	_band_cap = UI.label("Last roll", Kit.fs_caption(), ink(0.8), true)
	_band_cap.visible = false
	_band_box.add_child(_band_cap)
	_band_total = UI.label("", BAND_TOTAL_FS, UI.IVORY)
	_band_total.add_theme_font_override("font", UI.DISPLAY)
	_band_box.add_child(_band_total)
	_band_tags = UI.label("Place your bets", Kit.fs_body(), ink(0.95), true)
	_band_box.add_child(_band_tags)
	_board.add_child(_band_box)
	_band_hover = UI.label("", Kit.fs_secondary(), ink(0.9))
	_band_hover.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_band_hover.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_band_hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band_hover.visible = false
	_board.add_child(_band_hover)
	_rail_hist = HistoryRail.new()
	_rail_hist.visible = false
	_board.add_child(_rail_hist)


# ---- layout -------------------------------------------------------------------

func desk_board_max() -> Vector2:
	return FULL_MAX


func board_max() -> Vector2:
	return Vector2(620, 660)


func _wants_full(land: bool) -> bool:
	## The whole table beside the rail, when the stage gets the width for it.
	if not Kit.desktop or not land or _stage == null:
		return false
	return _frame_w() - DESK_GAP - DESK_RAIL_W >= FULL_MIN_W


func short_board() -> Control:
	return _board


func board_least() -> float:
	return 184.0   # three rows to tap


func layout_changed_game(land: bool) -> void:
	## Sideways (or a computer's rail) the result line, the tabs and the
	## jackpot line go to the side column, so the felt gets the height.
	fit_chip_row(_chip_row)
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
	_layout()


func _set_full(on: bool) -> void:
	if _band_box == null or on == _full:
		return
	_full = on
	if _stage != null:
		_stage.cap = FULL_MAX if on else TABS_MAX
		_stage.queue_sort()
	_tabs.visible = not on
	_top.visible = not on
	_band_box.visible = on
	_band_hover.visible = on
	_rail_hist.visible = on
	_table.lights.visible = false   # _layout_full shows it again
	if on:
		_move(_dome, _board)
		_dome.visible = true
		_over.visible = false
	else:
		_move(_dome, _over)
		_dome.size = Vector2(DOME_SIDE, DOME_SIDE)
		_dome.position = ((_over.size - _dome.size) * 0.5).floor()
		# Switched with the dice rolling: the dome stays in view over the felt.
		_over.visible = _rolling
		_over.modulate.a = 1.0
	_draw_history()
	_layout()
	_relayout_soon()


func _relayout_soon() -> void:
	if not is_inside_tree():
		return
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(self) and is_inside_tree():
		_layout()


func _tab_of(key: String) -> int:
	var kind := String(SicBoMath.parse(key)[0])
	match kind:
		"small", "big", "odd", "even", "single":
			return 0
		"total", "pair":
			return 1
	return 2


func show_bet(key: String) -> void:
	if _full or _tabs.index == _tab_of(key):
		return
	_tabs.select(_tab_of(key))
	_layout()


func _rows_for(tab: int) -> Array:
	## The rows of one phone tab, each a list of [key, width share].
	var rows: Array = []
	match tab:
		0:
			rows = [[["small", 1.0], ["big", 1.0]], [["odd", 1.0], ["even", 1.0]],
				[["single:1", 1.0], ["single:2", 1.0], ["single:3", 1.0]],
				[["single:4", 1.0], ["single:5", 1.0], ["single:6", 1.0]]]
		1:
			var lo: Array = []
			var hi: Array = []
			for t in SicBoMath.TOTALS:
				(lo if int(t) <= 10 else hi).append(["total:%d" % int(t), 1.0])
			rows = [lo, hi]
			var pr: Array = []
			for a in range(1, 7):
				for b in range(a + 1, 7):
					pr.append(["pair:%d-%d" % [a, b], 1.0])
			for i in 3:
				rows.append(pr.slice(i * 5, i * 5 + 5))
		2:
			rows = [[["double:1", 1.0], ["double:2", 1.0], ["double:3", 1.0]],
				[["double:4", 1.0], ["double:5", 1.0], ["double:6", 1.0]],
				[["triple:1", 1.0], ["triple:2", 1.0], ["triple:3", 1.0]],
				[["triple:4", 1.0], ["triple:5", 1.0], ["triple:6", 1.0]],
				[["any_triple", 1.0]]]
	return rows


func _full_rows() -> Array:
	## The whole table, top to bottom, with each row's height share.
	var r2: Array = []
	for f in range(1, 7):
		r2.append(["double:%d" % f, 1.0])
	r2.append(["any_triple", 1.6])
	for f in range(1, 7):
		r2.append(["triple:%d" % f, 1.0])
	var r3: Array = []
	for t in SicBoMath.TOTALS:
		r3.append(["total:%d" % int(t), 1.0])
	var r4: Array = []
	for a in range(1, 7):
		for b in range(a + 1, 7):
			r4.append(["pair:%d-%d" % [a, b], 1.0])
	var r5: Array = []
	for f in range(1, 7):
		r5.append(["single:%d" % f, 1.0])
	return [[[["small", 3.0], ["odd", 2.0], ["even", 2.0], ["big", 3.0]], 1.15],
		[r2, 1.0], [r3, 0.95], [r4, 1.0], [r5, 1.1]]


func _layout() -> void:
	if _mat == null or _table == null or _board.size.x < 60.0:
		return
	if _full:
		_layout_full()
	else:
		_layout_tabs()
	_table.queue_redraw()


func _layout_tabs() -> void:
	## A phone: the tab's rows share the felt's height (48 to 72 px); never
	## shorter than 48 px rows, so a very short screen scrolls, not squashes.
	var inset := 10.0
	_mat_scroll.position = Vector2(inset, inset)
	_mat_scroll.size = _board.size - Vector2(inset, inset) * 2.0
	_table.felt_rect = Rect2(Vector2.ZERO, _board.size)
	_table.band_rect = Rect2()
	var rows := _rows_for(_tabs.index)
	for k in _cells.keys():
		(_cells[k] as Control).visible = _tab_of(k) == _tabs.index
	var n := rows.size()
	var room := _mat_scroll.size.y
	var rh := clampf((room - GAP * float(n + 1)) / float(n), ROW_H, ROW_MAX)
	var need := float(n) * rh + float(n + 1) * GAP
	if absf(_mat.custom_minimum_size.y - need) > 0.5:
		_mat.custom_minimum_size.y = need
	var y := maxf(0.0, floorf((room - need) * 0.5)) + GAP
	var w := _mat_scroll.size.x
	for row in rows:
		_put_row(row, y, rh, 0.0, w)
		y += rh + GAP
	_table.mat_rect = Rect2(_mat_scroll.position, _mat_scroll.size)
	_foot_fade.position = Vector2(_mat_scroll.position.x, _mat_scroll.position.y + _mat_scroll.size.y - 28.0)
	_foot_fade.size = Vector2(_mat_scroll.size.x, 28.0)
	_foot_fade.queue_redraw()


func _draw_fade() -> void:
	## A phone whose felt scrolls: its foot fades while more boxes are below.
	if _full or _foot_fade.size.y <= 0.0:
		return
	var vb := _mat_scroll.get_v_scroll_bar()
	if vb.max_value - vb.page <= 1.0 or vb.value >= vb.max_value - vb.page - 1.0:
		return
	var w := _foot_fade.size.x - 6.0   # clear of the scrollbar
	var h := _foot_fade.size.y
	var clear := Color(UI.FELT_EDGE, 0.0)
	var deep := Color(UI.FELT_EDGE, 0.92)
	_foot_fade.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]), PackedColorArray([clear, clear, deep, deep]))


func _layout_full() -> void:
	## A computer: the SIC BO sign on the wall above the rail, then the table
	## (never taller than a table's shape allows): the top band over five
	## printed rows.
	_mat_scroll.position = Vector2.ZERO
	_mat_scroll.size = _board.size
	_mat.custom_minimum_size.y = 0.0
	_foot_fade.size = Vector2.ZERO
	var s := _board.size
	var sign_h := floorf(clampf(s.y * 0.1, 58.0, 84.0))
	var rail := clampf(s.x * 0.018, 14.0, 24.0)
	var top := floorf(sign_h - rail * 0.5)   # the sign stands on the rail, its foot over the wood
	var h := minf(s.y - top, s.x * 0.82)
	var r := Rect2(Vector2(0, top + floorf((s.y - top - h) * 0.5)), Vector2(s.x, h))
	_table.felt_rect = r
	var felt := r.grow(-rail)
	var pad := clampf(felt.size.x * 0.025, 14.0, 30.0)
	var inner := felt.grow(-pad)
	var band_h := floorf(clampf(inner.size.y * 0.3, 130.0, 280.0))
	_table.band_rect = Rect2(inner.position, Vector2(inner.size.x, band_h))
	var mat := Rect2(inner.position + Vector2(0, band_h + 10.0), Vector2(inner.size.x, inner.size.y - band_h - 10.0 - pad * 0.3))
	_table.mat_rect = mat
	for k in _cells.keys():
		(_cells[k] as Control).visible = true
	var rows := _full_rows()
	var share := 0.0
	for row in rows:
		share += float(row[1])
	var unit := (mat.size.y - GAP * float(rows.size() - 1)) / share
	var y := mat.position.y
	for row in rows:
		var rh := floorf(unit * float(row[1]))
		_put_row(row[0], y, rh, mat.position.x, mat.size.x)
		y += rh + GAP
	# The sign: centred over the table, its bulbs chasing in `lights`.
	var sw := floorf(minf(sign_h * 3.6, s.x * 0.4))
	var sr := Rect2(Vector2(floorf((s.x - sw) * 0.5), r.position.y + rail * 0.5 - sign_h), Vector2(sw, sign_h))
	_table.sign_rect = sr
	_table.lights.visible = sr.size.x >= 80.0
	_table.lights.position = sr.position
	_table.lights.size = sr.size
	# The band: the dome in the middle, the last roll top left (where the
	# sign was), what the box under the mouse pays under it, history right.
	var band := _table.band_rect
	var d := floorf(band.size.x * 0.34)
	_dome.size = Vector2(d, band.size.y)
	_dome.position = Vector2(floorf(band.get_center().x - d * 0.5), band.position.y)
	var side_w := floorf((band.size.x - d) * 0.5) - 24.0
	var big := int(clampf(band.size.y * 0.36, 34.0, 84.0))
	_band_total.add_theme_font_size_override("font_size", big)
	_band_cap.add_theme_font_size_override("font_size", Kit.fs_caption())
	_band_box.custom_minimum_size.x = side_w
	var bh := _band_box.get_combined_minimum_size().y
	_band_box.size = Vector2(side_w, bh)
	_band_box.position = Vector2(band.position.x + 8.0, band.position.y + 4.0)
	var hy := _band_box.position.y + bh + 8.0   # a clear gap under "Big · Odd"
	_band_hover.size = Vector2(side_w, maxf(0.0, band.end.y - hy))
	_band_hover.custom_minimum_size = Vector2(side_w, 0.0)
	_band_hover.position = Vector2(band.position.x + 8.0, hy)
	_rail_hist.position = Vector2(band.end.x - side_w, band.position.y)
	_rail_hist.size = Vector2(side_w, band.size.y)
	_rail_hist.queue_redraw()


func _put_row(row: Array, y: float, h: float, x0: float, w: float) -> void:
	var share := 0.0
	for c in row:
		share += float(c[1])
	var unit := (w - GAP * float(row.size() - 1)) / share
	var x := x0
	for i in row.size():
		var cw := floorf(unit * float(row[i][1])) if i < row.size() - 1 else x0 + w - x
		_put(String(row[i][0]), Rect2(x, y, cw, h))
		x += cw + GAP


func _put(key: String, r: Rect2) -> void:
	var b: Cell = _cells[key]
	b.position = r.position
	b.size = r.size
	b.custom_minimum_size = r.size
	b.queue_redraw()
	var m: ChipMark = _marks[key]
	var d := floorf(clampf(minf(r.size.x, r.size.y) * 0.46, 18.0, 28.0))
	if _full:
		# A computer: the chips sit in the middle of the box, half as big
		# again, always above its pay line.
		var top_h := r.size.y - Cell.pay_h(r.size)
		d = floorf(minf(d * 1.5, minf(top_h - 4.0, r.size.x - 8.0)))
		m.size = Vector2(d, d)
		m.home = Vector2(floorf((r.size.x - d) * 0.5), floorf((top_h - d) * 0.5) + 1.0)
	else:
		m.size = Vector2(d, d)
		m.home = r.size - Vector2(d + 3.0, d + 3.0)
	m.position = m.home


# ---- cells --------------------------------------------------------------------

func _cell(kind: String, arg) -> void:
	var key := SicBoMath.key(kind, arg)
	var b := Cell.new(kind, arg)
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # lets the felt scroll; a still tap still presses
	if Kit.desktop:
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND   # its tooltip: _tip_cells()
		b.mouse_entered.connect(func(): _show_hover(key))
		b.mouse_exited.connect(func(): _show_hover(""))
	b.pressed.connect(func(): _place(key, kind, arg))
	_mat.add_child(b)
	_cells[key] = b
	var m := ChipMark.new()
	m.visible = false
	b.add_child(m)
	_marks[key] = m


func _what_pays(key: String) -> String:
	## "Small: 4 to 10 · £1K pays £1.96K": the chosen chip on this box, what
	## a win gives back with the jackpot's share taken (what is really paid).
	var p := SicBoMath.parse(key)
	var kind := String(p[0])
	var arg = p[1]
	var c := Game.money_short(_chip)
	var outs: Array = []
	if kind == "single":
		for x in SicBoMath.SINGLE_PAYS:
			outs.append(Game.money_short(Game.casino_net(_chip * float(int(x) + 1), _chip)))
		return "%s · %s pays %s" % [Cell.long_name(kind, arg), c, " or ".join([", ".join(outs.slice(0, 2)), outs[2]])]
	return "%s · %s pays %s" % [Cell.long_name(kind, arg), c, Game.money_short(Game.casino_net(_chip * float(SicBoMath.back_x(kind, arg)), _chip))]


func _tip_cells() -> void:
	## A computer: every box's tooltip says what the chosen chip pays there.
	if not Kit.desktop or _chip <= 0.0:
		return
	var sig := "%s|%s" % [_chip, Game.casino_max_win()]
	if sig == _tip_sig:
		return
	_tip_sig = sig
	for k in _cells.keys():
		(_cells[k] as Control).tooltip_text = _what_pays(String(k))


func _show_hover(key: String) -> void:
	## A computer: the box under the mouse, what it is and pays, in the band
	## at once (a tooltip waits).
	if _band_hover == null:
		return
	_band_hover.text = _what_pays(key) if key != "" and _chip > 0.0 else ""


func _table_total() -> float:
	return bets_total(_bets)


func _bets_list() -> Array:
	var out: Array = []
	for k in _bets.keys():
		out.append(_bets[k])
	return out


func _place(key: String, kind: String, arg) -> void:
	if _rolling:
		return
	var b: Cell = _cells[key]
	var total := _table_total()
	var mx := Game.casino_max_bet()
	if not _bets.has(key) and _bets.size() >= SicBoMath.MAX_SPOTS:
		Kit.toast("%d bets a roll at most" % SicBoMath.MAX_SPOTS)
		Motion.shake(b)
		return
	if total + _chip > mx + 0.001:
		Kit.toast("That's all your chips")
		Motion.shake(b)
		return
	if total + _chip > Game.chips() + 0.001:
		Kit.toast(CasinoGame.no_chips_text())
		Motion.shake(b)
		return
	_clear_winners()
	_undo.append(_bets.duplicate(true))
	if not _bets.has(key):
		_bets[key] = {"type": kind, "arg": arg, "amount": 0.0}
	_bets[key]["amount"] = float(_bets[key]["amount"]) + _chip
	Kit.haptic("selection")
	Kit.sound("chip")
	_update_marks()
	(_marks[key] as ChipMark).drop()
	refresh()


func _update_marks() -> void:
	var on := [0.0, 0.0, 0.0]
	for k in _marks.keys():
		var m: ChipMark = _marks[k]
		var amt := float(_bets[k]["amount"]) if _bets.has(k) else 0.0
		var won := float(_paid.get(k, 0.0))
		m.won = amt <= 0.0 and won > 0.0
		m.visible = amt > 0.0 or won > 0.0
		(_cells[k] as Cell).queue_redraw()
		m.set_amount(amt if amt > 0.0 else won)
		m.position = m.home
		m.modulate.a = 1.0
		on[_tab_of(k)] += amt
	for i in 3:
		_tabs.set_label(i, TAB_NAMES[i] + ((" · " + Game.money_short(on[i])) if on[i] > 0.0 else ""))
	_warn_cap()


func _warn_cap() -> void:
	## The felt takes any bet, so it says before the roll when the table's best
	## result would be cut by a round's cap (a surprise otherwise). Once, until a table under the cap has been laid.
	if _bets.is_empty():
		return
	var list := _bets_list()
	var best := 0.0
	for a in range(1, 7):
		for b in range(a, 7):
			for c in range(b, 7):   # the order of the dice never changes a pay
				best = maxf(best, SicBoMath.settle(list, [a, b, c]))
	if not Game.night_active():
		best *= 1.0 - Data.JP_TRIM   # what is really paid
	var note := CasinoGame.cap_note_for(best - bets_total(_bets))
	if note != "" and not _said_cap:
		Kit.toast(note)
	_said_cap = note != ""


func _clear_winners() -> void:
	if _sweep_t and _sweep_t.is_valid():
		_sweep_t.kill()   # a new bet ends the sweep at once
	_fx_until = 0
	for k in _winners:
		if _cells.has(k):
			(_cells[k] as Cell).set_won(false)
	_winners = []
	if not _paid.is_empty():
		_paid = {}
		_update_marks()


func _on_undo() -> void:
	if _rolling or _undo.is_empty():
		Motion.shake(_undo_b)
		return
	Kit.tick()
	_bets = _undo.pop_back()
	_update_marks()
	refresh()


func _on_clear() -> void:
	if _rolling or _bets.is_empty():
		Motion.shake(_clear_b)
		return
	Kit.tick()
	_undo.append(_bets.duplicate(true))
	_bets = {}
	_update_marks()
	refresh()


func _on_again() -> void:
	## Rebet the last roll's bets on an empty table, or double what's there.
	if _rolling or Time.get_ticks_msec() < _again_until:
		return
	var next := again_bets(_bets, _last_bets, _again_b)
	if next.is_empty():
		return
	Kit.tick()
	Kit.sound("chip_stack")
	_again_until = Time.get_ticks_msec() + TAP_HOLD_MS
	_clear_winners()
	_undo.append(_bets.duplicate(true))
	_bets = next
	_update_marks()
	refresh()


# ---- a roll --------------------------------------------------------------------

func is_busy() -> bool:
	## From the roll until the dice rest and the losing chips have gone, so
	## the rail never tells the result before the table does.
	return _rolling or Time.get_ticks_msec() < _fx_until


func _rebet_total() -> float:
	## A computer with an empty table: the last roll's bets again, if they can go down now.
	return rebet_total(_bets, _last_bets, _rolling)


func _on_roll() -> void:
	if _rolling:
		# A computer: Space or a click mid-roll shows the dice at once.
		if Kit.desktop and _dome.skip():
			hold_taps(TAP_HOLD_MS * 2)   # the same key again never starts a paid roll
		return
	if _table_total() <= 0.0 and _rebet_total() > 0.0:
		_on_again()   # the last bets back (its own checks), then roll them
	var total := _table_total()
	if total <= 0.0:
		Kit.toast("Place a bet first")
		Motion.shake(_roll_b)
		return
	if total > Game.chips() + 0.001:
		Kit.toast(CasinoGame.no_chips_text())
		Motion.shake(_roll_b)
		return
	var before := Game.chips()
	if not Game.casino_stake(total):
		Kit.toast("That's all your chips")
		Motion.shake(_roll_b)
		return
	var dice := _math.roll()
	var paid := Game.casino_pay(SicBoMath.settle(_bets_list(), dice), true, total)
	GameLog.info("casino", "Sic Bo %s: bet %s, back %s" % [str(dice), Game.money(total), Game.money(paid)])
	_last_bets = _bets.duplicate(true)
	_shown_chips = before - total
	_rolling = true
	for k in _winners:   # last roll's lit boxes go dark for this one
		(_cells[k] as Cell).set_won(false)
	_winners = []
	hold_taps()
	Kit.haptic("medium")
	status.clear_win()
	_say("No more bets", UI.SUB)
	_show_dome(true)
	refresh()
	_dome.roll_to(dice, func(): _finish(dice, paid, total))


func _show_dome(on: bool) -> void:
	## A phone: the dome rises over the felt for the roll, then fades.
	if _over_t and _over_t.is_valid():
		_over_t.kill()
	if _full:
		return
	if on:
		_over.visible = true
		_over.modulate.a = 1.0 if Motion.reduced() else 0.0
		_over.queue_redraw()
		if not Motion.reduced():
			_over_t = create_tween()
			_over_t.tween_property(_over, "modulate:a", 1.0, 0.2)
		return
	_over_t = create_tween()
	_over_t.tween_interval(1.2)
	_over_t.tween_property(_over, "modulate:a", 0.0, 0.3)
	_over_t.tween_callback(func(): _over.visible = false)


func _finish(dice: Array, paid: float, total: float) -> void:
	if not is_instance_valid(self):
		return
	_rolling = false
	hold_taps()
	_shown_chips = -1.0
	_last = dice.duplicate()
	_history.push_front(dice.duplicate())
	if _history.size() > HISTORY:
		_history.resize(HISTORY)
	_show_dome(false)
	# Winning boxes light up; their chips stay, gold, until the next bet.
	# Every box the roll would have paid gets a soft glow too.
	_winners = []
	_paid = {}
	var losers: Array = []
	# Each winning chip shows what it really paid: its share of `paid` (the
	# jackpot's share taken, the win cap applied), so they add up to it.
	var gross := SicBoMath.settle(_bets_list(), dice)
	var share := paid / gross if gross > 0.0 else 0.0
	for b in SicBoMath.all_bets():
		var k := SicBoMath.key(String(b[0]), b[1])
		if SicBoMath.wins(String(b[0]), b[1], dice):
			_winners.append(k)
	for k in _bets.keys():
		var bt: Dictionary = _bets[k]
		var back := float(bt["amount"]) * SicBoMath.payout(String(bt["type"]), bt["arg"], dice)
		if back > 0.0:
			_paid[k] = back * share
		else:
			losers.append(k)
	for k in _winners:
		(_cells[k] as Cell).set_won(true, _paid.has(k))
	_sweep(losers)
	_bets = {}
	_undo = []
	# Show the tab with a winning bet, else the one you were on.
	for k in _paid.keys():
		show_bet(k)
		break
	var tags := _tags(dice)
	var col: Color = UI.GOLD if paid > total + 0.001 or Game.jackpot_pending() > 0.0 else (UI.TEXT if paid > 0.0 else UI.SUB)
	_say(tags, col)
	_draw_history()
	var at := _dome.get_global_rect().get_center() if _dome.is_visible_in_tree() else Vector2.INF
	if paid > 0.0:
		Kit.sound("chip_pay")
	if is_real_win(paid, total) and paid < total * 10.0 and Game.jackpot_pending() <= 0.0:
		Kit.sound("win_small")   # a big win gets win_fx's fanfare instead
	if is_real_win(paid, total) and paid >= total * BIG_X:
		_table.flash()
	win_fx(paid, total, 10.0, at)
	refresh()


func _sweep(keys: Array) -> void:
	## Losing chips slide to the dome and fade (Less motion: they just go).
	if _sweep_t and _sweep_t.is_valid():
		_sweep_t.kill()
	var marks: Array = []
	for k in keys:
		var m: ChipMark = _marks[k]
		if m.visible:
			marks.append(m)
	if marks.is_empty():
		_update_marks.call_deferred()
		return
	if Motion.reduced():   # reduced-checked
		_update_marks()
		return
	_sweep_t = create_tween().set_parallel(true)
	_fx_until = Time.get_ticks_msec() + int(Motion.d(0.45) * 1000.0)
	var to := _dome.get_global_rect().get_center()
	for m in marks:
		var mm: ChipMark = m
		var target := mm.position + (to - mm.get_global_rect().get_center()) * 0.35
		_sweep_t.tween_property(mm, "position", target, Motion.d(0.4)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_sweep_t.tween_property(mm, "modulate:a", 0.0, Motion.d(0.4))
	_sweep_t.chain().tween_callback(func():
		if is_instance_valid(self):
			_update_marks())


func _tags(dice: Array) -> String:
	## The roll in a few words: "11 · Big · Odd", "Triple 4s".
	var t := SicBoMath.total(dice)
	if SicBoMath.is_triple(dice):
		return "%d · Triple %ds" % [t, int(dice[0])]
	return "%d · %s · %s" % [t, "Small" if t <= 10 else "Big", "Odd" if t % 2 == 1 else "Even"]


func _say(text: String, col: Color) -> void:
	_win_l.text = text
	_win_l.add_theme_color_override("font_color", col)
	_last_dice.dice = _last
	_last_dice.queue_redraw()
	if _band_box != null:
		var parts := text.split(" · ")
		var has_total := parts.size() > 1 and parts[0].is_valid_int()
		_band_total.text = parts[0] if has_total else ""
		_band_total.visible = has_total
		_band_tags.text = " · ".join(parts.slice(1)) if has_total else text
		_band_tags.add_theme_color_override("font_color", col if col != UI.SUB else ink(0.8))
		_band_cap.visible = has_total


func _draw_history() -> void:
	## A computer's band lists the last rolls. A phone's result line shows
	## only the last roll (a lone total badge beside it said nothing).
	if _rail_hist != null:
		_rail_hist.rolls = _history
		_rail_hist.queue_redraw()


# ---- chips and the dock -------------------------------------------------------------

func _rebuild_chips() -> void:
	var d := CasinoGame.denoms(Game.casino_ref_bet())
	if d == _denoms:
		return
	_denoms = d
	_chip = fill_chip_row(_chip_row, _denoms, _chip, "sicbo_chip", "chip_stack", func(v: float):
		_chip = v
		_tip_cells())


func refresh() -> void:
	if _roll_b == null:
		return
	_rebuild_chips()
	var shown := _shown_chips if _shown_chips >= 0.0 else Game.chips()
	status.set_chips(shown)
	_again_b.text = "Rebet" if _bets.is_empty() else "×2"
	var total := _table_total()
	var again := _rebet_total() if total <= 0.0 else 0.0
	if _rolling:
		_roll_b.text = "Rolling"
	elif again > 0.0:
		_roll_b.text = "Rebet · " + Game.money_short(again)
	else:
		_roll_b.text = "Roll · " + Game.money_short(total) if total > 0.0 else "Place a bet"
	set_go(_roll_b, not _rolling and (total > 0.0 or again > 0.0))
	# A computer: while the main button says "Rebet · £X" it is the one
	# Rebet on screen (R still rebets, see desk_key).
	_again_b.visible = not (Kit.desktop and again > 0.0 and not _rolling)
	_tip_cells()
	for b in [_undo_b, _clear_b, _again_b]:
		(b as Control).modulate.a = 0.4 if _rolling else 1.0


func desk_keys_text() -> String:
	## The rail's one line shows Space, I, M and Esc; the rest go in its
	## tooltip. The frame adds M and Esc (desk_keys_full), so not here.
	return "Space roll  ·  I rules  ·  Left/Right chip  ·  Backspace undo  ·  C clear  ·  R rebet or ×2"


func desk_key(code: Key) -> bool:
	match code:
		KEY_LEFT, KEY_RIGHT:
			var i := _denoms.find(_chip)
			var j := clampi(i + (1 if code == KEY_RIGHT else -1), 0, _denoms.size() - 1)
			if j != i and j < _chip_row.get_child_count():
				press_key(_chip_row.get_child(j) as BaseButton)
			return true
		KEY_TAB:
			if not _tabs.is_visible_in_tree():
				return false
			_tabs.select((_tabs.index + 1) % TAB_NAMES.size())
			_layout()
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


# ---- rules ---------------------------------------------------------------------------

func details_text(_extra := "") -> String:
	return super("Pays include your bet back. Up to %d bets a roll." % SicBoMath.MAX_SPOTS)


func info_content() -> Control:
	return _info()


func _info() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(how_to(["Pick a chip, tap a box, then roll.", "Three dice. A triple loses Small, Big, Odd and Even.", "Rebet puts your last bets back."]))
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	var s := SicBoMath.SINGLE_PAYS
	var rows := [["Small, Big, Odd, Even", Cell.pay_text("small", null)],
		["A number: 1, 2 or 3 dice", "%d× %d× %d×" % [s[0] + 1, s[1] + 1, s[2] + 1]],
		["Two faces", Cell.pay_text("pair", [1, 2])],
		["A double", Cell.pay_text("double", 1)],
		["Any triple", Cell.pay_text("any_triple", null)],
		["A triple", Cell.pay_text("triple", 1)]]
	for t in [4, 5, 6, 7, 8]:
		rows.append(["Total %d or %d" % [t, 21 - t], Cell.pay_text("total", t)])
	for p in rows:
		box.add_child(pay_line(String(p[0]), String(p[1])))
	return box


# ---- pieces --------------------------------------------------------------------------

static func ink(a := 0.7) -> Color:
	## The cream print on the felt, at this strength.
	return Color(UI.FELT_INK, a)


static func draw_die(ci, c: Vector2, s: float, face: int, rot := 0.0, a := 1.0) -> void:
	## An ivory die seen from above, lit from the top left: red pips on 1 and
	## 4 (as in Macau), deep teal on the rest.
	var body: Color = UI.IVORY
	ci.draw_set_transform(c, rot)
	var half := s * 0.5
	var rr := s * 0.2
	ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(-half, -half) + Vector2(s * 0.06, s * 0.1), Vector2(s, s)), rr), Color(UI.INK, 0.45 * a))
	ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(-half, -half), Vector2(s, s)), rr), Color(body.darkened(0.22), a))
	ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(-half, -half), Vector2(s * 0.97, s * 0.95)), rr * 0.95), Color(body, a))
	ci.draw_arc(Vector2(-half + rr, -half + rr), rr * 0.7, PI * 1.05, PI * 1.45, 6, Color(UI.TEXT.lightened(0.6), 0.6 * a), maxf(1.0, s * 0.03), true)
	var pip: Color = UI.ROUL_RED if face == 1 or face == 4 else UI.FELT.darkened(0.25)
	var pr := s * (0.12 if face == 1 else 0.085)
	var o := s * 0.25
	var spots: Array = []
	match face:
		1: spots = [Vector2.ZERO]
		2: spots = [Vector2(-o, -o), Vector2(o, o)]
		3: spots = [Vector2(-o, -o), Vector2.ZERO, Vector2(o, o)]
		4: spots = [Vector2(-o, -o), Vector2(o, -o), Vector2(-o, o), Vector2(o, o)]
		5: spots = [Vector2(-o, -o), Vector2(o, -o), Vector2.ZERO, Vector2(-o, o), Vector2(o, o)]
		6: spots = [Vector2(-o, -o), Vector2(o, -o), Vector2(-o, 0), Vector2(o, 0), Vector2(-o, o), Vector2(o, o)]
	for p in spots:
		ci.draw_circle(p + Vector2(0, s * 0.012), pr, Color(UI.INK, 0.25 * a))
		ci.draw_circle(p, pr, Color(pip, a))
	ci.draw_set_transform(Vector2.ZERO, 0.0)


class Cell extends Button:
	## One printed box on the felt: cream ink, its name or dice, what it pays.
	var kind := ""
	var arg = null
	var won := false
	var mine := false     # one of your bets won here
	var _hover := false
	var _pulse := 0.0

	func _init(k: String, a) -> void:
		kind = k
		arg = a
		focus_mode = Control.FOCUS_NONE
		flat = true
		text = ""
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(func():
			_hover = true
			queue_redraw())
		mouse_exited.connect(func():
			_hover = false
			queue_redraw())
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)
		set_process(false)

	static func pay_text(k: String, a, long := false) -> String:
		if k == "single":
			var s := SicBoMath.SINGLE_PAYS
			return ("%d×, %d× or %d×" if long else "%d×  %d×  %d×") % [s[0] + 1, s[1] + 1, s[2] + 1]
		return "%d×" % SicBoMath.back_x(k, a)

	static func pay_fs(sz: Vector2) -> int:
		return int(clampf(sz.y * 0.2, 13.0, 15.0))

	static func pay_h(sz: Vector2) -> float:
		## The strip at the box's foot that holds what it pays (0: no room).
		return float(pay_fs(sz)) + 6.0 if sz.y >= 42.0 and sz.x >= 34.0 else 0.0

	static func long_name(k: String, a) -> String:
		match k:
			"small": return "Small: 4 to 10"
			"big": return "Big: 11 to 17"
			"odd": return "Odd total"
			"even": return "Even total"
			"single": return "Number %d on 1, 2 or 3 dice" % int(a)
			"pair": return "%d and %d both show" % [int(a[0]), int(a[1])]
			"double": return "Two or more %ds" % int(a)
			"any_triple": return "Any triple"
			"triple": return "Three %ds" % int(a)
			"total": return "Total %d" % int(a)
		return k

	func set_won(on: bool, yours := false) -> void:
		won = on
		mine = on and yours
		_pulse = 1.6 if on and yours and not Motion.reduced() else 0.0
		set_process(_pulse > 0.0)
		queue_redraw()

	func _process(d: float) -> void:
		_pulse = maxf(0.0, _pulse - d)
		queue_redraw()
		if _pulse <= 0.0:
			set_process(false)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 12.0 or r.size.y < 12.0:
			return
		var ink := SicBoPage.ink(0.75)
		var rad := minf(8.0, r.size.y * 0.18)
		var fill := Color(UI.INK, 0.16)
		if is_pressed():
			fill = Color(UI.INK, 0.32)
		elif _hover:
			fill = Color(UI.TEXT, 0.07)
		if won:
			fill = Color(UI.GOLD, 0.16 if mine else 0.08)
		draw_colored_polygon(UI.rounded_rect_poly(r.grow(-1.0), rad), fill)
		var edge: Color = UI.GOLD if mine else (Color(UI.GOLD, 0.7) if won else ink)
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r.grow(-1.0), rad)), edge, 2.5 if mine else 1.2, true)
		if mine and _pulse > 0.0:
			var a := 0.5 * absf(sin(_pulse * 6.0))
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r.grow(-4.0), maxf(2.0, rad - 3.0))), Color(UI.GOLD, a), 3.0, true)
		var cream := UI.IVORY
		var pay := pay_text(kind, arg)
		var pay_fs := Cell.pay_fs(r.size)
		var show_pay := pay_h(r.size) > 0.0
		var top_h := r.size.y - pay_h(r.size)
		var mid := Vector2(r.size.x * 0.5, top_h * 0.5 + 2.0)
		match kind:
			"small", "big", "odd", "even":
				var word := kind.to_upper()
				var fs := int(clampf(minf(r.size.y * 0.34, r.size.x / float(word.length()) * 0.95), 14.0, 34.0))
				_text(UI.DISPLAY, word, Vector2(0, mid.y + fs * 0.35 - (fs * 0.18 if kind in ["small", "big"] and r.size.y > 60.0 else 0.0)), fs, cream)
				if kind in ["small", "big"]:
					var sub := "4 to 10" if kind == "small" else "11 to 17"
					if r.size.y > 60.0:
						_text(UI.SEMI, sub, Vector2(0, mid.y + fs * 0.35 + fs * 0.55), int(clampf(fs * 0.4, 13.0, 14.0)), ink)
					else:
						pay = sub + "  ·  " + pay   # a short box: the range shares the pay line
			"total":
				var fs := int(clampf(minf(top_h * 0.62, r.size.x * 0.5), 14.0, 34.0))
				_text(UI.DISPLAY, str(int(arg)), Vector2(0, mid.y + fs * 0.36), fs, cream)
			"single":
				var s := clampf(minf(top_h * 0.66, r.size.x * 0.5), 14.0, 38.0)
				SicBoPage.draw_die(self, mid, s, int(arg))
			"pair":
				var s := clampf(minf(top_h * 0.5, r.size.x * 0.34), 10.0, 24.0)
				SicBoPage.draw_die(self, mid + Vector2(-s * 0.58, 0), s, int(arg[0]))
				SicBoPage.draw_die(self, mid + Vector2(s * 0.58, 0), s, int(arg[1]))
			"double":
				var s := clampf(minf(top_h * 0.42, r.size.x * 0.36), 10.0, 22.0)
				SicBoPage.draw_die(self, mid + Vector2(-s * 0.55, 0), s, int(arg))
				SicBoPage.draw_die(self, mid + Vector2(s * 0.55, 0), s, int(arg))
			"triple":
				var s := clampf(minf(top_h * 0.4, r.size.x * 0.28), 9.0, 20.0)
				SicBoPage.draw_die(self, mid + Vector2(0, -s * 0.5), s, int(arg))
				SicBoPage.draw_die(self, mid + Vector2(-s * 0.55, s * 0.45), s, int(arg))
				SicBoPage.draw_die(self, mid + Vector2(s * 0.55, s * 0.45), s, int(arg))
			"any_triple":
				var s := clampf(minf(top_h * 0.34, r.size.x * 0.2), 9.0, 18.0)
				if r.size.x > s * 5.0 and top_h >= 50.0:   # room for the dice over 13 px words
					for i in 3:
						SicBoPage.draw_die(self, mid + Vector2((float(i) - 1.0) * s * 1.15, -s * 0.35), s, i * 2 + 1)
					_text(UI.SEMI, "ANY TRIPLE", Vector2(0, mid.y + s * 0.65 + 8.0), 13, cream)
				else:
					var fs := int(clampf(r.size.y * 0.26, 12.0, 18.0))
					_text(UI.DISPLAY, "ANY TRIPLE", Vector2(0, mid.y + fs * 0.35), fs, cream)
		if show_pay:
			# A chip in the corner (a phone): the pay moves left of it, never
			# under it. A computer's chips sit above the pay line.
			var room := r.size.x
			for ch in get_children():
				if ch is Control and (ch as Control).visible and (ch as Control).position.y + (ch as Control).size.y > top_h:
					room = minf(room, (ch as Control).position.x - 2.0)
			var pw := UI.SEMI.get_string_size(pay, HORIZONTAL_ALIGNMENT_LEFT, -1, pay_fs).x
			var x := (r.size.x - pw) * 0.5
			if x + pw > room:
				x = maxf(4.0, room - pw)
			draw_string(UI.SEMI, Vector2(x, r.size.y - 6.0), pay, HORIZONTAL_ALIGNMENT_LEFT, -1, pay_fs, UI.GOLD if won else ink)

	func _text(f: Font, t: String, at: Vector2, fs: int, col: Color) -> void:
		draw_string(f, Vector2(0, at.y), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, col)


class ChipMark extends Control:
	## The chips on a box: how much is on it. After a win the chip that won
	## stays with a gold ring until the next bet.
	var amount := 0.0
	var tier := 0
	var won := false
	var home := Vector2.ZERO

	func _init() -> void:
		size = Vector2(26, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_amount(a: float) -> void:
		amount = a
		tier = CasinoGame.chip_tier(a)
		queue_redraw()

	func drop() -> void:
		## The chip lands from a little above (Less motion: it is just there).
		if Motion.reduced():   # reduced-checked
			return
		position = home - Vector2(0, 14)
		modulate.a = 0.0
		var t := create_tween().set_parallel(true)
		t.tween_property(self, "position", home, Motion.d(0.25)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "modulate:a", 1.0, Motion.d(0.12))

	func _draw() -> void:
		if amount <= 0.0:
			return
		var c := size * 0.5
		var r := size.x * 0.5
		if won:
			draw_circle(c, r + 3.0, UI.GOLD)
		CasinoGame.draw_chip_stack(self, c, r, tier, CasinoGame.chip_text(amount), 2 if amount >= 2.0 * float(CasinoGame.denoms(Game.casino_ref_bet())[0]) else 1)


class DiceRow extends Control:
	## A phone's result line: the last roll's three dice, small.
	var dice: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(0, 24)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		custom_minimum_size.x = 76.0 if dice.size() == 3 else 0.0
		if dice.size() != 3:
			return
		for i in 3:
			SicBoPage.draw_die(self, Vector2(11.0 + 25.0 * float(i), size.y * 0.5), 21.0, int(dice[i]))


class HistoryRail extends Control:
	## A computer's band: the last rolls, newest at the top, each its three
	## dice, the total and what it was in a word (Small, Big or Triple).
	var rolls: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ink := SicBoPage.ink(0.75)
		var cream := UI.IVORY
		var fs_cap := Kit.fs_caption()
		draw_string(UI.SEMI, Vector2(0, fs_cap + 2.0), "History", HORIZONTAL_ALIGNMENT_RIGHT, size.x, fs_cap, ink)
		if rolls.is_empty():
			draw_string(UI.REG, Vector2(0, fs_cap * 2.0 + 14.0), "No rolls yet", HORIZONTAL_ALIGNMENT_RIGHT, size.x, Kit.fs_secondary(), Color(ink, 0.6))
			return
		var top := float(fs_cap) + 12.0
		var row_h := clampf((size.y - top) / 6.0, 20.0, 30.0)
		var s := row_h * 0.62
		var wfs := int(clampf(s * 0.8, 13.0, 16.0))
		var word_w := UI.SEMI.get_string_size("Triple", HORIZONTAL_ALIGNMENT_LEFT, -1, wfs).x
		var tot_w := s * 1.5
		var need := word_w + 8.0 + tot_w + 6.0 + s * 3.3
		var cols := 2 if size.x >= need * 2.0 + 24.0 else 1
		var per := int(floorf((size.y - top) / row_h))
		var col_w := size.x / float(cols)
		for i in mini(rolls.size(), per * cols):
			var d: Array = rolls[i]
			var ci := i / per
			var ri := i % per
			var x1 := size.x - float(ci) * col_w
			var y := top + float(ri) * row_h + row_h * 0.5
			var a := 1.0 if i == 0 else 0.78
			var t := SicBoMath.total(d)
			var trip := SicBoMath.is_triple(d)
			var word := "Triple" if trip else ("Big" if t >= 11 else "Small")
			var word_col: Color = UI.GOLD if trip else (cream if t >= 11 else UI.FELT_LINE.lightened(0.35))
			draw_string(UI.SEMI, Vector2(x1 - word_w, y + float(wfs) * 0.36), word, HORIZONTAL_ALIGNMENT_LEFT, -1, wfs, Color(word_col, a))
			var tx := x1 - word_w - 8.0
			draw_string(UI.DISPLAY, Vector2(tx - tot_w, y + s * 0.42), str(t), HORIZONTAL_ALIGNMENT_RIGHT, tot_w, int(s * 1.1), Color(cream, a))
			for k in 3:
				SicBoPage.draw_die(self, Vector2(tx - tot_w - 6.0 - s * 0.5 - float(2 - k) * s * 1.12, y), s, int(d[k]), 0.0, a)


class DomeView extends Control:
	## The dice under a glass dome on a brass plinth. roll_to() puts the dome
	## on, rattles the dice under it, lifts it away and lets each die settle.
	var faces: Array = [1, 4, 6]
	var _rot := [0.2, -0.3, 0.1]
	var _off := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var _land := [1.0, 1.0, 1.0]    # 0 to 1: each die's settle (1 = at rest)
	var dome := 0.0                 # 0 = on the plinth, 1 = slid away
	var lift := 0.0
	var _t := 0.0
	var _final: Array = []
	var _done: Callable
	var _running := false
	var _tick := 0.0
	var _landed := [false, false, false]
	var _shook := false
	var _from_dome := 0.0
	const T_ON := 0.22
	const T_SHAKE := 0.9
	const T_OFF := 0.35
	const T_LAND := 0.08

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func _len() -> float:
		return T_ON + T_SHAKE + T_OFF + T_LAND * 2.0 + 0.3

	func skip() -> bool:
		## Space or a click mid-roll: the dice show now (true if a roll was
		## running). The roll was decided before it started.
		if not _running:
			return false
		_t = _len()
		_process(0.0)
		return true

	func roll_to(d: Array, done: Callable) -> void:
		_final = d.duplicate()
		_done = done
		if Motion.reduced():   # reduced-checked: no rattle, the faces show
			faces = _final.duplicate()
			_rot = [0.0, 0.0, 0.0]
			_off = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
			_land = [1.0, 1.0, 1.0]
			dome = 1.0
			lift = 0.0
			queue_redraw()
			Kit.sound("dice_land")
			_done.call()
			return
		_t = 0.0
		_tick = 0.0
		_from_dome = dome
		_landed = [false, false, false]
		_shook = false
		_running = true
		set_process(true)

	func _process(delta: float) -> void:
		if not _running:
			set_process(false)
			return
		_t += delta / maxf(0.05, Motion.d(1.0))
		var t := _t
		# 1. The dome comes back on.
		if t < T_ON:
			dome = lerpf(_from_dome, 0.0, _ease_out(t / T_ON))
		elif t < T_ON + T_SHAKE:
			# 2. The rattle: the dome lifts a little and shakes; the dice tumble.
			dome = 0.0
			if not _shook:
				_shook = true
				Kit.sound("dice_shake")
			var u := (t - T_ON) / T_SHAKE
			lift = 6.0 * sin(u * PI) + 2.0 * sin(t * 60.0)
			_tick -= delta
			if _tick <= 0.0:
				_tick = 0.06
				for i in 3:
					faces[i] = randi_range(1, 6)
					_rot[i] = randf_range(-0.8, 0.8)
					_off[i] = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.08
					_land[i] = 0.0
		else:
			# 3. The dome slides away; each die settles with a small bounce.
			lift = 0.0
			var v := (t - T_ON - T_SHAKE) / T_OFF
			dome = _ease_quint(clampf(v, 0.0, 1.0))
			for i in 3:
				var start := T_ON + T_SHAKE + float(i) * T_LAND
				var p := clampf((t - start) / 0.25, 0.0, 1.0)
				if p > 0.0 and not _landed[i]:
					_landed[i] = true
					faces[i] = int(_final[i])
					Kit.sound("dice_land")
				if _landed[i]:
					_land[i] = p
					_rot[i] = lerpf(_rot[i], 0.0, p)
					_off[i] = (_off[i] as Vector2).lerp(Vector2.ZERO, p)
		queue_redraw()
		if t >= _len():
			_running = false
			dome = 1.0
			for i in 3:
				faces[i] = int(_final[i])
				_rot[i] = 0.0
				_off[i] = Vector2.ZERO
				_land[i] = 1.0
			queue_redraw()
			if _done.is_valid():
				_done.call()

	static func _ease_out(x: float) -> float:
		return 1.0 - pow(1.0 - x, 3.0)

	static func _ease_quint(x: float) -> float:
		return 1.0 - pow(1.0 - x, 5.0)

	func _draw() -> void:
		var R := minf(size.x * 0.5, size.y * 0.72)
		if R < 20.0:
			return
		var c := Vector2(size.x * 0.5, size.y * 0.56)
		var brass: Color = UI.BRASS
		var brass_hi: Color = UI.BRASS_HI
		var brass_lo: Color = UI.BRASS_LO
		var walnut: Color = UI.WALNUT
		# Plinth: a soft shadow on the felt, a walnut foot, a brass ring, the tray.
		var ey := 0.42   # the plinth is seen from a little above
		_ellipse(c + Vector2(0, R * 0.14), R * 0.86, R * 0.86 * ey, Color(UI.INK, 0.45))
		_ellipse(c + Vector2(0, R * 0.08), R * 0.8, R * 0.8 * ey, walnut.darkened(0.3))
		_ellipse(c + Vector2(0, R * 0.05), R * 0.8, R * 0.8 * ey, walnut)
		_ellipse_arc(c + Vector2(0, R * 0.05), R * 0.79, R * 0.79 * ey, PI * 1.1, PI * 1.9, Color(UI.WALNUT_GRAIN, 0.7), 1.2)   # varnish
		_ellipse(c, R * 0.77, R * 0.77 * ey, Color(UI.INK, 0.5))
		# The brass ring, a CasinoDecor bevel seen from above (squashed).
		draw_set_transform(c - Vector2(0, R * 0.015), 0.0, Vector2(1.0, ey))
		CasinoDecor.brass_ring(self, Vector2.ZERO, R * 0.62, R * 0.75)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_ellipse(c - Vector2(0, R * 0.02), R * 0.62, R * 0.62 * ey, UI.FELT_EDGE)
		_ellipse(c - Vector2(0, R * 0.01), R * 0.58, R * 0.58 * ey, UI.FELT_MID)
		# The dice, in a triangle in the tray.
		var s := R * 0.3
		var spots := [Vector2(-0.3, 0.04), Vector2(0.3, 0.04), Vector2(0.0, -0.2)]
		var order := [2, 0, 1]   # the back die first
		for i in order:
			var p: Vector2 = c + Vector2(spots[i].x * R + (_off[i] as Vector2).x * R, (spots[i].y + (_off[i] as Vector2).y) * R - s * 0.2)
			var bounce := 0.0 if float(_land[i]) >= 1.0 else absf(sin(float(_land[i]) * PI * 2.0)) * (1.0 - float(_land[i])) * s * 0.35
			SicBoPage.draw_die(self, p - Vector2(0, bounce), s, int(faces[i]), float(_rot[i]))
		# The dome: clear glass with a brass band and knob. It slides up and fades.
		var da := 1.0 - dome
		if da <= 0.01:
			return
		var dc := c - Vector2(0, R * 0.02 + lift + dome * R * 0.5)
		var dr := R * 0.66
		var pts := PackedVector2Array()
		for k in 33:
			var a := PI + PI * float(k) / 32.0
			pts.append(dc + Vector2(cos(a) * dr, sin(a) * dr * 0.95))
		for k in 17:
			var a := PI * float(k) / 16.0
			pts.append(dc + Vector2(cos(a) * dr, sin(a) * dr * ey))
		draw_colored_polygon(pts, Color(UI.TEXT, 0.1 * da))
		var rim := PackedVector2Array()
		for k in 33:
			var a := PI + PI * float(k) / 32.0
			rim.append(dc + Vector2(cos(a) * dr, sin(a) * dr * 0.95))
		draw_polyline(rim, Color(UI.TEXT, 0.45 * da), 1.5, true)
		# Glints on the glass.
		_arc_on(dc, dr * 0.86, dr * 0.82, PI * 1.12, PI * 1.38, Color(UI.TEXT.lightened(0.5), 0.55 * da), maxf(2.0, R * 0.035))
		_arc_on(dc, dr * 0.7, dr * 0.66, PI * 1.62, PI * 1.72, Color(UI.TEXT.lightened(0.5), 0.3 * da), maxf(1.5, R * 0.02))
		# The brass band at its foot and the knob on top.
		_ellipse_arc(dc, dr, dr * ey, 0.0, TAU, Color(brass, da), maxf(3.0, R * 0.05))
		_ellipse_arc(dc - Vector2(0, R * 0.012), dr, dr * ey, PI * 1.05, PI * 1.95, Color(brass_hi, da), 1.4)
		var kp := dc - Vector2(0, dr * 0.95 + R * 0.05)
		draw_circle(kp + Vector2(0, R * 0.05), R * 0.05, Color(brass_lo, da))
		draw_circle(kp, R * 0.07, Color(brass, da))
		draw_circle(kp - Vector2(R * 0.022, R * 0.025), R * 0.025, Color(brass_hi, da))

	func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for k in 48:
			var a := TAU * float(k) / 48.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		draw_colored_polygon(pts, col)

	func _ellipse_arc(c: Vector2, rx: float, ry: float, a0: float, a1: float, col: Color, w: float) -> void:
		var pts := PackedVector2Array()
		for k in 41:
			var a := lerpf(a0, a1, float(k) / 40.0)
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		draw_polyline(pts, col, w, true)

	func _arc_on(c: Vector2, rx: float, ry: float, a0: float, a1: float, col: Color, w: float) -> void:
		_ellipse_arc(c, rx, ry * 0.95, a0, a1, col, w)


class _Table extends Control:
	## The table under the boxes, all CasinoDecor: a walnut rail, deep felt
	## under its lamp, a brass inlay, the printed frame, and on a computer a
	## warm spotlight under the dome and the SIC BO sign on the wall above the
	## rail (a marquee whose bulbs chase in `lights`, a CasinoDecor.Lights
	## over it, placed by _layout_full). Static: it redraws only on a resize.
	var page: SicBoPage
	var felt_rect := Rect2()
	var band_rect := Rect2()
	var mat_rect := Rect2()
	var sign_rect := Rect2()
	var lights: CasinoDecor.Lights

	func _init(p: SicBoPage) -> void:
		page = p
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		lights = CasinoDecor.Lights.new(SIGN_BULBS, SIGN_INSET)
		lights.visible = false
		add_child(lights)

	func flash() -> void:
		## A big win: the sign's bulbs flash (Reduce Motion: they stay lit).
		if lights.visible and not Motion.reduced():
			lights.flash(2.4)

	func _draw() -> void:
		var r := felt_rect
		if r.size.x < 60.0 or r.size.y < 60.0:
			return
		var full := page._full
		var rail := clampf(r.size.x * 0.018, 14.0, 24.0) if full else 7.0
		var radius := clampf(r.size.y * 0.06, 16.0, 40.0) if full else 18.0
		CasinoDecor.wood_rail(self, r, radius, rail)
		var felt := r.grow(-rail)
		var fr := maxf(6.0, radius - rail)
		CasinoDecor.felt(self, felt, fr)
		# The brass inlay where the felt meets the wood, lit along the top.
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(felt.grow(0.5), fr + 0.5)), Color(UI.BRASS_LO, 0.9), 1.4, true)
		draw_polyline(CasinoGame._top_edge(felt.grow(0.5), fr + 0.5), Color(UI.BRASS_HI, 0.55), 1.0, true)
		if not full:
			return
		# Printed: a double line round the boxes.
		var m := mat_rect.grow(8.0)
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(m, 10.0)), SicBoPage.ink(0.45), 1.2, true)
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(m.grow(4.0), 13.0)), SicBoPage.ink(0.25), 1.0, true)
		# The band: a warm spotlight under the dome (it stays on the felt).
		var dc := page._dome.position + page._dome.size * Vector2(0.5, 0.6)
		var lr := minf(page._dome.size.x * 0.62, (dc.y - felt.position.y) * 1.2)
		CasinoDecor.light_pool(self, dc, lr, 0.12)
		_sign()

	func _sign() -> void:
		## SIC BO in red neon in a lit sign above the table: a dark box in a brass
		## frame, bulb sockets round it (`lights` draws the bulbs and chases
		## them), the word in neon as big as the box allows.
		var s := sign_rect
		if s.size.x < 80.0:
			return
		draw_colored_polygon(UI.rounded_rect_poly(s.grow(2.0), 12.0), Color(UI.VIGNETTE, 0.5))   # its shadow on the felt
		draw_colored_polygon(UI.rounded_rect_poly(s, 10.0), UI.WALNUT_DARK.darkened(0.4))
		CasinoDecor.brass_rect(self, s, 10.0, 3.0)
		CasinoDecor.bulbs(self, s.grow(-SIGN_INSET), SIGN_BULBS, -2)
		var room := s.grow(-SIGN_INSET - 8.0)
		var f: Font = UI.DISPLAY
		var fs := int(clampf(room.size.y * 0.95, 16.0, 56.0))
		var tw := f.get_string_size("SIC BO", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > room.size.x - 8.0:
			fs = maxi(12, int(float(fs) * (room.size.x - 8.0) / tw))
		var base := room.position.y + room.size.y * 0.5 + float(fs) * 0.36
		CasinoDecor.neon_text(self, f, Vector2(s.position.x, base), "SIC BO", fs, UI.NEON, 1.0, s.size.x)


