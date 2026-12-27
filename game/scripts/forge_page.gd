class_name ForgePage
extends CasinoGame
## Sun Forge: the flagship 6 x 5 slot. Symbols pay anywhere (8 or more),
## winners burst and the grid tumbles, sun orbs multiply the win, free spins
## keep a total multiplier, plus "2× chance" (the ante bet) and Bonus
## (buy free spins), named as on Red Sun.
## Money first: every round (free spins included) is worked out by ForgeMath,
## staked and paid (saved) before any animation, then played back.

const BIG_X := 15.0
const MEGA_X := 30.0
const EPIC_X := 60.0
const HEAD_H := 40.0        # the header's row
const ANTE_TIGHT_W := 88.0  # a short phone: the 2× chance beside the bet
const SKIP_HOLD_MS := 250   # after a spin starts, taps this soon are the same tap (not a skip)

var math: ForgeMath
var _grid: ForgeGrid
var _head: Label          # TUMBLE WIN (nothing at rest)
var _hh: HBoxContainer    # the header it stands in
var _links_box: LinksBox  # a phone: Jackpot and Rakeback above the grid
var _fs_box: PanelContainer
var _fs_l: Label          # free spins left
var _tm_box: PanelContainer
var _tm_l: Label          # total multiplier
var _buy_b: Button
var _ante_b: Button
var _bet: BetBar
var _win_l: Label         # the status row's win (tests read it)
var _spin_b: Button
var _auto_b: Button
var _ladder: Array = []
var _bet_i := 0
var ante := false
var _busy := false
signal free_go   # the free spins card's button (or Spin): the waiting feature plays
var _free_wait := false   # autoplay landed free spins: they wait for free_go
var _fast := false        # tap Spin while playing: hurry the rest
var _shown_chips := 0.0
var _real_win := false    # this round pays back more than it cost (orb sounds wait for that)
var _net_k := 1.0         # paid over worked out (the jackpot's share, any cap): every amount shown is what is paid
var _last: Dictionary = {}   # last round, for tests: the ForgeMath result plus "paid"


func _init(_arg := "") -> void:
	super("Sun Forge", true)


func build_game() -> void:
	math = ForgeMath.new()
	_win_l = status.win_l
	# Header: free spins left, tumble win, total multiplier.
	var hh := HBoxContainer.new()
	_hh = hh
	hh.add_theme_constant_override("separation", 6)
	hh.custom_minimum_size = Vector2(0, HEAD_H)
	area.add_child(hh)
	_fs_box = _chip_box(hh)
	_fs_l = _fs_box.get_child(0) as Label
	_head = UI.label("", UI.FS_SECONDARY, UI.GOLD, true)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.clip_text = true
	hh.add_child(_head)
	_head.resized.connect(_fit_head_text)   # (clipped text: its size never follows its words)
	_tm_box = _chip_box(hh)
	_tm_l = _tm_box.get_child(0) as Label
	if not Kit.desktop:
		_links_box = LinksBox.new()
		area.add_child(_links_box)
	_grid = ForgeGrid.new()
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.add_child(_grid)
	if Kit.desktop:
		# A computer: the header's words move onto the cabinet's belly glass.
		hh.visible = false
		_grid.head_l = _head
		_grid.fs_l = _fs_l
		_grid.tm_l = _tm_l
	# Dock: the one slot bar (CasinoGame.slot_bar): chips and win, the bet,
	# the Bonus buy with the 2× chance beside it, then Auto, Spin and Quick.
	_bet = BetBar.new()
	_bet.external = true
	_bet.stepped.connect(_step_bet)
	_bet.maxed.connect(func():
		if _busy:
			return
		# Max: the biggest bet whose epic win (EPIC_X) is paid in full.
		_bet_i = _ladder_at(minf(CasinoGame.full_pay_bet(full_pay_x()), Game.chips()))
		CasinoGame.save_bet(game_id(), bet())
		Kit.toast("Max bet: %s" % Game.money_short(stake()))
		_refresh_bet())
	_bet.type_pressed.connect(func():
		if _busy:
			return
		CasinoGame.bet_entry(stake(), math.stake(float(_ladder[0]), ante), full_pay_x(), func(v: float):
			_bet_i = _ladder_at(v)   # Forge bets go in steps: the nearest at or under it
			CasinoGame.save_bet(game_id(), bet())
			if absf(stake() - v) > 0.005:
				Kit.toast("Bet rounded to %s" % Game.money_short(stake()))
			_refresh_bet(), Callable() if not ante else func(_v: float): return "2× chance: bet ×%s" % str(ForgeMath.ANTE_X)))
	_buy_b = bonus_button(_on_buy)
	_ante_b = quiet("", func(): set_ante(not ante))
	_auto_b = quiet("Auto", _on_auto)
	_auto_b.set_meta("auto", true)   # A on a computer
	_spin_b = primary("Spin", _on_spin_pressed)
	_spin_b.add_theme_font_size_override("font_size", GO_FS)
	var qb := quick_button(func(): _grid.speed = CasinoGame.QUICK_SPEED if CasinoGame.quick_on() else 1.0)
	_ante_b.text = "2× chance"
	_ante_b.add_theme_font_size_override("font_size", DESK_CAP_FS if Kit.desktop else UI.FS_SECONDARY)
	slot_bar(_bet, _buy_b, _auto_b, _spin_b, qb, _ante_b)
	_shown_chips = Game.chips()
	_grid.speed = CasinoGame.QUICK_SPEED if CasinoGame.quick_on() else 1.0
	_build_ladder()
	_bet_i = _default_bet()
	_grid.show_idle(math)


func links_home() -> Control:
	## Above the grid; on its side a phone's grid needs that height, so
	## there they stand under the chips.
	return _links_box if not beside else null


class LinksBox extends VBoxContainer:
	## The links' own row above the grid (no gap left when they are hidden).
	func hold_links(l: Control) -> void:
		visible = l.visible
		if not l.visibility_changed.is_connected(_follow):
			l.visibility_changed.connect(_follow)

	func _follow() -> void:
		var l := get_node_or_null("Links") as Control
		visible = l != null and l.visible


func bar_fitted(tight: bool) -> void:
	## A short phone has no bonus row: the 2× chance stands beside the bet it
	## raises, and the header and the links share one row (_fit_head).
	_move(_ante_b, _bet if tight else _bonus_row)
	_ante_b.custom_minimum_size.x = ANTE_TIGHT_W if tight else EXTRA_W
	_ante_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER if tight else Control.SIZE_FILL
	_hh.custom_minimum_size.y = StatusRow.LINK_H if tight else HEAD_H
	_fit_head()


func _say_head(t: String) -> void:
	_head.set_meta("full", t)
	_head.text = t
	_fit_head()
	_fit_head_text()


func _fit_head_text() -> void:
	## Between the two free spins boxes on a narrow phone the words go and
	## the amount stays whole.
	var t := String(_head.get_meta("full", ""))
	if not Kit.desktop and _head.size.x > 1.0 and UI.SEMI.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.FS_SECONDARY).x > _head.size.x:
		t = t.trim_prefix("TUMBLE WIN ").trim_prefix("FREE WIN ")
	if _head.text != t:
		_head.text = t


func _fit_head() -> void:
	## A short phone: the links make way while the header has something to
	## say (a tumble win, free spins), both 48 high so nothing moves.
	if _links_box == null or status == null:
		return
	var busy := _head.text != "" or _fs_box.visible
	# With no links row above the grid to swap with (on its side, casino
	# night) the header keeps its room, so a win never moves the grid.
	_hh.visible = not bar_tight or busy or beside or Game.night_active()
	status.links_off = bar_tight and busy and not beside


func layout_compact(on: bool) -> void:
	## A short phone: the grid may shrink to smaller cells, so Spin stays on screen.
	if _grid == null or Kit.desktop:
		return
	_grid.min_cell = _grid.MIN_CELL_COMPACT if on else _grid.MIN_CELL
	_grid.custom_minimum_size.y = _grid.min_cell * 5.0 + _grid.PAD * 2.0 + 4.0
	_grid.queue_redraw()


func show_info() -> void:
	_show_info()


func info_content() -> Control:
	## Nothing in a computer's rail: the rules and pays are in the Rules sheet.
	return super()


func desk_board_max() -> Vector2:
	## A computer: the cabinet stands in its own room across the whole stage.
	return Vector2(8192, 8192)


func auto_spin() -> bool:
	return spin()


func is_busy() -> bool:
	return _busy


func _chip_box(parent: Control) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 12, 10, 4))
	pc.custom_minimum_size = Vector2(92, 40)
	var l := UI.label("", UI.FS_CAPTION, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pc.add_child(l)
	parent.add_child(pc)
	return pc


# ---- bets ---------------------------------------------------------------------

func _build_ladder() -> void:
	## Bets in 1-2-5 steps; the stake (with the ante, if on) never passes the max.
	_ladder = bet_ladder(func(v: float) -> float: return math.stake(v, ante))
	_bet_i = clampi(_bet_i, 0, _ladder.size() - 1)


func go_word() -> String:
	return "spin"


func full_pay_x() -> float:
	return EPIC_X   # an epic win


func _ladder_at(total: float) -> int:
	## The biggest step whose stake is at most total (the smallest if none).
	var i := 0
	for k in range(_ladder.size()):
		if math.stake(float(_ladder[k]), ante) <= total + 0.001:
			i = k
	return i


func game_id() -> String:
	return "forge"


func _default_bet() -> int:
	## The bet you used last time, if the table still allows it; else about
	## 1% of your chips, within the limits.
	return ladder_start(_ladder, game_id(), func(v: float) -> float: return v, full_pay_x())


func bet() -> float:
	return float(_ladder[_bet_i])


func stake() -> float:
	return math.stake(bet(), ante)


func _step_bet(d: int) -> void:
	if _busy:
		Motion.shake(_bet.plus if d > 0 else _bet.minus)
		return
	var ni := clampi(_bet_i + d, 0, _ladder.size() - 1)
	if ni == _bet_i:
		Motion.shake(_bet.plus if d > 0 else _bet.minus)
		if d > 0:
			Kit.toast("That's all your chips")
		return
	Kit.haptic("selection")
	_bet_i = ni
	CasinoGame.save_bet(game_id(), bet())
	_refresh_bet()


func set_ante(on: bool) -> void:
	if _busy or on == ante:
		return
	Kit.haptic("selection")
	var keep := bet()
	ante = on
	_build_ladder()
	var i := _ladder.find(keep)
	_bet_i = i if i >= 0 else _ladder.size() - 1
	_refresh_bet()


func _refresh_bet() -> void:
	var cn := CasinoGame.cap_note(stake(), full_pay_x())
	_bet.show_text(Game.money_short(stake()), cn, cn != "")
	set_bonus_price(_buy_b, math.buy_cost(bet()))
	_buy_b.tooltip_text = "Buy %d or more free spins for %s" % [ForgeMath.FREE_SPINS, Game.money_short(math.buy_cost(bet()))] if Kit.desktop else ""
	# The ante, in plain words: a switch, gold and filled when on (the bet
	# goes up with it, so it is never colour alone).
	_ante_b.tooltip_text = "Bet ×%s for about twice the chance of free spins" % str(ForgeMath.ANTE_X) if Kit.desktop else ""
	if ante:
		UI.paint(_ante_b, UI.GOLD, UI.INK, rad(24))
	else:
		UI.paint(_ante_b, UI.RAISED, UI.TEXT, rad(24))
	_update_buttons()


func refresh() -> void:
	if _spin_b == null:
		return
	var keep := bet() if not _ladder.is_empty() else 0.0
	# (1.11.x fix) Not while a round or autospin runs: the chips are down by
	# the stake then, and a ladder built from them cut your bet mid-autospin.
	# r14: nor while the stake is being taken (a bet over half your chips was
	# paid in full and played smaller).
	if not (_busy or auto_on or Game.taking_bet()):
		_build_ladder()
		var idx := _ladder.find(keep)
		if idx >= 0:
			_bet_i = idx
	if not _busy:
		_shown_chips = Game.chips()
		status.set_chips(_shown_chips)
		if not _grid.in_feature():
			_say_head("")
	_refresh_bet()


func _update_buttons() -> void:
	if _spin_b == null:
		return
	# The one button says what it does now: Spin, Skip (hurry the tumbles), Stop (autospin).
	_spin_b.text = "Skip" if _busy else ("Stop" if auto_on else "Spin")
	set_go(_spin_b, _busy or auto_on or Game.chips() >= stake())
	_auto_b.text = ("%d left" % auto_left if auto_left > 0 else "Stop") if auto_on else "Auto"
	UI.paint(_auto_b, UI.RAISED, UI.GOLD if auto_on else UI.TEXT, rad(24))
	var idle := not _busy
	_bet.locked = not idle
	_ante_b.modulate.a = 1.0 if idle else 0.4
	_auto_b.modulate.a = 1.0 if (idle or auto_on) else 0.4
	_buy_b.modulate.a = 1.0 if (idle and not ante) else 0.4
	var inf := _grid.in_feature()
	_fs_box.visible = inf
	_tm_box.visible = inf
	_fit_head()


# ---- playing ------------------------------------------------------------------

func _on_spin_pressed() -> void:
	if _free_wait:
		hide_free_card()   # Spin starts the waiting free spins too
		free_go.emit()
		return
	if _busy:
		_fast = true
		_grid.hurry()
		return
	if auto_on:
		stop_auto()
		hold_taps()   # STOP AUTO becomes SPIN: a double tap doesn't spin again
		return
	if spin():
		hold_taps(SKIP_HOLD_MS)   # a double tap starts one spin, it doesn't skip it too


func spin() -> bool:
	## One paid spin. Worked out, staked and paid now; played back after.
	if _busy:
		return false
	var b := bet()   # read once: the bet paid is the bet played
	var st := math.stake(b, ante)
	if Game.chips() < st - 0.001:
		# Out of chips (checked first: past your chips is also past the limit).
		var was_auto := auto_on
		stop_auto()
		Motion.shake(_spin_b)
		Kit.toast("Autoplay stopped: out of chips" if was_auto else "Not enough chips")
		offer_chips(was_auto)
		return false
	var before := Game.chips()
	if not Game.casino_stake(st):
		Motion.shake(_spin_b)
		Kit.toast("That bet isn't allowed")
		return false
	if auto_on:
		auto_bet += st
	var res := math.base_spin(b, ante, true)
	res["paid"] = Game.casino_pay(float(res["total"]), true, st) if float(res["total"]) > 0.0 else 0.0
	res["limit_cut"] = float(res["total"]) > 0.0 and Game.casino_capped
	_shown_chips = before - st
	_play_round(res)
	return true


func buy_now(at := -1.0) -> bool:
	## Buy free spins: ForgeMath.BUY_X times the bet (the Bonus card's pick;
	## your spin bet by default), the whole feature settled at once.
	if _busy or ante:
		return false
	var b := at if at > 0.0 else bet()
	var cost := math.buy_cost(b)
	var before := Game.chips()
	# The price plays for the jackpot like a spin (rolled and fed by
	# casino_stake) and the wins pay its share; the spins are decided now.
	if not Game.casino_stake(cost, ForgeMath.BUY_X * (1.0 + 1e-9)):
		Kit.haptic("error")
		Kit.toast("Can't buy free spins now")
		return false
	var res := math.buy(b, true, Game.bonus_buy_pick())
	res["paid"] = Game.casino_pay(float(res["total"]), true, cost) if float(res["total"]) > 0.0 else 0.0
	res["limit_cut"] = float(res["total"]) > 0.0 and Game.casino_capped
	_shown_chips = before - cost
	_play_round(res)
	return true


func _play_round(res: Dictionary) -> void:
	_last = res
	var b := float(res["bet"])
	var tot := float(res.get("total", 0.0))
	_net_k = float(res.get("paid", 0.0)) / tot if tot > 0.0 else 1.0
	_real_win = CasinoGame.is_real_win(float(res.get("paid", 0.0)), math.buy_cost(b) if bool(res.get("bought", false)) else float(res.get("stake", b)))
	_busy = true
	_fast = Motion.reduced()
	status.clear_win()
	hide_bonus_summary()
	status.set_chips(_shown_chips)
	_update_buttons()
	_run_round(res)


func _run_round(res: Dictionary) -> void:
	var b := float(res["bet"])
	var shown_win := 0.0
	if not bool(res.get("bought", false)):
		var spin_money := await _play_spin(res["spin"], b, 0, false)
		shown_win += spin_money
		if not is_inside_tree():
			return
	elif res.has("spin"):
		# A buy: the grid drops in and lands its sigils (STOP skips it).
		await _play_spin(res["spin"], b, 0, false)
		if not is_inside_tree():
			return
		await _wait(0.8)   # the sigils glow a moment: about 1.5 s in all
		if not is_inside_tree():
			return
	var feat: Dictionary = res.get("feature", {})
	if not feat.is_empty():
		var sig_money := float(res["sigil_x"]) * b * _net_k
		status.count_total(shown_win, shown_win + sig_money, "Win so far")
		shown_win += sig_money
		Kit.sound("sun")
		Kit.haptic("success")
		bonus_intro(_grid, "Sun Forge · orbs build a total", int(res.get("free_spins", ForgeMath.FREE_SPINS)))
		var held := auto_on   # autoplay landed them: stop, and wait for the card's button
		if auto_on:
			stop_auto()
		await _wait(1.6)
		if not is_inside_tree():
			return
		if held:
			auto_won += shown_win
			_free_wait = true
			auto_free_card(_grid, func(): free_go.emit())
			_update_buttons()
			await free_go
			_free_wait = false
			if not is_inside_tree():
				return
		_grid.set_feature(true)
		var fw := 0.0
		var spins: Array = feat["spins"]
		var left := int(res.get("free_spins", ForgeMath.FREE_SPINS))
		var tm := 0
		_update_buttons()
		for fs in spins:
			left -= 1
			_fs_l.text = "%d SPINS" % maxi(left, 0)
			_tm_l.text = _tm_text(tm)
			var money := await _play_spin(fs["spin"], b, tm, true, int(fs["added"]))
			if not is_inside_tree():
				return
			tm = int(fs["total_mult"])
			left = int(fs["left"])
			_tm_l.text = _tm_text(tm)
			_fs_l.text = "%d SPINS" % left
			var sx := float(fs["x"]) * b * _net_k
			if int(fs["extra"]) > 0:
				_grid.banner("+%d FREE SPINS" % int(fs["extra"]), "", 1.2)
				Kit.sound("sun")
				await _wait(1.0)
			fw += sx
			# Each spin's win counts up into the round's total (never past what was paid).
			var was := shown_win
			shown_win = minf(shown_win + sx, float(res.get("paid", 0.0)))
			status.count_total(was, shown_win, "Win so far")
			_say_head("FREE WIN %s" % Game.money_short(fw))
			if money <= 0.0:
				await _wait(0.15)
		_grid.set_feature(false)
		# The total counts the sigils' pay too: on a buy it is all that was paid.
		bonus_summary(_grid, "Sun Forge · free spins", minf(sig_money + fw, float(res.get("paid", 0.0))), b, math.buy_cost(b) if bool(res.get("bought", false)) else 0.0)
		await _wait(1.6)
		if not is_inside_tree():
			return
	_finish(res)


func _play_spin(g: Dictionary, b: float, tm_before: int, free: bool, added := 0) -> float:
	## Plays one spin's tumbles. Returns the money that spin paid (after orbs).
	var steps: Array = g["steps"]
	var tumble := 0.0
	if not free:
		_say_head("")   # "TUMBLE WIN" only once something wins
	for si in range(steps.size()):
		var stp: Dictionary = steps[si]
		if si == 0:
			Kit.sound("reel_spin")
			await _grid.drop_in(stp, _fast)
		else:
			await _grid.tumble_to(steps[si - 1], stp, _fast)
		if not is_inside_tree():
			return 0.0
		Kit.sound("reel_stop")   # the gems land
		var wins: Array = stp["wins"]
		if wins.is_empty():
			break
		var sx := float(stp["x"]) * b * _net_k
		tumble += sx
		Kit.sound("coin")
		Kit.haptic("selection")
		_say_head("TUMBLE WIN " + Game.money_short(tumble))
		await _grid.show_wins(wins, b * _net_k, _fast)
		if not is_inside_tree():
			return 0.0
	var x := float(g["x"])
	var orbs := int(g["orbs"])
	var money := tumble
	if x > 0.0 and orbs > 0:
		var mult := (tm_before + orbs) if free else orbs
		await _grid.fly_orbs(_fast)
		money = tumble * float(mult)
		_say_head("%s × %d = %s" % [Game.money_short(tumble), mult, Game.money_short(money)])
		# The orb's big sound only on a round that ends up ahead; a round that
		# pays back its cost or less gets a quiet tick instead.
		if _real_win:
			Kit.sound("crit")
			Kit.haptic("success")
		else:
			Kit.haptic("selection")
		if free:
			_tm_l.text = _tm_text(mult)
		await _wait(0.7)
	elif tumble <= 0.0 and not free:
		_say_head("")
	return money


func _tm_text(tm: int) -> String:
	return "TOTAL ×%d" % tm if tm > 0 else "TOTAL ×0"


func _finish(res: Dictionary) -> void:
	var paid := float(res.get("paid", 0.0))
	var b := float(res["bet"])
	var x := paid / maxf(b, 0.0001)
	var st := math.buy_cost(b) if bool(res.get("bought", false)) else float(res.get("stake", b))
	var bought := bool(res.get("bought", false))
	note_rounds = not bought   # "This visit": a bought feature is its price, then its pay-out
	win_fx(paid, st, INF)   # the forge has its own big-win banner below
	if auto_on:
		auto_won += paid + last_jp
	note_rounds = true
	if bought:
		note_line("Bonus", -st)
		note_line("Bonus pay-out", paid + last_jp)
	if not (res.get("feature", {}) as Dictionary).is_empty() and paid > 0.0:
		# The round's total already counted up through the free spins: it stays.
		status.count_total(paid + last_jp, paid + last_jp, "Win" if CasinoGame.is_real_win(paid + last_jp, st) else "Back")   # (a jackpot the round won too)
	if paid > 0.0:
		var big := CasinoGame.big_tier(paid, st, b, BIG_X)   # a bought round must beat its cost
		if CasinoGame.is_real_win(paid, st):
			_grid.celebrate(big)
			if not big:
				Kit.sound("win_small")
		if big:
			var tier := "EPIC WIN" if x >= EPIC_X else ("MEGA WIN" if x >= MEGA_X else "BIG WIN")
			_grid.big_win(tier, paid, _fast)
			Kit.sound("win_big")
			Kit.sound("coin")
			if not Motion.reduced():
				var c := Confetti.new(Vector2(Kit.screen().x * 0.5, _grid.global_position.y + 140.0), 80)
				get_tree().root.get_node("Kit").add_child(c)
		if bool(res.get("capped", false)):
			Kit.toast("Max win reached: 5,000× the bet")
	var to := Game.chips()
	status.tween_chips(_shown_chips, to)
	_shown_chips = to
	if not bool(res.get("bought", false)) and (res.get("feature", {}) as Dictionary).is_empty() and paid <= 0.0:
		_say_head("")
	# A big win holds the round until its count-up is done (0.8 s).
	await _wait((0.9 if not _fast and _grid.counting() else 0.5) if paid > 0.0 else 0.05)
	if not is_inside_tree():
		return
	_busy = false
	_fast = false
	_update_buttons()
	_refresh_bet()
	if auto_on:
		# Small and normal wins play on; free spins (stopped above) or a big win stop it.
		var why := CasinoGame.auto_stop_reason(auto_left, x, false, last_jp > 0.0)
		if why != "":
			stop_auto()
			Kit.toast("Autoplay stopped: " + why)
			return
		if auto_left > 0:
			auto_left -= 1
		if auto_left == 0:
			stop_auto()
		elif is_visible_in_tree():
			await get_tree().create_timer(CasinoGame.auto_gap(0.01 if _fast else Motion.d(CasinoGame.quick_t(0.35)))).timeout
			if auto_on and not _busy and is_inside_tree():
				if not spin():
					stop_auto()
	_update_buttons()


func _wait(t: float) -> void:
	await get_tree().create_timer(0.01 if _fast else Motion.d(CasinoGame.quick_t(t))).timeout


# ---- autoplay, buy, info --------------------------------------------------------

func _on_auto() -> void:
	if taps_held():
		return   # the second tap of a double tap on STOP AUTO or Stop
	if auto_on:
		stop_auto()
		hold_taps()   # Stop becomes Auto: a double tap doesn't open the sheet
		return
	if _busy:
		Motion.shake(_auto_b)   # faded while a spin plays
		return
	Kit.tick()
	var acts: Array = []
	for n in [10, 25, 50, 100]:
		var nn: int = n
		acts.append({"text": "%d spins" % nn, "style": "secondary", "call": func(): _start_auto(nn)})
	acts.append({"text": "Until free spins (or a %d× win)" % int(Data.AUTO_STOP_HUGE_X), "style": "secondary", "call": func(): _start_auto(CasinoGame.AUTO_TILL_FREE)})
	acts.append_array(quick_action())
	acts.append({"text": "Close", "style": "plain"})
	Kit.sheet("Autoplay", CasinoGame.auto_sheet_text(stake()), acts)


func _on_buy() -> void:
	if _busy:
		Motion.shake(_buy_b)
		return
	Kit.tick()
	stop_auto()   # autoplay would spin on behind the card, and its spin swallows the buy
	if ante:
		Kit.toast("Turn 2× chance off to buy the bonus")
		Motion.shake(_buy_b)
		return
	bonus_sheet(ForgeMath.BUY_SPINS, "Sun orbs add up to one total. A win with an orb is paid times the total.", "3 sigils win +%d spins" % ForgeMath.RETRIGGER,
		ForgeMath.BUY_X, bet(), _ladder.duplicate(), func(b: float): buy_now(b))


func jackpot_stake() -> float:
	return stake()


func jackpot_extra() -> String:
	return "A bonus buy plays for it like a spin of its price."


func _show_info() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(how_to(["Wins burst, new gems drop in.", "4 sigils: %d free spins. 3 sigils in free spins: %d more." % [ForgeMath.FREE_SPINS, ForgeMath.RETRIGGER], "In free spins, orbs add up. A win with an orb is paid times the total."]))
	var gap := Control.new()   # a small gap before the pays
	gap.custom_minimum_size.y = 4
	box.add_child(gap)
	var b := bet()
	var head := UI.label("Pays for %d-%d · 10-11 · 12+ anywhere" % [ForgeMath.MIN_PAY, ForgeMath.MIN_PAY + 1], UI.FS_CAPTION, UI.SUB)
	box.add_child(head)
	for s in [8, 7, 6, 5, 4, 3, 2, 1, 0]:
		var p: Array = ForgeMath.PAY[s]
		box.add_child(_pay_row(s, "%s  %s · %s · %s" % [ForgeMath.NAMES[s], Game.money_short(Game.casino_net(float(p[0]) * b, stake())), Game.money_short(Game.casino_net(float(p[1]) * b, stake())), Game.money_short(Game.casino_net(float(p[2]) * b, stake()))]))
	box.add_child(_pay_row(ForgeMath.SIGIL, "Forge sigil  4: %s · 5: %s · 6: %s, and free spins" % [Game.money_short(Game.casino_net(3.0 * b, stake())), Game.money_short(Game.casino_net(5.0 * b, stake())), Game.money_short(Game.casino_net(100.0 * b, stake()))]))
	box.add_child(_pay_row(ForgeMath.ORB, "Sun orb ×2 to ×100: added up, they multiply a win"))
	box.add_child(details(details_text("2× chance: bet ×%s, free spins twice as often. Bonus: %s× the bet for %s spins. Max win %s× the bet." % [str(ForgeMath.ANTE_X), _mult_text(ForgeMath.BUY_X), spins_text(ForgeMath.BUY_SPINS), Game.group(int(ForgeMath.MAX_WIN_X))])))
	if not Game.night_active():   # no jackpot on the house's chips
		box.add_child(jackpot_note())
	if Kit.desktop:
		box.add_child(keys_block())
	Kit.sheet("Sun Forge", "", [{"text": "Close", "style": "plain"}], true, box)


func _pay_row(sym: int, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var ic := SymIcon.new(sym)
	ic.custom_minimum_size = Vector2(34, 34)
	h.add_child(ic)
	var l := UI.label(text, UI.FS_CAPTION, UI.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


# =================================================================================

class SymIcon extends Control:
	## One Sun Forge symbol in a box (paytable, lobby).
	var sym := 0
	var val := 0

	func _init(s := 0, v := 10) -> void:
		sym = s
		val = v
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		ForgeGrid.draw_symbol(self, sym, val, size * 0.5, minf(size.x, size.y), 1.0, 1.0)


class ForgeGrid extends Control:
	## The forge-framed 6 x 5 window. Plays drops, wins, tumbles and orbs.
	const CELL := 56.0                    # the largest cell; smaller screens get smaller
	const CELL_TABLET := 80.0             # a tablet on its side has the room: 56 left half the page empty
	const MIN_CELL := 42.0
	const MIN_CELL_COMPACT := 30.0   # a short phone: smaller cells keep Spin on screen
	var min_cell := MIN_CELL
	var cell := CELL
	const PAD := 11.0
	var syms := PackedInt32Array()
	var vals := PackedInt32Array()
	var off := PackedFloat32Array()       # y offset in px (negative = above)
	var start_off := PackedFloat32Array()
	var delay := PackedFloat32Array()
	var scl := PackedFloat32Array()       # 1 = normal, 0 = burst
	var hl := PackedByteArray()           # 1 = in a winning cluster
	var _t := 0.0
	var _phase := ""
	var _dur := 0.0
	var _phase_t := 0.0
	var _hurry := false
	var speed := 1.0   # Quick spins: drops, bursts and orbs run this much faster
	var _labels: Array = []               # [pos, text, life]
	var _orb_fly: Array = []              # [from, value]
	var _orb_k := 0.0
	var _banner := ""
	var _banner_sub := ""
	var _banner_life := 0.0
	var _big := ""
	var _big_amt := 0.0
	var _big_shown := 0.0
	var _big_life := 0.0
	var _feature := false
	var _glow := 0.0
	var _was_active := true
	# A computer: a whole cabinet (SlotsPage.Cab), the window in a clipped
	# layer, win pills, orbs and banners in a layer over it.
	var _desk := false
	var _L := {}
	var _st := {}
	var _bg: Control
	var _win_layer: Control
	var _fx_layer: Control
	var _lights: CasinoDecor.Lights
	var _ban_layer: Control  # a computer: the win sign over everything (fades as a whole)
	var head_l: Label        # the page's labels the belly glass reads
	var fs_l: Label
	var tm_l: Label
	var _belly_key := ""
	const ASPECT := 1.2      # six cells by five

	func _init() -> void:
		custom_minimum_size = Vector2(0, MIN_CELL * 5.0 + PAD * 2.0 + 4.0)
		_desk = Kit.desktop
		if _desk:
			_st = SlotsPage.Cab.style("forge")
			_bg = _layer(true)   # the room ends at the stage's edge
			_bg.draw.connect(func():
				if _L.is_empty() or size.x < 160.0 or size.y < 160.0:
					return
				SlotsPage.Cab.room(_bg, size, _L, _st)
				SlotsPage.Cab.cabinet(_bg, _L, _st, "SUN FORGE"))
			_win_layer = _layer(true)
			_win_layer.draw.connect(func():
				if size.x < 160.0 or size.y < 160.0:
					return   # too small for the cabinet (as _bg): nothing that can't be filled
				_win_layer.draw_set_transform(-_win_layer.position)
				_paint_window(_win_layer))
			_lights = CasinoDecor.Lights.new(20.0, 8.0, _st["bulb"])
			add_child(_lights)
			_fx_layer = _layer(true)   # rays stay on the stage
			_fx_layer.draw.connect(func():
				if size.x < 160.0 or size.y < 160.0:
					return
				_paint_belly(_fx_layer)
				_paint_fx(_fx_layer))
			_ban_layer = _layer(false)
			_ban_layer.visible = false
			_ban_layer.draw.connect(_paint_sign)
		resized.connect(func():
			if _desk:
				_L = SlotsPage.Cab.layout(size, ASPECT, false)
				var w: Rect2 = _L["win"]
				cell = w.size.x / 6.0
				_bg.size = size
				_win_layer.position = w.position
				_win_layer.size = w.size
				_fx_layer.size = size
				_ban_layer.size = size
				var top: Rect2 = _L["top"]
				_lights.position = top.position
				_lights.size = top.size
				_lights.inset = SlotsPage.Cab.bulb_inset(_L)
				_lights.spacing = clampf(top.size.y * 0.16, 14.0, 26.0)
				_bg.queue_redraw()
			else:
				# Cells shrink on a shorter screen so the buttons never sit under the nav.
				cell = clampf(minf((size.x - PAD * 2.0) / 6.0, (size.y - PAD * 2.0 - 4.0) / 5.0), min_cell, CELL_TABLET if Kit.rail and not Kit.short else CELL)
			_rd())
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		syms.resize(30)
		vals.resize(30)
		off.resize(30)
		start_off.resize(30)
		delay.resize(30)
		scl.resize(30)
		hl.resize(30)
		for i in 30:
			scl[i] = 1.0

	func _layer(clip: bool) -> Control:
		var c := Control.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.clip_contents = clip
		add_child(c)
		return c

	func _rd() -> void:
		## Redraw (a computer: the window and the effects layers, not the cabinet).
		queue_redraw()
		if _desk:
			_win_layer.queue_redraw()
			_fx_layer.queue_redraw()
			var sa := clampf(_big_life / 0.4, 0.0, 1.0) if _big_life > 0.0 else clampf(_banner_life / 0.3, 0.0, 1.0)
			_ban_layer.visible = sa > 0.0
			_ban_layer.modulate.a = sa
			if sa > 0.0:
				_ban_layer.queue_redraw()

	func celebrate(big: bool) -> void:
		## A win: the topper's bulbs flash. Never takes a click.
		if _lights != null:
			_lights.flash(3.0 if big else 1.2)

	func belly_text() -> String:
		## A computer: what the page's own labels say (the tumble or feature
		## win, the total multiplier, free spins left); "" at rest.
		if head_l == null:
			return ""
		var parts: Array = []
		if _feature and fs_l != null and tm_l != null:
			parts = [fs_l.text, tm_l.text]
		if head_l.text != "":
			parts.append(head_l.text)
		return "  ·  ".join(PackedStringArray(parts))

	func _paint_belly(ci: CanvasItem) -> void:
		if _L.is_empty():
			return
		var be: Rect2 = _L["belly"]
		var t := belly_text()
		var f: Font = UI.SEMI if t != "" else UI.DISPLAY
		var vs := int(clampf(be.size.y * (0.42 if t != "" else 0.3), 11.0, 26.0))
		if t == "":
			t = SlotsPage.Cab.lobby_sub("forge")
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, vs).x
		if tw > be.size.x - 24.0:
			vs = maxi(11, int(float(vs) * (be.size.x - 24.0) / tw))
		ci.draw_string(f, Vector2(be.position.x, be.get_center().y + float(vs) * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, be.size.x, vs, UI.GOLD if f == UI.SEMI else Color(_st["trim_hi"], 0.6))

	func in_feature() -> bool:
		return _feature

	func set_feature(on: bool) -> void:
		_feature = on
		_rd()

	func show_idle(m: ForgeMath) -> void:
		var g := m.grid_spin("base", true)
		var st: Dictionary = (g["steps"] as Array)[0]
		var gr: PackedInt32Array = st["grid"]
		var vv: PackedInt32Array = st["vals"]
		for i in 30:
			syms[i] = gr[i]
			vals[i] = vv[i]
			off[i] = 0.0
			scl[i] = 1.0
			hl[i] = 0
		_rd()

	func hurry() -> void:
		_hurry = true

	func _origin() -> Vector2:
		if _desk and not _L.is_empty():
			return (_L["win"] as Rect2).position
		# Centred in whatever height the page gives the grid.
		return Vector2((size.x - cell * 6.0) * 0.5, maxf(PAD + 2.0, (size.y - cell * 5.0) * 0.5))

	func cell_center(i: int) -> Vector2:
		var c := i / 5
		var r := i % 5
		return _origin() + Vector2(c * cell + cell * 0.5, r * cell + cell * 0.5)

	func _process(delta: float) -> void:
		_t += delta
		_glow = 0.5 + 0.5 * sin(_t * 3.0)
		if _phase != "":
			_phase_t += delta * (6.0 if _hurry else speed)
			var k := clampf(_phase_t / maxf(_dur, 0.001), 0.0, 1.0)
			match _phase:
				"drop":
					for i in 30:
						var local := clampf((_phase_t - delay[i]) / maxf(_dur - 0.18, 0.05), 0.0, 1.0)
						# Falls in with a small bounce at the end.
						var e := _ease_out_bounce(local)
						off[i] = lerpf(start_off[i], 0.0, e)
				"burst":
					for i in 30:
						if hl[i] == 1:
							scl[i] = 1.0 - k
				"fly":
					_orb_k = k
			if _phase_t >= _dur:
				_phase = ""
		if not _labels.is_empty():
			for lb in _labels:
				lb[2] = float(lb[2]) - delta
			_labels = _labels.filter(func(lb): return float(lb[2]) > 0.0)
		if _banner_life > 0.0:
			_banner_life -= delta
		if _big_life > 0.0:
			_big_life -= delta
			_big_shown = minf(_big_amt, _big_shown + _big_amt * delta * speed / 0.8)   # counts up in 0.8 s
		# Redraw only while something moves or glows; a grid at rest stays still (battery).
		var active := _phase != "" or not _labels.is_empty() or _banner_life > 0.0 or _big_life > 0.0 or _feature or hl.has(1)
		if _desk:
			var key := belly_text()   # the belly glass follows the page's labels
			if key != _belly_key:
				_belly_key = key
				_fx_layer.queue_redraw()
		if active or _was_active:
			_rd()
		_was_active = active

	static func _ease_out_bounce(x: float) -> float:
		if x < 0.85:
			var u := x / 0.85
			return 1.0 - pow(1.0 - u, 3.0)
		var v := (x - 0.85) / 0.15
		return 1.0 + sin(v * PI) * 0.04

	func _run(phase: String, dur: float, fast: bool) -> void:
		_hurry = fast
		_phase = phase
		_phase_t = 0.0
		_dur = dur if not fast else dur * 0.12
		if Motion.reduced():
			_dur = 0.001
		while _phase == phase and is_inside_tree():
			await get_tree().process_frame
		# Settle every value at its end state.
		for i in 30:
			if phase == "drop":
				off[i] = 0.0
			elif phase == "burst" and hl[i] == 1:
				scl[i] = 0.0

	func drop_in(st: Dictionary, fast: bool) -> void:
		## A new spin: every symbol falls in from above, column by column.
		var gr: PackedInt32Array = st["grid"]
		var vv: PackedInt32Array = st["vals"]
		for i in 30:
			syms[i] = gr[i]
			vals[i] = vv[i]
			hl[i] = 0
			scl[i] = 1.0
			var c := i / 5
			var r := i % 5
			start_off[i] = -cell * 6.0 - float(4 - r) * 6.0
			off[i] = start_off[i]
			delay[i] = c * 0.06 + float(4 - r) * 0.02
		await _run("drop", Motion.d(0.62), fast)

	func show_wins(wins: Array, bet: float, fast: bool) -> void:
		## Light up each winning cluster with its pay, then burst it.
		for i in 30:
			hl[i] = 0
		for w in wins:
			var cells: Array = w["cells"]
			var mid := Vector2.ZERO
			var top := INF
			for c in cells:
				hl[int(c)] = 1
				mid += cell_center(int(c))
				top = minf(top, cell_center(int(c)).y)
			mid /= float(maxi(1, cells.size()))
			# The pay sits on the cluster's top edge, then fades (0.6 s, then 0.4 s out).
			var y := maxf(top - cell * 0.5, _origin().y + 18.0)
			_labels.append([Vector2(mid.x, y), Game.money_short(float(w["x"]) * bet), 1.0])
		_rd()
		await get_tree().create_timer(0.02 if (fast or Motion.reduced()) else Motion.d(0.75 / speed)).timeout
		await _run("burst", Motion.d(0.28), fast)

	func tumble_to(prev: Dictionary, st: Dictionary, fast: bool) -> void:
		## Survivors fall to their new rows; new symbols drop in from the top.
		var wins: Array = prev["wins"]
		var gone := {}
		for w in wins:
			gone[int(w["sym"])] = true
		var pg: PackedInt32Array = prev["grid"]
		var gr: PackedInt32Array = st["grid"]
		var vv: PackedInt32Array = st["vals"]
		for c in 6:
			var kept_rows: Array = []
			for r in 5:
				if not gone.has(pg[c * 5 + r]):
					kept_rows.append(r)
			var need := 5 - kept_rows.size()
			for r in 5:
				var i := c * 5 + r
				syms[i] = gr[i]
				vals[i] = vv[i]
				hl[i] = 0
				scl[i] = 1.0
				if r < need:
					start_off[i] = -cell * float(need) - 8.0
					delay[i] = c * 0.03 + float(need - r) * 0.03
				else:
					var old_r: int = kept_rows[r - need]
					start_off[i] = float(old_r - r) * cell
					delay[i] = c * 0.03
				off[i] = start_off[i]
		await _run("drop", Motion.d(0.45), fast)

	func fly_orbs(fast: bool) -> void:
		## Orbs lift off and fly up to the multiplier.
		_orb_fly = []
		for i in 30:
			if syms[i] == ForgeMath.ORB:
				_orb_fly.append([cell_center(i), vals[i]])
		_orb_k = 0.0
		if _orb_fly.is_empty():
			return
		await _run("fly", Motion.d(0.6), fast)
		_orb_fly = []

	func banner(title: String, sub: String, secs: float) -> void:
		_banner = title
		_banner_sub = sub
		_banner_life = 0.0 if Motion.reduced() and secs <= 0.0 else secs
		if _lights != null:
			_lights.flash(minf(secs, 3.0))

	func counting() -> bool:
		## The big win's amount is still counting up.
		return _big_life > 0.0 and _big_shown < _big_amt

	func big_win(tier: String, amount: float, fast: bool) -> void:
		_big = tier
		_big_amt = amount
		_big_shown = amount if (fast or Motion.reduced()) else 0.0
		_big_life = 2.6
		if _lights != null:
			_lights.flash(_big_life)

	static func _vg(ci: CanvasItem, r: Rect2, top: Color, bot: Color) -> void:
		if r.size.x < 0.5 or r.size.y < 0.5:
			return
		ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([top, top, bot, bot]))

	func _bolt(ci: CanvasItem, p: Vector2) -> void:
		ci.draw_circle(p, 3.0, UI.INK)
		ci.draw_circle(p, 2.3, UI.DIM)
		ci.draw_circle(p + Vector2(-0.7, -0.7), 0.9, Color(UI.TEXT, 0.55))

	func _bracket(ci: CanvasItem, cx: float, cy: float, dx: float, dy: float) -> void:
		## A cast gold corner: a dark keyline under a lit edge.
		ci.draw_line(Vector2(cx, cy), Vector2(cx + dx, cy), UI.INK, 5.0)
		ci.draw_line(Vector2(cx, cy), Vector2(cx, cy + dy), UI.INK, 5.0)
		ci.draw_line(Vector2(cx, cy), Vector2(cx + dx, cy), UI.GOLD, 3.0)
		ci.draw_line(Vector2(cx, cy), Vector2(cx, cy + dy), UI.GOLD, 3.0)
		ci.draw_line(Vector2(cx, cy - 1.0), Vector2(cx + dx * 0.7, cy - 1.0), Color(UI.FLASH, 0.6), 1.0)

	func _frame_top(ci: CanvasItem, frame: Rect2, seam: Color) -> void:
		## The top rail, drawn again over symbols still dropping in.
		_vg(ci, Rect2(frame.position, Vector2(frame.size.x, PAD)), UI.RAISED.lerp(UI.SIDE, 0.35), UI.SIDE)
		# The molten seam glows in layers.
		ci.draw_rect(Rect2(frame.position + Vector2(0, -4), Vector2(frame.size.x, 8)), Color(seam, seam.a * 0.25))
		ci.draw_rect(Rect2(frame.position + Vector2(0, -2), Vector2(frame.size.x, 4)), seam)
		ci.draw_rect(Rect2(frame.position + Vector2(0, -0.5), Vector2(frame.size.x, 1)), Color(UI.FLASH, seam.a * 0.8))
		for k in 8:
			_bolt(ci, Vector2(frame.position.x + 8.0 + (frame.size.x - 16.0) * float(k) / 7.0, frame.position.y + 6.0))
		var L := 20.0
		_bracket(ci, frame.position.x, frame.position.y, L, L)
		_bracket(ci, frame.end.x, frame.position.y, -L, L)

	func _draw() -> void:
		if _desk:
			return   # a computer: the cabinet, the window and the effects draw in their own layers
		_paint_window(self)
		_paint_fx(self)

	func _paint_window(ci: CanvasItem) -> void:
		## The window and its symbols (a computer: in the clipped layer, no iron frame).
		var o := _origin()
		var win := Rect2(o, Vector2(cell * 6.0, cell * 5.0))
		var frame := win.grow(PAD)
		var seam := Color(UI.RED, 0.55 + 0.35 * _glow) if _feature else Color(UI.GOLD, 0.55)   # molten red only in the feature
		if not _desk:
			# Shadow, then dark forged iron lit from above, with a bevel.
			ci.draw_rect(frame.grow(2.0).grow_side(SIDE_BOTTOM, 3.0), Color(UI.INK, 0.6))
			_vg(ci, frame, UI.RAISED.lerp(UI.SIDE, 0.35), UI.SIDE.lerp(UI.INK, 0.4))
			ci.draw_rect(frame, Color(UI.INK, 0.7), false, 2.0)
			ci.draw_line(frame.position + Vector2(2, 2), Vector2(frame.end.x - 2, frame.position.y + 2), Color(UI.TEXT, 0.12), 1.0)
			ci.draw_rect(Rect2(Vector2(frame.position.x, frame.end.y - 3), Vector2(frame.size.x, 3)), Color(UI.GOLD, 0.45))
			for k in 8:
				_bolt(ci, Vector2(frame.position.x + 8.0 + (frame.size.x - 16.0) * float(k) / 7.0, frame.end.y - 6.0))
		# The window: a deep recess with an inner shadow along the top.
		ci.draw_rect(win.grow(2.0), UI.INK)
		_vg(ci, win, UI.INK, UI.INK.lerp(UI.WINDOW, 0.6))
		# Every cell is a recessed plate: dark top edge, lit lower lip, a faint checker.
		for i in 30:
			var pr := Rect2(cell_center(i) - Vector2(cell, cell) * 0.5, Vector2(cell, cell)).grow(-2.5)
			var even := ((i / 5) + (i % 5)) % 2 == 0
			ci.draw_rect(pr, Color(UI.WINDOW, 0.9 if even else 0.7))
			ci.draw_line(pr.position, Vector2(pr.end.x, pr.position.y), Color(UI.INK, 0.8), 1.5)
			ci.draw_line(Vector2(pr.position.x, pr.end.y), pr.end, Color(UI.TEXT, 0.05), 1.0)
		# Heat from the furnace below, stronger in the feature.
		var heat := 0.10 if not _feature else 0.18
		_vg(ci, Rect2(Vector2(win.position.x, win.end.y - cell * 1.4), Vector2(win.size.x, cell * 1.4)), Color(UI.RED, 0.0), Color(UI.RED, heat))
		# Symbols (clipped to the window by the top rail drawn again below).
		for i in 30:
			var p := cell_center(i) + Vector2(0, off[i])
			# Falling symbols appear from under the top rail, never above the frame
			# (a computer's window layer clips them instead).
			if (p.y - cell * 0.4 < frame.position.y and not _desk) or p.y + cell * 0.5 < win.position.y:
				continue
			var a := clampf((p.y - (o.y - cell * 0.5)) / (cell * 0.5), 0.0, 1.0)
			if scl[i] <= 0.01:
				continue
			if hl[i] == 1:
				var r := Rect2(cell_center(i) - Vector2(cell, cell) * 0.5, Vector2(cell, cell)).grow(-2.0)
				for g in 3:
					ci.draw_rect(r.grow(-float(g) * 3.0), Color(UI.GOLD, (0.10 + 0.08 * _glow) * (1.0 - float(g) * 0.3)))
				ci.draw_rect(r, Color(UI.GOLD, 0.75 + 0.25 * _glow), false, 2.0)
			draw_symbol(ci, syms[i], vals[i], p, cell, a, scl[i])
		# Bursting clusters throw sparks and shards outwards.
		if _phase == "burst" and not Motion.reduced():
			var k := clampf(_phase_t / maxf(_dur, 0.001), 0.0, 1.0)
			for i in 30:
				if hl[i] != 1:
					continue
				var cc := cell_center(i)
				for sp in 8:
					var ang := TAU * (float(sp) + float(i % 3) * 0.33) / 8.0
					var d := Vector2(cos(ang), sin(ang))
					var p0 := cc + d * cell * (0.15 + 0.55 * k)
					var p1 := cc + d * cell * (0.28 + 0.75 * k)
					ci.draw_line(p0, p1, Color(UI.GOLD if sp % 2 == 0 else UI.FLASH, 1.0 - k), 2.0, true)
				ci.draw_circle(cc, cell * 0.45 * k, Color(UI.FLASH, 0.35 * (1.0 - k)))
		if _desk:
			# The seam along the top of the window: gold, molten red in the feature.
			ci.draw_rect(Rect2(win.position, Vector2(win.size.x, 3.0)), seam)
			return
		_frame_top(ci, frame, seam)
		_bracket(ci, frame.position.x, frame.end.y, 20.0, -20.0)
		_bracket(ci, frame.end.x, frame.end.y, -20.0, -20.0)

	func _paint_sign(ci: CanvasItem = null) -> void:
		## A computer: the big win (or a free spins message) as a lit sign
		## over the window, its bulbs flashing on a big win.
		if size.x < 160.0 or size.y < 160.0:
			return
		if ci == null:
			ci = _ban_layer
		if _L.is_empty():
			return
		var w: Rect2 = _L["win"]
		var bh := clampf(w.size.y * 0.42, 100.0, 300.0)
		var br := Rect2(Vector2(w.position.x + w.size.x * 0.03, w.get_center().y - bh * 0.5), Vector2(w.size.x * 0.94, bh))
		if _big_life > 0.0:
			SlotsPage.Cab.win_banner(ci, br, _big, Game.money_short(_big_shown), _t, true, UI.NEON)
		elif _banner_life > 0.0:
			SlotsPage.Cab.win_banner(ci, br, _banner, _banner_sub, _t, false, UI.NEON)

	func _paint_fx(ci: CanvasItem) -> void:
		## Win pills, flying orbs and banners, over the window.
		var o := _origin()
		var win := Rect2(o, Vector2(cell * 6.0, cell * 5.0))
		# Win amounts over their clusters, on small gold-ruled pills (they wait under a big win).
		var f: Font = UI.DISPLAY
		for lb in (_labels if _big_life <= 0.0 else []):
			var pos: Vector2 = lb[0]
			var t: String = lb[1]
			var al := clampf(float(lb[2]) / 0.4, 0.0, 1.0)
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			var pr2 := Rect2(pos - Vector2(w * 0.5 + 10.0, 17.0), Vector2(w + 20.0, 32.0))
			ci.draw_colored_polygon(UI.rounded_rect_poly(pr2, 14.0), Color(UI.INK, 0.85 * al))
			ci.draw_polyline(SlotsPage.SlotMachine.closed(UI.rounded_rect_poly(pr2, 14.0)), Color(UI.GOLD, 0.8 * al), 1.5, true)
			ci.draw_string(f, pos + Vector2(-w * 0.5 + 1.0, 9.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UI.INK, al))
			ci.draw_string(f, pos + Vector2(-w * 0.5, 8.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UI.GOLD, al))
		# Orbs flying up to the multiplier, with a short trail.
		for of in _orb_fly:
			var from: Vector2 = of[0]
			var to := Vector2(size.x * 0.5, -26.0) if not _desk else (_L["belly"] as Rect2).get_center()
			var k := _orb_k
			for tr in 3:
				var kk := maxf(0.0, k - 0.06 * float(tr + 1))
				var tp := from.lerp(to, kk * kk) + Vector2(0, -sin(kk * PI) * 30.0)
				ci.draw_circle(tp, cell * 0.2 * (1.0 - 0.4 * kk) * (1.0 - 0.25 * tr), Color(UI.RED, 0.25 - 0.07 * tr))
			var pp := from.lerp(to, k * k) + Vector2(0, -sin(k * PI) * 30.0)
			draw_symbol(ci, ForgeMath.ORB, int(of[1]), pp, cell * (1.0 - 0.4 * k), 1.0, 1.0)
		# Banners (never block taps: drawn, not a control). A computer's are signs (_paint_sign).
		if _desk:
			return
		if _banner_life > 0.0:
			var ba := clampf(_banner_life / 0.3, 0.0, 1.0)
			var br := Rect2(Vector2(win.position.x + 8.0, win.get_center().y - 46.0), Vector2(win.size.x - 16.0, 92.0))
			ci.draw_colored_polygon(UI.rounded_rect_poly(br, 14.0), Color(UI.INK, 0.9 * ba))
			_vg(ci, Rect2(br.position + Vector2(0, 4), Vector2(br.size.x, br.size.y * 0.45)), Color(UI.GOLD, 0.1 * ba), Color(UI.GOLD, 0.0))
			ci.draw_polyline(SlotsPage.SlotMachine.closed(UI.rounded_rect_poly(br, 14.0)), Color(UI.GOLD, ba), 2.0, true)
			ci.draw_string(f, Vector2(br.position.x + 2.0, br.position.y + 48.0), _banner, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 30, Color(UI.INK, ba))
			ci.draw_string(f, Vector2(br.position.x, br.position.y + 46.0), _banner, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 30, Color(UI.GOLD, ba))
			if _banner_sub != "":
				ci.draw_string(UI.SEMI, Vector2(br.position.x, br.position.y + 74.0), _banner_sub, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 15, Color(UI.TEXT, ba))
		if _big_life > 0.0:
			var ga := clampf(_big_life / 0.4, 0.0, 1.0)
			var gr2 := Rect2(Vector2(win.position.x - 4.0, win.get_center().y - 72.0), Vector2(win.size.x + 8.0, 144.0))
			var gc := gr2.get_center()
			if not Motion.reduced():
				for i in 14:
					var ang := _t * 0.7 + TAU * float(i) / 14.0
					ci.draw_colored_polygon(PackedVector2Array([gc, gc + Vector2(cos(ang), sin(ang)) * size.x * 0.75, gc + Vector2(cos(ang + 0.11), sin(ang + 0.11)) * size.x * 0.75]), Color(UI.GOLD, 0.07 * ga))
			ci.draw_colored_polygon(UI.rounded_rect_poly(gr2, 16.0), Color(UI.INK, 0.93 * ga))
			_vg(ci, Rect2(gr2.position + Vector2(0, 6), Vector2(gr2.size.x, gr2.size.y * 0.4)), Color(UI.GOLD, 0.12 * ga), Color(UI.GOLD, 0.0))
			ci.draw_polyline(SlotsPage.SlotMachine.closed(UI.rounded_rect_poly(gr2, 16.0)), Color(UI.GOLD, ga), 3.0, true)
			ci.draw_polyline(SlotsPage.SlotMachine.closed(UI.rounded_rect_poly(gr2.grow(-8.0), 11.0)), Color(UI.GOLD, 0.45 * ga), 1.2, true)
			ci.draw_string(f, Vector2(gr2.position.x + 2.0, gr2.position.y + 60.0), _big, HORIZONTAL_ALIGNMENT_CENTER, gr2.size.x, 40, Color(UI.INK, ga))
			ci.draw_string(f, Vector2(gr2.position.x, gr2.position.y + 58.0), _big, HORIZONTAL_ALIGNMENT_CENTER, gr2.size.x, 40, Color(UI.GOLD, ga))
			ci.draw_string(f, Vector2(gr2.position.x, gr2.position.y + 110.0), Game.money_short(_big_shown), HORIZONTAL_ALIGNMENT_CENTER, gr2.size.x, 38, Color(UI.TEXT, ga))


	static func draw_symbol(ci, sym: int, val: int, c: Vector2, s: float, alpha: float, k: float) -> void:
		## Every symbol drawn in code, centred on c, in a box of side s.
		var r := s * 0.38 * k
		if r <= 2.0:
			return   # (popping in or out: its small facets would be polygons that can't be filled)
		var A := func(col: Color) -> Color: return Color(col, col.a * alpha)
		match sym:
			0:   # teal shard: a hexagon gem
				_gem(ci, c, r, 6, PI / 6.0, A.call(UI.SLOT_COL["wild"]), alpha)
			1:   # amber shard: an octagon cushion
				_gem(ci, c, r * 0.95, 8, PI / 8.0, A.call(UI.SLOT_COL["bell"]), alpha)
			2:   # violet shard: a triangle, point down
				_gem(ci, c + Vector2(0, -r * 0.1), r * 1.08, 3, PI / 2.0, A.call(UI.SLOT_COL["scatter"]), alpha)
			3:   # ruby shard: a tall diamond
				var pts := PackedVector2Array([c + Vector2(0, -r * 1.05), c + Vector2(r * 0.78, 0), c + Vector2(0, r * 1.05), c + Vector2(-r * 0.78, 0)])
				ci.draw_colored_polygon(pts, A.call(UI.SLOT_COL["cherry"]))
				ci.draw_colored_polygon(PackedVector2Array([pts[0], pts[1], c]), A.call(Color(UI.TEXT, 0.25)))
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.45), c + Vector2(r * 0.34, 0), c + Vector2(0, r * 0.45), c + Vector2(-r * 0.34, 0)]), A.call(Color(UI.FLASH, 0.35)))
				ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), A.call(Color(UI.INK, 0.6)), 1.5, true)
			4:   # molten ingot: a glowing trapezoid bar
				var top := PackedVector2Array([c + Vector2(-r * 0.7, -r * 0.35), c + Vector2(r * 0.7, -r * 0.35), c + Vector2(r * 0.95, r * 0.05), c + Vector2(-r * 0.95, r * 0.05)])
				var front := PackedVector2Array([c + Vector2(-r * 0.95, r * 0.05), c + Vector2(r * 0.95, r * 0.05), c + Vector2(r * 0.95, r * 0.55), c + Vector2(-r * 0.95, r * 0.55)])
				var shf := PackedVector2Array()
				for p in front:
					shf.append(p + Vector2(r * 0.08, r * 0.12))
				ci.draw_colored_polygon(shf, A.call(Color(UI.INK, 0.5)))
				# Hot metal: bright on top, glowing red front darkening downward.
				ci.draw_polygon(front, PackedColorArray([A.call(UI.RED.lightened(0.1)), A.call(UI.RED.lightened(0.1)), A.call(UI.RED.darkened(0.35)), A.call(UI.RED.darkened(0.35))]))
				ci.draw_polygon(top, PackedColorArray([A.call(UI.FLASH), A.call(UI.FLASH), A.call(UI.FLASH.lerp(UI.RED, 0.35)), A.call(UI.FLASH.lerp(UI.RED, 0.35))]))
				ci.draw_line(c + Vector2(-r * 0.95, r * 0.05), c + Vector2(r * 0.95, r * 0.05), A.call(Color(UI.GOLD, 0.9)), 1.5)
				ci.draw_line(c + Vector2(-r * 0.6, r * 0.3), c + Vector2(r * 0.5, r * 0.3), A.call(Color(UI.GOLD, 0.8)), 2.0)
				ci.draw_line(c + Vector2(-r * 0.5, -r * 0.22), c + Vector2(r * 0.2, -r * 0.22), A.call(Color(UI.TEXT, 0.7)), 1.5)
			5:   # anvil
				var col: Color = A.call(UI.SUB)
				var head := PackedVector2Array([c + Vector2(-r * 1.0, -r * 0.45), c + Vector2(r * 0.75, -r * 0.45), c + Vector2(r * 1.05, -r * 0.6), c + Vector2(r * 0.9, -r * 0.2), c + Vector2(r * 0.35, -r * 0.05), c + Vector2(-r * 0.55, -r * 0.05)])
				var shh := PackedVector2Array()
				for p in head:
					shh.append(p + Vector2(r * 0.08, r * 0.12))
				ci.draw_colored_polygon(shh, A.call(Color(UI.INK, 0.5)))
				var hc := PackedColorArray()
				for p in head:
					hc.append(A.call(UI.SUB.lightened(0.25).lerp(UI.DIM, clampf((p.y - (c.y - r * 0.6)) / (r * 0.6), 0.0, 1.0))))
				ci.draw_polygon(head, hc)
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.3, -r * 0.05), c + Vector2(r * 0.3, -r * 0.05), c + Vector2(r * 0.22, r * 0.45), c + Vector2(-r * 0.22, r * 0.45)]), A.call(UI.DIM))
				var foot := PackedVector2Array([c + Vector2(-r * 0.7, r * 0.45), c + Vector2(r * 0.7, r * 0.45), c + Vector2(r * 0.8, r * 0.75), c + Vector2(-r * 0.8, r * 0.75)])
				ci.draw_polygon(foot, PackedColorArray([col, col, A.call(UI.DIM), A.call(UI.DIM)]))
				ci.draw_line(c + Vector2(-r * 0.95, -r * 0.45), c + Vector2(r * 0.7, -r * 0.45), A.call(UI.TEXT), 2.0)
				ci.draw_line(c + Vector2(-r * 0.55, r * 0.45), c + Vector2(r * 0.55, r * 0.45), A.call(Color(UI.TEXT, 0.5)), 1.0)
				ci.draw_circle(c + Vector2(r * 0.15, -r * 0.78), r * 0.16, A.call(Color(UI.RED, 0.3)))
				ci.draw_circle(c + Vector2(r * 0.15, -r * 0.78), r * 0.09, A.call(UI.FLASH))   # a spark
			6:   # sun key
				var g: Color = A.call(UI.GOLD)
				ci.draw_arc(c + Vector2(-r * 0.45, 0), r * 0.42, 0.0, TAU, 28, g, r * 0.2, true)
				ci.draw_circle(c + Vector2(-r * 0.45, 0), r * 0.16, A.call(UI.RED))
				ci.draw_rect(Rect2(c + Vector2(-r * 0.05, -r * 0.1), Vector2(r * 1.05, r * 0.2)), g)
				ci.draw_rect(Rect2(c + Vector2(r * 0.6, r * 0.08), Vector2(r * 0.14, r * 0.32)), g)
				ci.draw_rect(Rect2(c + Vector2(r * 0.85, r * 0.08), Vector2(r * 0.14, r * 0.22)), g)
			7:   # iron crown
				var cp := PackedVector2Array([c + Vector2(-r, r * 0.5), c + Vector2(-r, -r * 0.35), c + Vector2(-r * 0.5, r * 0.05), c + Vector2(0, -r * 0.7), c + Vector2(r * 0.5, r * 0.05), c + Vector2(r, -r * 0.35), c + Vector2(r, r * 0.5)])
				var shc := PackedVector2Array()
				var ccol := PackedColorArray()
				for p in cp:
					shc.append(p + Vector2(r * 0.08, r * 0.12))
					ccol.append(A.call(UI.SUB.lightened(0.3).lerp(UI.DIM, clampf((p.y - (c.y - r * 0.7)) / (r * 1.2), 0.0, 1.0))))
				ci.draw_colored_polygon(shc, A.call(Color(UI.INK, 0.5)))
				ci.draw_polygon(cp, ccol)
				var cl := cp.duplicate()
				cl.append(cp[0])
				ci.draw_polyline(cl, A.call(Color(UI.INK, 0.55)), 1.5, true)
				ci.draw_rect(Rect2(c + Vector2(-r, r * 0.35), Vector2(r * 2.0, r * 0.25)), A.call(UI.DIM))
				ci.draw_line(c + Vector2(-r, r * 0.35), c + Vector2(r, r * 0.35), A.call(Color(UI.TEXT, 0.45)), 1.0)
				for gx in [-0.5, 0.0, 0.5]:
					ci.draw_circle(c + Vector2(r * gx, r * 0.47), r * 0.09, A.call(UI.GOLD))
				ci.draw_circle(c + Vector2(0, -r * 0.7), r * 0.13, A.call(UI.RED))
			8:   # sun disc, the top symbol: amber, so red stays for multipliers
				var sun_c: Color = UI.GOLD.lerp(UI.RED, 0.4)
				for k2 in 12:
					var a := TAU * float(k2) / 12.0
					ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.82, c + Vector2(cos(a), sin(a)) * r * 1.08, A.call(UI.GOLD), 2.0, true)
				ci.draw_circle(c + Vector2(r * 0.06, r * 0.1), r * 0.8, A.call(Color(UI.INK, 0.5)))
				ci.draw_circle(c, r * 0.78, A.call(sun_c.darkened(0.3)))
				ci.draw_circle(c + Vector2(-r * 0.05, -r * 0.05), r * 0.68, A.call(sun_c))
				ci.draw_circle(c + Vector2(-r * 0.12, -r * 0.12), r * 0.42, A.call(sun_c.lightened(0.18)))
				ci.draw_arc(c, r * 0.78, 0.0, TAU, 36, A.call(UI.GOLD), 2.0, true)
				ci.draw_circle(c + Vector2(-r * 0.28, -r * 0.28), r * 0.12, A.call(Color(UI.FLASH, 0.8)))
			9:   # forge sigil (scatter): an eight point star in a ring
				ci.draw_circle(c, r * 1.02, A.call(UI.HAZE))
				ci.draw_arc(c, r * 1.0, 0.0, TAU, 40, A.call(UI.GOLD), 2.5, true)
				var star := PackedVector2Array()
				for k3 in 16:
					var a2 := TAU * float(k3) / 16.0 - PI / 2.0
					star.append(c + Vector2(cos(a2), sin(a2)) * r * (0.82 if k3 % 2 == 0 else 0.36))
				ci.draw_colored_polygon(star, A.call(UI.GOLD))
				ci.draw_circle(c, r * 0.24, A.call(UI.RED))
			10:  # sun orb with its multiplier: a glowing glass ball in a gold ring
				ci.draw_circle(c, r * 1.12, A.call(Color(UI.RED, 0.14)))
				ci.draw_circle(c, r * 1.0, A.call(Color(UI.RED, 0.22)))
				ci.draw_circle(c + Vector2(r * 0.06, r * 0.1), r * 0.88, A.call(Color(UI.INK, 0.5)))
				ci.draw_circle(c, r * 0.86, A.call(UI.RED.darkened(0.3)))
				ci.draw_circle(c + Vector2(-r * 0.05, -r * 0.06), r * 0.74, A.call(UI.RED))
				ci.draw_circle(c + Vector2(-r * 0.12, -r * 0.14), r * 0.5, A.call(UI.RED.lightened(0.2)))
				ci.draw_arc(c, r * 0.86, 0.0, TAU, 32, A.call(UI.GOLD), maxf(2.0, r * 0.08), true)
				ci.draw_arc(c, r * 0.78, PI * 1.05, PI * 1.6, 12, A.call(Color(UI.FLASH, 0.8)), maxf(1.5, r * 0.06), true)
				ci.draw_circle(c + Vector2(-r * 0.36, -r * 0.4), r * 0.1, A.call(Color(UI.FLASH, 0.9)))
				var f: Font = UI.DISPLAY
				var fs := int(maxf(10.0, r * (0.8 if val < 100 else 0.62)))
				var t := "×%d" % val
				var tp := c + Vector2(-r * 1.2, fs * 0.36)
				for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1.5)]:
					ci.draw_string(f, tp + d * maxf(1.0, r * 0.04), t, HORIZONTAL_ALIGNMENT_CENTER, r * 2.4, fs, A.call(Color(UI.INK, 0.85)))
				ci.draw_string(f, tp, t, HORIZONTAL_ALIGNMENT_CENTER, r * 2.4, fs, A.call(UI.TEXT))

	static func _gem(ci, c: Vector2, r: float, n: int, rot: float, col: Color, alpha: float) -> void:
		## A faceted gem: the shape, a lit upper half, an inner table, an edge.
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in n:
			var a := rot + TAU * float(i) / float(n)
			outer.append(c + Vector2(cos(a), sin(a)) * r)
			inner.append(c + Vector2(cos(a), sin(a)) * r * 0.5)
		var shp := PackedVector2Array()
		for p in outer:
			shp.append(p + Vector2(r * 0.07, r * 0.11))
		ci.draw_colored_polygon(shp, Color(UI.INK, 0.45 * alpha))
		ci.draw_colored_polygon(outer, col)
		for i in n:
			var j := (i + 1) % n
			var mid_a := rot + TAU * (float(i) + 0.5) / float(n)
			var lit := sin(mid_a) < 0.0   # facets facing up catch the light
			var side := cos(mid_a) < 0.0   # and the left ones a little more
			ci.draw_colored_polygon(PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]), Color(UI.TEXT, (0.3 if side else 0.2) * alpha) if lit else Color(UI.INK, (0.22 if side else 0.34) * alpha))
		ci.draw_colored_polygon(inner, Color(UI.TEXT, 0.18 * alpha))
		for i in n:
			ci.draw_line(outer[i], inner[i], Color(UI.INK, 0.3 * alpha), 1.0, true)   # the facet edges
		var inl := inner.duplicate()
		inl.append(inner[0])
		ci.draw_polyline(inl, Color(UI.TEXT, 0.35 * alpha), 1.0, true)
		var edge := outer.duplicate()
		edge.append(outer[0])
		ci.draw_polyline(edge, Color(UI.INK, 0.55 * alpha), 1.5, true)
		# A star of light on the top facet.
		var sp := c + Vector2(-r * 0.28, -r * 0.32)
		var sz := r * 0.22
		ci.draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -sz), sp + Vector2(sz * 0.25, 0), sp + Vector2(0, sz), sp + Vector2(-sz * 0.25, 0)]), Color(UI.FLASH, 0.75 * alpha))
		ci.draw_colored_polygon(PackedVector2Array([sp + Vector2(-sz, 0), sp + Vector2(0, -sz * 0.25), sp + Vector2(sz, 0), sp + Vector2(0, sz * 0.25)]), Color(UI.FLASH, 0.75 * alpha))
