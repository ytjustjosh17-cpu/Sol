extends SceneTree
## Landfall's engine and bots (1.11, PLAN_LANDFALL.md; 1.12 adds four map kinds,
## a spawn pick phase, teams and alliances, five buildings, bombard strikes,
## trade boats and sinking, a feed and a replay): both seeded maps, the
## rules (fronts, pockets, retreat, gold and buildings, boats, truces and
## offers, truce breakers, the story), the end of a match and fixed-seed bot
## win-rate checks on both maps with wide bands (catches a broken balance
## without flaking). Pure rules, no screen.
##   $G --headless --path . -s res://tests/landfall_test.gd
## The full balance numbers come from tests/landfall_bots.gd.

var fails := 0
var Sim: GDScript
var Bot: GDScript


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	Sim = load("res://scripts/pc/landfall/lf_sim.gd")
	Bot = load("res://scripts/pc/landfall/lf_player_bot.gd")
	var t0 := Time.get_ticks_msec()
	_map()
	_starts()
	_determinism()
	_growth()
	_costs()
	_attack_runs_out()
	_towns_and_cap()
	_never_negative()
	_truce()
	_dirty()
	_pause_and_advance()
	_win_share()
	_timer_end()
	_out()
	_speed()
	_small_map_unchanged()
	_large_map()
	_large_determinism()
	_front()
	_pockets()
	_retreat_and_estimate()
	_gold_and_buildings()
	_forts()
	_boats()
	_offers()
	_oath()
	_story()
	_bots()
	_bots_large()
	_old_constructor_unchanged()
	_map_kinds()
	_river_shape()
	_map_kinds_determinism()
	_many_rivals()
	_pick_phase()
	_teams_game()
	_side_wins()
	_alliances()
	_buildings_new()
	_strike()
	_trade_and_sink()
	_feed_and_replay()
	_perks_and_daily()
	_full_continent()
	print("landfall_test: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


## A match with the rivals asleep (no thinking), for exact rule checks.
func _quiet(seed: int, diff := "normal", rivals := 3, size := "small"):
	var s = Sim.new(seed, diff, rivals, size)
	for p in range(2, s.player_count() + 1):
		s._next_think[p] = 1 << 30
	return s


func _land_bfs(s, from: int) -> int:
	var seen := {from: true}
	var q := [from]
	while not q.is_empty():
		var i: int = q.pop_back()
		for j in s.neighbours(i):
			if s.terrain[j] != Sim.SEA and not seen.has(j):
				seen[j] = true
				q.append(j)
	return seen.size()


func _map() -> void:
	var size_ok := true
	var joined := true
	var towns_ok := true
	var hills_ok := true
	var rim_ok := true
	var players_ok := true
	var lands := {}
	for seed in [1, 2, 3, 7, 42, 99, 1234, 98765]:
		var s = Sim.new(seed, "normal")
		var land: int = s.land_cells()
		lands[land] = true
		size_ok = size_ok and land >= 300 and land <= 500
		var first := -1
		var nt := 0
		var nh := 0
		for i in s.terrain.size():
			if s.terrain[i] == Sim.SEA:
				continue
			if first < 0:
				first = i
			if s.terrain[i] == Sim.TOWN:
				nt += 1
			if s.terrain[i] == Sim.HILL:
				nh += 1
			var r: int = i / s.w
			var c: int = i % s.w
			if r == 0 or c == 0 or r == s.h - 1 or c == s.w - 1:
				rim_ok = false
		joined = joined and _land_bfs(s, first) == land
		towns_ok = towns_ok and nt >= 4 and nt <= 8
		hills_ok = hills_ok and nh >= land / 10 and nh <= land * 3 / 10
		players_ok = players_ok and s.player_count() >= 4 and s.player_count() <= 6
	_ok(size_ok, "every island has 300 to 500 land cells")
	_ok(joined, "every island is one connected landmass")
	_ok(towns_ok, "every island has 4 to 8 towns")
	_ok(hills_ok, "hills are 10 to 30% of the land")
	_ok(rim_ok, "sea all round the grid's edge")
	_ok(players_ok, "3 to 5 rivals picked from the seed")
	_ok(lands.size() >= 4, "different seeds make different islands")
	var s3 = Sim.new(5, "normal", 3)
	_ok(s3.player_count() == 4, "rivals can be set (3 rivals: 4 players)")
	var nbr: PackedInt32Array = s3.neighbours(5 * s3.w + 5)
	var mutual := true
	for j in nbr:
		mutual = mutual and (5 * s3.w + 5) in s3.neighbours(j)
	_ok(nbr.size() == 6 and mutual, "an inland cell has 6 neighbours and each sees it back")
	var a: Vector2 = Sim.hex_center(0, s3.w)
	var b: Vector2 = Sim.hex_center(1, s3.w)
	var c2: Vector2 = Sim.hex_center(s3.w, s3.w)
	_ok(is_equal_approx(b.x - a.x, sqrt(3.0)) and is_equal_approx(c2.y - a.y, 1.5) and is_equal_approx(c2.x - a.x, sqrt(3.0) / 2.0),
		"hex centres: x step sqrt(3), y step 1.5, odd rows shifted half a cell")


func _starts() -> void:
	var ok := true
	var near_easy := 0.0
	var near_norm := 0.0
	for seed in [11, 12, 13, 14, 15, 16]:
		for d in ["easy", "normal"]:
			var s = Sim.new(seed, d)
			for p in range(1, s.player_count() + 1):
				ok = ok and s.cells(p) == Sim.START_CELLS and is_equal_approx(s.troops(p), Sim.START_TROOPS) and s.alive(p)
			ok = ok and s.players[1].kind == "you"
			# nearest rival cell to the human's start, in land steps
			var home := -1
			for i in s.owner.size():
				if s.owner[i] == 1:
					home = i
					break
			var dist: PackedInt32Array = LfMap.land_dist(home, s.terrain, s.nb)
			var best := 1 << 20
			for i in s.owner.size():
				if s.owner[i] >= 2 and dist[i] >= 0:
					best = mini(best, dist[i])
			if d == "easy":
				near_easy += best
			else:
				near_norm += best
	_ok(ok, "every player starts with %d cells and %d troops" % [Sim.START_CELLS, Sim.START_TROOPS])
	_ok(near_easy > near_norm, "Easy starts the rivals farther from you (%.1f vs %.1f steps)" % [near_easy / 6.0, near_norm / 6.0])
	var s2 = Sim.new(21, "normal")
	var names := {}
	for p in range(1, s2.player_count() + 1):
		names[s2.players[p].name] = true
	_ok(names.size() == s2.player_count(), "every player has its own name")


func _play(seed: int, diff: String, style: String, ticks: int, size := "small"):
	var s = Sim.new(seed, diff, -1, size)
	var bot = Bot.new(style, seed)
	for k in ticks:
		bot.act(s)
		s.step()
	return s


func _determinism() -> void:
	var a = _play(77, "hard", "casual", 1500)
	var b = _play(77, "hard", "casual", 1500)
	var c = _play(78, "hard", "casual", 1500)
	_ok(a.owner == b.owner and a.terrain == b.terrain, "same seed and moves: same map after 1500 ticks")
	var same_tr := true
	for p in range(1, a.player_count() + 1):
		same_tr = same_tr and a.troops(p) == b.troops(p)
	_ok(same_tr and str(a.result()) == str(b.result()), "same seed: same troops and result")
	_ok(a.owner != c.owner, "another seed: another match")
	# advance() in odd-sized slices lands on the same state as step()
	var d = Sim.new(5, "normal")
	var e = Sim.new(5, "normal")
	for k in 200:
		d.step()
	while e.tick < 200:
		e.advance(0.037 if e.tick < 150 else 0.1)
	_ok(d.owner == e.owner and d.tick == e.tick, "advance() in small slices matches step()")


func _growth() -> void:
	var lo: float = Sim.grow_rate(40, 20.0, 200.0)
	var mid: float = Sim.grow_rate(40, 100.0, 200.0)
	var hi: float = Sim.grow_rate(40, 180.0, 200.0)
	_ok(mid > lo and mid > hi, "growth peaks at a middle fill (%.2f < %.2f > %.2f)" % [lo, mid, hi])
	_ok(Sim.grow_rate(40, 0.0, 200.0) > 0.0, "growth never stops at zero troops")
	_ok(Sim.grow_rate(40, 200.0, 200.0) == 0.0, "no growth at the cap")
	var per_small: float = Sim.grow_rate(30, 50.0, 100.0) / 30.0
	var per_big: float = Sim.grow_rate(240, 400.0, 800.0) / 240.0
	_ok(per_big < per_small * 0.7, "diminishing returns in cells (per cell %.3f at 240 vs %.3f at 30)" % [per_big, per_small])
	var s = _quiet(3)
	var t0: float = s.troops(1)
	for k in 50:
		s.step()
	_ok(s.troops(1) > t0 and s.troops(1) <= s.cap(1), "troops grow every tick and stay under the cap")


func _costs() -> void:
	var s = _quiet(4)
	var plain := -1
	var hill := -1
	var town := -1
	for i in s.terrain.size():
		match int(s.terrain[i]):
			Sim.PLAIN: plain = i if plain < 0 else plain
			Sim.HILL: hill = i if hill < 0 else hill
			Sim.TOWN: town = i if town < 0 else town
	_ok(s.cell_cost(2, hill) > s.cell_cost(2, plain), "a hill costs more than a plain")
	_ok(s.cell_cost(2, town) > s.cell_cost(2, hill), "a town costs more than a hill")
	_ok(s.cell_cost(0, plain) == Sim.NEUTRAL_COST and s.cell_cost(0, hill) == Sim.NEUTRAL_COST and s.cell_cost(0, town) == Sim.NEUTRAL_COST,
		"neutral land costs a flat %.1f on any terrain" % Sim.NEUTRAL_COST)
	var before: float = s.cell_cost(2, plain)
	s._tr[2] *= 3.0
	_ok(s.cell_cost(2, plain) > before, "a denser defender costs more")
	# A real fight: the defender loses troops as its cells fall.
	var s2 = _quiet(4)
	var c := -1
	for i in s2.owner.size():
		if s2.owner[i] == 1:
			c = i
			break
	var victim := -1
	for j in s2.neighbours(c):
		if s2.terrain[j] != Sim.SEA and s2.owner[j] == 0:
			victim = j
			break
	s2._set_owner(victim, 2)
	s2._tr[1] = 300.0
	var d0: float = s2.troops(2)
	var c0: int = s2.cells(2)
	_ok(s2.borders(1, 2) and s2.attack(1, 2, 0.5), "an attack starts on a shared border")
	_ok(not s2.attack(1, 3, 0.5) or s2.borders(1, 3), "no attack without a border")
	for k in 30:
		s2.step()
	_ok(s2.cells(2) < c0 and s2.troops(2) < d0 + 30 * 0.1 * 50.0, "the defender loses cells and troops")
	var s3 = _quiet(4)
	_ok(not s3.attack(1, 0, 0.01), "too few troops: no attack")
	_ok(s3.attack(1, 0, 0.25) and s3.attack(1, 0, 0.25) and s3.attacks_of(1).size() == 1, "a second send at the same target joins the first")


func _attack_runs_out() -> void:
	var s = _quiet(6)
	s._tr[1] = 10.0
	var c0: int = s.cells(1)
	_ok(s.attack(1, 0, 1.0), "send everything at neutral land")
	var pool_ok := true
	for k in 40:
		s.step()
		for a in s.attacks_of(1):
			pool_ok = pool_ok and float(a.troops) >= 0.0
	var want := int(floor(10.0 / Sim.NEUTRAL_COST + 1e-6))
	_ok(s.cells(1) - c0 == want, "10 troops take exactly %d neutral cells (took %d)" % [want, s.cells(1) - c0])
	_ok(s.attacks_of(1).is_empty() and pool_ok, "the attack stops when its troops run out, never below zero")


func _towns_and_cap() -> void:
	var s = _quiet(8)
	var town := -1
	for i in s.terrain.size():
		if s.terrain[i] == Sim.TOWN and s.owner[i] == 0:
			town = i
			break
	var cap0: float = s.cap(1)
	s.events()
	s._set_owner(town, 1)
	_ok(is_equal_approx(s.cap(1), cap0 + Sim.CAP_TOWN + Sim.CAP_CELL), "a town raises the cap by %d (plus the cell)" % Sim.CAP_TOWN)
	var ev: Array = s.events()
	_ok(ev.size() == 1 and ev[0].t == "town" and ev[0].p == 1, "taking a town is an event")
	_ok(s.events().is_empty(), "events clear on read")


func _never_negative() -> void:
	var ok := true
	for seed in [31, 32]:
		var s = Sim.new(seed, "hard")
		var bot = Bot.new("greedy", seed)
		while not s.over():
			bot.act(s)
			s.step()
			for p in range(1, s.player_count() + 1):
				ok = ok and s.troops(p) >= 0.0
				for a in s.attacks_of(p):
					ok = ok and float(a.troops) >= 0.0
	_ok(ok, "troops and attacks never go below zero (two greedy Hard matches)")


func _border_pair(s) -> void:
	# Hand player 2 a neutral cell next to the human so they share a border.
	for i in s.owner.size():
		if s.owner[i] != 1:
			continue
		for j in s.neighbours(i):
			if s.terrain[j] != Sim.SEA and s.owner[j] == 0:
				s._set_owner(j, 2)
				return


func _truce() -> void:
	var s = _quiet(9)
	_border_pair(s)
	s._tr[1] = 200.0
	s._tr[2] = 200.0
	_ok(s.attack(1, 2, 0.25), "you can attack a bordering rival")
	var before: float = s.troops(1)
	var sent: float = s.attacks_of(1)[0].troops
	s._start_truce(1, 2)
	_ok(s.attacks_of(1).is_empty() and is_equal_approx(s.troops(1), before + sent), "a truce stops the attack and refunds it")
	_ok(not s.attack(1, 2, 0.5), "truce: you cannot attack them")
	_ok(not s.attack(2, 1, 0.5), "truce: they cannot attack you")
	_ok(s.truce_with(1) == 2 and s.truce_with(2) == 1 and s.truce_left(1) > Sim.TRUCE_S - 0.2, "truce_with and truce_left")
	_ok(not s.truce_ask(1, 3), "one truce at a time")
	for k in int(Sim.TRUCE_S / Sim.TICK_S) + 1:
		s.step()
	_ok(s.truce_with(1) == 0 and s.attack(1, 2, 0.25), "the truce ends after %d s and attacks work again" % Sim.TRUCE_S)
	# Asking: some say yes, some say no; a no is an event and blocks asking for a while.
	var yes := 0
	var no := 0
	for seed in range(40, 60):
		var t = _quiet(seed)
		var ok: bool = t.truce_ask(1, 2)
		var ev: Array = t.events()
		if ok:
			yes += 1
		else:
			no += 1
			if ev.is_empty() or ev[0].t != "truce_no" or t.truce_cooldown(1) <= 0.0 or t.truce_ask(1, 3):
				no = -100
	_ok(yes > 0 and no > 0, "rivals sometimes accept and sometimes refuse a truce (%d yes, %d no)" % [yes, no])


func _dirty() -> void:
	var s = Sim.new(12, "hard")
	var bot = Bot.new("greedy", 12)
	s.take_dirty()
	var ok := true
	var moved := 0
	for k in 600:
		var before: PackedByteArray = s.owner.duplicate()
		bot.act(s)
		s.step()
		var d: PackedInt32Array = s.take_dirty()
		var want := {}
		for i in s.owner.size():
			if s.owner[i] != before[i]:
				want[i] = true
		var got := {}
		for i in d:
			got[i] = true
		ok = ok and got.size() == d.size() and got.size() == want.size()
		for i in want:
			ok = ok and got.has(i)
		moved += want.size()
	_ok(ok and moved > 100, "take_dirty lists exactly the changed cells, once each (%d changes)" % moved)
	_ok(s.take_dirty().is_empty(), "take_dirty is empty right after a read")


func _pause_and_advance() -> void:
	var s = _quiet(13)
	s.paused = true
	s.step()
	s.advance(2.0)
	_ok(s.tick == 0, "paused: no steps")
	s.paused = false
	s.advance(5.0)
	_ok(s.tick == Sim.MAX_STEPS, "advance runs at most %d ticks a call" % Sim.MAX_STEPS)
	s.advance(0.25)
	_ok(s.tick == Sim.MAX_STEPS + 2 or s.tick == Sim.MAX_STEPS + 3, "advance runs whole ticks only")
	_ok(is_equal_approx(s.elapsed(), s.tick * Sim.TICK_S) and is_equal_approx(s.time_left(), Sim.MATCH_S - s.elapsed()), "elapsed and time_left")


func _give(s, p: int, n: int) -> void:
	for i in s.owner.size():
		if n <= 0:
			return
		if s.terrain[i] != Sim.SEA and s.owner[i] == 0:
			s._set_owner(i, p)
			n -= 1


func _win_share() -> void:
	var s = _quiet(14)
	var need: int = int(ceil(s.land_cells() * Sim.WIN_SHARE)) - s.cells(1)
	_give(s, 1, need - 1)
	s.step()
	_ok(not s.over(), "just under 70%: still playing")
	_give(s, 1, 1)
	s.step()
	var r: Dictionary = s.result()
	_ok(s.over() and r.reason == "share" and r.winner == 1 and r.place == 1 and not r.out, "70% of the land wins")
	var tk: int = s.tick
	s.step()
	s.advance(1.0)
	_ok(s.tick == tk, "no steps after the end")
	var s2 = _quiet(14)
	_give(s2, 2, int(ceil(s2.land_cells() * Sim.WIN_SHARE)))
	s2.step()
	var r2: Dictionary = s2.result()
	_ok(s2.over() and r2.winner == 2 and r2.place > 1, "a rival at 70% ends the match too")


func _timer_end() -> void:
	var s = _quiet(15)
	_give(s, 1, 20)
	s.tick = Sim.MATCH_TICKS - 1
	s.step()
	var r: Dictionary = s.result()
	_ok(s.over() and r.reason == "time" and r.winner == 1 and r.place == 1, "time up: the largest wins (you)")
	var s2 = _quiet(15)
	_give(s2, 3, 20)
	s2.tick = Sim.MATCH_TICKS - 1
	var hist0: int = s2._hist.size()
	s2.step()
	var r2: Dictionary = s2.result()
	_ok(s2._hist.size() - hist0 == s2._np - 1, "time up: the chart ends with one point, not two (%d for %d players)" % [s2._hist.size() - hist0, s2._np - 1])
	_ok(s2.over() and r2.reason == "time" and r2.winner == 3 and r2.place == 2, "time up: a bigger rival wins, you place by size")


func _out() -> void:
	var s = _quiet(16)
	s.events()
	for i in s.owner.size():
		if s.owner[i] == 1:
			s._set_owner(i, 2)
	s.step()
	var r: Dictionary = s.result()
	_ok(s.over() and r.reason == "out" and r.out and r.place == s.player_count(), "lose all your land: out, last place")
	var outs := 0
	for e in s.events():
		if e.t == "out" and e.p == 1:
			outs += 1
	_ok(outs == 1, "being knocked out is an event")
	# An attack into a player who goes out stops and refunds.
	var t = _quiet(17)
	_border_pair(t)
	t._tr[1] = 30.0
	t.attack(1, 2, 0.5)
	var held: float = t.troops(1) + t.attacks_of(1)[0].troops
	for i in t.owner.size():
		if t.owner[i] == 2:
			t._set_owner(i, 3)
	t.step()
	_ok(not t.alive(2) and t.attacks_of(1).is_empty() and t.troops(1) >= held, "an attack into a knocked-out rival refunds")


func _speed() -> void:
	var t0 := Time.get_ticks_usec()
	var s = Sim.new(18, "normal")
	var bot = Bot.new("cautious", 18)
	var n := 0
	while not s.over():
		bot.act(s)
		s.step()
		n += 1
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_ok(ms < 500.0, "a whole match (%d ticks) runs headless in %.0f ms (under 500)" % [n, ms])


func _bots() -> void:
	# [difficulty, style, lowest win, highest win, most knocked out]
	var bands := [["easy", "casual", 0.6, 0.97, 1.0], ["hard", "casual", 0.05, 0.45, 1.0],
		["easy", "eager", 0.35, 1.0, 0.2], ["hard", "skilled", 0.15, 0.65, 1.0]]
	for b in bands:
		var wins := 0
		var outs := 0
		for k in 40:
			var r: Dictionary = _play_out(5000 + k, b[0], b[1]).result()
			if r.place == 1 and not r.out:
				wins += 1
			if r.out:
				outs += 1
		var rate := wins / 40.0
		var out := outs / 40.0
		_ok(rate >= b[2] and rate <= b[3] and out <= b[4], "%s %s wins %.0f%% of 40 fixed matches (band %.0f to %.0f%%), out %.0f%% (at most %.0f%%)" % [b[0], b[1], rate * 100.0, b[2] * 100.0, b[3] * 100.0, out * 100.0, b[4] * 100.0])
	var top2 := 0
	for k in 30:
		var s = _play_out(6000 + k, "easy", "cautious")
		if s.result().place <= 2 and not s.result().out:
			top2 += 1
	_ok(top2 >= 27, "a sensible player is top 2 on Easy (%d of 30)" % top2)


func _play_out(seed: int, diff: String, style: String, size := "small"):
	var s = Sim.new(seed, diff, -1, size)
	var bot = Bot.new(style, seed)
	while not s.over():
		bot.act(s)
		s.step()
	return s



# ---- PLAN_LANDFALL.md ---------------------------------------------------------

## The small island is made exactly as before the Archipelago came (same seed,
## same bytes), so old seeds still make the same matches' maps.
func _small_map_unchanged() -> void:
	var want := SMALL_MD5
	var ok := true
	for k in want.size():
		var s = Sim.new([1, 2, 42][k], "normal")
		ok = ok and s.terrain.hex_encode().md5_text() == want[k]
	_ok(ok, "the small island is byte for byte the same for the same seed")
	var s2 = Sim.new(3, "normal")
	_ok(s2.size == "small" and s2.w == LfMap.W and s2.h == LfMap.H and is_equal_approx(s2.match_s(), 360.0),
		"the small map: %d x %d, 6 minutes" % [LfMap.W, LfMap.H])


const SMALL_MD5 := ["21149d986c279a988272570864ed11bd", "52e025399d7997a72976140dd97a6db4", "f1106f4bd7ef6bf165f476d165dcc93e"]   # seeds 1, 2, 42 (as in 1.11.10)


func _large_map() -> void:
	var grid_ok := true
	var pieces_ok := true
	var islet_ok := true
	var start_ok := true
	var rivals_ok := true
	var land_ok := true
	for seed in [1, 2, 3, 7, 42, 99]:
		var s = Sim.new(seed, "normal", -1, "large")
		grid_ok = grid_ok and s.w == LfMap.LW and s.h == LfMap.LH and is_equal_approx(s.match_s(), 600.0) and s.size == "large"
		rivals_ok = rivals_ok and s.player_count() >= 6 and s.player_count() <= 8
		land_ok = land_ok and s.land_cells() >= 800 and s.land_cells() <= 1150
		var comp: PackedInt32Array = LfMap.components(s.terrain, s.nb)
		var sizes := {}
		for i in s.terrain.size():
			if comp[i] > 0:
				sizes[comp[i]] = int(sizes.get(comp[i], 0)) + 1
		pieces_ok = pieces_ok and sizes.size() >= 4 and sizes.size() <= 6
		# Islets: no land of another piece within two steps (boats only).
		for i in s.terrain.size():
			if comp[i] == 0 or not s.on_islet(i):
				continue
			for j in s.neighbours(i):
				for k in s.neighbours(j):
					if comp[k] > 0 and comp[k] != comp[i]:
						islet_ok = false
		# Every start is on the main island with room to grow.
		for p in range(1, s.player_count() + 1):
			var home := -1
			for i in s.owner.size():
				if s.owner[i] == p:
					home = i
					break
			start_ok = start_ok and s.cells(p) == Sim.START_CELLS and home >= 0 and not s.on_islet(home)
			var d: PackedInt32Array = LfMap.land_dist(home, s.terrain, s.nb)
			var room := 0
			for i in s.owner.size():
				if d[i] >= 0 and d[i] <= 4 and s.owner[i] == 0:
					room += 1
			start_ok = start_ok and room >= 12
	_ok(grid_ok, "the Archipelago: %d x %d, 10 minutes" % [LfMap.LW, LfMap.LH])
	_ok(land_ok, "the Archipelago has 800 to 1150 land cells")
	_ok(rivals_ok, "the Archipelago has 5 to 7 rivals")
	_ok(pieces_ok, "a main island and 3 to 5 islets")
	_ok(islet_ok, "islets lie at least two sea cells off other land (boats only)")
	_ok(start_ok, "every player starts on the main island with open land near")
	var s2 = Sim.new(4, "normal", -1, "large")
	var islet := -1
	for c in s2.coast_cells():
		if s2.on_islet(c):
			islet = c
			break
	var reach := false
	for p in range(1, s2.player_count() + 1):
		reach = reach or s2.touches(islet, p)
	_give_coast(s2)
	_ok(islet >= 0 and not reach and s2.can_boat(1, islet), "an islet is not next to anyone, but a boat can reach it")


func _large_determinism() -> void:
	var a = _play(55, "hard", "skilled", 1500, "large")
	var b = _play(55, "hard", "skilled", 1500, "large")
	var same: bool = a.owner == b.owner and a.terrain == b.terrain and str(a.result()) == str(b.result())
	for p in range(1, a.player_count() + 1):
		same = same and a.troops(p) == b.troops(p) and a.gold(p) == b.gold(p)
	_ok(same, "the Archipelago: same seed and moves, same match after 1500 ticks")
	var t0 := Time.get_ticks_usec()
	var s = Sim.new(18, "normal", -1, "large")
	var bot = Bot.new("cautious", 18)
	while not s.over():
		bot.act(s)
		s.step()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_ok(ms < 1500.0, "a whole Archipelago match runs headless in %.0f ms (under 1500)" % ms)


## The front takes the most surrounded cells first: the cells an attack takes
## have more of the attacker's neighbours than the border cells it passed over.
func _front() -> void:
	var s = _quiet(19)
	s._tr[1] = 300.0
	var taken_n := 0.0
	var border_n := 0.0
	var nt := 0
	var nb_ := 0
	s.attack(1, 0, 1.0)
	for k in 60:
		var before: PackedByteArray = s.owner.duplicate()
		var cand := []
		for i in s.owner.size():
			if s.terrain[i] != Sim.SEA and s.owner[i] == 0 and s.touches(i, 1):
				cand.append(i)
		s.step()
		for i in cand:
			var m := 0
			for j in s.neighbours(i):
				if s.terrain[j] != Sim.SEA and before[j] == 1:
					m += 1
			if s.owner[i] == 1:
				taken_n += m
				nt += 1
			else:
				border_n += m
				nb_ += 1
		if s.attacks_of(1).is_empty():
			break
	var ta := taken_n / maxf(1.0, nt)
	var ba := border_n / maxf(1.0, nb_)
	_ok(nt > 30 and ta > ba + 0.3, "the front takes the most surrounded cells first (%.2f owned neighbours taken vs %.2f left)" % [ta, ba])
	var s2 = _quiet(19)
	s2._tr[1] = 300.0
	s2.attack(1, 0, 0.5)
	for k in 5:
		s2.step()
	var fr: Array = s2.attacks()
	var home := Vector2.ZERO
	for i in s2.owner.size():
		if s2.owner[i] == 1:
			home = Sim.hex_center(i, s2.w)
			break
	_ok(fr.size() == 1 and fr[0].from == 1 and fr[0].to == 0 and float(fr[0].troops) > 0.0 and (fr[0].at as Vector2).distance_to(home) < 12.0,
		"attacks() lists the attack with its troops and a front near its land")


## A cell cut off by the attacker falls to it free.
func _pockets() -> void:
	var s = _quiet(20)
	var j := -1
	for i in s.terrain.size():
		if s.terrain[i] == Sim.SEA or s.owner[i] != 0 or s.terrain[i] == Sim.TOWN:
			continue
		var ok := true
		for x in s.neighbours(i):
			ok = ok and s.terrain[x] != Sim.SEA and s.owner[x] == 0 and s.terrain[x] != Sim.TOWN
		if ok:
			j = i
			break
	var ring: PackedInt32Array = s.neighbours(j)
	var c := ring[0]
	s._set_owner(j, 2)
	s._set_owner(c, 2)
	for k in range(1, ring.size()):
		s._set_owner(ring[k], 1)
	var a = Sim.Atk.new()
	a.from = 1
	a.to = 2
	a.pool = 100.0
	var cells2: int = s.cells(2)
	s._take(a, c)
	_ok(s.owner[c] == 1 and s.owner[j] == 1 and s.cells(2) == cells2 - 2, "taking the last way out of a pocket takes the pocket too")


func _retreat_and_estimate() -> void:
	var s = _quiet(21)
	_border_pair(s)
	s._tr[1] = 200.0
	s.attack(1, 2, 0.5)
	var held: float = s.troops(1)
	var sent: float = s.attacks_of(1)[0].troops
	s.events()
	_ok(s.retreat(1, 2) and s.attacks_of(1).is_empty(), "retreat ends the attack")
	_ok(is_equal_approx(s.troops(1), held + sent * (1.0 - Sim.RETREAT_LOSS)), "retreat brings 75%% home (%.1f of %.1f)" % [s.troops(1) - held, sent])
	var ev: Array = s.events()
	_ok(ev.size() == 1 and ev[0].t == "retreat" and ev[0].p == 1 and ev[0].to == 2 and not s.retreat(1, 2), "retreat is an event, and only once")
	var t = _quiet(6)
	t._tr[1] = 30.0
	var est: int = t.estimate(1, 0, 0.5)
	var c0: int = t.cells(1)
	t.attack(1, 0, 0.5)
	for k in 30:
		t.step()
	_ok(est == int(15.0 / Sim.NEUTRAL_COST) and t.cells(1) - c0 == est, "estimate says what a send at open land takes (%d, took %d)" % [est, t.cells(1) - c0])
	_border_pair(t)
	t._tr[1] = 300.0
	t._tr[2] = 60.0
	var e1: int = t.estimate(1, 2, 0.5)
	t._tr[2] = 200.0
	_ok(e1 > 0 and t.estimate(1, 2, 0.5) < e1 and t.estimate(1, 2, 0.5) <= t.cells(2), "a denser rival: fewer cells, never more than it has")
	_ok(is_equal_approx(Sim.SEND_MIN, 0.05) and is_equal_approx(Sim.SEND_DEFAULT, 0.3) and t.attack(1, 0, 0.05), "the slider sends from 5%")


func _own_spot(s, p: int) -> int:
	for i in s.owner.size():
		if s.owner[i] == p and (s.terrain[i] == Sim.PLAIN or s.terrain[i] == Sim.HILL) and s.building(i) == 0:
			return i
	return -1


func _gold_and_buildings() -> void:
	var s = _quiet(23)
	_ok(is_equal_approx(s.gold(1), Sim.START_GOLD) and s.gold_rate(1) > 0.0, "everyone starts with a little gold and gets more")
	var g0: float = s.gold(1)
	for k in 10:
		s.step()
	_ok(is_equal_approx(s.gold(1), g0 + s.gold_rate(1) * 1.0), "gold comes in every tick (%.2f a second)" % s.gold_rate(1))
	_ok(s.gold_rate(1) < Sim.GOLD_K * Sim.START_CELLS + 0.001, "gold has diminishing returns in land")
	var c := _own_spot(s, 1)
	_ok(not s.can_build(1, "camp", c), "no camp without the gold")
	s._gold[1] = 10000.0
	var cost1: float = s.build_cost(1, "camp")
	var cap0: float = s.cap(1)
	s.events()
	_ok(s.build(1, "camp", c) and s.building(c) == 1 and is_equal_approx(s.gold(1), 10000.0 - cost1), "a camp is built and its gold spent")
	_ok(is_equal_approx(s.cap(1), cap0 + Sim.CAP_CAMP), "a camp adds %d troop room" % Sim.CAP_CAMP)
	var ev: Array = s.events()
	_ok(ev.size() == 1 and ev[0].t == "built" and ev[0].kind == "city" and ev[0].cell == c and c in s.take_dirty(), "building is an event and repaints the cell")
	_ok(s.build_cost(1, "camp") > cost1 and s.buildings_of(1).camp == 1, "each camp costs more than the last (%.0f then %.0f)" % [cost1, s.build_cost(1, "camp")])
	_ok(not s.can_build(1, "camp", c) and not s.can_build(1, "fort", c), "one building a cell")
	var town := -1
	var other := -1
	for i in s.owner.size():
		if s.terrain[i] == Sim.TOWN and town < 0:
			town = i
		if s.owner[i] == 2 and other < 0:
			other = i
	s._set_owner(town, 1)
	_ok(not s.can_build(1, "camp", town) and not s.can_build(1, "camp", other) and not s.can_build(1, "castle", _own_spot(s, 1)),
		"no building on a town, on someone else's land or of an unknown kind")
	# A taken building changes hands.
	s._set_owner(c, 2)
	_ok(s.buildings_of(1).camp == 0 and s.buildings_of(2).camp == 1 and s.building(c) == 1, "a taken camp is the taker's")
	_ok(Sim.BUILD_KINDS == ["city", "fort", "port", "factory", "bombard"] and s.build_cost(1, "camp") == s.build_cost(1, "city"), "five kinds (the camp is the city now, and still answers to its old name)")


func _forts() -> void:
	var s = _quiet(24)
	_border_pair(s)
	var f := _own_spot(s, 2)
	var near := -1
	var far := -1
	for i in s.owner.size():
		if s.owner[i] != 2 or s.terrain[i] != Sim.PLAIN:
			continue
		var d: int = s._steps(f, i)
		if d >= 1 and d <= Sim.FORT_R and near < 0:
			near = i
		if d > Sim.FORT_R and far < 0:
			far = i
	if near < 0:
		for x in s.neighbours(f):
			if s.terrain[x] == Sim.PLAIN:
				s._set_owner(x, 2)
				near = x
				break
	var plain_cost: float = s.cell_cost(2, near)
	s._gold[2] = 10000.0
	s.build(2, "fort", f)
	_ok(is_equal_approx(s.cell_cost(2, near), plain_cost * Sim.FORT_COST) and s.fortified(near), "land within %d steps of a fort costs %.1fx (%.1f to %.1f)" % [Sim.FORT_R, Sim.FORT_COST, plain_cost, s.cell_cost(2, near)])
	_ok(far < 0 or not s.fortified(far), "land farther away does not")
	_ok(s.cell_cost(0, near) == Sim.NEUTRAL_COST, "open land never has a fort's cost")
	_ok(s.build_cost(2, "fort") > s.build_cost(1, "fort"), "a second fort costs more")


func _islet_cell(s) -> int:
	for c in s.coast_cells():
		if s.on_islet(c) and s.owner[c] == 0:
			return c
	return -1


## Hands the human a neutral cell on the main island's coast (a harbour).
func _give_coast(s) -> int:
	for x in s.coast_cells():
		if s.owner[x] == 0 and not s.on_islet(x):
			s._set_owner(x, 1)
			return x
	return -1


func _boats() -> void:
	var s = _quiet(25, "normal", 5, "large")
	_ok(not s.can_boat(1, _islet_cell(s)) or s._coast_n[1] > 0, "no boats without a coast")
	_give_coast(s)
	s._tr[1] = 200.0
	var c := _islet_cell(s)
	s.events()
	_ok(not s.can_boat(1, _own_spot(s, 1)) and s.can_boat(1, c), "a boat goes to someone else's shore, not your own")
	var t0: float = s.troops(1)
	_ok(s.boat(1, c, 0.5) and is_equal_approx(s.troops(1), t0 * 0.5), "a boat takes the slider's share")
	var bs: Array = s.boats()
	_ok(bs.size() == 1 and bs[0].from == 1 and bs[0].to == 0 and bs[0].cell == c and float(bs[0].troops) > 0.0, "boats() lists it")
	var ev: Array = s.events()
	_ok(ev.size() == 1 and ev[0].t == "boat" and ev[0].p == 1 and ev[0].cell == c, "a launch is an event")
	var c2 := -1
	for x in s.coast_cells():
		if s.on_islet(x) and s.owner[x] == 0 and s._piece[x] != s._piece[c]:
			c2 = x
	s.boat(1, c2, 0.2)
	var c3 := -1
	for x in s.coast_cells():
		if s.owner[x] == 0 and x != c and x != c2:
			c3 = x
			break
	_ok(s.boats().size() == 2 and not s.can_boat(1, c3) and not s.boat(1, c3, 0.2), "at most %d boats at once" % Sim.BOATS)
	var p0: Vector2 = s.boats()[0].at
	s.step()
	_ok((s.boats()[0].at as Vector2).distance_to(p0) > 0.1, "a boat moves every tick")
	var landed := false
	var n0: int = s.cells(1)
	for k in 600:
		s.step()
		for e in s.events():
			if e.t == "landed" and e.p == 1 and e.cell == c:
				landed = true
		if s.boats().is_empty() and s.attacks_of(1).is_empty():
			break
	_ok(landed and s.owner[c] == 1, "the boat lands and takes the shore")
	_ok(s.cells(1) > n0 + 2 and s.stats(1).boats == 2, "the landing carries on as an attack inland (%d cells more)" % (s.cells(1) - n0))
	# A boat at a truce partner's shore turns home.
	var t = _quiet(26, "normal", 5, "large")
	var harbour := _give_coast(t)
	t._tr[1] = 40.0
	var shore := -1
	for x in t.coast_cells():
		if t.owner[x] == 0 and t.on_islet(x):
			shore = x
			break
	t._set_owner(shore, 2)
	var went: bool = t.boat(1, shore, 1.0)
	t._start_truce(1, 2)
	for k in 600:
		t.step()
		if t.boats().is_empty():
			break
	_ok(went and harbour >= 0 and t.owner[shore] == 2 and t.troops(1) >= 39.0 and not t.can_boat(1, shore), "a boat at a truce partner's shore goes home; no new boats at them")


func _offers() -> void:
	var s = _quiet(27)
	s.events()
	_ok(s.offer_truce(2) and s.offer() == 2 and absf(s.offer_left() - Sim.OFFER_S) < 0.01, "a rival offers you a truce for %d s" % Sim.OFFER_S)
	var ev: Array = s.events()
	_ok(ev.size() == 1 and ev[0].t == "offer" and ev[0].p == 2 and not s.offer_truce(3), "an offer is an event; one at a time")
	for k in int(Sim.OFFER_S / Sim.TICK_S) + 1:
		s.step()
	_ok(s.offer() == 0 and s.truce_with(1) == 0 and not s.accept_offer(), "an offer runs out after %d s" % Sim.OFFER_S)
	_ok(not s.offer_truce(2) and s.offer_truce(3), "the same rival waits before offering again")
	_ok(s.accept_offer() and s.truce_with(1) == 3 and absf(s.truce_left(1) - Sim.TRUCE_S) < 0.11 and s.offer() == 0, "accepting starts a %d s truce" % Sim.TRUCE_S)
	var t = _quiet(28)
	t.offer_truce(2)
	t.decline_offer()
	_ok(t.offer() == 0 and t.truce_with(1) == 0 and not t.offer_truce(2), "declining ends the offer")
	# Rivals make truces with each other.
	var made := false
	for seed in range(60, 80):
		var u = _quiet(seed, "normal", 4)
		if u.truce_ask(2, 3):
			made = u.truce_between(2, 3) and u.truce_between(3, 2)
			break
	_ok(made, "rivals make truces with each other")


func _oath() -> void:
	var s = _quiet(29)
	_border_pair(s)
	var cell := -1
	for i in s.owner.size():
		if s.owner[i] == 1 and s.terrain[i] == Sim.PLAIN:
			cell = i
			break
	var plain_cost: float = s.cell_cost(1, cell)
	s._start_truce(1, 2)
	s.events()
	_ok(s.break_truce(1) and s.truce_with(1) == 0 and s.truce_with(2) == 0, "you can break a truce")
	var ev: Array = s.events()
	_ok(ev.size() == 1 and ev[0].t == "truce_broken" and ev[0].p == 1 and ev[0].with == 2, "breaking is an event")
	_ok(absf(s.oath_left(1) - Sim.OATH_S) < 0.01, "a breaker is marked for %d s" % Sim.OATH_S)
	_ok(is_equal_approx(s.cell_cost(1, cell), plain_cost * Sim.OATH_COST), "a marked breaker's land is cheaper to take (%.1f to %.1f)" % [plain_cost, s.cell_cost(1, cell)])
	s._truce_cd[1] = 0
	var any_yes := false
	for k in 10:
		s._truce_cd[1] = 0
		any_yes = any_yes or s.truce_ask(1, 3)
	_ok(not any_yes and not s.offer_truce(3), "nobody makes a truce with a breaker")
	for k in int(Sim.OATH_S / Sim.TICK_S) + 1:
		s.step()
	var unmarked: float = float(Sim.TERRAIN_COST[Sim.PLAIN]) * (Sim.COST_BASE + Sim.COST_DENS * s.density(1))
	_ok(s.oath_left(1) == 0.0 and is_equal_approx(s.cell_cost(1, cell), unmarked) and s.distrusted(1), "the mark fades after %d s; the mistrust lasts" % Sim.OATH_S)
	for k in int((Sim.DISTRUST_S - Sim.OATH_S) / Sim.TICK_S) + 1:
		s.step()
	_ok(not s.distrusted(1) and s.offer_truce(3), "after %d s rivals deal with you again" % Sim.DISTRUST_S)
	_ok(not s.break_truce(2), "no truce, nothing to break")


func _story() -> void:
	var s = _play(30, "normal", "casual", 100)
	var hs: Array = s.history()
	var ok: bool = hs.size() == s.player_count() + 1
	for p in range(1, hs.size()):
		ok = ok and (hs[p] as PackedFloat32Array).size() == 3
	_ok(ok, "history: a land share for every player every %d s from the start (3 samples at 10 s)" % Sim.HIST_S)
	var sum := 0.0
	for p in range(1, hs.size()):
		sum += (hs[p] as PackedFloat32Array)[2]
	_ok(is_equal_approx((hs[1] as PackedFloat32Array)[0], float(Sim.START_CELLS) / s.land_cells()) and sum <= 1.0, "history starts at the start and adds up to at most all the land")
	var t = _quiet(6)
	t._tr[1] = 10.0
	t.attack(1, 0, 1.0)
	for k in 40:
		t.step()
	var st: Dictionary = t.stats(1)
	_ok(st.taken == 3 and st.lost == 0 and is_equal_approx(st.peak, float(t.cells(1)) / t.land_cells()) and st.built == 0 and st.boats == 0 and st.beaten == 0,
		"stats count cells taken and peak land (%s)" % str(st))
	var u = _quiet(32)
	for i in u.owner.size():
		if u.owner[i] == 2:
			u._set_owner(i, 1)
	_ok(u.stats(2).lost == Sim.START_CELLS, "stats count cells lost")
	var m = _play_out(33, "easy", "skilled")
	var sm: Dictionary = m.stats(1)
	_ok(sm.taken > 50 and sm.peak > 0.2, "a whole match: %d cells taken, peak %.0f%%, %d beaten, %d built" % [sm.taken, sm.peak * 100.0, sm.beaten, sm.built])


func _bots_large() -> void:
	# [difficulty, style, lowest win, highest win]
	var bands := [["easy", "casual", 0.45, 0.97], ["hard", "skilled", 0.25, 0.85]]
	for b in bands:
		var wins := 0
		var early := 0
		for k in 20:
			var s = _play_out(7000 + k, b[0], b[1], "large")
			var r: Dictionary = s.result()
			if r.place == 1 and not r.out:
				wins += 1
			if s.elapsed() < 60.0:
				early += 1
		var rate := wins / 20.0
		_ok(rate >= b[2] and rate <= b[3] and early == 0, "Archipelago %s %s wins %.0f%% of 20 fixed matches (band %.0f to %.0f%%), none over in a minute" % [b[0], b[1], rate * 100.0, b[2] * 100.0, b[3] * 100.0])


# ---- 1.12: Landfall grows up (PLAN_1.12.md) -------------------------------------

## Old constructor calls make the same maps, starts and rivals as before 1.12
## (values recorded from the unmodified code: terrain and owner md5 prefixes).
const OLD_CTOR := [
	["small", 1, "normal", "21149d98", "5e1e9ef2", "Heath/builder Fern/raider Brine/schemer Gale/schemer Ash/builder"],
	["small", 1, "easy", "21149d98", "bff6fb30", "Heath/builder Fern/raider Brine/schemer Gale/schemer Ash/builder"],
	["small", 42, "normal", "f1106f4b", "6d067f2c", "Ash/builder Cinder/raider Dune/schemer Fern/raider Gale/builder"],
	["small", 99, "normal", "a49b3122", "116a3596", "Ember/builder Fern/raider Dune/schemer Ash/schemer"],
	["large", 1, "normal", "d79da1ea", "af804084", "Ember/builder Brine/raider Ash/schemer Heath/seafarer Gale/schemer Fern/schemer"],
	["large", 7, "easy", "235c360e", "265000b0", "Ash/builder Cinder/raider Brine/schemer Gale/seafarer Fern/seafarer Dune/seafarer Ember/raider"],
	["large", 7, "normal", "235c360e", "0097c82d", "Ash/builder Cinder/raider Brine/schemer Gale/seafarer Fern/seafarer Dune/seafarer Ember/raider"],
	["large", 42, "normal", "35d179fc", "a2118659", "Dune/builder Brine/raider Ash/schemer Gale/seafarer Fern/builder"],
]


func _old_constructor_unchanged() -> void:
	var ok := true
	for e in OLD_CTOR:
		var s = Sim.new(e[1], e[2], -1, e[0])
		var who := []
		for p in range(2, s.player_count() + 1):
			who.append("%s/%s" % [s.players[p].name, s.players[p].kind])
		var got := [s.terrain.hex_encode().md5_text().substr(0, 8), s.owner.hex_encode().md5_text().substr(0, 8), " ".join(who)]
		if got != [e[3], e[4], e[5]]:
			ok = false
			print("  old constructor differs for ", e[0], " ", e[1], " ", e[2], ": ", got)
		var kind: String = s.map_kind()
		ok = ok and kind == ("island" if e[0] == "small" else "archipelago") and s.teams() == 0 and not s.picking()
	_ok(ok, "old constructor calls (size small/large) give the same maps, starts and rivals as before 1.12")
	var s2 = Sim.new(5, "normal", 4, "large", {})
	var s3 = Sim.new(5, "normal", 4, "large")
	_ok(s2.owner == s3.owner and s2.terrain == s3.terrain and s2.size == "large", "an empty opts is the same as none")
	_ok(Sim.NAMES.size() >= 14 and Sim.MAPS == ["island", "archipelago", "continent", "river", "daily"], "14 or more names, five map ids")
	var s4 = Sim.new(9, "normal", -1, "small", {"map": "archipelago"})
	var s5 = Sim.new(9, "normal", -1, "large")
	_ok(s4.terrain == s5.terrain and s4.owner == s5.owner, "opts map wins over size (archipelago by opts is the large map)")


func _map_kinds() -> void:
	var okc := true
	var okr := true
	var land_c := []
	var land_r := []
	for seed in [1, 2, 3, 4, 5]:
		var c = Sim.new(seed, "normal", -1, "small", {"map": "continent"})
		var n: int = c.land_cells()
		land_c.append(n)
		okc = okc and c.map_kind() == "continent" and c.w == LfMap.CW and c.h == LfMap.CH and n >= 1800 and n <= 2300
		okc = okc and _land_bfs(c, c._head[1]) == n and is_equal_approx(c.match_s(), 600.0) and c.size == "large"
		okc = okc and c.player_count() >= 9 and c.player_count() <= 13
		var towns := 0
		var hills := 0
		for i in c.terrain.size():
			towns += 1 if c.terrain[i] == Sim.TOWN else 0
			hills += 1 if c.terrain[i] == Sim.HILL else 0
		okc = okc and towns >= 8 and towns <= 14 and hills > n / 20
		var r = Sim.new(seed, "normal", -1, "small", {"map": "river"})
		var m: int = r.land_cells()
		land_r.append(m)
		okr = okr and r.map_kind() == "river" and r.w == LfMap.RW and r.h == LfMap.RH and m >= 750 and m <= 1300
		okr = okr and _land_bfs(r, r._head[1]) == m and is_equal_approx(r.match_s(), 480.0)
		okr = okr and r.player_count() >= 6 and r.player_count() <= 8
	_ok(okc, "Continent: %s land cells (1,800 to 2,300), one piece, towns and hills, 10 minutes, 8 to 12 rivals" % str(land_c))
	_ok(okr, "River valley: %s land cells, one piece, 8 minutes, 5 to 7 rivals" % str(land_r))
	var i1 = Sim.new(1, "normal", -1, "small", {"map": "island"})
	var a1 = Sim.new(1, "normal", -1, "small", {"map": "archipelago"})
	_ok(i1.map_kind() == "island" and is_equal_approx(i1.match_s(), 360.0) and a1.map_kind() == "archipelago" and is_equal_approx(a1.match_s(), 600.0), "island 6 minutes, archipelago 10")
	# A match can be played on each new map without errors.
	var played := true
	for kind in ["continent", "river"]:
		var s = Sim.new(61, "normal", 6, "small", {"map": kind})
		var b = Bot.new("skilled", 61)
		for k in 900:
			b.act(s)
			s.step()
		played = played and s.tick == 900 and s.cells(1) > Sim.START_CELLS
	_ok(played, "a bot plays 90 s on the Continent and on the River valley and grows")


func _river_shape() -> void:
	var ok := true
	var fords_ok := true
	var split_ok := true
	var sea_ok := true
	var detail := []
	for seed in [1, 2, 3, 4, 5, 6]:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var nb := LfMap.neighbour_table(LfMap.RW, LfMap.RH)
		var t := LfMap.make_river(rng, LfMap.RW, LfMap.RH, nb)
		var info: Dictionary = LfMap.last_river
		var path: PackedInt32Array = info.path
		var river: PackedInt32Array = info.river
		var fords: PackedInt32Array = info.fords
		# The channel runs from the top edge to the bottom edge, joined step to step.
		ok = ok and path.size() == LfMap.RH and path[0] / LfMap.RW == 0 and path[path.size() - 1] / LfMap.RW == LfMap.RH - 1
		var rows := {}
		for c in river:
			ok = ok and t[c] == LfMap.SEA
			rows[c / LfMap.RW] = int(rows.get(c / LfMap.RW, 0)) + 1
		for c in fords:
			fords_ok = fords_ok and t[c] != LfMap.SEA
		# 1 to 2 cells wide in every row (river and ford cells together).
		var per := {}
		for c in river:
			per[c / LfMap.RW] = int(per.get(c / LfMap.RW, 0)) + 1
		for c in fords:
			per[c / LfMap.RW] = int(per.get(c / LfMap.RW, 0)) + 1
		for r in per:
			ok = ok and int(per[r]) >= 1 and int(per[r]) <= 2
		# 2 to 4 fords (runs of ford rows).
		var frows := []
		for c in fords:
			var r: int = c / LfMap.RW
			if not frows.has(r):
				frows.append(r)
		frows.sort()
		var groups := 1 if not frows.is_empty() else 0
		for k in range(1, frows.size()):
			if int(frows[k]) - int(frows[k - 1]) > 1:
				groups += 1
		fords_ok = fords_ok and groups >= 2 and groups <= 4
		# One piece with the fords; two or more without them (the river splits the land).
		var comp := LfMap.components(t, nb)
		var one := true
		for c in comp:
			one = one and c <= 1
		var cut := t.duplicate()
		for c in fords:
			cut[c] = LfMap.SEA
		var comp2 := LfMap.components(cut, nb)
		var mx := 0
		for c in comp2:
			mx = maxi(mx, c)
		split_ok = split_ok and one and mx >= 2
		detail.append(groups)
		# The river is sea joined to the open sea at both ends (boats sail those stretches);
		# each ford shuts off the stretch between it and the next one, so there are `groups` sea pieces.
		var sea = Sim.new(seed, "normal", -1, "small", {"map": "river"})
		var tc := LfMap.neighbour_table(LfMap.RW, LfMap.RH)
		var seen := {path[0]: true}
		var qq := [path[0]]
		while not qq.is_empty():
			var i: int = qq.pop_back()
			for k in 6:
				var j := tc[i * 6 + k]
				if j >= 0 and t[j] == LfMap.SEA and not seen.has(j):
					seen[j] = true
					qq.append(j)
		sea_ok = sea_ok and sea._sea_comps == groups and seen.has(path[path.size() - 1])
	_ok(ok, "River: a channel of sea 1 to 2 cells wide from the top edge to the bottom edge")
	_ok(fords_ok, "River: land fords cross it (runs of fords per seed: %s, each 2 to 4)" % str(detail))
	_ok(split_ok, "River: the land is one piece, and splits in two without its fords")
	_ok(sea_ok, "River: the channel opens into the open sea at both ends (boats sail it); fords cut off the stretches between them")


func _map_kinds_determinism() -> void:
	var ok := true
	for kind in ["island", "archipelago", "continent", "river"]:
		var a = Sim.new(77, "normal", -1, "small", {"map": kind})
		var b = Sim.new(77, "normal", -1, "small", {"map": kind})
		var c = Sim.new(78, "normal", -1, "small", {"map": kind})
		var ba = Bot.new("skilled", 77)
		var bb = Bot.new("skilled", 77)
		for k in 400:
			ba.act(a)
			a.step()
			bb.act(b)
			b.step()
		var same: bool = a.terrain == b.terrain and a.owner == b.owner and str(a.result()) == str(b.result()) and a.feed() == b.feed()
		ok = ok and same and a.terrain != c.terrain
		if not same:
			print("  not deterministic: ", kind)
	_ok(ok, "every map kind: same seed, same map and same match after 400 ticks; another seed, another map")


func _min_start_gap(s) -> int:
	var best := 1 << 20
	for p in range(1, s.player_count() + 1):
		var d: PackedInt32Array = LfMap.land_dist(s._starts[p], s.terrain, s.nb)
		for q in range(p + 1, s.player_count() + 1):
			best = mini(best, d[s._starts[q]])
	return best


func _many_rivals() -> void:
	var ok := true
	var gaps := []
	for seed in [1, 2, 3]:
		var s = Sim.new(seed, "normal", 12, "small", {"map": "continent"})
		ok = ok and s.player_count() == 13
		var names := {}
		for p in range(1, s.player_count() + 1):
			ok = ok and s.cells(p) == Sim.START_CELLS and s.alive(p)
			names[s.players[p].name] = true
		ok = ok and names.size() == 13
		var gap := _min_start_gap(s)
		gaps.append(gap)
		ok = ok and gap >= 8
	_ok(ok, "12 rivals on the Continent: all 13 starts have 5 cells, their own names, and sit apart (closest pair %s steps)" % str(gaps))
	var big = Sim.new(4, "normal", 40, "small", {"map": "continent"})
	var small = Sim.new(4, "normal", 12, "small", {"map": "continent"})
	_ok(big.player_count() == 13 and big.owner == small.owner, "more than 12 rivals is 12")
	var r12 = Sim.new(5, "normal", 12, "small", {"map": "river"})
	_ok(r12.player_count() == 13 and _min_start_gap(r12) >= 4, "12 rivals fit the River valley too")
	var isl = Sim.new(6, "normal", 7, "small")
	_ok(isl.player_count() == 8 and _min_start_gap(isl) >= 2, "7 rivals on the island")


func _pick_phase() -> void:
	var s = Sim.new(7, "normal", 4, "small", {"pick": true})
	_ok(s.picking() and is_equal_approx(s.pick_left(), Sim.PICK_S) and Sim.PICK_S == 12.0, "pick phase: it starts picking for %d s" % int(Sim.PICK_S))
	var owner0: PackedByteArray = s.owner.duplicate()
	for k in 30:
		s.step()
	_ok(s.tick == 0 and s.owner == owner0 and is_equal_approx(s.troops(1), Sim.START_TROOPS) and s.attack_count(2) == 0 and s.elapsed() == 0.0,
		"step() does nothing while picking (the clock and the rivals wait)")
	s.advance(5.0)
	_ok(s.picking() and s.tick == 0 and absf(s.pick_left() - 7.0) < 0.001, "advance() counts the pick time down, the match clock stays at 0")
	var home: int = s._starts[1]
	# Cells that are not allowed: sea, a rival's start, close to a rival, a rival's land.
	var sea := -1
	for i in s.terrain.size():
		if s.terrain[i] == Sim.SEA:
			sea = i
			break
	var rival: int = s._starts[2]
	var close := -1
	for i in s.terrain.size():
		if s.terrain[i] == Sim.PLAIN and s.owner[i] == 0 and s._steps(i, rival) < Sim.SPAWN_GAP and s._steps(i, rival) > 0:
			close = i
			break
	_ok(not s.can_spawn(sea) and not s.can_spawn(rival) and (close < 0 or not s.can_spawn(close)) and not s.can_spawn(-1) and not s.can_spawn(1 << 20),
		"can_spawn says no to sea, to a rival's start, to land within %d steps of one, to off the grid" % Sim.SPAWN_GAP)
	var target := -1
	var best := -1
	for i in s.terrain.size():
		if s.can_spawn(i) and s._steps(i, home) > best:
			best = s._steps(i, home)
			target = i
	_ok(target >= 0 and best > 6 and s.can_spawn(home), "there is far land to move to (%d steps off) and your own start is fine" % best)
	s.take_dirty()
	var ev0: Array = s.events()
	_ok(s.move_spawn(target) and s.owner[target] == 1 and s.owner[home] == 0 and s.cells(1) == Sim.START_CELLS, "move_spawn moves your start blob (5 cells) and frees the old one")
	var mine := 0
	for i in s.owner.size():
		mine += 1 if s.owner[i] == 1 else 0
	var st: Dictionary = s.stats(1)
	_ok(mine == Sim.START_CELLS and st.taken == 0 and st.lost == 0 and s.stats(1).peak > 0.0, "the move leaves no stray cells and no 'taken' count")
	var dirty: PackedInt32Array = s.take_dirty()
	var evs: Array = s.events()
	_ok(target in dirty and home in dirty and evs.size() == 1 and evs[0].t == "spawn" and evs[0].p == 1 and evs[0].cell == target, "the move repaints both places and gives a spawn event")
	_ok(not s.move_spawn(sea) and not s.move_spawn(rival) and s.owner[target] == 1, "a refused move changes nothing")
	_ok(not s.can_build(1, "city", target) and not s.can_strike(1, target), "no building while picking")
	s.begin()
	_ok(not s.picking() and s.pick_left() == 0.0 and not s.move_spawn(home), "begin() ends the phase; no more moving")
	s.step()
	_ok(s.tick == 1, "after begin() the clock runs")
	# Auto begin after PICK_S of advance().
	var t = Sim.new(8, "normal", 4, "small", {"pick": true})
	t.advance(11.9)
	var still: bool = t.picking()
	t.advance(0.2)
	_ok(still and not t.picking(), "the phase ends by itself after %d s of advance()" % int(Sim.PICK_S))
	t.advance(1.0)
	_ok(t.tick > 0, "and the match then runs")
	var u = Sim.new(9, "normal", 3)
	_ok(not u.picking() and not u.move_spawn(u._starts[1]) and u.pick_left() == 0.0, "no pick phase unless asked for (tests and bots start at once)")
	# History restarts at begin() with the new start.
	var v = Sim.new(10, "normal", 3, "small", {"pick": true})
	var tg := -1
	for i in v.terrain.size():
		if v.can_spawn(i) and v._steps(i, v._starts[1]) > 8:
			tg = i
			break
	v.move_spawn(tg)
	v.begin()
	var hs: Array = v.history()
	_ok(tg >= 0 and (hs[1] as PackedFloat32Array).size() == 1 and v.replay().frames.size() == 1, "history and replay start fresh when the clock starts")


func _team_gap(s, same: bool) -> float:
	var tot := 0.0
	var n := 0
	for p in range(1, s.player_count() + 1):
		var d: PackedInt32Array = LfMap.land_dist(s._starts[p], s.terrain, s.nb)
		for q in range(p + 1, s.player_count() + 1):
			if (s.team_of(p) == s.team_of(q)) == same and d[s._starts[q]] >= 0:
				tot += d[s._starts[q]]
				n += 1
	return tot / maxf(1.0, n)


func _teams_game() -> void:
	var s = Sim.new(3, "normal", 5, "small", {"map": "continent", "teams": 2, "allies": 1})
	_ok(s.teams() == 2 and s.team_of(1) == 1 and s.team_of(2) == 1 and s.team_of(3) == 2 and s.team_of(4) == 2 and s.team_of(6) == 2, "2 teams: you and 1 ally against the rest")
	_ok(s.allied(1, 2) and s.allied(2, 1) and s.allied(3, 4) and not s.allied(1, 3) and not s.allied(2, 4) and s.allied(1, 1) and not s.allied(1, 0), "allied(): same team only")
	var ok := true
	var near := 0.0
	var far := 0.0
	for seed in [1, 2, 3, 4, 5, 6]:
		var g = Sim.new(seed, "normal", 7, "small", {"map": "continent", "teams": 3, "allies": 2})
		ok = ok and g.teams() == 3 and g.team_of(1) == 1 and g.team_of(3) == 1 and g.team_of(4) == 2 and g.team_of(5) == 3 and g.player_count() == 8
		ok = ok and _min_start_gap(g) >= 4
		near += _team_gap(g, true)
		far += _team_gap(g, false)
	_ok(ok, "3 teams of 3, 2 and 3 players (you + 2 allies), every start 4 or more steps apart")
	_ok(near < far * 0.7, "team members start near each other (%.1f steps on average, against %.1f to the rest)" % [near / 6.0, far / 6.0])
	var f = Sim.new(3, "normal", 5)
	_ok(f.teams() == 0 and f.team_of(1) == 0 and f.team_of(2) == 0 and not f.allied(1, 2), "free for all: no teams, nobody allied")
	var small = Sim.new(4, "normal", 1, "small", {"teams": 3, "allies": 2})
	_ok(small.player_count() >= 5 and small.team_of(1) == 1, "too few rivals for the teams: rivals are added (%d players)" % small.player_count())
	# Teammates never attack each other.
	var t = Sim.new(14, "normal", 5, "small", {"teams": 2, "allies": 1})
	for p in range(2, t.player_count() + 1):
		t._next_think[p] = 1 << 30
	_border_pair(t)
	t._tr[1] = 100.0
	t._tr[2] = 100.0
	t._tr[3] = 100.0
	var blocked: bool = not t.attack(1, 2, 0.5) and t.attack_count(1) == 0
	# A rival of the other team that touches you can be attacked.
	var foe := -1
	for i in t.owner.size():
		if t.owner[i] == 1:
			for j in t.neighbours(i):
				if t.terrain[j] != Sim.SEA and t.owner[j] == 0:
					t._set_owner(j, 3)
					foe = j
					break
		if foe >= 0:
			break
	_ok(blocked and foe >= 0 and t.attack(1, 3, 0.5), "you cannot attack your ally; you can attack the other team")
	# Boats do not land on allies either.
	_ok(not t.can_boat(1, _own_spot(t, 2)), "no boat at an ally's shore")


## Hands `p` land until it holds `share` of all land (cells taken from neutral land, then from others).
func _hold(s, p: int, share: float, not_from := []) -> void:
	var want := int(ceil(share * s.land_cells()))
	for i in s.owner.size():
		if s.cells(p) >= want:
			return
		if s.terrain[i] != Sim.SEA and s.owner[i] != p and not (s.owner[i] in not_from):
			s._set_owner(i, p)


func _side_wins() -> void:
	# A team wins together at 70% of the land, though none of its players holds 70%.
	var s = Sim.new(21, "normal", 3, "small", {"teams": 2, "allies": 1})
	for p in range(2, s.player_count() + 1):
		s._next_think[p] = 1 << 30
	_hold(s, 1, 0.4)
	_hold(s, 2, 0.7, [1])
	var each: float = max(s.share(1), s.share(2))
	s.step()
	var r: Dictionary = s.result()
	_ok(s.over() and r.reason == "share" and each < Sim.WIN_SHARE and r.team == 1 and r.team_won and r.shared and r.place == 1 and s.place_of(2) == 1 and s.place_of(3) > 1,
		"a team wins together at 70%% of the land (you %.0f%%, ally %.0f%%): place 1, team_won, shared" % [s.share(1) * 100.0, s.share(2) * 100.0])
	# The other team winning is a loss for you.
	var t = Sim.new(21, "normal", 3, "small", {"teams": 2, "allies": 1})
	for p in range(2, t.player_count() + 1):
		t._next_think[p] = 1 << 30
	_hold(t, 3, 0.4, [1, 2])
	_hold(t, 4, 0.7, [1, 2, 3])
	t.step()
	var r2: Dictionary = t.result()
	_ok(t.over() and r2.reason == "share" and not r2.team_won and not r2.shared and r2.place > 1 and t.place_of(3) == 1 and t.place_of(4) == 1,
		"the other team reaching 70%% together wins for its side (you place %d)" % r2.place)
	# Only one side left: it wins at once, whatever its share.
	var u = Sim.new(22, "normal", 3, "small", {"teams": 2, "allies": 1})
	for p in range(2, u.player_count() + 1):
		u._next_think[p] = 1 << 30
	for i in u.owner.size():
		if u.owner[i] >= 3:
			u._set_owner(i, 2)
	u.step()
	_ok(u.over() and u.result().team_won and u.share(1) + u.share(2) < Sim.WIN_SHARE and u.place_of(1) == 1, "the only side left wins at once (%.0f%% of the land)" % ((u.share(1) + u.share(2)) * 100.0))
	# At the timer: the largest side, not the largest player.
	var v = Sim.new(23, "normal", 3, "small", {"teams": 2, "allies": 1})
	for p in range(2, v.player_count() + 1):
		v._next_think[p] = 1 << 30
	_hold(v, 3, 0.3, [1, 2])
	_hold(v, 1, 0.2, [3])
	_hold(v, 2, 0.22, [1, 3])
	v.tick = v.match_ticks() - 1
	v.step()
	var r3: Dictionary = v.result()
	_ok(v.over() and r3.reason == "time" and v.share(3) > v.share(1) and v.share(3) > v.share(2) and r3.team_won and v.place_of(1) == 1 and v.place_of(2) == 1,
		"at the timer the biggest side wins (%.0f%% together) over the biggest player (%.0f%%)" % [(v.share(1) + v.share(2)) * 100.0, v.share(3) * 100.0])
	# Free for all keeps its old fields.
	var f = _quiet(24)
	var rf: Dictionary = f.result()
	_ok(rf.team == 0 and not rf.team_won and not rf.shared and rf.has("players"), "free for all: team 0, not shared")


func _alliances() -> void:
	var s = _quiet(40, "normal", 3)
	_border_pair(s)
	_ok(not s.ally_ask(1, 2), "no alliance without a truce first")
	s._start_truce(1, 2)
	s.events()
	var made := false
	for k in 60:
		s._ally_cd[1] = 0
		if s.ally_ask(1, 2):
			made = true
			break
	_ok(made and s.allied(1, 2) and s.ally_with(1) == 2 and s.ally_with(2) == 1, "a truce partner can accept an alliance (after %d asks)" % 1)
	var ev: Array = s.events()
	var got := false
	for e in ev:
		got = got or (e.t == "ally_made" and e.p == 1 and e.q == 2)
	_ok(got and s.truce_with(1) == 0, "ally_made event; the truce is folded into the alliance")
	_ok(not s.attack(1, 2, 0.5) and not s.attack(2, 1, 0.5) and not s.truce_ask(1, 2), "allies never attack each other, with no truce running")
	# One alliance at a time.
	s._start_truce(1, 3)
	_ok(not s.ally_ask(1, 3), "one alliance at a time")
	# Refusals come as events and a wait.
	var r = _quiet(41, "normal", 3)
	_border_pair(r)
	r._start_truce(1, 2)
	r._distrust_end[1] = 1 << 28
	r.events()
	var no: bool = not r.ally_ask(1, 2)
	var evn: Array = r.events()
	_ok(no and evn.size() == 1 and evn[0].t == "ally_no" and evn[0].p == 2 and not r.ally_ask(1, 2), "a distrusted player is refused (ally_no) and must wait")
	# Allies share the win outside team games.
	var w = _quiet(42, "normal", 3)
	_border_pair(w)
	w._start_truce(1, 2)
	w._start_ally(1, 2)
	_hold(w, 1, 0.35, [2])
	_hold(w, 2, 0.4, [1])
	w.step()
	var rw: Dictionary = w.result()
	_ok(w.over() and rw.reason == "share" and rw.shared and w.place_of(1) == 1 and w.place_of(2) == 1 and not rw.team_won and rw.team == 0,
		"two allies together at 70%% of the land win together (%.0f%% and %.0f%%)" % [w.share(1) * 100.0, w.share(2) * 100.0])
	# Breaking an alliance: traitor mark, cheaper to hit, distrusted, named in the feed.
	var b = _quiet(43, "normal", 3)
	_border_pair(b)
	b._start_truce(1, 2)
	b._start_ally(1, 2)
	var c1 := _own_spot(b, 1)
	var cost0: float = b.cell_cost(1, c1)
	b.events()
	_ok(b.traitor_left(1) == 0.0 and not b.distrusted(1), "no mark before")
	_ok(b.break_ally(1) and not b.allied(1, 2) and b.ally_with(1) == 0 and b.ally_with(2) == 0 and not b.break_ally(1), "break_ally ends it (once)")
	var evb: Array = b.events()
	_ok(evb.size() == 1 and evb[0].t == "traitor" and evb[0].p == 1 and evb[0].q == 2, "traitor event {p, q}")
	_ok(absf(b.traitor_left(1) - Sim.TRAITOR_S) < 0.2 and Sim.TRAITOR_S == 60.0 and b.distrusted(1), "the traitor is marked %d s and distrusted" % int(Sim.TRAITOR_S))
	_ok(cost0 > 0.0 and is_equal_approx(b.cell_cost(1, c1), cost0 * Sim.OATH_COST), "its land is cheaper to take (x%.1f)" % Sim.OATH_COST)
	_ok(not b.truce_ask(2, 1) and b.attack(2, 1, 0.5) == b.borders(2, 1), "nobody makes a truce with it; it can be attacked again")
	for k in int((Sim.TRAITOR_S + 1.0) / Sim.TICK_S):
		b.step()
	var cost1: float = b.cell_cost(1, c1)
	_ok(b.traitor_left(1) == 0.0 and cost1 > 0.0 and cost1 > cost0 * 0.9 and not is_equal_approx(cost1, cost0 * Sim.OATH_COST), "the mark wears off after %d s (the cell costs %.1f again)" % [int(Sim.TRAITOR_S), cost1])
	# A knocked out ally ends the alliance; asking you is not a thing; no alliances in team games.
	var k2 = _quiet(44, "normal", 3)
	_border_pair(k2)
	k2._start_truce(1, 2)
	k2._start_ally(1, 2)
	k2._knock_out(2, 3)
	_ok(k2.ally_with(1) == 0 and not k2.allied(1, 2), "a knocked out ally leaves the alliance")
	var tm = Sim.new(45, "normal", 3, "small", {"teams": 2, "allies": 1})
	tm._start_truce(3, 4)
	_ok(not tm.ally_ask(3, 4) and not _quiet(46).ally_ask(2, 1), "no alliance asks inside team games or to the human")


func _kind_spot(s, p: int, coastal: bool) -> int:
	for i in s.owner.size():
		if s.owner[i] == p and (s.terrain[i] == Sim.PLAIN or s.terrain[i] == Sim.HILL) and s.building(i) == 0 and (s._coastal[i] == 1) == coastal:
			return i
	return -1


func _buildings_new() -> void:
	var s = _quiet(50, "normal", 4, "large")
	s._gold[1] = 100000.0
	s._gold[2] = 100000.0
	var inland := _kind_spot(s, 1, false)
	var coast := _give_coast(s)
	_ok(inland >= 0 and coast >= 0, "(a coastal cell and an inland one to build on)")
	# City: +CAP_CITY room and +5% growth, 'camp' answers to the same.
	var cap0: float = s.cap(1)
	s._tr[1] = 20.0
	var g0: float = s.growth(1)
	_ok(s.build(1, "camp", inland) and s.building(inland) == 1, "a city (built by its old name 'camp') is building 1")
	_ok(is_equal_approx(s.cap(1), cap0 + Sim.CAP_CITY) and Sim.CAP_CITY == 45.0, "a city adds %d troop room" % int(Sim.CAP_CITY))
	var expect: float = Sim.grow_rate(s.cells(1), 20.0, s.cap(1), float(s.diff.floor)) * (1.0 + Sim.CITY_GROW)
	_ok(is_equal_approx(s.growth(1), expect), "a city adds 5%% growth (%.3f a second, was %.3f)" % [s.growth(1), g0])
	var rv: float = s.growth(2)
	var c2 := _own_spot(s, 2)
	s.build(2, "city", c2)
	_ok(is_equal_approx(s.growth(2), Sim.grow_rate(s.cells(2), s._tr[2], s.cap(2)) * float(s.diff.grow) * (1.0 + Sim.CITY_GROW)) and s.growth(2) != rv, "rivals get the city growth too")
	_ok(s.buildings_of(1).city == 1 and s.buildings_of(1).camp == 1 and s.buildings_of(1).port == 0 and s.buildings_of(1).keys().size() == 6, "buildings_of: city (and camp), fort, port, factory, bombard")
	# Port: coastal only.
	var in2 := _kind_spot(s, 1, false)
	_ok(not s.can_build(1, "port", in2) and s.can_build(1, "port", coast), "a port needs a coastal cell")
	var lim0: int = s.boat_limit(1)
	var pc: float = s.build_cost(1, "port")
	_ok(s.build(1, "port", coast) and s.building(coast) == 3 and s.boat_limit(1) == lim0 + 1 and s.boat_limit(1) == Sim.BOATS + 1, "a port: building 3, one more boat out at once")
	_ok(is_equal_approx(s.build_cost(1, "port"), pc * (1.0 + Sim.BUILD_RISE)), "each port costs more than the last (%.0f, then %.0f)" % [pc, s.build_cost(1, "port")])
	for k in 3:
		s._set_owner(_give_coast_more(s), 1)
		var cc := _kind_spot(s, 1, true)
		if cc >= 0:
			s.build(1, "port", cc)
	_ok(s.buildings_of(1).port >= 3 and s.boat_limit(1) == Sim.BOATS + Sim.PORT_BOATS, "the extra boats stop at +%d" % Sim.PORT_BOATS)
	# Port boats are faster (1.5x) for that player only.
	var a = _quiet(51, "normal", 4, "large")
	var b = _quiet(51, "normal", 4, "large")
	for t in [a, b]:
		_give_coast(t)
		t._tr[1] = 200.0
		t._gold[1] = 100000.0
	var pc2 := _kind_spot(b, 1, true)
	b.build(1, "port", pc2)
	var shore := _islet_cell(a)
	a.boat(1, shore, 0.5)
	b.boat(1, shore, 0.5)
	for k in 8:
		a.step()
		b.step()
	var pa: float = a._boats[0].pos
	var pb: float = b._boats[0].pos
	_ok(pa > 0.0 and absf(pb / pa - Sim.PORT_FAST) < 0.001 and Sim.PORT_FAST == 1.5, "boats with a port are 1.5x faster (%.1f against %.1f cells)" % [pb, pa])
	_ok(a.boat_limit(1) == Sim.BOATS and b.boat_limit(1) == Sim.BOATS + 1, "boat limit: %d, with a port %d" % [a.boat_limit(1), b.boat_limit(1)])
	# Factory: gold.
	var gr0: float = s.gold_rate(1)
	var fc := _kind_spot(s, 1, false)
	_ok(s.build(1, "factory", fc) and s.building(fc) == 4 and is_equal_approx(s.gold_rate(1), gr0 + Sim.FACTORY_GOLD), "a factory: building 4, +%.1f gold a second" % Sim.FACTORY_GOLD)
	var fc2 := _kind_spot(s, 1, false)
	var f1: float = s.build_cost(1, "factory")
	s.build(1, "factory", fc2)
	_ok(is_equal_approx(s.gold_rate(1), gr0 + 2.0 * Sim.FACTORY_GOLD) and s.build_cost(1, "factory") > f1, "two factories give twice the gold, the next one costs more")
	# Bombard and fort ids; one building a cell; no building on sea, towns or others' land.
	var bc := _kind_spot(s, 1, false)
	_ok(s.build(1, "bombard", bc) and s.building(bc) == 5 and s.buildings_of(1).bombard == 1, "a bombard: building 5")
	var fcell := _kind_spot(s, 1, false)
	_ok(s.build(1, "fort", fcell) and s.building(fcell) == 2, "a fort: building 2")
	_ok(not s.can_build(1, "port", coast) and not s.can_build(1, "factory", bc) and not s.can_build(1, "bombard", _own_spot(s, 2)) and not s.can_build(1, "castle", _own_spot(s, 1)),
		"one building a cell, none on others' land, none of an unknown kind")
	# Every kind changes hands with its cell.
	var ok := true
	for cell in [inland, coast, fc, bc, fcell]:
		var kind: int = s.building(cell)
		var o1: int = s.buildings_of(1)[["", "city", "fort", "port", "factory", "bombard"][kind]]
		var o2: int = s.buildings_of(2)[["", "city", "fort", "port", "factory", "bombard"][kind]]
		s._set_owner(cell, 2)
		var n1: int = s.buildings_of(1)[["", "city", "fort", "port", "factory", "bombard"][kind]]
		var n2: int = s.buildings_of(2)[["", "city", "fort", "port", "factory", "bombard"][kind]]
		ok = ok and n1 == o1 - 1 and n2 == o2 + 1 and s.building(cell) == kind
	_ok(ok, "a taken building (city, fort, port, factory, bombard) is the taker's")
	# opts builds limits the human, not the rivals.
	var lb = Sim.new(52, "normal", 3, "small", {"builds": ["fort", "camp"]})
	lb._gold[1] = 10000.0
	lb._gold[2] = 10000.0
	var h := _own_spot(lb, 1)
	var rv2 := _own_spot(lb, 2)
	_ok(lb.can_build(1, "fort", h) and lb.can_build(1, "city", h) and lb.can_build(1, "camp", h) and not lb.can_build(1, "factory", h) and not lb.can_build(1, "bombard", h) and not lb.can_build(1, "port", h),
		"opts builds: you may build only those kinds (camp counts as city)")
	_ok(lb.can_build(2, "factory", rv2) and lb.can_build(2, "bombard", rv2), "...the rivals may build anything")
	var lall = Sim.new(52, "normal", 3)
	lall._gold[1] = 10000.0
	_ok(lall.can_build(1, "factory", _own_spot(lall, 1)) and lall.can_build(1, "bombard", _own_spot(lall, 1)), "by default you may build all five")


## A neutral coastal cell next to p=1's land (or any neutral coast) for more ports.
func _give_coast_more(s) -> int:
	for x in s.coast_cells():
		if s.owner[x] == 0 and not s.on_islet(x) and s.terrain[x] != Sim.TOWN and s.building(x) == 0:
			return x
	return 0


func _near_cells(s, c: int, d: int, p: int) -> Array:
	var out := []
	for i in s.owner.size():
		if s.terrain[i] != Sim.SEA and s.owner[i] == p and s._steps(i, c) <= d:
			out.append(i)
	return out


## A match where player 1 sits next to player 2's start blob with a bombard.
func _strike_setup(seed: int):
	var s = _quiet(seed, "normal", 3)
	var target: int = s._starts[2]
	# 4 steps away, a cell of yours with a bombard.
	var site := -1
	for i in s.owner.size():
		if s.owner[i] == 0 and (s.terrain[i] == Sim.PLAIN or s.terrain[i] == Sim.HILL) and s._steps(i, target) == 4:
			site = i
			break
	s._set_owner(site, 1)
	s._gold[1] = 100000.0
	s.build(1, "bombard", site)
	return [s, target, site]


func _strike() -> void:
	var setup: Array = _strike_setup(60)
	var s = setup[0]
	var target: int = setup[1]
	var site: int = setup[2]
	_give(s, 2, 15)
	_ok(s.can_strike(1, target) and Sim.STRIKE_R == 10 and Sim.STRIKE_GOLD > 0.0, "a bombard reaches an enemy cell %d steps away" % s._steps(site, target))
	_ok(not s.can_strike(2, s._starts[1]) and not s.can_strike(1, site), "no bombard, no strike; not at your own cell")
	var far := -1
	for i in s.owner.size():
		if s.terrain[i] != Sim.SEA and s._steps(i, site) == Sim.STRIKE_R + 1 and s.owner[i] != 1:
			far = i
			break
	var sea := -1
	for i in s.owner.size():
		if s.terrain[i] == Sim.SEA and s._steps(i, site) <= 3:
			sea = i
			break
	_ok(far >= 0 and not s.can_strike(1, far) and (sea < 0 or not s.can_strike(1, sea)), "out of range (%d steps) and sea cells are refused" % (Sim.STRIKE_R + 1))
	s._gold[1] = Sim.STRIKE_GOLD - 1.0
	_ok(not s.can_strike(1, target), "not without the gold")
	s._gold[1] = 1000.0
	var near: Array = _near_cells(s, target, 1, 2)
	var c2: int = s.cells(2)
	var tr2: float = s.troops(2)
	s.events()
	_ok(s.strike(1, target) and is_equal_approx(s.gold(1), 1000.0 - Sim.STRIKE_GOLD), "strike() pays the gold")
	_ok(s.strike_reload(1) > 20.0 and s.strike_reload(1) <= Sim.STRIKE_RELOAD_S and not s.strike(1, target) and not s.can_strike(1, target), "then it reloads (%.0f s)" % s.strike_reload(1))
	var sh: Array = s.shells()
	_ok(sh.size() == 1 and sh[0].from == site and sh[0].to == target and sh[0].p == 1 and is_equal_approx(float(sh[0].t), 0.0), "shells(): one in the air, t 0")
	_ok(s.cells(2) == c2, "nothing lands at once")
	for k in 20:
		s.step()
	var t_mid: float = s.shells()[0].t
	_ok(t_mid > 0.4 and t_mid < 0.6, "it flies (t = %.2f after 2 s)" % t_mid)
	for k in 30:
		s.step()
	var evs: Array = s.events()
	var struck := {}
	for e in evs:
		if e.t == "struck":
			struck = e
	var left: int = s.cells(2)
	_ok(s.shells().is_empty() and not struck.is_empty() and struck.p == 1 and struck.cell == target and struck.hit == 2, "after about %d s it lands: a 'struck' event {p, cell, hit}" % int(Sim.STRIKE_FLY_S))
	_ok(left < c2 and c2 - left <= 7 and c2 - left == int(struck.n), "enemy cells in the area turned neutral (%d of %d, the target and its 6 neighbours at most)" % [c2 - left, near.size()])
	var gone := true
	for c in near:
		gone = gone and s.owner[c] == 0
	_ok(gone, "every enemy cell of that area is neutral")
	# Straight after landing the loss is exact.
	var ex = _strike_setup(60)[0]
	_give(ex, 2, 15)
	var exd: float = ex.density(2)
	var ext: float = ex.troops(2)
	var exc: int = ex.cells(2)
	ex.strike(1, ex._starts[2])
	var shell: Object = ex._shells[0]
	ex._shells.clear()
	ex._land_shell(shell)
	_ok(is_equal_approx(ex.troops(2), ext - exd * Sim.STRIKE_LOSS * (exc - ex.cells(2))), "the loss is exact: density x %.1f per cell" % Sim.STRIKE_LOSS)
	# Reload ends; a second strike works.
	for k in int(Sim.STRIKE_RELOAD_S / Sim.TICK_S):
		s.step()
	_ok(s.strike_reload(1) == 0.0, "the reload is done after %d s" % int(Sim.STRIKE_RELOAD_S))
	# Allies and truce partners cannot be targets.
	var a = _strike_setup(61)
	var asim = a[0]
	asim._start_truce(1, 2)
	_ok(not asim.can_strike(1, a[1]) and not asim.strike(1, a[1]), "no strike at a truce partner")
	asim._truce[1] = 0
	asim._truce[2] = 0
	asim._ally[1] = 2
	asim._ally[2] = 1
	_ok(not asim.can_strike(1, a[1]), "no strike at an ally")
	var tmx = Sim.new(61, "normal", 3, "small", {"teams": 2, "allies": 1})
	tmx._gold[1] = 100000.0
	var mate: int = tmx._starts[2]
	var site2 := -1
	for i in tmx.owner.size():
		if tmx.owner[i] == 0 and tmx.terrain[i] == Sim.PLAIN and tmx._steps(i, mate) <= 5:
			site2 = i
			break
	tmx._set_owner(site2, 1)
	tmx.build(1, "bombard", site2)
	_ok(not tmx.can_strike(1, mate), "no strike at a teammate")
	# Buildings on the cells are lost; a fort halves the effect.
	var b = _strike_setup(62)
	var bs = b[0]
	bs._gold[2] = 100000.0
	var tcell: int = b[1]
	bs.build(2, "city", tcell)
	var cities: int = bs.buildings_of(2).city
	bs.strike(1, tcell)
	for k in 45:
		bs.step()
	_ok(bs.owner[tcell] == 0 and bs.building(tcell) == 0 and bs.buildings_of(2).city == cities - 1, "a building on a struck cell is lost, and the count follows")
	var loss_a := 0.0
	var flips_a := 0
	var loss_b := 0.0
	var flips_b := 0
	for seed in [70, 71, 72, 73, 74, 75, 76, 77]:
		for fort in [false, true]:
			var z = _strike_setup(seed)
			var zs = z[0]
			if fort:
				zs._gold[2] = 100000.0
				zs.build(2, "fort", z[1])
			var before_t: float = zs.troops(2)
			var before_c: int = zs.cells(2)
			zs.strike(1, z[1])
			for k in 45:
				zs.step()
			var dc: int = before_c - zs.cells(2)
			# Growth and gold add troops a little; compare the loss per cell hit.
			var lost: float = before_t - zs.troops(2)
			if fort:
				loss_b += lost
				flips_b += dc
			else:
				loss_a += lost
				flips_a += dc
	_ok(flips_b < flips_a and flips_b > 0, "a fort's cover halves the effect: %d cells fell in 8 strikes against %d without a fort" % [flips_b, flips_a])
	_ok(loss_b / maxf(1.0, flips_b) < loss_a / maxf(1.0, flips_a), "...and costs less troops per cell (%.1f against %.1f)" % [loss_b / maxf(1.0, flips_b), loss_a / maxf(1.0, flips_a)])


## Two ports far apart on the main island of an Archipelago.
func _port_pair(seed: int):
	var s = _quiet(seed, "normal", 3, "large")
	var cs: Array = []
	for x in s.coast_cells():
		if s.owner[x] == 0 and not s.on_islet(x) and s.terrain[x] != Sim.TOWN:
			cs.append(x)
	var a := -1
	var b := -1
	var best := -1
	for k in range(0, cs.size(), 3):
		for m in range(k + 1, cs.size(), 5):
			var d: int = s._steps(cs[k], cs[m])
			if d > best and not s._trade_path(cs[k], cs[m]).is_empty():
				best = d
				a = cs[k]
				b = cs[m]
	s._set_owner(a, 1)
	s._set_owner(b, 2)
	s._gold[1] = 100000.0
	s._gold[2] = 100000.0
	s.build(1, "port", a)
	s.build(2, "port", b)
	return [s, a, b]


func _trade_and_sink() -> void:
	var pp: Array = _port_pair(80)
	var s = pp[0]
	var a: int = pp[1]
	var b: int = pp[2]
	_ok(s.buildings_of(1).port == 1 and s.buildings_of(2).port == 1 and s._steps(a, b) > 14, "two ports %d steps apart" % s._steps(a, b))
	_ok(s.boats().is_empty(), "no trade boat yet")
	var sent := false
	for k in 60:
		s._run_trade()
		if not s.boats().is_empty():
			sent = true
			break
	var bt: Array = s.boats()
	_ok(sent and bt[0].trade == true and (bt[0].from == 1 or bt[0].from == 2) and float(bt[0].troops) == 0.0 and bt[0].cell == (b if bt[0].from == 1 else a),
		"a port sends a trade boat to the other player's port (boats() says trade: true)")
	var snd: int = bt[0].from
	var rcv: int = 3 - snd
	_ok(s.boat_count(snd) == 0 and s.boat_count(rcv) == 0, "trade boats do not count toward the attack boat limit")
	var plen: int = s._boats[0].path.size()
	var g1: float = s.gold(1)
	var g2: float = s.gold(2)
	s.events()
	var guard := 0
	while not s._boats.is_empty() and guard < 1000:
		s._run_boats()
		guard += 1
	var want: float = Sim.trade_gold(plen)
	_ok(is_equal_approx(s.gold(1) - g1, want) and is_equal_approx(s.gold(2) - g2, want) and want > Sim.TRADE_BASE, "arrival pays both ports the same gold, by the route's length (%.1f for %d cells)" % [want, plen])
	var te: Array = s.events()
	_ok(te.size() == 1 and te[0].t == "trade" and te[0].p == snd and te[0].q == rcv and is_equal_approx(float(te[0].gold), want), "a 'trade' event {p, q, gold}")
	# Trade needs another player's port and a sea route; stops at the boat limit.
	var lone = _quiet(81, "normal", 3, "large")
	lone._set_owner(_give_coast_more(lone), 1)
	lone._gold[1] = 100000.0
	lone.build(1, "port", _kind_spot(lone, 1, true))
	for k in 40:
		lone._run_trade()
	_ok(lone.boats().is_empty(), "a lone port has nobody to trade with")
	# Sinking: only with a port near the boat.
	var q: Array = _port_pair(80)
	var sq = q[0]
	var a2: int = q[1]
	var b2: int = q[2]
	sq._tr[1] = 100.0
	# Player 1 sails an attack boat towards player 2's coast.
	var launched: bool = sq.can_boat(1, b2) and sq.boat(1, b2, 0.5)
	_ok(launched and sq.boats().size() == 1 and sq.boats()[0].trade == false and sq.boat_count(1) == 1, "an attack boat is launched at player 2's shore")
	var seen_in := false
	var seen_out := false
	var agree := true
	var guard2 := 0
	while not sq._boats.is_empty() and guard2 < 400:
		var at: int = sq._boat_cell(sq._boats[0])
		var near_port: bool = sq._steps(b2, at) <= Sim.SINK_R
		var can: bool = sq.can_sink(2, 0)
		agree = agree and can == near_port
		seen_in = seen_in or can
		seen_out = seen_out or not can
		if can:
			break
		sq._run_boats()
		guard2 += 1
	_ok(agree and seen_in and seen_out, "can_sink: only while a port of the sinker's is within %d steps of the boat" % Sim.SINK_R)
	_ok(not sq.can_sink(1, 0) and not sq.can_sink(2, 5) and not sq.can_sink(2, -1), "not your own boat; not a boat that is not there")
	var gold2: float = sq.gold(2)
	var pool: float = sq._boats[0].pool
	sq.events()
	_ok(sq.sink(2, 0) and sq.boats().is_empty() and is_equal_approx(sq.gold(2), gold2 + Sim.SINK_GOLD + pool * 0.5), "sink() removes the boat; the sinker gets %d gold and half the troops' worth" % int(Sim.SINK_GOLD))
	var se: Array = sq.events()
	_ok(se.size() == 1 and se[0].t == "sunk" and se[0].p == 2 and se[0].q == 1, "a 'sunk' event {p (sinker), q (boat owner)}")
	var feed_gd = load("res://scripts/pc/landfall/lf_feed.gd")
	var named := func(p: int) -> String: return "You" if p == 1 else "Sam"
	_ok(se.size() == 1 and feed_gd.words(se[0], named) == "Sam sank your boat", "a sunk troop boat is not called a trade boat (%s)" % (feed_gd.words(se[0], named) if se.size() == 1 else "none"))
	_ok(feed_gd.words({"t": "lead", "p": 1}, named) == "You take the lead" and feed_gd.words({"t": "lead", "p": 2}, named) == "Sam takes the lead", "the lead line reads right for you and a rival")
	# No sinking allies' or truce partners' boats; no ports, no sinking.
	var z: Array = _port_pair(80)
	var zs = z[0]
	zs._tr[1] = 100.0
	zs.boat(1, b2, 0.5)
	while not zs._boats.is_empty() and not zs.can_sink(2, 0):
		zs._run_boats()
	var ready: bool = not zs._boats.is_empty() and zs.can_sink(2, 0)
	zs._ally[1] = 2
	zs._ally[2] = 1
	var by_ally: bool = zs.can_sink(2, 0)
	zs._ally[1] = 0
	zs._ally[2] = 0
	var no_port := true
	if ready:
		zs._set_owner(b2, 0)
		no_port = not zs.can_sink(2, 0)
	_ok(ready and not by_ally and no_port, "an ally's boat is safe; without a port (or if it is lost) there is no sinking")
	# A trade boat can be sunk too, and it pays nothing.
	var y: Array = _port_pair(82)
	var ys = y[0]
	var sunk_trade := false
	for k in 80:
		ys._run_trade()
		if not ys.boats().is_empty():
			break
	var tb_from: int = ys.boats()[0].from if not ys.boats().is_empty() else 0
	var rcv2 := 3 - tb_from
	var ok2 := tb_from > 0
	while ok2 and not ys._boats.is_empty() and not ys.can_sink(rcv2, 0):
		ys._run_boats()
	if ok2 and not ys._boats.is_empty():
		var gb1: float = ys.gold(1)
		var gb2: float = ys.gold(2)
		sunk_trade = ys.sink(rcv2, 0)
		for k in 5:
			ys._run_boats()
		_ok(sunk_trade and is_equal_approx(ys.gold(tb_from), gb1 if tb_from == 1 else gb2) and ys.boats().is_empty(), "a trade boat can be sunk; the route pays nobody then")
	else:
		_ok(false, "a trade boat can be sunk")


func _feed_and_replay() -> void:
	var s = _quiet(90, "normal", 3)
	s.events()
	for k in 45:
		s._emit({"t": "lead", "p": 1 + k % 3})
		s.step()
	var f: Array = s.feed()
	_ok(f.size() == Sim.FEED_N and Sim.FEED_N == 30 and f[f.size() - 1].t == "lead", "feed() keeps the last 30 lines")
	var asc := true
	var keys := true
	for k in f.size():
		keys = keys and f[k].has("t") and f[k].has("at") and f[k].has("p")
		if k > 0:
			asc = asc and float(f[k].at) >= float(f[k - 1].at)
	_ok(asc and keys and float(f[0].at) > 0.0 and float(f[f.size() - 1].at) <= s.elapsed(), "each line has its type, players and time in seconds, oldest first")
	_ok(s.events().size() == 45 and s.events().is_empty(), "events() still drains everything new, once")
	var g = _quiet(91, "normal", 3)
	g._emit({"t": "landed", "p": 1, "cell": 3})
	g._emit({"t": "town", "p": 1, "from": 0, "cell": 3})
	var ft: Array = g.feed()
	_ok(ft.size() == 1 and ft[0].t == "town", "routine events (a landing) stay out of the feed")
	# Replay: one frame at the start, one every HIST_S, and the last at the end.
	var r = _play(92, "normal", "skilled", 520)
	var rp: Dictionary = r.replay()
	var frames: Array = rp.frames
	var land: PackedInt32Array = rp.land
	var shape: bool = frames.size() == 11 and land.size() == r.land_cells()
	for fr in frames:
		shape = shape and (fr as PackedByteArray).size() == land.size()
	var land_ok := true
	for k in land.size():
		land_ok = land_ok and r.terrain[land[k]] != Sim.SEA
	_ok(shape and land_ok and r.tick == 520, "replay: the land cells and a frame of owners every %d s from the start (%d frames at 52 s)" % [int(Sim.HIST_S), frames.size()])
	var first_ok := true
	var s0 = Sim.new(92, "normal")
	for k in land.size():
		first_ok = first_ok and (frames[0] as PackedByteArray)[k] == s0.owner[land[k]]
	_ok(first_ok, "the first frame is the start")
	# A whole match: the final frame is the final board.
	var m = _play_out(93, "easy", "skilled")
	var mr: Dictionary = m.replay()
	var mf: Array = mr.frames
	var fin := true
	for k in (mr.land as PackedInt32Array).size():
		fin = fin and (mf[mf.size() - 1] as PackedByteArray)[k] == m.owner[(mr.land as PackedInt32Array)[k]]
	_ok(fin and mf.size() >= int(m.elapsed() / Sim.HIST_S) + 1 and mf.size() <= int(m.elapsed() / Sim.HIST_S) + 2, "the replay ends with the final board (%d frames for %.0f s)" % [mf.size(), m.elapsed()])
	var clk = load("res://scripts/pc/landfall/lf_replay.gd").new()
	clk.setup(mr, Sim.HIST_S)
	clk.skip()
	_ok(fmod(m.elapsed(), Sim.HIST_S) > 0.05 and is_equal_approx(clk.match_time(), m.elapsed()), "the replay's clock ends at the match's own length (%.1f, %.1f)" % [clk.match_time(), m.elapsed()])
	# Stats.
	var st: Dictionary = m.stats(1)
	_ok(st.has("kos") and st.has("builds") and st.has("taken") and st.kos == st.beaten and st.builds == st.built, "stats(p): kos, builds, taken")


func _perks_and_daily() -> void:
	var base = Sim.new(100, "normal", 3)
	var perk = Sim.new(100, "normal", 3, "small", {"perk": {"troops": 0.05, "gold": 0.08}})
	_ok(is_equal_approx(perk.troops(1), Sim.START_TROOPS * 1.05) and is_equal_approx(perk.troops(2), Sim.START_TROOPS) and perk.owner == base.owner, "perk: +5% start troops for you only, the same map")
	_ok(is_equal_approx(perk.gold_rate(1), base.gold_rate(1) * 1.08) and is_equal_approx(perk.gold_rate(2), base.gold_rate(2)), "perk: +8% gold for you only")
	var cap = Sim.new(100, "normal", 3, "small", {"perk": {"troops": 0.9, "gold": 5.0}})
	_ok(is_equal_approx(cap.troops(1), Sim.START_TROOPS * 1.1) and is_equal_approx(cap.gold_rate(1), base.gold_rate(1) * 1.1), "perks are capped at 10%")
	# Daily.
	var d1: Dictionary = Sim.daily_opts(20250)
	var d2: Dictionary = Sim.daily_opts(20250)
	_ok(d1 == d2 and d1.has("map") and d1.has("rivals") and d1.has("teams") and d1.has("allies") and d1.has("seed"), "daily_opts(day) is deterministic and has map, rivals, teams, allies, seed")
	var maps := {}
	var teams := {}
	var ok := true
	for day in range(1, 91):
		var d: Dictionary = Sim.daily_opts(day)
		maps[d.map] = true
		teams[d.teams] = true
		ok = ok and (d.map in ["island", "archipelago", "continent", "river"]) and d.rivals >= 3 and d.rivals <= 12 and d.seed >= 0 and (d.teams == 0 or d.teams == (2 if d.map == "island" else 3))
		ok = ok and (d.teams == 0 and d.allies == 0 or d.teams > 0 and d.allies == (2 if d.map == "continent" else 1) and d.rivals == (d.allies + 1) * d.teams - 1)
		if d.map == "continent":
			ok = ok and d.rivals >= 8
	_ok(ok and maps.size() == 4 and teams.size() >= 2, "90 days: every map kind comes up, teams sometimes, rivals in range")
	var days_differ: bool = Sim.daily_opts(1) != Sim.daily_opts(2) or Sim.daily_opts(2) != Sim.daily_opts(3)
	_ok(days_differ and Sim.daily_opts(5).seed != Sim.daily_opts(6).seed, "another day, another mix and seed")
	# map "daily" through the constructor gives the day's mix.
	var dd: Dictionary = Sim.daily_opts(33)
	var viaday = Sim.new(int(dd.seed), "normal", -1, "small", {"map": "daily", "day": 33})
	var direct = Sim.new(int(dd.seed), "normal", -1, "small", dd)
	_ok(viaday.terrain == direct.terrain and viaday.owner == direct.owner and viaday.map_kind() == dd.map and viaday.teams() == dd.teams and viaday.map_kind() != "daily",
		"map daily plus a day number is the day's own mix (%s, %d rivals, %d teams)" % [dd.map, viaday.player_count() - 1, dd.teams])


## One whole Continent match with 12 rivals: speed, replay size and feed.
func _full_continent() -> void:
	var s = Sim.new(111, "normal", 12, "small", {"map": "continent"})
	var b = Bot.new("cautious", 111)
	var t0 := Time.get_ticks_usec()
	var steps := 0
	while not s.over():
		b.act(s)
		s.step()
		s.take_dirty()
		s.events()
		steps += 1
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / steps
	var rp: Dictionary = s.replay()
	var bytes := 0
	for f in rp.frames:
		bytes += (f as PackedByteArray).size()
	_ok(ms < 2.0, "Continent, 12 rivals, a whole match (%d ticks, %s): %.2f ms a tick (under 2 ms)" % [steps, s.result().reason, ms])
	_ok(s.feed().size() <= 30 and rp.frames.size() <= 125 and bytes < 400000, "feed %d lines, replay %d frames, %d KB" % [s.feed().size(), rp.frames.size(), bytes / 1024])
