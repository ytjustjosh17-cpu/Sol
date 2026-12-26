class_name CasinoGame
extends Page
## The shared frame for every casino game, so all nine tables work the same:
##   title row    the game's name and an "i" (rules and pays, in a sheet)
##   status row   chips (as the page wants them shown), max bet, this round's
##                win counting up in gold, and "+" to buy chips
##   area         the game itself; it takes the height that is left
##   dock         bet bar or chip tray, an optional row of quiet buttons, and
##                ONE primary button, 56 px, its bottom just above the nav bar
## Subclasses write build_game() (not build()) and fill `area` and `dock`.
##
## Two layouts, picked in ONE place (_wants_beside) from the live page size:
##   under   (phones upright) title, status, game, dock down the page
##   beside  (short or wide-and-sideways: a phone or tablet on its side)
##           the game on the left takes all the height; title, status and dock
##           stack in a 340 px column on the right, the main button at its foot
## On big screens the game never stretches: board_max() caps the board (each
## game can say its own shape) and the whole table is centred on the page.
## Turning, folding or resizing only moves these nodes between the layouts:
## nothing is rebuilt, so a round in play, its stake and the chips are never
## touched.
##
## Colour rule (design pass): the primary is a TEXT fill; RED only for the one
## live action (Cash out while climbing) or the winning thing; GOLD for wins.
## A computer never fills a button red: the live one is TEXT with a red edge.

const GO_FS := 20   # SPIN on the 56 main button of the reel games (off the scale, named: R19)
const PRIMARY_H := 56.0
const CONFETTI_X := 10.0          # a win this many times the stake gets confetti

var status: StatusRow
var area: VBoxContainer
var dock: VBoxContainer
var info_b: Button
var title_row: HBoxContainer
var split: HBoxContainer      # beside: [area | side]
var side: VBoxContainer       # beside: title, status, dock
const SIDE_W := 340.0   # room for the bet bar's six buttons
const BOARD_MIN_W := 300.0    # beside only when the game still gets this much
const SHORT_H := 480.0        # a page lower than this puts the controls beside (phone sideways)
const BOARD_MAX := Vector2(620, 620)   # default cap on the game area (see board_max())
var beside := false           # the frame's layout right now; games read this, never Kit.landscape
var _v_extra := 0.0           # spare height on a tall screen, split above and below the table
var auto_on := false         # autoplay (slots), shared so leaving always stops it
var _gap: Control             # the page's 48 px top gap (room for the cash pill)
var _band := false            # portrait: title and "i" sit in that gap, left of the cash pill
var _band_spacer: Control
var auto_left := 0
## The slot machines' one bar (1.11.x, slot_bar()): chips and win sit at the
## top of the dock on a phone or tablet, right above the bet and Spin.
var status_in_dock := false


func _init(t := "", _back := true) -> void:   # pushed page: back in the bottom bar (R10)
	super(t, true)
	add_to_group(SCREEN_GROUP)


const SCREEN_GROUP := "casino_screen"   # the lobby and every game: the murmur plays while one shows


# ---- test seed (tests only; W7) ----------------------------------------------
## UI tests set this so every game deals the same rounds on every run (random
## picks made the casino suites flaky). -1, the default and always so in play,
## leaves each game's maths random. Each page gets its own seed from it.
static var test_seed := -1
static var _test_pages := 0


func _seed_for_test() -> void:
	if test_seed < 0:
		return
	_test_pages += 1
	for p in get_property_list():
		if not (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v = get(String(p["name"]))
		if v is Object and is_instance_valid(v) and "rng" in v and v.rng is RandomNumberGenerator:
			v.rng.seed = test_seed * 1000 + _test_pages
# ---- end test seed -------------------------------------------------------------


func build() -> void:
	_seed_for_test()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED   # the table never scrolls while you play...
	# ...unless it can't fit (a 320 x 568 phone at Large or Extra text, 1.11.12:
	# Spin sat under the tab bar with no way to reach it): then it scrolls.
	resized.connect(func(): Kit.layout_soon(_fit_scroll))
	scroll.get_child(0).minimum_size_changed.connect(func(): Kit.layout_soon(_fit_scroll))
	if body.get_child_count() > 0 and not (body.get_child(0) is Label):
		_gap = body.get_child(0) as Control
	# Fill the screen, so the dock sits on the bottom bar on every game.
	var margin := body.get_parent() as Control
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if Kit.desktop:
		_desk_header()   # the title is the page header's; Rules sits at its right
	else:
		_title_row()
	status = StatusRow.new()
	if not in_jackpot():
		status.hide_jackpot()
	status.jackpot_pressed.connect(show_jackpot)
	body.add_child(status)
	area = VBoxContainer.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.add_theme_constant_override("separation", 10)
	body.add_child(area)
	dock = VBoxContainer.new()
	dock.add_theme_constant_override("separation", 8)
	body.add_child(dock)
	split = HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	split.visible = false
	body.add_child(split)
	side = VBoxContainer.new()
	side.custom_minimum_size.x = SIDE_W
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	if Kit.desktop:
		_desk_frame()
	build_game()
	if Kit.desktop:
		_desk_keys_line()
	_apply_layout()
	Kit.layout_changed.connect(func(_l: bool): _apply_layout())
	Game.desk_away_changed.connect(_on_desk_away)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			stop_auto()
		_ambience())
	tree_exiting.connect(func():
		if not Kit.moving_pages:
			stop_auto())   # r6: a turn moves the page, it isn't left
	tree_exiting.connect(_ambience.bind(true))
	_ambience()


func _ambience(leaving := false) -> void:
	## The room murmur plays while a game is on screen (the lobby starts it);
	## when this game goes, it stops unless another casino page still shows.
	if not is_inside_tree():
		return
	if is_visible_in_tree() and not leaving:
		if Kit.sfx != null:
			Kit.sfx.ambience(true)
		return
	var tr := get_tree()
	(func(): CasinoGame.sync_ambience(tr)).call_deferred()


static func sync_ambience(tree: SceneTree) -> void:
	## On while any casino page (the lobby or a game) is on screen, else off.
	## Safe to call any time; the lobby may call it too. Only the pages in
	## SCREEN_GROUP are looked at (games join it; the lobby joins through its
	## speaker button, CasinoDecor.MuteButton), never the whole tree.
	if tree == null or tree.root == null or Kit.sfx == null:
		return
	var on := false
	for n in tree.get_nodes_in_group(SCREEN_GROUP):
		if n is Control and (n as Control).is_visible_in_tree() and not n.is_queued_for_deletion():
			on = true
			break
	Kit.sfx.ambience(on)


func build_game() -> void:
	pass


func _title_row() -> void:
	if _title_label == null:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	title_row = row
	var at := _title_label.get_index()
	body.remove_child(_title_label)
	body.add_child(row)
	body.move_child(row, at)
	row.add_child(_title_label)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.custom_minimum_size.y = 48
	_fit_title()
	info_b = UI.pill("", UI.RAISED, UI.TEXT, 15, 24)
	info_b.custom_minimum_size = Vector2(48, 48)
	info_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ic := Icon.new("info", UI.TEXT, 22.0)
	ic.position = Vector2(13, 13)
	info_b.add_child(ic)
	info_b.pressed.connect(func():
		Kit.tick()
		show_info())
	Kit.press_fx(info_b)
	row.add_child(info_b)
	# The casino's speaker beside the "i", only when the row has room for it
	# as it is (it never shrinks the title or moves the game: _fit_mute).
	mute_b = CasinoDecor.mute_button(true)
	mute_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mute_b.visible = false
	row.add_child(mute_b)
	# Portrait band mode: a spacer keeps the row clear of the cash pill.
	_band_spacer = Control.new()
	_band_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band_spacer.visible = false
	_band_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_band_spacer)
	# Twice a second the band re-checks it still fits: the cash pill grows as
	# cash does (it then falls back to its own row).
	var tm := Timer.new()
	tm.wait_time = 0.5
	tm.autostart = true
	tm.timeout.connect(func():
		if _band != _band_fits():
			_apply_layout()
		else:
			_fit_mute())
	add_child(tm)


func _fit_title() -> void:
	## Tanker 36, smaller for a long name so it stays on one line (beside, the
	## title shares the 340 px side column).
	if _title_label == null or Kit.desktop:   # a computer: the page header sizes it
		return
	if _band:
		_title_label.add_theme_font_size_override("font_size", _band_font())
		return
	var avail := (SIDE_W if beside else _frame_w()) - 56.0
	var fs := 30 if beside else 36
	while fs > 22 and UI.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > avail:
		fs -= 2
	_title_label.add_theme_font_size_override("font_size", fs)


func _pill_w() -> float:
	## How wide the cash pill at the top right is right now (it grows with cash).
	if not is_inside_tree():
		return 160.0
	var p := get_tree().root.find_child("CashPill", true, false) as Control
	return p.size.x if p != null and p.visible else 0.0


# ---- the frame: one place decides the layout and the table's size ----------------

func board_max() -> Vector2:
	## The biggest the game area gets on a big screen. Games with another
	## shape override this. Phones never reach it.
	return BOARD_MAX


func _page_size() -> Vector2:
	## The page's own size (not the screen's: a rail or a split window take
	## some), or a fair guess before the first layout.
	if size.x > 1.0 and size.y > 1.0:
		return size
	var s := Kit.screen()
	if Kit.desktop:
		s.x -= Kit.nav_space()
		s.y -= Kit.TOPBAR_H
	elif Kit.rail:
		s.x -= Kit.RAIL_W
	return s


func _side_m() -> float:
	## Side margin: 16 on phones (also sideways, where height is short), the
	## kit's margin on bigger screens.
	if Kit.desktop:
		return Kit.margin()
	return 16.0 if _page_size().y < SHORT_H else Kit.margin()


func _wants_beside() -> bool:
	## Beside when the page is short (a phone on its side), or wide and wider
	## than tall (a tablet or window sideways), and the game still gets a fair
	## width next to the 340 px column. A tall page (a tablet upright) keeps the
	## controls under the game: the board gets more room that way.
	## A computer: always beside (the controls are a rail on the right) unless
	## the page is as narrow as the inspector.
	var p := _page_size()
	if Kit.desktop:
		return p.x - 2.0 * _side_m() >= BOARD_MIN_W + DESK_GAP + DESK_RAIL_W
	var fits := p.x - 2.0 * _side_m() >= BOARD_MIN_W + 16.0 + SIDE_W
	return fits and (p.y < SHORT_H or (Kit.wide and p.x > p.y))


func _frame_w() -> float:
	## Width of the whole table (game plus side column when beside), capped so
	## it never stretches across a tablet.
	if Kit.desktop and beside:
		# A computer: the whole page, edge to edge (the room fills round the
		# table, and the stage grows the board to fill it).
		return _page_size().x - 2.0 * _side_m()
	var bm := board_max()
	var cap := bm.x + 16.0 + SIDE_W if beside else bm.x
	return minf(_page_size().x - 2.0 * _side_m(), cap)


func _right_m() -> float:
	## Space between the table's right edge and the page's.
	return (_page_size().x - _frame_w()) * 0.5


func _band_room() -> float:
	## Width left of the cash pill for the title and its "i": the table's
	## width upright, the side column's beside.
	return (SIDE_W if beside else _frame_w()) - maxf(0.0, _pill_w() + 32.0 - _right_m())


func _band_font() -> int:
	var fs := 26
	while fs > 20 and UI.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > _band_room() - 56.0:
		fs -= 1
	return fs


func _band_fits() -> bool:
	## The title (at least 20 px) and the 48 px "i" fit beside the cash pill,
	## and the table starts at the top (on a tall screen it is centred).
	return title_row != null and _v_extra < 1.0 and UI.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 56.0 <= _band_room()


func _move(n: Control, to: Control) -> void:
	if n == null or n.get_parent() == to:
		return
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	to.add_child(n)


func _apply_layout() -> void:
	## Under: title, status, area, dock down the page. Beside: area on the
	## left, the rest in a column on the right. Only re-parents; never rebuilds.
	if split == null or area == null:
		return
	beside = _wants_beside()
	if beside and _stage != null:
		# A computer: the board centred on a stage, the controls in a rail.
		_move(area, _stage)
		_move(side, _rail_box)
	if beside:
		if _stage == null:
			_move(area, split)
			_move(side, split)
		for n in [title_row, status, dock]:
			if n == status and _status_docked():
				continue
			_move(n, side)
		# The dock sits at the foot of the side column.
		var spacer := side.get_node_or_null("DockSpacer")
		if spacer == null:
			spacer = Control.new()
			spacer.name = "DockSpacer"
			spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			side.add_child(spacer)
		if _desk_info != null:
			side.move_child(_desk_info, side.get_child_count() - 1)   # rules and pays above the spare room
		if _desk_play != null:
			side.move_child(_desk_play, side.get_child_count() - 1)   # then your numbers at this game
		if _keys_more != null:
			side.move_child(_keys_more, side.get_child_count() - 1)   # then the game's other keys
		if _desk_recent != null:
			side.move_child(_desk_recent, side.get_child_count() - 1)   # then this visit's rounds, in the spare room
		side.move_child(spacer, side.get_child_count() - 1)
		side.move_child(dock, side.get_child_count() - 1)
		if _keys_l != null:
			_move(_keys_l, side)
			side.move_child(_keys_l, side.get_child_count() - 1)
		area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.visible = true
	else:
		var order := [title_row, area, dock] if _status_docked() else [title_row, status, area, dock]
		for n in order:
			_move(n, body)
		var i := 1   # after the gap that keeps clear of the cash pill
		for n in order:
			if n != null:
				body.move_child(n, i)
				i += 1
		split.visible = false
	if _status_docked():
		_move(status, dock)
		dock.move_child(status, 0)
	if _keys_l != null:
		_keys_l.visible = beside
	layout_changed_game(beside)   # games move their own rows first: they count in the height
	if Kit.desktop and beside:
		_desk_rail_order()
	if Kit.desktop:
		_desk_sizes(side if beside else body)
	_measure_v()
	# The title and "i" sit in the top band, left of the cash pill, when they
	# fit: the game gains the height of a whole row.
	_band = _band_fits()
	if _gap != null:
		_gap.visible = not _band
	if _band_spacer != null:
		_band_spacer.visible = _band
		_band_spacer.custom_minimum_size.x = maxf(0.0, _pill_w() + 28.0 - _right_m())
	if _title_label != null:
		_title_label.size_flags_horizontal = Control.SIZE_FILL if _band else Control.SIZE_EXPAND_FILL
	_fit_title()
	_fit_mute()
	_fit_column()


func _status_docked() -> bool:
	## A computer keeps its own rail order (the chips already sit above the bet).
	return status_in_dock and not Kit.desktop and status != null and dock != null


func slot_bar(bet: BetBar, bonus: Button, auto_b: Button, go: Button, quick: Button, extra: Button = null) -> void:
	## One bar for every slot machine (1.11.x, the same on all four):
	##   chips | win | Buy             (the status row, moved into the dock)
	##   - bet +  (tap it to type)  | Buy bonus box: price, "NN× bet"
	##   Auto | the big Spin | Quick   (extra: a computer's 2× chance)
	## The Info button stays top right; a computer adds the keys line under it.
	status_in_dock = true
	bet.mx.visible = false   # Max is in the typed bet (tap the amount)
	bet.half.visible = false
	bet.dbl.visible = false
	var top := HBoxContainer.new()
	top.name = "BetRow"
	top.add_theme_constant_override("separation", 6 if not Kit.desktop else 4)
	bet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bet.size_flags_stretch_ratio = 2.0
	top.add_child(bet)
	bonus.custom_minimum_size = Vector2(78, 52)
	bonus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bonus.size_flags_stretch_ratio = 1.0
	if Kit.desktop:
		# A computer's rail: the bet has the row to itself, then the Bonus
		# buy (with a game's extra, Sun Forge's 2× chance) on its own row,
		# so its price and "NN× bet" read on one line each and never clip.
		dock.add_child(top)
		var brow := HBoxContainer.new()
		brow.name = "BonusRow"
		brow.add_theme_constant_override("separation", 8)
		bonus.custom_minimum_size = Vector2(0, DESK_BONUS_H)
		bonus.set_meta("desk_sized", true)
		bonus.size_flags_stretch_ratio = 2.0
		brow.add_child(bonus)
		if extra != null:
			extra.custom_minimum_size = Vector2(0, DESK_BONUS_H)
			extra.set_meta("desk_sized", true)
			extra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			extra.size_flags_stretch_ratio = 1.0
			brow.add_child(extra)
			extra = null
		dock.add_child(brow)
	else:
		top.add_child(bonus)
		dock.add_child(top)
	var row: Array = [auto_b]
	if extra != null:
		row.append(extra)
	row.append_array([go, quick])
	for b in row:
		if b != go:
			(b as Control).custom_minimum_size = Vector2(64, PRIMARY_H)
			(b as Control).size_flags_horizontal = Control.SIZE_FILL
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick.size_flags_vertical = Control.SIZE_FILL
	var h := dock_row(row)
	h.name = "GoRow"


func _fit_mute() -> void:
	## A phone: the speaker shows beside the "i" when the title (at the size
	## it already has) and both buttons fit in the row; else it stays out, so
	## nothing else moves. (The lobby's speaker is always there.)
	if Kit.desktop or mute_b == null or title_row == null or _title_label == null:
		return
	var fs := _title_label.get_theme_font_size("font_size")
	var tw := UI.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var sep := float(title_row.get_theme_constant("separation"))
	var room := SIDE_W if beside else _frame_w()
	if _band:   # the spacer that keeps clear of the cash pill
		room -= maxf(0.0, _pill_w() + 28.0 - _right_m()) + sep
	var on := tw + 2.0 * (48.0 + sep) + 2.0 <= room
	if mute_b.visible != on:
		mute_b.visible = on


func _desk_rail_order() -> void:
	## A computer's rail, top to bottom: the game's own rows, your numbers
	## here and this visit's rounds (as many as fit fill the middle), spare
	## room, then chips and win just above the bet bar and the main button,
	## the keys at the foot. No gap between the money and the button that bets it.
	var tail: Array = [_desk_info, _desk_play, _keys_more, _desk_recent, side.get_node_or_null("DockSpacer"), status, _rail_trim, dock, _keys_l]
	if status_in_dock:
		# The slots (1.11.x): a control panel first, as a PC slot is played:
		# chips and win, the bet, the Bonus buy, Auto, Spin and Quick, the
		# keys line; then your numbers here and this visit's rounds, which
		# grow into the room under them; the jackpot's share is a quiet
		# line at the foot. The other keys are in the keys line's tooltip.
		tail = [status, dock, _keys_l, _desk_info, _desk_play, _desk_recent, side.get_node_or_null("DockSpacer"), _rail_trim, _keys_more]
		status.queue_redraw()
		# The panel ends at its content (it grows as this visit's rounds
		# come in), so no empty box hangs under the stats.
		_rail.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var head: Array = []
	for c in side.get_children():
		if not tail.has(c):
			head.append(c)
	var i := 0
	for n in head + tail:
		if n != null and (n as Node).get_parent() == side:
			side.move_child(n, i)
			i += 1


func layout_changed_game(_beside: bool) -> void:
	## Games that need more than the frame's move (e.g. rows that go to the
	## side column) override this. `beside` is already set.
	pass


const BOARD_LEAST_H := 520.0   # pages shorter than this (units); a 320 x 568 phone is taller and never scrolls


func short_board() -> Control:
	## The table of a game that has no least height of its own (it fills what
	## is left of the page), for _fit_board().
	return null


func board_least() -> float:
	## The least height that table can be played at.
	return 0.0


func _fit_board() -> void:
	## r8: in a split screen, or on a small phone held sideways, nothing was
	## left of the page and the table shrank to nothing. It keeps a height you
	## can play at and the page scrolls. A phone held upright fits without. Beside the controls it has the page's
	## whole height, and a computer sizes its own.
	var b := short_board()
	if b == null or Kit.desktop:
		return
	var h := board_least() if not beside and _page_size().y < BOARD_LEAST_H else 0.0
	if absf(b.custom_minimum_size.y - h) > 0.5:
		b.custom_minimum_size.y = h


func see_table() -> void:
	## A round to watch has started: on a page that scrolls, bring the table
	## into view (the button that started it is under it).
	var b := short_board()
	if b == null or not is_instance_valid(scroll) or scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
		return
	var top := b.get_global_rect().position.y - scroll.get_global_rect().position.y
	scroll.scroll_vertical += int(top - SEE_TOP)


const SEE_TOP := 64.0   # clear of the cash pill


func _measure_v() -> void:
	## Spare height on a tall screen: the game is at most board_max().y high
	## (plus the rows above and below it when upright), centred in the rest.
	## Counted with the top gap shown, so the band can't flip it back and forth.
	_v_extra = 0.0
	if body == null or area == null or Kit.desktop:   # a computer: the stage centres the board
		return
	var gap_h := 0.0
	if _gap != null and not _gap.visible:
		gap_h = _gap.get_combined_minimum_size().y + float(body.get_theme_constant("separation"))
	var rows := body.get_combined_minimum_size().y + gap_h
	var game_h := board_max().y
	if beside:
		rows -= split.get_combined_minimum_size().y
		game_h = maxf(game_h, side.get_combined_minimum_size().y)
	else:
		rows -= area.get_combined_minimum_size().y
	var avail := _page_size().y - 4.0 - _bottom_m()
	_v_extra = maxf(0.0, avail - (rows + game_h))


func _bottom_m() -> float:
	## Room for the tab bar when there is one; just a little off the edge when
	## the tabs are a rail on the left. A short phone keeps a tighter gap above
	## the back button (76 high), so the main button gets the room.
	if Kit.desktop:
		return 20.0
	return 12.0 if Kit.rail else (BOTTOM_COMPACT if compact else 104.0)


const COMPACT_H := 700.0      # an upright phone under this many units high is a short one (a 320 x 568 at Normal is 639)
const BOTTOM_COMPACT := 88.0
var compact := false          # a short phone upright: tighter gaps, smaller art (set_tight)


func _wants_compact() -> bool:
	return not Kit.desktop and not Kit.rail and not beside and Kit.screen().y < COMPACT_H


func _fit_compact() -> void:
	## One switch for a short phone: the rows sit closer and games shrink their
	## art (layout_compact), so the main button is on screen when the page opens.
	if body == null or area == null or dock == null:
		return
	var on := _wants_compact()
	if on == compact and _compact_done:
		return
	_compact_done = true
	compact = on
	if on:
		body.add_theme_constant_override("separation", 6)
	else:
		body.remove_theme_constant_override("separation")   # the page's own gap (overriding it moved every normal phone)
	area.add_theme_constant_override("separation", 6 if on else 10)
	dock.add_theme_constant_override("separation", 6 if on else 8)
	if results != null and results.get_parent() == area:
		results.visible = not on
	layout_compact(on)


var _compact_done := false


func layout_compact(_on: bool) -> void:
	## Games with a board that can give up some height override this.
	pass


func _fit_column() -> void:
	## The table takes the page's width up to its cap, centred; the main
	## button sits just above the tab bar (or the bottom edge, with a rail).
	if _margin == null:
		return
	if area != null and beside != _wants_beside():   # a resize crossed the line: move the nodes
		_apply_layout.call_deferred()
		return
	_fit_compact()
	_fit_board()
	_measure_v()
	if _band and _v_extra >= 1.0:   # the screen grew tall: drop the band
		_apply_layout.call_deferred()
		return
	var side_px := int((_page_size().x - _frame_w()) * 0.5)
	var right_px := side_px
	if Kit.desktop and beside:   # one left edge for every section; the spare room on the right
		side_px = int(_side_m())
		right_px = int(maxf(_side_m(), _page_size().x - _side_m() - _frame_w()))
	_margin.add_theme_constant_override("margin_left", side_px)
	_margin.add_theme_constant_override("margin_right", right_px)
	var half := int(_v_extra * 0.5)
	_margin.add_theme_constant_override("margin_top", (8 if beside and _band else 4) + half)
	_margin.add_theme_constant_override("margin_bottom", int(_bottom_m()) + half)
	if header != null:   # a computer: the header lines up with the table
		header.offset_left = side_px
		header.offset_right = -right_px


# ---- a computer (Kit.desktop) ------------------------------------------------------
# The same frame, laid out as a PC game: from the section's left edge to the
# shared content width (desk_content_max()), the board centred on a stage that
# takes that room (never bigger than desk_board_max()), the controls in a rail
# on the right (a panel: chips, the game's own rows, then the bet and the main
# button at its foot, the keys under them), Rules in the page header. Buttons
# take desktop sizes, and the keys play: Space or Enter the main button, Up
# and Down the bet, I the rules, A autoplay, Q quick spins, Esc back. Games
# add their own in desk_key(). Phones never run any of this.

const DESK_RAIL_W := 344.0   # the rail, padding included
const DESK_GAP := 24.0       # between the stage and the rail
const DESK_BOARD_K := 1.5    # the board's cap: board_max() times this (the stage then fills past it, see Stage)
const DESK_STRETCH := 1.25   # a filling stage may make the board this much wider than its cap's shape
const DESK_GO_H := 44.0      # the main button
const DESK_BTN_H := 34.0     # every other button in the rail
const DESK_BONUS_H := 48.0   # the slots' Bonus buy row (two lines of type)
const DESK_PRICE_FS := 18    # the Bonus buy's price on a computer
var _stage: Stage
var _rail: PanelContainer
var _rail_box: MarginContainer
var _keys_l: Control   # a computer: the keys line under the main button (keys_flow)
var rules_b: Button
var mute_b: Button     # the casino's speaker: right of Rules (a computer), beside the "i" (a phone, when it fits)
var room: Room         # a computer: the dark casino room behind the game


static func rad(phone: int) -> int:
	## A button's corner: the phone's pill, or a computer's 8.
	return 8 if Kit.desktop else phone


static func desk_content_max() -> float:
	## The widest a section's content gets on a computer (the shell's number).
	return Kit.content_max()


func desk_board_max() -> Vector2:
	## The biggest the board gets on a computer (the stage is often bigger).
	return board_max() * DESK_BOARD_K


func _desk_header() -> void:
	if header_right == null:
		return
	rules_b = DeskUI.button("Rules", "secondary", "How %s plays and what it pays  (I)" % title)
	rules_b.pressed.connect(func():
		Kit.tick()
		show_info())
	header_right.add_child(rules_b)
	mute_b = CasinoDecor.mute_button()   # right of Rules, as in the lobby
	mute_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_right.add_child(mute_b)


func _desk_frame() -> void:
	_stage = Stage.new()
	_stage.cap = desk_board_max()
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(_stage)
	split.add_theme_constant_override("separation", int(DESK_GAP))
	_rail = PanelContainer.new()
	# The cashier's side of the table: a dark panel with a thin brass edge,
	# lifted off the room by a soft shadow.
	var sb := UI.box(Color(UI.PANEL, 0.94), Kit.radius())
	sb.set_border_width_all(1)
	sb.border_color = Color(UI.BRASS_LO, 0.55)
	sb.shadow_color = Color(UI.VIGNETTE, 0.5)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 6)
	_rail.add_theme_stylebox_override("panel", sb)
	_rail.custom_minimum_size.x = DESK_RAIL_W
	_rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rail.mouse_filter = Control.MOUSE_FILTER_PASS
	split.add_child(_rail)
	_rail_box = MarginContainer.new()
	for sd in ["left", "right", "top", "bottom"]:
		_rail_box.add_theme_constant_override("margin_" + sd, 16)
	_rail.add_child(_rail_box)
	side.custom_minimum_size.x = DESK_RAIL_W - 34.0
	side.add_theme_constant_override("separation", 10)
	status.desk = true
	room = Room.new(self)
	add_child(room)
	move_child(room, 0)   # behind the header and the page
	_stage.resized.connect(room.table_moved)
	_stage.sort_children.connect(room.table_moved)


func _desk_keys_line() -> void:
	## The keys this game answers, quietly under the main button; the rules
	## and pays, and your own numbers at this game, in the rail's spare room
	## (each shown only when it fits).
	var all_keys := desk_keys_full()
	_keys_l = keys_flow(desk_keys_short(all_keys, status_in_dock), DESK_RAIL_W - 34.0)
	_keys_l.mouse_filter = Control.MOUSE_FILTER_PASS   # its tooltip lists every key
	_keys_l.tooltip_text = all_keys.replace("  ·  ", "\n")
	side.add_child(_keys_l)
	_keys_more = KeysBlock.new(all_keys, status_in_dock)
	side.add_child(_keys_more)
	_desk_play = PlayStats.new(self)
	side.add_child(_desk_play)
	if in_jackpot() and not Game.night_active():   # a Casino night has no jackpot
		# The one place the jackpot's share is said (the boards don't repeat it).
		_rail_trim = UI.label(trim_text(), Kit.fs_caption(), UI.sub())
		_rail_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side.add_child(_rail_trim)
	_desk_recent = RecentRounds.new()
	_desk_recent.visible = false
	side.add_child(_desk_recent)
	resized.connect(_fit_rail_info)
	side.minimum_size_changed.connect(func(): Kit.layout_soon(_fit_rail_info))
	# How it plays and the pays live in the Rules sheet (I), not the rail:
	# the rail keeps to numbers and buttons.


var _desk_info: VBoxContainer
var _desk_play: PlayStats
var _keys_more: KeysBlock   # a computer: the game's other keys, in the rail
var _rail_trim: Label   # "3% of wins feeds the jackpot" (trim_text()), under the chips
var _desk_recent: RecentRounds
# A computer: the rounds played at each game since the app opened (game id ->
# [[stake, net], ...], newest first; a named line is [0, net, "Bonus"]).
# Not saved: the rail's "This visit".
static var _recent := {}
static var _recent_of := 0.0   # the game they were played in (its started_at)


static func recent_rounds() -> Dictionary:
	## r13: another saved game opened in the same visit has its own rounds.
	if _recent_of != Game.started_at:
		_recent_of = Game.started_at
		_recent = {}
	return _recent


func settle_mine(f: Callable) -> void:
	## A round settled as its page closes counts for its own game: the next
	## game may be open by then, and took the win in its stats (r13).
	var was := Game.casino_game
	Game.casino_game = game_id()
	f.call()
	Game.casino_game = was


const RECENT_KEEP := 10


static func keys_flow(text: String, w: float) -> HFlowContainer:
	## The keys line ("Space deal  ·  H hit  ·  ...") as a centred flow of
	## pairs: a pair never breaks over two lines, its key in brighter type.
	var f := HFlowContainer.new()
	f.alignment = FlowContainer.ALIGNMENT_CENTER
	f.add_theme_constant_override("h_separation", 14)
	f.add_theme_constant_override("v_separation", 2)
	f.custom_minimum_size.x = w
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in text.split("  ·  ", false):
		var p := String(part).strip_edges()
		var cut := p.find(" ")
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k := UI.label(p if cut < 0 else p.substr(0, cut), Kit.fs_caption(), UI.TEXT, true)
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(k)
		if cut >= 0:
			var d := UI.label(p.substr(cut + 1), Kit.fs_caption(), UI.sub())
			d.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(d)
		f.add_child(h)
	return f


static func _desk_small_text(n: Node) -> void:
	## The rules in the rail: the how-to lines at body size, pays and notes
	## a step smaller (the sheet's 15 and 13 are phone sizes).
	for c in n.get_children():
		if c is Label:
			var l := c as Label
			var big := l.has_theme_font_size_override("font_size") and l.get_theme_font_size("font_size") >= 15 and l.autowrap_mode != TextServer.AUTOWRAP_OFF
			l.add_theme_font_size_override("font_size", Kit.fs_body() if big else Kit.fs_secondary())
			if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
				l.custom_minimum_size.x = DESK_RAIL_W - 34.0   # a wrapped line needs a width up front
		_desk_small_text(c)


func _fit_rail_info() -> void:
	## Rules and pays, then your numbers here, only when the rail has the
	## height for them (the main button stays in the window).
	if _rail == null or not beside:
		return
	var sep := float(side.get_theme_constant("separation"))
	var info_h := (_desk_info.get_combined_minimum_size().y + sep) if _desk_info != null else 0.0
	var play_h := (_desk_play.get_combined_minimum_size().y + sep) if _desk_play != null else 0.0
	var rest := side.get_combined_minimum_size().y
	if _desk_info != null and _desk_info.visible:
		rest -= info_h
	if _desk_play != null and _desk_play.visible:
		rest -= play_h
	# The rail grows to fit what's in it, so measure the page, not the rail.
	var room := _page_size().y - HEADER_H - 24.0 - _bottom_m() - 32.0
	if _desk_recent != null and _desk_recent.visible:
		rest -= _desk_recent.get_combined_minimum_size().y + sep
	if status_in_dock:
		if _keys_more != null and _keys_more.visible:
			_keys_more.visible = false   # the slots: every key is in the keys line's tooltip
	var keys_h := (_keys_more.get_combined_minimum_size().y + sep) if _keys_more != null and _keys_more.has_keys() and not status_in_dock else 0.0
	if _keys_more != null and _keys_more.visible:
		rest -= _keys_more.get_combined_minimum_size().y + sep
	var info_on := _desk_info != null and rest + info_h <= room
	var play_on := _desk_play != null and rest + (info_h if info_on else 0.0) + play_h <= room
	var used := rest + (info_h if info_on else 0.0) + (play_h if play_on else 0.0)
	var keys_on := keys_h > 0.0 and used + keys_h <= room
	if keys_on:
		used += keys_h
	if _desk_info != null and _desk_info.visible != info_on:
		_desk_info.visible = info_on
	if _desk_play != null and _desk_play.visible != play_on:
		_desk_play.visible = play_on
	if _keys_more != null and _keys_more.visible != keys_on:
		_keys_more.visible = keys_on
	# This visit's rounds take what is left, as many rows as fit.
	if _desk_recent != null:
		var left := room - used - sep - _desk_recent.head_h()
		var rows := clampi(int(floorf(left / RecentRounds.ROW_H)), 0, RECENT_KEEP)
		var list: Array = recent_rounds().get(game_id(), [])
		var on := rows >= 1 and not list.is_empty()
		_desk_recent.paint(list, rows)
		if _desk_recent.visible != on:
			_desk_recent.visible = on


## win_fx adds each round to "This visit" unless a page turns this off
## (free spins: the page notes the feature as one pay-out line instead).
var note_rounds := true
var last_jp := 0.0   # the jackpot the last win_fx paid (0 for none)


func note_line(what: String, net: float) -> void:
	## A computer: a named line in "This visit" ("Bonus", "Bonus pay-out").
	_note(0.0, net, what)


func _note_round(stake: float, net: float) -> void:
	## A computer: a round ended (win_fx), so the rail's list gains it.
	if not note_rounds or stake <= 0.0:
		return
	_note(stake, net, "")


func _note(stake: float, net: float, what: String) -> void:
	## Kept on a phone too (ten small entries a game; only the PC rail shows them).
	var gid := game_id()
	var list: Array = recent_rounds().get(gid, [])
	list.push_front([stake, net, what] if what != "" else [stake, net])
	if list.size() > RECENT_KEEP:
		list.resize(RECENT_KEEP)
	_recent[gid] = list
	if _desk_recent != null:
		_fit_rail_info()


class KeysBlock extends VBoxContainer:
	## A computer's rail: every key the game answers besides the four under
	## the main button (Space, I, M, Esc), one per row, the key on the left in
	## brighter type and what it does beside it. Shown only when it fits.
	var _n := 0

	func _init(full: String, bets := false) -> void:
		add_theme_constant_override("separation", 6)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var short := CasinoGame.desk_keys_short(full, bets).split("  ·  ", false)
		var rows: Array = []
		for part in full.split("  ·  ", false):
			var p := String(part).strip_edges()
			if p == "" or Array(short).has(p):
				continue
			rows.append(p)
		_n = rows.size()
		visible = _n > 0
		if _n == 0:
			return
		add_child(DeskUI.hairline())
		add_child(DeskUI.caption("Keys"))
		for p in rows:
			var cut := String(p).find(" ")
			if String(p).substr(cut + 1).begins_with("to "):   # "1 to 5 hold": the key is "1 to 5"
				cut = String(p).find(" ", cut + 4)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 12)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var k := UI.label(p if cut < 0 else String(p).substr(0, cut), Kit.fs_secondary(), UI.TEXT, true)
			k.custom_minimum_size.x = 92.0
			k.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(k)
			if cut >= 0:
				var d := UI.label(String(p).substr(cut + 1), Kit.fs_secondary(), UI.sub())
				d.mouse_filter = Control.MOUSE_FILTER_IGNORE
				h.add_child(d)
			add_child(h)

	func has_keys() -> bool:
		return _n > 0


class RecentRounds extends VBoxContainer:
	## A computer's rail: the rounds played here since the app opened, newest
	## first, each its stake and what it came to (gold for a win, quiet for a
	## loss). Fed at each round's end (win_fx), never ahead of the reveal.
	const ROW_H := 24.0
	var _rows: VBoxContainer
	var _sig := ""

	func _init() -> void:
		add_theme_constant_override("separation", 8)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(DeskUI.hairline())
		add_child(DeskUI.caption("This visit"))
		_rows = VBoxContainer.new()
		_rows.add_theme_constant_override("separation", 0)
		_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_rows)

	func head_h() -> float:
		## Its height with no rows (the line and the caption).
		var sep := float(get_theme_constant("separation"))
		return get_child(0).get_combined_minimum_size().y + get_child(1).get_combined_minimum_size().y + 2.0 * sep

	func paint(list: Array, rows: int) -> void:
		var n := mini(rows, list.size())
		var sig := "%d|%s" % [n, str(list.slice(0, n))]
		if sig == _sig:
			return
		_sig = sig
		for c in _rows.get_children():
			_rows.remove_child(c)
			c.queue_free()
		for i in n:
			var stake := float(list[i][0])
			var net := float(list[i][1])
			var what := String(list[i][2]) if (list[i] as Array).size() > 2 else ""
			var r := HBoxContainer.new()
			r.custom_minimum_size.y = ROW_H
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var l := UI.label(what if what != "" else "Bet " + Game.money_short(stake), Kit.fs_secondary(), UI.sub())
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			r.add_child(l)
			var won := net > 0.004
			var amt := Game.money(absf(net)) if what != "" else Game.money_short(absf(net))   # a named line in full: "Bonus  -£1,000,000"
			var t := ("+" if won else ("-" if net < -0.004 else "")) + amt
			var v := UI.label(t, Kit.fs_secondary(), UI.GOLD if won else UI.sub(), won)
			v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			r.add_child(v)
			_rows.add_child(r)


class PlayStats extends VBoxContainer:
	## A computer's rail: your own numbers at this game (rounds, result,
	## best win), so the rail's middle says something. Reads the per-game
	## stats twice a second (a timer that runs only while shown); draws
	## nothing new unless they changed, and never while a round plays out
	## (game.is_busy()): the stake and pay are booked at the start, so a
	## refresh then would tell the result before the reveal.
	var game: CasinoGame
	var _vals := {}
	var _none: Label
	var _row: HBoxContainer
	var _sig := "-"
	var _timer: Timer

	func _init(g: CasinoGame) -> void:
		game = g
		add_theme_constant_override("separation", 8)
		add_child(DeskUI.hairline())
		add_child(DeskUI.caption("This game"))
		_none = UI.label("No rounds yet", Kit.fs_secondary(), UI.sub())
		_none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_none.custom_minimum_size.x = DESK_RAIL_W - 34.0
		add_child(_none)
		_row = HBoxContainer.new()
		_row.add_theme_constant_override("separation", 12)
		add_child(_row)
		for k in [["rounds", "Rounds"], ["net", "Result"], ["best", "Best win"]]:
			var st := DeskPanel.Stat.new(String(k[1]))
			st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_row.add_child(st)
			_vals[k[0]] = st
		_timer = Timer.new()
		_timer.wait_time = 0.5
		_timer.timeout.connect(_tick)
		add_child(_timer)
		visibility_changed.connect(_run)
		ready.connect(_run)
		_paint()

	func _run() -> void:
		if _timer == null or not _timer.is_inside_tree():
			return
		if is_visible_in_tree():
			_timer.start()
			_tick()
		else:
			_timer.stop()

	func _tick() -> void:
		if game != null and is_instance_valid(game) and game.is_busy():
			return   # the round's result isn't shown yet
		_paint()

	func _gid() -> String:
		return Game.casino_game if Game.casino_game != "" else game.game_id()

	func _paint() -> void:
		var st: Dictionary = Game.casino_game_stats(_gid())
		var rounds := float(st.get("rounds", 0.0))
		var net := float(st.get("won", 0.0)) - float(st.get("bet", 0.0)) + Game.casino_waiting_stake(_gid())
		var best := float(st.get("best", 0.0))
		var sig := "%s|%s|%s" % [rounds, net, best]
		if sig == _sig:
			return
		_sig = sig
		_none.visible = rounds <= 0.0
		_row.visible = rounds > 0.0
		if rounds <= 0.0:
			return
		(_vals["rounds"] as DeskPanel.Stat).set_value(Game.group(int(rounds)))
		var nt := Plain.signed(net)   # "£0", never "+£0"
		(_vals["net"] as DeskPanel.Stat).set_value(nt, UI.TEXT if nt == Game.money_short(0.0) else (UI.UP if net > 0.0 else UI.DOWN))
		(_vals["best"] as DeskPanel.Stat).set_value(Game.money_short(best) if best > 0.0 else "None yet", UI.TEXT if best > 0.0 else UI.sub())


func desk_keys_text() -> String:
	## Games with other keys override this (and desk_key()).
	var t := "Space %s" % go_word()
	if status_in_dock and find_bet_bar() != null:
		t += "  ·  -/+ bet"   # the slot bar's strip (Up and Down work too)
	elif find_bet_bar() != null:
		t += "  ·  Up/Down bet"
	if find_meta_button("auto") != null:
		t += "  ·  A auto"
	if find_meta_button("quick") != null:
		t += "  ·  Q quick"
	return t + "  ·  I rules  ·  Esc %s" % ("close" if status_in_dock else "back")


func desk_keys_full() -> String:
	## Every key this game answers: the game's own list, with M (the
	## speaker) and Esc always in it.
	var t := desk_keys_text()
	var parts: Array = Array(t.split("  ·  ", false)).map(func(p): return String(p).strip_edges())
	if not parts.any(func(p): return String(p).begins_with("M ")):
		parts.append("M mute")
	if not parts.any(func(p): return String(p).begins_with("Esc ")):
		parts.append("Esc back")
	return "  ·  ".join(PackedStringArray(parts))


static func desk_keys_short(full: String, bets := false) -> String:
	## The one line under the main button: Space, I, M and Esc (the slot
	## bar: Space, the bet keys and Esc). The rest are in its tooltip.
	var keep: Array = []
	for k in (["Space ", "-/+ ", "Esc "] if bets else ["Space ", "I ", "M ", "Esc "]):
		for p in full.split("  ·  ", false):
			if String(p).strip_edges().begins_with(k):
				keep.append(String(p).strip_edges())
				break
	return "  ·  ".join(PackedStringArray(keep))


func _fit_scroll() -> void:
	if not is_instance_valid(scroll) or scroll.get_child_count() == 0:
		return
	# The page's own height is the room (a scroll that can't scroll grows to
	# its content and runs off the screen instead).
	var need := (scroll.get_child(0) as Control).get_combined_minimum_size().y
	var room := size.y - scroll.offset_top
	if need > room + 0.5:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if Kit.desktop else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	else:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.scroll_vertical = 0   # fits again (turned upright, smaller text): back to the top


func go_word() -> String:
	## What Space does, in one word, for the keys line.
	return "plays"


func _desk_sizes(root: Node) -> void:
	## Phone sizes (56 px main button, 48 to 52 px pills, round ends) to a
	## computer's: 44 for the main button, 34 for the rest, corners of 8.
	for n in root.get_children():
		if n is ChipButton:
			continue
		if n is Segmented and not n.has_meta("desk_hover"):
			_desk_seg_hover(n)
		if n is Button and not n.has_meta("desk_sized"):
			var b := n as Button
			b.set_meta("desk_sized", true)   # once: a second pass would take 44 for a 34
			var m := b.custom_minimum_size
			if m.y >= PRIMARY_H - 0.5:
				m.y = DESK_GO_H
			elif m.y >= 40.0:
				m.y = DESK_BTN_H
			if m.x >= 40.0 and m.x <= 56.0 and b.text.length() <= 2:
				m.x = DESK_BTN_H + 2.0   # a square icon button stays square
			b.custom_minimum_size = m
			if b.has_theme_font_size_override("font_size") and b.get_theme_font_size("font_size") > 15 and b.text.length() > 2:
				b.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
			for st in ["normal", "hover", "pressed", "disabled"]:
				if b.has_theme_stylebox_override(st):
					var sbf := b.get_theme_stylebox(st) as StyleBoxFlat
					if sbf != null and sbf.corner_radius_top_left > 12:
						sbf.set_corner_radius_all(8)
		elif n is BoxContainer and not n is BetBar and (n as Control).custom_minimum_size.y >= 44.0:
			(n as Control).custom_minimum_size.y = 0.0   # rows take their buttons' height
		_desk_sizes(n)


static func _desk_seg_hover(seg: Segmented) -> void:
	## Segmented choices (risk, mode, the roulette mat's halves) light up
	## under the mouse: the word in TEXT on a faint wash. Leaving puts the
	## choice's own look back.
	seg.set_meta("desk_hover", true)
	for k in seg._buttons.size():
		var b: Button = seg._buttons[k]
		b.set_meta("own_hover", true)
		b.mouse_entered.connect(func():
			if k != seg.index:
				b.add_theme_color_override("font_color", UI.TEXT)
				for st in ["normal", "hover"]:
					b.add_theme_stylebox_override(st, UI.box(UI.HOVER, 8)))
		b.mouse_exited.connect(func(): seg.select(seg.index))


func _unhandled_key_input(e: InputEvent) -> void:
	if not Kit.desktop or not is_visible_in_tree():
		return
	var k := e as InputEventKey
	if k == null or not k.pressed:
		return
	if k.echo and not (key_repeat and k.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]):
		return   # holding a key never plays round after round (Plinko's Drop does: key_repeat)
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or Kit.has_open():
		return
	var f := get_viewport().gui_get_focus_owner()
	if (f is LineEdit or f is TextEdit) and f.is_visible_in_tree():
		return
	if desk_key(k.keycode):
		get_viewport().set_input_as_handled()


## A game whose main button may repeat while its key is held (Plinko's Drop).
var key_repeat := false


func desk_key(code: Key) -> bool:
	## One key on a computer; true when it did something. Games override it
	## for their own keys and call super for the rest.
	match code:
		KEY_ESCAPE:
			if has_meta("desk_hosted") and not Kit.pane_open:   # opened over the lobby (CasinoPage._host); the inspector closes first
				pop_page.emit()
				return true
			return false
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			return press_key(go_button())
		KEY_UP, KEY_EQUAL, KEY_KP_ADD:
			return _bet_key(1)
		KEY_DOWN, KEY_MINUS, KEY_KP_SUBTRACT:
			return _bet_key(-1)
		KEY_I:
			Kit.tick()
			show_info()
			return true
		KEY_A:
			return press_key(find_meta_button("auto"))
		KEY_Q:
			return press_key(find_meta_button("quick"))
		KEY_M:
			return press_key(mute_b)   # the casino's speaker
	return false


func _bet_key(d: int) -> bool:
	var bb := find_bet_bar()
	if bb == null or not bb.is_visible_in_tree():
		return false
	bb._step(d)
	return true


static func press_key(b: BaseButton) -> bool:
	## A key presses a button as a click would (its own checks and shake run).
	if b == null or not b.is_visible_in_tree():
		return false
	b.button_down.emit()
	b.pressed.emit()
	b.button_up.emit()
	return true


func go_button() -> Button:
	## The main button showing now (blackjack swaps Deal and Stand).
	for b in _buttons_with("go"):
		if b.is_visible_in_tree():
			return b
	return null


func find_meta_button(key: String) -> Button:
	var all := _buttons_with(key)
	return all[0] if not all.is_empty() else null


func _buttons_with(key: String) -> Array:
	var out: Array = []
	var todo: Array = [dock, side]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n == null:
			continue
		if n is Button and n.has_meta(key):
			out.append(n)
		todo.append_array(n.get_children())
	return out


func find_bet_bar() -> BetBar:
	var todo: Array = [dock]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n is BetBar:
			return n
		if n != null:
			todo.append_array(n.get_children())
	return null


class Stage extends Container:
	## Centres its child (never under the child's own minimum): the board on
	## a computer. Up to `cap` it takes the room it gets; with `fill` (the
	## default) it also grows in cap's shape to fill the stage, and up to
	## `stretch` times wider than that shape, so the table fills the screen
	## and the room (CasinoGame.Room) shows only round its edge. A game that
	## must stay at cap sets fill = false.
	var cap := Vector2(620, 620)
	var fill := true
	var stretch := DESK_STRETCH

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _get_minimum_size() -> Vector2:
		var m := Vector2.ZERO
		for c in get_children():
			if c is Control and (c as Control).visible:
				m = m.max((c as Control).get_combined_minimum_size())
		return m

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN:
			return
		for c in get_children():
			if not (c is Control and (c as Control).visible):
				continue
			var m := (c as Control).get_combined_minimum_size()
			var s := Vector2(clampf(size.x, m.x, maxf(m.x, cap.x)), clampf(size.y, m.y, maxf(m.y, cap.y)))
			if fill and cap.x > 1.0 and cap.y > 1.0:
				var g := cap * minf(size.x / cap.x, size.y / cap.y)   # cap's shape, as big as fits
				g.x *= maxf(1.0, stretch)
				s = s.max(g.min(size))
			fit_child_in_rect(c, Rect2(((size - s) * 0.5).floor(), s))


class Room extends Control:
	## A computer: the casino room behind a game. Dark patterned carpet lit
	## by a warm downlight round the table, falling off into a vignette at
	## the edges. Static: drawn again only when the table moves or the room
	## resizes. A win warms the light for a moment (a child overlay, Glow, so
	## the carpet isn't redrawn) and a big one runs bulbs round the table. It
	## sits behind everything and takes no clicks, so nothing here ever blocks one.
	var game: CasinoGame
	var lights: CasinoDecor.Lights
	var glow: Glow
	var _lights_left := 0.0  # seconds the bulbs stay on
	var _drawn_t := Rect2()

	func _init(g: CasinoGame) -> void:
		game = g
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glow = Glow.new(self)
		add_child(glow)
		lights = CasinoDecor.Lights.new(22.0, 0.0)
		lights.radius = 30.0   # round the table's rounded rail
		lights.visible = false
		add_child(lights)
		set_process(false)

	func table_moved() -> void:
		## The stage laid out again: redraw only if the table really moved.
		if not is_inside_tree():
			return
		var t := table_rect()
		if t != _drawn_t:
			queue_redraw()

	func table_rect() -> Rect2:
		## The board on the stage, in this control's space (empty before layout).
		var a: Control = game.area if game.area != null and game.area.is_visible_in_tree() else game._stage
		if a == null or not a.is_inside_tree() or not is_inside_tree():
			return Rect2()
		var r := a.get_global_rect()
		r.position -= get_global_rect().position
		return r

	func flash(big: bool) -> void:
		## A win: the downlight warms (a big win more) and, for a big one,
		## bulbs light round the table. Reduce Motion: the bulbs stay still.
		glow.start(1.0 if big else 0.55)
		if big:
			var t := table_rect()
			if t.size.x > 40.0:
				# Round the table, kept on the stage (clear of the header,
				# the rail and the window's edge).
				var ring := t.grow(14.0)
				if game._stage != null and game._stage.is_inside_tree():
					var st := game._stage.get_global_rect()
					st.position -= get_global_rect().position
					ring = ring.intersection(st.grow(DESK_GAP * 0.45))
				var top := Page.HEADER_H if Kit.desktop else 0.0
				if ring.position.y < top:
					ring.size.y -= top - ring.position.y
					ring.position.y = top
				ring.size = ring.size.min(size - ring.position - Vector2(4, 4))
				lights.position = ring.position
				lights.size = ring.size
				lights.visible = true
				_lights_left = 2.6
				lights.flash(1.2)   # (Reduce Motion: no flashing, the bulbs just stay lit)
				set_process(true)

	func _process(d: float) -> void:
		_lights_left -= d
		if _lights_left <= 0.0:
			lights.visible = false
			set_process(false)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 2.0 or r.size.y < 2.0:
			return
		draw_rect(r, UI.VIGNETTE)
		CasinoDecor.carpet(self, r)
		draw_rect(r, Color(UI.VIGNETTE, 0.42))   # the room is dim; the lamp lifts the floor near the table
		# The pattern shows at the edges, quiet in the middle (under and round the table).
		draw_texture_rect(CasinoDecor.radial_texture(0.7), r.grow(r.size.x * 0.05), false, Color(UI.VIGNETTE, 0.55))
		var t := table_rect()
		_drawn_t = t
		if t.size.x > 40.0:
			var c := t.get_center()
			var rad := maxf(t.size.x, t.size.y) * 0.72
			CasinoDecor.light_pool(self, c, rad, 0.09)
			# The table's own shadow on the carpet, a little below it.
			var sh := Rect2(t.position + Vector2(-t.size.x * 0.04, t.size.y * 0.04), t.size * Vector2(1.08, 1.04))
			draw_texture_rect(CasinoDecor.radial_texture(0.5), sh, false, Color(UI.VIGNETTE, 0.55))
		CasinoDecor.vignette(self, r, 0.75)


class Glow extends Control:
	## A win's warm wash over the room's floor, fading over about a second.
	## Only this small overlay redraws while it fades.
	var room: Room
	var _glow := 0.0   # 1 to 0
	var _k := 0.0      # how strong this one is (a big win more)

	func _init(r: Room) -> void:
		room = r
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		set_process(false)

	func start(k: float) -> void:
		_glow = 1.0
		_k = k
		set_process(true)
		queue_redraw()

	func _process(d: float) -> void:
		_glow = maxf(0.0, _glow - d / 1.1)
		queue_redraw()
		if _glow <= 0.0:
			set_process(false)

	func _draw() -> void:
		if _glow <= 0.0:
			return
		var t := room.table_rect()
		if t.size.x <= 40.0:
			return
		var e := _glow * _glow * (3.0 - 2.0 * _glow)   # smooth fade
		CasinoDecor.light_pool(self, t.get_center(), maxf(t.size.x, t.size.y) * 0.72 * 1.15, 0.16 * _k * e)


# ---- the "i" sheet ---------------------------------------------------------------

func show_info() -> void:
	## Rules and pays in a centred sheet. Games give info_content(): up to
	## three short lines, one idea each, then any pay table. The numbers go
	## on a small "Details" line under it.
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(info_content())
	box.add_child(details(details_text()))
	if in_jackpot() and not Game.night_active():
		box.add_child(jackpot_note())
	Kit.sheet(title, "", [{"text": "Close", "style": "plain"}], true, box)


func info_content() -> Control:
	return note("")


func game_id() -> String:
	## The game's id in Data.CASINO_RETURN (and the remembered bet).
	return ""


func details_text(extra := "") -> String:
	## The numbers for the "Details" line: the game's own notes, then the
	## table limits. No return figure: the owner keeps those off screen.
	var out := extra
	out += ("" if out == "" or out.ends_with(" ") else " ") + "Bet as much as you like. You can win up to %s a round on top of your bet (the limit grows with your income)." % Game.money_short(Game.casino_max_win())
	return out.strip_edges()


func in_jackpot() -> bool:
	## Blackjack and video poker already pay back about 99%, so they stay out.
	return true


static func jackpot_note() -> Label:
	## The info sheet's jackpot lines: what it holds now and how to win it.
	if Game.night_active():
		return note("No jackpot on the house's chips.")
	return note("Jackpot %s. Bet %s+ for a 1 in %s chance. Bet %s+ to win it all; smaller bets win a share." % [Game.money_short(Game.jackpot_pot()), Game.money_short(Game.jackpot_min_bet()), jackpot_odds(), Game.money_short(Game.jackpot_full_bet())], UI.GOLD)


static func jackpot_odds() -> String:
	## "8,000": the 1 in N chance a qualifying bet wins, from Data.
	return Game.group(int(round(1.0 / Data.JP_CHANCE)))


func jackpot_stake() -> float:
	## The bet the jackpot sheet works its "your bet wins" line from: the
	## page's own bet (slots and the forge say theirs); 0 leaves the line out.
	return 0.0


func jackpot_extra() -> String:
	## A game's own line for the jackpot sheet ("Bought free spins ..."), or "".
	return ""


static func jackpot_rows(stake: float) -> Array:
	## The Jackpot sheet's facts, every number from Game and Data (a test
	## compares them): [[left, right], ...].
	var rows: Array = [
		["Your chance", "On each bet, about 1 in %s" % jackpot_odds()],
		["Bets that play", "%s or more" % Game.money_short(Game.jackpot_min_bet())],
		["A bet of %s+ wins" % Game.money_short(Game.jackpot_full_bet()), "All of it"],
	]
	if stake > 0.0:
		if stake < Game.jackpot_min_bet() - 0.001:
			rows.append(["Your bet (%s) wins" % Game.money_short(stake), "Too small to play"])
		else:
			rows.append(["Your bet (%s) wins" % Game.money_short(stake), Game.money_short(Game.jackpot_win_for(stake))])
	return rows


static func jackpot_where() -> String:
	## Where the pot comes from and where it starts and stops, from Data.
	return "%d%% of every win and a little of each bet go in. A win takes your bet's share of the pot (all of it, back to %s, at a full-size bet). It tops out at %s." % [int(round(Data.JP_TRIM * 100.0)), Game.money_short(Game.jackpot_seed()), Game.money_short(Game.jackpot_cap())]


func show_jackpot() -> void:
	## What the jackpot is, in one card: the live pot, how a bet wins it and
	## what this bet would win. Opened by tapping the Jackpot line.
	if not in_jackpot():
		return
	if Game.night_active():
		Kit.toast("No jackpot on the house's chips")
		return
	Kit.tick()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(_hero(Game.money_short(Game.jackpot_pot()), "In the pot now. A lucky bet wins it on top of its normal win."))
	var facts := VBoxContainer.new()
	facts.add_theme_constant_override("separation", 6)
	for r in jackpot_rows(jackpot_stake()):
		facts.add_child(pay_line(String(r[0]), String(r[1])))
	box.add_child(facts)
	var where := jackpot_where()
	var ex := jackpot_extra()
	if ex != "":
		where += " " + ex
	box.add_child(note(where))
	Kit.sheet("Jackpot", "", [{"text": "Close", "style": "plain"}], true, box)


# ---- bonus buy (slots and the Sun Forge) -------------------------------------------

static func bonus_button(call: Callable) -> Button:
	## The Bonus buy pill: "Bonus" with its price under it in gold and a thin
	## gold edge, so the machine's one extra reads at a glance. Its price
	## follows the bet (set_bonus_price). Faded like the bet while a round plays.
	var b := quiet("", call)
	b.set_meta("bonus", true)
	if Kit.desktop:
		_desk_bonus_face(b)
		return b
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var t := UI.label("Buy bonus", UI.FS_CAPTION if not Kit.desktop else Kit.fs_caption(), UI.sub(), true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.clip_text = true
	v.add_child(t)
	var p := UI.label("", UI.FS_BODY if not Kit.desktop else Kit.fs_body(), UI.GOLD, true)   # the real price, the main figure
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.clip_text = true
	v.add_child(p)
	var xl := UI.label("", UI.FS_CAPTION if not Kit.desktop else Kit.fs_caption(), UI.sub())
	xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xl.clip_text = true
	xl.visible = false
	v.add_child(xl)
	b.add_child(v)
	b.set_meta("bonus_price", p)
	b.set_meta("bonus_x", xl)
	UI.paint(b, UI.RAISED, UI.TEXT, rad(24), Color(UI.GOLD, 0.45))
	return b


static func _desk_bonus_face(b: Button) -> void:
	## A computer's Bonus buy, a full row of the rail: "Buy bonus" over the
	## spin bet and multiple on the left, the real price in gold on the right.
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var t := UI.label("Buy bonus", Kit.fs_body(), UI.TEXT, true)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.clip_text = true
	v.add_child(t)
	var xl := UI.label("", Kit.fs_caption(), UI.sub())
	xl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xl.clip_text = true
	xl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	xl.visible = false
	v.add_child(xl)
	var p := UI.label("", DESK_PRICE_FS, UI.GOLD, true)   # the real price, the main figure
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.size_flags_vertical = Control.SIZE_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(p)
	b.add_child(m)
	b.set_meta("bonus_price", p)
	b.set_meta("bonus_x", xl)
	UI.paint(b, UI.RAISED, UI.TEXT, rad(24), Color(UI.GOLD, 0.45))


static func set_bonus_price(b: Button, price: float, mult := 0.0) -> void:
	## The price you pay (the main figure: spin bet x mult), and under it
	## small the spin bet and the multiple: "£80K · 16.7× bet".
	if b != null and b.has_meta("bonus_price"):
		(b.get_meta("bonus_price") as Label).text = Game.money_short(price)
	if b != null and b.has_meta("bonus_x"):
		var xl := b.get_meta("bonus_x") as Label
		xl.visible = mult > 0.0
		xl.text = bonus_sub(price / mult, mult) if mult > 0.0 else ""
		b.set_meta("bonus_full", xl.text)
		_fit_bonus_sub(b, xl, mult)
		if not b.has_meta("sub_fit"):
			b.set_meta("sub_fit", true)
			b.resized.connect(func():
				if is_instance_valid(xl) and xl.visible and b.has_meta("bonus_mult"):
					_fit_bonus_sub(b, xl, float(b.get_meta("bonus_mult"))))


static func _fit_bonus_sub(b: Button, xl: Label, mult: float) -> void:
	## The fine print "£40B · 18.8× bet" cut off on a narrow bar (320 units at
	## Extra text): when it doesn't fit, the spin bet goes and "18.8× bet" stays.
	b.set_meta("bonus_mult", mult)
	if mult <= 0.0 or Kit.desktop or b.size.x < 8.0:
		return
	xl.text = String(b.get_meta("bonus_full", xl.text))
	var f: Font = xl.get_theme_font("font")
	var fs := xl.get_theme_font_size("font_size")
	if f.get_string_size(xl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > b.size.x - (40.0 if b.size.y < 64.0 else 16.0):   # (the pill's round ends: the last line sits low in them)
		xl.text = "%s× bet" % _mult_text(mult)


static func bonus_sub(spin_bet: float, mult: float) -> String:
	return "%s · %s× bet" % [Game.money_short(spin_bet), _mult_text(mult)]


static func spins_text(spins: Array) -> String:
	## "10, sometimes 15 or 20" (the usual count first).
	if spins.size() < 2:
		return str(spins[0]) if not spins.is_empty() else ""
	var more: Array = spins.slice(1).map(func(v): return str(v))
	return "%s, sometimes %s" % [str(spins[0]), " or ".join(PackedStringArray(more))]


func bonus_sheet(spins: Array, what: String, more: String, mult: float, now_bet: float, ladder: Array, buy: Callable) -> void:
	## The Bonus buy card (1.11.x): the price of the spin bet picked (big:
	## bet x mult, what you pay), a row of spin bets to buy at (small to
	## large, the ones you can afford; Other types one), how many spins
	## (spins: the usual count, then the rarer bigger ones) and the plain
	## truth about the jackpot and the return. Not tied to your spin bet. No
	## timer, no "only now": Not now is always there and costs nothing.
	## ladder: every spin bet the game allows, small to large.
	var steps := bonus_steps(ladder, mult, now_bet)
	var pick := [now_bet if steps.has(now_bet) else float(steps[steps.size() - 1])]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var hero := _hero("", "")
	box.add_child(hero)
	var hv: Node = hero.get_child(0)
	var what_l := note(what)
	what_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(what_l)
	var grid := GridContainer.new()
	grid.columns = 4 if Kit.sheet_width(true) >= 360.0 else 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var facts := VBoxContainer.new()
	facts.add_theme_constant_override("separation", 6)
	box.add_child(facts)
	var btns: Array = []
	var show := func() -> void:
		var b: float = pick[0]
		var cost := b * mult
		for bb in btns:
			var on := absf(float((bb as Button).get_meta("bet", -1.0)) - b) < 1e-6
			UI.paint(bb, UI.GOLD if on else UI.RAISED, UI.INK if on else UI.TEXT, 14)
		for c in facts.get_children():
			c.queue_free()
		UI.set_display(hv.get_child(0) as Label, Game.money_short(cost))   # what you pay, the main figure
		(hv.get_child(1) as Label).text = bonus_sub(b, mult)
		facts.add_child(pay_line("Free spins", spins_text(spins), true))
		if more != "":
			facts.add_child(pay_line("More spins", more))
		var have := pay_line("You have", Game.money_short(Game.chips()))
		facts.add_child(have)
	for st in steps:
		var v := float(st)
		var b := UI.pill(Game.money_short(v), UI.RAISED, UI.TEXT, UI.FS_SECONDARY, 14)
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("bet", v)
		b.tooltip_text = "Free spins at %s a spin for %s" % [Game.money_short(v), Game.money_short(v * mult)] if Kit.desktop else ""
		b.pressed.connect(func():
			Kit.haptic("selection")
			pick[0] = v
			show.call())
		Kit.press_fx(b)
		grid.add_child(b)
		btns.append(b)
	var other := UI.pill("Other bet", UI.RAISED, UI.TEXT, UI.FS_SECONDARY, 14)
	other.custom_minimum_size = Vector2(0, 48)
	other.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	other.pressed.connect(func():
		# Type a spin bet: it snaps to the game's own step at or under it.
		bet_entry(pick[0], float(ladder[0]), full_pay_x(), func(v: float):
			var got := float(ladder[0])
			for l in ladder:
				if float(l) <= v + 0.001:
					got = float(l)
			pick[0] = got
			show.call()
			Kit.toast("Free spins at %s a spin: %s" % [Game.money_short(got), Game.money_short(got * mult)])))
	Kit.press_fx(other)
	grid.add_child(other)
	show.call()
	box.add_child(note(bonus_fine_print()))
	var go := func() -> void:
		var cost: float = pick[0] * mult
		if cost > Game.chips() + 0.001:
			Kit.toast("That costs %s · you have %s" % [Game.money_short(cost), Game.money_short(Game.chips())])
			Motion.shake(grid)
			return
		Kit.close_top()
		buy.call(pick[0])
	var acts: Array = []
	if Game.chips() >= float(steps[0]) * mult - 0.001:
		acts.append({"text": "Buy free spins", "style": "primary", "keep_open": true, "call": go})
	else:
		acts.append({"text": "Buy chips", "style": "primary", "call": func(): TradeSheet.open("chips", "", "chips_in")})
	acts.append({"text": "Not now", "style": "plain"})
	Kit.sheet("Bonus buy", "", acts, true, box)


static func bonus_steps(ladder: Array, mult: float, now_bet: float) -> Array:
	## Up to 6 spin bets to buy free spins at, small to large, spread over the
	## ones you can afford (your spin bet among them when you can afford it).
	var can: Array = ladder.filter(func(v): return float(v) * mult <= Game.chips() + 0.001)
	if can.is_empty():
		return [ladder[0]]
	var out: Array = []
	if can.size() <= 6:
		out = can.duplicate()
	else:
		for i in 6:
			var v = can[int(round(float(i) * float(can.size() - 1) / 5.0))]
			if not out.has(v):
				out.append(v)
	if can.has(now_bet) and not out.has(now_bet):
		out.append(now_bet)
		out.sort()
		if out.size() > 6:
			out.remove_at(0 if out[0] != now_bet else 1)
	return out


static func bonus_fine_print() -> String:
	## Said on every Bonus buy card: a buy plays for the jackpot like a spin
	## of its price, its wins pay the jackpot share, and like every game it
	## pays back a little less than it costs over time.
	var back := "Over time a buy pays back a little less than the price."
	if Game.night_active():   # the house's chips are outside the jackpot
		return back
	return "Plays for the jackpot like a spin of its price; wins pay its %d%% share. " % int(round(Data.JP_TRIM * 100.0)) + back


static func _mult_text(m: float) -> String:
	## 100 or 16.7: whole numbers without a point.
	return str(int(m)) if is_equal_approx(m, roundf(m)) else "%.1f" % m


static func _hero(big: String, line: String) -> Control:
	## A sheet's headline: a big gold figure on a quiet panel with one line
	## under it.
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UI.INK, 0.35)
	sb.border_color = Color(UI.GOLD, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14 if not Kit.desktop else 8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var b := UI.display(big, UI.FS_FIGURE if not Kit.desktop else Kit.fs_figure(), UI.GOLD)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	var l := UI.label(line, UI.FS_SECONDARY if not Kit.desktop else Kit.fs_secondary(), UI.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = minf(260.0, info_w() - 28.0)   # inside the panel's margins, never wider than the card
	v.add_child(l)
	return p


static func no_chips_text() -> String:
	## Short of chips: Buy is the way, except on a Casino night (no buying then).
	return "Not enough of the night's chips" if Game.night_active() else "Not enough chips · tap Buy"


static func trim_text() -> String:
	## The jackpot's share of each win, from Data.
	return "%d%% of wins feeds the jackpot" % int(round(Data.JP_TRIM * 100.0))


static func trim_line() -> Label:
	## One quiet line under a board whose printed pays are before the
	## jackpot's share (Roulette, Plinko, Sic Bo). A computer says it once,
	## in the rail under the chips, so there this line stays hidden.
	var l := UI.label(trim_text(), UI.FS_CAPTION, UI.sub())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Kit.desktop:
		l.visible = false
		l.custom_minimum_size = Vector2.ZERO
		l.visibility_changed.connect(func():   # a page that shows it again: kept out
			if l.visible:
				l.hide.call_deferred())
	return l


static func note(text: String, color: Color = UI.SUB) -> Label:
	## A wrapped 13 px line for info sheets.
	var l := UI.label(text, UI.FS_CAPTION, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = info_w()
	return l


static func info_w() -> float:
	## The width an info sheet's lines ask for: 300, but never more than the
	## card holds (Kit.sheet pads 20 each side), so Extra text on a narrow
	## view wraps inside the card instead of running past it.
	return minf(300.0, card_w())


static func card_w() -> float:
	## What a sheet's column holds: the card less its padding (Kit.sheet).
	return Kit.sheet_width() - (48.0 if Kit.desktop else 40.0)


static func how_to(lines: Array) -> VBoxContainer:
	## How a game plays: at most three short lines, one idea each, in plain
	## words (the rules first; numbers go on the Details line).
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	for t in lines.slice(0, 3):
		var txt := String(t)
		if Kit.desktop:   # a computer clicks
			txt = txt.replace("Tap ", "Click ").replace(" tap ", " click ")
		var l := UI.label(txt, UI.FS_SECONDARY, UI.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = info_w()
		v.add_child(l)
	return v


static func details(text: String) -> VBoxContainer:
	## The small "Details" line: return, limits and caps, apart from the rules.
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.add_child(UI.label("Details", UI.FS_CAPTION, UI.sub(), true))
	v.add_child(note(text))
	return v


static func pay_line(left: String, right: String, lit := false) -> Control:
	## One row of a pay table: name on the left, pay on the right.
	var h := HBoxContainer.new()
	var a := UI.label(left, UI.FS_SECONDARY, UI.GOLD if lit else UI.TEXT)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := UI.label(right, UI.FS_SECONDARY, UI.GOLD if lit else UI.sub(), true)
	if a.get_minimum_size().x + b.get_minimum_size().x + 8.0 <= card_w():
		h.add_child(a)
		h.add_child(b)
		return h
	# Too wide for one line (Extra text on a narrow view): the pay goes under
	# the name, right-aligned and wrapped, so no figure is cut.
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	for l in [a, b]:
		(l as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		(l as Label).custom_minimum_size.x = minf(info_w(), card_w())
		v.add_child(l)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return v


# ---- the dock ----------------------------------------------------------------------

func primary(text: String, call: Callable) -> Button:
	## The one main button: full width, 56 px, TEXT fill. Added to the dock last.
	var b := UI.pill(text, UI.TEXT, UI.INK, 17, 28)
	b.custom_minimum_size = Vector2(0, PRIMARY_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("go", true)   # Space and Enter press it on a computer
	if Kit.desktop:
		b.tooltip_text = "Space or Enter"
	# A "not yet" button still calls the page, which says why (and may offer chips).
	# A second tap right after the button changed its job (Deal to Draw, Bet to
	# Cash out, Stand to Deal) is the same finger: it is dropped (hold_taps).
	b.pressed.connect(func():
		if taps_held():
			return
		call.call())
	Kit.press_fx(b)
	return b


const TAP_HOLD_MS := 350   # a fast double tap lands within this (one round, one charge)
const TAP_AGAIN_MS := 500  # and a slow one, on the very same spot, within this
var _hold_until := 0
var _spot_until := 0


func hold_taps(ms := TAP_HOLD_MS) -> void:
	## Called when a round starts or ends, so a double tap can't do the next thing too.
	## Real time (not Motion.d): Less motion needs the guard as much.
	_hold_until = Time.get_ticks_msec() + ms
	_spot_until = Time.get_ticks_msec() + (TAP_AGAIN_MS if ms == TAP_HOLD_MS else ms)


func taps_held() -> bool:
	var t := Time.get_ticks_msec()
	return t < _hold_until or (t < _spot_until and Kit.same_spot_again(TAP_AGAIN_MS))


static func set_go(b: Button, on: bool, live := false) -> void:
	## Ready: TEXT fill. Live (the one thing to tap now): RED (a computer: TEXT
	## with a red edge). Not yet: RAISED, still tappable so a tap can shake and
	## say why.
	b.disabled = false
	b.set_meta("blocked", not on)
	if not on:
		UI.paint(b, UI.RAISED, UI.sub(), rad(28))
	elif live and Kit.desktop:
		# A computer: buttons are never red (the sun's colour is an accent);
		# the live one keeps the mint fill with a red edge.
		UI.paint(b, UI.TEXT, UI.INK, rad(28), UI.RED)
	elif live:
		UI.paint(b, UI.RED, UI.TEXT, rad(28))
	else:
		UI.paint(b, UI.TEXT, UI.INK, rad(28))


static func quiet(text: String, call: Callable) -> Button:
	## A second action (Auto, Bonus, Undo, Clear...): RAISED, 48 px, 15 px text.
	var b := UI.pill(text, UI.RAISED, UI.TEXT, 15 if not Kit.desktop else Kit.fs_body(), rad(24))
	b.custom_minimum_size = Vector2(48, 48)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if call.is_valid():
		b.pressed.connect(call)
	Kit.press_fx(b)
	return b


static func icon_quiet(kind: String, call: Callable) -> Button:
	## A 48 px quiet button with a drawn icon (minus, plus): never an ASCII dash.
	var b := UI.pill("", UI.RAISED, UI.TEXT, 15, rad(24))
	b.custom_minimum_size = Vector2(48, 48)
	var ic := Icon.new(kind, UI.TEXT, 22.0 if not Kit.desktop else 18.0)
	ic.position = Vector2(13, 13)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	if Kit.desktop:
		b.resized.connect(func(): ic.position = ((b.size - ic.size) * 0.5).round())
	if call.is_valid():
		b.pressed.connect(call)
	Kit.press_fx(b)
	return b


func dock_row(buttons: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	for b in buttons:
		h.add_child(b)
	dock.add_child(h)
	return h


# ---- results -------------------------------------------------------------------------

static func is_real_win(paid: float, stake: float) -> bool:
	## A win worth celebrating: the round returned MORE than it cost. A return at
	## or below the stake is a loss, never dressed up as a win (no banner, no
	## fanfare, no confetti), whatever the multiple of the base bet.
	return paid > stake + 0.001


static func big_tier(paid: float, stake: float, bet: float, big_x: float) -> bool:
	## A big-win banner needs both: a real win, and a big multiple of the bet.
	return is_real_win(paid, stake) and paid >= bet * big_x

var hold_jackpot := false   # the waiting jackpot belongs to a result not yet shown (a Plinko ball in the air)


func on_leaving() -> void:
	## Back was tapped: the page is still on screen while it slides away, so
	## autoplay must stop now or its next spin is charged on the way out.
	stop_auto()


func win_fx(paid: float, stake: float, big_x := CONFETTI_X, at := Vector2.INF) -> void:
	## The same answer on every game: the win counts up in gold, a win buzzes,
	## a big one throws confetti, a loss gives a soft tap. Never blocks a tap.
	## A jackpot won on this round is paid here and gets its own celebration.
	var jp := 0.0 if hold_jackpot else Game.settle_jackpot()
	last_jp = jp
	if paid > 0.0 and Game.casino_capped:
		Kit.toast("Capped at the casino limit")   # every game: a win past the round cap was cut
	_note_round(stake, paid + jp - stake)   # a computer: the rail's "This visit"
	if room != null and (jp > 0.0 or is_real_win(paid, stake)):
		room.flash(jp > 0.0 or paid >= stake * big_x)   # the room's lights answer a win
	if jp > 0.0:
		_jp_unrecorded += jp   # the "Last" strip shows the real net (record_result)
		jackpot_fx(jp, at)
		status.set_chips(Game.chips())
		status.set_win(paid + jp, is_real_win(paid + jp, stake))   # a jackpot on a huge stake can still be a net loss: not gold then
		return
	status.set_win(paid, is_real_win(paid, stake))
	if is_real_win(paid, stake):
		Kit.haptic("success")
		if paid >= stake * big_x:
			Kit.sound("fanfare")
			if not Motion.reduced():
				var p := at if at != Vector2.INF else area.get_global_rect().get_center()
				get_tree().root.get_node("Kit").add_child(Confetti.new(p, 60))
	elif paid > 0.0:
		Kit.haptic("selection")
	else:
		Kit.haptic("light")


func jackpot_fx(amount: float, _at := Vector2.INF) -> void:
	## The full-screen jackpot show (JackpotShow, 1.11.x: about 3.6 s, a tap
	## skips it, a calm version with Less motion). The money is already in chips.
	JackpotShow.play(self, amount, title)
	refresh_jackpot()


func refresh_jackpot() -> void:
	if status != null:
		status.set_jackpot(Game.jackpot_shown())


# ---- the last results strip ---------------------------------------------------------

var results: ResultStrip


func add_results_strip(key: String) -> void:
	## A thin row of the last five rounds (won or lost, after the stake) at the
	## top of the game area. Kept in Game.ui, so it survives leaving the page.
	results = ResultStrip.new(key)
	area.add_child(results)
	area.move_child(results, 0)


func pin_results(on: Control, down_right := false) -> void:
	## Puts the last results on the game itself, where nothing takes taps:
	## along the top edge (crash's graph) or stacked down the right edge
	## (plinko's board). The game gets the strip's row back.
	if results == null:
		return
	_move(results, on)
	results.vertical = down_right
	results.grow_horizontal = Control.GROW_DIRECTION_BEGIN if down_right else Control.GROW_DIRECTION_END
	var preset := Control.PRESET_TOP_RIGHT if down_right else Control.PRESET_TOP_LEFT
	results.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 12)
	# Only as many as fit: across the width, or down the top third (clear of
	# plinko's pegs).
	var fit := func():
		results.fit = on.size.y * 0.34 if down_right else on.size.x - 24.0
		results.repaint()
		results.set_anchors_and_offsets_preset.call_deferred(preset, Control.PRESET_MODE_MINSIZE, 12)
	on.resized.connect(fit)
	fit.call()


var _jp_unrecorded := 0.0   # a jackpot win_fx paid that the strip hasn't shown yet


func record_result(stake: float, paid: float) -> void:
	## After win_fx: a jackpot it paid this round counts in the net shown.
	var jp := _jp_unrecorded
	_jp_unrecorded = 0.0
	if results != null:
		results.add(paid + jp - stake)


func offer_chips(from_auto := false) -> void:
	## The Trade sheet for more chips. Never from autoplay: that only stops
	## and says so; the sheet opens on a manual tap.
	# A Casino night's chips are the house's: when they run out the night is
	# over (the words say so and the table closes); there is nothing to buy.
	var over := Game.night_check()
	if over != "":
		Kit.toast(over)
		pop_page.emit()
		return
	if from_auto:
		return
	if Game.night_active():
		Kit.toast("No buying on the house's chips")
		return
	if Game.cash >= 0.01:
		TradeSheet.open("chips", "", "chips_in")


# ---- autoplay (slots) ----------------------------------------------------------------

func auto_spin() -> bool:
	## One autoplay round. Games with autoplay return false when it can't start.
	return false


const AUTO_TILL_FREE := -1   # auto_left for "Until free spins"


static func auto_stop_reason(left: int, x: float, free_won: bool, jackpot := false) -> String:
	## Why autospin stops after a round, or "" to play on. Small and normal
	## wins never stop it: only a jackpot, free spins, or a win of at least
	## Data.AUTO_STOP_BIG_X times the bet (Data.AUTO_STOP_HUGE_X when it runs
	## until free spins). No chips, the count and STOP are handled by the page.
	if jackpot:
		return "the jackpot"
	if free_won:
		return "free spins"
	var cap: float = Data.AUTO_STOP_HUGE_X if left == AUTO_TILL_FREE else Data.AUTO_STOP_BIG_X
	if x >= cap:
		return "a %d× win" % int(cap)
	return ""


static func win_tier(x: float) -> String:
	## "Mega win", "Big win" or "Nice win" for a total of x bets (Data.WIN_TIERS), else "".
	for t in Data.WIN_TIERS:
		if x >= float(t[0]):
			return String(t[1])
	return ""


var _bonus_sum: BonusSummary


func bonus_summary(over: Control, feature: String, won: float, bet: float, cost := 0.0) -> void:
	## The end of free spins over the machine: its name, the total won, how
	## many bets that is and its tier. Never takes a tap, fades by itself.
	if _bonus_sum == null or not is_instance_valid(_bonus_sum) or _bonus_sum.get_parent() != over:
		_bonus_sum = BonusSummary.new()
		over.add_child(_bonus_sum)
		_bonus_sum.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bonus_sum.show_summary(feature, won, bet, cost)
	if won > 0.0:
		Kit.sound("coin")
		if _bonus_sum.tier != "" and not Motion.reduced():
			get_tree().root.get_node("Kit").add_child(Confetti.new(over.get_global_rect().get_center(), 50))


func bonus_intro(over: Control, feature: String, spins: int) -> void:
	## Free spins start: "BONUS", "10 FREE SPINS", "Get ready" over the
	## machine for about 1.5 s. Never takes a tap.
	if _bonus_sum == null or not is_instance_valid(_bonus_sum) or _bonus_sum.get_parent() != over:
		_bonus_sum = BonusSummary.new()
		over.add_child(_bonus_sum)
		_bonus_sum.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bonus_sum.show_intro(feature, spins)


func hide_bonus_summary() -> void:
	if _bonus_sum != null and is_instance_valid(_bonus_sum):
		_bonus_sum.fade_out()


static func auto_sheet_text(per_spin: float) -> String:
	## The Autospin sheet's line: what each spin costs and what stops it.
	return "%s a spin. Stops on free spins or a %d× win (a %d× win when it runs until free spins)." % [Game.money_short(per_spin), int(Data.AUTO_STOP_BIG_X), int(Data.AUTO_STOP_HUGE_X)]


var auto_bet := 0.0   # staked since autospin started (the free spins card)
var auto_won := 0.0   # paid back since autospin started
var _free_card: Control


static func auto_free_lines(bet: float, won: float) -> Array:
	## The card when autospin lands free spins: [title, what it cost to get
	## here (staked less won, never under 0), the two figures small].
	return ["Free spins!", "Spent to get here: %s" % Game.money_short(maxf(bet - won, 0.0)),
		"Bet %s · Won %s" % [Game.money_short(bet), Game.money_short(won)]]


func auto_free_card(over: Control, start: Callable) -> void:
	## Autospin won free spins: it has stopped, and this card over the machine
	## says what getting here cost. The spins wait for "Start free spins" (or
	## Spin); nothing starts by itself. Not a pop-up: it never blocks the page.
	hide_free_card()
	var lines := auto_free_lines(auto_bet, auto_won)
	var wrap := CenterContainer.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.z_index = 6
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UI.INK, 0.94)
	sb.border_color = UI.GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(18)
	p.add_theme_stylebox_override("panel", sb)
	wrap.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var t := UI.display(String(lines[0]), UI.FS_FIGURE, UI.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sp := UI.label(String(lines[1]), UI.FS_BODY, UI.TEXT, true)
	sp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sp)
	var sm := UI.label(String(lines[2]), UI.FS_CAPTION, UI.sub())
	sm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sm)
	var go := UI.pill("Start free spins", UI.GOLD, UI.INK, UI.FS_BODY, 28)
	go.custom_minimum_size = Vector2(minf(260.0, maxf(over.size.x - 80.0, 200.0)), PRIMARY_H)   # width-ok: a button inside the machine
	go.set_meta("free_go", true)
	go.pressed.connect(func():
		hide_free_card()
		start.call())
	Kit.press_fx(go)
	v.add_child(go)
	over.add_child(wrap)
	_free_card = wrap


func hide_free_card() -> void:
	if _free_card != null and is_instance_valid(_free_card):
		_free_card.queue_free()
	_free_card = null


func free_card_up() -> bool:
	return _free_card != null and is_instance_valid(_free_card) and not _free_card.is_queued_for_deletion()


func _start_auto(n: int) -> void:
	auto_on = true
	auto_left = n
	auto_bet = 0.0
	auto_won = 0.0
	refresh()
	if not is_busy() and not auto_spin():
		stop_auto()


func is_busy() -> bool:
	return false


func bet_live() -> bool:
	## A round a restart would cut off (r15: an update waits for it).
	return is_busy()


func stop_auto() -> void:
	if not auto_on:
		return
	auto_on = false
	auto_left = 0
	if is_inside_tree():
		refresh()


var _auto_away := -2   # spins left on the autospin that stopped as the PC went away (-2: none did)


func _on_desk_away(away: bool) -> void:
	## r13: a PC nobody is at doesn't bet (Keep running when idle off), as a
	## phone put down doesn't. Said on coming back, never started by itself.
	if away and auto_on:
		_auto_away = auto_left
		stop_auto()
	elif not away and _auto_away > -2:
		var n := _auto_away
		_auto_away = -2
		Kit.toast("Autospin stopped while you were away%s" % (": %d spins left" % n if n > 0 else ""))


func is_auto() -> bool:
	return auto_on


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		# The app went to the background. (1.11.x fix: not on focus out, which
		# a phone's notification shade or a pop-up from the system also sends,
		# so autospin stopped by itself. Autospin stops only on free spins, a
		# big win, no chips, a tap, or leaving the machine.)
		stop_auto()
	elif what == NOTIFICATION_PREDELETE:
		# The side column is only in the tree when beside: free it with the
		# page when it isn't, or it stays behind as an orphan (+1 per game opened).
		if side != null and is_instance_valid(side) and side.get_parent() == null:
			side.free()



# ---- chips and bets (shared maths for the tables) ----------------------------------

static func nice(x: float) -> float:
	## Rounds down to 1, 2 or 5 times a power of ten.
	if x < 1.0:
		return 1.0
	var p := pow(10.0, floor(log(x) / log(10.0) + 1e-9))
	var m := x / p
	return (1.0 if m < 2.0 else (2.0 if m < 5.0 else 5.0)) * p


static func denoms(max_bet: float) -> Array:
	## Five chip values that fit the table limit.
	var out: Array = []
	for f in [0.01, 0.05, 0.1, 0.25, 0.5]:
		var v := nice(max_bet * f)
		if not out.has(v):
			out.append(v)
	return out


# ---- chip tables (roulette and sic bo) ---------------------------------------

static func fill_chip_row(row: HBoxContainer, denoms: Array, chip: float, save_key: String, sound: String, on_pick: Callable) -> float:
	## The chip buttons under a chip table: one per value in `denoms`, the
	## chosen one lit. Returns the chip in use: `chip` while it is still a
	## value, else the one you used last time, else the second smallest.
	## A tap plays `sound` ("" for none), saves the chip under `save_key` and
	## calls on_pick(value).
	for ch in row.get_children():
		ch.queue_free()
	if not denoms.has(chip):
		var keep := saved_bet(save_key)
		chip = keep if denoms.has(keep) else (denoms[1] if denoms.size() > 1 else denoms[0])
	for i in range(denoms.size()):
		var v: float = denoms[i]
		var cb := ChipButton.new(v, i)
		cb.selected = is_equal_approx(v, chip)
		cb.pressed.connect(func():
			Kit.haptic("selection")
			if sound != "":
				Kit.sound(sound)
			save_bet(save_key, v)
			on_pick.call(v)
			for o in row.get_children():
				if o is ChipButton:
					(o as ChipButton).selected = is_equal_approx((o as ChipButton).value, v)
					o.queue_redraw())
		row.add_child(cb)
	fit_chip_row(row)
	return chip


static func fit_chip_row(row: HBoxContainer) -> void:
	## Five 48 px chips, a gap each and the Total pill need 328; a narrower
	## view (Extra text on a small phone is 320 units) shrinks the chips so the
	## row, and with it the page, never grows past the screen. Asked again when
	## the page is laid out: a table opened sideways kept its wide chips upright (r18).
	if row == null or Kit.desktop:
		return
	var chips := row.get_children().filter(func(c): return c is ChipButton and not c.is_queued_for_deletion())
	var n := maxi(1, chips.size())
	var w := clampf(floorf((Kit.column_width() - 64.0 - 8.0 - 4.0 * (n - 1)) / float(n)), 36.0, 48.0)
	for c in chips:
		(c as Control).custom_minimum_size = Vector2(w, 52)   # five chips and Clear in one row


static func bets_total(bets: Dictionary) -> float:
	## Everything on a chip table: {key: {type, arg, amount}}.
	var t := 0.0
	for k in bets.keys():
		t += float(bets[k]["amount"])
	return t


static func again_bets(bets: Dictionary, last_bets: Dictionary, again_b: Control) -> Dictionary:
	## Rebet or ×2 on a chip table: the last round's bets on an empty table,
	## or what's there doubled. {} (with a shake and a word why) when they
	## can't go down: nothing to rebet, over the table limit or the chips.
	var next := {}
	if bets.is_empty():
		if last_bets.is_empty():
			Motion.shake(again_b)
			return {}
		next = last_bets.duplicate(true)
	else:
		next = bets.duplicate(true)
		for k in next.keys():
			next[k]["amount"] = float(next[k]["amount"]) * 2.0
	var t := bets_total(next)
	if t > Game.casino_max_bet() + 0.001:
		Kit.toast("That's all your chips")
		Motion.shake(again_b)
		return {}
	if t > Game.chips() + 0.001:
		Kit.toast(CasinoGame.no_chips_text())
		Motion.shake(again_b)
		return {}
	return next


static func rebet_total(bets: Dictionary, last_bets: Dictionary, busy: bool) -> float:
	## A computer with an empty table: what the last round's bets cost again,
	## if they can go down now (else 0). The main button then rebets and plays.
	if not Kit.desktop or busy or not bets.is_empty() or last_bets.is_empty():
		return 0.0
	var t := bets_total(last_bets)
	if t > Game.casino_max_bet() + 0.001 or t > Game.chips() + 0.001:
		return 0.0
	return t


func full_pay_x() -> float:
	## A round's usual big win, in bets: a bet over Game.casino_max_win() /
	## this is told its wins are capped, and "Max" stops there. Even money by
	## default; the slots and the Forge say their own.
	return 2.0


static func full_pay_bet(x: float) -> float:
	## The biggest bet whose win of x bets is still paid in full.
	## (The limit is on the winnings, so the stake itself doesn't count.)
	return Game.casino_max_win() / maxf(x - 1.0, 0.01)


static func cap_note(bet: float, x: float) -> String:
	## Said right under the bet when a win could pass the round's cap.
	return cap_note_for(bet * (x - 1.0))


static func cap_note_for(winnings: float) -> String:
	## The same for winnings already worked out (what comes back, less the stake).
	if winnings > Game.casino_max_win() + 0.01:
		return "Wins capped at %s" % Game.money_short(Game.casino_max_win())
	return ""


static func parse_bet(text: String, full: float) -> float:
	## A typed bet: "5000", "£2.5M", "1t", "1,200", or "max" (the biggest bet
	## paid in full, never past your chips), "half" or "all" (your chips).
	## -1 when it can't be read.
	var t := text.to_lower().replace(Game.CUR, "").replace(" ", "").strip_edges()
	# A comma only splits thousands ("1,200"): "1,5M" (a decimal comma) would
	# otherwise read as 15M, ten times the bet meant, so it isn't read at all.
	if t.contains(","):
		if RegEx.create_from_string("^\\d{1,3}(,\\d{3})+(\\.\\d+)?[a-z]*\\z").search(t) == null:
			return -1.0
		t = t.replace(",", "")
	var chips := Game.chips()
	match t:
		"max":
			return floorf(minf(full, chips) * 100.0) / 100.0
		"half":
			return floorf(chips * 50.0) / 100.0
		"all", "allin":
			return floorf(chips * 100.0) / 100.0
	if t == "":
		return -1.0
	var mult := 1.0
	for u in Game.BIG_UNITS:
		var suf := String(u[1]).to_lower()
		if t.ends_with(suf) and t.length() > suf.length() and t.substr(0, t.length() - suf.length()).is_valid_float():
			mult = float(u[0])
			t = t.substr(0, t.length() - suf.length())
			break
	if not t.is_valid_float():
		return -1.0
	# "1e" is not 1 (is_valid_float lets a bare exponent through), nor is "1e+".
	if t.contains("e") and RegEx.create_from_string("^[0-9.]+e[+-]?[0-9]+\\z").search(t) == null:
		return -1.0
	return snappedf(t.to_float() * mult, 0.01)   # whole pennies: no sub-penny stakes


static func bet_problem(v: float, lo: float) -> String:
	## Why a typed bet can't go down, in a few words ("" when it can).
	if v < 0.0:
		return "Type an amount, like 5000, 2.5M or max"
	if v < lo - 0.001:
		return "The smallest bet is %s" % Game.money_short(lo)
	if v > Game.chips() + 0.001:
		return "You have %s in chips" % Game.money_short(Game.chips())
	return ""


static func bet_entry(now: float, lo: float, x: float, apply: Callable) -> void:
	## Type a bet (1.11.x): a box (shorthand works), three quick fills (the
	## biggest bet paid in full, half, all in), and one line under the box
	## that says what is wrong or what the bet means. Bet sets it.
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var field := LineEdit.new()
	field.text = Game.money_short(now).replace(Game.CUR, "")
	field.placeholder_text = "Amount, like 2.5M"
	field.select_all_on_focus = true
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT   # letters too: 2.5M, max
	field.custom_minimum_size = Vector2(0, 52)
	field.add_theme_font_override("font", UI.DISPLAY)
	field.add_theme_font_size_override("font_size", UI.FS_FIGURE)
	field.add_theme_color_override("font_color", UI.TEXT)
	field.add_theme_color_override("font_placeholder_color", UI.SUB)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(field)
	var msg := UI.label("", UI.FS_CAPTION, UI.SUB)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(msg)
	var full := maxf(lo, full_pay_bet(x))
	# The shown text is rounded (money_short), so the exact amount is kept
	# behind it until the player types: All in always works, an unedited box
	# keeps the bet.
	var exact := [now, field.text]   # the exact amount and the text shown for it
	var value := func(t: String) -> float:
		return float(exact[0]) if float(exact[0]) >= 0.0 and t == String(exact[1]) else parse_bet(t, full)
	var check := func(t: String) -> void:
		var v: float = value.call(t)
		var why := bet_problem(v, lo)
		if why != "":
			msg.text = why
			msg.add_theme_color_override("font_color", UI.RED)
			return
		var cn := cap_note(v, x)
		msg.text = cn if cn != "" else (("Biggest bet whose %d× win pays in full" % int(maxf(x, 1.0))) if t.strip_edges().to_lower() == "max" or absf(v - minf(full, Game.chips())) < 0.005 else "Bet %s a round" % Game.money_short(v))
		msg.add_theme_color_override("font_color", UI.GOLD if cn != "" else UI.SUB)
	field.text_changed.connect(func(t: String) -> void:
		exact[0] = -1.0   # typed: read the text now
		check.call(t))
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 6)
	for q in [["Max", "max"], ["Half", "half"], ["All in", "all"]]:
		var b := UI.pill(String(q[0]), UI.RAISED, UI.TEXT, UI.FS_CAPTION, 14)
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var word := String(q[1])
		b.pressed.connect(func():
			Kit.haptic("selection")
			var v := parse_bet(word, full)
			exact[0] = v
			field.text = Game.money_short(v).replace(Game.CUR, "")
			exact[1] = field.text
			check.call(field.text))
		Kit.press_fx(b)
		quick.add_child(b)
	box.add_child(quick)
	check.call(field.text)
	var go := func() -> void:
		var v: float = value.call(field.text)
		if bet_problem(v, lo) != "":
			check.call(field.text)
			Motion.shake(field)
			return
		Kit.close_top()
		apply.call(v)
	field.text_submitted.connect(func(_t: String): go.call())
	Kit.sheet("Your bet", "", [{"text": "Bet", "style": "primary", "keep_open": true, "call": go}, {"text": "Close", "style": "plain"}], true, box)


static func bet_ladder(cost: Callable) -> Array:
	## Bets in 1-2-5 steps (forge, slots) whose cost(bet) stays within the
	## table limit; [0.01] when none does.
	var cap := Game.casino_max_bet()
	var out: Array = []
	for e in range(-2, 40):
		for m in [1.0, 2.0, 5.0]:
			var v: float = m * pow(10.0, e)
			if float(cost.call(v)) <= cap + 0.0001:
				out.append(v)
		if float(cost.call(pow(10.0, e))) > cap:
			break
	return out if not out.is_empty() else [0.01]


static func ladder_start(ladder: Array, key: String, cost: Callable, x := 0.0) -> int:
	## Where a bet ladder starts: the bet you used last time (saved under
	## `key`), if the table still allows it; else the biggest whose cost(bet)
	## is about 1% of your chips (at least 0.2). With x (the game's usual big
	## win in bets) neither is past the bet whose win the round cap still pays
	## in full: a game never opens on a bet already "Capped".
	var cap_cost := INF if x <= 0.0 else full_pay_bet(x)
	var keep := saved_bet(key)
	for i in range(ladder.size()):
		if keep > 0.0 and absf(float(ladder[i]) - keep) <= keep * 0.001 and (i == 0 or float(cost.call(float(ladder[i]))) <= cap_cost + 0.0001):
			return i
	var want := minf(maxf(Game.chips() * 0.01, 0.2), maxf(cap_cost, 0.2))
	var best := 0
	for i in range(ladder.size()):
		if float(cost.call(float(ladder[i]))) <= want:
			best = i
	return best


static func default_bet(max_bet: float) -> float:
	## A game's first bet: about 2% of the table limit, as a round amount.
	return minf(nice(max_bet * 0.02), max_bet)


static func saved_bet(key: String) -> float:
	## The last bet you chose on this game (0 when none). Kept in Game.ui.
	var d = Game.ui.get("casino_bets")
	if key == "" or typeof(d) != TYPE_DICTIONARY:
		return 0.0
	return float((d as Dictionary).get(key, 0.0))


static func save_bet(key: String, v: float) -> void:
	if key == "":
		return
	if typeof(Game.ui.get("casino_bets")) != TYPE_DICTIONARY:
		Game.ui["casino_bets"] = {}
	Game.ui["casino_bets"][key] = v


static func start_bet(key: String, max_bet: float, fallback := 0.0, min_bet := 0.0, x := 0.0) -> float:
	## The bet a game opens with: the last one you chose, if the table still
	## allows it (a rebirth lowers the limit; income raises the smallest
	## step), else the game's default. With x (the game's usual big win in
	## bets) never more than the bet whose win the round cap pays in full
	## (a table opens on a bet that is not already "Capped").
	var v := saved_bet(key)
	if not (v > 0.0 and v <= max_bet + 0.001 and v >= min_bet - 0.001):
		v = fallback if fallback > 0.0 else default_bet(max_bet)
	if x > 0.0:
		v = minf(v, maxf(min_bet, floorf(full_pay_bet(x) * 100.0) / 100.0))
	return v


const QUICK_SPEED := 2.5   # Quick spins run the reels and tumbles this much faster


static func quick_on() -> bool:
	## Quick spins (slots and Sun Forge): shorter reels and tumbles.
	return bool(Game.ui.get("casino_quick", false))


const AUTO_MIN_GAP := 0.4   # Reduce motion: the least wait between two autoplay rounds


static func auto_gap(t: float) -> float:
	## An autoplay round's wait (already Motion.d): never under AUTO_MIN_GAP, or
	## Reduce motion would run about fourteen rounds a second.
	return maxf(t, AUTO_MIN_GAP) if Motion.reduced() else t


static func quick_t(t: float) -> float:
	## A spin's wait, shorter with Quick spins on (wrap in Motion.d as usual).
	return t / QUICK_SPEED if quick_on() else t


static func quick_button(on_change: Callable) -> Button:
	## A small switch for quick spins, gold when on. Kept in Game.ui.
	var b := UI.pill("Quick", UI.RAISED, UI.TEXT, 15, 14)
	b.custom_minimum_size = Vector2(68, 52)
	b.set_meta("quick", true)   # Q on a computer
	var r := 8 if Kit.desktop else 14
	if Kit.desktop:
		b.custom_minimum_size = Vector2(60, DESK_BTN_H)
		b.add_theme_font_size_override("font_size", Kit.fs_body())
		b.tooltip_text = "Quick spins: shorter reels  (Q)"
	var paint := func():
		if quick_on():
			UI.paint(b, UI.GOLD, UI.INK, r)
		else:
			UI.paint(b, UI.RAISED, UI.TEXT, r)
	paint.call()
	b.pressed.connect(func():
		Kit.haptic("selection")
		Game.ui["casino_quick"] = not quick_on()
		paint.call()
		Kit.toast("Quick spins on" if quick_on() else "Quick spins off")
		if on_change.is_valid():
			on_change.call())
	Kit.press_fx(b)
	return b


static func is_whole(v: float) -> bool:
	return absf(v - roundf(v)) < 0.005


static func chips_text(v: float) -> String:
	## Chips in whole pounds when they are whole (£40, not £40.00), else to
	## the penny; grouped like cash (£19,284), short from a billion.
	if absf(v) < 1e9 and is_whole(v):
		return ("-" if v < -0.004 else "") + Game.CUR + Game.group(int(roundf(absf(v))))
	return Game.money(v)


static func chip_text(v: float) -> String:
	if v >= 1000.0:
		return Game.money_short(v).substr(1)
	return str(int(v))


static func chip_tier(amount: float) -> int:
	var ds := denoms(Game.casino_ref_bet())
	var tier := 0
	for i in range(ds.size()):
		if amount >= float(ds[i]):
			tier = i
	return tier


static func draw_chip(ci, c: Vector2, r: float, tier: int, text: String, bold := false) -> void:
	## A casino chip lit from the top left: a soft shadow, a bevelled edge
	## with six inlaid cream spots (ink on the white chip), a raised inlay
	## ring a step lighter, a printed ring of dashes and the value in Tanker.
	## The top two values wear a thin brass ring round the inlay.
	var n_col: int = UI.CHIP_COL.size()
	var t := tier % n_col
	var col: Color = UI.CHIP_COL[t]
	var light := t == 0
	var mark: Color = UI.INK if light else UI.IVORY
	# The brass ring needs room to read as trim: on a small phone chip it
	# looked like the chosen one's ring.
	var top := t >= n_col - 2 and (r >= 20.0 or Kit.desktop)
	ci.draw_circle(c + Vector2(r * 0.06, r * 0.16), r * 1.03, Color(UI.INK, 0.5))   # shadow on the felt
	ci.draw_circle(c, r, col.darkened(0.3))                                         # the edge's side
	ci.draw_circle(c + Vector2(0, -r * 0.05), r * 0.97, col)
	for i in 6:   # inlaid edge spots, each with two fine dividing lines
		var a := TAU * float(i) / 6.0 + 0.26
		ci.draw_arc(c + Vector2(0, -r * 0.05), r * 0.84, a - 0.21, a + 0.21, 8, Color(mark, 0.95), r * 0.25, true)
		if r >= 14.0:
			for e in [-0.07, 0.07]:
				var d := Vector2.from_angle(a + e)
				ci.draw_line(c + Vector2(0, -r * 0.05) + d * r * 0.73, c + Vector2(0, -r * 0.05) + d * r * 0.95, Color(col, 0.55), 1.0, true)
	# The bevel: light on the upper left rim, shade on the lower right.
	ci.draw_arc(c + Vector2(0, -r * 0.05), r * 0.955, PI * 1.0, PI * 1.6, 14, Color(UI.TEXT, 0.55 if light else 0.3), maxf(1.0, r * 0.07), true)
	ci.draw_arc(c + Vector2(0, -r * 0.05), r * 0.955, 0.0, PI * 0.6, 14, Color(UI.INK, 0.35), maxf(1.0, r * 0.07), true)
	# The inlay: a raised disc 15% lighter, a crisp shadow under its lip.
	var ic := c + Vector2(0, -r * 0.05)
	ci.draw_circle(ic + Vector2(r * 0.03, r * 0.05), r * 0.66, Color(UI.INK, 0.4))
	ci.draw_circle(ic, r * 0.64, col.lightened(0.15) if not light else col.darkened(0.04))
	if top:
		ci.draw_arc(ic, r * 0.64, 0.0, TAU, 40, UI.BRASS, maxf(1.2, r * 0.09), true)
		ci.draw_arc(ic, r * 0.64, PI * 1.05, PI * 1.55, 12, UI.BRASS_GLINT, maxf(1.0, r * 0.05), true)
		ci.draw_arc(ic, r * 0.64, PI * 0.05, PI * 0.55, 12, UI.BRASS_LO, maxf(1.0, r * 0.06), true)
	else:
		ci.draw_arc(ic, r * 0.64, 0.0, TAU, 40, Color(UI.INK, 0.3), 1.2, true)
	var dash := 16 if r >= 14.0 else 12
	for i in dash:   # the printed ring
		var a0 := TAU * float(i) / float(dash)
		ci.draw_arc(ic, r * 0.53, a0, a0 + TAU / float(dash) * 0.5, 3, Color(mark, 0.5), 1.0, true)
	var fs := int(clampf(r * (0.74 if bold else 0.66), 9.0, 17.0))
	if text.length() > 3:
		fs = int(fs * 0.82)
	var f: Font = UI.DISPLAY if text == text.to_upper() else UI.SEMI
	var tc: Color = UI.INK if light else UI.IVORY
	var bl := ic + Vector2(-r, fs * 0.36)
	if not light:
		ci.draw_string(f, bl + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color(UI.INK, 0.5))
	if bold:   # a hair of outline in its own colour: heavier strokes
		ci.draw_string_outline(f, bl, text, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, 1, tc)
	ci.draw_string(f, bl, text, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, tc)


static func draw_chip_stack(ci, c: Vector2, r: float, tier: int, text: String, n := 3) -> void:
	## A short stack seen from above and a little in front: the lower chips
	## show the lower crescent of their edge with its inlaid stripes, the top
	## one its face.
	for k in range(n - 1, 0, -1):
		var p := c + Vector2(0, float(k) * r * 0.22)
		var col: Color = UI.CHIP_COL[(tier + k) % UI.CHIP_COL.size()]
		var stripe: Color = UI.INK if (tier + k) % UI.CHIP_COL.size() == 0 else UI.IVORY
		ci.draw_circle(p + Vector2(r * 0.06, r * 0.16), r * 1.03, Color(UI.INK, 0.4))
		ci.draw_circle(p, r, col.darkened(0.32))
		ci.draw_arc(p, r * 0.99, 0.15, PI - 0.15, 16, col.darkened(0.12), r * 0.14, true)   # the lit side band
		for i in 7:   # edge stripes, only on the visible lower half
			var a := 0.3 + (PI - 0.6) * float(i) / 6.0
			ci.draw_arc(p, r * 0.97, a - 0.07, a + 0.07, 3, Color(stripe, 0.8), r * 0.16, true)
		ci.draw_arc(p, r, 0.0, PI, 16, Color(UI.INK, 0.45), 1.0, true)   # the seam under the next chip
	draw_chip(ci, c, r, tier, text)


static func draw_table(ci: CanvasItem, r: Rect2, radius := 20.0, rail := 7.0) -> Rect2:
	## A card table: a polished walnut rail, a thin brass inlay, then deep
	## felt with a warm lamp pool and fine fibre (CasinoDecor). Returns the
	## felt rect inside the rail.
	if r.size.x < radius * 2.0 + rail * 2.0 or r.size.y < radius * 2.0 + rail * 2.0:
		return r.grow(-rail)   # not laid out yet (a first frame): nothing to draw
	CasinoDecor.wood_rail(ci, r, radius, rail)
	var felt := r.grow(-rail)
	var fr := maxf(4.0, radius - rail)
	CasinoDecor.felt(ci, felt, fr)
	# The brass inlay where the felt meets the wood, lit along the top.
	ci.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(felt.grow(0.5), fr + 0.5)), Color(UI.BRASS_LO, 0.9), 1.4, true)
	ci.draw_polyline(_top_edge(felt.grow(0.5), fr + 0.5), Color(UI.BRASS_HI, 0.55), 1.0, true)
	return felt


static func _top_edge(r: Rect2, radius: float) -> PackedVector2Array:
	## The upper arc of a rounded rect: left corner, top edge, right corner.
	var pts := PackedVector2Array()
	for i in 7:
		var a := PI + PI * 0.5 * float(i) / 6.0
		pts.append(Vector2(r.position.x + radius, r.position.y + radius) + Vector2(cos(a), sin(a)) * radius)
	for i in 7:
		var a := PI * 1.5 + PI * 0.5 * float(i) / 6.0
		pts.append(Vector2(r.end.x - radius, r.position.y + radius) + Vector2(cos(a), sin(a)) * radius)
	return pts


static func draw_frame(ci: CanvasItem, r: Rect2, radius := 16.0, face: Color = UI.PANEL) -> Rect2:
	## A bevelled machine frame: dark outer edge, a lit top bevel, a shadowed
	## lower bevel and a recessed face. Returns the face rect.
	if r.size.x < radius * 2.0 + 10.0 or r.size.y < radius * 2.0 + 10.0:
		return r.grow(-5.0)   # not laid out yet (a first frame): nothing to draw
	ci.draw_colored_polygon(UI.rounded_rect_poly(r, radius), UI.SIDE)
	ci.draw_colored_polygon(UI.rounded_rect_poly(r.grow(-1.0), radius - 1.0), face.lerp(UI.RAISED, 0.5))
	ci.draw_polyline(_top_edge(r.grow(-1.5), radius - 1.5), Color(UI.TEXT, 0.22), 1.2, true)
	var inner := r.grow(-5.0)
	var ir := maxf(4.0, radius - 5.0)
	ci.draw_colored_polygon(UI.rounded_rect_poly(inner.grow(1.0), ir + 1.0), Color(UI.INK, 0.7))
	ci.draw_colored_polygon(UI.rounded_rect_poly(inner, ir), face)
	ci.draw_polyline(_top_edge(Rect2(inner.position + Vector2(0, 1), inner.size), ir), Color(UI.INK, 0.5), 2.0, true)   # recess shadow
	return inner


static func draw_ball(ci, p: Vector2, r: float, col: Color = UI.TEXT) -> void:
	## A small polished ball: contact shadow, body, a darker lower half and a
	## bright highlight up and to the left.
	ci.draw_circle(p + Vector2(r * 0.25, r * 0.4), r * 1.05, Color(UI.INK, 0.45))
	ci.draw_circle(p, r, col.darkened(0.25))
	ci.draw_circle(p + Vector2(-r * 0.12, -r * 0.12), r * 0.84, col)
	ci.draw_circle(p + Vector2(-r * 0.35, -r * 0.38), r * 0.3, Color(UI.TEXT.lightened(0.4), 0.95))


static func draw_arc_text(ci: CanvasItem, center: Vector2, radius: float, a_mid: float, text: String, fs: int, col: Color, font: Font = null) -> void:
	## Text printed along an arc (like the layout on a card table), centred on
	## angle a_mid; letters stand upright facing the centre.
	var f: Font = font if font != null else UI.SEMI
	var widths: Array = []
	var total := 0.0
	for ch in text:
		var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		widths.append(w)
		total += w
	# On the lower half of the circle (a smile, like a card table's printed
	# arc) the text runs the other way so it still reads left to right.
	var lower := sin(a_mid) > 0.0
	var dir := -1.0 if lower else 1.0
	var a := a_mid - dir * total * 0.5 / radius
	for i in text.length():
		var w: float = widths[i]
		var am := a + dir * w * 0.5 / radius
		var p := center + Vector2(cos(am), sin(am)) * radius
		ci.draw_set_transform(p, am - PI / 2.0 if lower else am + PI / 2.0)
		ci.draw_string(f, Vector2(-w * 0.5, fs * 0.35), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		a += dir * w / radius
	ci.draw_set_transform(Vector2.ZERO, 0.0)


# =====================================================================================

class StatusRow extends HBoxContainer:
	## Chips and max bet on the left, this round's win on the right, then "+".
	## Pages pass the chips to show: they lag while a result plays out.
	var chips_l: Label
	var max_l: Label
	var jp_l: Label
	var rk_l: Label   # "Rakeback £1,234 ›" (hidden on a Casino night)
	var _rk_down := Vector2(-999, -999)
	var win_l: Label
	var win_c: Label   # "Win", or "Back" when less came back than was bet
	var buy_b: Button
	signal jackpot_pressed
	var _jp_down := Vector2(-999, -999)
	var _jp_block: Control
	var _tw: Tween
	var _ctw: Tween
	## A computer: the row sits in the rail's panel, so no panel of its own,
	## a hairline under it and a smaller Buy.
	var desk := false:
		set(v):
			desk = v
			if v:
				buy_b.custom_minimum_size = Vector2(56, 32)
				PriceChip.paint(buy_b, PriceChip.READY, false)   # the one chip look (was a RAISED fill)
				buy_b.add_theme_font_size_override("font_size", Kit.fs_body())
				buy_b.tooltip_text = "Buy chips with cash"
				DeskUI.tip(chips_l, "Your chips")
				DeskUI.tip(win_l, "This round's win")
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 52)
		add_theme_constant_override("separation", 12)
		var pad := Control.new()   # inner padding: the row sits on its own panel
		pad.custom_minimum_size = Vector2(2, 0)   # (12 px with the separation)
		add_child(pad)
		# Room above and below the three lines, so the jackpot line never
		# sits on the panel's bottom edge.
		var lm := MarginContainer.new()
		lm.add_theme_constant_override("margin_top", 2)   # (1.11.x: 4 and 5 before the rakeback line)
		lm.add_theme_constant_override("margin_bottom", 3)
		lm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(lm)
		# A tap on chips and jackpot opens the Jackpot card (what it is and how
		# to win it): the whole block is the target, so it is a full 52 high.
		lm.mouse_filter = Control.MOUSE_FILTER_STOP
		lm.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					_jp_down = e.global_position
				elif _jp_down.distance_to(e.global_position) < 24.0 and not _no_jp and not Kit.stray(lm):
					jackpot_pressed.emit())
		_jp_block = lm
		Kit.watch(lm)
		var lv := VBoxContainer.new()
		lv.add_theme_constant_override("separation", -3)
		lm.add_child(lv)
		chips_l = UI.display("", 22)
		lv.add_child(chips_l)
		max_l = UI.label("", UI.FS_CAPTION, UI.sub())   # kept for callers; hidden (max bet is in the "i" sheet)
		max_l.visible = false
		lv.add_child(max_l)
		jp_l = UI.label("", UI.FS_CAPTION, UI.GOLD)
		jp_l.clip_text = true
		jp_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lv.add_child(jp_l)
		# Rakeback (1.11.x): what has built up, one update per bet (set_chips);
		# a tap opens its card with Claim.
		rk_l = UI.label("", UI.FS_CAPTION, UI.UP)
		rk_l.clip_text = true
		rk_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		rk_l.mouse_filter = Control.MOUSE_FILTER_STOP
		rk_l.tooltip_text = "Rakeback: a little of every bet back"
		rk_l.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					_rk_down = e.global_position
				elif _rk_down.distance_to(e.global_position) < 24.0:
					rk_l.accept_event()
					if not Kit.stray(rk_l):
						RakebackSheet.open())
		Kit.watch(rk_l)
		rk_l.resized.connect(set_rake)
		lv.add_child(rk_l)
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", -2)
		rv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(rv)
		win_l = UI.display("£0", 22, UI.sub())   # a lone dash read as a stray mark
		win_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rv.add_child(win_l)
		var wc := UI.label("Win", UI.FS_CAPTION, UI.sub())
		wc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		win_c = wc
		rv.add_child(wc)
		buy_b = UI.pill("Buy", UI.RAISED, UI.TEXT, 15, 18)   # a labelled action, not a lone "+"
		buy_b.custom_minimum_size = Vector2(64, 48)
		PriceChip.paint(buy_b, PriceChip.READY, false)   # the one chip look (was a RAISED fill)
		buy_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		buy_b.pressed.connect(func():
			Kit.tick()
			if Game.night_active():
				Kit.toast("No buying on the house's chips")   # (the button is hidden then; a key press can still land)
				return
			if Game.cash < 0.01:
				Kit.toast("No cash to spend")
				return
			TradeSheet.open("chips", "", "chips_in"))
		Kit.press_fx(buy_b)
		add_child(buy_b)
		var pad2 := Control.new()
		pad2.custom_minimum_size = Vector2(0, 0)   # 4 px after the + button
		add_child(pad2)

	func _draw() -> void:
		# A quiet panel behind chips, limits and win, so they read as one unit.
		var r := Rect2(Vector2.ZERO, size)
		if desk:   # it sits just above the bet bar: the line parts it from the rail above
			if get_index() == 0:
				return   # the top of the rail (the slots): nothing above to part it from
			draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), UI.DESK_LINE, 1.0)
			return
		draw_colored_polygon(UI.rounded_rect_poly(r, 16.0), UI.PANEL)
		draw_polyline(CasinoGame._top_edge(r.grow(-1.0), 15.0), Color(UI.TEXT, 0.06), 1.0, true)

	func set_chips(v: float) -> void:
		if _ctw and _ctw.is_valid():
			_ctw.kill()
		UI.set_display(chips_l, CasinoGame.chips_text(v))
		buy_b.visible = not Game.night_active()   # a Casino night's chips are the house's: nothing to buy
		max_l.text = "Chips · wins up to " + Game.money_short(Game.casino_max_win())
		set_jackpot(Game.jackpot_shown())
		set_rake()

	func set_rake() -> void:
		## The full amount when it fits, else the short form.
		if rk_l == null:
			return
		rk_l.visible = Game.casino_full() and not Game.night_active()
		if not rk_l.visible:
			return
		var full := RakebackSheet.short_text() + " ›"
		var pick := full
		if rk_l.size.x > 0.0:
			var f := rk_l.get_theme_font("font")
			var fs := rk_l.get_theme_font_size("font_size")
			if f.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rk_l.size.x + 0.5:
				pick = "Rakeback " + Game.money_short(Game.rake_total()) + " ›"
		if rk_l.text != pick:
			rk_l.text = pick

	func set_jackpot(v: float) -> void:
		if jp_l != null and not _no_jp:
			jp_l.visible = not Game.night_active()   # (no jackpot on the house's chips)
			jp_l.text = "Jackpot " + Game.money_short(v) + " ›"
			if _jp_block != null and _jp_block.tooltip_text == "":
				_jp_block.tooltip_text = "What the jackpot is and how to win it"

	var _no_jp := false

	func hide_jackpot() -> void:
		## Blackjack and video poker are outside the jackpot. The third line
		## stays (so the card is the same height on every game) and says so.
		_no_jp = true
		if _jp_block != null:
			_jp_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_jp_block.tooltip_text = ""
		if jp_l == null:
			return
		_no_jp_texts = ["No jackpot"]
		jp_l.add_theme_color_override("font_color", UI.sub())
		jp_l.resized.connect(_fit_no_jp)
		_fit_no_jp()

	var _no_jp_texts: Array = []

	func _fit_no_jp() -> void:
		if _no_jp_texts.is_empty():
			return
		var f := jp_l.get_theme_font("font")
		var fs := jp_l.get_theme_font_size("font_size")
		var pick := String(_no_jp_texts[0])
		if jp_l.size.x > 0.0:
			for t in _no_jp_texts:
				pick = String(t)
				if f.get_string_size(pick, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= jp_l.size.x + 0.5:
					break
		if jp_l.text != pick:
			jp_l.text = pick

	func tween_chips(from: float, to: float) -> void:
		## The chips glide to their new value (slots, after the reels stop).
		set_rake()
		max_l.text = "Chips · wins up to " + Game.money_short(Game.casino_max_win())
		if Motion.reduced() or absf(to - from) < 0.005:
			set_chips(to)
			return
		if _ctw and _ctw.is_valid():
			_ctw.kill()
		_ctw = create_tween()
		var whole := CasinoGame.is_whole(from) and CasinoGame.is_whole(to)
		_ctw.tween_method(func(f: float): UI.set_display(chips_l, CasinoGame.chips_text(roundf(f) if whole else f)), from, to, 0.6).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	func set_win(v: float, gold := true) -> void:
		## Counts up; gold only when more came back than was staked, and then
		## captioned "Win" (less than the bet came back: "Back"). 0 shows £0.
		if _tw and _tw.is_valid():
			_tw.kill()
		if win_c != null:
			win_c.text = "Back" if v > 0.0 and not gold else "Win"
		if v <= 0.0:
			UI.set_display(win_l, Game.money_short(0.0))
			win_l.add_theme_color_override("font_color", UI.sub())
			return
		win_l.add_theme_color_override("font_color", UI.GOLD if gold else UI.TEXT)
		if Motion.reduced():
			UI.set_display(win_l, Game.money_short(v))
			return
		var whole := CasinoGame.is_whole(v)   # a whole amount counts up in whole pounds
		_tw = create_tween()
		_tw.tween_method(func(f: float): UI.set_display(win_l, Game.money_short(roundf(f) if whole else f)), 0.0, v, 0.6).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	func clear_win() -> void:
		set_win(0.0)

	func count_total(from: float, to: float, caption: String) -> void:
		## Free spins: the running total, each spin's win counting up into it
		## from the total before, under its own caption. Draws only.
		if _tw and _tw.is_valid():
			_tw.kill()
		if win_c != null:
			win_c.text = caption
		win_l.add_theme_color_override("font_color", UI.GOLD if to > 0.0 else UI.sub())
		if Motion.reduced() or absf(to - from) < 0.005:
			UI.set_display(win_l, Game.money_short(to))
			return
		var whole := CasinoGame.is_whole(from) and CasinoGame.is_whole(to)
		_tw = create_tween()
		_tw.tween_method(func(f: float): UI.set_display(win_l, Game.money_short(roundf(f) if whole else f)), from, to, 0.6).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


class TotalTag extends Control:
	## Free spins (bought or won): "Current total" and the amount, big in
	## GOLD, on a dark plate across the top of the machine, with the spins
	## left small at its right. Each spin's pay counts up into it (one tween
	## on `shown`, which only redraws this small plate). Never takes a tap.
	const BIG := 28.0     # the amount at most (UI.FS_FIGURE)
	const SMALL := 13.0   # the caption and the spins left (UI.FS_CAPTION)
	var shown := 0.0:
		set(v):
			shown = v
			queue_redraw()
	var left := 0:
		set(v):
			if v != left:
				left = v
				queue_redraw()
	var _tw: Tween

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func count(from: float, to: float) -> void:
		## The total so far, counting up from `from` to `to` (0.6 s, quint out).
		visible = true
		if _tw and _tw.is_valid():
			_tw.kill()
		if Motion.reduced() or absf(to - from) < 0.005:
			shown = to
			return
		shown = from
		_tw = create_tween()
		_tw.tween_property(self, "shown", to, 0.6).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	func stop() -> void:
		if _tw and _tw.is_valid():
			_tw.kill()
		visible = false

	func _draw() -> void:
		if size.x < 60.0 or size.y < 16.0:
			return
		var r := Rect2(Vector2.ZERO, size)
		var rad := minf(r.size.y * 0.5, 14.0)
		draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.INK)
		var edge := UI.rounded_rect_poly(r.grow(-0.5), rad)
		edge.append(edge[0])
		draw_polyline(edge, Color(UI.GOLD, 0.6), 1.0, true)
		var cap := "Current total"
		var amt := Game.money(shown)
		var lt := ("%d LEFT" % left) if left > 0 else ""
		var sm := int(SMALL)
		var big := int(clampf(r.size.y * 0.66, SMALL, BIG))
		var lw := UI.SEMI.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, sm).x + 14.0 if lt != "" else 0.0
		var room := r.size.x - 24.0 - lw * 2.0   # kept centred: the same room either side
		var cw := UI.SEMI.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, sm).x
		var af := UI.caps_font(amt)   # "£1.2Qa" in Semibold (Tanker would read "£1.2QA")
		var aw := af.get_string_size(amt, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		while big > sm and cw + 10.0 + aw > room:
			big -= 1
			aw = af.get_string_size(amt, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		var show_cap := cw + 10.0 + aw <= room
		var gw := (cw + 10.0 + aw) if show_cap else aw
		var x := (r.size.x - gw) * 0.5
		var base := r.size.y * 0.5 + float(big) * 0.36
		if show_cap:
			draw_string(UI.SEMI, Vector2(x, r.size.y * 0.5 + float(sm) * 0.36), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, sm, UI.SUB)
			x += cw + 10.0
		draw_string(af, Vector2(x, base), amt, HORIZONTAL_ALIGNMENT_LEFT, -1, big, UI.GOLD)
		if lt != "":
			draw_string(UI.SEMI, Vector2(r.size.x - lw - 4.0, r.size.y * 0.5 + float(sm) * 0.36), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, sm, UI.SUB)


class BonusSummary extends Control:
	## Free spins over the machine (1.11.x). The end: the feature's name in
	## small caps, gold "FREE SPINS COMPLETE", "TOTAL WIN", the amount
	## counting up from 0 (about 1.6 s), then "24.3× BET" and its tier
	## ("Big win"). The start (show_intro): "BONUS", "10 FREE SPINS", "Get
	## ready", for about 1.5 s. Draws only (never takes a tap); it fades by
	## itself or when the next spin starts. One tween drives the count.
	const HOLD := 3.6
	const COUNT_S := 1.6
	var feature := ""
	var amount := ""        # the total, as shown once counted
	var xbet := ""
	var tier := ""
	var intro := false
	var spins := 0
	var _won := 0.0
	var _at := 0.0          # the amount shown now (counts up to _won)
	var _tw: Tween

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 5
		visible = false

	func show_summary(f: String, won: float, bet: float, cost := 0.0) -> void:
		intro = false
		feature = f.to_upper()
		_won = won
		amount = Game.money_short(won)
		var x := won / maxf(bet, 0.0001)
		xbet = ("%.1f× YOUR BET" % x) if x < 100.0 else ("%s× YOUR BET" % Game.group(int(floorf(x))))
		# A bought feature that paid its price back or less is no "Big win".
		tier = "" if cost > 0.0 and won <= cost + 0.001 else CasinoGame.win_tier(x).to_upper()
		var count := COUNT_S if not Motion.reduced() and won > 0.0 else 0.0
		_play(HOLD + count, count)

	func show_intro(f: String, n: int) -> void:
		intro = true
		feature = f.to_upper()
		spins = n
		_play(1.5, 0.0)

	func _play(hold: float, count: float) -> void:
		if _tw and _tw.is_valid():
			_tw.kill()
		visible = true
		modulate.a = 1.0
		_at = 0.0 if count > 0.0 else _won
		queue_redraw()
		_tw = create_tween()
		if count > 0.0:
			_tw.tween_method(func(v: float):
				_at = v
				queue_redraw(), 0.0, _won, count).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			_tw.tween_interval(maxf(0.0, hold - count))
		else:
			_tw.tween_interval(hold)
		_tw.tween_property(self, "modulate:a", 0.0, Motion.d(0.5))
		_tw.tween_callback(func(): visible = false)

	func counted() -> bool:
		return _at >= _won - 0.0001

	func fade_out() -> void:
		if not visible:
			return
		if _tw and _tw.is_valid():
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 0.0, Motion.d(0.2))
		_tw.tween_callback(func(): visible = false)

	static func _closed(poly: PackedVector2Array) -> PackedVector2Array:
		var o := poly.duplicate()
		o.append(poly[0])
		return o

	func panel_rect() -> Rect2:
		var w := minf(size.x * 0.88, 420.0)
		var h := minf(size.y * 0.8, 230.0)
		return Rect2((size - Vector2(w, h)) * 0.5, Vector2(w, h))

	func _draw() -> void:
		var r := panel_rect()
		if r.size.x < 120.0 or r.size.y < 120.0:
			return
		var k := r.size.y / 230.0
		draw_colored_polygon(UI.rounded_rect_poly(r.grow(6.0), 22.0), Color(UI.INK, 0.55))
		draw_colored_polygon(UI.rounded_rect_poly(r, 18.0), Color(UI.INK, 0.94))
		draw_polyline(_closed(UI.rounded_rect_poly(r, 18.0)), UI.GOLD, 2.0, true)
		draw_polyline(_closed(UI.rounded_rect_poly(r.grow(-6.0), 13.0)), Color(UI.GOLD, 0.3), 1.0, true)
		var x0 := r.position.x
		var wd := r.size.x
		var y := r.position.y + 30.0 * k
		draw_string(UI.SEMI, Vector2(x0, y), feature, HORIZONTAL_ALIGNMENT_CENTER, wd, int(13.0 * k), UI.SUB)
		if intro:
			y += 64.0 * k
			draw_string(UI.DISPLAY, Vector2(x0, y), "BONUS", HORIZONTAL_ALIGNMENT_CENTER, wd, int(56.0 * k), UI.GOLD)
			y += 44.0 * k
			draw_string(UI.DISPLAY, Vector2(x0, y), "%d FREE SPINS" % spins, HORIZONTAL_ALIGNMENT_CENTER, wd, int(28.0 * k), UI.TEXT)
			y += 34.0 * k
			draw_string(UI.SEMI, Vector2(x0, y), "Get ready", HORIZONTAL_ALIGNMENT_CENTER, wd, int(15.0 * k), UI.SUB)
			return
		y += 36.0 * k
		draw_string(UI.DISPLAY, Vector2(x0, y), "FREE SPINS COMPLETE", HORIZONTAL_ALIGNMENT_CENTER, wd, int(26.0 * k), UI.GOLD)
		y += 30.0 * k
		draw_string(UI.SEMI, Vector2(x0, y), "TOTAL WIN", HORIZONTAL_ALIGNMENT_CENTER, wd, int(13.0 * k), UI.SUB)
		y += 56.0 * k
		var fs := int(56.0 * k)
		var shown := amount if counted() else Game.money_short(_at)
		var af := UI.caps_font(amount)
		var tw := af.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > wd - 24.0:
			fs = int(float(fs) * (wd - 24.0) / tw)
		draw_string(UI.caps_font(shown), Vector2(x0, y), shown, HORIZONTAL_ALIGNMENT_CENTER, wd, fs, UI.TEXT)
		if not counted():
			return   # the bets and the tier come once the count is done
		y += 32.0 * k
		var line := xbet if tier == "" else "%s  ·  %s" % [xbet, tier]
		draw_string(UI.SEMI, Vector2(x0, y), line, HORIZONTAL_ALIGNMENT_CENTER, wd, int(15.0 * k), UI.GOLD if tier != "" else UI.TEXT)


class ResultStrip extends BoxContainer:
	## Up to five small chips, newest first: "+£1.2K" in gold for a win,
	## "−£500" in grey for a loss. Quiet on purpose: no big numbers to chase.
	## A row (newest on the left), or a column down a game's right edge.
	const KEEP := 5
	var key := ""
	var fit := 0.0   # pinned on a game: the room along the strip (0 = no limit)

	func _init(k := "") -> void:
		key = k
		custom_minimum_size = Vector2(0, 28)
		add_theme_constant_override("separation", 6)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := UI.label("Last", UI.FS_CAPTION, UI.sub())
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(t)
		_paint()

	func add_text(text: String, won: bool) -> void:
		## A labelled result (Crash shows where each round crashed: "2.31×").
		var all := _all()
		var list: Array = all.get(key, [])
		list.push_front([text, won])
		while list.size() > KEEP:
			list.pop_back()
		all[key] = list
		_paint()

	static func _all() -> Dictionary:
		if typeof(Game.ui.get("casino_last")) != TYPE_DICTIONARY:
			Game.ui["casino_last"] = {}
		return Game.ui["casino_last"]

	func add(net: float) -> void:
		var all := _all()
		var list: Array = all.get(key, [])
		list.push_front(snappedf(net, 0.01))
		while list.size() > KEEP:
			list.pop_back()
		all[key] = list
		_paint()

	func repaint() -> void:
		get_child(0).size_flags_horizontal = Control.SIZE_SHRINK_END if vertical else Control.SIZE_FILL
		_paint()

	func _paint() -> void:
		var end := Control.SIZE_SHRINK_END if vertical else Control.SIZE_FILL
		for i in range(get_child_count() - 1, 0, -1):
			var c := get_child(i)
			remove_child(c)
			c.queue_free()
		var list: Array = _all().get(key, [])
		# Always the same row (never an empty gap): before the first round it says so.
		if list.is_empty():
			var e := UI.label("No rounds yet", UI.FS_CAPTION, UI.sub())
			e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			e.size_flags_horizontal = end
			e.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(e)
			return
		for v in list:
			var won := false
			var t := ""
			if typeof(v) == TYPE_ARRAY and (v as Array).size() >= 2:
				t = String(v[0])
				won = bool(v[1])
			else:
				var net := float(v)
				won = net > 0.004
				t = ("+" if won else ("−" if net < -0.004 else "")) + Game.money_short(absf(net))
			var l := UI.label(t, UI.FS_CAPTION, UI.GOLD if won else UI.sub(), won)
			l.add_theme_stylebox_override("normal", UI.box(UI.RAISED, 12, 10, 4))
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			l.size_flags_horizontal = end
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)
		# Newest first, so the oldest drop off when there isn't room.
		if fit > 0.0:
			var gap := float(get_theme_constant("separation"))
			var used := 0.0
			for c in get_children():
				var m := (c as Control).get_combined_minimum_size()
				used += (m.y if vertical else m.x) + gap
				(c as Control).visible = used - gap <= fit


class BetBar extends HBoxContainer:
	## The bet: - and + step through round amounts up to the table limit, Max
	## jumps to the limit. `locked` while a round runs (the amount stays
	## readable; only the buttons fade). Slots with their own ladders set
	## `external` and answer the stepped / maxed signals themselves.
	signal stepped(d: int)
	signal maxed
	signal type_pressed   # external ladders: the page opens CasinoGame.bet_entry itself
	var value := 0.0
	var pay_x := 2.0      # the game's usual big win in bets (CasinoGame.full_pay_x)
	var locked := false:
		set(v):
			locked = v
			for b in [minus, plus, mx, half, dbl]:
				if b:
					(b as Control).modulate.a = 0.4 if v else 1.0
	var external := false:
		set(v):
			external = v
			# Slots step through their own line-bet ladders: no ½ / ×2 there.
			for b in [half, dbl]:
				if b:
					(b as Control).visible = not v
	var minus: Button
	var plus: Button
	var mx: Button
	var half: Button     # ½ and ×2: quick halving and doubling (hidden on slots' own ladders)
	var dbl: Button
	var _mid: VBoxContainer
	var _l: Label
	var _sub: Label
	var _ladder: Array = []
	var key := ""   # the game's id: the last bet chosen is remembered (Game.ui)

	func _init() -> void:
		add_theme_constant_override("separation", 6)
		custom_minimum_size = Vector2(0, 52)
		half = _b("½", 48)
		half.pressed.connect(func(): _scale(0.5))
		add_child(half)
		minus = _icon_b("minus", 48)
		minus.pressed.connect(func(): _step(-1))
		add_child(minus)
		var mid := VBoxContainer.new()
		_mid = mid
		mid.resized.connect(_fit_value)
		mid.add_theme_constant_override("separation", -4)
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Tap the amount to type one (1.11.x): it sits in a quiet field outline.
		mid.mouse_filter = Control.MOUSE_FILTER_STOP
		mid.mouse_default_cursor_shape = Control.CURSOR_IBEAM
		mid.tooltip_text = "Type a bet" if Kit.desktop else ""
		var down := [Vector2(-999, -999)]
		mid.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					down[0] = e.global_position
				elif down[0].distance_to(e.global_position) < 24.0 and not Kit.stray(mid):
					_open_entry())
		Kit.watch(mid)
		mid.draw.connect(func():
			var r := Rect2(Vector2(-2, -4), mid.size + Vector2(4, 8))
			mid.draw_colored_polygon(UI.rounded_rect_poly(r, 10.0), Color(UI.INK, 0.35))
			mid.draw_polyline(UI.rounded_rect_poly(r, 10.0) + PackedVector2Array([r.position + Vector2(10, 0)]), Color(UI.TEXT, 0.14), 1.0, true))
		add_child(mid)
		_l = UI.display("", 24)
		_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mid.add_child(_l)
		_sub = UI.label("", UI.FS_CAPTION, UI.sub())
		_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sub.clip_text = true   # the cap note never widens the dock
		_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_sub.visible = false
		mid.add_child(_sub)
		plus = _icon_b("plus", 48)
		plus.pressed.connect(func(): _step(1))
		add_child(plus)
		dbl = _b("×2", 48)
		dbl.add_theme_font_size_override("font_size", UI.FS_BODY)
		dbl.pressed.connect(func(): _scale(2.0))
		add_child(dbl)
		mx = _b("Max", 56)
		mx.add_theme_font_size_override("font_size", UI.FS_SECONDARY if not Kit.desktop else 14)
		if Kit.desktop:
			custom_minimum_size.y = CasinoGame.DESK_BTN_H
			add_theme_constant_override("separation", 4)
			half.tooltip_text = "Halve the bet"
			minus.tooltip_text = "Lower the bet  (Down)"
			plus.tooltip_text = "Raise the bet  (Up)"
			dbl.tooltip_text = "Double the bet"
			mx.tooltip_text = "The biggest bet whose even-money wins are paid in full (a bigger win can be capped)"
			_l.add_theme_font_size_override("font_size", 20)
		mx.pressed.connect(func():
			# Max: the biggest bet whose big win is still paid in full (all in
			# is in the typed bet, named so).
			if locked:
				Motion.shake(mx)
				return
			Kit.haptic("selection")
			if external:
				maxed.emit()
				return
			_rebuild()
			var full := minf(CasinoGame.full_pay_bet(pay_x), Game.chips())
			var pick: float = _ladder[0]
			var fits := false
			for v in _ladder:
				if float(v) <= full + 0.001:
					pick = float(v)
					fits = true
			value = pick
			Kit.toast(("Max bet: %s" if fits else "Smallest bet: %s") % Game.money_short(value))
			_chose())
		add_child(mx)
		if not Kit.desktop:
			_fit_narrow()
			Kit.layout_changed.connect(func(_l: bool): _fit_narrow())

	func _fit_narrow() -> void:
		## A narrow phone (320 units at Extra text, 1.11.12): the bar was wider
		## than the screen and Max ran off it. Tighter gaps and side padding.
		var tight := Kit.column_width() < 320.0
		# Narrower than the bar's 301 (288 at 320 units, Extra text): gaps of 2
		# and a 48 wide Max, so no button runs off the right edge.
		var tighter := Kit.column_width() < 306.0
		add_theme_constant_override("separation", 2 if tighter else (4 if tight else 6))
		mx.custom_minimum_size.x = 48.0 if tighter else 56.0
		for b in [half, dbl, mx]:
			for st in ["normal", "hover", "pressed", "disabled", "focus"]:
				if (b as Button).has_theme_stylebox_override(st):
					var sb := (b as Button).get_theme_stylebox(st).duplicate() as StyleBox
					sb.content_margin_left = 4.0 if tight else 14.0
					sb.content_margin_right = 4.0 if tight else 14.0
					(b as Button).add_theme_stylebox_override(st, sb)

	func _icon_b(kind: String, w: float) -> Button:
		## Minus and plus as drawn icons (an ASCII "-" read as a dash).
		var b := _b("", w)
		var ic := Icon.new(kind, UI.TEXT, 22.0 if not Kit.desktop else 16.0)
		ic.position = Vector2((w - 22.0) * 0.5, 15.0)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		if Kit.desktop:
			b.resized.connect(func(): ic.position = ((b.size - ic.size) * 0.5).round())
		return b

	func _b(t: String, w: float) -> Button:
		var b := UI.pill(t, UI.RAISED, UI.TEXT, 22, 14)
		b.custom_minimum_size = Vector2(w, 52)
		if Kit.desktop:
			# A computer: compact steps, corners of 8, a tooltip each.
			UI.paint(b, UI.RAISED, UI.TEXT, 8)
			b.custom_minimum_size = Vector2(maxf(32.0, w - 16.0), CasinoGame.DESK_BTN_H)
			b.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
		Kit.press_fx(b)
		return b

	func _open_entry() -> void:
		if locked:
			Motion.shake(_mid)
			return
		Kit.tick()
		# Autoplay stops while you type: between two autospins the sheet opened,
		# the next spin ran under it, and the new bet then set the price of the
		# free spins that spin had won (paid for at the old, small bet).
		var page: Node = get_parent()
		while page != null and not page is CasinoGame:
			page = page.get_parent()
		if page != null:
			(page as CasinoGame).stop_auto()
		if external:
			type_pressed.emit()
			return
		_rebuild()
		CasinoGame.bet_entry(value, _ladder[0], pay_x, func(v: float):
			value = maxf(_ladder[0], v)
			_chose())

	func show_text(t: String, sub := "", warn := false) -> void:
		## warn: the line under the amount is the cap note (gold). A cap note
		## too wide for its slot says less ("Max win £887B", then "Capped", then "Cap").
		UI.set_display(_l, t)
		_sub_raw = sub
		_warn = warn
		_fit_sub()
		_sub.visible = sub != ""
		_sub.add_theme_color_override("font_color", UI.GOLD if warn else UI.sub())
		_fit_value()

	var _sub_raw := ""
	var _warn := false

	func _fit_sub() -> void:
		var sub := _sub_raw
		if _warn and _mid != null and _mid.size.x > 0.0:
			var f := _sub.get_theme_font("font")
			var fs := _sub.get_theme_font_size("font_size")
			for alt in [_sub_raw, _sub_raw.replace("Wins capped at", "Max win"), "Capped", "Cap"]:
				sub = String(alt)
				if f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= _mid.size.x - 4.0:
					break
		if _sub.text != sub:
			_sub.text = sub

	func _fit_value() -> void:
		## The amount shrinks (24 down to 15) rather than run out of its slot.
		if _l == null or _mid == null or _mid.size.x <= 0.0:
			return
		_fit_sub()
		var fs := 24 if not Kit.desktop else 20
		while fs > 15 and UI.caps_font(_l.text).get_string_size(_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > _mid.size.x - 2.0:
			fs -= 1
		_l.add_theme_font_size_override("font_size", fs)

	func _scale(f: float) -> void:
		## ½ halves the bet, ×2 doubles it, inside the table's smallest and
		## largest bet. Off the - / + ladder is fine: any amount can be bet.
		if locked:
			Motion.shake(half if f < 1.0 else dbl)
			return
		_rebuild()
		var lo: float = _ladder[0]
		var hi: float = _ladder[_ladder.size() - 1]
		var nv := clampf(floor(value * f * 100.0) / 100.0, lo, hi)
		if absf(nv - value) < 0.005:
			Motion.shake(half if f < 1.0 else dbl)
			if f > 1.0:
				Kit.toast("That's all your chips")
			return
		Kit.haptic("selection")
		value = nv
		_chose()

	func _rebuild() -> void:
		var top := Game.casino_max_bet()
		_ladder = []
		# The floor never sits above the full-pay bet, or every bet could only
		# lose to the win cap (big chips against small income).
		var v := CasinoGame.nice(maxf(1.0, minf(top / 500.0, CasinoGame.full_pay_bet(pay_x))))
		while v < top - 0.001 and _ladder.size() < 40:
			_ladder.append(v)
			var p := pow(10.0, floor(log(v) / log(10.0) + 1e-9))
			var m := roundf(v / p)
			v = (2.0 if m < 2.0 else (5.0 if m < 5.0 else 10.0)) * p
		_ladder.append(top)

	func refresh() -> void:
		if external:
			return
		_rebuild()
		if value <= 0.0:
			value = CasinoGame.start_bet(key, _ladder[_ladder.size() - 1], 0.0, _ladder[0], pay_x)
		# r13: not mid-round: your chips are down by the stake then, and a bet
		# over half of them was cut for this round's label and the next bet.
		if not (locked or Game.taking_bet()):
			value = minf(value, _ladder[_ladder.size() - 1])
		_show()

	func _step(d: int) -> void:
		if locked:
			Motion.shake(minus if d < 0 else plus)
			return
		if external:
			stepped.emit(d)
			return
		Kit.haptic("selection")
		_rebuild()
		var i := 0
		for k in range(_ladder.size()):
			if _ladder[k] <= value + 0.001:
				i = k
		if d < 0 and value > _ladder[i] + 0.001:
			i += 1   # between two steps: − goes to the one just below
		var ni := clampi(i + d, 0, _ladder.size() - 1)
		if ni == i and d > 0 and value >= _ladder[_ladder.size() - 1] - 0.001:
			Motion.shake(plus)
			Kit.toast("That's all your chips")
		value = _ladder[ni]
		_chose()

	func _chose() -> void:
		## A bet you picked: shown, and remembered for next time.
		CasinoGame.save_bet(key, value)
		_show()

	func _show() -> void:
		var cn := CasinoGame.cap_note(value, pay_x)
		show_text(Game.money_short(value), cn, cn != "")


class ChipButton extends Button:
	## A round casino chip you can tap; the chosen one sits up on a gold ring.
	var value := 1.0
	var tier := 0
	var selected := false

	func _init(v := 1.0, t := 0) -> void:
		value = v
		tier = t
		focus_mode = Control.FOCUS_NONE
		flat = true
		custom_minimum_size = Vector2(52, 52)
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		if Kit.desktop:
			# A computer: a size smaller, lifted a touch under the mouse, and named.
			custom_minimum_size = Vector2(48, 50)
			set_meta("own_hover", true)
			tooltip_text = "%s chip" % Game.money_short(v)
			mouse_entered.connect(func():
				_hover = true
				queue_redraw())
			mouse_exited.connect(func():
				_hover = false
				queue_redraw())

	var _hover := false

	func _draw() -> void:
		var r := 22.0 if not Kit.desktop else 21.0
		var lift := 3.0 if selected or _hover else 0.0
		var c := size * 0.5 - Vector2(0, lift)
		var pen := Pen.new(self)
		if selected:
			pen.draw_circle(c + Vector2(0, lift), r + (4.0 if not Kit.desktop else 3.0), UI.GOLD)
		elif _hover:
			pen.draw_circle(c + Vector2(0, lift), r + 3.0, Color(UI.TEXT, 0.35))
		CasinoGame.draw_chip(pen, c, r, tier, CasinoGame.chip_text(value), Kit.desktop)
		pen.done()
