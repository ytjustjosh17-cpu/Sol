extends "res://tests/round12_test.gd"
## The bet you see is the bet you play. On every casino game, on its own page,
## with a bet of 40%, 60% and all of your chips: the bet shown = the bet taken =
## the bet played = the stake behind the win limit and the stats. The same for
## free spins, a bonus buy, 2x chance, autospin and a Casino night. (1.11.1 to
## 1.12.21: slots and Sun Forge took a bet over half your chips whole and
## played a smaller one.)
##   godot --headless --path game -s res://tests/stake_test.gd               (phone)
##   godot --headless --path game -s res://tests/stake_test.gd -- --desktop  (PC)
## Every round is a win, by the game's own maths: one the limit doesn't touch
## shows the bet played, one far past it shows the stake behind the limit.

const SHARES := [0.4, 0.6, 1.0]
const BETS := [1000.0, 1.0e6]   # the win limit here is £100K: the first is paid whole, the second cut
const PAGES := {"plinko": "plinko", "crash": "crash", "races": "race", "tower": "tower", "poker": "video_poker",
	"roulette": "roulette", "sicbo": "sicbo", "blackjack": "blackjack", "forge": "forge"}


const FAST := 8.0   # long runs of spins: the pauses between them, never a page opening or closing


class WinSlots extends SlotMath:
	## Real spins, thrown again until one wins 3 bets (or free spins).
	var free_wanted := false
	var log: Array = []   # every spin played: [its bet, its win]
	func spin(line: float, free := false) -> Dictionary:
		var r: Dictionary = super.spin(line, free)
		while not _fits(r, line, free):
			r = super.spin(line, free)
		log.append([total_bet(line), float(r["total"])])
		return r
	func _fits(r: Dictionary, line: float, free: bool) -> bool:
		if free_wanted and not free:
			return int(r["free_spins_awarded"]) > 0
		var x: float = float(r["total"]) / total_bet(line)
		return int(r["free_spins_awarded"]) == 0 and (free or (x >= 3.0 and x < Data.AUTO_STOP_BIG_X))   # (a big win ends autospin)


class WinForge extends ForgeMath:
	var log: Array = []
	func base_spin(b: float, with_ante := false, record := true) -> Dictionary:
		var r: Dictionary = super.base_spin(b, with_ante, record)
		while float(r["x"]) < 3.0 or float(r["x"]) >= Data.AUTO_STOP_BIG_X or int(r["free_spins"]) > 0:
			r = super.base_spin(b, with_ante, record)
		log.append([float(r["stake"]), float(r["total"])])
		return r


class WinCrash extends CrashMath:
	func roll() -> float:
		return 50.0


class WinPlinko extends PlinkoMath:
	func drop() -> Dictionary:
		var d: Dictionary = super.drop()
		while PlinkoMath.mult("medium", int(d["slot"])) < 2.0:
			d = super.drop()
		return d


class WinRace extends RaceMath:
	func run() -> Array:
		var o: Array = super.run()
		while int(o[0]) != 0:
			o = super.run()
		return o


class WinPoker extends PokerMath:
	func draw(_holds: Array) -> Array:
		hand = []
		for s in SUITS:
			hand.append({"rank": "9", "suit": s})
		hand.append({"rank": "2", "suit": SUITS[0]})
		return hand


class WinCards extends BlackjackMath:
	## You 20, the dealer 17.
	var first: Array = []
	func deal(bet: float) -> Dictionary:
		first = ["10", "10", "K", "7"]
		return super.deal(bet)
	func _draw() -> Dictionary:
		if first.is_empty():
			return super._draw()
		var r := String(first.pop_front())
		for i in shoe.size():
			if String(shoe[i]["rank"]) == r:
				return shoe.pop_at(i)
		return super._draw()


class WinWheel extends RouletteMath:
	func spin(_r: RandomNumberGenerator = null) -> int:
		return 1   # red


class WinDice extends SicBoMath:
	func roll(_r: RandomNumberGenerator = null) -> Array:
		return [1, 2, 4]   # small


func _initialize() -> void:
	# Real seconds: the fast stretches would run a game-time limit down 8x as quick.
	create_timer(600.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.grant_node("u_casino")
	g.recalc()
	_ok(g.casino_open() and not g.night_active() and is_equal_approx(g.casino_max_win(), 1.0e5), "the casino is open, the win limit is £100K")
	var games: Array = load("res://scripts/casino_page.gd").GAMES
	for gm in games:
		await _game(String(gm[0]), SHARES)
	await _two_x_chance()
	await _free_spins()
	await _bonus_buys()
	await _autospins()
	# A Casino night: the house's chips, no jackpot share, nothing in your stats.
	g.reset_game()
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.casino["night"] = 2
	g.casino["night_given"] = 1.0e6
	g.recalc()
	_ok(g.casino_open() and g.night_active() and not g.casino_full(), "a Casino night is on")
	for gm in games:
		await _game(String(gm[0]), [0.6, 1.0])
	# Less motion is a device setting: a reset keeps it, so the next suite in
	# the lane had it on too (round17b's sun stood still).
	g.reduce_motion = false
	g.save_game()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _open(id: String):
	g.ui.erase("slots_free")
	g.ui.erase("tower_round")
	g.ui.erase("crash_round")
	var pg
	if PAGES.has(id):
		pg = load("res://scripts/%s_page.gd" % PAGES[id]).new()
	else:
		pg = load("res://scripts/slots_page.gd").new(id)
	main.push(pg)
	await create_timer(0.7).timeout
	g.casino_game = pg.game_id()   # as the lobby does
	match id:
		"forge": pg.math = WinForge.new()
		"crash":
			pg._cm = WinCrash.new()
			pg._target_i = 0
		"plinko":
			pg._pm = WinPlinko.new()
			pg._seg.index = 1
		"races":
			pg._rm = WinRace.new()
			pg._pick = 0
		"tower": pass
		"poker": pg._pm = WinPoker.new()
		"blackjack": pg._bj = WinCards.new()
		"roulette": pg._math = WinWheel.new()
		"sicbo": pg._math = WinDice.new()
		_: pg.math = WinSlots.new(id)
	return pg


func _shut() -> void:
	while kit.close_top():
		await create_timer(0.2).timeout
	main.pop()
	await create_timer(0.4).timeout


func _chips(pg, have: float) -> void:
	g.casino["chips"] = have
	pg.refresh()
	# The jackpot stays out of it: a secret whose next rolls all miss.
	g.casino["jp_due"] = 0.0
	g.counters["jp_n"] = 0.0
	var salt := 1
	while range(1, 40).any(func(n): return _rolls(salt, n)):
		salt += 1
	g.casino["jp_salt"] = salt


func _rolls(salt: int, n: int) -> bool:
	g.casino["jp_salt"] = salt
	return g._jackpot_roll(n)


func _set_bet(pg, id: String, bet: float) -> void:
	## The bet picked, as the page's own controls leave it.
	match id:
		"forge":
			pg._bet_i = pg._ladder.find(bet)
			pg._refresh_bet()
		"classic", "neon", "vault":
			pg._bet_i = pg._ladder_at(bet)
			pg._refresh_bet()
		"roulette":
			pg._on_clear()
			pg._place("red", "red", null)
			pg._typed("red", bet)
		"sicbo":
			pg._on_clear()
			pg._place("small", "small", null)
			pg._bets["small"]["amount"] = bet   # (it has no typed bets: as many chips as that)
			pg.refresh()
		"blackjack":
			pg._bet = bet
			pg.refresh()
		_:
			pg._bet.value = bet
			pg._bet.refresh()
			pg.refresh()


func _shown(pg, id: String) -> String:
	if id == "sicbo":
		return String(pg._roll_b.text).get_slice(" · ", 1)   # "Roll · £1K"
	return pg._total_b._val.text if id in ["roulette", "blackjack"] else pg._bet._l.text


func _play(pg, id: String) -> Dictionary:
	## One round through the page: {played: the bet the round holds, x: what it
	## won in bets, shown: the bet on screen while it runs}.
	pg._hold_until = 0
	pg._last_refresh_ms = -100000   # the stake's own change redraws the page at once
	var r := {"played": -1.0, "x": 0.0, "shown": ""}
	# Roulette and Sic Bo clear the table as the round ends (at once with Less
	# motion), so theirs is read as the bet is taken.
	var taken := [""]
	g.changed.connect(func(): taken[0] = _shown(pg, id), CONNECT_ONE_SHOT)
	match id:
		"forge":
			pg.spin()
			r = {"played": float(pg._last["stake"]), "x": float(pg._last["total"]) / float(pg._last["stake"]), "shown": _shown(pg, id)}
		"classic", "neon", "vault":
			pg.spin()
			r = {"played": float(pg._last["total_bet"]), "x": float(pg._last["total"]) / float(pg._last["total_bet"]), "shown": _shown(pg, id)}
			pg._machine.slam()
		"crash":
			pg.set_process(false)   # the test turns the clock
			pg._on_go()
			r["shown"] = _shown(pg, id)
			r["played"] = float(pg._round["stake"])
			pg._t = CrashMath.time_to(3.0)
			pg._cash_out()
			r["x"] = float(pg._round["paid_at"])
			pg._skip()
			pg.set_process(true)
		"plinko":
			pg._on_drop()
			r["shown"] = _shown(pg, id)   # (_game works the rest out from the chips)
		"races":
			pg._on_go()
			r = {"played": pg._stake, "x": float(pg._rm.odds[0]), "shown": _shown(pg, id)}
		"tower":
			pg._on_go()
			r["shown"] = _shown(pg, id)
			var rd: Dictionary = g.ui["tower_round"]
			r["played"] = float(rd["stake"])
			for step in 3:
				var b := 0
				while not TowerMath.is_safe(rd["layout"], step, b):
					b += 1
				pg._hold_until = 0
				pg._on_pick(b)
			r["x"] = TowerMath.mult(String(rd["mode"]), int(rd["step"]))
			pg._hold_until = 0
			pg._on_go()
		"poker":
			pg._on_go()
			r = {"played": pg._bet_now, "x": PokerMath.pays("four"), "shown": _shown(pg, id)}
			pg._hold_until = 0
			pg._on_go()
		"blackjack":
			pg._on_deal()
			r = {"played": float(pg._bj.hands[0]["bet"]), "x": 2.0, "shown": _shown(pg, id)}
			pg._hold_until = 0
			pg._stand_b.pressed.emit()
		"roulette":
			pg._on_spin()
			r = {"played": float(pg._last_bets["red"]["amount"]), "x": RouletteMath.payout("red", null, 1), "shown": taken[0]}
		"sicbo":
			pg._on_roll()
			r = {"played": float(pg._last_bets["small"]["amount"]), "x": SicBoMath.payout("small", null, [1, 2, 4]), "shown": taken[0]}
	return r


func _wait_round(pg) -> void:
	for i in 200:
		if not pg.is_busy():
			break
		await create_timer(0.05).timeout
	await create_timer(0.1).timeout



func _book(id: String) -> Array:
	## [bet, won, rounds] in your totals, the game's own stats and today's bar.
	var c: Dictionary = g.casino_game_stats(id)
	var d: Array = g.casino_days(1)[0]
	return [float(g.counters.get("casino_bet", 0.0)), float(g.counters.get("casino_won", 0.0)), float(c.get("bet", 0.0)), float(c.get("won", 0.0)), float(d[1]), float(d[2]), float(c.get("rounds", 0.0))]


func _booked(was: Array, now: Array, bet: float, won: float, rounds := 1.0) -> bool:
	if g.night_active():
		return was == now
	var want := [bet, won, bet, won, bet, won, rounds]
	for i in want.size():
		if absf(float(now[i]) - float(was[i]) - float(want[i])) > 0.02:
			return false
	return true


func _trim(id: String) -> float:
	return 1.0 if g.night_active() or id in ["poker", "blackjack"] else 1.0 - Data.JP_TRIM


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.02


func _game(id: String, shares: Array) -> void:
	var pg = await _open(id)
	var night := " on a Casino night" if g.night_active() else ""
	for share in shares:
		for bet in BETS:
			var have: float = bet / share
			_chips(pg, have)
			_set_bet(pg, id, bet)
			var before := _shown(pg, id)
			var was := _book(pg.game_id())
			var r := _play(pg, id)
			if id == "plinko":
				# The ball's slot pays x bets, and the round nets (x - 1): the
				# chips say x, and a bet that wasn't whole would not fit a slot.
				r["x"] = _plinko_x(bet, g.chips() - (have - bet))
				r["played"] = bet if float(r["x"]) > 0.0 else -1.0
			var want: float = minf(bet * float(r["x"]) * _trim(id), g.casino_max_win() + bet)
			var end: float = g.chips()
			await _wait_round(pg)
			var what := "%s%s, %s of %s chips" % [id, night, g.money_short(bet), g.money_short(have)]
			_ok(before == g.money_short(bet) and String(r["shown"]) == before, "%s: the bet shown stays the bet picked (%s, %s in play)" % [what, before, r["shown"]])
			_ok(_near(float(r["played"]), bet) and _near(end, have - bet + want), "%s: that bet is taken, played and paid on (played %s, won %.2f bets, chips %s, want %s)" % [what, g.money(float(r["played"])), float(r["x"]), g.money(end), g.money(have - bet + want)])
			_ok(_booked(was, _book(pg.game_id()), bet, want), "%s: the stats hold the same bet and win" % what)
	await _shut()


func _plinko_x(bet: float, got: float) -> float:
	## The slot whose pay is exactly what came back for this bet (0: none).
	for s in 13:
		var x := PlinkoMath.mult("medium", s)
		if x >= 2.0 and _near(got, minf(bet * x * _trim("plinko"), g.casino_max_win() + bet)):
			return x
	return 0.0


func _two_x_chance() -> void:
	## Sun Forge's 2x chance: the stake is 1.25 bets, the wins pay on the bet.
	var pg = await _open("forge")
	for share in SHARES:
		for bet in BETS:
			var st: float = bet * ForgeMath.ANTE_X
			_chips(pg, st / share)
			pg.set_ante(true)
			_set_bet(pg, "forge", bet)
			var before := _shown(pg, "forge")
			var was := _book(pg.game_id())
			var r := _play(pg, "forge")
			var want: float = minf(float(pg._last["x"]) * bet * _trim("forge"), g.casino_max_win() + st)
			var end: float = g.chips()
			var played := float(pg._last["bet"])
			await _wait_round(pg)
			_ok(before == g.money_short(st) and r["shown"] == before and bool(pg._last["ante"]) and _near(played, bet) and _near(float(r["played"]), st) and _near(end, st / share - st + want) and _booked(was, _book(pg.game_id()), st, want), "2x chance, %s of %s chips: shown, taken, played and booked the same (played %s of a %s bet)" % [g.money_short(st), g.money_short(st / share), g.money(played), g.money(bet)])
	pg.set_ante(false)
	await _shut()


func _free_spins() -> void:
	## Free spins a spin wins play at the bet that won them.
	for id in ["classic", "neon", "vault"]:
		for share in SHARES:
			var bet := 1000.0
			var pg = await _open(id)
			pg.math.free_wanted = true
			_chips(pg, bet / share)
			_set_bet(pg, id, bet)
			var was := _book(pg.game_id())
			pg._last_refresh_ms = -100000
			pg.spin()
			var paid := float(pg._last["paid"])
			var kept: float = pg.math.total_bet(float(g.ui.get("slots_free", {}).get("line", 0.0)))
			var res := await _run_free(pg, bet, 0.0)
			paid += float(res["paid"])
			_ok(_near(kept, bet) and bool(res["right"]) and int(res["n"]) >= 5 and _near(g.chips(), bet / share - bet + paid) and _booked(was, _book(pg.game_id()), bet, paid), "%s, free spins won by %s of %s chips: %d spins, each at the bet that won them (%s kept)" % [id, g.money_short(bet), g.money_short(bet / share), int(res["n"]), g.money(kept)])
			await _shut()


func _run_free(pg, bet: float, cost: float) -> Dictionary:
	## Plays the waiting free spins out. Right: each is at `bet`, paid whole or
	## to the limit with its own stake on top.
	var seen: Dictionary = pg._last
	var out := {"n": 0, "paid": 0.0, "right": true}
	Engine.time_scale = FAST
	for i in 1500:
		if not pg._busy and pg._free_left <= 0 and not pg.free_card_up():
			break
		var lr: Dictionary = pg._last
		if not is_same(lr, seen) and bool(lr.get("free", false)):
			seen = lr
			var st: float = maxf(bet, cost - float(out["paid"]))
			out["n"] += 1
			out["right"] = out["right"] and _near(float(lr["total_bet"]), bet) and _near(float(lr["paid"]), minf(float(lr["total"]) * (1.0 - Data.JP_TRIM), g.casino_max_win() + st))
			out["paid"] += float(lr["paid"])
		if pg.free_card_up():
			pg._on_spin_pressed()   # (they wait on a card: Spin starts them)
		pg._machine.slam()
		await process_frame
	Engine.time_scale = 1.0
	await create_timer(0.1).timeout
	return out


func _bonus_buys() -> void:
	## A bought bonus: its price shown is the price taken, its spins play at the
	## bet it was priced at. 40%, 60% and all of your chips go on the price.
	for id in ["classic", "neon", "vault"]:
		for share in SHARES:
			for bet in BETS:
				var pg = await _open(id)
				var cost: float = pg.math.bonus_buy_cost_mult() * bet
				_chips(pg, cost / share)
				_set_bet(pg, id, bet)
				var was := _book(pg.game_id())
				pg._last_refresh_ms = -100000
				var ok: bool = pg.buy_bonus()
				var took: float = cost / share - g.chips()
				var res := await _run_free(pg, bet, cost)
				_ok(ok and _near(took, cost) and bool(res["right"]) and int(res["n"]) >= 10 and _near(g.chips(), cost / share - cost + float(res["paid"])) and _booked(was, _book(pg.game_id()), cost, float(res["paid"])), "%s, a bonus for %s of %s chips: taken whole, %d spins at the %s bet" % [id, g.money_short(cost), g.money_short(cost / share), int(res["n"]), g.money_short(bet)])
				await _shut()
	for share in SHARES:
		for bet in BETS:
			var pg = await _open("forge")
			var cost: float = ForgeMath.BUY_X * bet
			_chips(pg, cost / share)
			_set_bet(pg, "forge", bet)
			var was := _book(pg.game_id())
			pg._last_refresh_ms = -100000
			var ok: bool = pg.buy_now()
			var want: float = minf(float(pg._last["x"]) * bet * (1.0 - Data.JP_TRIM), g.casino_max_win() + cost)
			_ok(ok and _near(float(pg._last["bet"]), bet) and _near(g.chips(), cost / share - cost + want) and _booked(was, _book(pg.game_id()), cost, want), "forge, a bonus for %s of %s chips: taken whole, played at the %s bet" % [g.money_short(cost), g.money_short(cost / share), g.money_short(bet)])
			for i in 200:
				if not pg.is_busy():
					break
				pg._on_spin_pressed()   # Skip
				pg._hold_until = 0
				await create_timer(0.05).timeout
			await _shut()


func _autospins() -> void:
	## Three autospins from a bet of 40%, 60% and all of your chips.
	for id in ["classic", "neon", "vault", "forge"]:
		for share in SHARES:
			var bet := 1000.0
			var pg = await _open(id)
			_chips(pg, bet / share)
			_set_bet(pg, id, bet)
			var was := _book(pg.game_id())
			pg.math.log.clear()
			pg._last_refresh_ms = -100000
			Engine.time_scale = FAST
			pg._start_auto(3)
			for i in 2000:
				if not pg.is_auto() and not pg.is_busy():
					break
				if id != "forge":
					pg._machine.slam()
				await process_frame
			Engine.time_scale = 1.0
			var spins: Array = pg.math.log
			var paid := 0.0
			for sp in spins:
				paid += minf(float(sp[1]) * _trim(id), g.casino_max_win() + bet)
			_ok(spins.size() == 3 and spins.all(func(sp): return _near(float(sp[0]), bet)) and _near(g.chips(), bet / share - bet * 3.0 + paid) and _booked(was, _book(pg.game_id()), bet * 3.0, paid, 3.0), "%s, autospin at %s of %s chips: %d spins, each taken and played at the bet" % [id, g.money_short(bet), g.money_short(bet / share), spins.size()])
			await _shut()
