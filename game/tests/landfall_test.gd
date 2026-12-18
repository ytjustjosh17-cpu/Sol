extends SceneTree
## Landfall's engine and bots (1.11, PLAN_LANDFALL.md): both seeded maps, the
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
	_ok(ev.size() == 1 and ev[0].t == "built" and ev[0].kind == "camp" and ev[0].cell == c and c in s.take_dirty(), "building is an event and repaints the cell")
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
	_ok(Sim.BUILD_KINDS == ["camp", "fort"], "two kinds: camp and fort")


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
