extends SceneTree
## Rakeback (1.11.x): a share of the house edge on every bet, paid in full on
## the Monday after, or at once for 90%. The maths keeps every game under
## 100%; the number shown is the number paid; the week only moves forward;
## a restore can't claim twice; a Casino night earns none; a rebirth pays it
## to cash first; saves keep it, old saves get none, damaged values read 0.
##   $G --headless --path . -s res://tests/rakeback_test.gd

var fails := 0
const WEEK := 7.0 * 86400.0


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _monday(g) -> float:
	## A Monday at 09:00 (local = UTC here), some weeks after the game's epoch.
	return (float(int(2.0e9 / WEEK)) * 7.0 - 3.0) * 86400.0 + 9.0 * 3600.0 + float(g._tz_bias_min) * -60.0


func _fresh(g) -> void:
	g.restore_guard = false
	g.sim_time = _monday(g)
	g.reset_game(true)
	g.counters["run_earned"] = Data.MID_TO
	g.unlock_all()
	g.grant_node("u_casino")
	g.grant_node("u_tables")
	g.cash = 1.0e4
	g.open_business("shop", "Rake Test")
	g.recalc()
	g.casino["chips"] = 1.0e9


func _run() -> void:
	var g = root.get_node("Game")
	g._tz_bias_min = 0
	_maths()
	_fresh(g)
	_path(g)
	_week(g)
	_kinds(g)
	_night(g)
	_saves(g)
	_rebirth(g)
	_guard(g)
	_bar(g)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# ---- the maths -------------------------------------------------------------------

func _maths() -> void:
	var missing: Array = []
	var worst := 0.0
	for gm in CasinoPage.GAMES:
		var id := String(gm[0])
		if not Data.RAKE_EDGE.has(id):
			missing.append(id)
			continue
		var e := float(Data.RAKE_EDGE[id])
		# Best long-run return the edge was taken from, plus the rakeback on it.
		worst = maxf(worst, (100.0 - e) + e * Data.RAKE_SHARE)
		_ok(e > 0.0 and e < 5.0, "rake: %s's edge is a sane %.1f%%" % [id, e])
		# Never more than the game's listed edge with the jackpot's share
		# (base x 0.97 + about 3.4% in jackpot games), so the rakeback is
		# never a share of an edge the game doesn't have.
		var base := float(Data.CASINO_RETURN.get(id, 100.0))
		var jp := not (id in CasinoPage.NO_JACKPOT)
		var listed := 100.0 - (base * (1.0 - Data.JP_TRIM) + 3.38 if jp else base)
		_ok(e <= listed + 0.05, "rake: %s's edge %.1f%% is within its listed %.2f%% (best mode or less)" % [id, e, listed])
	# Tower's edge is its best cash-out's (r8: it was typed as 0.5, so it paid a fifth).
	var top := 0.0
	for m in TowerMath.ORDER:
		var d := TowerMath.mode(m)
		for k in range(1, int(d["rows"]) + 1):
			top = maxf(top, pow(float(int(d["boxes"]) - int(d["bad"])) / float(d["boxes"]), k) * TowerMath.mult(m, k) * 100.0)
	var real := 100.0 - (top * (1.0 - Data.JP_TRIM) + 3.38)
	_ok(absf(float(Data.RAKE_EDGE["tower"]) - real) < 0.15, "rake: Tower's edge %.1f%% is the one its best cash-out has (%.2f%%)" % [Data.RAKE_EDGE["tower"], real])
	_ok(missing.is_empty(), "rake: every game has an edge %s" % str(missing))
	var buy := 100.0 - Data.RAKE_BUY_EDGE + Data.RAKE_BUY_EDGE * Data.RAKE_SHARE
	_ok(worst < 100.0 and buy < 100.0, "rake: the best game with rakeback stays under 100%% (%.2f%%), a bonus buy %.2f%%" % [worst, buy])
	_ok(Data.RAKE_SHARE >= 0.1 and Data.RAKE_SHARE <= 0.2 and is_equal_approx(Data.RAKE_NOW, 0.9), "rake: a %d%% share; claiming early keeps 90%%" % int(Data.RAKE_SHARE * 100.0))


# ---- the stake path, shown = paid ---------------------------------------------------

func _path(g) -> void:
	g.casino_game = "vault"
	_ok(g.rake_total() == 0.0 and g.rake_claim_value() == 0.0 and g.rake_claim() == 0.0, "rake: none at first, nothing to claim")
	var bet := 1000.0
	g.casino_stake(bet)
	var want: float = bet * 0.037 * Data.RAKE_SHARE
	_ok(absf(g.rake_total() - want) < 1e-6 and absf(g.rake_waiting() - want) < 1e-6, "rake: a %s Iron Vault bet adds %s" % [g.money(bet), g.money(want)])
	_ok(RakebackSheet.short_text() == "Rakeback " + g.money(g.rake_total()), "rake: the line shows the real amount (%s)" % RakebackSheet.short_text())
	g.casino_stake(bet)
	_ok(absf(g.rake_total() - want * 2.0) < 1e-6, "rake: each bet adds its share")
	_ok(g.rake_claim_value() == 0.0 and g.rake_claim() == 0.0, "rake: nothing is paid in full before Monday")
	var shown: String = RakebackSheet.now_text()
	var val: float = g.rake_claim_value(true)
	_ok(absf(val - want * 2.0 * Data.RAKE_NOW) < 1e-6, "rake: claiming this week's now pays 90%% (%s)" % g.money(val))
	var chips0: float = g.chips()
	var paid: float = g.rake_claim(true)
	_ok(paid == val and shown.ends_with(" " + g.money(paid)) and absf(g.chips() - (chips0 + paid)) < 1e-6, "rake: Claim all now pays exactly the figure on it into chips (%s)" % shown)
	_ok(g.rake_total() == 0.0 and absf(float(g.counters.get("rake_cut", 0.0)) - want * 2.0 * 0.1) < 1e-6, "rake: the 10% is gone, nothing left to claim twice")
	_ok(g.rake_claim(true) == 0.0, "rake: a second claim pays nothing")


# ---- once a week, the calendar only forward ---------------------------------------

func _week(g) -> void:
	g.casino_game = "roulette"
	var t0: float = g.sim_time
	g.casino_stake(10000.0)
	var r: float = g.rake_total()
	_ok(absf(r - 10000.0 * 0.021 * Data.RAKE_SHARE) < 1e-6, "rake: roulette at its own edge (%s)" % g.money(r))
	var left: float = g.rake_full_in()
	_ok(left > 6.0 * 86400.0 and left <= WEEK, "rake: paid in full next Monday (%s)" % RakebackSheet.wait(left))
	g.sim_time = t0 + 6.5 * 86400.0
	_ok(g.rake_waiting() > 0.0 and g.rake_full_in() < 86400.0, "rake: still waiting on Sunday")
	g.sim_time = t0 + WEEK
	_ok(g.rake_waiting() == 0.0 and absf(g.rake_claim_value() - r) < 1e-6 and RakebackSheet.when_text() == g.money(r) + " ready to claim", "rake: on Monday all of it pays in full (%s)" % RakebackSheet.when_text())
	g.casino_stake(10000.0)
	_ok(absf(g.rake_claim_value() - r) < 1e-6 and absf(g.rake_claim_value(true) - (r + r * Data.RAKE_NOW)) < 1e-6, "rake: Claim pays last week's in full; Claim all now adds this week's at 90%")
	var shown: String = RakebackSheet.claim_text()
	var p: float = g.rake_claim()
	_ok(absf(p - r) < 1e-6 and shown == "Claim " + g.money(p) and absf(g.rake_waiting() - r) < 1e-6, "rake: Claim pays exactly its figure and leaves this week's to grow (%s, paid %s, waiting %s)" % [shown, g.money(p), g.money(g.rake_waiting())])
	# The clock set back: the week never goes back, so no early free claim.
	g.sim_time = t0 - WEEK
	g.casino_stake(10000.0)
	_ok(g.rake_waiting() > 0.0 and int(g.casino["rk_wk"]) == g._week() + 2, "rake: a clock set back keeps the later week")
	g.sim_time = t0 + WEEK
	_ok(g.rake_waiting() > 0.0, "rake: back to the real week it still waits for next Monday")
	g.sim_time = t0 + 2.0 * WEEK
	_ok(g.rake_waiting() == 0.0 and g.rake_total() > 0.0, "rake: then it is ready")
	g.rake_claim(true)
	g.sim_time = t0


# ---- bonus buys, doubles, unknown games ---------------------------------------------

func _kinds(g) -> void:
	g.casino_game = "classic"
	g.casino_stake(1000.0, 20.0, false)
	_ok(absf(g.rake_total() - 1000.0 * Data.RAKE_BUY_EDGE / 100.0 * Data.RAKE_SHARE) < 1e-6, "rake: a bonus buy (past one bet) earns at the buy's %.1f%% edge" % Data.RAKE_BUY_EDGE)
	g.rake_claim(true)
	g.casino_game = "blackjack"
	g.casino_stake(1000.0, 1.0, false)
	g.casino_stake(1000.0, 2.0, false, true)
	_ok(absf(g.rake_total() - 2000.0 * 0.004 * Data.RAKE_SHARE) < 1e-6, "rake: a blackjack double earns at blackjack's edge, not as a buy")
	g.rake_claim(true)
	g.casino_game = ""
	g.casino_stake(1000.0)
	_ok(absf(g.rake_total() - 1000.0 * Data.RAKE_MIN_EDGE / 100.0 * Data.RAKE_SHARE) < 1e-6, "rake: a bet outside a known game earns the smallest edge")
	g.rake_claim(true)
	# A huge bet: rakeback follows the edge on the whole stake, which only a
	# loss pays for (the 24 h cap makes a huge bet's edge bigger, never smaller).
	g.casino_game = "roulette"
	var big: float = g.casino_max_win() * 20.0
	g.casino["chips"] = big
	g.casino_stake(big)
	_ok(g.rake_total() < big * 0.021 and g.rake_total() > 0.0, "rake: an all-in bet earns a share of its edge, far less than it risks")
	g.rake_claim(true)
	g.casino["chips"] = 1.0e9


# ---- Casino night ------------------------------------------------------------------

func _night(g) -> void:
	var nodes: Dictionary = g.rebirth["nodes"]
	nodes.erase("u_casino")
	g._rb_cache = {}
	g.casino["night"] = 2
	g.casino["night_given"] = 1000.0
	g.casino_game = "vault"
	g.casino_stake(100.0)
	_ok(g.rake_total() == 0.0 and g.rake_claim() == 0.0, "rake: the house's chips on a Casino night earn none")
	g.casino["night"] = 3
	g.grant_node("u_casino")
	g.casino["chips"] = 1.0e9


func _roundtrip(g) -> void:
	## Through the real loader: a backup code of the game, restored (a
	## restore writes and reads the save file, which only real time does).
	if not g.restore_code(g.backup_code()):
		print("FAIL  rake: restore refused: " + String(g.restore_error))
		fails += 1


# ---- saves ----------------------------------------------------------------------------

func _saves(g) -> void:
	g.sim_time = -1.0   # a restore writes and reads the save file: real time only
	g.reset_game(true)
	g.grant_node("u_casino")
	g.casino["chips"] = 1.0e9
	g.casino_game = "neon"
	g.casino_stake(5000.0)
	var r: float = g.rake_total()
	var wk := int(g.casino["rk_wk"])
	_roundtrip(g)
	_ok(absf(g.rake_total() - r) < 1e-6 and int(g.casino["rk_wk"]) == wk, "rake: a save keeps the amount and its week (%s %d, %s %d)" % [g.money(r), wk, g.money(g.rake_total()), int(g.casino.get("rk_wk", -9))])
	var d: Dictionary = g.to_dict()
	var dc: Dictionary = d["casino"]
	dc.erase("rk")
	dc.erase("rk_ready")
	dc.erase("rk_wk")
	d["version"] = 47
	var m: Dictionary = g._migrate(d)
	_ok(int(m["version"]) >= 48 and float(m["casino"]["rk"]) == 0.0 and float(m["casino"]["rk_ready"]) == 0.0 and float(m["casino"]["rk_wk"]) == -1.0, "rake: an old save gets none (v48 step)")
	g.casino["rk"] = -5.0
	g.casino["rk_ready"] = "junk"
	g.casino["rk_wk"] = -7.0
	_roundtrip(g)
	_ok(g.rake_total() == 0.0 and int(g.casino["rk_wk"]) >= 0, "rake: damaged values read as none")
	g.rake_claim(true)
	_fresh(g)


# ---- rebirth ---------------------------------------------------------------------------

func _rebirth(g) -> void:
	g.casino_game = "vault"
	g.casino_stake(1.0e6)
	var due: float = g.rake_total()
	var paid0 := float(g.counters.get("rake_paid", 0.0))
	g.cash = 1.0e13
	var got: int = g.do_rebirth()
	_ok(got > 0 and g.rake_total() == 0.0 and absf(float(g.counters.get("rake_paid", 0.0)) - paid0 - due) < 1e-3, "rake: a rebirth pays the %s waiting in full to cash first, never silently lost" % g.money(due))
	g.grant_node("u_casino")
	g.casino["chips"] = 1.0e9


# ---- the restore guard -------------------------------------------------------------------

func _guard(g) -> void:
	g.sim_time = -1.0
	g.restore_guard = true
	g.reset_game(true)
	g.grant_node("u_casino")
	g.casino["chips"] = 1.0e9
	g.casino_game = "vault"
	g.casino_stake(1.0e5)
	var code: String = g.backup_code()
	var before: float = g.rake_total()
	var p: float = g.rake_claim(true)
	_ok(p > 0.0 and before > 0.0, "rake: claimed %s" % g.money(p))
	_ok(not g.restore_code(code) and g.rake_total() == 0.0, "rake: a backup from before a claim can't come back to claim again")
	g.restore_guard = false
	g.sim_time = _monday(g)


# ---- the game bar --------------------------------------------------------------------------

func _bar(g) -> void:
	g.reset_game(true)
	g.grant_node("u_casino")
	g.casino["chips"] = 1.0e9
	var row := CasinoGame.StatusRow.new()
	root.add_child(row)
	row.set_chips(g.chips())
	_ok(row.rk_l.visible and row.rk_l.text in ["Rakeback " + g.money(0.0) + " ›", "Rakeback " + g.money_short(0.0) + " ›"], "rake: the bar shows rakeback (%s / %s)" % [row.rk_l.text, g.money(0.0)])
	g.casino_game = "forge"
	g.casino_stake(12345.0)
	row.set_chips(g.chips())
	_ok(g.rake_total() > 0.0 and row.rk_l.text in ["Rakeback " + g.money(g.rake_total()) + " ›", "Rakeback " + g.money_short(g.rake_total()) + " ›"], "rake: one bet later it reads %s" % row.rk_l.text)
	g.casino["night"] = 2
	var nodes: Dictionary = g.rebirth["nodes"]
	nodes.erase("u_casino")
	g._rb_cache = {}
	row.set_chips(g.chips())
	_ok(not row.rk_l.visible, "rake: hidden on a Casino night")
	row.queue_free()
