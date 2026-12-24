class_name VideoPokerPage
extends CasinoGame
## Video poker, Jacks or Better (9/6). Deal five cards, tap the ones to keep,
## draw. A fresh deck every hand. Money: the bet is taken (and saved) at Deal;
## at Draw the result is worked out and paid at once, then the new cards flip
## over. Leaving mid-hand draws with what you held and pays it; if the app is
## killed mid-hand the stake was already taken, so that hand is lost.

const CARD := Vector2(64, 88)

var _pm := PokerMath.new()
var _phase := "idle"        # idle, hold, show
var _holds := [false, false, false, false, false]
var _bet_now := 0.0
var _hidden_win := 0.0
var _last := ""             # last result id
var _cards: Array = []      # CardSlot x5
var _cards_row: HBoxContainer
var _pay: PayTable
var _result: Label
var _tip: Label
var _bet: BetBar
var _go: Button
var _hint: Button
var _hold_l: Label          # short screens (no room for the pay table): what you hold now
var _felt: PanelContainer
var _shown_win := 0.0       # a computer: the machine's WIN meter
var _deal_until := 0        # msec: the dealt cards are still turning over


func _init() -> void:
	super("Video poker", true)


func play_button() -> Button:
	return _go


func finish_for_test() -> void:
	if _phase == "hold":
		_on_go()
	await get_tree().create_timer(0.3).timeout


func build_game() -> void:
	var felt := PanelContainer.new()
	_felt = felt
	var fsb := StyleBoxEmpty.new()   # the cabinet is drawn below; this only pads the content
	fsb.content_margin_left = 8    # five cards just fit a 358 px column
	fsb.content_margin_right = 8
	fsb.content_margin_top = 16
	fsb.content_margin_bottom = 16
	if Kit.desktop:
		# A computer: inside the bar top, the bezel and the meter strip.
		_set_margins(fsb)
	felt.add_theme_stylebox_override("panel", fsb)
	felt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if Kit.desktop:
		felt.draw.connect(func(): _draw_cabinet(felt))
	else:
		# A machine cabinet: a bevelled frame around a lit green screen.
		felt.draw.connect(func():
			var face := CasinoGame.draw_frame(felt, Rect2(Vector2.ZERO, felt.size), 18.0, UI.FELT.darkened(0.15))
			for k in 4:
				var t := float(k + 1) / 5.0
				var rr := Rect2(face.position + face.size * t * 0.15, face.size * (1.0 - t * 0.3))
				felt.draw_colored_polygon(UI.rounded_rect_poly(rr, 12.0), Color(UI.FELT.lightened(0.05), 0.25)))
	area.add_child(felt)
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 10)
	fv.alignment = BoxContainer.ALIGNMENT_CENTER
	felt.add_child(fv)
	_pay = PayTable.new()
	_pay.size_flags_vertical = Control.SIZE_EXPAND_FILL   # takes the room left; hides on a short screen
	fv.add_child(_pay)
	_result = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fv.add_child(_result)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4 if not Kit.desktop else 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row = row
	fv.add_child(row)
	for i in 5:
		var cs := CardSlot.new(i)
		cs.pressed.connect(func(): _toggle(cs.index))
		row.add_child(cs)
		_cards.append(cs)
	# Under the cards: a hint while idle, "Suggest holds" while holding.
	var under := CenterContainer.new()
	under.custom_minimum_size = Vector2(0, 48)
	fv.add_child(under)
	_tip = UI.label("Jacks or better pays", UI.FS_CAPTION, UI.FELT_LINE)
	under.add_child(_tip)
	_hint = UI.pill("Suggest holds", Color(UI.INK, 0.35), UI.TEXT, 15, 24)
	_hint.custom_minimum_size = Vector2(168, 48)
	_hint.pressed.connect(_on_hint)
	Kit.press_fx(_hint)
	under.add_child(_hint)
	_hold_l = UI.label("", UI.FS_SECONDARY, UI.GOLD, true)
	_hold_l.clip_text = true
	_hold_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hold_l.visible = false
	dock.add_child(_hold_l)
	_bet = BetBar.new()
	_bet.key = game_id()
	_bet.pay_x = full_pay_x()
	dock.add_child(_bet)
	_go = primary("Deal", _on_go)
	dock.add_child(_go)
	tree_exiting.connect(_settle_on_leave)
	if Kit.desktop:
		felt.resized.connect(func(): _fit_cards(felt))
		_tip.text = ""   # the machine's pay table says it
		_result.add_theme_font_override("font", UI.DISPLAY)
		_result.add_theme_font_size_override("font_size", UI.FS_FIGURE)
		_hint.custom_minimum_size = Vector2(168, 40)
		under.custom_minimum_size.y = 40
	else:
		# A narrow phone (320 units at Extra text, 1.11.12): five 64 cards
		# made the page wider than the screen and Max ran off it.
		_fit_phone_cards()
		Kit.layout_changed.connect(func(_l: bool): _fit_phone_cards())
	_show_idle_line()


func _fit_phone_cards() -> void:
	# The cabinet's insets, and the gaps between cards: 4 each, 2 when four
	# 4s would leave a card under the 48 touch size (320 units at Extra text).
	var full := _frame_w() - SIDE_W - 16.0 if beside else Kit.column_width()
	var sep := 4 if full - 36.0 - 16.0 >= 240.0 else 2
	_cards_row.add_theme_constant_override("separation", sep)
	var room := full - 36.0 - 4.0 * sep
	var cw := floorf(clampf(room / 5.0, 44.0, CARD.x))
	var sz := Vector2(cw, floorf(cw * CARD.y / CARD.x))
	for c in _cards:
		(c as CardSlot).set_card(sz)


func in_jackpot() -> bool:
	return false


func desk_board_max() -> Vector2:
	## A computer: the machine takes the whole stage.
	return Vector2(1500, 1300)


const BEZEL := 46.0     # a computer: bar top and brass bezel round the screen
const METER_H := 46.0   # the BET and WIN meters under the cards
var _k := 1.0           # a computer: 0.7 on a short stage (a slimmer cabinet, bigger cards)


func _set_margins(fsb: StyleBoxEmpty) -> void:
	fsb.content_margin_left = BEZEL * _k + 18.0
	fsb.content_margin_right = BEZEL * _k + 18.0
	fsb.content_margin_top = BEZEL * _k + 14.0 * _k
	fsb.content_margin_bottom = (BEZEL + METER_H) * _k + 8.0


func _draw_cabinet(felt: Control) -> void:
	## A computer: a video poker machine in the casino's frame family (walnut
	## and brass), a deep bezel, a curved CRT glass with scan lines and a sheen,
	## and a strip of amber LED meters (bet and win) along its foot.
	var r := Rect2(Vector2.ZERO, felt.size)
	if r.size.x < 200.0 or r.size.y < 200.0:
		return
	# The case: the casino's one frame family (as Crash, Plinko, Races and
	# Tower): dark walnut with a lit top edge, then a brass bezel.
	var rad := 22.0
	felt.draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 6), r.size), rad), Color(UI.INK, 0.6))
	felt.draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.WALNUT_DARK)
	CasinoDecor.wood_rail(felt, r, rad, 14.0 * _k)
	CasinoDecor.brass_rect(felt, r.grow(-14.0 * _k), rad - 14.0 * _k, maxf(3.0, 4.0 * _k))
	var face := r.grow(-18.0 * _k)
	var fp := UI.rounded_rect_poly(face, 12.0)
	_rgrad(felt, fp, face.position.y, face.end.y, UI.SIDE.lerp(UI.RAISED, 0.3), UI.INK)
	var bz := r.grow(-24.0 * _k)
	# The bezel: a deep dark lip, chrome, then the tube's black surround.
	felt.draw_colored_polygon(UI.rounded_rect_poly(bz.grow(3.0), 17.0), Color(UI.VIGNETTE, 0.9))
	felt.draw_colored_polygon(UI.rounded_rect_poly(bz, 14.0), UI.VIGNETTE)
	CasinoDecor.brass_rect(felt, bz, 14.0, maxf(3.0, 4.0 * _k))
	var glass := bz.grow(-12.0 * _k)
	var gp := UI.rounded_rect_poly(glass, 14.0)
	felt.draw_colored_polygon(gp, UI.INK)
	var uv := PackedVector2Array()
	for p in gp:
		uv.append((p - glass.position) / glass.size)
	# The screen's glow, then the tube's dark curved corners.
	felt.draw_colored_polygon(gp, Color(UI.FELT_MID, 0.85), uv, CasinoDecor.radial_texture(0.7))
	felt.draw_colored_polygon(gp, Color(UI.FELT_LAMP, 0.3), uv, CasinoDecor.radial_texture(1.8))
	felt.draw_colored_polygon(gp, Color(UI.VIGNETTE, 0.85), uv, CasinoDecor.radial_texture(3.0, true))
	# Scan lines, very faint.
	var y := glass.position.y + 3.0
	while y < glass.end.y - 2.0:
		felt.draw_line(Vector2(glass.position.x + 4.0, y), Vector2(glass.end.x - 4.0, y), Color(UI.INK, 0.1), 1.0)
		y += 3.0
	# The curved glass: a soft sheen over the top third, bowed like a tube,
	# and a fine bright line where the glass meets the bezel.
	var sh := PackedVector2Array()
	var cols := PackedColorArray()
	var top := glass.position.y + 6.0
	var depth := glass.size.y * 0.3
	for t in [0.0, 1.0]:   # (the straight top as two points: a row of points in line won't fill)
		sh.append(Vector2(glass.position.x + 10.0 + (glass.size.x - 20.0) * t, top))
		cols.append(Color(UI.TEXT, 0.035))
	for i in range(1, 16):
		var t := 1.0 - float(i) / 16.0
		sh.append(Vector2(glass.position.x + 10.0 + (glass.size.x - 20.0) * t, top + depth * (0.55 + 0.45 * sin(PI * t))))
		cols.append(Color(UI.TEXT, 0.0))
	felt.draw_polygon(sh, cols)
	felt.draw_polyline(CasinoDecor.closed(gp), Color(UI.VIGNETTE, 0.95), 3.0, true)
	felt.draw_arc(Vector2(glass.get_center().x, glass.position.y + glass.size.x * 1.6), glass.size.x * 1.6 - 3.0, -PI * 0.5 - 0.22, -PI * 0.5 + 0.22, 32, Color(UI.TEXT, 0.12), 1.5, true)
	# The meters: BET on the left, WIN on the right, amber on black.
	var mh := METER_H * _k
	var m := Rect2(Vector2(glass.position.x + 14.0, glass.end.y - mh + 2.0), Vector2(glass.size.x - 28.0, mh - 8.0 * _k - 4.0))
	felt.draw_colored_polygon(UI.rounded_rect_poly(m, 6.0), UI.VIGNETTE)
	felt.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(m, 6.0)), Color(UI.DIM, 0.8), 1.0, true)
	var bet := _bet_now if _phase != "idle" else (_bet.value if _bet != null else 0.0)
	var amber := UI.BULB_ON
	var fs := int(22.0 * _k)
	var base := m.position.y + m.size.y * 0.5 + float(fs) * 0.36
	felt.draw_string(UI.SEMI, Vector2(m.position.x + 14.0, base - 2.0), "BET", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(amber, 0.6))
	CasinoDecor.neon_text(felt, UI.DISPLAY, Vector2(m.position.x + 52.0, base), Game.money_short(bet), fs, amber, 0.8)
	var wt := Game.money_short(_shown_win)
	var ww := UI.DISPLAY.get_string_size(wt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	CasinoDecor.neon_text(felt, UI.DISPLAY, Vector2(m.end.x - 14.0 - ww, base), wt, fs, amber, 0.55 if _shown_win <= 0.0 else 1.0)
	felt.draw_string(UI.SEMI, Vector2(m.end.x - 14.0 - ww - 44.0, base - 2.0), "WIN", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(amber, 0.6))


static func _rgrad(ci: CanvasItem, poly: PackedVector2Array, top_y: float, bot_y: float, top: Color, bot: Color) -> void:
	var cols := PackedColorArray()
	for p in poly:
		cols.append(top.lerp(bot, clampf((p.y - top_y) / maxf(1.0, bot_y - top_y), 0.0, 1.0)))
	ci.draw_polygon(poly, cols)


static func _grad(ci: CanvasItem, r: Rect2, a: Color, b: Color, across := false) -> void:
	## A plain gradient over r: top to bottom, or left to right when across.
	var cols := PackedColorArray([a, b, b, a]) if across else PackedColorArray([a, a, b, b])
	ci.draw_polygon(UI.rect_poly(r), cols)


func _fit_cards(felt: Control) -> void:
	## A computer: the cards as big as the machine allows (at most 200 wide),
	## with the pays, the result line and Suggest holds still fitting under.
	if felt.size.x < 100.0:
		return
	var k := 0.7 if felt.size.y < 800.0 else 1.0
	if k != _k:
		_k = k
		_set_margins(felt.get_theme_stylebox("panel") as StyleBoxEmpty)
		_result.add_theme_font_size_override("font_size", UI.FS_FIGURE if k >= 1.0 else 22)   # desktop-ok: under 1 only on a short computer stage
		felt.queue_redraw()
	var w := (felt.size.x - 2.0 * (BEZEL * _k + 18.0) - 4.0 * 12.0) / 5.0 * 0.92
	# Under the bezel and meters: the pay table (at least 150), the result
	# line, HELD over the cards, the HOLD buttons and Suggest holds.
	var h_room := felt.size.y - ((2.0 * BEZEL + METER_H) * _k + 22.0) - (214.0 if _k >= 1.0 else 150.0) - 34.0 - 26.0 - 39.0 - 40.0 - 40.0
	var cw := floorf(clampf(minf(w, h_room * CARD.x / CARD.y), CARD.x, 200.0))
	var sz := Vector2(cw, floorf(cw * CARD.y / CARD.x))
	for c in _cards:
		(c as CardSlot).set_card(sz)


func go_word() -> String:
	return "deal, draw"


func desk_keys_text() -> String:
	return super().replace("  ·  I rules", "  ·  1 to 5 hold  ·  I rules")


func desk_key(code: Key) -> bool:
	## A computer: 1 to 5 hold or free the cards, left to right.
	var i := -1
	if code >= KEY_1 and code <= KEY_5:
		i = int(code - KEY_1)
	elif code >= KEY_KP_1 and code <= KEY_KP_5:
		i = int(code - KEY_KP_1)
	if i >= 0:
		if _phase == "hold":
			_toggle(i)
		return true   # (the lobby's number keys never open a game over this one)
	return super(code)


func is_busy() -> bool:
	## The cards turning over after a draw (paid already): the rail's numbers
	## wait for them. Also the first moments of a deal.
	return _phase == "show" or Time.get_ticks_msec() < _deal_until


func game_id() -> String:
	return "poker"


func details_text(_extra := "") -> String:
	return super("A fresh deck every hand. %s Suggest holds for a good play." % ("Click" if Kit.desktop else "Tap"))


func info_content() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(how_to(["Deal five cards.", ("Click" if Kit.desktop else "Tap") + " the cards to keep, then draw.", "Pays are times your bet."]))
	var gap := Control.new()   # a small gap before the pay table
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	for p in PokerMath.PAYTABLE:
		box.add_child(pay_line(String(p[1]), "%d×" % int(p[2]), String(p[0]) == _last))
	box.add_child(note("Jacks or better: a pair of Jacks, Queens, Kings or Aces.", UI.TEXT))
	return box


func _show_idle_line() -> void:
	_result.text = "" if Kit.desktop else "Jacks or better"   # (a computer: the pay table's title says it)
	_result.add_theme_color_override("font_color", UI.TEXT)


func refresh() -> void:
	if _go == null:
		return
	if _felt != null and Kit.desktop:
		_felt.queue_redraw()   # the meters
	_bet.locked = _phase == "hold"
	_bet.refresh()
	status.set_chips(Game.chips() - _hidden_win)
	_go.text = "Draw" if _phase == "hold" else "Deal · " + Game.money_short(_bet.value)
	set_go(_go, _phase != "show")
	_hint.visible = _phase == "hold"
	_tip.visible = _phase != "hold"
	for c in _cards:
		(c as CardSlot).choosing = _phase == "hold"
	# While you choose, the row of the hand you already hold is outlined; after
	# the draw, the winning row is filled.
	var now := PokerMath.evaluate(_pm.hand) if _phase == "hold" else ""
	_pay.soft = _phase == "hold"
	_pay.highlight = _last if _phase == "idle" else now
	_hold_l.visible = _page_size().y < SHORT_H and _phase == "hold"   # a short table has no room for the pays
	_hold_l.text = ("You hold: %s · %d×" % [PokerMath.name_of(now), int(PokerMath.pays(now))]) if now != "" else "You hold: nothing yet"
	_hold_l.add_theme_color_override("font_color", UI.GOLD if now != "" else UI.SUB)


func layout_changed_game(_landscape: bool) -> void:
	if not Kit.desktop and _cards_row != null:
		_fit_phone_cards()   # beside its controls the table is narrower
	refresh()


func _toggle(i: int) -> void:
	if _phase != "hold":
		return
	Kit.haptic("selection")
	_holds[i] = not _holds[i]
	_cards[i].held = _holds[i]


func _on_hint() -> void:
	if _phase != "hold":
		return
	Kit.tick()
	_holds = PokerMath.auto_hold(_pm.hand)
	for i in 5:
		_cards[i].held = _holds[i]


func _on_go() -> void:
	if _phase == "show":
		Motion.shake(_go)   # the drawn cards are still turning: no new hand yet
		return
	if _phase == "hold":
		hold_taps()
		_draw_now(true)
		return
	_bet.refresh()
	var bet := _bet.value
	if bet > Game.chips() + 0.001:
		Kit.toast("Not enough chips")
		Motion.shake(_go)
		offer_chips()
		return
	if not Game.casino_stake(bet, 1.0, false):
		Kit.toast("That bet isn't allowed")
		Motion.shake(_go)
		return
	Kit.sound("tap")
	hold_taps()   # Deal becomes Draw under the finger: a double tap only deals
	_bet_now = bet
	_last = ""
	_pm.deal()
	_holds = [false, false, false, false, false]
	_phase = "hold"
	status.clear_win()
	_result.text = "Hold cards, then draw"
	_result.add_theme_color_override("font_color", UI.TEXT)
	_shown_win = 0.0
	for i in 5:
		_cards[i].held = false
		_cards[i].show_card(_pm.hand[i], float(i) * 0.06, true)
	_deal_until = Time.get_ticks_msec() + int(Motion.d(0.6) * 1000.0)
	refresh()


func _draw_now(animate: bool) -> float:
	_pm.draw(_holds)
	var id := PokerMath.evaluate(_pm.hand)
	var win := _bet_now * PokerMath.pays(id)
	var paid := Game.casino_pay(win, false) if win > 0.0 else 0.0   # paid and saved before the cards turn
	_phase = "show"
	_last = id
	if not animate:
		return paid
	_hidden_win = paid
	var k := 0
	for i in 5:
		if not _holds[i]:
			_cards[i].show_card(_pm.hand[i], float(k) * 0.08)
			k += 1
	var wait := Motion.d(0.35 + 0.08 * float(k))
	var stake := _bet_now
	get_tree().create_timer(wait).timeout.connect(func():
		if not is_instance_valid(self):
			return
		_hidden_win = 0.0
		_shown_win = paid
		if paid > 0.0:
			Kit.sound("coin")
			if paid > stake + 0.001 and paid < stake * 25.0:   # (25 and up: win_fx's fanfare)
				Kit.sound("win_big" if paid >= stake * 6.0 else "win_small")
			_result.text = PokerMath.name_of(id) + ("" if paid > stake + 0.001 else ", bet back")
			if paid < stake - 0.001:   # the round's cap cut it below the bet: never "bet back"
				_result.text = "Capped: %s back" % Game.money_short(paid)
			_result.add_theme_color_override("font_color", UI.GOLD if paid > stake + 0.001 else UI.TEXT)
		else:
			_result.text = "No win"
			_result.add_theme_color_override("font_color", UI.SUB)
		_phase = "idle"
		win_fx(paid, stake, 25.0)
		refresh())
	refresh()
	return paid


func left_payout() -> float:
	## What leaving now would pay (Game saves it when the app is paused): the
	## draw with the cards held, or the hand as dealt with none held.
	if _phase != "hold":
		return 0.0
	var h := _pm.hand.duplicate()
	var deck := _pm.deck.duplicate()
	for i in 5:
		if _holds.has(true) and not _holds[i]:
			h[i] = deck.pop_back()
	return _bet_now * PokerMath.pays(PokerMath.evaluate(h))


func _settle_on_leave() -> void:
	## Leaving mid-hand draws with the cards held and pays the result. With
	## nothing held the hand is settled as dealt (no draw): leaving never throws
	## away a made hand.
	if Kit.moving_pages:
		return   # r6: moved on a turn, not left
	if _phase == "hold":
		if not _holds.has(true):
			for i in _holds.size():
				_holds[i] = true
		var paid := _draw_now(false)
		# Said aloud, as blackjack does: the result is never settled unseen.
		Kit.toast("You left mid-hand: " + ("%s back" % Game.money_short(paid) if paid > 0.004 else "bet lost"))


class CardSlot extends Button:
	var index := 0
	var held := false:
		set(v):
			held = v
			queue_redraw()
	var choosing := false:   # the hold step: unheld cards show a quiet HOLD tag
		set(v):
			choosing = v
			if Kit.desktop:   # a pointing hand while a click holds the card
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
			queue_redraw()
	var _face: BlackjackPage.CardNode
	var _card: Dictionary = {}
	var card := VideoPokerPage.CARD   # its size (a computer deals them bigger)
	var tag_h := 17.0

	func _init(i := 0) -> void:
		index = i
		focus_mode = Control.FOCUS_NONE
		flat = true
		custom_minimum_size = Vector2(card.x, card.y + 22)
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_face = BlackjackPage.CardNode.new()   # drawn in code: crisp at any size
		_face.up = false
		_face.size = card
		add_child(_face)

	func set_card(sz: Vector2) -> void:
		## A computer: a bigger card and HOLD tag.
		if sz == card:
			return
		card = sz
		tag_h = 34.0 if Kit.desktop else (17.0 if sz.x < 100.0 else 24.0)
		_face.size = sz
		_face.pivot_offset = sz * 0.5
		custom_minimum_size = Vector2(sz.x, sz.y + tag_h + 5.0)
		queue_redraw()

	func show_card(c: Dictionary, delay: float, dealt := false) -> void:
		## Turn this card over to show c: a new deal turns from the back
		## (card_deal), a draw from the old face (card_flip).
		_card = c
		var turn := func():
			if not is_instance_valid(_face):
				return
			if dealt:
				Kit.sound("card_deal")
			CasinoDecor.flip_card(_face, func():
				_face.card = c
				_face.up = true
				_face.queue_redraw(), not dealt)
		if dealt:
			_face.up = false
			_face.queue_redraw()
		if delay > 0.0 and not Motion.reduced():
			get_tree().create_timer(delay).timeout.connect(turn)
		else:
			turn.call()

	func _draw() -> void:
		if Kit.desktop:
			_draw_desk()
			return
		# A soft shadow under the card (the card face itself is a child, drawn on top).
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(2, 4), card), 6.0), Color(UI.INK, 0.45))
		var r := Rect2(Vector2(4, card.y + 3), Vector2(size.x - 8, tag_h))
		var fs := 13 if tag_h < 20.0 else 15
		var ty := 13.0 if tag_h < 20.0 else r.size.y * 0.5 + float(fs) * 0.36   # phones as they were
		if held:
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(-5, -5), card + Vector2(10, 10)), 9.0), Color(UI.GOLD, 0.25))
			draw_polyline(UI.rounded_rect_poly(Rect2(Vector2(-2, -2), card + Vector2(4, 4)), 7.0), UI.GOLD, 2.5, true)
			draw_colored_polygon(UI.rounded_rect_poly(r, r.size.y * 0.5), UI.GOLD)
			draw_string(UI.SEMI, r.position + Vector2(0, ty), "HELD", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, UI.INK)
		elif choosing:
			draw_polyline(UI.rounded_rect_poly(r, r.size.y * 0.5), Color(UI.TEXT, 0.4), 1.2, true)
			draw_string(UI.SEMI, r.position + Vector2(0, ty), "HOLD", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, UI.SUB)


	func _draw_desk() -> void:
		## A computer: a lit amber glow round a held card, and the machine's
		## HOLD button under it (lit when held, dim when you can't hold).
		if held:
			var gr := Rect2(Vector2.ZERO, card)
			for k in 3:
				draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(gr.grow(3.0 + float(k) * 3.0), 10.0 + float(k) * 3.0)), Color(UI.BULB_ON, 0.28 - float(k) * 0.08), 3.0, true)
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(gr.grow(2.0), 9.0)), UI.BULB_ON, 2.0, true)
		var b := Rect2(Vector2(6, card.y + 9.0), Vector2(size.x - 12.0, tag_h - 4.0))
		var lit := held
		var ready := choosing and not held
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(b.position + Vector2(0, 3), b.size), 7.0), Color(UI.INK, 0.6))   # the button's side
		if lit:
			draw_colored_polygon(UI.rounded_rect_poly(b.grow(5.0), 11.0), Color(UI.BULB_ON, 0.16))
			draw_colored_polygon(UI.rounded_rect_poly(b, 7.0), UI.BULB_ON)
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(b.position + Vector2(3, 2), Vector2(b.size.x - 6.0, b.size.y * 0.4)), 5.0), Color(UI.BRASS_GLINT, 0.35))
		else:
			draw_colored_polygon(UI.rounded_rect_poly(b, 7.0), UI.BULB_OFF.darkened(0.25 if ready else 0.45))
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(b.position + Vector2(3, 2), Vector2(b.size.x - 6.0, b.size.y * 0.4)), 5.0), Color(UI.BRASS_GLINT, 0.06))
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(b, 7.0)), Color(UI.BRASS, 0.8 if (lit or ready) else 0.35), 1.2, true)
		var fs := 16
		var tc: Color = UI.INK if lit else Color(UI.BULB_ON, 0.75 if ready else 0.3)
		draw_string(UI.DISPLAY, Vector2(b.position.x, b.get_center().y + float(fs) * 0.36), "HELD" if lit else "HOLD", HORIZONTAL_ALIGNMENT_CENTER, b.size.x, fs, tc)


class PayTable extends Control:
	## The pays on the felt, quiet, as on a real machine; the winning hand lights gold.
	var highlight := "":
		set(v):
			if v != highlight:
				highlight = v
				queue_redraw()
	var soft := false:   # the hand you hold before the draw: an outline, not a fill
		set(v):
			if v != soft:
				soft = v
				queue_redraw()

	func _draw() -> void:
		if Kit.desktop:
			_draw_desk()
			return
		## Two columns (five rows and four), half the height of one long list.
		var n := PokerMath.PAYTABLE.size()
		var per := int(ceil(float(n) / 2.0))
		var fs := 13 if not Kit.desktop else 15   # a computer reads it from further back
		var h := minf(18.0 if not Kit.desktop else 24.0, (size.y - 26.0) / float(per))
		if h < 14.0:
			return   # too short to read: the i sheet has the pays
		if h < 20.0:
			fs = 13
		var tot := h * float(per) + 26.0
		var pw := size.x - 8.0 if not Kit.desktop else minf(size.x - 8.0, 760.0)   # a computer: a panel, not a banner
		var pr := Rect2(Vector2(floorf((size.x - pw) * 0.5), (size.y - tot) * 0.5), Vector2(pw, tot))
		draw_colored_polygon(UI.rounded_rect_poly(pr, 10.0), Color(UI.INK, 0.45))
		draw_polyline(UI.rounded_rect_poly(pr, 10.0), Color(UI.GOLD, 0.3), 1.0, true)
		draw_string(UI.SEMI, Vector2(pr.position.x, pr.position.y + 16), "JACKS OR BETTER · PAYS × BET", HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, fs, UI.GOLD)
		var y0 := pr.position.y + 22.0
		var cw := (pr.size.x - 8.0) / 2.0
		draw_line(Vector2(pr.position.x + 4.0 + cw, y0), Vector2(pr.position.x + 4.0 + cw, y0 + h * float(per)), Color(UI.GOLD, 0.2), 1.0)
		for i in n:
			var p: Array = PokerMath.PAYTABLE[i]
			var col_i := i / per
			var x := pr.position.x + 4.0 + cw * float(col_i)
			var y := y0 + h * float(i % per)
			var on := String(p[0]) == highlight
			var lit := on and not soft
			if lit:
				draw_colored_polygon(UI.rounded_rect_poly(Rect2(Vector2(x + 2, y), Vector2(cw - 4, h)), 6.0), UI.GOLD)
			elif on:
				draw_polyline(UI.rounded_rect_poly(Rect2(Vector2(x + 2, y), Vector2(cw - 4, h)), 6.0), UI.GOLD, 1.5, true)
			var tc: Color = UI.INK if lit else (UI.GOLD if on else Color(UI.TEXT, 0.8))
			var ly := y + h * 0.74 if not Kit.desktop else y + h * 0.5 + float(fs) * 0.36
			# r6: a long hand name ("Straight flush") at Extra text steps down
			# a size or two rather than being cut ("Straight flus").
			var nfs := fs
			while nfs > 9 and UI.SEMI.get_string_size(String(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > cw - 52.0:
				nfs -= 1
			draw_string(UI.SEMI, Vector2(x + 8, ly), String(p[1]), HORIZONTAL_ALIGNMENT_LEFT, cw - 52, nfs, tc)
			draw_string(UI.SEMI, Vector2(x + cw - 48, ly), "%d×" % int(p[2]), HORIZONTAL_ALIGNMENT_RIGHT, 40, fs, UI.INK if lit else UI.GOLD)

	func _draw_desk() -> void:
		## A computer: the machine's lit glass pay table. A neon title, the
		## hands in cream and the pays in amber, two columns; the hand you
		## hold is outlined and a win lights its row.
		var n := PokerMath.PAYTABLE.size()
		var per := int(ceil(float(n) / 2.0))
		var big := size.y >= 300.0
		var head := 54.0 if big else 42.0
		var h := clampf((size.y - head - 22.0) / float(per), 0.0, 40.0)
		if h < 18.0:
			return
		var fs := int(clampf(h * 0.56, 14.0, 21.0))
		var pw := minf(size.x, 980.0)
		var tot := head + h * float(per) + 18.0
		var pr := Rect2(Vector2(floorf((size.x - pw) * 0.5), floorf((size.y - tot) * 0.5)), Vector2(pw, tot))
		# Lit glass: a dark panel with a warm light behind it (brightest in
		# the middle), a brass frame and the glass's own reflection.
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(pr.position + Vector2(0, 5), pr.size), 12.0), Color(UI.INK, 0.6))
		draw_colored_polygon(UI.rounded_rect_poly(pr, 12.0), UI.VIGNETTE)
		var gp := UI.rounded_rect_poly(pr.grow(-4.0), 9.0)
		var uv := PackedVector2Array()
		for p in gp:
			uv.append((p - pr.position) / pr.size)
		draw_colored_polygon(gp, Color(UI.SIDE.lerp(UI.FELT_MID, 0.5), 0.9), uv, CasinoDecor.radial_texture(0.5))
		draw_colored_polygon(gp, Color(UI.LAMP_WARM, 0.13), uv, CasinoDecor.radial_texture(1.2))
		var gr := pr.grow(-5.0)
		VideoPokerPage._grad(self, Rect2(gr.position, Vector2(gr.size.x, gr.size.y * 0.35)), Color(UI.TEXT, 0.07), Color(UI.TEXT, 0.0))
		CasinoDecor.brass_rect(self, pr, 12.0, 3.0)
		CasinoDecor.neon_text(self, UI.DISPLAY, Vector2(pr.position.x, pr.position.y + (40.0 if big else 32.0)), "JACKS OR BETTER", 32 if big else 25, UI.NEON, 1.0, pr.size.x)
		var y0 := pr.position.y + head
		var cw := (pr.size.x - 32.0) / 2.0
		var x_l := pr.position.x + 16.0
		draw_line(Vector2(x_l + cw, y0 + 2.0), Vector2(x_l + cw, y0 + h * float(per) - 2.0), Color(UI.BRASS, 0.35), 1.0)
		for i in n:
			var p: Array = PokerMath.PAYTABLE[i]
			var x := x_l + cw * float(i / per)
			var y := y0 + h * float(i % per)
			var on := String(p[0]) == highlight
			var lit := on and not soft
			var row := Rect2(Vector2(x + 6.0, y + 2.0), Vector2(cw - 12.0, h - 4.0))
			if lit:
				draw_colored_polygon(UI.rounded_rect_poly(row.grow(6.0), 12.0), Color(UI.BULB_ON, 0.14))
				draw_colored_polygon(UI.rounded_rect_poly(row.grow(3.0), 9.0), Color(UI.BULB_ON, 0.25))
				draw_colored_polygon(UI.rounded_rect_poly(row, 7.0), UI.BULB_ON)
			elif on:
				draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(row, 7.0)), UI.BULB_ON, 1.6, true)
			var base := y + h * 0.5 + float(fs) * 0.36
			draw_string(UI.SEMI, Vector2(row.position.x + 12.0, base), String(p[1]), HORIZONTAL_ALIGNMENT_LEFT, cw - 90.0, fs, UI.INK if lit else UI.IVORY)
			var pay := "%d×" % int(p[2])
			if lit:
				draw_string(UI.DISPLAY, Vector2(row.end.x - 82.0, base + 1.0), pay, HORIZONTAL_ALIGNMENT_RIGHT, 70.0, fs + 4, UI.INK)
			else:
				draw_string(UI.DISPLAY, Vector2(row.end.x - 82.0, base + 1.0), pay, HORIZONTAL_ALIGNMENT_RIGHT, 70.0, fs + 4, UI.BULB_ON)
