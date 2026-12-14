extends SceneTree
## Landfall's engine and bots (1.11): the seeded island, the rules, the end
## of a match and a fixed-seed bot win-rate check with wide bands (catches a
## broken balance without flaking). Pure rules, no screen.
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
	_bots()
	print("landfall_test: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


## A match with the rivals asleep (no thinking), for exact rule checks.
func _quiet(seed: int, diff := "normal", rivals := 3):
	var s = Sim.new(seed, diff, rivals)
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


func _play(seed: int, diff: String, style: String, ticks: int):
	var s = Sim.new(seed, diff)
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
	s2.step()
	var r2: Dictionary = s2.result()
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


func _play_out(seed: int, diff: String, style: String):
	var s = Sim.new(seed, diff)
	var bot = Bot.new(style, seed)
	while not s.over():
		bot.act(s)
		s.step()
	return s
