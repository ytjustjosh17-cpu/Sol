class_name SlotsPage
extends CasinoGame
static var _DESK: bool = OS.has_feature("desktop") or OS.get_cmdline_user_args().has("--desktop") or WebHost.wide()   # PC: animate every frame
## One slot machine (theme: classic, neon or vault). 5 reels, 3 rows, 20
## lines. Each spin is settled first (stake taken, result worked out by
## SlotMath, win paid and saved), then the reels play it out, so closing the
## app mid-spin can never undo a loss. The chips shown lag the real chips
## until the reels stop, like a real machine.
##
## Extras: slam stop (tap Spin while spinning), win lines shown one by one,
## free spins (3+ scatters, can retrigger, kept if the app closes), a bonus
## buy, autospin (10, 25, 50 or until free spins), and a paytable. Each
## machine's free spins pay its own way (SlotMath.free_mult_text): Classic
## x2, Neon Reef tumbles with a multiplier meter that carries through the
## feature, Iron Vault wilds that stick with a multiplier. The feature's state
## (math.fs) is saved with the spins left.

const MEGA_X := 50.0            # a win this many times the bet is a MEGA WIN
const BIG_WIN_X := 20.0
const SLAM_HOLD_MS := 250      # after a spin starts, taps this soon are the same tap (not a slam)

var theme_id := "classic"
var math: SlotMath
var _ladder: Array = []         # line bets allowed now
var _bet_i := 0
var _machine: SlotMachine
var _bet: BetBar
var _spin_b: Button
var _auto_b: Button
var _bonus_b: Button
var _shown_chips := 0.0         # what the status row shows (lags while reels spin)
var _busy := false              # reels moving or a result still playing out
var _free_left := 0
var _free_won := 0.0
var _free_jp := 0.0   # jackpots won inside these free spins (in the pay-out line)
var _free_line := 0.0
var _free_cost := 0.0   # what a bought feature cost (0 when spins were won): its spins must beat it to be a "win"
var _free_n := SlotMath.FREE_SPINS   # how many spins a bought feature gave (its price is spread over them)
var _reveal := false   # the reels are landing a bought feature's scatters
var _last: Dictionary = {}      # last result, for tests
var _spin_auto := false   # the spin on the reels is one of autospin's
var _spin_line := 0.0   # the line bet of the paid spin on the reels
var _stop_frame := -1           # the frame a reel last clunked to a stop


func _init(t := "classic") -> void:
	theme_id = t if SlotMath.THEMES.has(t) else "classic"
	super(String(SlotMath.THEMES[theme_id]["name"]), true)


func build_game() -> void:
	math = SlotMath.new(theme_id)
	_machine = SlotMachine.new(theme_id)
	_machine.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_machine.reels_stopped.connect(_on_stopped)
	_machine.reel_landed.connect(func(_i: int):
		# One clunk a frame: a slam lands all five reels at once.
		var fr := Engine.get_process_frames()
		if fr != _stop_frame:
			_stop_frame = fr
			Kit.sound("reel_stop")
		Kit.haptic("selection"))
	area.add_child(_machine)
	# Dock: the bet (total, with the line bet under it), Auto and Bonus, SPIN.
	_bet = BetBar.new()
	_bet.external = true
	_bet.stepped.connect(_step_bet)
	_bet.maxed.connect(func():
		if _busy or _free_left > 0:
			return
		# Max: the biggest bet whose big win (Data.AUTO_STOP_HUGE_X) is paid in full.
		_bet_i = _ladder_at(minf(CasinoGame.full_pay_bet(full_pay_x()), Game.chips()))
		CasinoGame.save_bet(game_id(), line_bet())
		Kit.toast("Max bet: %s" % Game.money_short(total_bet()))
		_refresh_bet())
	_bet.type_pressed.connect(func():
		if _busy or _free_left > 0:
			return
		CasinoGame.bet_entry(total_bet(), math.total_bet(float(_ladder[0])), full_pay_x(), func(v: float):
			# Slot bets go in steps: the nearest step at or under what was typed.
			_bet_i = _ladder_at(v)
			CasinoGame.save_bet(game_id(), line_bet())
			if absf(total_bet() - v) > 0.005:
				Kit.toast("Bet rounded to %s" % Game.money_short(total_bet()))
			_refresh_bet()))
	_machine.speed = CasinoGame.QUICK_SPEED if CasinoGame.quick_on() else 1.0
	# The one slot bar (CasinoGame.slot_bar, the same on every machine):
	# chips and win, the bet beside the Bonus buy box, then Auto, Spin, Quick.
	_auto_b = quiet("Auto", _on_auto)
	_auto_b.set_meta("auto", true)   # A on a computer
	_bonus_b = bonus_button(_on_bonus)
	_spin_b = primary("Spin", _on_spin_pressed)
	_spin_b.add_theme_font_size_override("font_size", GO_FS)
	var qb := quick_button(func(): _machine.speed = CasinoGame.QUICK_SPEED if CasinoGame.quick_on() else 1.0)
	slot_bar(_bet, _bonus_b, _auto_b, _spin_b, qb)
	_shown_chips = Game.chips()
	_build_ladder()
	_bet_i = _default_bet()
	_resume_free()


func show_info() -> void:
	_show_paytable()


func info_content() -> Control:
	## Nothing in a computer's rail: the rules and pays are in the Rules sheet.
	return super()


func layout_compact(on: bool) -> void:
	## A short phone: shorter reels (they fill what is left of the page).
	if _machine != null and not Kit.desktop:
		_machine.custom_minimum_size.y = 190.0 if on else 250.0


func desk_board_max() -> Vector2:
	## A computer: the cabinet stands in its own room across the whole stage.
	return Vector2(8192, 8192)


func full_pay_x() -> float:
	return Data.AUTO_STOP_HUGE_X   # a mega win


func _ladder_at(total: float) -> int:
	## The biggest step whose total bet is at most total (the smallest if none).
	var i := 0
	for k in range(_ladder.size()):
		if math.total_bet(float(_ladder[k])) <= total + 0.001:
			i = k
	return i


func auto_spin() -> bool:
	return spin()


func is_busy() -> bool:
	return _busy


# ---- bets -------------------------------------------------------------------

func _build_ladder() -> void:
	## Line bets in 1-2-5 steps; the total (x20 lines) never passes the max bet.
	_ladder = bet_ladder(math.total_bet)
	_bet_i = clampi(_bet_i, 0, _ladder.size() - 1)


func go_word() -> String:
	return "spin"


func game_id() -> String:
	return theme_id


func _default_bet() -> int:
	## The line bet you used last time on this machine, if the table still
	## allows it; else about 1% of your chips, within the limits.
	return ladder_start(_ladder, game_id(), math.total_bet, full_pay_x())


func line_bet() -> float:
	return float(_ladder[_bet_i])


func total_bet() -> float:
	return math.total_bet(line_bet())


func _step_bet(d: int) -> void:
	if _busy or _free_left > 0:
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
	CasinoGame.save_bet(game_id(), line_bet())
	_refresh_bet()


func _refresh_bet() -> void:
	var lb := line_bet() if _free_left <= 0 else _free_line
	var cn := CasinoGame.cap_note(math.total_bet(lb), full_pay_x())
	_bet.show_text(Game.money_short(math.total_bet(lb)), cn if cn != "" else ("%d × %d grid" % [math.reels, math.rows] if math.cluster else "%s a line" % Game.money_short(lb)), cn != "")
	_machine.set_bet(Game.money_short(math.total_bet(lb)))
	set_bonus_price(_bonus_b, math.bonus_buy_cost(line_bet()), math.bonus_buy_cost_mult())
	_bonus_b.tooltip_text = "Buy %d or more free spins for %s" % [SlotMath.FREE_SPINS, Game.money_short(math.bonus_buy_cost(line_bet()))] if Kit.desktop else ""


func refresh() -> void:
	if _spin_b == null:
		return
	_drop_gone_free()
	var keep := line_bet() if not _ladder.is_empty() else 0.0
	# (1.11.x fix) Not while a round or autospin runs: the chips are down by
	# the stake then, and a ladder built from them cut your bet mid-autospin.
	# r14: nor while the stake is being taken (a bet over half your chips was
	# paid in full and played smaller).
	if not (_busy or auto_on or Game.taking_bet()):
		_build_ladder()
		# Income moved the limit: keep the same bet if still allowed.
		var idx := _ladder.find(keep)
		if idx >= 0:
			_bet_i = idx
	if not _busy:
		_shown_chips = Game.chips()
		status.set_chips(_shown_chips)
	_refresh_bet()
	_update_buttons()


func _update_buttons() -> void:
	if _spin_b == null:
		return
	if _free_left > 0:
		_spin_b.text = "Free · %d" % _free_left
	elif _busy or auto_on:
		_spin_b.text = "Stop"   # slam the reels (or end autospin)
	else:
		_spin_b.text = "Spin"
	set_go(_spin_b, _busy or _free_left > 0 or auto_on or Game.chips() >= total_bet())
	_auto_b.text = (str(auto_left) if auto_left > 0 else "On") if auto_on else "Auto"   # spins left while it runs
	UI.paint(_auto_b, UI.RAISED, UI.GOLD if auto_on else UI.TEXT, rad(24))
	var idle := not _busy and _free_left <= 0
	_bet.locked = not idle
	_bonus_b.modulate.a = 1.0 if idle else 0.4
	_auto_b.modulate.a = 1.0 if (_free_left <= 0 or auto_on) else 0.4


# ---- spinning -----------------------------------------------------------------

func _on_spin_pressed() -> void:
	if auto_on:
		stop_auto()         # STOP while autospin runs ends autospin (the reels finish)
		hold_taps()         # STOP becomes SPIN: a double tap doesn't spin again
		return
	if _busy:
		_machine.slam()     # tap again to stop the reels at once
		return
	if spin():
		hold_taps(SLAM_HOLD_MS)   # a double tap starts one spin, it doesn't slam it too


func spin() -> bool:
	## One paid spin (or the next free spin). Returns false if it couldn't start.
	if _busy:
		return false
	_drop_gone_free()
	if _free_left > 0:
		_free_spin()
		return true
	var line := line_bet()   # read once: the bet paid is the bet played
	var tb := math.total_bet(line)
	if Game.chips() < tb - 0.001:
		# Out of chips (checked first: past your chips is also past the limit).
		var was_auto := auto_on
		stop_auto()
		Motion.shake(_spin_b)
		Kit.toast("Autospin stopped: out of chips" if was_auto else "Not enough chips · buy more in the casino")
		offer_chips(was_auto)
		return false
	var before := Game.chips()
	if not Game.casino_stake(tb):
		Motion.shake(_spin_b)
		Kit.toast("That bet isn't allowed")
		return false
	_spin_auto = auto_on
	if auto_on:
		auto_bet += tb
	# Settled now (saved), shown after.
	_spin_line = line
	var res := math.spin(_spin_line, false)
	# Free spins won here go to disk now, not when the reels stop: leaving
	# the machine (or closing the app) mid-spin can't lose them.
	var awarded := int(res["free_spins_awarded"])
	if awarded > 0:
		_keep_free({"left": awarded, "line": line, "won": 0.0, "jp": 0.0, "cost": 0.0, "n": _free_n}, float(res["total"]) <= 0.0)
	var paid := Game.casino_pay(float(res["total"]), true, tb) if float(res["total"]) > 0.0 else 0.0
	res["paid"] = paid
	_shown_chips = before - tb
	_play(res)
	return true


func _free_stake() -> float:
	## What a free spin counts as staked, so the round's limit cuts only its
	## winnings: its own bet, or what a bought bonus hasn't won back yet.
	return maxf(math.total_bet(_free_line), _free_cost - _free_won)


func _free_spin() -> void:
	if _free_left <= 0:
		return   # r12: the wait after coming back played one more after yours had used the last
	_free_left -= 1
	Game._guard_strict()   # r14: no older copy brings this spin back
	_spin_auto = false
	var res := math.spin(_free_line, true)
	# The count (with any spins just won) and the total go to disk with the
	# payout (casino_pay saves; a spin that pays nothing is saved here).
	var cost := _free_stake()
	var due := Game.casino_net(float(res["total"]), cost) if float(res["total"]) > 0.0 else 0.0
	_keep_free({"left": _free_left + int(res["free_spins_awarded"]), "line": _free_line, "won": _free_won + due, "jp": _free_jp, "cost": _free_cost, "n": _free_n}, due <= 0.0)
	# Every free spin is part of the jackpot game (1.11.x: bought ones too,
	# their buy rolled for the pot): wins pay its share.
	var paid := Game.casino_pay(float(res["total"]), true, cost) if float(res["total"]) > 0.0 else 0.0
	res["paid"] = paid
	_free_won += paid
	_play(res)


func _play(res: Dictionary) -> void:
	_last = res
	_busy = true
	hide_bonus_summary()
	hide_free_card()
	if bool(res.get("free", false)):
		status.count_total(_free_won - float(res.get("paid", 0.0)), _free_won - float(res.get("paid", 0.0)), "Free spins total")   # the total so far stays up while the reels turn
	else:
		status.clear_win()
		_machine.total.stop()   # a paid spin: the last feature's total goes
	status.set_chips(_shown_chips)
	_update_buttons()
	_machine.spin_to(res)


func _on_stopped() -> void:
	if _reveal:
		_reveal = false
		_after_reveal()
		return
	var res := _last
	var paid := float(res.get("paid", 0.0))
	var tb := float(res.get("total_bet", total_bet()))
	# In a bought feature each free spin carries its share of the price, so a
	# small win there is not dressed up as a big one.
	var st_eff := tb
	if bool(res.get("free", false)) and _free_cost > 0.0:
		st_eff = _free_cost / float(maxi(_free_n, 1))
	var x := paid / maxf(tb, 0.0001)
	# The page's own win sounds (win_fx keeps the jackpot's): a big win rings
	# out with coins and confetti, a real win chimes, a part refund clinks.
	# A free spin isn't its own line in "This visit": the feature is one pay-out line.
	note_rounds = not bool(res.get("free", false))
	win_fx(paid, st_eff, INF, _machine.get_global_rect().get_center())
	note_rounds = true
	if bool(res.get("free", false)):
		_free_jp += last_jp
		if last_jp > 0.0:
			_save_free()
		# Free spins: the status row keeps the running total, this spin's
		# win counting up into it (_free_won already holds it: paid first),
		# and so does the big total across the top of the machine.
		status.count_total(_free_won - paid, _free_won, "Free spins total")
		_machine.total.count(_free_won - paid, _free_won)
	var real := CasinoGame.is_real_win(paid, st_eff)
	# A bought feature that hasn't won its price back gets no big-win show (it
	# may end at a loss). The running total only grows, so once past, it stays.
	var behind := bool(res.get("free", false)) and _free_cost > 0.0 and _free_won <= _free_cost
	var huge := real and paid >= st_eff * BIG_WIN_X and not behind
	if huge:
		Kit.sound("win_big")
		Kit.sound("coin")
		if not Motion.reduced():
			get_tree().root.get_node("Kit").add_child(Confetti.new(_machine.get_global_rect().get_center(), 60))
	elif real:
		Kit.sound("win_small")
	elif paid > 0.0:
		Kit.sound("coin")
	if paid > 0.0:
		_machine.celebrate(paid, huge)
	if not behind and CasinoGame.big_tier(paid, st_eff, tb, BIG_WIN_X):
		_machine.banner("MEGA WIN" if x >= MEGA_X else "BIG WIN", Game.money_short(paid), 2.2, true)
	var to := Game.chips()
	status.tween_chips(_shown_chips, to)
	_shown_chips = to
	var awarded := int(res.get("free_spins_awarded", 0))
	var wait := 0.25
	if paid > 0.0:
		wait = 1.1 if _machine.win_count() > 0 else 0.6
	if awarded > 0:
		var was_free := bool(res.get("free", false))
		if not was_free:
			_free_line = _spin_line   # the bet that won them, not one picked since
			_free_won = 0.0
			_free_jp = 0.0
			_free_cost = 0.0   # won, not bought
			_machine.total.count(0.0, 0.0)
		_free_left += awarded
		_save_free()
		Kit.sound("sun")
		Kit.haptic("success")
		if was_free:
			_machine.banner("+%d FREE SPINS" % awarded, math.free_mult_text(), 1.8)
		else:
			_machine.sync_free(math.fs)   # a fresh feature: the meter at ×1, no sticky wilds
			bonus_intro(_machine, _feature_words(), awarded)
		wait = maxf(wait, 1.9)
	elif bool(res.get("free", false)) and _free_left <= 0:
		# The feature is over: what it paid, and how many bets that is.
		var fb := math.total_bet(_free_line)
		var won := _free_cost <= 0.0 or _free_won > _free_cost
		bonus_summary(_machine, "%s · free spins" % String(SlotMath.THEMES[theme_id]["name"]) if won else String(SlotMath.THEMES[theme_id]["name"]), _free_won, fb, _free_cost)
		# "This visit": the whole feature as one line, what its spins really paid.
		note_line("Bonus pay-out" if _free_cost > 0.0 else "Free spins pay-out", _free_won + _free_jp)
		status.win_c.text = "Free spins won"   # the total stays (its count-up runs on)
		_clear_free()
		wait = maxf(wait, 2.0)
	# Autospin landed free spins: they wait for the card's button (or Spin).
	var from_auto := auto_on and awarded > 0 and not bool(res.get("free", false))
	if auto_on and _spin_auto:
		auto_won += paid + last_jp
	if auto_on:
		# Small and normal wins play on; free spins or a big win stop it.
		var why := CasinoGame.auto_stop_reason(auto_left, x, awarded > 0, last_jp > 0.0)
		if why != "":
			stop_auto()
			if not from_auto:   # (free spins: the card says it)
				Kit.toast("Autospin stopped: " + why)
	# The machine's own limit really cut this spin: say so (Sun Forge does).
	if bool(res.get("capped", false)) and paid > 0.0 and not Game.casino_capped:
		Kit.toast("Max win reached: %s× the bet" % Game.group(int(SlotMath.MAX_WIN_X)))
	_machine.set_free(_free_left, _free_won)
	var gap := Motion.d(CasinoGame.quick_t(wait)) if paid > 0.0 or awarded > 0 else 0.05
	if _free_left > 0:
		gap = CasinoGame.auto_gap(gap)   # Less motion: free spins don't flash past either
	await get_tree().create_timer(gap).timeout
	if not is_inside_tree():
		return
	_busy = false
	_update_buttons()
	_refresh_bet()
	if _free_left > 0:
		if from_auto:
			auto_free_card(_machine, func():
				if not _busy and _free_left > 0 and is_inside_tree():
					_free_spin())
		elif is_visible_in_tree():
			_free_spin()
		return
	if auto_on:
		if auto_left > 0 and (_spin_auto or bool(res.get("free", false))):
			auto_left -= 1
		if auto_left == 0:
			stop_auto()
		elif is_visible_in_tree():
			await get_tree().create_timer(CasinoGame.auto_gap(Motion.d(CasinoGame.quick_t(0.3)))).timeout
			if auto_on and not _busy and is_inside_tree():
				if not spin():
					stop_auto()
	_update_buttons()


# ---- free spins kept on disk ----------------------------------------------------

func _save_free() -> void:
	## Free spins survive closing the app (they were paid for or won), with
	## the feature's state: the meter (Neon Reef) or the sticky wilds (Iron Vault).
	_keep_free({"left": _free_left, "line": _free_line, "won": _free_won, "jp": _free_jp, "cost": _free_cost, "n": _free_n})


func _keep_free(rec: Dictionary, save := true) -> void:
	## Game.ui["slots_free"] holds one machine's feature; another machine's
	## waiting spins move under its "held" (by machine), never written over.
	rec["theme"] = theme_id
	rec["run"] = Game.rebirths()
	rec["fs"] = math.free_state()
	var top: Dictionary = Game.ui.get("slots_free", {})
	var held: Dictionary = top.get("held", {})
	if not top.is_empty() and String(top.get("theme", "")) != theme_id and int(top.get("left", 0)) > 0:
		var other := top.duplicate()
		other.erase("held")
		held[String(top["theme"])] = other
	held.erase(theme_id)
	if not held.is_empty():
		rec["held"] = held
	Game.ui["slots_free"] = rec
	if save:
		Game.save_game()


func _saved_free() -> Dictionary:
	## This machine's feature on disk ({} when none).
	var top: Dictionary = Game.ui.get("slots_free", {})
	if String(top.get("theme", "")) == theme_id:
		return top
	return (top.get("held", {}) as Dictionary).get(theme_id, {})


func _forget_free() -> void:
	var top: Dictionary = Game.ui.get("slots_free", {})
	var held: Dictionary = top.get("held", {})
	if String(top.get("theme", "")) != theme_id:
		held.erase(theme_id)
		return
	Game.ui.erase("slots_free")
	if held.is_empty():
		return
	# A waiting one comes to the top, so the lobby still names it.
	var next: String = held.keys()[0]
	var rec: Dictionary = held[next]
	held.erase(next)
	if not held.is_empty():
		rec["held"] = held
	Game.ui["slots_free"] = rec


func _reset_free() -> void:
	_free_left = 0
	_free_cost = 0.0
	math.free_begin()
	_machine.sync_free(math.fs)   # the sticky wilds go, the meter back to ×1


func _clear_free() -> void:
	_reset_free()
	_forget_free()
	Game.save_game()


func _drop_gone_free() -> void:
	## A rebirth or the end of a Casino night takes the saved feature; a
	## machine still open behind another section (a computer) drops it too.
	if _free_left <= 0 or _busy or not _saved_free().is_empty():
		return
	_reset_free()
	_machine.set_free(0, 0.0)
	_machine.total.stop()
	hide_free_card()
	_update_buttons()


func _feature_words() -> String:
	## The intro's small caps line: the machine and how its free spins pay,
	## or just the rule when both don't fit the panel.
	var rule := math.free_mult_text()
	var both := "%s · %s" % [String(SlotMath.THEMES[theme_id]["name"]), rule]
	var room := minf(_machine.size.x * 0.88, 420.0) - 24.0
	if UI.SEMI.get_string_size(both.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.FS_CAPTION).x <= room:
		return both
	return rule


func _resume_free() -> void:
	var f := _saved_free()
	if f.is_empty():
		return
	if int(f.get("run", 0)) != Game.rebirths():
		_forget_free()   # from a run before a rebirth: gone
		return
	_free_left = int(f.get("left", 0))
	_free_line = float(f.get("line", 0.0))
	_free_won = float(f.get("won", 0.0))
	_free_jp = float(f.get("jp", 0.0))
	_free_cost = float(f.get("cost", 0.0))
	_free_n = int(f.get("n", SlotMath.FREE_SPINS))
	if _free_left <= 0:
		_forget_free()
		return
	# The feature's meter or sticky wilds (an older save has none: a fresh start).
	var fsd = f.get("fs", {})
	math.set_free_state(fsd if fsd is Dictionary else {})
	_machine.sync_free(math.fs)
	_machine.set_free(_free_left, _free_won)
	_machine.total.count(_free_won, _free_won)
	await get_tree().create_timer(0.8).timeout
	if is_inside_tree() and not _busy:
		_machine.banner("FREE SPINS", "%d left" % _free_left, 1.4)
		await get_tree().create_timer(Motion.d(1.2)).timeout
		if is_inside_tree() and not _busy and is_visible_in_tree():
			_free_spin()


# ---- autospin, bonus buy, paytable ---------------------------------------------

func _on_auto() -> void:
	if taps_held():
		return   # the second tap of a double tap on STOP or Auto
	if auto_on:
		stop_auto()
		hold_taps()   # "On" becomes Auto: a double tap doesn't open the sheet again
		return
	if _free_left > 0:
		Motion.shake(_auto_b)   # free spins play by themselves
		return
	Kit.tick()
	var acts: Array = []
	for n in [10, 25, 50]:
		var nn: int = n
		acts.append({"text": "%d spins" % nn, "style": "secondary", "call": func(): _start_auto(nn)})
	acts.append({"text": "Until free spins (or a %d× win)" % int(Data.AUTO_STOP_HUGE_X), "style": "secondary", "call": func(): _start_auto(CasinoGame.AUTO_TILL_FREE)})
	acts.append({"text": "Close", "style": "plain"})
	Kit.sheet("Autospin", CasinoGame.auto_sheet_text(total_bet()), acts)


func _on_bonus() -> void:
	if _busy or _free_left > 0:
		Motion.shake(_bonus_b)   # faded while a spin or free spins run, like the bet
		return
	stop_auto()   # nothing spins behind the card
	Kit.tick()
	var totals: Array = _ladder.map(func(l): return math.total_bet(float(l)))
	bonus_sheet(SlotMath.BUY_SPINS, math.free_mult_text() + ".", "3 scatters win +%d spins" % SlotMath.FREE_SPINS,
		math.bonus_buy_cost_mult(), total_bet(), totals, func(tb: float): buy_bonus(tb / float(SlotMath.LINES)))


func jackpot_stake() -> float:
	return total_bet()


func jackpot_extra() -> String:
	return "A bonus buy plays for it like a spin of its price."


func buy_bonus(line := -1.0) -> bool:
	## Free spins at this line bet (the Bonus card's pick; your spin bet by
	## default). The price plays for the jackpot like a spin (rolled and fed
	## by casino_stake); how many spins it gives is decided now and saved.
	## The reels then spin and land the scatters, and the spins start.
	var lb := line if line > 0.0 else line_bet()
	var cost := math.bonus_buy_cost(lb)
	var before := Game.chips()
	if _busy or _free_left > 0 or not Game.casino_stake(cost, math.bonus_buy_cost_mult() * (1.0 + 1e-9)):
		Kit.haptic("error")
		Kit.toast("Can't buy the bonus now")
		return false
	var pick := Game.bonus_buy_pick()
	_shown_chips = before - cost
	status.set_chips(_shown_chips)
	status.clear_win()
	note_line("Bonus", -cost)   # "This visit": the price, then one pay-out line at the end
	_free_line = lb
	_free_won = 0.0
	_free_jp = 0.0
	_free_cost = cost
	_free_n = int(SlotMath.BUY_SPINS[pick])
	_free_left = _free_n
	_machine.total.count(0.0, 0.0)
	math.free_begin()   # a fresh feature (a won one starts inside the maths)
	_save_free()      # the spins are on disk before the reels move
	_busy = true
	_reveal = true
	hide_bonus_summary()
	_update_buttons()
	_last = {"free": false, "paid": 0.0}
	_machine.spin_to(math.trigger_result(lb, 3 + pick))   # STOP lands them at once
	return true


func _after_reveal() -> void:
	## The scatters are down: a jackpot the buy won, then the intro, then the spins.
	Kit.sound("sun")
	Kit.haptic("success")
	var jp := Game.settle_jackpot()
	if jp > 0.0:
		_free_jp += jp
		_save_free()
		jackpot_fx(jp)
		_shown_chips = Game.chips()
		status.set_chips(_shown_chips)
	_machine.sync_free(math.fs)
	_machine.set_free(_free_left, 0.0)
	bonus_intro(_machine, _feature_words(), _free_n)
	await get_tree().create_timer(Motion.d(1.5 + (3.6 if jp > 0.0 else 0.0))).timeout   # (the jackpot show first)
	if not is_inside_tree():
		return
	_busy = false
	if _free_left > 0 and is_visible_in_tree():
		_free_spin()
	else:
		_update_buttons()


func _show_paytable() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var free_line := "3 FREE stars (scatters), anywhere: %d free spins. %s." % [SlotMath.FREE_SPINS, math.free_mult_text()]
	var extra := ""
	if math.cluster and math.tumble:
		box.add_child(how_to(["%d × %d grid. %d or more matching symbols touching win (wild joins any group)." % [math.reels, math.rows, SlotMath.CLUSTER_MIN],
			"Winners vanish and new symbols drop in. Each tumble win adds %s to the multiplier." % SlotMachine.x_text(SlotMath.METER_STEP), free_line]))
		extra = "The multiplier goes up to %s. A paid spin starts at ×1; in free spins it carries on from spin to spin." % SlotMachine.x_text(SlotMath.METER_MAX)
	elif math.cluster:
		box.add_child(how_to(["%d × %d grid. %d or more matching symbols touching win." % [math.reels, math.rows, SlotMath.CLUSTER_MIN], "Wild joins any group.", free_line]))
	else:
		box.add_child(how_to(["%d lines, left to right." % SlotMath.LINES, "Wild = any symbol except the FREE star.", free_line]))
	if math.sticky:
		var xs := ""
		for i in SlotMath.STICKY_X.size():
			xs += ("" if i == 0 else (" or " if i == SlotMath.STICKY_X.size() - 1 else ", ")) + "×%d" % int(SlotMath.STICKY_X[i])
		extra = "In free spins each wild that lands gets %s and stays put until they end. A line pays times its wilds' multipliers added up." % xs
	box.add_child(how_to([String(SlotMath.THEMES[theme_id]["swings"])]))
	for sym in ["sun", "wild", "crown", "bar", "seven", "bell", "cherry", "lemon"]:
		box.add_child(_pay_row(sym, pay_text(sym)))
	box.add_child(_pay_row("scatter", pay_text("scatter")))
	box.add_child(details(details_text((extra + " " if extra != "" else "") + "One spin pays at most %s× the bet. Free spins can come again. Bonus buy: %s× the bet for %s free spins." % [Game.group(int(SlotMath.MAX_WIN_X)), _mult_text(math.bonus_buy_cost_mult()), spins_text(SlotMath.BUY_SPINS)])))
	box.add_child(jackpot_note())
	var acts: Array = [] if math.cluster else [{"text": "See the %d lines" % SlotMath.LINES, "style": "secondary", "keep_open": false, "call": _show_lines}]
	acts.append({"text": "Close", "style": "plain"})
	Kit.sheet("Paytable", "", acts, true, box)


func pay_text(sym: String) -> String:
	## A symbol's pays in chips at the current bet, as they are really paid
	## (Game.casino_net: after the jackpot's share, within the round cap).
	var pt := math.paytable()
	var lb := line_bet() if _free_left <= 0 else _free_line
	var p: Array = pt[sym]
	if math.cluster and sym != "scatter":
		# Clusters pay on the whole bet: 5, 8, 12 and 15 or more touching.
		var tb := math.total_bet(lb)
		return "5 %s · 8 %s · 12 %s · 15+ %s" % [Game.money_short(Game.casino_net(float(p[0]) * tb, tb)), Game.money_short(Game.casino_net(float(p[1]) * tb, tb)), Game.money_short(Game.casino_net(float(p[2]) * tb, tb)), Game.money_short(Game.casino_net(float(p[3]) * tb, tb))]
	var per := math.total_bet(lb) if sym == "scatter" else lb   # scatters pay on the whole bet
	var t := "5 %s · 4 %s · 3 %s" % [Game.money_short(Game.casino_net(float(p[2]) * per, math.total_bet(lb))), Game.money_short(Game.casino_net(float(p[1]) * per, math.total_bet(lb))), Game.money_short(Game.casino_net(float(p[0]) * per, math.total_bet(lb)))]
	return ("Anywhere: " + t + " + free spins") if sym == "scatter" else t


func _pay_row(sym: String, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var ic := SymbolIcon.new(sym)
	ic.custom_minimum_size = Vector2(36, 36)
	h.add_child(ic)
	var l := UI.label(text, UI.FS_CAPTION, UI.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # the scatter's row wraps, never runs off the sheet
	l.custom_minimum_size.x = minf(200.0, info_w() - 46.0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


func _show_lines() -> void:
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	for i in range(SlotMath.LINES):
		var d := LineDiagram.new(i)
		d.custom_minimum_size = Vector2(62, 44)
		g.add_child(d)
	Kit.sheet("The %d lines" % SlotMath.LINES, "", [{"text": "Close", "style": "plain"}], true, g)


# ===================================================================================

class SymbolIcon extends Control:
	## One reel symbol, drawn in code to fill its box.
	var sym := "sun"

	func _init(s := "sun") -> void:
		sym = s
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		SlotMachine.draw_symbol(self, sym, Rect2(Vector2.ZERO, size), 1.0)


class LineDiagram extends Control:
	## A tiny 5 x 3 grid with one payline drawn through it.
	var line := 0

	func _init(i := 0) -> void:
		line = i
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.INK)
		var cw := size.x / 5.0
		var ch := size.y / 3.0
		var pts := PackedVector2Array()
		var rows: Array = SlotMath.PAYLINES[line]
		for r in 5:
			for row in 3:
				var on := int(rows[r]) == row
				draw_rect(Rect2(Vector2(r * cw + 1, row * ch + 1), Vector2(cw - 2, ch - 2)), UI.GOLD if on else UI.WINDOW)
			pts.append(Vector2(r * cw + cw * 0.5, int(rows[r]) * ch + ch * 0.5))
		draw_polyline(pts, UI.RED, 1.5, true)
		draw_string(UI.SEMI, Vector2(2, 12), str(line + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.TEXT)


class SlotMachine extends Control:
	var speed := 1.0   # Quick spins: the reels run this much faster
	## The cabinet, the reels and everything drawn on them.
	signal reels_stopped
	signal reel_landed(i: int)
	var ROWS := 3                   # this machine's rows and reels (Neon Reef: 6 x 8)
	var REELS := 5
	var cluster := false            # cluster pays (Neon Reef): wins are groups of cells, no lines
	const PAD := 14.0
	var theme_id := "classic"
	var cells: Array = []          # [reel] -> Array of 3 symbols (what shows at rest)
	var _tape: Array = []          # [reel] -> long Array of symbols while spinning
	var _pos: Array = []           # [reel] -> float position on the tape (in cells)
	var _len: Array = []           # [reel] -> where the tape stops
	var _spinning: Array = []      # [reel] -> bool
	var _tweens: Array = []
	var _hot: Array = []           # [reel] -> anticipation glow
	var _res: Dictionary = {}
	var _show_line := -1           # index into _res.wins being shown; -2 = all
	var _line_t := 0.0
	var _pulse := 0.0
	var _banner := ""
	var _banner_sub := ""
	var _banner_t := 0.0
	var _banner_big := false        # a big win's sign: its bulbs flash, not chase
	var _free_left := 0
	var _free_won := 0.0
	var _t := 0.0
	var _acc := 0.0
	var _rng := RandomNumberGenerator.new()
	var _reels: Control             # clipped layer for the reels
	var _over: Control              # lines and banners on top
	var total: CasinoGame.TotalTag  # free spins: "Current total" across the top
	var _ban: Control               # a computer: the win sign over everything (fades as a whole)
	# A computer: a whole cabinet in its own room (SlotsPage.Cab).
	var _desk := false
	var _L := {}                    # the cabinet's layout for this size
	var _st := {}                   # its style
	var _bg: Control                # the room and the cabinet, drawn once per size
	var _lights: CasinoDecor.Lights # chase bulbs round the topper
	var bet_text := ""              # the meter's bet window
	var _meter_to := 0.0            # the meter's win: where it is going
	var _meter_at := 0.0            # and what it shows now (counts up)
	var _lit := 0.0                 # the meter glows after a win
	var _whirr: AudioStreamPlayer   # the reels' whirr: Sfx's looping player, stopped when the last reel lands
	const ASPECT := 1.8             # a computer's reel window, width over height
	# Neon Reef (1.11.x): tumbles and the multiplier meter. A spin lands on
	# res.landing, then each step lights its wins, melts them, and the cells
	# above fall while new ones drop in; the meter fills a notch per win.
	var tumble := false
	var meter := 1.0                # the multiplier shown
	var _mglow := 0.0               # the meter glows as it fills
	var _land_grid: Array = []      # [reel][row] where the reels stop
	var _steps: Array = []          # this spin's tumbles
	var _tum_i := -1
	var _tum_phase := ""            # "show" (wins lit), "melt" (they go), "fall" (the rest drop)
	var _tum_t := 0.0
	var _tum_dur := 0.0
	var _hl_cells := {}             # this tumble's winning cells
	var _from := {}                 # cell -> the row it falls from
	var _tum_over := false          # the tumbles have played: the final grid is at rest
	var _meter_w := Vector2.ZERO    # the strip's caption and value widths (measured once)
	const METER_ROW := 30.0         # a phone: the meter strip above the reels
	const METER_COL := 44.0         # or its column beside them (a short screen)
	# Iron Vault (1.11.x): wilds that land in free spins carry a multiplier
	# and stay locked on the reels until the feature ends.
	var sticky_on := false
	var sticky := {}                # cell (reel * ROWS + row) -> its multiplier
	var _pop := {}                  # cell -> 0..1 as a new sticky wild pops in

	func _init(t := "classic") -> void:
		theme_id = t
		var th: Dictionary = SlotMath.THEMES.get(t, {})
		if th.has("grid"):
			cluster = true
			REELS = int(th["grid"][0])
			ROWS = int(th["grid"][1])
		tumble = bool(th.get("tumble", false))
		sticky_on = th.has("sticky")
		custom_minimum_size = Vector2(0, 250)   # grows to fill the page; shorter screens get shorter reels
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rng.randomize()
		_desk = Kit.desktop
		if _desk:
			_st = SlotsPage.Cab.style(t)
			_bg = Control.new()
			_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bg.clip_contents = true   # the room ends at the stage's edge
			add_child(_bg)
			_bg.draw.connect(_draw_cabinet)
		_reels = Control.new()
		_reels.clip_contents = true
		_reels.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_reels)
		_reels.draw.connect(_draw_reels)
		if _desk:
			_lights = CasinoDecor.Lights.new(20.0, 8.0, _st["bulb"])
			add_child(_lights)
		_over = Control.new()
		_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_over.clip_contents = true   # banner rays stay inside the cabinet
		add_child(_over)
		_over.draw.connect(_draw_over)
		total = CasinoGame.TotalTag.new()
		add_child(total)
		if _desk:
			_ban = Control.new()
			_ban.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ban.visible = false
			_ban.clip_contents = true
			add_child(_ban)
			_ban.draw.connect(func(): if not _tiny(): SlotsPage.Cab.win_banner(_ban, _banner_rect(), _banner, _banner_sub, _t, _banner_big, _st["neon"]))
		resized.connect(func():
			if _desk:
				# The Reef keeps the lamps' room either side for its meter tubes.
				_L = SlotsPage.Cab.layout(size, float(REELS) / float(ROWS) * 0.9 if cluster else ASPECT, not cluster or tumble)
				if tumble:
					_L["gauge"] = true
				_bg.size = size
				_lights.position = (_L["top"] as Rect2).position
				_lights.size = (_L["top"] as Rect2).size
				_lights.inset = SlotsPage.Cab.bulb_inset(_L)
				_lights.spacing = clampf((_L["top"] as Rect2).size.y * 0.16, 14.0, 26.0)
				_bg.queue_redraw()
			var w := _window()
			_reels.position = w.position
			_reels.size = w.size
			_over.position = Vector2.ZERO
			_over.size = size
			_place_total()
			if _ban != null:
				_ban.size = size
			_redraw())
		for r in REELS:
			cells.append(_random_col())
			_tape.append([])
			_pos.append(0.0)
			_len.append(0.0)
			_spinning.append(false)
			_tweens.append(null)
			_hot.append(false)

	func _redraw() -> void:
		queue_redraw()
		if _reels:
			_reels.queue_redraw()
			_over.queue_redraw()
		if _ban != null:
			_ban.visible = _banner_t > 0.0
			_ban.modulate.a = clampf(_banner_t * 3.0, 0.0, 1.0)
			if _ban.visible:
				_ban.queue_redraw()

	func _random_col() -> Array:
		var out: Array = []
		for i in ROWS:
			var sy := _rand_sym()
			if sticky_on and sy == "wild":
				sy = "bell"   # at rest a Vault wild would read as a sticky one
			out.append(sy)
		return out

	func _rand_sym() -> String:
		var pool := ["sun", "crown", "bar", "seven", "bell", "cherry", "cherry", "lemon", "lemon", "bell", "wild", "scatter"]
		return String(pool[_rng.randi() % pool.size()])

	# ---- geometry
	func _window() -> Rect2:
		if _desk and not _L.is_empty():
			return _L["win"]
		var w := Rect2(Vector2(PAD, 52.0), Vector2(size.x - PAD * 2.0, size.y - 52.0 - 46.0))
		if tumble and not _desk:
			if _meter_side():
				w.size.x -= METER_COL
			else:
				w.position.y += METER_ROW
				w.size.y -= METER_ROW
		return w

	func _meter_side() -> bool:
		## A phone: the meter stands beside the reels when their cells come
		## out wide (a short screen), else it is a strip above them.
		var cw := (size.x - PAD * 2.0) / float(REELS)
		var ch := (size.y - 98.0 - METER_ROW) / float(ROWS)
		return cw > ch * 1.45

	func meter_rect() -> Rect2:
		## A phone's meter: the strip over the reels, or the column beside them.
		var w := _window()
		if _meter_side():
			return Rect2(Vector2(w.end.x + 14.0, w.position.y - 6.0), Vector2(size.x - PAD + 6.0 - (w.end.x + 14.0), w.size.y + 12.0))
		return Rect2(Vector2(w.position.x - 7.0, 51.0), Vector2(w.size.x + 14.0, 20.0))

	static func meter_frac(x: float) -> float:
		## How full the meter is: on a log scale, so ×2, ×5 and ×10 read apart.
		return clampf(log(maxf(x, 1.0)) / log(SlotMath.METER_MAX), 0.0, 1.0)

	static func x_text(x: float) -> String:
		## ×1.5, ×2, ×20.
		var v := snappedf(x, 0.1)
		return ("×%d" % int(v)) if is_equal_approx(v, roundf(v)) else ("×%.1f" % v)

	func set_meter(x: float, glow := false) -> void:
		meter = x
		if glow and not Motion.reduced():
			_mglow = 1.0
			set_process(true)
		_redraw()

	func set_sticky(d: Dictionary) -> void:
		## The sticky wilds locked now (a resumed feature, or none when it ends).
		sticky = {}
		_pop = {}
		for k in d:
			var c := int(str(k))
			if c >= 0 and c < REELS * ROWS:
				sticky[c] = int(d[k])
				cells[c / ROWS][c % ROWS] = "wild"
		_redraw()

	func sync_free(fs: Dictionary) -> void:
		## The machine shows the feature's state (SlotMath.fs).
		if tumble:
			set_meter(float(fs.get("meter", 1.0)))
		if sticky_on:
			set_sticky(fs.get("sticky", {}))

	func _ids_grid(ids) -> Array:
		## Cell ids (reel * ROWS + row) to [reel][row] symbol names.
		var g: Array = []
		for r in REELS:
			var col: Array = []
			for row in ROWS:
				col.append(String(SlotMath.SYMBOLS[int(ids[r * ROWS + row])]))
			g.append(col)
		return g

	static func _grid_copy(g: Array) -> Array:
		var out: Array = []
		for col in g:
			out.append((col as Array).duplicate())
		return out

	func _cell(r: int, row: int) -> Rect2:
		var w := _window()
		var cw := w.size.x / REELS
		var ch := w.size.y / ROWS
		return Rect2(w.position + Vector2(r * cw, row * ch), Vector2(cw, ch))

	# ---- spinning
	func spin_to(res: Dictionary) -> void:
		_res = res
		_show_line = -1
		_tum_phase = ""
		_tum_over = false
		_hl_cells = {}
		_from = {}
		_steps = res.get("steps", []) if tumble else []
		_land_grid = _ids_grid(res["landing"]) if (tumble and res.has("landing")) else res["grid"]
		if tumble:
			set_meter(float(res.get("meter_from", 1.0)))
		var grid: Array = _land_grid
		var scat_seen := 0
		var calm := bool(res.get("calm", false))
		var spd := speed / (1.4 if calm else 1.0)   # a bought trigger takes about 1.7 s
		var base := 0.55 / spd
		var extra := 0.0
		_meter_to = 0.0
		_meter_at = 0.0
		_lit = 0.0
		for r in REELS:
			var dur := base + (0.68 / float(REELS - 1)) / spd * r + extra   # the last reel lands when a 5 reel machine's would
			# Anticipation: two scatters already down, so the next reels slow and glow.
			_hot[r] = scat_seen >= 2 and not bool(res.get("calm", false))   # a bought trigger lands steadily
			if _hot[r]:
				extra += 0.55 / speed
				dur += 0.55 / speed
			var n := int(dur * 24.0) + 3
			# The tape runs bottom row first, so it scrolls downwards.
			var tape: Array = (cells[r] as Array).duplicate()
			tape.reverse()
			for i in n:
				tape.append(_rand_sym())
			_len[r] = float(tape.size())
			var fin: Array = (grid[r] as Array).duplicate()
			fin.reverse()
			for sy in fin:
				tape.append(String(sy))
			tape.append(_rand_sym())   # shows above during the bounce
			tape.append(_rand_sym())
			_tape[r] = tape
			_pos[r] = 0.0
			_spinning[r] = true
			for s in grid[r]:
				if String(s) == "scatter":
					scat_seen += 1
			if Motion.reduced():
				_pos[r] = _len[r]
				continue
			var t := create_tween()
			t.tween_method(_set_pos.bind(r), 0.0, float(_len[r]), dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_callback(_land.bind(r))
			_tweens[r] = t
		if Motion.reduced():
			for r in REELS:
				_land(r)
		else:
			_whirr_on()
		set_process(true)

	func _whirr_on() -> void:
		## The reels' whirr loops while any reel turns, then stops on the
		## last reel's clunk. Sfx's loop follows the volume, the casino's
		## mute, the window's focus and you being away.
		if Kit.sfx == null:
			return
		if _whirr == null or not is_instance_valid(_whirr):
			_whirr = Kit.sfx.loop_player("reel_spin")
			if _whirr == null:
				return
		_whirr.pitch_scale = 1.08 if speed > 1.0 else 1.0

	func _whirr_off() -> void:
		if _whirr != null and Kit.sfx != null:
			Kit.sfx.loop_stop(_whirr)
		_whirr = null

	func _notification(what: int) -> void:
		if what == NOTIFICATION_EXIT_TREE:
			_whirr_off()   # the loop lives in Sfx: stop it with the reels

	func _set_pos(v: float, r: int) -> void:
		_pos[r] = v
		_redraw()

	func slam() -> void:
		## Stop every reel now (tap Spin again while spinning). Tumbles skip
		## to the end: the final grid, the meter at its last value, the win.
		for r in REELS:
			if _spinning[r]:
				var t = _tweens[r]
				if t is Tween and (t as Tween).is_valid():
					(t as Tween).kill()
				_pos[r] = _len[r]
				_land(r)
		if _tum_phase != "":
			_tum_end()

	func tumbling() -> bool:
		return _tum_phase != ""

	func _land(r: int) -> void:
		if not _spinning[r]:
			return
		_spinning[r] = false
		_hot[r] = false
		cells[r] = (_land_grid[r] as Array).duplicate()
		_pos[r] = 0.0
		_tape[r] = []
		# Sticky wilds on this reel lock in; the new ones pop.
		var sk: Dictionary = _res.get("sticky", {})
		if not sk.is_empty():
			var ld: Dictionary = _res.get("landed", {})
			for c in sk:
				if int(c) / ROWS == r:
					sticky[int(c)] = int(sk[c])
					if ld.has(c) and not Motion.reduced():
						_pop[int(c)] = 0.0
		reel_landed.emit(r)
		_redraw()
		if not _spinning.has(true):
			_whirr_off()
			if not _steps.is_empty():
				_tum_begin(0)   # the tumbles play first; reels_stopped comes at their end
				return
			_stopped()

	func _stopped() -> void:
		## Everything has come to rest: the wins show (or, after tumbles, the
		## scatters only: the winning groups are gone) and the page settles up.
		var wins: Array = _res.get("wins", [])
		if _tum_over:
			_show_line = -2 if int(_res.get("scatter", 0)) >= 3 else -1
		else:
			_show_line = -2 if not wins.is_empty() else -1
		_line_t = 0.0
		reels_stopped.emit()

	# ---- tumbles
	func _tum_phase_set(p: String, secs: float) -> void:
		_tum_phase = p
		_tum_t = 0.0
		_tum_dur = secs / maxf(speed, 0.01)
		if Motion.reduced() and p != "show":
			_tum_dur = 0.0   # Less motion: no melting or falling, the cells just swap
		set_process(true)

	func _tum_begin(i: int) -> void:
		## Step i: its winning groups light up with their pay.
		_tum_i = i
		var st: Dictionary = _steps[i]
		cells = _ids_grid(st["cells"])
		_hl_cells = {}
		var wins: Array = _res.get("wins", [])
		for wi in st["wins"]:
			for c in wins[int(wi)]["cells"]:
				_hl_cells[int(c)] = true
		_from = {}
		Kit.sound("coin")
		Kit.haptic("selection")
		_tum_phase_set("show", 0.8 if not Motion.reduced() else 0.6)
		_redraw()

	func _tum_next() -> void:
		match _tum_phase:
			"show":
				# The winners melt away and the meter fills one notch.
				var nx := float(_steps[_tum_i + 1]["x"]) if _tum_i + 1 < _steps.size() else float(_res.get("meter", meter))
				set_meter(nx, true)
				_tum_phase_set("melt", 0.24)
			"melt":
				# What's left falls to the bottom; new cells drop in on top.
				_from = {}
				for r in REELS:
					var keep: Array = []
					for row in ROWS:
						if not _hl_cells.has(r * ROWS + row):
							keep.append(row)
					var need := ROWS - keep.size()
					for row in ROWS:
						_from[r * ROWS + row] = float(row - need) if row < need else float(keep[row - need])
				cells = _ids_grid(_steps[_tum_i + 1]["cells"]) if _tum_i + 1 < _steps.size() else _grid_copy(_res["grid"])
				_hl_cells = {}
				_tum_phase_set("fall", 0.38)
			"fall":
				_from = {}
				Kit.sound("reel_stop")
				if _tum_i + 1 < _steps.size():
					_tum_begin(_tum_i + 1)
				else:
					_tum_end()
		_redraw()

	func _tum_end() -> void:
		## The end state: the final grid at rest and the meter at its last value.
		_tum_phase = ""
		_hl_cells = {}
		_from = {}
		cells = _grid_copy(_res["grid"])
		set_meter(float(_res.get("meter", meter)), not Motion.reduced())
		_tum_over = true
		_stopped()
		_redraw()

	func _fall_off(r: int, row: int, ch: float) -> float:
		## How far above its place a cell is drawn while it falls (quad in, like gravity).
		if _tum_phase != "fall" or not _from.has(r * ROWS + row):
			return 0.0
		var lag := 0.025 * float(r) / maxf(speed, 0.01)
		var k := clampf((_tum_t - lag) / maxf(_tum_dur - 0.025 * float(REELS - 1) / maxf(speed, 0.01), 0.01), 0.0, 1.0)
		return (float(_from[r * ROWS + row]) - float(row)) * ch * (1.0 - k * k)

	func win_count() -> int:
		return (_res.get("wins", []) as Array).size()

	func banner(title: String, sub: String, secs: float, big := false) -> void:
		## A message across the reels. Draws only: it never takes a tap.
		## A computer: a lit sign over the reels (the win lines wait under
		## it), and the topper's bulbs flash with it.
		_banner = title
		_banner_sub = sub
		_banner_t = secs
		_banner_big = big
		if _lights != null:
			_lights.flash(minf(secs, 3.0))
		set_process(true)

	func _banner_rect() -> Rect2:
		var w := _window()
		var bh := clampf(w.size.y * 0.5, 100.0, 300.0)
		return Rect2(Vector2(w.position.x + w.size.x * 0.05, w.get_center().y - bh * 0.5), Vector2(w.size.x * 0.9, bh))

	func celebrate(amount: float, big: bool) -> void:
		## A win: the meter counts up to it and the topper's bulbs flash.
		## Draws only: it never takes a click.
		_meter_to = amount
		_lit = 1.0
		if Motion.reduced():
			_meter_at = amount
		if _lights != null:
			_lights.flash(3.0 if big else 1.2)
		set_process(true)

	func set_bet(t: String) -> void:
		## The meter's bet window (a computer).
		bet_text = t
		if _over != null:
			_over.queue_redraw()

	func set_free(left: int, won: float) -> void:
		_free_left = left
		_free_won = won
		total.left = left
		_redraw()

	func _place_total() -> void:
		## Over the marquee's plate (a phone) or inside the topper's sign (a computer).
		var r := Rect2(Vector2(12, 7), Vector2(size.x - 24.0, 40.0))
		if _desk and not _L.is_empty():
			var t: Rect2 = _L["top"]
			r = t.grow(-(float(_L["ft"]) + 2.0))   # inside the frame, over the bulbs: big enough to read
			r.size.y = minf(r.size.y, 64.0)
			r.position.y = t.get_center().y - r.size.y * 0.5
		total.position = r.position
		total.size = r.size

	func _process(delta: float) -> void:
		_t += delta
		_pulse += delta
		if _tum_phase != "":
			_tum_t += delta
			if _tum_t >= _tum_dur:
				_tum_next()
		if not _pop.is_empty():
			for c in _pop.keys():
				_pop[c] = float(_pop[c]) + delta * 2.6 * speed
				if float(_pop[c]) >= 1.0:
					_pop.erase(c)
		if _mglow > 0.0:
			_mglow = maxf(0.0, _mglow - delta * 1.2)
		if _desk and (_meter_at != _meter_to or _lit > 0.0):
			# Counts up in 0.5 s, inside the shortest pause after a win (0.6 s; Quick spins scale both).
			_meter_at = minf(_meter_to, _meter_at + maxf(_meter_to * delta * 2.0 * speed, 0.01)) if not Motion.reduced() else _meter_to
			_lit = maxf(0.0, _lit - delta * 0.5)
			_over.queue_redraw()
		if _banner_t > 0.0:
			_banner_t -= delta
			if _banner_t <= 0.0:
				_redraw()   # once more, so the sign goes (a reel set with no lines has no other redraw)
		if (_show_line == -2 or _show_line >= 0) and _banner_t <= 0.0:   # the lines wait for a banner
			_line_t += delta
			var wins: Array = _res.get("wins", [])
			if _show_line == -2 and _line_t > 0.9 and not _tum_over:
				_show_line = 0 if wins.size() > 1 else -2
				_line_t = 0.0
			elif _show_line >= 0 and _line_t > 1.1:
				_show_line = (_show_line + 1) % maxi(1, wins.size())
				_line_t = 0.0
		if not is_visible_in_tree():
			return
		# Full speed only while something moves (reels, a banner, win lines);
		# at rest the marquee lights chase at 15 frames a second (battery).
		if _spinning.has(true) or _banner_t > 0.0 or _tum_phase != "" or not _pop.is_empty() or _mglow > 0.0:
			_acc = 0.0
			_redraw()
			return
		_acc += delta
		if _show_line != -1:
			# Win lines pulse until the next spin: 20 frames a second is smooth enough.
			if _acc >= 1.0 / 20.0 or SlotsPage._DESK:
				_acc = 0.0
				_redraw()
			return
		if not Game.reduce_motion and not _desk and (_acc >= 1.0 / 15.0 or SlotsPage._DESK):
			_acc = 0.0
			queue_redraw()   # (a computer's bulbs run in their own node)

	# ---- drawing (1.2 craft pass: lit cabinet, drum-shaded reels, detailed symbols)
	func _theme_cols() -> Dictionary:
		## The cabinet's palette per theme, all from UI tokens.
		match theme_id:
			"neon":
				return {"top": UI.SKY.lerp(UI.HAZE, 0.55), "bot": UI.INK, "trim": UI.SLOT_COL["wild"], "trim2": UI.SLOT_COL["seven"], "plate": UI.INK}
			"vault":
				return {"top": UI.RAISED.lerp(UI.TRACK, 0.3), "bot": UI.SIDE, "trim": UI.SUB, "trim2": UI.GOLD, "plate": UI.SIDE}
		return {"top": UI.SIDE.lerp(UI.RAISED, 0.55), "bot": UI.INK, "trim": UI.GOLD, "trim2": UI.GOLD, "plate": UI.INK}

	static func vgrad(ci, r: Rect2, top: Color, bot: Color) -> void:
		if r.size.x < 0.5 or r.size.y < 0.5:
			return   # nothing to see, and a flat quad is a polygon that can't be filled
		ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([top, top, bot, bot]))

	static func hgrad(ci, r: Rect2, left: Color, right: Color) -> void:
		if r.size.x < 0.5 or r.size.y < 0.5:
			return
		ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([left, right, right, left]))

	static func rgrad(ci, poly: PackedVector2Array, top_y: float, bot_y: float, top: Color, bot: Color) -> void:
		## A polygon shaded top to bottom (cabinet bodies, plates).
		var bb := Rect2(poly[0], Vector2.ZERO) if poly.size() > 0 else Rect2()
		for p in poly:
			bb = bb.expand(p)
		if poly.size() < 3 or bb.size.x < 0.5 or bb.size.y < 0.5:
			return   # a collapsed shape (a first frame, a squash at nothing)
		var cols := PackedColorArray()
		for p in poly:
			cols.append(top.lerp(bot, clampf((p.y - top_y) / maxf(1.0, bot_y - top_y), 0.0, 1.0)))
		ci.draw_polygon(poly, cols)

	static func closed(poly: PackedVector2Array) -> PackedVector2Array:
		var o := poly.duplicate()
		o.append(poly[0])
		return o

	func _draw_cabinet() -> void:
		## A computer: the room and the cabinet, once per size.
		if _L.is_empty() or size.x < 160.0 or size.y < 160.0:
			return
		SlotsPage.Cab.room(_bg, size, _L, _st)
		SlotsPage.Cab.cabinet(_bg, _L, _st, String(SlotMath.THEMES[theme_id]["name"]).to_upper())

	func _tiny() -> bool:
		## A computer: a stage too small for the cabinet (a first frame or a
		## window shrunk to almost nothing) draws nothing at all, as _bg does:
		## its parts would make polygons that can't be filled.
		return size.x < 160.0 or size.y < 160.0

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0 or _desk:
			return   # not laid out yet (a first frame); a computer draws its cabinet in _bg
		var s := size
		var tc := _theme_cols()
		var body := Rect2(Vector2.ZERO, s)
		var neon_k := 0.75 + 0.25 * sin(_t * 2.0) if theme_id == "neon" and not Game.reduce_motion else 0.85
		# Drop shadow, then the cabinet body lit from above.
		draw_colored_polygon(UI.rounded_rect_poly(body.grow(-1.0).grow_side(SIDE_BOTTOM, 3.0), 22.0), Color(UI.INK, 0.6))
		var bp := UI.rounded_rect_poly(body, 22.0)
		rgrad(self, bp, 0.0, s.y, tc["top"], tc["bot"])
		# Bevel: a lit top edge and a dark lower edge, then the trim.
		var inner := UI.rounded_rect_poly(body.grow(-5.0), 18.0)
		draw_polyline(closed(inner), Color(UI.INK, 0.55), 2.0, true)
		draw_polyline(closed(UI.rounded_rect_poly(body.grow(-1.0), 21.0)), Color(tc["trim"], 0.55 * neon_k), 1.5, true)
		draw_line(Vector2(24, 2.5), Vector2(s.x - 24, 2.5), Color(UI.TEXT, 0.16), 1.0, true)
		if theme_id == "neon":
			# A soft tube glow just inside the trim.
			draw_polyline(closed(UI.rounded_rect_poly(body.grow(-3.0), 20.0)), Color(tc["trim"], 0.14 * neon_k), 4.0, true)
		if theme_id == "vault":
			# Bolts round the edge, each with a lit side.
			for i in 12:
				var x := 20.0 + (s.x - 40.0) * float(i) / 11.0
				for y in [11.0, s.y - 11.0]:
					draw_circle(Vector2(x, y), 3.2, UI.INK)
					draw_circle(Vector2(x, y), 2.6, UI.DIM)
					draw_circle(Vector2(x - 0.8, y - 0.8), 1.0, Color(UI.TEXT, 0.5))
		# Marquee: a dark sign plate with bulbs that chase, then the machine's name.
		var plate := Rect2(Vector2(12, 7), Vector2(s.x - 24, 40))
		draw_colored_polygon(UI.rounded_rect_poly(plate, 12.0), Color(tc["plate"], 0.75))
		draw_polyline(closed(UI.rounded_rect_poly(plate, 12.0)), Color(tc["trim2"], 0.35), 1.0, true)
		var lights := 17
		for i in lights:
			var lit := fmod(_t * 6.0 - float(i), float(lights)) < 3.0 if not Game.reduce_motion else i % 3 == 0
			var bc := Vector2(26.0 + (s.x - 52.0) * float(i) / float(lights - 1), 13.5)
			var bulb: Color = tc["trim2"] if theme_id == "neon" and i % 2 == 1 else UI.GOLD
			if lit:
				draw_circle(bc, 6.0, Color(bulb, 0.16))
				draw_circle(bc, 3.0, bulb)
				draw_circle(bc + Vector2(-0.9, -0.9), 1.0, Color(UI.FLASH, 0.9))
			else:
				draw_circle(bc, 2.8, Color(UI.INK, 0.8))
				draw_circle(bc, 2.2, UI.TRACK)
		var title := "%s SWINGS · %s" % [String(SlotMath.THEMES[theme_id]["volatility"]).to_upper(), "CLUSTERS" if cluster else "%d LINES" % SlotMath.LINES]
		if _free_left > 0:
			# Free spins: what is left and the total so far, updated every spin.
			var fx := "" if (tumble or sticky_on) else " · ×%d" % int(SlotMath.FREE_MULT)   # the Reef and the Vault pay their own way
			title = ("%d SPINS LEFT · WON %s" % [_free_left, Game.money_short(_free_won)]) if _free_won > 0.0 else "FREE SPINS · %d LEFT%s" % [_free_left, fx]
		var tcol: Color = UI.GOLD if _free_left > 0 else UI.TEXT
		if not total.visible:   # free spins: the current total covers the plate
			draw_string(UI.DISPLAY, Vector2(1, 43), title, HORIZONTAL_ALIGNMENT_CENTER, s.x, 20, Color(UI.INK, 0.9))
			draw_string(UI.DISPLAY, Vector2(0, 42), title, HORIZONTAL_ALIGNMENT_CENTER, s.x, 20, tcol)
		# Reel window: a recessed bezel with a gold lip and four studs.
		var w := _window()
		draw_colored_polygon(UI.rounded_rect_poly(w.grow(9.0), 10.0), Color(UI.INK, 0.65))
		draw_colored_polygon(UI.rounded_rect_poly(w.grow(7.0), 9.0), tc["bot"].lerp(UI.RAISED, 0.35))
		draw_polyline(closed(UI.rounded_rect_poly(w.grow(7.0), 9.0)), Color(tc["trim"], 0.45 * neon_k), 1.2, true)
		draw_line(Vector2(w.position.x - 5, w.position.y - 6.5), Vector2(w.end.x + 5, w.position.y - 6.5), Color(UI.TEXT, 0.12), 1.0)
		draw_rect(w.grow(3.0), UI.INK)
		for cx in [w.position.x - 4.0, w.end.x + 4.0]:
			for cy in [w.position.y - 4.0, w.end.y + 4.0]:
				draw_circle(Vector2(cx, cy), 2.6, Color(tc["trim"], 0.9))
				draw_circle(Vector2(cx - 0.7, cy - 0.7), 0.9, Color(UI.FLASH, 0.8))
		if tumble:
			_draw_meter_phone()
		# Info strip under the reels, on its own little plate.
		var info := _info_text()
		var hot := _hot_info(info)
		var ir := Rect2(Vector2(s.x * 0.18, s.y - 36.0), Vector2(s.x * 0.64, 26.0))
		draw_colored_polygon(UI.rounded_rect_poly(ir, 13.0), Color(UI.INK, 0.55))
		if hot:
			draw_polyline(closed(UI.rounded_rect_poly(ir, 13.0)), Color(UI.GOLD, 0.5), 1.0, true)
		draw_string(UI.SEMI, Vector2(0, s.y - 18), info, HORIZONTAL_ALIGNMENT_CENTER, s.x, 15, UI.GOLD if hot else UI.SUB)

	func _draw_meter_phone() -> void:
		## A phone's multiplier meter: "MULTIPLIER", a bar that fills on a log
		## scale towards ×20 (ticks at ×2, ×5, ×10) and the value in gold. A
		## strip over the reels, or a column beside them on a short screen.
		var r := meter_rect()
		var g := _mglow
		var rad := minf(r.size.x, r.size.y) * 0.5
		draw_colored_polygon(UI.rounded_rect_poly(r, rad), Color(UI.INK, 0.6))
		draw_polyline(closed(UI.rounded_rect_poly(r, rad)), Color(UI.GOLD, 0.22 + 0.5 * g), 1.0, true)
		var val := x_text(meter)
		var vcol := UI.GOLD.lerp(UI.TEXT, 0.4 * g)
		var f: Font = UI.DISPLAY
		var frac := meter_frac(meter)
		if _meter_side():
			# A column: the value on top, the bar rising from the foot.
			var vs := UI.FS_CAPTION
			draw_string(f, Vector2(r.position.x, r.position.y + 22.0), val, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, vs, vcol)
			var bar := Rect2(Vector2(r.get_center().x - 3.0, r.position.y + 32.0), Vector2(6.0, r.size.y - 42.0))
			draw_colored_polygon(UI.rounded_rect_poly(bar, 3.0), UI.TRACK)
			var fh := bar.size.y * frac
			if fh > 1.0:
				var fr := Rect2(Vector2(bar.position.x, bar.end.y - fh), Vector2(bar.size.x, fh))
				draw_colored_polygon(UI.rounded_rect_poly(fr, minf(3.0, fh * 0.5)), UI.GOLD)
				if g > 0.0:
					draw_colored_polygon(UI.rounded_rect_poly(fr.grow(2.0), 4.0), Color(UI.GOLD, 0.25 * g))
			for tx in [2.0, 5.0, 10.0]:
				var ty := bar.end.y - bar.size.y * meter_frac(tx)
				draw_line(Vector2(bar.position.x - 4.0, ty), Vector2(bar.position.x - 1.0, ty), UI.DIM, 1.0)
			return
		var cap := "MULTIPLIER"
		var cs := UI.FS_CAPTION
		var vs2 := UI.FS_BODY
		if _meter_w.x <= 0.0:
			# Measured once: the caption, and a fixed slot for the value so the bar never jumps.
			_meter_w = Vector2(UI.SEMI.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x, f.get_string_size("×19.5", HORIZONTAL_ALIGNMENT_LEFT, -1, vs2).x)
		var cw := _meter_w.x
		var vw := _meter_w.y
		var base := r.get_center().y + float(cs) * 0.36
		draw_string(UI.SEMI, Vector2(r.position.x + 12.0, base), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, UI.SUB)
		draw_string(f, Vector2(r.end.x - 12.0 - vw, r.get_center().y + float(vs2) * 0.36), val, HORIZONTAL_ALIGNMENT_RIGHT, vw, vs2, vcol)
		var bx := r.position.x + 12.0 + cw + 10.0
		var bar2 := Rect2(Vector2(bx, r.get_center().y - 3.0), Vector2(maxf(0.0, r.end.x - 12.0 - vw - 10.0 - bx), 6.0))
		if bar2.size.x < 12.0:
			return
		draw_colored_polygon(UI.rounded_rect_poly(bar2, 3.0), UI.TRACK)
		var fw := bar2.size.x * frac
		if fw > 1.0:
			var fr2 := Rect2(bar2.position, Vector2(fw, bar2.size.y))
			draw_colored_polygon(UI.rounded_rect_poly(fr2, minf(3.0, fw * 0.5)), UI.GOLD)
			if g > 0.0:
				draw_colored_polygon(UI.rounded_rect_poly(fr2.grow(2.0), 4.0), Color(UI.GOLD, 0.25 * g))
		for tx in [2.0, 5.0, 10.0]:
			var tx2 := bar2.position.x + bar2.size.x * meter_frac(tx)
			draw_line(Vector2(tx2, bar2.end.y + 1.0), Vector2(tx2, bar2.end.y + 4.0), UI.DIM, 1.0)

	func _draw_reels() -> void:
		## Drawn in _reels, which clips: spinning symbols never spill out.
		if _desk and _tiny():
			return
		var ci: Control = _reels
		var w := _window()
		ci.draw_set_transform(-w.position)
		var cw := w.size.x / REELS
		var ch := w.size.y / ROWS
		# Each machine's drums catch a little of its own colour.
		var tint: Color = {"neon": UI.SLOT_COL["wild"], "vault": UI.SUB}.get(theme_id, UI.GOLD)
		var lit := UI.WINDOW.lerp(UI.TEXT, 0.06).lerp(tint, 0.07)
		var edge_t := UI.INK.lerp(UI.WINDOW, 0.3)
		var edge_b := UI.INK.lerp(UI.WINDOW, 0.25)
		if _desk:
			# A computer: each machine's own drums. Classic runs ivory strips,
			# the Vault brushed steel, the Reef deep sea glass.
			match String(_st["drum"]):
				"ivory":
					lit = UI.IVORY.darkened(0.16)
					edge_t = UI.WALNUT_DARK.lerp(UI.IVORY, 0.12)
					edge_b = UI.WALNUT_DARK.lerp(UI.IVORY, 0.08)
				"steel":
					lit = UI.SUB.darkened(0.5)
					edge_t = UI.INK.lerp(UI.SUB, 0.12)
					edge_b = UI.INK.lerp(UI.SUB, 0.08)
		for r in REELS:
			var col_r := Rect2(w.position + Vector2(r * cw + 1.5, 0), Vector2(cw - 3.0, w.size.y))
			# A curved drum: dark at the top and bottom, lit across the middle, dark at the sides.
			var mid := col_r.position.y + col_r.size.y * 0.42
			vgrad(ci, Rect2(col_r.position, Vector2(col_r.size.x, mid - col_r.position.y)), edge_t, lit)
			vgrad(ci, Rect2(Vector2(col_r.position.x, mid), Vector2(col_r.size.x, col_r.end.y - mid)), lit, edge_b)
			hgrad(ci, Rect2(col_r.position, Vector2(col_r.size.x * 0.18, col_r.size.y)), Color(UI.INK, 0.45), Color(UI.INK, 0.0))
			hgrad(ci, Rect2(Vector2(col_r.end.x - col_r.size.x * 0.18, col_r.position.y), Vector2(col_r.size.x * 0.18, col_r.size.y)), Color(UI.INK, 0.0), Color(UI.INK, 0.45))
			if _hot[r] and _spinning[r]:
				var a := 0.35 + 0.25 * sin(_t * 12.0)
				ci.draw_rect(col_r.grow(-1.0), Color(UI.GOLD, a * 0.25))
				ci.draw_rect(col_r.grow(-1.0), Color(UI.GOLD, a), false, 3.0)
			if _spinning[r]:
				_draw_tape(ci, r, col_r, ch)
				# Sticky wilds stay put while the reel turns under them.
				for row in ROWS:
					if sticky.has(r * ROWS + row):
						var lc := _cell(r, row)
						_draw_lock(ci, lc, int(sticky[r * ROWS + row]), true, 0.0)
			else:
				var lit_up := _lit_up()
				for row in ROWS:
					var cell := _cell(r, row)
					var idx := r * ROWS + row
					var drop := _fall_off(r, row, ch)
					if drop != 0.0:
						cell.position.y += drop
					var cr := cell.grow(-minf(5.0, minf(cell.size.x, cell.size.y) * 0.09))
					var sym := String(cells[r][row])
					if _tum_phase == "melt" and _hl_cells.has(idx):
						# A winner melts away: a gold flash as it shrinks and fades.
						var mk := clampf(_tum_t / maxf(_tum_dur, 0.001), 0.0, 1.0)
						var mr := minf(cell.size.x, cell.size.y) * 0.5
						ci.draw_circle(cell.get_center(), mr * (0.5 + 0.5 * mk), Color(UI.GOLD, 0.3 * (1.0 - mk)))
						var ms := 1.0 - 0.7 * mk
						SlotMachine.draw_symbol(ci, sym, Rect2(cr.get_center() - cr.size * 0.5 * ms, cr.size * ms), 1.0 - mk, false)
						continue
					var locked := sticky.has(idx)
					var pk := 1.0 - float(_pop.get(idx, 1.0))   # 1 as a new sticky wild lands, 0 once settled
					if locked:
						_draw_lock(ci, cell, int(sticky[idx]), false, pk)
					var hl := _is_hl(r, row)
					if hl:
						var p := 0.5 + 0.5 * sin(_pulse * 8.0) if not Game.reduce_motion else 1.0
						var hr := cell.grow(-3.0)
						for g in 3:
							ci.draw_rect(hr.grow(-float(g) * 3.0), Color(UI.GOLD, (0.10 + 0.08 * p) * (1.0 - float(g) * 0.3)))
						ci.draw_rect(hr, Color(UI.GOLD, 0.85 + 0.15 * p), false, 2.0)
						var L := minf(10.0, hr.size.x * 0.2)
						for cx in [hr.position.x, hr.end.x]:
							for cy in [hr.position.y, hr.end.y]:
								var dx := L if cx == hr.position.x else -L
								var dy := L if cy == hr.position.y else -L
								ci.draw_line(Vector2(cx, cy), Vector2(cx + dx, cy), UI.TEXT, 2.0)
								ci.draw_line(Vector2(cx, cy), Vector2(cx, cy + dy), UI.TEXT, 2.0)
					var dim := 1.0
					if lit_up and not hl and not _desk:
						dim = 0.4
					var grow := 1.0
					if hl and not Game.reduce_motion:
						grow = 1.0 + 0.06 * (0.5 + 0.5 * sin(_pulse * 8.0))
					if locked:
						grow *= 0.86 + 0.3 * pk * pk   # room for the badge; a new one pops in and settles
					var sr := Rect2(cr.get_center() - cr.size * 0.5 * grow, cr.size * grow)
					SlotMachine.draw_symbol(ci, sym, sr, dim, pk == 0.0 and (grow == 1.0 or not hl))
					if locked:
						_draw_lock_top(ci, cell, int(sticky[idx]), pk, dim)
					if lit_up and not hl and _desk:
						ci.draw_rect(cell, Color(UI.VIGNETTE, 0.55))   # a computer: the losers go into shadow
			# The seam between drums: a dark groove with a lit edge.
			if r > 0:
				var x := w.position.x + r * cw
				ci.draw_line(Vector2(x, w.position.y), Vector2(x, w.end.y), UI.INK, 3.0)
				ci.draw_line(Vector2(x + 1.5, w.position.y), Vector2(x + 1.5, w.end.y), Color(UI.TEXT, 0.06), 1.0)
		# The drum curving away at the top and bottom, then a faint glass glare.
		var fade := minf(26.0, w.size.y * 0.12)
		vgrad(ci, Rect2(w.position, Vector2(w.size.x, fade)), Color(UI.INK, 0.85), Color(UI.INK, 0.0))
		vgrad(ci, Rect2(Vector2(w.position.x, w.end.y - fade), Vector2(w.size.x, fade)), Color(UI.INK, 0.0), Color(UI.INK, 0.85))
		var gl := PackedVector2Array([w.position + Vector2(w.size.x * 0.08, 0), w.position + Vector2(w.size.x * 0.30, 0),
			w.position + Vector2(w.size.x * 0.12, w.size.y), w.position + Vector2(-w.size.x * 0.10, w.size.y)])
		ci.draw_colored_polygon(gl, Color(UI.TEXT, 0.025))
		if _desk:
			SlotsPage.Cab.glass(ci, w, _st)

	func _lit_up() -> bool:
		## Wins are lit right now (the losers dim).
		return _show_line != -1 or _tum_phase == "show" or _tum_phase == "melt"

	func _draw_lock(ci: CanvasItem, cell: Rect2, x: int, spinning: bool, pk: float) -> void:
		## A sticky wild's locked plate: a dark well the reel can't move, and
		## (over a turning reel) the wild itself with its frame and badge.
		var pr := cell.grow(-2.0)
		ci.draw_rect(pr, UI.INK.lerp(UI.WINDOW, 0.25))
		SlotMachine.vgrad(ci, Rect2(pr.position, Vector2(pr.size.x, pr.size.y * 0.4)), Color(UI.GOLD, 0.10 + 0.25 * pk), Color(UI.GOLD, 0.0))
		if spinning:
			var cr := cell.grow(-minf(5.0, minf(cell.size.x, cell.size.y) * 0.09))
			SlotMachine.draw_symbol(ci, "wild", Rect2(cr.get_center() - cr.size * 0.43, cr.size * 0.86), 1.0)
			_draw_lock_top(ci, cell, x, 0.0, 1.0)

	func _draw_lock_top(ci: CanvasItem, cell: Rect2, x: int, pk: float, a: float) -> void:
		## The lock's frame (brass, bolted at the corners) and the ×N badge.
		var pr := cell.grow(-2.0)
		var u := minf(pr.size.x, pr.size.y)
		ci.draw_rect(pr, Color(UI.BRASS, 0.95 * a), false, maxf(2.0, u * 0.035))
		ci.draw_rect(pr.grow(-maxf(3.0, u * 0.05)), Color(UI.BRASS_LO, 0.55 * a), false, 1.0)
		var br := maxf(1.6, u * 0.03)
		for cx in [pr.position.x + br * 2.2, pr.end.x - br * 2.2]:
			for cy in [pr.position.y + br * 2.2, pr.end.y - br * 2.2]:
				ci.draw_circle(Vector2(cx, cy), br, Color(UI.BRASS_LO, a))
				ci.draw_circle(Vector2(cx, cy) - Vector2(br, br) * 0.3, br * 0.45, Color(UI.BRASS_GLINT, 0.8 * a))
		if pk > 0.0:
			ci.draw_rect(pr.grow(2.0 + 6.0 * pk), Color(UI.GOLD, 0.6 * pk), false, 2.0)   # it lands with a ring
		# The badge: a gold tab on the top right corner, ×N in Tanker.
		var t := "×%d" % x
		var fs := int(clampf(u * 0.3, 13.0, 26.0) * (1.0 + 0.35 * pk))
		var tw := UI.DISPLAY.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var bh := float(fs) + 6.0
		var bw := tw + bh * 0.6
		var b := Rect2(Vector2(pr.end.x - bw - 1.0, pr.position.y + 1.0), Vector2(bw, bh))
		ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(b.position + Vector2(0, 1.5), b.size), bh * 0.5), Color(UI.INK, 0.6 * a))
		ci.draw_colored_polygon(UI.rounded_rect_poly(b, bh * 0.5), Color(UI.GOLD, a))
		ci.draw_string(UI.DISPLAY, Vector2(b.position.x, b.get_center().y + float(fs) * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, fs, Color(UI.INK, a))

	func _draw_over() -> void:
		## Win lines and banners, above the reels. Never takes a tap.
		if _desk and _tiny():
			return
		var ci: Control = _over
		var s := size
		var w := _window()
		if _desk and not _L.is_empty():
			_draw_desk_over(ci, w)
			return
		if _banner_t <= 0.0:
			_draw_lines(ci, w)   # the lines wait under a banner
			_draw_win_tag(ci)
		if _banner_t > 0.0:
			var a := clampf(_banner_t * 3.0, 0.0, 1.0)
			var br := Rect2(Vector2(PAD - 2.0, w.get_center().y - 50.0), Vector2(s.x - PAD * 2.0 + 4.0, 100.0))
			var c := br.get_center()
			# Slow rays behind the plate, then the plate with a double gold rule.
			if not Game.reduce_motion:
				for i in 12:
					var ang := _t * 0.6 + TAU * float(i) / 12.0
					var d1 := Vector2(cos(ang), sin(ang))
					var d2 := Vector2(cos(ang + 0.12), sin(ang + 0.12))
					ci.draw_colored_polygon(PackedVector2Array([c, c + d1 * s.x * 0.7, c + d2 * s.x * 0.7]), Color(UI.GOLD, 0.06 * a))
			ci.draw_colored_polygon(UI.rounded_rect_poly(br, 14.0), Color(UI.INK, 0.9 * a))
			vgrad(ci, Rect2(br.position + Vector2(0, 4), Vector2(br.size.x, br.size.y * 0.45)), Color(UI.GOLD, 0.10 * a), Color(UI.GOLD, 0.0))
			ci.draw_polyline(closed(UI.rounded_rect_poly(br, 14.0)), Color(UI.GOLD, a), 2.0, true)
			ci.draw_polyline(closed(UI.rounded_rect_poly(br.grow(-5.0), 10.0)), Color(UI.GOLD, 0.35 * a), 1.0, true)
			ci.draw_string(UI.DISPLAY, Vector2(2, br.position.y + 52.0), _banner, HORIZONTAL_ALIGNMENT_CENTER, s.x, 36, Color(UI.INK, a))
			ci.draw_string(UI.DISPLAY, Vector2(0, br.position.y + 50.0), _banner, HORIZONTAL_ALIGNMENT_CENTER, s.x, 36, Color(UI.GOLD, a))
			var sub_fs := UI.FS_BODY
			for f2 in [UI.FS_BODY, UI.FS_SECONDARY, UI.FS_CAPTION]:   # a long rule steps down to fit the plate
				sub_fs = f2
				if UI.SEMI.get_string_size(_banner_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x <= br.size.x - 20.0:
					break
			ci.draw_string(UI.SEMI, Vector2(0, br.position.y + 80.0), _banner_sub, HORIZONTAL_ALIGNMENT_CENTER, s.x, sub_fs, Color(UI.TEXT, a))

	func _draw_win_tag(ci: CanvasItem) -> void:
		## The win shown right now, as an amount on its own cells (a cluster's
		## middle, a line's middle reel). One at a time: when the lines cycle,
		## or a spin with a single win. A tumble shows each of its groups' pay.
		if _res.is_empty() or _banner_t > 0.0:
			return
		var wins: Array = _res.get("wins", [])
		if _tum_phase == "show":
			for wi in _steps[_tum_i]["wins"]:
				_tag(ci, wins[int(wi)])
			return
		if _show_line == -1 or _tum_over:
			return
		var wn: Dictionary = {}
		if _show_line >= 0 and _show_line < wins.size():
			wn = wins[_show_line]
		elif _show_line == -2 and wins.size() == 1:
			wn = wins[0]
		if wn.is_empty():
			return
		_tag(ci, wn)

	func _tag(ci: CanvasItem, wn: Dictionary) -> void:
		## One win's amount on its cells, with its multiplier when it has one (£12 ×5).
		var at := Vector2.ZERO
		if cluster:
			var cs: Array = wn["cells"]
			for c in cs:
				at += _cell(int(c) / ROWS, int(c) % ROWS).get_center()
			at /= float(maxi(1, cs.size()))
		else:
			var rows: Array = SlotMath.PAYLINES[int(wn["line"])]
			var mid := mini(int(wn["count"]) - 1, 2)
			at = _cell(mid, int(rows[mid])).get_center()
		var t := Game.money_short(line_paid(wn))
		if float(wn.get("x", 1.0)) > 1.0:
			t += " " + x_text(float(wn["x"]))
		var fs := int(clampf(_cell(0, 0).size.y * 0.32, 15.0, 30.0))
		var tf := UI.caps_font(t)
		var tw := tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var r := Rect2(at - Vector2(tw * 0.5 + 10.0, fs * 0.5 + 5.0), Vector2(tw + 20.0, fs + 10.0))
		ci.draw_colored_polygon(UI.rounded_rect_poly(r, r.size.y * 0.5), Color(UI.INK, 0.88))
		ci.draw_polyline(closed(UI.rounded_rect_poly(r, r.size.y * 0.5)), UI.GOLD, 1.5, true)
		ci.draw_string(tf, Vector2(r.position.x, r.get_center().y + float(fs) * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, UI.GOLD)

	func _shown_lines() -> Array:
		## The win lines lit right now (all of them, or the one being shown).
		if _show_line == -1 or _res.is_empty():
			return []
		var wins: Array = _res.get("wins", [])
		if _show_line == -2:
			return wins
		return [wins[_show_line]] if _show_line < wins.size() else []

	func _draw_desk_over(ci: Control, w: Rect2) -> void:
		## A computer: the payline lamps, the lines, the meter, the belly's
		## line and any banner, all over the cabinet.
		var list := _shown_lines() if _banner_t <= 0.0 else []   # the lines wait under a banner
		var on := {}
		if cluster:
			list = []   # a cluster's cells light up on the reels: no lamps, no lines
		for wn in list:
			on[int(wn["line"])] = true
		var blink := 1.0 if Motion.reduced() else 0.7 + 0.3 * sin(_pulse * 9.0)
		if float(_L["lamp"]) > 0.0:
			for i in SlotMath.LINES:
				if on.has(i):
					SlotsPage.Cab.lamp(ci, SlotsPage.Cab.lamp_rect(_L, i), i + 1, blink, _st)
		for wn in list:
			var line := int(wn["line"])
			var rows: Array = SlotMath.PAYLINES[line]
			var pts := PackedVector2Array()
			var lr := SlotsPage.Cab.lamp_rect(_L, line) if float(_L["lamp"]) > 0.0 else Rect2()
			pts.append(Vector2(lr.end.x, lr.get_center().y) if line < 10 and lr.size.x > 0.0 else Vector2(w.position.x, _cell(0, int(rows[0])).get_center().y))
			for r in REELS:
				pts.append(_cell(r, int(rows[r])).get_center())
			pts.append(Vector2(lr.position.x, lr.get_center().y) if line >= 10 and lr.size.x > 0.0 else Vector2(w.end.x, _cell(4, int(rows[4])).get_center().y))
			ci.draw_polyline(pts, Color(UI.VIGNETTE, 0.55), 10.0, true)
			ci.draw_polyline(pts, Color(UI.GOLD, 0.14), 18.0, true)
			ci.draw_polyline(pts, Color(UI.GOLD, 0.32), 8.0, true)
			ci.draw_polyline(pts, UI.GOLD, 4.0, true)
			ci.draw_polyline(pts, Color(UI.BRASS_GLINT, 0.85), 1.4, true)
		if _banner_t <= 0.0:
			_draw_win_tag(ci)
		# The meter: bet, the win (Tanker, counting up), lines or free spins.
		var win_t := Game.money_short(_meter_at) if _meter_to > 0.0 else "0"
		var left := ["BET", bet_text]
		var right := ["FREE", str(_free_left)] if _free_left > 0 else (["GRID", "%d×%d" % [REELS, ROWS]] if cluster else ["LINES", str(SlotMath.LINES)])
		if tumble:
			# The Reef: the multiplier in the right window (the free spins left take the bet's).
			if _free_left > 0:
				left = ["FREE", str(_free_left)]
			right = ["MULTIPLIER", x_text(meter)]
			for gr in SlotsPage.Cab.gauge_rects(_L):
				SlotsPage.Cab.gauge(ci, gr, meter_frac(meter), _mglow, _st)
		SlotsPage.Cab.meter_values(ci, _L, _st, left, ["WIN", win_t], right, _lit)
		# The belly: what just happened, in one short line.
		var be: Rect2 = _L["belly"]
		var info := _info_text()
		if info == "":
			# At rest the belly carries the lobby's line for this machine, printed in its trim.
			var vs := int(clampf(be.size.y * 0.3, 11.0, 24.0))
			ci.draw_string(UI.DISPLAY, Vector2(be.position.x, be.get_center().y + float(vs) * 0.36), SlotsPage.Cab.lobby_sub(theme_id), HORIZONTAL_ALIGNMENT_CENTER, be.size.x, vs, Color(_st["trim_hi"], 0.55))
		else:
			var fs := int(clampf(be.size.y * 0.34, 12.0, 26.0))
			var hot := _hot_info(info)
			ci.draw_string(UI.SEMI, Vector2(be.position.x, be.get_center().y + float(fs) * 0.36), info, HORIZONTAL_ALIGNMENT_CENTER, be.size.x, fs, UI.GOLD if hot else Color(UI.TEXT, 0.8))

	func _info_text() -> String:
		if _spinning.has(true):
			return "Good luck"
		var wins: Array = _res.get("wins", [])
		var what := "cluster" if cluster else "winning line"
		if _tum_phase != "" and _tum_i >= 0:
			var sum := 0.0
			for wi in _steps[_tum_i]["wins"]:
				sum += line_paid(wins[int(wi)])
			return "Tumble %d · %s" % [_tum_i + 1, Game.money_short(sum)]
		if _tum_over and _banner_t <= 0.0:
			if int(_res.get("scatter", 0)) >= 3 and wins.is_empty():
				return "Scatter · %d anywhere" % int(_res.get("scatter", 0))
			if not wins.is_empty():
				return "Won %s · %d tumble%s" % [Game.money_short(float(_res.get("paid", 0.0))), _steps.size(), "" if _steps.size() == 1 else "s"]
		if _banner_t > 0.0 and wins.size() > 0:
			return "%d %s%s" % [wins.size(), what, "" if wins.size() == 1 else "s"]   # the lines wait under the sign
		if _show_line >= 0 and _show_line < wins.size() and cluster:
			var wc: Dictionary = wins[_show_line]
			var cx := (" " + x_text(float(wc["x"]))) if float(wc.get("x", 1.0)) > 1.0 else ""
			return "Cluster · %d × %s · %s%s" % [int(wc["count"]), String(wc["symbol"]).capitalize(), Game.money_short(line_paid(wc)), cx]
		if _show_line >= 0 and _show_line < wins.size():
			var wn: Dictionary = wins[_show_line]
			var xs := (" " + x_text(float(wn["x"]))) if float(wn.get("x", 1.0)) > 1.0 else ""
			return "Line %d · %d × %s · %s%s" % [int(wn["line"]) + 1, int(wn["count"]), String(wn["symbol"]).capitalize(), Game.money_short(line_paid(wn)), xs]
		if _show_line == -2 and int(_res.get("scatter", 0)) >= 3 and wins.is_empty():
			return "Scatter · %d anywhere" % int(_res.get("scatter", 0))
		if _show_line == -2:
			return "%d %s%s" % [wins.size(), what, "" if wins.size() == 1 else "s"]
		if _free_left > 0 and _free_won > 0.0:
			return "Total won · " + Game.money_short(_free_won)
		if not _res.is_empty() and float(_res.get("total", 0.0)) <= 0.0:
			return "No win"
		if cluster:
			return "" if _desk else "Clusters of %d+" % SlotMath.CLUSTER_MIN
		return "" if _desk else "%d lines" % SlotMath.LINES

	static func _hot_info(info: String) -> bool:
		## The info line is about a win (gold), not a hint (grey).
		for w in ["Line", "Scatter", "Cluster", "Tumble", "Won"]:
			if info.begins_with(w):
				return true
		return false

	func line_paid(wn: Dictionary) -> float:
		## One line's share of what the spin really paid (after the jackpot's
		## share and any cap), so the lines shown add up to the meter.
		var raw := float(_res.get("scatter_pay", 0.0))
		for w in _res.get("wins", []):
			raw += float(w["pay"])
		if raw <= 0.0:
			return 0.0
		return float(wn["pay"]) * float(_res.get("paid", 0.0)) / raw

	func _is_hl(r: int, row: int) -> bool:
		if _tum_phase == "show":
			return _hl_cells.has(r * ROWS + row)
		if _show_line == -1 or _res.is_empty():
			return false
		if String(cells[r][row]) == "scatter" and int(_res.get("scatter", 0)) >= 3:
			return true
		if _tum_over:
			return false   # the winning groups have tumbled away: only the scatters stay lit
		var wins: Array = _res.get("wins", [])
		var list: Array = wins if _show_line == -2 else ([wins[_show_line]] if _show_line < wins.size() else [])
		for wn in list:
			if cluster:
				if (wn["cells"] as Array).has(r * ROWS + row):
					return true
				continue
			var rows: Array = SlotMath.PAYLINES[int(wn["line"])]
			if r < int(wn["count"]) and int(rows[r]) == row:
				return true
		return false

	func _draw_lines(ci: CanvasItem, w: Rect2) -> void:
		if _show_line == -1 or _res.is_empty() or cluster:
			return   # (a cluster's cells light up on the reels instead)
		var wins: Array = _res.get("wins", [])
		var list: Array = []
		if _show_line == -2:
			list = wins
		elif _show_line < wins.size():
			list = [wins[_show_line]]
		for wn in list:
			var rows: Array = SlotMath.PAYLINES[int(wn["line"])]
			var pts := PackedVector2Array()
			pts.append(Vector2(w.position.x - 4.0, _cell(0, int(rows[0])).get_center().y))
			for r in REELS:
				pts.append(_cell(r, int(rows[r])).get_center())
			pts.append(Vector2(w.end.x + 4.0, _cell(4, int(rows[4])).get_center().y))
			# A glowing line: a soft halo, a gold band, a bright core.
			ci.draw_polyline(pts, Color(UI.INK, 0.6), 9.0, true)
			ci.draw_polyline(pts, Color(UI.GOLD, 0.16), 14.0, true)
			ci.draw_polyline(pts, Color(UI.GOLD, 0.35), 7.0, true)
			ci.draw_polyline(pts, UI.GOLD, 3.5, true)
			ci.draw_polyline(pts, Color(UI.FLASH, 0.75), 1.2, true)
			# The line number on the left edge, like a real machine.
			var lp := pts[0]
			ci.draw_circle(lp, 13.0, Color(UI.INK, 0.8))
			ci.draw_circle(lp, 11.5, UI.GOLD)
			ci.draw_arc(lp, 9.5, PI * 1.1, PI * 1.9, 10, Color(UI.FLASH, 0.7), 1.2, true)
			ci.draw_string(UI.SEMI, lp + Vector2(-11, 5), str(int(wn["line"]) + 1), HORIZONTAL_ALIGNMENT_CENTER, 22, 13, UI.INK)

	func _draw_tape(ci: CanvasItem, r: int, col_r: Rect2, ch: float) -> void:
		var pos := float(_pos[r])
		var tape: Array = _tape[r]
		var first := int(floor(pos))
		var frac := pos - float(first)
		# Speed blur: stretch the symbols and fade them while fast.
		var left := float(_len[r]) - pos
		var fast := clampf(left / 6.0, 0.0, 1.0)
		for k in range(-1, ROWS + 1):
			var idx := first + k
			if idx < 0 or idx >= tape.size():
				continue
			# Tape runs downwards: later symbols come in from the top.
			var y := col_r.position.y + (float(ROWS - 1 - k) + frac) * ch
			var ins := minf(6.0, ch * 0.1)
			var cell := Rect2(Vector2(col_r.position.x + ins * 0.66, y + ins), Vector2(col_r.size.x - ins * 1.33, ch - ins * 2.0))
			if cell.end.y < col_r.position.y or cell.position.y > col_r.end.y:
				continue
			var stretch := 1.0 + 0.45 * fast
			var sr := Rect2(cell.get_center() - Vector2(cell.size.x * 0.5, cell.size.y * 0.5 * stretch), Vector2(cell.size.x, cell.size.y * stretch))
			SlotMachine.draw_symbol(ci, String(tape[idx]), sr, 1.0 - 0.45 * fast, fast == 0.0 or fast == 1.0 or sr.size.x <= sr.size.y)
		# Motion streaks.
		if fast > 0.2:
			for i in 3:
				var x := col_r.position.x + col_r.size.x * (0.25 + 0.25 * i)
				ci.draw_line(Vector2(x, col_r.position.y), Vector2(x, col_r.end.y), Color(UI.TEXT, 0.04 * fast), 2.0)

	static var _pics := {}   # symbols already drawn: "name|size" -> Pen.Picture

	static func draw_symbol(ci: CanvasItem, sym: String, r: Rect2, alpha: float, steady := true) -> void:
		## Every symbol, drawn to fit r (any size). alpha fades it. One drawn
		## before at this size is only put in place (speed round 2): reels turn
		## every frame. steady false: a size that changes from frame to frame.
		var u := minf(r.size.x, r.size.y)
		if u < 2.0:
			return   # a reel not laid out yet (or squeezed shut): its font sizes would be 0 or less
		if not steady or sym == "seven":   # the 7 is all text, one job already
			_paint_symbol(ci, sym, r, alpha)
			return
		var key := "%s|%.4f" % [sym, u]
		var pic: Pen.Picture = _pics.get(key)
		if pic == null:
			if _pics.size() >= 200:
				_pics.clear()   # a long run of resizes starts over
			pic = Pen.Picture.new()
			_paint_symbol(pic, sym, Rect2(-u * 0.5, -u * 0.5, u, u), 1.0)
			_pics[key] = pic
		pic.put(ci, r.get_center(), alpha)

	static func _paint_symbol(ci, sym: String, r: Rect2, alpha: float) -> void:
		## The drawing itself. Light comes from the top left: a soft shadow
		## down-right, highlights up-left. ci: a CanvasItem or a Pen; every
		## colour's alpha is a plain multiple of `alpha` (draw_symbol needs it).
		var c := r.get_center()
		var u := minf(r.size.x, r.size.y)
		var col: Color = UI.SLOT_COL.get(sym, UI.TEXT)
		if Kit.desktop:
			# A computer: the 7 in the sun's own red, so the reels read as
			# Sol's palette, not stock clip art.
			if sym == "seven":
				col = UI.RED.lerp(UI.SLOT_COL["seven"], 0.25)
		col.a *= alpha
		var ink := Color(UI.INK, alpha)
		var shade := Color(col.darkened(0.28), alpha)
		var light := Color(col.lightened(0.35), alpha)
		if sym == "lemon":
			shade = Color(col.darkened(0.1), alpha)   # yellow goes muddy if shaded hard
			light = Color(col.lightened(0.22), alpha)
		var shadow := Color(UI.INK, 0.45 * alpha)
		var hi := Color(UI.FLASH, 0.7 * alpha)
		var sh := Vector2(u * 0.035, u * 0.05)   # shadow offset
		var lw := maxf(1.0, u * 0.025)          # outline width
		match sym:
			"sun":
				ci.draw_circle(c, u * 0.47, Color(col, 0.12 * alpha))
				for i in 16:
					var a := TAU * float(i) / 16.0
					var long := i % 2 == 0
					var r1 := u * 0.3
					var r2 := u * (0.47 if long else 0.39)
					var wd := 0.09 if long else 0.07
					var tip := c + Vector2(cos(a), sin(a)) * r2
					var b1 := c + Vector2(cos(a - wd), sin(a - wd)) * r1
					var b2 := c + Vector2(cos(a + wd), sin(a + wd)) * r1
					ci.draw_colored_polygon(PackedVector2Array([b1 + sh, tip + sh, b2 + sh]), shadow)
					ci.draw_colored_polygon(PackedVector2Array([b1, tip, b2]), col if long else shade)
				ci.draw_circle(c + sh, u * 0.29, shadow)
				ci.draw_circle(c, u * 0.29, shade)
				ci.draw_circle(c + Vector2(-u * 0.02, -u * 0.02), u * 0.26, col)
				ci.draw_circle(c + Vector2(-u * 0.06, -u * 0.06), u * 0.17, Color(light, 0.55 * alpha))
				ci.draw_arc(c, u * 0.29, 0.0, TAU, 32, Color(UI.GOLD, 0.8 * alpha), lw, true)
				ci.draw_circle(c + Vector2(-u * 0.1, -u * 0.1), u * 0.06, hi)
			"crown":
				var b := u * 0.42
				var pts := PackedVector2Array([
					c + Vector2(-b, b * 0.55), c + Vector2(-b, -b * 0.35), c + Vector2(-b * 0.5, b * 0.05),
					c + Vector2(0, -b * 0.6), c + Vector2(b * 0.5, b * 0.05), c + Vector2(b, -b * 0.35), c + Vector2(b, b * 0.55)])
				var shp := PackedVector2Array()
				for p in pts:
					shp.append(p + sh)
				ci.draw_colored_polygon(shp, shadow)
				rgrad(ci, pts, c.y - b * 0.6, c.y + b * 0.55, light, shade)
				ci.draw_polyline(closed(pts), Color(UI.INK, 0.55 * alpha), lw, true)
				# The band with set stones.
				var band := Rect2(c + Vector2(-b, b * 0.28), Vector2(b * 2.0, b * 0.27))
				ci.draw_rect(band, shade)
				ci.draw_line(band.position, Vector2(band.end.x, band.position.y), Color(light, 0.8 * alpha), lw)
				for k in [-0.55, 0.0, 0.55]:
					var gc := c + Vector2(b * k, b * 0.415)
					var gcol: Color = UI.RED if k == 0.0 else UI.SLOT_COL["wild"]
					ci.draw_circle(gc, u * 0.045, Color(gcol, alpha))
					ci.draw_circle(gc + Vector2(-u * 0.012, -u * 0.012), u * 0.015, hi)
				for p in [Vector2(-b, -b * 0.35), Vector2(0, -b * 0.6), Vector2(b, -b * 0.35)]:
					ci.draw_circle(c + p, u * 0.065, col)
					ci.draw_circle(c + p + Vector2(-u * 0.018, -u * 0.018), u * 0.022, hi)
			"bar":
				var br := Rect2(c - Vector2(u * 0.44, u * 0.21), Vector2(u * 0.88, u * 0.42))
				ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(br.position + sh, br.size), u * 0.08), shadow)
				ci.draw_colored_polygon(UI.rounded_rect_poly(br, u * 0.08), Color(UI.INK, 0.9 * alpha))
				var face := br.grow(-u * 0.035)
				var fp := UI.rounded_rect_poly(face, u * 0.06)
				rgrad(ci, fp, face.position.y, face.end.y, light, shade)
				ci.draw_rect(Rect2(face.position + Vector2(u * 0.03, u * 0.02), Vector2(face.size.x - u * 0.06, face.size.y * 0.16)), Color(UI.FLASH, 0.35 * alpha))
				var fs := int(u * 0.3)
				ci.draw_string(UI.DISPLAY, Vector2(br.position.x + 1.0, c.y + u * 0.11 + 1.0), "BAR", HORIZONTAL_ALIGNMENT_CENTER, br.size.x, fs, Color(UI.TEXT, 0.35 * alpha))
				ci.draw_string(UI.DISPLAY, Vector2(br.position.x, c.y + u * 0.11), "BAR", HORIZONTAL_ALIGNMENT_CENTER, br.size.x, fs, ink)
			"seven":
				var fs := int(u * 0.86)
				var base := Vector2(r.position.x, c.y + u * 0.32)
				var o := maxf(1.5, u * 0.035)
				ci.draw_string(UI.DISPLAY, base + sh * 1.6, "7", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, shadow)
				# A dark outline all round, a deep bevel below, the face, a lit edge above.
				for d in [Vector2(-o, 0), Vector2(o, 0), Vector2(0, -o), Vector2(0, o), Vector2(-o, -o), Vector2(o, o), Vector2(-o, o), Vector2(o, -o)]:
					ci.draw_string(UI.DISPLAY, base + d, "7", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, ink)
				ci.draw_string(UI.DISPLAY, base + Vector2(0, o * 0.8), "7", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, shade)
				ci.draw_string(UI.DISPLAY, base + Vector2(-o * 0.5, -o * 0.5), "7", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, light)
				ci.draw_string(UI.DISPLAY, base, "7", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)
			"bell":
				var b := u * 0.36
				var pts := PackedVector2Array()
				for i in 15:
					var a := PI + PI * float(i) / 14.0
					pts.append(c + Vector2(cos(a) * b * 0.75, sin(a) * b * 0.9 - b * 0.05))
				pts.append(c + Vector2(b * 0.85, b * 0.4))
				pts.append(c + Vector2(b, b * 0.58))
				pts.append(c + Vector2(-b, b * 0.58))
				pts.append(c + Vector2(-b * 0.85, b * 0.4))
				var shp := PackedVector2Array()
				for p in pts:
					shp.append(p + sh)
				ci.draw_colored_polygon(shp, shadow)
				ci.draw_circle(c + Vector2(0, b * 0.74) + sh, u * 0.085, shadow)
				ci.draw_circle(c + Vector2(0, b * 0.74), u * 0.085, shade)
				rgrad(ci, pts, c.y - b, c.y + b * 0.6, light, shade)
				# A shine down the left side and the rolled lip.
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-b * 0.45, -b * 0.6), c + Vector2(-b * 0.25, -b * 0.75), c + Vector2(-b * 0.45, b * 0.3), c + Vector2(-b * 0.65, b * 0.3)]), Color(UI.FLASH, 0.35 * alpha))
				ci.draw_rect(Rect2(c + Vector2(-b, b * 0.46), Vector2(b * 2.0, b * 0.12)), Color(col.darkened(0.15), alpha))
				ci.draw_line(c + Vector2(-b, b * 0.46), c + Vector2(b, b * 0.46), Color(light, 0.9 * alpha), lw)
				ci.draw_polyline(closed(pts), Color(UI.INK, 0.5 * alpha), lw, true)
				ci.draw_circle(c + Vector2(0, -b * 0.98), u * 0.055, col)
				ci.draw_circle(c + Vector2(-u * 0.015, -b * 1.0), u * 0.02, hi)
			"cherry":
				var b := u * 0.18
				var stem := Color(UI.UP.darkened(0.25), alpha)
				var top := c + Vector2(b * 0.4, -b * 2.0)
				ci.draw_line(c + Vector2(-b, b * 0.5), top, stem, maxf(1.5, u * 0.045), true)
				ci.draw_line(c + Vector2(b * 1.2, b * 0.8), top, stem, maxf(1.5, u * 0.045), true)
				# A leaf off the top of the stems.
				var leaf := PackedVector2Array([top, top + Vector2(b * 0.7, -b * 0.55), top + Vector2(b * 1.5, -b * 0.35), top + Vector2(b * 0.8, b * 0.05)])
				ci.draw_colored_polygon(leaf, Color(UI.UP, alpha))
				ci.draw_line(top, top + Vector2(b * 1.3, -b * 0.3), Color(UI.UP.darkened(0.3), alpha), maxf(1.0, u * 0.015), true)
				for cc in [c + Vector2(-b, b * 0.95), c + Vector2(b * 1.2, b * 1.25)]:
					ci.draw_circle(cc + sh, b * 1.08, shadow)
					ci.draw_circle(cc, b * 1.08, shade)
					ci.draw_circle(cc + Vector2(-b * 0.1, -b * 0.12), b * 0.92, col)
					ci.draw_circle(cc + Vector2(-b * 0.38, -b * 0.4), b * 0.26, hi)
			"lemon":
				# A plump oval drawn out to a point at each end, tipped a little.
				var outer := PackedVector2Array()
				var tilt := -0.18
				for i in 40:
					var a := TAU * float(i) / 40.0
					var ca := cos(a)
					var x := ca * u * 0.33 + signf(ca) * u * 0.13 * pow(absf(ca), 10.0)
					var y := sin(a) * u * 0.26 * (1.0 - 0.18 * pow(absf(ca), 4.0))
					outer.append(c + Vector2(x * cos(tilt) - y * sin(tilt), x * sin(tilt) + y * cos(tilt)))
				var shp := PackedVector2Array()
				for p in outer:
					shp.append(p + sh)
				ci.draw_colored_polygon(shp, shadow)
				rgrad(ci, outer, c.y - u * 0.3, c.y + u * 0.3, light, shade)
				# Pitted skin, a soft shine up top, and a bright glint.
				for d in [Vector2(-0.16, 0.02), Vector2(0.05, 0.1), Vector2(0.19, -0.02), Vector2(-0.04, 0.16), Vector2(0.14, 0.13)]:
					ci.draw_circle(c + d * u, maxf(0.8, u * 0.012), Color(UI.INK, 0.14 * alpha))
				var hl := PackedVector2Array()
				for i in 16:
					var a := TAU * float(i) / 16.0
					hl.append(c + Vector2(-u * 0.05, -u * 0.1) + Vector2(cos(a) * u * 0.16, sin(a) * u * 0.06).rotated(tilt))
				ci.draw_colored_polygon(hl, Color(light.lightened(0.3), 0.55 * alpha))
				ci.draw_circle(c + Vector2(-u * 0.12, -u * 0.1), maxf(1.0, u * 0.03), Color(UI.TEXT, 0.85 * alpha))
				ci.draw_polyline(closed(outer), Color(UI.INK, 0.4 * alpha), lw, true)
			"wild":
				var wr := Rect2(c - Vector2(u * 0.46, u * 0.3), Vector2(u * 0.92, u * 0.6))
				ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(wr.position + sh, wr.size), u * 0.1), shadow)
				var wp := UI.rounded_rect_poly(wr, u * 0.1)
				rgrad(ci, wp, wr.position.y, wr.end.y, light, shade)
				ci.draw_polyline(closed(wp), Color(UI.GOLD, alpha), maxf(1.5, u * 0.035), true)
				ci.draw_polyline(closed(UI.rounded_rect_poly(wr.grow(-u * 0.05), u * 0.07)), Color(UI.FLASH, 0.4 * alpha), lw, true)
				ci.draw_string(UI.DISPLAY, Vector2(wr.position.x + 1.0, c.y + u * 0.11 + 1.0), "WILD", HORIZONTAL_ALIGNMENT_CENTER, wr.size.x, int(u * 0.29), Color(UI.TEXT, 0.4 * alpha))
				ci.draw_string(UI.DISPLAY, Vector2(wr.position.x, c.y + u * 0.11), "WILD", HORIZONTAL_ALIGNMENT_CENTER, wr.size.x, int(u * 0.29), ink)
				# Two small sparkles on the corners.
				for sp in [wr.position + Vector2(u * 0.08, u * 0.02), wr.end - Vector2(u * 0.08, u * 0.02)]:
					var sz := u * 0.06
					ci.draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -sz), sp + Vector2(sz * 0.3, 0), sp + Vector2(0, sz), sp + Vector2(-sz * 0.3, 0)]), hi)
					ci.draw_colored_polygon(PackedVector2Array([sp + Vector2(-sz, 0), sp + Vector2(0, -sz * 0.3), sp + Vector2(sz, 0), sp + Vector2(0, sz * 0.3)]), hi)
			"scatter":
				ci.draw_circle(c, u * 0.48, Color(col, 0.14 * alpha))
				var outer := PackedVector2Array()
				var inner := PackedVector2Array()
				for i in 16:
					var a := -PI / 2.0 + TAU * float(i) / 16.0
					outer.append(c + Vector2(cos(a), sin(a)) * u * (0.46 if i % 2 == 0 else 0.23))
					inner.append(c + Vector2(cos(a), sin(a)) * u * (0.33 if i % 2 == 0 else 0.17))
				var shp := PackedVector2Array()
				for p in outer:
					shp.append(p + sh)
				ci.draw_colored_polygon(shp, shadow)
				ci.draw_colored_polygon(outer, shade)
				rgrad(ci, inner, c.y - u * 0.33, c.y + u * 0.33, light, col)
				ci.draw_polyline(closed(outer), Color(UI.GOLD, 0.8 * alpha), lw, true)
				var pill := Rect2(c - Vector2(u * 0.2, u * 0.085), Vector2(u * 0.4, u * 0.17))
				ci.draw_colored_polygon(UI.rounded_rect_poly(pill, u * 0.08), Color(UI.INK, 0.85 * alpha))
				ci.draw_string(UI.SEMI, Vector2(pill.position.x, pill.position.y + pill.size.y * 0.8), "FREE", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, int(maxf(8.0, u * 0.13)), Color(UI.GOLD, alpha))


# ===================================================================================

class Cab:
	## A computer's slot cabinet (Kit.desktop), shared by the three machines
	## and Sun Forge: the room round it, the body with its trim, the lit
	## topper, the win meter, the reel window's bezel, payline lamps, the belly
	## glass and the deck. All static: drawn once per size into a layer behind
	## the reels. Each machine has its own character (style()).

	static func style(id: String) -> Dictionary:
		## The cabinet's colours, all from UI tokens. Classic: oxblood and
		## brass. Reef: sea glass with teal neon and chrome. Vault: brushed
		## steel. Forge: dark iron, molten seams and brass.
		var d := _style(id)
		d["id"] = id
		return d

	static func _style(id: String) -> Dictionary:
		match id:
			"neon":
				return {"hi": UI.HAZE.lerp(UI.SKY, 0.2), "lo": UI.SIDE, "trim_lo": UI.DIM.darkened(0.2), "trim_hi": UI.TEXT, "glint": UI.TEXT,
					"neon": UI.NEON_TEAL, "bulb": UI.NEON_TEAL.lerp(UI.TEXT, 0.3), "led": UI.NEON_TEAL, "art": "waves", "drum": "dark"}
			"vault":
				return {"hi": UI.SUB.darkened(0.42), "lo": UI.TRACK.darkened(0.62), "trim_lo": UI.DIM.darkened(0.3), "trim_hi": UI.TEXT, "glint": UI.TEXT,
					"neon": UI.BULB_ON, "bulb": UI.BULB_ON, "led": UI.BULB_ON, "art": "dial", "drum": "steel"}
			"forge":
				return {"hi": UI.RAISED.lerp(UI.SIDE, 0.45), "lo": UI.INK, "trim_lo": UI.BRASS_LO, "trim_hi": UI.BRASS_HI, "glint": UI.BRASS_GLINT,
					"neon": UI.NEON, "bulb": UI.BULB_ON, "led": UI.GOLD, "art": "forge", "drum": "dark"}
		return {"hi": UI.RED.lerp(UI.WALNUT_DARK, 0.74), "lo": UI.WALNUT_DARK.darkened(0.35), "trim_lo": UI.BRASS_LO, "trim_hi": UI.BRASS_HI, "glint": UI.BRASS_GLINT,
			"neon": UI.NEON, "bulb": UI.BULB_ON, "led": UI.NEON, "art": "sun", "drum": "ivory"}

	static func layout(s: Vector2, aspect: float, lamps := true) -> Dictionary:
		## Where every part goes in a stage of size s. aspect is the reel
		## window's width over its height. The cabinet takes the stage's
		## height and is never wider than most of its width.
		## (1.11.x: slimmer chrome, so the reels take about two thirds of the
		## height, up from just over half.)
		var m := clampf(s.y * 0.016, 6.0, 18.0)
		var h := s.y - m * 2.0
		const K_TOP := 0.115
		const K_GAP := 0.012
		const K_METER := 0.07
		const K_BELLY := 0.06
		const K_DECK := 0.035
		var k_win := 1.0 - K_TOP - K_GAP * 4.0 - K_METER - K_BELLY - K_DECK
		var hw := h * k_win
		var ft := clampf(h * 0.02, 7.0, 20.0)                  # the body's edge
		var lamp := clampf(hw * 0.085, 20.0, 44.0) if lamps else 0.0
		var side := ft * 1.6 + lamp + ft * 0.9                  # body edge to the reels, each side
		var ww := hw * aspect
		var maxw := s.x * 0.96
		if ww + side * 2.0 > maxw:
			ww = maxw - side * 2.0
			hw = ww / aspect
			h = hw / k_win
		var cw := ww + side * 2.0
		var x0 := floorf((s.x - cw) * 0.5)
		var y := floorf((s.y - h) * 0.5)
		var L := {"h": h, "ft": ft, "lamp": lamp, "side": side}
		L["top"] = Rect2(x0 + cw * 0.015, y, cw * 0.97, h * K_TOP)
		y += h * K_TOP
		var body_top := y - ft
		y += h * K_GAP
		L["meter"] = Rect2(x0 + side, y, ww, h * K_METER)
		y += h * K_METER + h * K_GAP
		L["win"] = Rect2(x0 + side, y, ww, hw)
		y += hw + h * K_GAP
		L["belly"] = Rect2(x0 + side, y, ww, h * K_BELLY)
		y += h * K_BELLY + h * K_GAP
		L["body"] = Rect2(x0, body_top, cw, y - body_top)
		L["deck"] = Rect2(x0 - cw * 0.025, y, cw * 1.05, h * K_DECK)
		L["floor"] = y + h * K_DECK
		return L

	static func win_banner(ci: CanvasItem, br: Rect2, title: String, sub: String, t: float, big: bool, neon: Color) -> void:
		## A computer's win sign over the reels: a walnut box in brass, a row
		## of bulbs round it (chasing, or flashing on a big win), the title in
		## neon and the amount in gold. Fades with its layer's modulate.
		if br.size.x < 60.0 or br.size.y < 40.0 or title == "":
			return
		var c := br.get_center()
		if not Motion.reduced():
			for i in 14:
				var ang := t * 0.6 + TAU * float(i) / 14.0
				var r := br.size.y * 1.2   # the rays stay round the sign
				ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(ang), sin(ang)) * r, c + Vector2(cos(ang + 0.11), sin(ang + 0.11)) * r]), Color(UI.GOLD, 0.07))
		ci.draw_texture_rect(CasinoDecor.radial_texture(1.4), br.grow(br.size.y * 0.35), false, Color(neon, 0.18))
		var rad := minf(18.0, br.size.y * 0.16)
		ci.draw_colored_polygon(UI.rounded_rect_poly(br.grow(3.0).grow_side(SIDE_BOTTOM, 3.0), rad + 3.0), Color(UI.VIGNETTE, 0.8))
		SlotsPage.SlotMachine.rgrad(ci, UI.rounded_rect_poly(br, rad), br.position.y, br.end.y, UI.WALNUT_DARK, UI.WALNUT_DARK.darkened(0.45))
		var fw := clampf(br.size.y * 0.035, 3.0, 6.0)
		CasinoDecor.brass_rect(ci, br, rad, fw)
		var sp := clampf(br.size.y * 0.11, 14.0, 24.0)
		var band := br.grow(-fw - sp * 0.45)
		var phase := int(t * 12.0)
		if Motion.reduced():
			phase = 0   # all lit, still
		elif big:
			phase = -1 if int(t * 6.0) % 2 == 0 else -2   # about 3 Hz
		CasinoDecor.bulbs(ci, band, sp, phase, UI.BULB_ON)
		var pane := band.grow(-sp * 0.5)
		ci.draw_colored_polygon(UI.rounded_rect_poly(pane, minf(10.0, pane.size.y * 0.12)), Color(UI.VIGNETTE, 0.92))
		SlotsPage.SlotMachine.vgrad(ci, Rect2(Vector2(pane.position.x, pane.get_center().y), Vector2(pane.size.x, pane.size.y * 0.5)), Color(neon, 0.0), Color(neon, 0.1))
		var f: Font = UI.DISPLAY
		var has_sub := sub != ""
		var ts := int(pane.size.y * (0.42 if has_sub else 0.55))
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		if tw > pane.size.x * 0.88:
			ts = int(float(ts) * pane.size.x * 0.88 / tw)
		var ty := pane.position.y + pane.size.y * (0.47 if has_sub else 0.5) + float(ts) * (0.0 if has_sub else 0.36)
		CasinoDecor.neon_text(ci, f, Vector2(pane.position.x, ty), title, ts, neon, 1.0, pane.size.x)
		if has_sub:
			var ss := int(pane.size.y * 0.27)
			var sw := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
			if sw > pane.size.x * 0.88:
				ss = int(float(ss) * pane.size.x * 0.88 / sw)
			var sy := pane.position.y + pane.size.y * 0.84
			ci.draw_string_outline(f, Vector2(pane.position.x, sy), sub, HORIZONTAL_ALIGNMENT_CENTER, pane.size.x, ss, int(maxf(3.0, ss * 0.2)), Color(UI.GOLD, 0.18))
			ci.draw_string(f, Vector2(pane.position.x, sy), sub, HORIZONTAL_ALIGNMENT_CENTER, pane.size.x, ss, UI.GOLD)
		SlotsPage.SlotMachine.vgrad(ci, Rect2(pane.position, Vector2(pane.size.x, pane.size.y * 0.25)), Color(UI.TEXT, 0.06), Color(UI.TEXT, 0.0))

	static func lobby_sub(id: String) -> String:
		## The lobby's subtitle for a machine ("Steady wins"), in capitals for the belly glass.
		for g in CasinoPage.GAMES:
			if String(g[0]) == id:
				return String(g[2]).to_upper()
		return ""

	static func lamp_rect(L: Dictionary, line: int) -> Rect2:
		## Payline lamp `line` (0..19): 1 to 10 down the left, 11 to 20 down the right.
		var w: Rect2 = L["win"]
		var lamp: float = L["lamp"]
		var ft: float = L["ft"]
		var j := line % 10
		var step := w.size.y / 10.0
		var hh := minf(lamp * 0.62, step - 3.0)
		var x := w.position.x - ft * 0.9 - lamp if line < 10 else w.end.x + ft * 0.9
		return Rect2(Vector2(x, w.position.y + step * (float(j) + 0.5) - hh * 0.5), Vector2(lamp, hh))

	static func gauge_rects(L: Dictionary) -> Array:
		## The Reef's two meter tubes, where the payline lamps would be.
		if not bool(L.get("gauge", false)):
			return []
		var w: Rect2 = L["win"]
		var lamp: float = L["lamp"]
		var ft: float = L["ft"]
		var tw := lamp * 0.62
		var y0 := w.position.y + ft * 0.3
		var h := w.size.y - ft * 0.6
		return [Rect2(Vector2(w.position.x - ft * 0.9 - lamp * 0.5 - tw * 0.5, y0), Vector2(tw, h)),
			Rect2(Vector2(w.end.x + ft * 0.9 + lamp * 0.5 - tw * 0.5, y0), Vector2(tw, h))]

	static func gauge_housing(ci: CanvasItem, r: Rect2, L: Dictionary, st: Dictionary) -> void:
		## A meter tube's glass, drawn once: dark, trimmed, with ticks at ×2, ×5 and ×10.
		var rad := r.size.x * 0.5
		ci.draw_colored_polygon(UI.rounded_rect_poly(r.grow(2.0), rad + 2.0), Color(UI.VIGNETTE, 0.9))
		trim(ci, r.grow(2.0), rad + 2.0, maxf(2.0, float(L["ft"]) * 0.22), st["trim_lo"], st["trim_hi"], st["glint"])
		ci.draw_colored_polygon(UI.rounded_rect_poly(r.grow(-1.0), rad - 1.0), UI.VIGNETTE)
		for tx in [2.0, 5.0, 10.0]:
			var y := r.end.y - rad - (r.size.y - rad * 2.0) * SlotsPage.SlotMachine.meter_frac(tx)
			ci.draw_line(Vector2(r.position.x + 2.0, y), Vector2(r.position.x + r.size.x * 0.32, y), Color(st["trim_hi"], 0.35), 1.0)

	static func gauge(ci: CanvasItem, r: Rect2, frac: float, glow: float, st: Dictionary) -> void:
		## The tube's live fill: the reef's neon rising from the foot, brighter as it glows.
		var rad := r.size.x * 0.5
		var inner := r.grow(-3.0)
		var ir := inner.size.x * 0.5
		var fh := ir * 2.0 + (inner.size.y - ir * 2.0) * frac
		var fr := Rect2(Vector2(inner.position.x, inner.end.y - fh), Vector2(inner.size.x, fh))
		var neon: Color = st["neon"]
		ci.draw_texture_rect(CasinoDecor.radial_texture(1.3), fr.grow(r.size.x * (0.6 + 0.5 * glow)), false, Color(neon, 0.12 + 0.2 * glow))
		SlotsPage.SlotMachine.rgrad(ci, UI.rounded_rect_poly(fr, ir), fr.position.y, fr.end.y, neon.lerp(UI.TEXT, 0.35 + 0.3 * glow), Color(neon, 0.55))
		ci.draw_line(Vector2(fr.position.x + ir * 0.55, fr.position.y + ir), Vector2(fr.position.x + ir * 0.55, fr.end.y - ir), Color(UI.TEXT, 0.35), maxf(1.0, ir * 0.25), true)
		ci.draw_polyline(SlotsPage.SlotMachine.closed(UI.rounded_rect_poly(r.grow(-1.0), rad - 1.0)), Color(UI.TEXT, 0.08), 1.0, true)

	static func bulb_inset(L: Dictionary) -> float:
		var t: Rect2 = L["top"]
		return maxf(float(L["ft"]) * 0.75, minf(t.size.y * 0.32, 40.0) * 0.34)

	static func trim(ci: CanvasItem, rect: Rect2, radius: float, width: float, lo: Color, hi: Color, glint: Color) -> void:
		## A bevelled metal frame `width` wide just inside rect, each side lit
		## by how much it faces the top-left light (brass, chrome or steel).
		radius = maxf(radius, width + 1.0)
		if rect.size.x <= radius * 2.0 + 2.0 or rect.size.y <= radius * 2.0 + 2.0:
			return
		var seg := 6
		var outer := UI.rounded_rect_poly(rect, radius, seg)
		var inner := UI.rounded_rect_poly(rect.grow(-width), maxf(0.0, radius - width), seg)
		var angles := PackedFloat32Array()
		for k in 4:
			var base := [-PI / 2.0, 0.0, PI / 2.0, PI][k] as float
			for i in seg + 1:
				angles.append(base + (PI / 2.0) * float(i) / float(seg))
		var n := outer.size()
		for i in n:
			var j := (i + 1) % n
			var ca := lo.lerp(hi, 0.5 + 0.5 * cos(angles[i] - CasinoDecor.LIGHT_ANGLE))
			var cb := lo.lerp(hi, 0.5 + 0.5 * cos(angles[j] - CasinoDecor.LIGHT_ANGLE))
			ci.draw_polygon(PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]), PackedColorArray([ca, cb, cb, ca]))
		var y := rect.position.y + width * 0.35
		ci.draw_line(Vector2(rect.position.x + radius, y), Vector2(rect.end.x - radius, y), Color(glint, 0.4), maxf(1.0, width * 0.25), true)

	static func room(ci: CanvasItem, s: Vector2, L: Dictionary, st: Dictionary) -> void:
		## The dark room: a panelled wall, the cabinets either side in the
		## gloom, a carpet floor, a warm downlight and the vignette.
		var full := Rect2(Vector2.ZERO, s)
		var fl: float = L["floor"]
		var floor_y := minf(fl - float(L["h"]) * 0.06, s.y)
		SlotsPage.SlotMachine.vgrad(ci, Rect2(Vector2.ZERO, Vector2(s.x, floor_y)), UI.VIGNETTE, UI.SIDE.lerp(UI.WALNUT_DARK, 0.25))
		# Wall panels with a thin brass rail at hand height.
		var pw := clampf(s.x / 9.0, 90.0, 220.0)
		var x := fmod(s.x * 0.5, pw) - pw
		while x < s.x:
			ci.draw_line(Vector2(x, 0), Vector2(x, floor_y), Color(UI.VIGNETTE, 0.55), 2.0)
			ci.draw_line(Vector2(x + 2.0, 0), Vector2(x + 2.0, floor_y), Color(UI.WALNUT_GRAIN, 0.05), 1.0)
			x += pw
		var rail_y := floor_y - float(L["h"]) * 0.33
		ci.draw_line(Vector2(0, rail_y), Vector2(s.x, rail_y), Color(UI.BRASS_LO, 0.35), 2.0)
		ci.draw_line(Vector2(0, rail_y - 1.0), Vector2(s.x, rail_y - 1.0), Color(UI.BRASS, 0.12), 1.0)
		if floor_y < s.y:
			CasinoDecor.carpet(ci, Rect2(Vector2(0, floor_y), Vector2(s.x, s.y - floor_y)))
			ci.draw_line(Vector2(0, floor_y), Vector2(s.x, floor_y), Color(UI.VIGNETTE, 0.8), 3.0)
		var body: Rect2 = L["body"]
		var top: Rect2 = L["top"]
		# The neighbours in the bank: whole cabinets a step back, in the gloom.
		var others := ["neon", "vault", "classic", "forge"]
		others.erase(String(st.get("id", "")))
		var k := 0.74
		for sd in [-1, 1]:
			var oid := String(others[0 if sd < 0 else 1])
			var st2 := style(oid)
			var L2 := layout(s, 1.2 if oid == "forge" else 1.8, oid != "forge")
			var b2: Rect2 = L2["body"]
			var gap := body.size.x * 0.05
			# Scaled by k about the origin, then moved beside this cabinet, feet on the floor.
			var nx := body.position.x - gap - b2.end.x * k if sd < 0 else body.end.x + gap - b2.position.x * k
			var y := fl - float(L2["floor"]) * k - float(L["h"]) * 0.015
			# Only a whole neighbour stands there: one cut by the stage's edge
			# read as a glitch, so a tight stage shows the bare room instead.
			if (sd < 0 and nx + b2.position.x * k < 8.0) or (sd > 0 and nx + b2.end.x * k > s.x - 8.0):
				continue
			ci.draw_set_transform(Vector2(nx, y), 0.0, Vector2(k, k))
			var t2: Rect2 = L2["top"]
			ci.draw_texture_rect(CasinoDecor.radial_texture(1.4), t2.grow(t2.size.x * 0.15), false, Color(st2["neon"], 0.1))
			cabinet(ci, L2, st2, "SUN FORGE" if oid == "forge" else String(SlotMath.THEMES[oid]["name"]).to_upper(), true)
			_idle_window(ci, L2["win"], oid)
			# Into the gloom: the whole machine dimmed.
			var dim := Color(UI.VIGNETTE, 0.4)
			ci.draw_colored_polygon(UI.rounded_rect_poly(b2.grow(2.0), float(L2["ft"]) * 1.4), dim)
			ci.draw_colored_polygon(UI.rounded_rect_poly(t2.grow(2.0), minf(t2.size.y * 0.32, 40.0)), Color(UI.VIGNETTE, 0.2))   # their signs still glow
			var d2: Rect2 = L2["deck"]
			ci.draw_rect(d2, dim)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# The machine's own glow on the floor, and the downlight over it.
		var c := body.get_center()
		ci.draw_texture_rect(CasinoDecor.radial_texture(1.6), Rect2(Vector2(c.x - body.size.x * 0.75, fl - float(L["h"]) * 0.08), Vector2(body.size.x * 1.5, float(L["h"]) * 0.16)), false, Color(st["neon"], 0.16))
		CasinoDecor.light_pool(ci, Vector2(c.x, top.position.y + float(L["h"]) * 0.25), body.size.x * 0.85, 0.07)
		CasinoDecor.vignette(ci, full, 0.55)
		# The cabinet stands on the floor: a soft contact shadow.
		var d: Rect2 = L["deck"]
		ci.draw_texture_rect(CasinoDecor.radial_texture(1.2), Rect2(Vector2(d.position.x - d.size.x * 0.05, fl - d.size.y * 0.35), Vector2(d.size.x * 1.1, d.size.y * 0.9)), false, Color(UI.VIGNETTE, 0.9))
		_corners(ci, full, float(Kit.radius()))

	static func _idle_window(ci: CanvasItem, w: Rect2, id: String) -> void:
		## A neighbour at rest: its own symbols behind the glass, dimmed.
		ci.draw_rect(w, UI.VIGNETTE)
		var h := 17 + id.length() * 7   # the same quiet picture every time
		if id == "forge":
			var cs := w.size.x / 6.0
			for i in 30:
				h = (h * 1103515245 + 12345) & 0x7fffffff
				var sym := (h >> 8) % 9
				var c := w.position + Vector2(float(i / 5) * cs + cs * 0.5, float(i % 5) * cs + cs * 0.5)
				ForgePage.ForgeGrid.draw_symbol(ci, sym, 0, c, cs, 0.5, 1.0)
		else:
			var cw := w.size.x / 5.0
			var ch := w.size.y / 3.0
			var drum: Color = {"classic": UI.IVORY.darkened(0.16), "vault": UI.SUB.darkened(0.5)}.get(id, UI.WINDOW)
			for r in 5:
				var col_r := Rect2(w.position + Vector2(r * cw + 1.5, 0), Vector2(cw - 3.0, w.size.y))
				ci.draw_rect(col_r, Color(drum, 0.55))
				for row in 3:
					h = (h * 1103515245 + 12345) & 0x7fffffff
					var sym := String(SlotMath.SYMBOLS[(h >> 8) % 7])
					var cell := Rect2(w.position + Vector2(r * cw, row * ch), Vector2(cw, ch)).grow(-ch * 0.12)
					SlotsPage.SlotMachine.draw_symbol(ci, sym, cell, 0.55)
		var fade := w.size.y * 0.18
		SlotsPage.SlotMachine.vgrad(ci, Rect2(w.position, Vector2(w.size.x, fade)), Color(UI.VIGNETTE, 0.85), Color(UI.VIGNETTE, 0.0))
		SlotsPage.SlotMachine.vgrad(ci, Rect2(Vector2(w.position.x, w.end.y - fade), Vector2(w.size.x, fade)), Color(UI.VIGNETTE, 0.0), Color(UI.VIGNETTE, 0.85))

	static func _corners(ci: CanvasItem, r: Rect2, rad: float) -> void:
		## Round the room's corners into the page, like every other panel.
		if rad <= 0.5:
			return
		for k in 4:
			var corner: Vector2 = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)][k]
			var c := corner + Vector2(rad if k in [0, 3] else -rad, rad if k in [0, 1] else -rad)
			var a0 := [PI, PI * 1.5, 0.0, PI * 0.5][k] as float
			var pts := PackedVector2Array([corner])
			for i in 7:
				var a := a0 + PI * 0.5 * float(i) / 6.0
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			ci.draw_colored_polygon(pts, UI.BG)

	static func cabinet(ci: CanvasItem, L: Dictionary, st: Dictionary, title: String, idle := false) -> void:
		## The machine itself, everything that never moves. idle: a neighbour
		## in the gloom (no payline lamps).
		var ft: float = L["ft"]
		var body: Rect2 = L["body"]
		var top: Rect2 = L["top"]
		var lo: Color = st["trim_lo"]
		var hi: Color = st["trim_hi"]
		var gl: Color = st["glint"]
		# The deck: a sloped ledge with a lit brass nose.
		var d: Rect2 = L["deck"]
		var deck := PackedVector2Array([Vector2(body.position.x, d.position.y), Vector2(body.end.x, d.position.y), d.end, Vector2(d.position.x, d.end.y)])
		SlotsPage.SlotMachine.rgrad(ci, deck, d.position.y, d.end.y, st["lo"].lerp(UI.INK, 0.3), UI.VIGNETTE)
		ci.draw_line(Vector2(d.position.x, d.end.y - 1.0), Vector2(d.end.x, d.end.y - 1.0), Color(lo, 0.9), 2.0)
		ci.draw_line(Vector2(body.position.x, d.position.y + 1.0), Vector2(body.end.x, d.position.y + 1.0), Color(hi, 0.55), 2.0)
		# A coin slot on the deck: a wide metal plate (2.2 : 1) with a lit slit across it.
		var ph := d.size.y * 0.46
		var plate := Rect2(Vector2(body.end.x - body.size.x * 0.2, d.position.y + d.size.y * 0.24), Vector2(ph * 2.2, ph))
		var pr := minf(4.0, ph * 0.3)
		ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(plate.position + Vector2(1, 1.5), plate.size), pr), Color(UI.VIGNETTE, 0.7))
		SlotsPage.SlotMachine.rgrad(ci, UI.rounded_rect_poly(plate, pr), plate.position.y, plate.end.y, hi.lerp(lo, 0.35), lo.darkened(0.2))
		ci.draw_polyline(SlotsPage.SlotMachine.closed(UI.rounded_rect_poly(plate, pr)), Color(UI.VIGNETTE, 0.6), 1.0, true)
		var slit := Rect2(Vector2(plate.position.x + plate.size.x * 0.2, plate.get_center().y - maxf(1.0, ph * 0.09)), Vector2(plate.size.x * 0.6, maxf(2.0, ph * 0.18)))
		ci.draw_colored_polygon(UI.rounded_rect_poly(slit, slit.size.y * 0.5), UI.VIGNETTE)
		ci.draw_line(Vector2(slit.position.x + 1.0, slit.end.y), Vector2(slit.end.x - 1.0, slit.end.y), Color(st["bulb"], 0.7), 1.0)
		# The body: lit from above, rounded towards the sides.
		var rad := ft * 1.4
		var bp := UI.rounded_rect_poly(body, rad)
		SlotsPage.SlotMachine.rgrad(ci, bp, body.position.y, body.end.y, st["hi"], st["lo"])
		var sw := body.size.x * 0.1
		SlotsPage.SlotMachine.hgrad(ci, Rect2(body.position + Vector2(ft, ft), Vector2(sw, body.size.y - ft * 2.0)), Color(UI.VIGNETTE, 0.35), Color(UI.VIGNETTE, 0.0))
		SlotsPage.SlotMachine.hgrad(ci, Rect2(Vector2(body.end.x - ft - sw, body.position.y + ft), Vector2(sw, body.size.y - ft * 2.0)), Color(UI.VIGNETTE, 0.0), Color(UI.VIGNETTE, 0.35))
		if String(st["art"]) == "dial":
			# Brushed steel: fine level strokes.
			var yy := body.position.y + ft
			var k := 0
			while yy < body.end.y - ft:
				ci.draw_line(Vector2(body.position.x + ft, yy), Vector2(body.end.x - ft, yy), Color(UI.TEXT, 0.018 + 0.014 * float((k * 7) % 3)), 1.0)
				yy += 3.0
				k += 1
		trim(ci, body, rad, ft * 0.55, lo, hi, gl)
		if String(st["art"]) == "waves":
			# A teal tube just inside the chrome.
			CasinoDecor.neon_line(ci, CasinoDecor.closed(UI.rounded_rect_poly(body.grow(-ft * 0.85), rad * 0.7)), st["neon"], 1.6, 0.55)
		if String(st["art"]) in ["dial", "forge"]:
			# Rivets down both sides.
			var n := int(body.size.y / 46.0)
			for i in n:
				var ry := body.position.y + ft * 2.0 + (body.size.y - ft * 4.0) * float(i) / float(maxi(1, n - 1))
				for rx in [body.position.x + ft * 1.05, body.end.x - ft * 1.05]:
					_rivet(ci, Vector2(rx, ry), maxf(2.0, ft * 0.2))
		_topper(ci, L, st, title)
		_meter_box(ci, L, st)
		# The reel window: a deep bezel, metal trim, payline lamps either side.
		var w: Rect2 = L["win"]
		var bz := w.grow(ft * 0.75)
		ci.draw_colored_polygon(UI.rounded_rect_poly(bz.grow(2.0), ft * 0.9), Color(UI.VIGNETTE, 0.9))
		trim(ci, bz, ft * 0.8, ft * 0.5, lo, hi, gl)
		if bool(L.get("gauge", false)):
			for gr in gauge_rects(L):
				gauge_housing(ci, gr, L, st)
		elif float(L["lamp"]) > 0.0 and not idle:
			for i in SlotMath.LINES:
				lamp(ci, lamp_rect(L, i), i + 1, 0.0, st)
		# The belly glass under the reels: its own art, quiet.
		var be: Rect2 = L["belly"]
		ci.draw_colored_polygon(UI.rounded_rect_poly(be, ft * 0.6), Color(UI.VIGNETTE, 0.85))
		_art(ci, be.grow(-ft * 0.4), st, 0.16, true)
		SlotsPage.SlotMachine.vgrad(ci, Rect2(be.position, Vector2(be.size.x, be.size.y * 0.45)), Color(UI.TEXT, 0.05), Color(UI.TEXT, 0.0))
		trim(ci, be, ft * 0.6, maxf(2.0, ft * 0.28), lo, hi, gl)

	static func _rivet(ci: CanvasItem, p: Vector2, r: float) -> void:
		ci.draw_circle(p + Vector2(0.6, 0.9), r, Color(UI.VIGNETTE, 0.7))
		ci.draw_circle(p, r, UI.DIM)
		ci.draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.45, Color(UI.TEXT, 0.55))

	static func _topper(ci: CanvasItem, L: Dictionary, st: Dictionary, title: String) -> void:
		var top: Rect2 = L["top"]
		var ft: float = L["ft"]
		var rad := minf(top.size.y * 0.32, 40.0)
		ci.draw_colored_polygon(UI.rounded_rect_poly(top.grow(2.0).grow_side(SIDE_BOTTOM, 2.0), rad + 2.0), Color(UI.VIGNETTE, 0.9))
		SlotsPage.SlotMachine.rgrad(ci, UI.rounded_rect_poly(top, rad), top.position.y, top.end.y, st["hi"].lightened(0.06), st["lo"])
		trim(ci, top, rad, ft * 0.55, st["trim_lo"], st["trim_hi"], st["glint"])
		# The sign: dark glass inside the bulbs, the art, then the name in neon.
		var ins := bulb_inset(L) + ft * 0.95
		var pane := top.grow(-ins)
		if pane.size.x < 20.0 or pane.size.y < 12.0:
			return
		ci.draw_colored_polygon(UI.rounded_rect_poly(pane, minf(8.0, pane.size.y * 0.2)), UI.VIGNETTE)
		SlotsPage.SlotMachine.vgrad(ci, Rect2(Vector2(pane.position.x, pane.get_center().y), Vector2(pane.size.x, pane.size.y * 0.5)), Color(st["neon"], 0.0), Color(st["neon"], 0.12))
		_art(ci, pane, st, 1.0, false)
		var f: Font = UI.DISPLAY
		var fs := int(clampf(pane.size.y * 0.7, 14.0, 110.0))   # (the slimmer sign keeps its name big)
		var room := pane.size.x * 0.8
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > room:
			fs = maxi(12, int(float(fs) * room / tw))
		var base := pane.get_center().y + float(fs) * 0.36
		CasinoDecor.neon_text(ci, f, Vector2(pane.position.x, base), title, fs, st["neon"], 1.0, pane.size.x)
		# Glass over the sign: one soft sheen across the top.
		SlotsPage.SlotMachine.vgrad(ci, Rect2(pane.position, Vector2(pane.size.x, pane.size.y * 0.3)), Color(UI.TEXT, 0.06), Color(UI.TEXT, 0.0))

	static func _art(ci: CanvasItem, r: Rect2, st: Dictionary, a: float, belly: bool) -> void:
		## Each machine's emblem: Classic a rising red sun, Reef neon waves,
		## Vault two safe dials, Forge a molten glow with sparks.
		if r.size.x < 12.0 or r.size.y < 8.0:
			return   # a narrow window's slim belly: no room (a dial would be an invalid polygon)
		var col: Color = st["neon"]
		match String(st["art"]):
			"sun":
				var c := Vector2(r.get_center().x, r.end.y + r.size.y * (0.1 if not belly else 0.25))
				var rr := r.size.y * (0.78 if not belly else 0.7)
				var n := 18 if not belly else 12
				for i in n:
					var ang := PI + PI * (float(i) + 0.5) / float(n)
					ci.draw_line(c + Vector2(cos(ang), sin(ang)) * rr * 1.12, c + Vector2(cos(ang), sin(ang)) * rr * (1.55 if i % 2 == 0 else 1.35), Color(UI.RED, 0.28 * a), maxf(1.5, rr * 0.05), true)
				var pts := PackedVector2Array()
				for i in 25:
					var ang := PI + PI * float(i) / 24.0
					pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
				var cut := PackedVector2Array()
				for p in pts:
					cut.append(Vector2(p.x, minf(p.y, r.end.y)))
				ci.draw_colored_polygon(cut, Color(UI.RED, 0.32 * a))
				if belly:
					for k in [-1, 1]:
						var sc := Vector2(r.get_center().x + float(k) * r.size.x * 0.36, r.get_center().y)
						ci.draw_circle(sc, r.size.y * 0.16, Color(UI.RED, 0.45 * a))
			"waves":
				for k in 3:
					var pts := PackedVector2Array()
					var yb := r.end.y - r.size.y * (0.14 + 0.13 * float(k))
					var amp := r.size.y * 0.05
					for i in 41:
						var x := r.position.x + r.size.x * float(i) / 40.0
						pts.append(Vector2(x, yb + sin(float(i) * 0.55 + float(k) * 1.3) * amp))
					CasinoDecor.neon_line(ci, pts, col, 1.4, (0.55 - 0.15 * float(k)) * a)
			"dial":
				for k in [-1, 1]:
					var dc := Vector2(r.get_center().x + float(k) * r.size.x * 0.42, r.get_center().y)
					var dr := r.size.y * 0.36
					if belly:
						dc.x = r.get_center().x + float(k) * r.size.x * 0.4
					CasinoDecor.brass_ring(ci, dc, dr * 0.72, dr)
					ci.draw_circle(dc, dr * 0.72, Color(UI.VIGNETTE, 0.9))
					for t in 12:
						var ang := TAU * float(t) / 12.0
						ci.draw_line(dc + Vector2(cos(ang), sin(ang)) * dr * 0.5, dc + Vector2(cos(ang), sin(ang)) * dr * 0.66, Color(UI.BRASS_HI, 0.7 * a), 1.0, true)
					ci.draw_circle(dc, dr * 0.22, Color(UI.BRASS, a))
					ci.draw_line(dc, dc + Vector2(0, -dr * 0.45), Color(UI.BRASS_GLINT, a), maxf(1.0, dr * 0.08), true)
				if belly:
					# A diamond plate between the dials.
					var step := maxf(8.0, r.size.y * 0.22)
					var yy := r.position.y + step * 0.5
					while yy < r.end.y:
						var xx := r.position.x + r.size.x * 0.2
						while xx < r.end.x - r.size.x * 0.2:
							ci.draw_line(Vector2(xx - step * 0.2, yy + step * 0.12), Vector2(xx + step * 0.2, yy - step * 0.12), Color(UI.TEXT, 0.06), 2.0, true)
							xx += step
						yy += step
			"forge":
				SlotsPage.SlotMachine.vgrad(ci, Rect2(Vector2(r.position.x, r.position.y + r.size.y * 0.45), Vector2(r.size.x, r.size.y * 0.55)), Color(UI.RED, 0.0), Color(UI.RED, 0.3 * a))
				var h := 7
				for i in 26:
					h = (h * 1103515245 + 12345) & 0x7fffffff
					var px := r.position.x + float(h % 1000) / 1000.0 * r.size.x
					var py := r.end.y - float((h >> 10) % 1000) / 1000.0 * r.size.y * 0.8
					ci.draw_circle(Vector2(px, py), maxf(1.0, r.size.y * 0.018), Color(UI.GOLD if i % 3 else UI.FLASH, 0.55 * a))

	static func _meter_box(ci: CanvasItem, L: Dictionary, st: Dictionary) -> void:
		## The meter's housing: three dark windows (bet, win, lines or spins).
		var m: Rect2 = L["meter"]
		var ft: float = L["ft"]
		ci.draw_colored_polygon(UI.rounded_rect_poly(m, ft * 0.6), Color(UI.VIGNETTE, 0.92))
		trim(ci, m, ft * 0.6, maxf(2.0, ft * 0.28), st["trim_lo"], st["trim_hi"], st["glint"])
		for r in meter_cells(L):
			ci.draw_colored_polygon(UI.rounded_rect_poly(r, 4.0), UI.VIGNETTE)
			SlotsPage.SlotMachine.vgrad(ci, Rect2(r.position, Vector2(r.size.x, r.size.y * 0.4)), Color(st["led"], 0.07), Color(st["led"], 0.0))
			ci.draw_rect(r, Color(st["trim_lo"], 0.6), false, 1.0)

	static func meter_cells(L: Dictionary) -> Array:
		## The meter's three windows: left, centre (wide), right.
		var m: Rect2 = L["meter"]
		var p := maxf(4.0, m.size.y * 0.14)
		var inner := m.grow(-p)
		var sidew := inner.size.x * 0.24
		var g := p
		return [Rect2(inner.position, Vector2(sidew, inner.size.y)),
			Rect2(inner.position + Vector2(sidew + g, 0), Vector2(inner.size.x - (sidew + g) * 2.0, inner.size.y)),
			Rect2(Vector2(inner.end.x - sidew, inner.position.y), Vector2(sidew, inner.size.y))]

	static func meter_values(ci: CanvasItem, L: Dictionary, st: Dictionary, left: Array, mid: Array, right: Array, mid_lit := 0.0) -> void:
		## The meter's live numbers: [caption, value] in each window, values
		## in Tanker, the centre one big. mid_lit 0..1 brightens the centre.
		var cells := meter_cells(L)
		var led: Color = st["led"]
		var parts := [left, mid, right]
		for i in 3:
			var r: Rect2 = cells[i]
			var pr: Array = parts[i]
			if pr.size() < 2:
				continue
			var cap := String(pr[0])
			var val := String(pr[1])
			var f: Font = UI.caps_font(val)   # Tanker, or Semibold for "£40Qa" (Tanker reads it "£40QA")
			var cs := int(clampf(r.size.y * 0.21, 10.0, 18.0))
			var vs := int(clampf(r.size.y * (0.62 if i == 1 else 0.46), 12.0, 80.0))
			var room := r.size.x - 12.0 - (f.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x + 10.0 if i == 1 else 0.0)
			var tw := f.get_string_size(val, HORIZONTAL_ALIGNMENT_LEFT, -1, vs).x
			if tw > room and room > 0.0:
				vs = maxi(10, int(float(vs) * room / tw))
			if i == 1:
				# The win: caption on the left, the number centred and glowing.
				ci.draw_string(UI.SEMI, Vector2(r.position.x + 8.0, r.position.y + float(cs) + 5.0), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(led, 0.6))
				var base := r.get_center().y + float(vs) * 0.37
				var on := 0.55 + 0.45 * mid_lit
				ci.draw_string_outline(f, Vector2(r.position.x, base), val, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, vs, int(maxf(4.0, float(vs) * 0.22)), Color(led, 0.14 * on))
				ci.draw_string(f, Vector2(r.position.x, base), val, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, vs, Color(led.lerp(UI.FLASH if led == UI.NEON else UI.TEXT, 0.25 + 0.35 * mid_lit), 0.8 + 0.2 * on))
			elif r.size.y < 38.0:
				# A small window: caption and value on one line.
				vs = int(clampf(r.size.y * 0.55, 10.0, 20.0))
				var line := cap + "  " + val
				var lw := f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, vs).x
				if lw > r.size.x - 8.0:
					line = val
				ci.draw_string(f, Vector2(r.position.x, r.get_center().y + float(vs) * 0.36), line, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, vs, Color(UI.TEXT, 0.92))
			else:
				ci.draw_string(UI.SEMI, Vector2(r.position.x, r.position.y + float(cs) + 4.0), cap, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, cs, Color(led, 0.55))
				ci.draw_string(f, Vector2(r.position.x, r.end.y - r.size.y * 0.14), val, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, vs, Color(UI.TEXT, 0.92))

	static func lamp(ci: CanvasItem, r: Rect2, n: int, lit: float, st: Dictionary) -> void:
		## A payline lamp with its number: dark, or lit 0..1.
		var rr := minf(r.size.y * 0.5, 8.0)
		if lit <= 0.0:
			ci.draw_colored_polygon(UI.rounded_rect_poly(r, rr), Color(UI.VIGNETTE, 0.85))
			ci.draw_polyline(SlotsPage.SlotMachine.closed(UI.rounded_rect_poly(r, rr)), Color(st["trim_lo"], 0.7), 1.0, true)
			ci.draw_string(UI.SEMI, Vector2(r.position.x, r.get_center().y + r.size.y * 0.22), str(n), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(clampf(r.size.y * 0.58, 8.0, 15.0)), Color(UI.TEXT, 0.35))
			return
		var g: Color = UI.GOLD
		ci.draw_texture_rect(CasinoDecor.radial_texture(1.3), r.grow(r.size.y * 0.9), false, Color(g, 0.35 * lit))
		ci.draw_colored_polygon(UI.rounded_rect_poly(r, rr), Color(g, lit))
		ci.draw_rect(Rect2(r.position + Vector2(3, 2), Vector2(r.size.x - 6, r.size.y * 0.3)), Color(UI.BRASS_GLINT, 0.4 * lit))
		ci.draw_string(UI.SEMI, Vector2(r.position.x, r.get_center().y + r.size.y * 0.22), str(n), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(clampf(r.size.y * 0.58, 8.0, 15.0)), UI.INK)

	static func glass(ci: CanvasItem, w: Rect2, st: Dictionary) -> void:
		## Curved glass over the reels: a gloss along the top, one diagonal
		## sheen, the sign's colour caught faintly at the top edge.
		SlotsPage.SlotMachine.vgrad(ci, Rect2(w.position, Vector2(w.size.x, w.size.y * 0.16)), Color(UI.TEXT, 0.09), Color(UI.TEXT, 0.0))
		SlotsPage.SlotMachine.vgrad(ci, Rect2(w.position, Vector2(w.size.x, w.size.y * 0.05)), Color(st["neon"], 0.08), Color(st["neon"], 0.0))
		var a := w.position + Vector2(w.size.x * 0.58, 0)
		var sheen := PackedVector2Array([a, a + Vector2(w.size.x * 0.16, 0), a + Vector2(-w.size.x * 0.06, w.size.y), a + Vector2(-w.size.x * 0.24, w.size.y)])
		ci.draw_colored_polygon(sheen, Color(UI.TEXT, 0.035))
		var b := w.position + Vector2(w.size.x * 0.78, 0)
		ci.draw_colored_polygon(PackedVector2Array([b, b + Vector2(w.size.x * 0.035, 0), b + Vector2(-w.size.x * 0.17, w.size.y), b + Vector2(-w.size.x * 0.205, w.size.y)]), Color(UI.TEXT, 0.025))
		ci.draw_line(w.position + Vector2(4, 1.5), Vector2(w.end.x - 4, w.position.y + 1.5), Color(UI.TEXT, 0.16), 1.0)
