class_name BlackjackPage
extends CasinoGame
## Blackjack at a felt table with cards drawn in code (draw_card). Six decks,
## shuffled for every hand; dealer stands on 17; blackjack pays 3 to 2;
## double on any two cards; split once.
##
## Money: the bet is taken (and saved) at Deal, a double or split takes its
## extra stake the moment you tap it, and the result is paid the moment the
## hand ends, before the dealer's cards finish moving. Leaving the page in the
## middle of a hand stands on what's left and pays it out, so no stake is
## lost to a closed page. If the app itself is killed mid-hand, the stake was
## already taken and saved, so that hand is lost, never refunded (as at a
## real table): a restart can't undo a bad hand.

const SMALL_CARD := Vector2(62, 84)
const TINY_CARD := Vector2(50, 68)   # a low table (Extra text on a small phone): the two rows stay apart
const LOW_TABLE := 260.0            # under this the small cards would overlap
const BIG_CARD := Vector2(76, 103)   # a tall table (upright on most phones)
static var CARD := SMALL_CARD


static func fit_cards(table_h: float) -> void:
	## Bigger cards when the table has the height for them and its printing.
	CARD = BIG_CARD if table_h >= 470.0 else (SMALL_CARD if table_h >= LOW_TABLE - 2.0 else TINY_CARD)


static func pays_ratio() -> String:
	## Blackjack's pay as the felt prints it, from BlackjackMath.BJ_PAYS:
	## 1.5 reads "3 to 2".
	var x := BlackjackMath.BJ_PAYS
	for d in range(1, 13):
		var n := x * float(d)
		if absf(n - roundf(n)) < 0.001:
			return "%d to %d" % [int(roundf(n)), d]
	return "%.2f to 1" % x


static func pays_text() -> String:
	return "Blackjack pays " + pays_ratio()


static func stands_text() -> String:
	return "Dealer stands on all %ds" % BlackjackMath.DEALER_STANDS

var _bj := BlackjackMath.new()
var _table: TableView
var _chip_row: HBoxContainer
var _idle_row: HBoxContainer
var _play_row: HBoxContainer
var _deal_b: Button
var _clear_b: Button
var _hit_b: Button
var _stand_b: Button
var _double_b: Button
var _split_b: Button
var _hint_b: Button
var _total_b: RoulettePage.TotalPill   # the bet beside the chips: a tap types one
var _fly: Control                      # chips sliding from the tray to the bet spot

var _bet := 0.0
var _bet_n := 0             # chips in the bet's stack (one per tap; a typed bet as few as make it)
var _hand := 0              # bumped by each deal, so a late "Place your bets" stays quiet
var _denoms: Array = []
var _staked := 0.0          # stakes taken for the hand on the table
var _settled := true        # the hand on the table has been paid
var _paid := 0.0
var _revealing := false     # results show once the cards stop moving
var _hidden_win := 0.0      # chips not yet shown while the cards move


func _init() -> void:
	super("Blackjack", true)


func short_board() -> Control:
	return _table


func board_least() -> float:
	return LOW_TABLE   # the dealer's hand over yours, not touching


func build_game() -> void:
	_table = TableView.new()
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.add_child(_table)
	# A window resize or a turn mid-hand: the cards move to the new table.
	_table.resized.connect(func():
		if _bj.phase != "idle" and not _table._cards.is_empty():
			_sync())
	# Dock, before a hand: chips to add to the bet and Clear, then Deal.
	_idle_row = HBoxContainer.new()
	_idle_row.add_theme_constant_override("separation", 8)
	_idle_row.custom_minimum_size = Vector2(0, 52)
	dock.add_child(_idle_row)
	dock.resized.connect(func(): Kit.layout_soon(_fit_chip_row))
	_chip_row = HBoxContainer.new()
	_chip_row.add_theme_constant_override("separation", 4)   # 5 chips + Clear fit the narrowest phone column (358)
	_chip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_chip_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_idle_row.add_child(_chip_row)
	_total_b = RoulettePage.TotalPill.new("Bet")
	_total_b.pressed.connect(_on_total)
	_idle_row.add_child(_total_b)
	_clear_b = _btn(quiet("Clear", Callable()), _on_clear)
	_clear_b.custom_minimum_size = Vector2(72, PRIMARY_H)
	_clear_b.size_flags_horizontal = Control.SIZE_FILL
	# During a hand: Hint, Split, Double; then Hit and Stand (Stand nearest the thumb).
	_play_row = HBoxContainer.new()
	_play_row.add_theme_constant_override("separation", 8)
	_play_row.custom_minimum_size = Vector2(0, 52)
	dock.add_child(_play_row)
	_hint_b = _btn(quiet("?", Callable()), _on_hint)
	_hint_b.size_flags_horizontal = Control.SIZE_FILL
	_hint_b.custom_minimum_size.x = 52
	_play_row.add_child(_hint_b)
	_split_b = _btn(quiet("Split", Callable()), _on_split)
	_play_row.add_child(_split_b)
	_double_b = _btn(quiet("Double", Callable()), _on_double)
	_play_row.add_child(_double_b)
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 8)
	dock.add_child(pr)
	pr.add_child(_clear_b)   # before a hand: [Clear][Deal]
	_deal_b = primary("Deal", _on_deal)
	pr.add_child(_deal_b)
	_hit_b = _btn(quiet("Hit", Callable()), _on_hit)
	_hit_b.custom_minimum_size.y = PRIMARY_H
	_hit_b.add_theme_font_size_override("font_size", UI.FS_BODY)
	pr.add_child(_hit_b)
	_stand_b = primary("Stand", _on_stand)
	pr.add_child(_stand_b)
	if Kit.desktop:
		_hit_b.tooltip_text = "Take a card  (H)"
		_stand_b.tooltip_text = "Keep your hand  (S)"
		_double_b.tooltip_text = "Double the bet, take one card  (D)"
		_split_b.tooltip_text = "Split a pair into two hands  (P)"
		_hint_b.tooltip_text = "Show the best play"
		_clear_b.tooltip_text = "Take the bet back  (C)"
		_deal_b.tooltip_text = "Deal  (Space)"
	_fly = RoulettePage.fly_layer(self)
	# Bets are open: said once across the felt as the table comes up.
	_table.banner.show_call("Place your bets", UI.IVORY, 1.1, 0.5, func() -> bool: return _bj.phase != "player")


func in_jackpot() -> bool:
	return false


func desk_board_max() -> Vector2:
	## A computer: the table takes the whole stage (the room round the
	## half-moon is part of the picture).
	return Vector2(2400, 1600)


func go_word() -> String:
	return "deal"


func desk_keys_text() -> String:
	return "Space deal  ·  H hit  ·  S stand  ·  D double  ·  P split  ·  C clear  ·  I rules  ·  Esc back"


func is_busy() -> bool:
	## A hand in play, its cards still turning over, or chips on the move:
	## the rail's numbers wait until the table has shown the result.
	return _bj.phase == "player" or _revealing or (_table != null and _table.chips_moving())


func desk_key(code: Key) -> bool:
	## A computer: the moves on their first letters. Space only deals (S
	## stands), so a second Space never ends a hand by mistake.
	match code:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if _bj.phase == "player":
				return true
			return press_key(_deal_b)
		KEY_H:
			return press_key(_hit_b)
		KEY_S:
			return press_key(_stand_b)
		KEY_D:
			return press_key(_double_b)
		KEY_P:
			return press_key(_split_b)
		KEY_C:
			return press_key(_clear_b)
	return super(code)


func game_id() -> String:
	return "blackjack"


func details_text(_extra := "") -> String:
	return super("%d decks, shuffled every hand." % BlackjackMath.DECKS)


func info_content() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(how_to(["Beat the dealer. Over 21 loses.", "Dealer stands on %d. Double any two cards. Split once." % BlackjackMath.DEALER_STANDS, ("Click" if Kit.desktop else "Tap") + " ? for the best play."]))
	var gap := Control.new()   # a small gap before the pays
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	box.add_child(_pays_box())
	box.add_child(note("Hit: take a card.\nStand: stop there.\nDouble: twice the bet, one card.\nSplit: a pair makes two hands.", UI.TEXT))   # the four buttons, in plain words
	return box


func _pays_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	for p in [["Blackjack", pays_ratio()], ["Win", "1 to 1"], ["Push (a tie)", "bet back"]]:
		box.add_child(pay_line(p[0], p[1]))
	return box


func _btn(b: Button, call: Callable) -> Button:
	## A dock button that shakes when its move isn't allowed now.
	b.pressed.connect(func():
		if taps_held():
			return   # the second tap of a double tap (the hand just moved on)
		if b.get_meta("blocked", false):
			Motion.shake(b)
			return
		call.call())
	return b


func _pick(b: Button, on: bool) -> void:
	## Quiet buttons: RAISED when allowed, faded when not (still tappable).
	b.set_meta("blocked", not on)
	b.modulate.a = 1.0 if on else 0.4


# ---- chips and bet ----------------------------------------------------------

func _rebuild_chips() -> void:
	var d := CasinoGame.denoms(Game.casino_ref_bet())
	if d == _denoms:
		return
	_denoms = d
	for ch in _chip_row.get_children():
		ch.queue_free()
	for i in range(_denoms.size()):
		var v: float = _denoms[i]
		var cb := ChipButton.new(v, i)
		cb.pressed.connect(func(): _add_bet(v, cb))
		_chip_row.add_child(cb)
	if _bet <= 0.0 or _bet > Game.casino_max_bet():
		_bet = CasinoGame.start_bet(game_id(), Game.casino_max_bet(), _denoms[1] if _denoms.size() > 1 else _denoms[0], 0.0, full_pay_x())
		_bet_n = RoulettePage.chip_count(_bet, 0)


func _fit_chip_row() -> void:
	## A narrow phone with a long bet ("£300Qa"): the biggest chips step aside
	## (two always stay) so the Bet pill never runs off the screen.
	if dock == null or dock.size.x <= 0.0:
		return
	var chips: Array = _chip_row.get_children().filter(func(c): return c is ChipButton and not c.is_queued_for_deletion())
	for c in chips:
		(c as Control).visible = true
	var i := chips.size() - 1
	# The frame's width, not the dock's: a dock wider than its room (the content
	# pushed it) would always say it fits.
	var room := minf(dock.size.x, _frame_w()) if not Kit.desktop else dock.size.x
	while i >= 2 and _idle_row.get_combined_minimum_size().x > room + 0.5:
		(chips[i] as Control).visible = false
		i -= 1


func _on_total() -> void:
	## The bet beside the chips: type an amount for the bet spot.
	if _bj.phase == "player":
		Kit.toast("Bets are in for this hand")
		Motion.shake(_total_b)
		return
	if _revealing:
		Motion.shake(_total_b)
		return
	Kit.tick()
	var lo: float = _denoms[0] if not _denoms.is_empty() else 0.01
	CasinoGame.bet_entry(_bet if _bet > 0.0 else lo, lo, full_pay_x(), _typed)


func _typed(v: float) -> void:
	## A typed bet goes on the spot as one stack, within the table limit.
	if _bj.phase == "player" or _revealing or not is_inside_tree():
		return
	var mx := Game.casino_max_bet()
	if v > mx + 0.001:
		v = mx
		Kit.toast("That's all your chips")
	_bet = v
	_bet_n = RoulettePage.chip_count(v, 0)
	_table.stop_rebet()
	_table.drop_all = true   # the spot is empty until the typed stack lands
	_slide_to_spot(_total_b, v)
	refresh()


func _slide_to_spot(from: Control, value: float) -> void:
	## A chip slides from the tray (or the typed bet) to the bet spot; the
	## stack grows by one as it lands. Less motion: it is simply there.
	var spot := _table.get_global_transform() * _table.stack_base(_table.bet_center(0, 1), _bet_n)
	if from == null or not from.is_visible_in_tree() or Motion.reduced():   # reduced-checked
		Kit.sound("chip")
		_table.landed()
		return
	var g := BlackjackPage.ChipSprite.new()
	g.r = _table.bet_r()
	g.tier = CasinoGame.chip_tier(value)
	g.text = CasinoGame.chip_text(value)
	_fly.add_child(g)
	g.size = Vector2(g.r * 2.4, g.r * 2.4)
	g.position = from.get_global_rect().get_center() - g.size * 0.5 - _fly.global_position
	var top := spot - Vector2(0, RoulettePage.stack_rise(g.r, mini(_bet_n, RoulettePage.STACK_MAX)))
	_table.in_flight += 1
	_table._hold_busy(Motion.d(0.4))
	CasinoDecor.chip_slide(g, top - g.size * 0.5 - _fly.global_position, 0.0, "chip")
	RoulettePage.land_later(g, Motion.d(0.33), _table.landed)


func _add_bet(v: float, cb: Control) -> void:
	if _bj.phase == "player":
		Kit.toast("Bets are in for this hand")
		return
	if taps_held():
		return   # the second tap of a Double or Stand lands on a chip
	if _revealing:
		Motion.shake(cb)   # faded until the last hand's cards are shown
		return
	var mx := Game.casino_max_bet()
	if _bet + v > mx + 0.001:
		Kit.toast("That's all your chips")
		Motion.shake(cb)
		return
	_table.stop_rebet()   # the last bet's stack is back at once, under this chip
	_bet += v
	_bet_n += 1
	_table.banner.hide_now()
	Kit.haptic("selection")
	_slide_to_spot(cb, v)   # from the tray onto the stack, with its click
	refresh()


func _on_clear() -> void:
	if _bj.phase == "player":
		return
	if _bet <= 0.0:
		Motion.shake(_clear_b)
		return
	Kit.tick()
	_bet = 0.0
	_bet_n = 0
	refresh()


# ---- the hand -------------------------------------------------------------------

func _on_deal() -> void:
	if _bj.phase == "player":
		return
	if _revealing:
		Motion.shake(_deal_b)   # the last hand is still turning over
		return
	if _bet <= 0.0:
		Kit.toast(("Click" if Kit.desktop else "Tap") + " a chip to bet")
		Motion.shake(_deal_b)
		return
	if _bet > Game.chips() + 0.001:
		Kit.toast(CasinoGame.no_chips_text())
		Motion.shake(_deal_b)
		return
	if not Game.casino_stake(_bet, 1.0, false):
		Kit.toast("That's all your chips")
		Motion.shake(_deal_b)
		return
	Kit.haptic("medium")
	CasinoGame.save_bet(game_id(), _bet)   # the next visit starts at this bet
	_staked = _bet
	_settled = false
	_paid = 0.0
	_hand += 1
	_table.outcomes = []
	_table.clear_cards()
	_bj.deal(_bet)
	# The dealer's call across the felt, a beat before the first card.
	_table.banner.show_call("No more bets", UI.GOLD, 0.6)
	_table.deal_lead = Motion.d(0.45)
	_after_move()


func _on_hit() -> void:
	if not _bj.can_hit():
		return
	Kit.tick()
	_bj.hit()
	_after_move()


func _on_stand() -> void:
	if _bj.phase != "player":
		return
	Kit.tick()
	_bj.stand()
	_after_move()


func _on_double() -> void:
	if not _bj.can_double():
		Motion.shake(_double_b)
		return
	var extra := float(_bj.current_hand()["bet"])
	if extra > Game.chips() + 0.001:
		Kit.toast("Not enough chips to double")
		Motion.shake(_double_b)
		return
	if not Game.casino_stake(extra, 2.0, false, true):
		Motion.shake(_double_b)
		return
	Kit.haptic("medium")
	_staked += _bj.double()
	_after_move()


func _on_split() -> void:
	if not _bj.can_split():
		Motion.shake(_split_b)
		return
	var extra := float(_bj.hands[0]["bet"])
	if extra > Game.chips() + 0.001:
		Kit.toast("Not enough chips to split")
		Motion.shake(_split_b)
		return
	if not Game.casino_stake(extra, 2.0, false, true):
		Motion.shake(_split_b)
		return
	Kit.haptic("medium")
	_staked += _bj.split()
	_after_move()
	_table.split_chips(float(_bj.hands[0]["bet"]), float(_bj.hands[1]["bet"]))


func _on_hint() -> void:
	if _bj.phase != "player":
		return
	var h: Dictionary = _bj.current_hand()
	# Short of the extra stake: the best move you can still pay for.
	var can_pay := float(h["bet"]) <= Game.chips() + 0.001
	var mv := BlackjackMath.basic_strategy(h["cards"], _bj.dealer_up(), can_pay and _bj.can_double(), can_pay and _bj.can_split())
	Kit.tick()
	Kit.toast("Best play: %s" % mv.capitalize())


func _after_move() -> void:
	## Pays at once when the hand is over, then lets the cards catch up.
	hold_taps()   # Stand becomes Deal (and Deal becomes Hit/Stand) under the finger
	var t := _sync()
	if _bj.is_over() and not _settled:
		_settle()
		_revealing = true
		_hidden_win = _paid
		get_tree().create_timer(t + Motion.d(0.15)).timeout.connect(func():
			if is_instance_valid(self):
				_show_result())
	refresh()


func _settle() -> void:
	var res := _bj.result()
	_paid = Game.casino_pay(float(res["payout_total"]), false, _staked)
	_settled = true
	GameLog.info("casino", "Blackjack: staked %s, back %s" % [Game.money(_staked), Game.money(_paid)])


func _show_result() -> void:
	_revealing = false
	_hidden_win = 0.0
	_table.banner.hide_now()   # (a hand over at the deal: the call never outlives it)
	var res := _bj.result()
	var outs: Array = []
	for h in res["hands"]:
		outs.append(String(h["outcome"]))
	_table.outcomes = outs
	var bets: Array = []
	for h in _bj.hands:
		bets.append(float(h["bet"]))
	_table.settle_chips(outs, bets, _bet if _bet <= Game.chips() + 0.001 else 0.0)
	if is_real_win(_paid, _staked) and not outs.has("blackjack"):
		Kit.sound("win_small")   # (a blackjack gets win_fx's fanfare)
	_table.queue_redraw()
	# The tags on the felt say win, push or lose; the win counts up in the status row.
	win_fx(_paid, _staked, 2.5 if outs.has("blackjack") else 99.0, _table.get_global_rect().get_center())
	# Once the result has had its moment, bets are open again (unless the
	# next hand came first).
	var h := _hand
	_table.banner.show_call("Place your bets", UI.IVORY, 1.0, 2.6, func() -> bool:
		return h == _hand and _bj.phase != "player" and not _revealing)
	refresh()


func _exit_tree() -> void:
	# Leaving mid-hand: stand on what's left and pay it, so nothing is lost
	# without a word: the toast says what the stand paid.
	if Kit.moving_pages:
		return   # r6: moved on a turn, not left
	if _bj.phase == "player" and not _settled:
		settle_mine(_stand_out.bind(true))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _bj.phase == "player" and not _settled:
		_stand_out(false)


func left_payout() -> float:
	## What standing now would pay (Game saves it when the app is paused).
	if _bj.phase != "player" or _settled:
		return 0.0
	var c := _bj.copy()
	while not c.is_over():
		c.stand()
	return float(c.result()["payout_total"])


func left_stake() -> float:
	return _staked


func _stand_out(say: bool) -> void:
	## Stand on every hand, pay the result. `say`: tell the player what came of it.
	while not _bj.is_over():
		_bj.stand()
	_settle()
	if say:
		Kit.toast("You left mid-hand, so it stood: " + ("%s back" % Game.money_short(_paid) if _paid > 0.004 else "bet lost"))


# ---- drawing the cards ----------------------------------------------------------

func _sync() -> float:
	## Moves cards to where the state says, dealing new ones from the shoe.
	## Returns how long the moves take.
	var want: Array = []   # [card, pos, face_up]
	var w := _table.size.x if _table.size.x > 0.0 else minf(_frame_w(), board_max().x)   # before the first layout
	var h := _table.size.y if _table.size.y > 0.0 else 420.0
	if not Kit.desktop:
		fit_cards(h)
	var over := _bj.is_over()
	if Kit.desktop and not _table.geo.is_empty():
		return _sync_desk(over)
	# Player hands along the bottom, side by side after a split.
	var hands: Array = _bj.hands
	var n_h := hands.size()
	var py := h - CARD.y - 52.0
	var centers: Array = [w * 0.5] if n_h <= 1 else [w * 0.27, w * 0.73]
	var room := (w - 40.0) if n_h <= 1 else (w * 0.46 - 8.0)
	_table.hand_labels = []
	for hi in range(n_h):
		var cards: Array = hands[hi]["cards"]
		var pstep := card_step(cards.size(), room)
		var span := CARD.x + pstep * float(cards.size() - 1)
		var x0 := float(centers[hi]) - span * 0.5
		for ci in range(cards.size()):
			# Each new card sits a little higher, like a fanned hand.
			want.append([cards[ci], Vector2(x0 + pstep * float(ci), py - float(ci) * 2.0), true])
		var hv := BlackjackMath.hand_value(cards)
		_table.hand_labels.append({"pos": Vector2(float(centers[hi]), py + CARD.y + 22.0), "text": _total_text(cards, bool(hands[hi]["from_split"])), "active": not over and hi == _bj.active and n_h > 1, "bet": float(hands[hi]["bet"]), "doubled": bool(hands[hi]["doubled"]), "bust": int(hv["total"]) > 21})
	# Dealer along the top; the second card stays face down until the end.
	var dc: Array = _bj.dealer
	# The dealer's row stays clear of the shoe at the top right.
	var dstep := card_step(dc.size(), w - 2.0 * (TableView.SHOE.x + 34.0))
	var dspan := CARD.x + dstep * float(dc.size() - 1)
	var dx0 := w * 0.5 - dspan * 0.5
	for ci in range(dc.size()):
		want.append([dc[ci], Vector2(dx0 + dstep * float(ci), 34.0), over or ci == 0])
	_table.dealer_label = _total_text(dc) if over else (_total_text([dc[0]]) if not dc.is_empty() else "")
	return _table.place_cards(want)


func _sync_desk(over: bool) -> float:
	## A computer: the dealer's cards under the tray, yours above your
	## betting spot (a split: above the two spots beside it).
	var g := _table.geo
	var cs: Vector2 = g["card"]
	var want: Array = []
	var hands: Array = _bj.hands
	var n_h := hands.size()
	var tw: float = g["tw"]
	_table.hand_labels = []
	for hi in range(n_h):
		var cards: Array = hands[hi]["cards"]
		var spot := _table.bet_center(hi, n_h)
		var room := (tw * 0.5) if n_h <= 1 else (tw * 0.4 - 12.0)
		var pstep := card_step(cards.size(), room)
		var span := cs.x + pstep * float(cards.size() - 1)
		var x0 := spot.x - span * 0.5
		var py := spot.y - float(g["bet_r"]) - 40.0 - cs.y
		for ci in range(cards.size()):
			want.append([cards[ci], Vector2(x0 + pstep * float(ci), py - float(ci) * 2.0), true])
		var hv := BlackjackMath.hand_value(cards)
		_table.hand_labels.append({"pos": Vector2(spot.x, spot.y - float(g["bet_r"]) - 20.0), "text": _total_text(cards, bool(hands[hi]["from_split"])), "active": not over and hi == _bj.active and n_h > 1, "bet": float(hands[hi]["bet"]), "doubled": bool(hands[hi]["doubled"]), "bust": int(hv["total"]) > 21})
	var dc: Array = _bj.dealer
	var shoe: Rect2 = g["shoe"]
	var dstep := card_step(dc.size(), 2.0 * (shoe.position.x - float(g["cx"])) - 40.0)
	var dspan := cs.x + dstep * float(dc.size() - 1)
	var dx0 := float(g["cx"]) - dspan * 0.5
	for ci in range(dc.size()):
		want.append([dc[ci], Vector2(dx0 + dstep * float(ci), g["dealer_y"]), over or ci == 0])
	_table.dealer_label = _total_text(dc) if over else (_total_text([dc[0]]) if not dc.is_empty() else "")
	return _table.place_cards(want)


static func card_step(n: int, room: float) -> float:
	## How far apart the cards in a hand sit: wide enough that a face card's
	## picture shows (about 60% of a card), closer when the hand is long.
	if n <= 1:
		return 0.0
	return clampf((room - CARD.x) / float(n - 1), 20.0, CARD.x * 0.6)


func _total_text(cards: Array, from_split := false) -> String:
	if cards.is_empty():
		return ""
	if not from_split and BlackjackMath.is_blackjack(cards):   # 21 after a split pays 1 to 1
		return "Blackjack"
	var hv := BlackjackMath.hand_value(cards)
	var t := int(hv["total"])
	if t > 21:
		return "%d · bust" % t
	if bool(hv["soft"]) and t < 21 and not _bj.is_over():   # a finished hand reads its one total
		return "%d/%d" % [t - 10, t]
	return str(t)


func refresh() -> void:
	if _deal_b == null:
		return
	_rebuild_chips()
	var playing := _bj.phase == "player"
	status.set_chips(Game.chips() - (_hidden_win if _revealing else 0.0))
	var on := _staked if (playing or _revealing) else _bet
	_table.bet_amount = on
	# The stack: a chip per tap; a double (or the split's second stake)
	# stands as tall again.
	var n := RoulettePage.chip_count(_bet, _bet_n)
	if on > 0.0 and _bet > 0.0 and absf(on - _bet) > 0.005:
		n = maxi(1, roundi(float(n) * on / _bet))
	_table.bet_n = n if on > 0.0 else 0
	_table.hand_n = RoulettePage.chip_count(_bet, _bet_n) if _bet > 0.0 else 1
	_total_b.show_amount(on)
	_fit_chip_row()
	_total_b.modulate.a = 0.4 if (playing or _revealing) else 1.0
	_clear_b.visible = not playing
	_table.set_limit(Game.casino_max_win())   # no bet limit (1.11.x): the plaque names the payout cap
	_table.queue_redraw()
	_idle_row.visible = not playing
	_play_row.visible = playing
	_deal_b.visible = not playing
	_hit_b.visible = playing
	_stand_b.visible = playing
	_deal_b.text = "Deal · " + Game.money_short(_bet) if _bet > 0.0 else "Deal"
	set_go(_deal_b, _bet > 0.0 and not _revealing)
	_pick(_clear_b, _bet > 0.0 and not _revealing)
	if playing:
		_pick(_hit_b, _bj.can_hit())
		_pick(_double_b, _bj.can_double())
		_pick(_split_b, _bj.can_split())
		set_go(_stand_b, true)
	for ch in _chip_row.get_children():
		if ch is ChipButton:
			(ch as Control).modulate.a = 0.4 if _revealing else 1.0


class TableView extends Control:
	## The felt, the shoe, the bet circle, totals and outcome tags. Cards are
	## CardNode children dealt from the shoe that flip over. A computer gets
	## a real half-moon table (TableArt, drawn once per size): a padded rail,
	## the dealer's chip tray, shoe and discard holder, printed felt and a lit
	## pool; chips slide in and out (cosmetic: money is settled before).
	var hand_labels: Array = []
	var dealer_label := ""
	var outcomes: Array = []
	var bet_amount := 0.0
	var geo := {}              # a computer: the table's geometry for this size
	var limit := 0.0           # the plaque's table limit
	var _cards: Array = []     # CardNode
	var _chips: Array = []     # ChipSprite in flight
	var _stack_off := false    # the bet stack is moving (a sprite carries it)
	var _splitting := false    # a computer: the split stakes are sliding to the side spots
	var _busy_until := 0       # msec: chips on the move until then (is_busy)
	var _shoe: CardNode
	var _art: TableArt
	var banner: RoulettePage.CallBanner   # "Place your bets", "No more bets" across the felt
	var bet_n := 0             # chips in the bet's stack
	var hand_n := 1            # chips in each split hand's stack
	var in_flight := 0         # chips still sliding to the spot (the stack shows them as they land)
	var drop_all := false      # a typed bet: the whole stack lands at once
	var deal_lead := 0.0       # the next deal's first card waits this long (the call is said first)

	func _init() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner = RoulettePage.CallBanner.new()
		banner.z_index = 70   # over the cards dealt under it
		add_child(banner)
		if Kit.desktop:
			_art = TableArt.new()
			_art.table = self
			_art.show_behind_parent = true   # under the bet stacks and tags this draws
			_art.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED   # the felt's fibre tiles
			_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(_art)
		else:
			# The shoe: a small card box inside the felt, top right (never clipped).
			_shoe = CardNode.new()
			_shoe.size = SHOE
			add_child(_shoe)
		resized.connect(_on_resized)

	const SHOE := Vector2(36, 49)

	func _on_resized() -> void:
		if Kit.desktop:
			geo = desk_geo(size)
			BlackjackPage.CARD = geo["card"]
			_art.size = size
			_art.queue_redraw()
			# Across the felt between the dealer's cards and yours.
			var a_top := float(geo["dealer_y"]) + float(geo["card"].y) + 34.0
			var p_top := (geo["spots"][0] as Vector2).y - float(geo["bet_r"]) - 40.0 - float(geo["card"].y)
			var bw := float(geo["tw"]) * 0.78
			banner.lay_across(size, (a_top + p_top) * 0.5, float(geo["cx"]) - bw * 0.5, bw)
		else:
			_shoe.position = shoe_pos()
			BlackjackPage.fit_cards(size.y)
			# Between the dealer's cards and the bet circle.
			var d_bot := 34.0 + BlackjackPage.CARD.y
			var c_top := bet_center(0, 1).y - 27.0
			banner.lay_across(Vector2(size.x - 8.0, size.y), (d_bot + c_top) * 0.5, 8.0)

	func landed() -> void:
		## A chip has reached the spot: the stack takes it.
		in_flight = maxi(0, in_flight - 1)
		if in_flight == 0:
			drop_all = false
		queue_redraw()

	func stop_rebet() -> bool:
		## A chip tapped while the last bet is on its way back: it is back now.
		if _stack_off:
			_stack_off = false
			queue_redraw()
			return true
		return false

	func stack_base(c: Vector2, n: int) -> Vector2:
		## Where a bet's bottom chip sits in its circle: a taller stack starts
		## lower, so it stays in its spot and clear of the hand's total.
		return c - Vector2(0, 4) + Vector2(0, roundf(RoulettePage.stack_rise(bet_r(), n) * 0.6))

	func stack_n() -> int:
		## The chips the bet's stack shows now (those still sliding come as they land).
		return 0 if drop_all else maxi(0, bet_n - in_flight)

	func set_limit(v: float) -> void:
		if _art != null and v != limit:
			limit = v
			_art.queue_redraw()

	static func desk_geo(s: Vector2) -> Dictionary:
		## A computer: where everything sits on a half-moon table of size s.
		## The dealer's straight edge at the top, the padded rail round the
		## curve, the player's betting spots along it.
		var tx0 := 10.0
		var tx1 := maxf(tx0 + 200.0, s.x - 10.0)
		var tw := tx1 - tx0
		var ch := clampf(minf(s.y * 0.19, tw * 0.16), 103.0, 168.0)   # card height
		var card := Vector2(roundf(ch * 0.737), roundf(ch))
		var L := clampf(tw * 0.026, 20.0, 34.0)   # padded armrest
		var wd := roundf(L * 0.42)                 # walnut inner rail
		var band := clampf(ch * 0.15, 14.0, 24.0)  # the dealer's walnut edge
		var bet_r := clampf(ch * 0.27, 27.0, 44.0)
		# Deep enough for both rows of cards and the print between.
		var need := band + ch * 0.5 + 24.0 + ch + 40.0 + 120.0 + ch + 40.0 + bet_r * 2.0 + 34.0 + L + wd
		var D := minf(s.y - 14.0, maxf(tw * 0.64, need))
		var ty0 := maxf(6.0, (s.y - D) * 0.42)
		var c_off := D * 0.16                      # straight sides before the curve
		var cx := (tx0 + tx1) * 0.5
		var cy := ty0 + c_off
		var rx := tw * 0.5
		var ry := D - c_off
		var inset := L + wd
		var ftop := ty0 + band
		var fb := ty0 + D - inset                  # the felt's lowest point
		# The chip tray in the middle of the dealer's edge, the shoe to its
		# right (the dealer's left), the discard holder to its left.
		var tray_w := minf(tw * 0.34, 9.0 * ch * 0.28)
		# The tray sits flush in the dealer's edge: from inside the walnut
		# band down onto the felt (its foot where it always was).
		var tray_y := ty0 + band * 0.3
		var tray := Rect2(Vector2(cx - tray_w * 0.5, tray_y), Vector2(tray_w, ftop + 4.0 + roundf(ch * 0.46) - tray_y))
		var shoe := Rect2(Vector2(tx1 - inset - card.x * 1.05 - tw * 0.05, ftop + 10.0), Vector2(card.x * 1.05, ch * 0.78))
		var disc := Rect2(Vector2(tx0 + inset + tw * 0.05, ftop + 12.0), Vector2(card.x * 0.95, ch * 0.62))
		var plaque := Rect2(Vector2(tray.position.x - 92.0 - 18.0, ftop + 10.0), Vector2(92.0, 34.0))
		var dealer_y := tray.end.y + 22.0
		# Betting spots on an ellipse inside the curve: the middle one is
		# yours; the two beside it take a split.
		var main := Vector2(cx, fb - bet_r - maxf(26.0, L * 0.9))
		var srx := rx - (fb - main.y) - inset
		var sry := main.y - cy
		var spots: Array = [main]
		for sgn in [-1.0, 1.0]:
			var dx := tw * 0.2
			var t := clampf(dx / maxf(1.0, srx), 0.0, 0.95)
			var ey := cy + sry * sqrt(1.0 - t * t)   # on the curve, but only a little higher
			spots.append(Vector2(cx + sgn * dx, maxf(ey, main.y - bet_r * 0.7)))
		var p_top := main.y - bet_r - 40.0 - ch   # your cards' top edge
		var a_top := dealer_y + ch + 40.0          # under the dealer's total
		var room := p_top - 10.0 - a_top
		var arc_fs := int(clampf(ch * 0.15, 15.0, 24.0))
		var arc_r := tw * 0.72
		var arc_y := a_top + room * 0.5 - float(arc_fs) * 1.2
		return {"tx0": tx0, "tx1": tx1, "tw": tw, "ty0": ty0, "D": D, "cx": cx, "cy": cy, "rx": rx, "ry": ry,
			"L": L, "wd": wd, "band": band, "ftop": ftop, "fb": fb, "card": card, "bet_r": bet_r,
			"tray": tray, "shoe": shoe, "disc": disc, "plaque": plaque, "dealer_y": dealer_y, "spots": spots,
			"arcs": room >= float(arc_fs) * 4.2, "arc_fs": arc_fs, "arc_r": arc_r, "arc_c": Vector2(cx, arc_y - arc_r)}

	func shoe_pos() -> Vector2:
		if Kit.desktop and not geo.is_empty():
			var sh: Rect2 = geo["shoe"]
			return Vector2(sh.position.x + (sh.size.x - BlackjackPage.CARD.x) * 0.5, sh.end.y - BlackjackPage.CARD.y * 0.55)
		return Vector2(size.x - SHOE.x - 26.0, 22.0)   # clear of the rail and its rounded corner

	func bet_center(i: int, n: int) -> Vector2:
		## Where hand i of n has its chips.
		if Kit.desktop and not geo.is_empty():
			var sp: Array = geo["spots"]
			return sp[0] if n <= 1 else sp[1 + mini(i, 1)]
		var mid := size.y * (0.5 if BlackjackPage.CARD == BlackjackPage.BIG_CARD else 0.47)
		return Vector2(size.x * 0.5, mid + 30.0)

	func tray_point() -> Vector2:
		if Kit.desktop and not geo.is_empty():
			return (geo["tray"] as Rect2).get_center()
		return Vector2(size.x * 0.5, -30.0)

	func player_point() -> Vector2:
		return Vector2(size.x * 0.5, size.y + 40.0)

	func clear_cards() -> void:
		var to := Vector2.INF
		if Kit.desktop and not geo.is_empty():
			to = (geo["disc"] as Rect2).position
		for c in _cards:
			var cn: CardNode = c
			var t := cn.create_tween().set_parallel(true)
			if to != Vector2.INF:
				# Swept to the discard holder, fading on the way.
				t.tween_property(cn, "position", to, Motion.d(0.28)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_property(cn, "modulate:a", 0.0, Motion.d(0.22))
			t.chain().tween_callback(cn.queue_free)
		_cards = []
		clear_chips()

	func place_cards(want: Array) -> float:
		var delay := deal_lead
		deal_lead = 0.0
		var step := Motion.d(0.2)
		var keep: Array = []
		var flips: Array = []
		var fresh: Array = []
		for wv in want:
			var card: Dictionary = wv[0]
			var pos: Vector2 = wv[1]
			var up: bool = wv[2]
			var node: CardNode = null
			for c in _cards:
				if is_same((c as CardNode).card, card):
					node = c
					break
			if node == null:
				fresh.append([card, pos, up])
				continue
			keep.append(node)
			if node.size != BlackjackPage.CARD:   # the table changed size
				node.size = BlackjackPage.CARD
				node.pivot_offset = BlackjackPage.CARD * 0.5
			if node.position.distance_to(pos) > 0.5:
				var t := node.create_tween()
				t.tween_property(node, "position", pos, Motion.d(0.25)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
			if node.up != up:
				flips.append([node, up])
		# Flip the hole card first, then deal the new cards one by one.
		for f in flips:
			_flip(f[0], f[1], delay)
			delay += step
		var z := keep.size()
		for fr in fresh:
			var node := CardNode.new()
			node.card = fr[0]
			node.up = fr[2]
			node.size = BlackjackPage.CARD
			node.z_index = z
			z += 1
			add_child(node)
			keep.append(node)
			CasinoDecor.deal_to(node, shoe_pos(), fr[1], delay)
			delay += step
		_cards = keep
		queue_redraw()
		return delay + Motion.d(0.32)

	func _flip(node: CardNode, up: bool, delay: float) -> void:
		var turn := func():
			if is_instance_valid(node):
				CasinoDecor.flip_card(node, func():
					node.up = up
					node.queue_redraw())
		if delay > 0.0 and not Motion.reduced():
			get_tree().create_timer(delay).timeout.connect(turn)
		else:
			turn.call()

	# ---- chips that move (cosmetic: the money is already settled) ----------------

	func chips_moving() -> bool:
		return Time.get_ticks_msec() < _busy_until

	func _hold_busy(secs: float) -> void:
		_busy_until = maxi(_busy_until, Time.get_ticks_msec() + int(secs * 1000.0))

	func split_chips(b0: float, b1: float) -> void:
		## A computer: the stake slides from your spot to the left one and the
		## new stake comes in from you to the right one.
		if not Kit.desktop or geo.is_empty():
			return
		var a := _sprite(b0, bet_center(0, 1) - Vector2(0, 4), 3)
		CasinoDecor.chip_slide(a, bet_center(0, 2) - Vector2(0, 4) - a.size * 0.5, 0.0, "chip_stack")
		var b := _sprite(b1, player_point(), 3)
		CasinoDecor.chip_slide(b, bet_center(1, 2) - Vector2(0, 4) - b.size * 0.5, 0.08, "")
		_splitting = true
		queue_redraw()
		var t := Motion.d(0.45)
		_hold_busy(t)
		var done := func():
			if not is_instance_valid(self):
				return
			for cs in [a, b]:
				if is_instance_valid(cs):
					_chips.erase(cs)
					(cs as Node).queue_free()
			_splitting = false
			queue_redraw()
		if t <= 0.0:
			done.call()
		else:
			get_tree().create_timer(t).timeout.connect(done)

	func clear_chips() -> void:
		for c in _chips:
			if is_instance_valid(c):
				(c as Node).queue_free()
		_chips = []
		_stack_off = false
		_splitting = false

	func _sprite(amount: float, at: Vector2, n := 1) -> ChipSprite:
		var cs := ChipSprite.new()
		cs.r = bet_r()
		cs.tier = CasinoGame.chip_tier(amount)
		cs.text = CasinoGame.chip_text(amount)
		cs.n = n
		cs.z_index = 60
		add_child(cs)
		cs.size = Vector2(cs.r * 2.4, cs.r * 2.4)   # (before _ready, so the slide lands centred)
		cs.position = at - cs.size * 0.5
		_chips.append(cs)
		return cs

	func bet_r() -> float:
		return (float(geo["bet_r"]) * 0.62) if (Kit.desktop and not geo.is_empty()) else 18.0

	func _gone(cs: ChipSprite, after: float) -> void:
		var t := cs.create_tween()
		t.tween_interval(after)
		t.tween_property(cs, "modulate:a", 0.0, Motion.d(0.15))
		t.tween_callback(func():
			_chips.erase(cs)
			cs.queue_free())

	func chip_in(amount: float, i := 0, n := 1) -> void:
		## A chip slides from you to the betting spot.
		var cs := _sprite(amount, player_point())
		var to := bet_center(i, n) - Vector2(0, 4) - cs.size * 0.5
		CasinoDecor.chip_slide(cs, to, 0.0, "chip")
		_gone(cs, Motion.d(0.32))
		_hold_busy(Motion.d(0.5))

	func settle_chips(outs: Array, bets: Array, rebet: float) -> void:
		## The felt's answer: a win is paid from the tray beside the stake and
		## both slide to you; a loss is swept to the tray; then your next bet
		## slides back into the spot.
		clear_chips()
		var n := outs.size()
		var moved := false
		for i in n:
			var o := String(outs[i])
			var b := float(bets[i]) if i < bets.size() else 0.0
			if b <= 0.0 or o == "push":
				continue
			moved = true
			var c := bet_center(i, n)
			var stake := _sprite(b, c - Vector2(0, 4), 3)
			if o == "win" or o == "blackjack":
				var k := 4 if o == "blackjack" else 3
				var pays: Array = []
				for j in k:
					var p := _sprite(b, tray_point())
					var to := c + Vector2(bet_r() * 2.3, 6.0 - float(j) * bet_r() * 0.22) - p.size * 0.5
					CasinoDecor.chip_slide(p, to, float(j) * 0.04 + 0.05, "chip_pay" if j == 0 else "")
					pays.append(p)
				pays.append(stake)
				var w := Motion.d(0.9)
				for p in pays:
					_slide_away(p, player_point(), w)
			else:
				_slide_away(stake, tray_point(), Motion.d(0.25), "chip_stack")
		_stack_off = moved
		_splitting = false
		if moved:
			_hold_busy(Motion.d(1.3))
		queue_redraw()
		if moved and rebet > 0.0:
			get_tree().create_timer(Motion.d(1.45)).timeout.connect(func():
				if is_instance_valid(self) and _stack_off:
					_stack_off = false
					chip_in(rebet)
					queue_redraw())

	func _slide_away(cs: ChipSprite, to: Vector2, delay: float, sound := "") -> void:
		if Motion.reduced():   # reduced-checked
			_chips.erase(cs)
			cs.queue_free()
			if sound != "":
				Kit.sound(sound)
			return
		var t := cs.create_tween()
		t.tween_interval(delay)
		if sound != "":
			t.tween_callback(func(): Kit.sound(sound))
		t.tween_property(cs, "position", to - cs.size * 0.5, Motion.d(0.35)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN_OUT)
		t.tween_callback(func():
			_chips.erase(cs)
			cs.queue_free())

	# ---- drawing --------------------------------------------------------------------

	func _draw() -> void:
		if Kit.desktop:
			_draw_desk()
			return
		var r := Rect2(Vector2.ZERO, size)
		var felt := CasinoGame.draw_table(self, r, 20.0, 7.0)
		var f: Font = UI.SEMI
		var mid := size.y * (0.5 if BlackjackPage.CARD == BlackjackPage.BIG_CARD else 0.47)
		# The printed layout: two arcs of gold and cream lettering, like real felt.
		var arc_r := size.x * 0.62
		var arc_c := Vector2(size.x * 0.5, mid - 40.0 - arc_r)   # lowest letters sit well above the bet circle
		# Only on a tall table: a short (landscape) one has no room between the
		# dealer's cards and the bet circle; the rules are in the i sheet anyway.
		if mid - 40.0 - 30.0 > 34.0 + BlackjackPage.CARD.y + 30.0:
			draw_arc(arc_c, arc_r - 14.0, PI * 0.5 - 0.62, PI * 0.5 + 0.62, 64, Color(UI.GOLD, 0.35), 1.2, true)
			CasinoGame.draw_arc_text(self, arc_c, arc_r, PI * 0.5, BlackjackPage.pays_text().to_upper(), 13, UI.GOLD)
			CasinoGame.draw_arc_text(self, arc_c, arc_r + 18.0, PI * 0.5, BlackjackPage.stands_text().to_upper(), 13, Color(UI.TEXT, 0.55))
			draw_arc(arc_c, arc_r + 30.0, PI * 0.5 - 0.5, PI * 0.5 + 0.5, 64, Color(UI.GOLD, 0.2), 1.0, true)
		# Dealer plaque, top left.
		var plaque := "DEALER"
		if dealer_label != "" and total_in_plaque():
			plaque += "  " + dealer_label
		var pl := Rect2(Vector2(felt.position.x + 8.0, felt.position.y + 8.0), Vector2(maxf(72.0, f.get_string_size(plaque, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 20.0), 22))
		draw_colored_polygon(UI.rounded_rect_poly(pl, 11.0), Color(UI.INK, 0.35))
		draw_string(f, Vector2(pl.position.x, pl.position.y + 16.0), plaque, HORIZONTAL_ALIGNMENT_CENTER, pl.size.x, 13, UI.SUB if plaque == "DEALER" else UI.TEXT)
		# The shoe, top right: a dark box with a slanted mouth the cards come out of.
		var sp := shoe_pos()
		var box := Rect2(sp + Vector2(-6, -6), SHOE + Vector2(12, 14))
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(box.position + Vector2(2, 4), box.size), 6.0), Color(UI.INK, 0.5))
		draw_colored_polygon(UI.rounded_rect_poly(box, 6.0), UI.SIDE)
		draw_colored_polygon(UI.rounded_rect_poly(box.grow(-2.0), 5.0), UI.SIDE.lerp(UI.RAISED, 0.5))
		draw_line(box.position + Vector2(3, 2.5), Vector2(box.end.x - 3, box.position.y + 2.5), Color(UI.TEXT, 0.25), 1.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(box.position.x, box.end.y - 10), Vector2(box.end.x, box.end.y - 14),
			Vector2(box.end.x, box.end.y), Vector2(box.position.x, box.end.y)]), UI.SIDE.darkened(0.2))
		if dealer_label != "" and not total_in_plaque():
			_tag(Vector2(size.x * 0.5, 34.0 + BlackjackPage.CARD.y + 18.0), dealer_label, UI.TEXT, UI.SIDE)
		# The betting circle: a printed ring with BET, and the stack of chips in it.
		var bc := Vector2(size.x * 0.5, mid + 30.0)
		draw_circle(bc, 27.0, Color(UI.INK, 0.18))
		draw_arc(bc, 27.0, 0.0, TAU, 48, Color(UI.GOLD, 0.55), 1.5, true)
		draw_arc(bc, 23.0, 0.0, TAU, 48, Color(UI.GOLD, 0.25), 1.0, true)
		if bet_amount > 0.0 and not _stack_off:
			RoulettePage.draw_bet_stack(self, stack_base(bc, bet_n), bet_r(), bet_amount, stack_n())
			if _cards.is_empty():
				# Before the deal the amount reads in words under the circle.
				draw_string(f, Vector2(bc.x - 60, bc.y + 46), "Bet " + Game.money_short(bet_amount), HORIZONTAL_ALIGNMENT_CENTER, 120, 15, UI.GOLD)
		elif bet_amount <= 0.0:
			draw_string(f, Vector2(bc.x - 30, bc.y + 5), "BET", HORIZONTAL_ALIGNMENT_CENTER, 60, 13, Color(UI.GOLD, 0.6))
		if _cards.is_empty():
			# An empty table still looks ready: two card places each for the
			# dealer and for you, with your place named.
			var cs := BlackjackPage.CARD
			var st := BlackjackPage.card_step(2, size.x - 2.0 * (SHOE.x + 34.0))   # as the cards will sit
			var dx := size.x * 0.5 - (cs.x + st) * 0.5
			var py := size.y - cs.y - 52.0
			for k in 2:
				_slot(Rect2(Vector2(dx + st * float(k), 34.0), cs))
				_slot(Rect2(Vector2(dx + st * float(k), py - float(k) * 2.0), cs))
			_tag(Vector2(size.x * 0.5, py + cs.y + 22.0), "You", UI.SUB, UI.SIDE)
		_draw_tags(14)

	func _draw_desk() -> void:
		## A computer: what changes during a hand (the static table is TableArt).
		if geo.is_empty():
			return
		var cs: Vector2 = geo["card"]
		var n := maxi(1, hand_labels.size())
		var fs := 16
		# The stake in each spot (a split puts the two hands' stakes beside).
		if hand_labels.size() > 1:
			# A split: the two side spots come up on the felt.
			var br := float(geo["bet_r"])
			for i in 2:
				var c := bet_center(i, 2)
				draw_circle(c, br, Color(UI.INK, 0.12))
				draw_arc(c, br, 0.0, TAU, 64, Color(UI.BRASS_HI, 0.7), 2.0, true)
				draw_arc(c, br - 5.0, 0.0, TAU, 64, Color(UI.BRASS_HI, 0.28), 1.0, true)
		if not _stack_off and not _splitting:
			if hand_labels.size() > 1 and outcomes.is_empty():
				for i in hand_labels.size():
					var b := float(hand_labels[i]["bet"])
					var hn := hand_n * (2 if bool(hand_labels[i]["doubled"]) else 1)
					RoulettePage.draw_bet_stack(self, stack_base(bet_center(i, n), hn), bet_r(), b, hn)
			elif bet_amount > 0.0:
				RoulettePage.draw_bet_stack(self, stack_base(bet_center(0, 1), bet_n), bet_r(), bet_amount, stack_n())
		if bet_amount <= 0.0 and _cards.is_empty():
			var bc := bet_center(0, 1)
			draw_string(UI.DISPLAY, Vector2(bc.x - 40, bc.y + 8), "BET", HORIZONTAL_ALIGNMENT_CENTER, 80, 22, Color(UI.FELT_INK, 0.8))
		if _cards.is_empty():
			# Where the cards will land, printed faintly on the felt.
			var x1 := float(geo["cx"]) - cs.x * 0.5
			_slot(Rect2(Vector2(x1, geo["dealer_y"]), cs))
			var mc := bet_center(0, 1)
			_slot(Rect2(Vector2(x1, mc.y - float(geo["bet_r"]) - 40.0 - cs.y), cs))
		if dealer_label != "":
			_tag(Vector2(geo["cx"], float(geo["dealer_y"]) + cs.y + 22.0), dealer_label, UI.TEXT, Color(UI.INK, 0.6), fs)
		_draw_tags(fs)

	func total_in_plaque() -> bool:
		## A low phone table: your cards would lie over the dealer's total, so
		## it goes up beside "DEALER" (r8).
		return 34.0 + BlackjackPage.CARD.y + 31.0 > size.y - BlackjackPage.CARD.y - 56.0

	func fit_tag(txt: String, fs: int) -> String:
		## A split's two tags side by side: the short words when the long ones meet.
		if hand_labels.size() < 2:
			return txt
		var room := absf((hand_labels[1]["pos"] as Vector2).x - (hand_labels[0]["pos"] as Vector2).x) - 24.0
		if UI.SEMI.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= room:
			return txt
		return txt.replace("Bust · You lose", "Bust").replace("You win", "Win").replace("You lose", "Lose")

	func _draw_tags(fs: int) -> void:
		## Player totals and outcomes.
		for i in range(hand_labels.size()):
			var hl: Dictionary = hand_labels[i]
			var p: Vector2 = hl["pos"]
			var txt := String(hl["text"])
			var fg := UI.TEXT
			var bg := UI.SIDE if not Kit.desktop else Color(UI.INK, 0.6)
			var two := hand_labels.size() > 1   # split: half the width each, so the result word alone
			if i < outcomes.size():
				match String(outcomes[i]):
					"blackjack":
						txt = "Blackjack · You win"
						fg = UI.INK
						bg = UI.GOLD
					"win":
						txt += " · You win"
						fg = UI.INK
						bg = UI.GOLD
					"push":
						txt += " · Push"
						fg = UI.TEXT
						bg = UI.RAISED
					"lose":
						txt += " · You lose"
					"bust":
						txt = String(hl["text"]) + " · You lose"
						fg = UI.DOWN
			if two and i < outcomes.size():
				txt = {"blackjack": "You win", "win": "You win", "push": "Push", "lose": "You lose", "bust": "Bust · You lose"}.get(String(outcomes[i]), txt)
			if bool(hl["doubled"]):
				txt += " · x2"
			_tag(p, fit_tag(txt, fs), fg, bg, fs)
			if bool(hl["active"]):
				draw_line(p + Vector2(-34, 18), p + Vector2(34, 18), UI.GOLD, 3.0, true)

	func _slot(r: Rect2) -> void:
		## An empty card place printed on the felt.
		if Kit.desktop:
			# A computer: a printed place, one fine line in the felt's ink.
			draw_colored_polygon(UI.rounded_rect_poly(r, 8.0), Color(UI.INK, 0.12))
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r.grow(-0.5), 8.0)), Color(UI.FELT_INK, 0.45), 1.5, true)
			return
		draw_colored_polygon(UI.rounded_rect_poly(r, 6.0), Color(UI.INK, 0.16))
		draw_polyline(UI.rounded_rect_poly(r, 6.0), Color(UI.TEXT, 0.16), 1.2, true)

	func _tag(center: Vector2, text: String, fg: Color, bg: Color, fs := 14) -> void:
		var f: Font = UI.SEMI
		var th := 26.0 if fs <= 14 else 30.0
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 20.0 + (th - 26.0)
		var r := Rect2(center - Vector2(w * 0.5, th * 0.5), Vector2(w, th))
		draw_colored_polygon(UI.rounded_rect_poly(r, th * 0.5), bg)
		if Kit.desktop and bg.a < 1.0:
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r, th * 0.5)), Color(UI.BRASS, 0.45), 1.0, true)
		draw_string(f, Vector2(r.position.x, center.y + float(fs) * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, fg)


class TableArt extends Control:
	## A computer: the half-moon table, drawn once per size (and when the
	## limit on its plaque changes). The room's dark, a warm pool of light,
	## the walnut and leather rail, the felt and its print, the dealer's
	## tray, shoe and discard holder.
	var table: TableView

	func _draw() -> void:
		var g := table.geo
		if g.is_empty():
			return
		var full := Rect2(Vector2.ZERO, size)
		var tx0: float = g["tx0"]
		var tx1: float = g["tx1"]
		var ty0: float = g["ty0"]
		var L: float = g["L"]
		var wd: float = g["wd"]
		var band: float = g["band"]
		# The room: a dark carpet falling away into the vignette.
		CasinoDecor.carpet(self, full)
		draw_rect(full, Color(UI.VIGNETTE, 0.55))
		CasinoDecor.vignette(self, full, 0.9)
		CasinoDecor.light_pool(self, Vector2(g["cx"], ty0 + float(g["D"]) * 0.45), float(g["tw"]) * 0.62, 0.12)
		# The table's shadow on the floor.
		var outer := _shape(g, 0.0, ty0)
		for k in 3:
			var o := Vector2(0, 5.0 + float(k) * 5.0)
			var sh := PackedVector2Array()
			for p in outer:
				sh.append(p + o)
			draw_colored_polygon(sh, Color(UI.INK, 0.3 - float(k) * 0.08))
		# The padded leather armrest round the curve (the player's edge):
		# black leather with a soft round crown, a sheen where the light
		# lands, tufting buttons and a stitch line either side.
		var n := int(L)
		for i in n:
			var gi := float(i)
			var prof := sin(PI * pow((gi + 0.5) / float(n), 0.8))
			var col := UI.LEATHER.darkened(0.55).lerp(UI.LEATHER.lightened(0.16), prof)
			draw_polyline(_rim(g, gi + 0.5, ty0), col, 1.6, true)
		draw_polyline(_rim(g, L * 0.3, ty0), Color(UI.TEXT, 0.09), maxf(1.0, L * 0.14), true)   # sheen on the crown
		draw_polyline(_rim(g, L * 0.3, ty0), Color(UI.TEXT, 0.14), 1.0, true)
		_dashes(_rim(g, 4.0, ty0), 5.0, 4.0, Color(UI.STITCH.lightened(0.15), 0.9), 1.0)
		_dashes(_rim(g, L - 4.0, ty0), 5.0, 4.0, Color(UI.STITCH.lightened(0.15), 0.9), 1.0)
		var mid := _rim(g, L * 0.5, ty0)
		var run := 0.0
		var every := L * 2.6
		for i in range(1, mid.size()):
			run += mid[i - 1].distance_to(mid[i])
			if run >= every:
				run = 0.0
				var bp := mid[i]
				draw_circle(bp + Vector2(0, 1), 2.4, Color(UI.VIGNETTE, 0.8), true, -1.0, true)
				draw_circle(bp, 1.8, UI.LEATHER.lightened(0.1), true, -1.0, true)
				draw_circle(bp - Vector2(0.6, 0.6), 0.8, Color(UI.TEXT, 0.25), true, -1.0, true)
		draw_polyline(_rim(g, 0.5, ty0), Color(UI.INK, 0.8), 1.2, true)
		# The walnut rail inside it.
		var m := int(wd)
		for i in m:
			var gi := float(i)
			var t := 0.5 + 0.5 * sin(gi * 1.3)
			var prof := sin(PI * (gi + 0.5) / float(m))
			var col := UI.WALNUT_DARK.lerp(UI.WALNUT, minf(1.0, prof * 1.2)).lerp(UI.WALNUT_GRAIN, t * 0.5 * prof)
			draw_polyline(_rim(g, L + gi + 0.5, ty0), col, 1.6, true)
		draw_polyline(_rim(g, L + 1.0, ty0), Color(UI.BRASS_GLINT, 0.18), 1.0, true)
		# The felt: dark at the edge, a lamp in the middle, fine fibre.
		var fp := _shape(g, L + wd, g["ftop"])
		_felt(fp)
		# Brass inlay where the felt meets the wood.
		draw_polyline(_rim(g, L + wd - 0.5, g["ftop"]), Color(UI.BRASS_LO, 0.95), 1.6, true)
		draw_polyline(_rim(g, L + wd + 1.0, g["ftop"]), Color(UI.INK, 0.35), 2.0, true)
		# The dealer's edge: a straight walnut band along the top.
		var br := Rect2(Vector2(tx0, ty0), Vector2(tx1 - tx0, band))
		for i in int(band):
			var gi := float(i)
			var prof := sin(PI * (gi + 0.5) / band)
			var col := UI.WALNUT_DARK.lerp(UI.WALNUT, prof).lerp(UI.WALNUT_GRAIN, (0.5 + 0.5 * sin(gi * 1.7)) * 0.45 * prof)
			draw_line(Vector2(tx0 + 2.0, ty0 + gi + 0.5), Vector2(tx1 - 2.0, ty0 + gi + 0.5), col, 1.2)
		draw_line(Vector2(tx0 + 4.0, ty0 + 1.0), Vector2(tx1 - 4.0, ty0 + 1.0), Color(UI.BRASS_GLINT, 0.3), 1.0)
		draw_line(Vector2(tx0 + L + wd, br.end.y), Vector2(tx1 - L - wd, br.end.y), Color(UI.BRASS, 0.9), 1.6)
		draw_line(Vector2(tx0 + L + wd, br.end.y + 2.0), Vector2(tx1 - L - wd, br.end.y + 2.0), Color(UI.INK, 0.35), 2.0)
		_print(g)
		_tray(g["tray"])
		_shoe(g["shoe"])
		_discard(g["disc"])
		_plaque(g["plaque"])

	func _shape(g: Dictionary, inset: float, top: float) -> PackedVector2Array:
		## The table's outline `inset` px in: the straight dealer side at
		## `top`, straight sides down, then half an ellipse round the front.
		var pts := PackedVector2Array()
		pts.append(Vector2(float(g["tx0"]) + inset, top))
		pts.append(Vector2(float(g["tx1"]) - inset, top))
		var arc := _rim(g, inset, top)
		for i in range(1, arc.size() - 1):
			pts.append(arc[i])
		return pts

	func _rim(g: Dictionary, inset: float, top: float) -> PackedVector2Array:
		## The curved edge `inset` px in, as an open line: down the right
		## side, round the front, up the left side.
		var pts := PackedVector2Array()
		var cx: float = g["cx"]
		var cy: float = g["cy"]
		var rx := float(g["rx"]) - inset
		var ry := float(g["ry"]) - inset
		pts.append(Vector2(cx + rx, top))
		var seg := 96
		for i in seg + 1:
			var a := PI * float(i) / float(seg)
			pts.append(Vector2(cx + rx * cos(a), cy + ry * sin(a)))
		pts.append(Vector2(cx - rx, top))
		return pts

	func _felt(poly: PackedVector2Array) -> void:
		var bb := Rect2(poly[0], Vector2.ZERO)
		for p in poly:
			bb = bb.expand(p)
		var uv := PackedVector2Array()
		var fuv := PackedVector2Array()
		for p in poly:
			uv.append((p - bb.position) / bb.size)
			fuv.append(p / float(CasinoDecor.FIBRE_TILE))
		draw_colored_polygon(poly, UI.FELT_EDGE)
		draw_colored_polygon(poly, UI.FELT_MID, uv, CasinoDecor.radial_texture(0.6))
		draw_colored_polygon(poly, Color(UI.FELT_LAMP, 0.6), uv, CasinoDecor.radial_texture(1.6))
		draw_colored_polygon(poly, Color(1, 1, 1, 0.07), fuv, CasinoDecor.felt_texture())

	func _print(g: Dictionary) -> void:
		## The felt's print: the rules on two arcs and a double band, the
		## betting spots, and a small sun under the dealer.
		var ink: Color = UI.FELT_INK
		var gold := Color(UI.BRASS_HI, 0.8)
		var bet_r: float = g["bet_r"]
		var sp: Array = g["spots"]
		# Your spot only: the two beside it come up when you split (TableView).
		var c: Vector2 = sp[0]
		draw_circle(c, bet_r, Color(UI.INK, 0.14))
		draw_arc(c, bet_r, 0.0, TAU, 64, Color(gold, 0.85), 2.0, true)
		draw_arc(c, bet_r - 5.0, 0.0, TAU, 64, Color(gold, 0.35), 1.0, true)
		if bool(g["arcs"]):
			var ac: Vector2 = g["arc_c"]
			var ar: float = g["arc_r"]
			var fs: int = g["arc_fs"]
			# Set at the font's own spacing plus a little tracking, the
			# letters stepped by their real widths (not stretched to fill).
			var pt := BlackjackPage.pays_text().to_upper()
			var half := (_arc_text(ac, ar, pt, fs, gold) * 0.5 + float(fs) * 0.8) / ar
			var a0 := PI * 0.5 - half
			var a1 := PI * 0.5 + half
			draw_arc(ac, ar - float(fs) * 1.0, a0 - 0.04, a1 + 0.04, 96, Color(gold, 0.45), 1.2, true)
			_arc_text(ac, ar + float(fs) * 1.35, BlackjackPage.stands_text().to_upper(), int(fs * 0.8), ink)
			# Where real felt prints insurance (Sol has none): a plain double band.
			var bb := ar + float(fs) * 2.35
			draw_arc(ac, bb, a0 - 0.06, a1 + 0.06, 96, Color(gold, 0.5), 1.4, true)
			draw_arc(ac, bb + 5.0, a0 - 0.065, a1 + 0.065, 96, Color(gold, 0.3), 1.0, true)

	func _arc_text(c: Vector2, radius: float, text: String, fs: int, col: Color) -> float:
		## Felt print along the bottom of a circle (a smile), centred under c,
		## reading left to right. Each letter sits at the font's own advance
		## (kerning kept) plus 12% tracking. Returns the line's length.
		var f: Font = UI.DISPLAY
		var track := float(fs) * 0.12
		var n := text.length()
		var xs: Array = []   # each letter's left edge along the line
		var ws: Array = []
		for i in n:
			var x0 := f.get_string_size(text.substr(0, i), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + track * float(i)
			xs.append(x0)
			ws.append(f.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var total: float = (xs[n - 1] + ws[n - 1]) if n > 0 else 0.0
		for i in n:
			var mid: float = xs[i] + ws[i] * 0.5 - total * 0.5
			var am := PI * 0.5 - mid / radius   # left to right along the smile
			var p := c + Vector2(cos(am), sin(am)) * radius
			draw_set_transform(p, am - PI / 2.0)
			draw_string(f, Vector2(-float(ws[i]) * 0.5, float(fs) * 0.35), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		draw_set_transform(Vector2.ZERO, 0.0)
		return total

	func _tray(r: Rect2) -> void:
		## The dealer's chip rack: a recessed walnut box in a brass rim, with
		## tubes of chips seen edge-on (stripes and inlaid spots).
		# Flush with the table: no drop shadow, a recess instead.
		draw_colored_polygon(UI.rounded_rect_poly(r, 8.0), UI.WALNUT_DARK)
		CasinoDecor.brass_rect(self, r, 8.0, 2.5)
		var inner := r.grow(-6.0)
		var tubes := 8
		var tw := inner.size.x / float(tubes)
		var cols: Array = UI.CHIP_COL
		for i in tubes:
			var tr := Rect2(Vector2(inner.position.x + tw * float(i) + 1.0, inner.position.y), Vector2(tw - 2.0, inner.size.y))
			draw_colored_polygon(UI.rounded_rect_poly(tr, minf(5.0, tr.size.x * 0.3)), UI.WALNUT_DARK.darkened(0.5))
			var full := 0.62 + 0.35 * absf(sin(float(i) * 2.1 + 0.7))
			var cr := Rect2(Vector2(tr.position.x + 1.5, tr.end.y - tr.size.y * full), Vector2(tr.size.x - 3.0, tr.size.y * full - 1.5))
			var ti := i % 6
			var col: Color = cols[ti]
			var mark: Color = UI.INK if ti == 0 else UI.IVORY
			draw_colored_polygon(UI.rounded_rect_poly(cr, minf(4.0, cr.size.x * 0.3)), col.darkened(0.15))
			var y := cr.position.y + 2.0
			var k := 0
			while y < cr.end.y - 1.0:
				draw_line(Vector2(cr.position.x + 1.0, y), Vector2(cr.end.x - 1.0, y), Color(UI.INK, 0.35), 1.0)
				if k % 2 == 0:
					var sx := cr.position.x + cr.size.x * (0.25 + 0.5 * float((k / 2) % 2))
					draw_line(Vector2(sx - 1.5, y + 1.2), Vector2(sx + 1.5, y + 1.2), Color(mark, 0.75), 1.4)
				y += 3.0
				k += 1
			draw_line(Vector2(cr.position.x + 1.5, cr.position.y + 1.0), Vector2(cr.position.x + 1.5, cr.end.y - 1.0), Color(UI.BRASS_GLINT, 0.18), 1.0)
		draw_line(Vector2(inner.position.x, inner.position.y + 1.0), Vector2(inner.end.x, inner.position.y + 1.0), Color(UI.INK, 0.6), 2.0)

	func _shoe(r: Rect2) -> void:
		## The shoe: a dark box set at an angle towards the players, the
		## deck's edges under its smoked top, a sloped front and the next
		## card's lip showing at the mouth, brass on the corners.
		var c := r.get_center()
		var ang := -0.2
		draw_set_transform(c, ang)
		var rr := Rect2(-r.size * 0.5, r.size)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(rr.position + Vector2(4, 8), rr.size), 8.0), Color(UI.INK, 0.5))   # shadow
		# The body, darker at the back, with lit side edges.
		_vgrad(UI.rounded_rect_poly(rr, 8.0), rr.position.y, rr.end.y, UI.SIDE.lerp(UI.RAISED, 0.25), UI.VIGNETTE)
		draw_line(Vector2(rr.position.x + 2.0, rr.position.y + 8.0), Vector2(rr.position.x + 2.0, rr.end.y - 8.0), Color(UI.TEXT, 0.12), 1.5)
		# The deck inside, seen through the smoked top: card edges stacked.
		var deck := Rect2(rr.position + Vector2(6, 6), Vector2(rr.size.x - 12.0, rr.size.y * 0.52))
		draw_colored_polygon(UI.rounded_rect_poly(deck, 4.0), Color(UI.IVORY, 0.75))
		for k in int(deck.size.y / 2.5):
			var y := deck.position.y + 1.5 + float(k) * 2.5
			draw_line(Vector2(deck.position.x + 1.0, y), Vector2(deck.end.x - 1.0, y), Color(UI.INK, 0.18), 1.0)
		draw_colored_polygon(UI.rounded_rect_poly(deck, 4.0), Color(UI.INK, 0.5))   # smoked glass
		draw_line(Vector2(deck.position.x + 4.0, deck.end.y - 4.0), Vector2(deck.end.x - 6.0, deck.position.y + 5.0), Color(UI.TEXT, 0.08), 6.0, true)   # glare
		# The sloped front: a ramp lit along its top edge.
		var ramp_y := deck.end.y + 4.0
		_vgrad(PackedVector2Array([Vector2(rr.position.x + 3.0, ramp_y), Vector2(rr.end.x - 3.0, ramp_y), Vector2(rr.end.x - 3.0, rr.end.y - 3.0), Vector2(rr.position.x + 3.0, rr.end.y - 3.0)]),
			ramp_y, rr.end.y, UI.SIDE.lerp(UI.RAISED, 0.5), UI.SIDE)
		draw_line(Vector2(rr.position.x + 4.0, ramp_y), Vector2(rr.end.x - 4.0, ramp_y), Color(UI.TEXT, 0.25), 1.0)
		# The next card's lip out of the mouth, and the finger notch.
		var cw := rr.size.x * 0.7
		var lip := Rect2(Vector2(-cw * 0.5, rr.end.y - 7.0), Vector2(cw, 9.0))
		draw_colored_polygon(UI.rounded_rect_poly(lip.grow(1.0), 3.0), Color(UI.INK, 0.4))
		draw_colored_polygon(UI.rounded_rect_poly(lip, 3.0), UI.IVORY)
		draw_colored_polygon(UI.rounded_rect_poly(lip.grow(-1.5), 2.0), UI.FELT_EDGE)
		draw_arc(Vector2(0, rr.end.y - 7.0), rr.size.x * 0.16, 0.0, PI, 16, Color(UI.VIGNETTE, 0.9), 3.0, true)
		# Brass corner caps.
		for k in 4:
			var p: Vector2 = [rr.position, Vector2(rr.end.x, rr.position.y), rr.end, Vector2(rr.position.x, rr.end.y)][k]
			var d := Vector2(1.0 if k in [0, 3] else -1.0, 1.0 if k in [0, 1] else -1.0)
			var cap := PackedVector2Array([p + d * Vector2(1, 1), p + Vector2(d.x * 9.0, d.y), p + Vector2(d.x, d.y * 9.0)])
			draw_colored_polygon(cap, UI.BRASS_HI if k == 0 else UI.BRASS)
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(rr, 8.0)), Color(UI.BRASS_LO, 0.9), 1.2, true)
		draw_set_transform(Vector2.ZERO, 0.0)

	func _vgrad(poly: PackedVector2Array, y0: float, y1: float, top: Color, bot: Color) -> void:
		var cols := PackedColorArray()
		for p in poly:
			cols.append(top.lerp(bot, clampf((p.y - y0) / maxf(1.0, y1 - y0), 0.0, 1.0)))
		draw_polygon(poly, cols)

	func _discard(r: Rect2) -> void:
		## The discard holder: a clear box with a few used cards in it.
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(2, 4), r.size), 6.0), Color(UI.INK, 0.35))
		for k in 3:
			var cr := Rect2(r.position + Vector2(5.0 + float(k), 5.0 + float(k) * 2.0), r.size - Vector2(10.0, 14.0))
			BlackjackPage.draw_card(self, cr, {}, false, false)
		draw_colored_polygon(UI.rounded_rect_poly(r, 6.0), Color(UI.TEXT, 0.06))
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r, 6.0)), Color(UI.TEXT, 0.3), 1.2, true)
		draw_line(r.position + Vector2(5, 3), Vector2(r.end.x - 5.0, r.position.y + 3.0), Color(UI.TEXT, 0.35), 1.0, true)

	func _plaque(r: Rect2) -> void:
		## The table's payout cap (24 h of income) on a small engraved brass plaque.
		if table.limit <= 0.0 or r.position.x < float(table.geo["disc"].end.x) + 8.0:
			return
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(1, 3), r.size), 5.0), Color(UI.INK, 0.45))
		draw_colored_polygon(UI.rounded_rect_poly(r, 5.0), UI.BRASS)
		CasinoDecor.brass_rect(self, r, 5.0, 2.0)
		draw_string(UI.SEMI, Vector2(r.position.x, r.position.y + 14.0), "MAX WIN", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, Color(UI.INK, 0.75))
		draw_string(UI.DISPLAY, Vector2(r.position.x, r.position.y + 29.0), Game.money_short(table.limit), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, UI.INK)

	func _dashes(pts: PackedVector2Array, dash: float, gap: float, col: Color, w: float) -> void:
		var on := true
		var left := dash
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var seg := a.distance_to(b)
			var pos := 0.0
			while pos < seg:
				var st := minf(left, seg - pos)
				if on:
					draw_line(a.lerp(b, pos / seg), a.lerp(b, (pos + st) / seg), col, w, true)
				pos += st
				left -= st
				if left <= 0.0:
					on = not on
					left = dash if on else gap


class ChipSprite extends Control:
	## A chip (or a short stack) on the move.
	var r := 18.0
	var tier := 0
	var text := ""
	var n := 1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		size = Vector2(r * 2.4, r * 2.4)

	func _draw() -> void:
		var c := size * 0.5
		if n > 1:
			CasinoGame.draw_chip_stack(self, c, r, tier, text, n)
		else:
			CasinoGame.draw_chip(self, c, r, tier, text)


class CardNode extends Control:
	## One playing card, drawn in code (crisp at any size): cream stock, a
	## soft shadow, pips or a court panel; the back in teal and brass.
	var card: Dictionary = {}
	var up := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		BlackjackPage.draw_card(self, Rect2(Vector2.ZERO, size), card, up)


# ---- the card art (shared with video poker) ------------------------------------------

static var _suits := {}


static func _suit_poly(suit: String) -> Array:
	## The suit's shape in a unit box (about 1 wide, centred on 0): a list
	## of polygons, and circles as [centre, radius].
	if _suits.has(suit):
		return _suits[suit]
	var parts: Array = []
	match suit:
		"hearts", "spades":
			var heart := PackedVector2Array()
			for i in 48:
				var t := TAU * float(i) / 48.0
				var x := 16.0 * pow(sin(t), 3.0)
				var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
				heart.append(Vector2(x, y + 2.5) / 33.0)
			if suit == "spades":
				var sp := PackedVector2Array()
				for p in heart:
					sp.append(Vector2(p.x, -p.y - 0.08))
				parts.append(sp)
				parts.append(PackedVector2Array([Vector2(0.0, 0.05), Vector2(0.2, 0.55), Vector2(-0.2, 0.55)]))
			else:
				parts.append(heart)
		"diamonds":
			var d := PackedVector2Array()
			for i in 4:
				var corners := [Vector2(0, -0.6), Vector2(0.44, 0), Vector2(0, 0.6), Vector2(-0.44, 0)]
				var a: Vector2 = corners[i]
				var b: Vector2 = corners[(i + 1) % 4]
				for k in 8:   # slightly curved-in sides
					var t := float(k) / 8.0
					var p := a.lerp(b, t)
					d.append(p * (1.0 - 0.09 * sin(PI * t)))
			parts.append(d)
		_:
			parts.append([Vector2(0, -0.25), 0.25])
			parts.append([Vector2(-0.26, 0.08), 0.25])
			parts.append([Vector2(0.26, 0.08), 0.25])
			parts.append(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.18, 0.56), Vector2(-0.18, 0.56)]))
	_suits[suit] = parts
	return parts


static func draw_suit(ci: CanvasItem, suit: String, c: Vector2, s: float, col: Color, flip := false) -> void:
	## A suit pip centred on c, s px wide (flip: upside down).
	var k := -1.0 if flip else 1.0
	for part in _suit_poly(suit):
		if part is PackedVector2Array:
			var pts := PackedVector2Array()
			for p in part:
				pts.append(c + Vector2(p.x, p.y * k) * s)
			ci.draw_colored_polygon(pts, col)
			ci.draw_polyline(CasinoDecor.closed(pts), col, 1.0, true)   # smooth edge
		else:
			var pc: Vector2 = part[0]
			ci.draw_circle(c + Vector2(pc.x, pc.y * k) * s, float(part[1]) * s, col, true, -1.0, true)


static func suit_color(suit: String) -> Color:
	return UI.ROUL_RED if suit == "hearts" or suit == "diamonds" else UI.ROUL_BLACK


# Pip spots for 2 to 10: [column (-1, 0, 1), row 0..1].
const PIPS := {
	2: [[0, 0.0], [0, 1.0]],
	3: [[0, 0.0], [0, 0.5], [0, 1.0]],
	4: [[-1, 0.0], [1, 0.0], [-1, 1.0], [1, 1.0]],
	5: [[-1, 0.0], [1, 0.0], [0, 0.5], [-1, 1.0], [1, 1.0]],
	6: [[-1, 0.0], [1, 0.0], [-1, 0.5], [1, 0.5], [-1, 1.0], [1, 1.0]],
	7: [[-1, 0.0], [1, 0.0], [0, 0.25], [-1, 0.5], [1, 0.5], [-1, 1.0], [1, 1.0]],
	8: [[-1, 0.0], [1, 0.0], [0, 0.25], [-1, 0.5], [1, 0.5], [0, 0.75], [-1, 1.0], [1, 1.0]],
	9: [[-1, 0.0], [1, 0.0], [-1, 0.333], [1, 0.333], [0, 0.5], [-1, 0.667], [1, 0.667], [-1, 1.0], [1, 1.0]],
	10: [[-1, 0.0], [1, 0.0], [0, 0.167], [-1, 0.333], [1, 0.333], [-1, 0.667], [1, 0.667], [0, 0.833], [-1, 1.0], [1, 1.0]],
}


static func draw_card(ci: CanvasItem, r: Rect2, card: Dictionary, up: bool, shadow := true) -> void:
	## A card in rect r: shadow, cream stock and a fine edge, then the face
	## (corner indices, pips or a court panel) or the back.
	var w := r.size.x
	var h := r.size.y
	if w < 8.0 or h < 8.0:
		return
	var rad := maxf(3.0, w * 0.075)
	if shadow:
		ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(w * 0.03, h * 0.035), r.size).grow(1.5), rad + 1.5), Color(UI.INK, 0.18))
		ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(w * 0.015, h * 0.02), r.size), rad), Color(UI.INK, 0.35))
	ci.draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.IVORY.darkened(0.12))   # the card's edge
	ci.draw_colored_polygon(UI.rounded_rect_poly(r.grow(-1.0), rad - 1.0), UI.IVORY)
	if not up or card.is_empty():
		_card_back(ci, r.grow(-maxf(2.5, w * 0.06)), maxf(2.0, rad - w * 0.05))
		return
	var suit := String(card["suit"])
	var rank := String(card["rank"])
	var col := suit_color(suit)
	# Corner index: the rank in Tanker with the suit under it, and the same
	# turned round in the opposite corner.
	var small := h < 110.0   # a phone's card: a bigger index, as on real small cards
	var fs := int(maxf(11.0, h * (0.2 if small else 0.165)))
	var iw := w * (0.2 if small else 0.17) if rank != "10" else w * (0.25 if small else 0.21)
	for turn in [false, true]:
		if turn:
			ci.draw_set_transform(r.end, PI)
		var o := Vector2.ZERO if turn else r.position
		var ox := o.x + w * 0.035
		ci.draw_string(UI.DISPLAY, Vector2(ox, o.y + h * 0.04 + float(fs) * 0.82), rank, HORIZONTAL_ALIGNMENT_CENTER, iw, fs if rank != "10" else int(fs * 0.86), col)
		if rank == "Q":   # Tanker's Q has next to no tail: on a small card it read as 0
			var qc := Vector2(ox + iw * 0.5, o.y + h * 0.04 + float(fs) * 0.82)
			ci.draw_line(qc + Vector2(0.0, -0.24) * float(fs), qc + Vector2(0.3, 0.04) * float(fs), col, maxf(1.5, float(fs) * 0.12), true)
		draw_suit(ci, suit, Vector2(ox + iw * 0.5, o.y + h * 0.04 + float(fs) * 1.3), w * 0.12, col)
		if turn:
			ci.draw_set_transform(Vector2.ZERO, 0.0)
	# The pips sit inside the corner indices (a small card's bigger index
	# takes more room, so its pips sit further in).
	var face := Rect2(r.position + Vector2(w * 0.36, h * 0.2), Vector2(w * 0.28, h * 0.6)) if small \
		else Rect2(r.position + Vector2(w * 0.335, h * 0.16), Vector2(w * 0.33, h * 0.68))
	if rank in ["J", "Q", "K"]:
		# A court card: a framed brass panel with a simple emblem (a jack's
		# red sun, a queen's tiara, a king's crown) over the suit.
		var fr := Rect2(r.position + Vector2(w * 0.22, h * 0.1), Vector2(w * 0.56, h * 0.8))
		ci.draw_colored_polygon(UI.rounded_rect_poly(fr, w * 0.04), Color(col, 0.06))
		ci.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(fr, w * 0.04)), Color(UI.BRASS, 0.9), maxf(1.0, w * 0.012), true)
		ci.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(fr.grow(-w * 0.03), w * 0.03)), Color(col, 0.3), 1.0, true)
		var ec := fr.get_center() - Vector2(0, fr.size.y * 0.14)
		_court(ci, rank, ec, fr.size.x * 0.78)
		draw_suit(ci, suit, fr.get_center() + Vector2(0, fr.size.y * 0.23), w * 0.17, col)
		return
	if rank == "A":
		draw_suit(ci, suit, r.get_center(), w * (0.5 if suit == "spades" else 0.4), col)
		return
	var nv := int(rank)
	if not PIPS.has(nv):
		return
	var ps := w * (0.18 if nv <= 8 else 0.16) * (0.88 if small else 1.0)
	for spot in PIPS[nv]:
		var px := face.get_center().x + float(spot[0]) * face.size.x * 0.5
		var py := face.position.y + float(spot[1]) * face.size.y
		draw_suit(ci, suit, Vector2(px, py), ps, col, float(spot[1]) > 0.55)


static func _court(ci: CanvasItem, rank: String, c: Vector2, s: float) -> void:
	## A court card's emblem, s px wide, centred on c: brass with red jewels.
	var lo := UI.BRASS_LO
	var gem := UI.ROUL_RED
	var lw := maxf(1.0, s * 0.03)
	if rank == "J":
		# The red sun: a disc in a ring of brass rays.
		for i in 12:
			var d := Vector2.from_angle(TAU * float(i) / 12.0 - PI / 2.0)
			ci.draw_line(c + d * s * 0.3, c + d * s * (0.46 if i % 2 == 0 else 0.4), UI.BRASS, maxf(1.0, s * 0.05), true)
		ci.draw_circle(c, s * 0.25, gem, true, -1.0, true)
		ci.draw_arc(c, s * 0.25, 0.0, TAU, 32, Color(lo, 0.8), lw, true)
		ci.draw_circle(c - Vector2(s, s) * 0.08, s * 0.06, Color(UI.IVORY, 0.45), true, -1.0, true)
		return
	var pts := PackedVector2Array()
	var tips: Array = []
	if rank == "K":
		# A crown: five points on a band.
		for p in [Vector2(-0.46, 0.2), Vector2(-0.46, -0.22), Vector2(-0.23, 0.0), Vector2(0.0, -0.36), Vector2(0.23, 0.0), Vector2(0.46, -0.22), Vector2(0.46, 0.2)]:
			pts.append(c + p * s)
		tips = [Vector2(-0.46, -0.22), Vector2(0.0, -0.36), Vector2(0.46, -0.22)]
	else:
		# A tiara: one smooth arch on a band, an orb on top.
		pts.append(c + Vector2(-0.44, 0.2) * s)
		for i in 13:
			var t := float(i) / 12.0
			pts.append(c + Vector2(-0.44 + 0.88 * t, -0.04 - 0.24 * sin(PI * t)) * s)
		pts.append(c + Vector2(0.44, 0.2) * s)
		tips = [Vector2(0.0, -0.38)]
	ci.draw_colored_polygon(pts, UI.BRASS)
	ci.draw_polyline(CasinoDecor.closed(pts), lo, lw, true)
	var band := Rect2(c + Vector2(-0.48, 0.12) * s, Vector2(0.96, 0.16) * s)
	ci.draw_colored_polygon(UI.rounded_rect_poly(band, s * 0.04), UI.BRASS_HI)
	ci.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(band, s * 0.04)), lo, lw, true)
	for k in 3:
		ci.draw_circle(band.get_center() + Vector2((float(k) - 1.0) * s * 0.28, 0), s * 0.045, gem, true, -1.0, true)
	for tp in tips:
		ci.draw_circle(c + (tp as Vector2) * s, s * (0.08 if rank == "Q" else 0.06), gem, true, -1.0, true)


static func _card_back(ci: CanvasItem, r: Rect2, rad: float) -> void:
	## Deep teal with a brass lattice and a small gold sun in the middle.
	ci.draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.FELT_EDGE)
	var step := maxf(6.0, r.size.x * 0.16)
	var lat := Color(UI.BRASS, 0.35)
	var x := r.position.x - r.size.y
	while x < r.end.x:
		# Diagonals both ways, cut to the back's rect.
		var a := Vector2(x, r.position.y)
		var b := Vector2(x + r.size.y, r.end.y)
		_clip_line(ci, r.grow(-1.0), a, b, lat)
		_clip_line(ci, r.grow(-1.0), Vector2(x + r.size.y, r.position.y), Vector2(x, r.end.y), lat)
		x += step
	ci.draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(r.grow(-maxf(1.5, r.size.x * 0.05)), maxf(1.0, rad - 1.0))), Color(UI.BRASS_HI, 0.7), 1.0, true)
	var c := r.get_center()
	var sr := r.size.x * 0.16
	if sr >= 3.0:
		ci.draw_circle(c, sr * 1.5, UI.FELT_EDGE, true, -1.0, true)
		for i in 12:
			var d := Vector2.from_angle(TAU * float(i) / 12.0)
			ci.draw_line(c + d * sr * 1.05, c + d * sr * 1.45, Color(UI.BRASS_HI, 0.8), maxf(1.0, sr * 0.12), true)
		ci.draw_circle(c, sr, UI.BRASS_HI, true, -1.0, true)
		ci.draw_circle(c - Vector2(sr, sr) * 0.3, sr * 0.35, Color(UI.BRASS_GLINT, 0.6), true, -1.0, true)


static func _clip_line(ci: CanvasItem, r: Rect2, a: Vector2, b: Vector2, col: Color) -> void:
	## A line from a to b, cut to rect r (Liang-Barsky).
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x - r.position.x, r.end.x - a.x, a.y - r.position.y, r.end.y - a.y]
	for i in 4:
		if absf(p[i]) < 0.0001:
			if q[i] < 0.0:
				return
			continue
		var t: float = q[i] / p[i]
		if p[i] < 0.0:
			t0 = maxf(t0, t)
		else:
			t1 = minf(t1, t)
	if t0 < t1:
		ci.draw_line(a + d * t0, a + d * t1, col, 1.0, true)
