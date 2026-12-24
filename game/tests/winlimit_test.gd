extends SceneTree
## The casino's win limit (1.12.19) cuts only the winnings: a tie gives the whole
## bet back and a win never pays under the bet, whatever its size. And no game may
## pay back more than its own maths because of it: every game is played at
## a tiny bet and at a huge one (20 times the limit), the same rounds.
## Usage: $G --headless --path . -s res://tests/winlimit_test.gd [-- rounds=1000000 only=crash]

var fails := 0
var g
var rounds := 40000
var only := ""


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	create_timer(3000.0).timeout.connect(func():
		print("FAIL  win limit test took too long")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("rounds="):
			rounds = int(a.trim_prefix("rounds="))
		elif a.begins_with("only="):
			only = a.trim_prefix("only=")
	g.reset_game(true)
	if only == "":
		_real_pay()
	# Each game: [name, its exact return in % (the best bet played here), a round:
	# [staked, due] for a bet of 1, pays the jackpot share, noise allowed].
	var rl := RouletteMath.new(11)
	_game("roulette", 3600.0 / 37.0, func(): return [1.0, 2.0 if RouletteMath.payout("red", null, rl.spin()) > 0.0 else 0.0], true)
	var r2 := RouletteMath.new(12)
	_game("roulette on a number", 3600.0 / 37.0, func(): return [1.0, 36.0 if r2.spin() == 7 else 0.0], true, 6.0)
	var sb := SicBoMath.new(13)
	_game("sicbo", SicBoMath.rtp("small") * 100.0, func(): return [1.0, SicBoMath.payout("small", null, sb.roll())], true)
	var cr := CrashMath.new(14)
	_game("crash at 2x", 97.0, func(): return [1.0, 2.0 if cr.roll() >= 2.0 else 0.0], true)
	var c2 := CrashMath.new(15)
	_game("crash at 1.05x", 97.0, func(): return [1.0, 1.05 if c2.roll() >= 1.05 else 0.0], true)
	for risk in PlinkoMath.TABLES.keys():
		var pm := PlinkoMath.new(16)
		_game("plinko " + String(risk), PlinkoMath.rtp(String(risk)) * 100.0, func(): return [1.0, PlinkoMath.mult(String(risk), int(pm.drop()["slot"]))], true, 4.0)
	var rm := RaceMath.new(17)
	_game("races", 95.0, func():
		rm.new_form()
		return [1.0, float(rm.odds[0]) if int(rm.run()[0]) == 0 else 0.0], true, 3.0)
	for m in TowerMath.ORDER:
		var tw := TowerMath.new(18)
		_game("tower " + String(m), 97.0, func():
			var lay := tw.roll_layout(m)
			return [1.0, TowerMath.mult(m, 2) if TowerMath.is_safe(lay, 0, 0) and TowerMath.is_safe(lay, 1, 0) else 0.0], true, 4.0)
	var bj := BlackjackMath.new(19)
	_game("blackjack", 99.6, func():
		bj.deal(1.0)
		while not bj.is_over():
			match BlackjackMath.basic_strategy(bj.current_hand()["cards"], bj.dealer_up(), bj.can_double(), bj.can_split()):
				"split": bj.split()
				"double": bj.double()
				"stand": bj.stand()
				_: bj.hit()
		var r: Dictionary = bj.result()
		return [float(r["staked_total"]), float(r["payout_total"])], false)
	var pk := PokerMath.new(20)
	_game("poker", 99.6, func():
		pk.draw(PokerMath.auto_hold(pk.deal()))
		return [1.0, PokerMath.pays(PokerMath.evaluate(pk.hand))], false, 4.0)
	for th in SlotMath.THEMES.keys():
		_slot(String(th))
	_forge(false)
	_forge(true)
	print("Failures: %d" % fails)
	quit(1 if fails > 0 else 0)


func _paid(due: float, stake: float, share: bool) -> float:
	## What Game.casino_pay gives (checked against the real call in _real_pay).
	return g.casino_net(due, stake) if share else minf(due, g.casino_max_back(stake))


func _real_pay() -> void:
	var cap: float = g.casino_max_win()
	for share in [true, false]:
		var same := true
		for stake in [1.0, cap, cap * 20.0]:
			for x in [0.0, 0.5, 1.0, 1.01, 2.0, 3.5, 40.0, 5000.0]:
				g.casino["chips"] = 0.0
				var got: float = g.casino_pay(stake * x, share, stake)
				same = same and absf(got - _paid(stake * x, stake, share)) <= 0.01 and absf(g.chips() - got) <= 0.01
				same = same and got <= stake * x + 0.01 and got <= stake + cap + 0.01
				if not share and x >= 1.0:
					same = same and got >= stake - 0.01
		_ok(same, "casino_pay pays what the label says, never past the limit on top of the stake (%s)" % ("jackpot game" if share else "table"))
	g.casino["chips"] = 0.0


func _report(name: String, stated: float, staked: float, tiny: float, huge: float, cut: int, over: int, under: int, noise: float) -> void:
	print("  %-22s stated %.2f%%   tiny bet %.2f%%   huge bet %.2f%%   (%d cut)" % [name, stated, tiny / staked * 100.0, huge / staked * 100.0, cut])
	var slack := noise * sqrt(1.0e6 / float(maxi(rounds, 1))) * 0.3
	_ok(over == 0 and huge <= tiny + 1e-6 and tiny / staked * 100.0 <= stated + slack, "%s: a huge bet never pays back more than its odds" % name)
	_ok(under == 0, "%s: a win never pays under the bet, a tie gives it back (%d did)" % [name, under])


func _game(name: String, stated: float, play: Callable, share: bool, noise := 1.0) -> void:
	if only != "" and not name.begins_with(only):
		return
	var big: float = g.casino_max_win() * 20.0
	var t := [0.0, 0.0, 0.0]
	var cut := 0
	var over := 0
	var under := 0
	var keep: float = 1.0 - (Data.JP_TRIM if share else 0.0)
	for i in rounds:
		var r: Array = play.call()
		var st: float = r[0]
		var due: float = float(r[1]) * keep
		var a: float = _paid(float(r[1]), st, share)
		var b: float = _paid(float(r[1]) * big, st * big, share) / big
		t[0] += st
		t[1] += a
		t[2] += b
		cut += int(b < due - 1e-9)
		over += int(b > due + 1e-9 or a > due + 1e-9)
		under += int(due >= st and b < st - 1e-9)
	_report(name, stated, t[0], t[1], t[2], cut, over, under, noise)


func _slot(th: String) -> void:
	## A paid spin and the free spins it wins, each paid as the page does.
	if only != "" and not th.begins_with(only):
		return
	var m := SlotMath.new(th, 23)
	var big: float = g.casino_max_win() * 20.0
	var t := [0.0, 0.0, 0.0]
	var cut := 0
	var over := 0
	var under := 0
	for i in rounds / 4:
		var free := 0
		var first := true
		t[0] += 1.0
		while first or free > 0:
			if not first:
				free -= 1
			var r: Dictionary = m.spin(1.0 / SlotMath.LINES, not first)
			first = false
			free += int(r["free_spins_awarded"])
			var x := float(r["total"])
			var due: float = x * (1.0 - Data.JP_TRIM)
			var b: float = _paid(x * big, big, true) / big
			t[1] += _paid(x, 1.0, true)
			t[2] += b
			cut += int(b < due - 1e-9)
			over += int(b > due + 1e-9)
			under += int(due >= 1.0 and b < 1.0 - 1e-9)
	_report("slots " + th, float(Data.CASINO_RETURN[th]), t[0], t[1], t[2], cut, over, under, 6.0)


func _forge(buy: bool) -> void:
	if only != "" and not "forge".begins_with(only):
		return
	var m := ForgeMath.new(24)
	var cost: float = m.buy_cost(1.0) if buy else 1.0
	var big: float = g.casino_max_win() * 20.0
	var t := [0.0, 0.0, 0.0]
	var cut := 0
	var over := 0
	var under := 0
	for i in rounds / (80 if buy else 8):
		var r: Dictionary = m.buy(1.0, false, g.bonus_buy_pick()) if buy else m.base_spin(1.0, false, false)
		var x := float(r["total"])
		var due: float = x * (1.0 - Data.JP_TRIM)
		var b: float = _paid(x * big, cost * big, true) / big
		t[0] += cost
		t[1] += _paid(x, cost, true)
		t[2] += b
		cut += int(b < due - 1e-9)
		over += int(b > due + 1e-9)
		under += int(due >= cost and b < cost - 1e-9)
	_report("forge bonus buy" if buy else "forge", 98.7 if buy else float(Data.CASINO_RETURN["forge"]), t[0], t[1], t[2], cut, over, under, 8.0)
